/// MoonBit port of the shared parts of FFmpeg 9.0.3 `libavcodec/ffv1.c`,
/// `ffv1.h`, `ffv1_parse.c` and the symbol codecs of `ffv1dec.c`
/// (LGPL-2.1-or-later, Copyright (c) 2003-2012 Michael Niedermayer
/// <michaelni@gmx.at>). This port keeps the same license. Distributed without
/// warranty, including implied merchantability or fitness for a particular
/// purpose. See LICENSE.md.

///|
pub const MAX_PLANES = 4

///|
pub const CONTEXT_SIZE = 32

///|
pub const MAX_QUANT_TABLES = 8

///|
pub const MAX_QUANT_TABLE_SIZE = 256

///|
pub const MAX_QUANT_TABLE_MASK : Int = MAX_QUANT_TABLE_SIZE - 1

///|
pub const MAX_CONTEXT_INPUTS = 5

///|
pub const AC_GOLOMB_RICE = 0

///|
pub const AC_RANGE_DEFAULT_TAB = 1

///|
pub const AC_RANGE_CUSTOM_TAB = 2

///|
pub const MAX_SLICES = 1024

///|
const MAX_OVERREAD = 2

let ffv1_log2_run_data : FixedArray[Int] = FixedArray::makei(
  41,
  fn(i : Int) -> Int {
    [
      0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7,
      8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24,
    ][i]
  },
)

///|
/// `ff_log2_run` (`libavcodec/mathtables.c`).
let ff_log2_run : FixedArray[Int] = ffv1_log2_run_data

///|
/// `VlcState` (golomb/rice symbol state).
pub(all) struct VlcState {
  mut error_sum : Int
  mut drift : Int
  mut bias : Int
  mut count : Int
}

///|
/// `PlaneContext`. The state tables are `Int` arrays mirroring the C's
/// `uint8_t` bytes (1..255) so the range coder indexes them without
/// conversions.
pub(all) struct PlaneCtx {
  mut quant_table_index : Int
  mut context_count : Int
  /// context_count * CONTEXT_SIZE entries (range coder mode).
  mut state : FixedArray[Int]
  mut vlc_state : FixedArray[VlcState]
}

///|
/// `FFV1SliceContext`, decoder-side fields only.
pub(all) struct Ffv1Slice {
  /// int16-valued row buffer (values wrapped to signed 16-bit, as the C's
  /// int16 storage does); rows of length `width + 6`.
  sample_buffer : FixedArray[Int]
  /// int32-valued row buffer for the 32-bit RGB path.
  sample_buffer32 : FixedArray[Int]
  mut slice_width : Int
  mut slice_height : Int
  mut slice_x : Int
  mut slice_y : Int
  sx : Int
  sy : Int
  mut run_index : Int
  mut slice_coding_mode : Int
  mut slice_rct_by_coef : Int
  mut slice_rct_ry_coef : Int
  mut slice_reset_contexts : Bool
  mut slice_damaged : Bool
  mut remap : Int
  plane : FixedArray[PlaneCtx]
  mut rac : RangeCoder
  mut ac_byte_count : Int
}

///|
pub fn VlcState::fresh() -> VlcState {
  { error_sum: 4, drift: 0, bias: 0, count: 1 }
}

///|
pub fn planes_alloc() -> FixedArray[PlaneCtx] {
  FixedArray::makei(MAX_PLANES, fn(_) {
    { quant_table_index: 0, context_count: 0, state: FixedArray::make(0, 0), vlc_state: FixedArray::make(0, VlcState::fresh()) }
  })
}

///|
/// `fold`: map a difference to the signed range of `bits` bits.
pub fn fold(diff : Int, bits : Int) -> Int {
  if bits == 8 {
    sx8(diff)
  } else {
    sign_extend(diff, bits)
  }
}

///|
/// Wrap to a signed 8-bit value (`(int8_t)diff`).
fn sx8(v : Int) -> Int {
  let x = v & 0xFF
  if x >= 0x80 {
    x - 0x100
  } else {
    x
  }
}

///|
/// Wrap to a signed 16-bit value (`(int16_t)v`), used wherever the C stores
/// into its int16 sample buffer.
pub fn sx16(v : Int) -> Int {
  let x = v & 0xFFFF
  if x >= 0x8000 {
    x - 0x10000
  } else {
    x
  }
}

///|
/// `sign_extend(v, bits)`.
fn sign_extend(v : Int, bits : Int) -> Int {
  let m = 1 << (bits - 1)
  (v & (m - 1)) - (v & m)
}

///|
/// `update_vlc_state`.
pub fn update_vlc_state(state : VlcState, v : Int) -> Unit {
  let mut drift = state.drift
  let mut count = state.count
  state.error_sum = state.error_sum + (if v < 0 { -v } else { v })
  drift = drift + v
  if count == 128 {
    count = count >> 1
    drift = drift >> 1
    state.error_sum = state.error_sum >> 1
  }
  count = count + 1
  if drift <= -count {
    state.bias = if state.bias - 1 > -128 {
      state.bias - 1
    } else {
      -128
    }
    let nd = drift + count
    drift = if nd > -count + 1 { nd } else { -count + 1 }
  } else if drift > 0 {
    state.bias = if state.bias + 1 < 127 { state.bias + 1 } else { 127 }
    let nd = drift - count
    drift = if nd < 0 { nd } else { 0 }
  }
  state.drift = drift
  state.count = count
}

///|
/// `mid_pred` (`libavutil/intmath.h`): the median of three ints.
pub fn mid_pred(a : Int, b : Int, c : Int) -> Int {
  let mut r = b
  if a > b {
    if c > b {
      r = if c > a { a } else { c }
    }
  } else if b > c {
    r = if c > a { c } else { a }
  }
  r
}

///|
/// `get_symbol_inline` / `ff_ffv1_get_symbol`: one RAC-coded symbol. Returns
/// -1 where the C bails out with `AVERROR_INVALIDDATA` (`e > 31`); valid
/// symbols are never negative here because the caller masks them.
fn get_symbol(c : RangeCoder, states : FixedArray[Int], base : Int, is_signed : Bool) -> Int {
  if c.get_rac(states, base) == 1 {
    return 0
  }
  let mut e = 0
  while c.get_rac(states, base + 1 + (if e < 9 { e } else { 9 })) == 1 {
    e = e + 1
    if e > 31 {
      return -1
    }
  }
  let mut a = 1
  for i = e - 1; i >= 0; i = i - 1 {
    a = a + a + c.get_rac(states, base + 22 + (if i < 9 { i } else { 9 }))
  }
  let neg = is_signed &&
    c.get_rac(states, base + 11 + (if e < 10 { e } else { 10 })) == 1
  if neg {
    (a ^ -1) + 1
  } else {
    a
  }
}

///|
/// `get_ur_golomb` (the FFV1 flavour) over a `@shared.BitReader`: unary-coded
/// quotient with a `limit`-bit escape.
fn get_ur_golomb_ffv1(br : @shared.BitReader, k : Int, limit : Int, esc_len : Int) -> Int {
  let window = br.show(32)
  // z counts the leading zeros of the 32-bit window (`31 - av_log2`).
  let z = 31 - log2_u32(window)
  if z < limit && window != 0U {
    let log = 31 - z
    let v = (window >> (log - k)).reinterpret_as_int() + ((30 - log) << k)
    br.skip(32 + k - log)
    v
  } else {
    br.skip(limit)
    br.read(esc_len).reinterpret_as_int() + limit - 1
  }
}

///|
/// `get_sr_golomb` (the FFV1 flavour).
fn get_sr_golomb_ffv1(br : @shared.BitReader, k : Int, limit : Int, esc_len : Int) -> Int {
  let v = get_ur_golomb_ffv1(br, k, limit, esc_len)
  (v >> 1) ^ -(v & 1)
}


///|
/// Build an array of distinct `VlcState` objects (`FixedArray::make` would
/// share one reference across every entry).
pub fn fresh_vlc_states(n : Int) -> FixedArray[VlcState] {
  FixedArray::makei(n, fn(_) { VlcState::fresh() })
}

///|
/// Build an array of distinct rows filled with `fill`.
pub fn rows_of(n : Int, width : Int, fill : Int) -> FixedArray[FixedArray[Int]] {
  FixedArray::makei(n, fn(_) { FixedArray::make(width, fill) })
}

///|
///|
/// `get_vlc_symbol`.
pub fn get_vlc_symbol(br : @shared.BitReader, state : VlcState, bits : Int) -> Int {
  let mut i = state.count
  let mut k = 0
  while i < state.error_sum {
    k = k + 1
    i = i + i
  }
  if k > bits {
    k = bits
  }
  let mut v = get_sr_golomb_ffv1(br, k, 12, bits)
  v = v ^ ((2 * state.drift + state.count) >> 31)
  let ret = fold(v + state.bias, bits)
  update_vlc_state(state, v)
  ret
}

///|
/// `set_ur_golomb` (the FFV1 flavour) over a `@shared.BitWriter`.
pub fn set_ur_golomb_ffv1(bw : @shared.BitWriter, i : Int, k : Int, limit : Int, esc_len : Int) -> Unit {
  let e = i >> k
  if e < limit {
    bw.put((1 << k).reinterpret_as_uint() + (i & ((1 << k) - 1)).reinterpret_as_uint(), e + k + 1)
  } else {
    bw.put((i - limit + 1).reinterpret_as_uint(), limit + esc_len)
  }
}

///|
/// `set_sr_golomb` (the FFV1 flavour).
pub fn set_sr_golomb_ffv1(bw : @shared.BitWriter, i : Int, k : Int, limit : Int, esc_len : Int) -> Unit {
  let mut v = -2 * i - 1
  v = v ^ (v >> 31)
  set_ur_golomb_ffv1(bw, v, k, limit, esc_len)
}

///|
/// `put_vlc_symbol`.
pub fn put_vlc_symbol(bw : @shared.BitWriter, state : VlcState, v : Int, bits : Int) -> Unit {
  let v = fold(v - state.bias, bits)
  let mut i = state.count
  let mut k = 0
  while i < state.error_sum {
    k = k + 1
    i = i + i
  }
  let code = v ^ ((2 * state.drift + state.count) >> 31)
  set_sr_golomb_ffv1(bw, code, k, 12, bits)
  update_vlc_state(state, v)
}

///|
/// `put_symbol_inline` / `put_symbol`: one RAC-coded symbol.
pub fn put_symbol(c : RangeCoder, states : FixedArray[Int], base : Int, v : Int, is_signed : Bool) -> Unit {
  put_symbol_bits(base, v, is_signed, fn(index, bit) {
    c.put_rac(states, index, bit)
  })
}

///|
/// Write a symbol using a caller-provided range-bit writer, for statistics
/// collection during two-pass encoding.
pub fn put_symbol_bits(
  base : Int,
  v : Int,
  is_signed : Bool,
  put_bit : (Int, Int) -> Unit,
) -> Unit {
  if v != 0 {
    let a = if is_signed { if v < 0 { -v } else { v } } else { v }
    let e = log2_u32(a.reinterpret_as_uint())
    put_bit(base, 0)
    if e <= 9 {
      let mut i = 0
      while i < e {
        put_bit(base + 1 + i, 1)
        i = i + 1
      }
      put_bit(base + 1 + i, 0)
      i = e - 1
      while i >= 0 {
        put_bit(base + 22 + i, (a >> i) & 1)
        i = i - 1
      }
      if is_signed {
        put_bit(base + 11 + e, if v < 0 { 1 } else { 0 })
      }
    } else {
      let mut i = 0
      while i < e {
        put_bit(base + 1 + (if i < 9 { i } else { 9 }), 1)
        i = i + 1
      }
      put_bit(base + 1 + 9, 0)
      i = e - 1
      while i >= 0 {
        put_bit(base + 22 + (if i < 9 { i } else { 9 }), (a >> i) & 1)
        i = i - 1
      }
      if is_signed {
        put_bit(base + 11 + 10, if v < 0 { 1 } else { 0 })
      }
    }
  } else {
    put_bit(base, 1)
  }
}

///|
/// `write_quant_table`: run-length symbol coding of one 256-entry row.
pub fn write_quant_table(c : RangeCoder, quant_table : FixedArray[Int]) -> Unit {
  let state : FixedArray[Int] = FixedArray::make(CONTEXT_SIZE, 128)
  let mut last = 0
  let mut i = 1
  while i < MAX_QUANT_TABLE_SIZE / 2 {
    if quant_table[i] != quant_table[i - 1] {
      put_symbol(c, state, 0, i - last - 1, false)
      last = i
    }
    i = i + 1
  }
  put_symbol(c, state, 0, i - last - 1, false)
}

///|
/// `write_quant_tables`.
pub fn write_quant_tables(c : RangeCoder, quant_table : FixedArray[FixedArray[Int]]) -> Unit {
  for i = 0; i < MAX_CONTEXT_INPUTS; i = i + 1 {
    write_quant_table(c, quant_table[i])
  }
}

///|
/// `read_quant_table` (`ffv1_parse.c`): fills one 256-entry row and returns
/// the context multiplier (`2 * v - 1`).
pub fn read_quant_table(
  c : RangeCoder,
  quant_table : FixedArray[Int],
  scale : Int,
) -> Result[Int, Unit] {
  let state : FixedArray[Int] = FixedArray::make(CONTEXT_SIZE, 128)
  let mut i = 0
  let mut v = 0
  while i < 128 {
    let sym = get_symbol(c, state, 0, false)
    let len = sym + 1
    if sym < 0 || len > 128 - i {
      return Err(())
    }
    let mut n = len
    while n > 0 {
      quant_table[i] = scale * v
      i = i + 1
      n = n - 1
    }
    v = v + 1
  }
  for i = 1; i < 128; i = i + 1 {
    quant_table[MAX_QUANT_TABLE_SIZE - i] = -quant_table[i]
  }
  quant_table[128] = -quant_table[127]
  Ok(2 * v - 1)
}

///|
/// `ff_ffv1_read_quant_tables`: reads a 5-row quant table set, returns the
/// context count.
pub fn read_quant_tables(
  c : RangeCoder,
) -> Result[(FixedArray[FixedArray[Int]], Int), Unit] {
  let table : FixedArray[FixedArray[Int]] = rows_of(
    MAX_CONTEXT_INPUTS,
    MAX_QUANT_TABLE_SIZE,
    0,
  )
  let mut context_count = 1
  for i = 0; i < 5; i = i + 1 {
    let ret = match read_quant_table(c, table[i], context_count) {
      Ok(v) => v
      Err(_) => return Err(())
    }
    context_count = context_count * ret
    if context_count > 32768 {
      return Err(())
    }
  }
  Ok((table, (context_count + 1) / 2))
}

///|
/// `ff_slice_coord`.
pub fn slice_coord(combined_version : Int, width : Int, sx : Int, num_h_slices : Int, chroma_shift : Int) -> Int {
  let mpw = 1 << chroma_shift
  let awidth = (width + mpw - 1) & (0 - mpw)
  if combined_version <= 0x40002 {
    return width * sx / num_h_slices
  }
  let mut v = (2 * awidth * sx + num_h_slices * mpw) / (2 * num_h_slices * mpw) * mpw
  if v == awidth {
    v = width
  }
  v
}

///|
/// `ff_ffv1_get_symbol`-equivalent helper the encoder templates also use.
pub fn ffv1_get_symbol(c : RangeCoder, states : FixedArray[Int], is_signed : Bool) -> Int {
  get_symbol(c, states, 0, is_signed)
}

///|
