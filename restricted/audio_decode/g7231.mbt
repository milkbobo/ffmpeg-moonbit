// Moved to the restricted image_decode package on 2026-12-08.
///|
/// G.723.1 decoder, ported from FFmpeg 9.0.3 `g723_1dec.c` plus the shared
/// fixed-point core of `g723_1.c` and the small fixed-point helpers it pulls
/// from `celp_math.c` (`ff_dot_product`), `acelp_vectors.c`
/// (`ff_acelp_weighted_vector_sum`) and `celp_filters.c`
/// (`ff_celp_lp_synthesis_filter`). Original FFmpeg code is LGPL-2.1-or-later;
/// this transcription keeps the same license.
/// Copyright (c) 2008 Vladimir Voroshilov
/// Copyright (c) 2006 Benjamin Larsson
/// Copyright (c) 2010 Mohamed Naufal Basheer
/// Copyright (c) 2001, 2002 Fabrice Bellard
/// Copyright (c) 2006 Michael Niedermayer <michaelni@gmx.at> et al
/// copyright (c) 2006 Michael Niedermayer <michaelni@gmx.at>
///
/// Bit-exactness notes:
///   * every `int` expression is evaluated in wrapping 32-bit arithmetic and
///     every `int16_t` store wraps to 16 bits, matching the C on the wasm
///     backends;
///   * `ff_dot_product` accumulates in 64 bits and is then assigned to an
///     `int`, which the C truncates — the truncation is kept;
///   * the saturation helpers mirror `libavutil/common.h`
///     (`av_sat_add32`, `av_sat_dadd32`, `av_clipl_int32`, `av_clip_int16`,
///     `av_clip_uintp2`), and `g7231_sqrt` transcribes `ff_sqrt`
///     (`libavcodec/mathops.h`) including its table-approximation quirks —
///     it is not always floor sqrt, and the decoder's output depends on it;
///   * `av_memcpy_backptr` is replicated at int16 granularity with the C's
///     fixed-source doubling for long counts and its advancing-source copy
///     path for the short tail.

///|
let g7231_subframes : Int32 = 4

///|
let g7231_subframe_len : Int32 = 60

///|
let g7231_frame_len : Int32 = 240

///|
let g7231_lpc_order : Int32 = 10

///|
let g7231_pitch_min : Int32 = 18

///|
let g7231_pitch_max : Int32 = 145

///|
let g7231_pitch_order : Int32 = 5

///|
let g7231_grid_size : Int32 = 2

///|
let g7231_pulse_max : Int32 = 6

///|
let g7231_gain_levels : Int32 = 24

///|
let g7231_cng_random_seed : Int32 = 12345

///|
/// Frame types. */
let g7231_active : Int32 = 0

///|
let g7231_sid : Int32 = 1

///|
let g7231_untransmitted : Int32 = 2

///|
/// Rates. */
let g7231_rate_6300 : Int32 = 0

///|
let g7231_rate_5300 : Int32 = 1

///|
/// Wrap to the signed 16-bit range (an `int16_t` store). */
fn g7231_i16(v : Int32) -> Int32 {
  v << 16 >> 16
}

///|
/// `av_clipl_int32`. */
fn g7231_clipl32(a : Int64) -> Int32 {
  if a < -2147483648L {
    -2147483648
  } else if a > 2147483647L {
    2147483647
  } else {
    a.to_int()
  }
}

///|
/// `av_sat_add32`. */
fn g7231_sat_add32(a : Int32, b : Int32) -> Int32 {
  g7231_clipl32(a.to_int64() + b.to_int64())
}

///|
/// `av_sat_dadd32`: `sat(a + sat(2 * b))`. */
fn g7231_sat_dadd32(a : Int32, b : Int32) -> Int32 {
  g7231_sat_add32(a, g7231_sat_add32(b, b))
}

///|
/// `av_clip_int16`. */
fn g7231_clip_int16(a : Int32) -> Int32 {
  if a < -32768 {
    -32768
  } else if a > 32767 {
    32767
  } else {
    a
  }
}

///|
/// `av_clip_uintp2` (p is 5 in this decoder). */
fn g7231_clip_uintp2(a : Int32, p : Int32) -> Int32 {
  if a < 0 {
    0
  } else if a >= 1 << p {
    (1 << p) - 1
  } else {
    a
  }
}

///|
/// `av_clip`. */
fn g7231_clip(a : Int32, amin : Int32, amax : Int32) -> Int32 {
  if a < amin {
    amin
  } else if a > amax {
    amax
  } else {
    a
  }
}

///|
fn g7231_max2(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn g7231_min2(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// `av_log2` (0 for 0): floor log2 of the unsigned bit pattern. */
fn g7231_log2(v : Int32) -> Int32 {
  let mut n = 0
  let mut x = v.reinterpret_as_uint()
  while x > 255U {
    x = x >> 8
    n = n + 8
  }
  let t = x.reinterpret_as_int()
  if t >= 128 {
    n + 7
  } else if t >= 64 {
    n + 6
  } else if t >= 32 {
    n + 5
  } else if t >= 16 {
    n + 4
  } else if t >= 8 {
    n + 3
  } else if t >= 4 {
    n + 2
  } else if t >= 2 {
    n + 1
  } else {
    n
  }
}

///|
/// `av_log2_16bit` (0 for 0). */
fn g7231_log2_16bit(v : Int32) -> Int32 {
  g7231_log2(v & 0xFFFF)
}

///|
/// `FASTDIV(a, b)` via the `ff_inverse` table. */
fn g7231_fastdiv(a : Int32, b : Int32) -> Int32 {
  ((a.to_int64() * g7231_inverse[b].to_int64()) >> 32).to_int()
}

///|
/// Exact transcription of `ff_sqrt` (libavcodec/mathops.h). The C helper is
/// a table approximation with a one-step correction — it is *not* always
/// floor sqrt, and the decoder's bit-exactness depends on its quirks. All
/// shifts are logical, like the C's unsigned arithmetic. */
fn g7231_sqrt(a : Int32) -> Int32 {
  let au = a.reinterpret_as_uint()
  let b : UInt32 = if au < 255U {
    ((g7231_sqrt_tab[a + 1] - 1) >> 4).reinterpret_as_uint()
  } else if au < 4096U {
    (g7231_sqrt_tab[a >> 4] >> 2).reinterpret_as_uint()
  } else if au < 16384U {
    (g7231_sqrt_tab[a >> 6] >> 1).reinterpret_as_uint()
  } else if au < 65536U {
    g7231_sqrt_tab[a >> 8].reinterpret_as_uint()
  } else {
    let s = g7231_log2_16bit((au >> 16).reinterpret_as_int()) >> 1
    let c = au >> (s + 2)
    let b0 = g7231_sqrt_tab[(c >> (s + 8)).reinterpret_as_int()]
    (g7231_fastdiv(c.reinterpret_as_int(), b0) + b0 * (1 << s)).reinterpret_as_uint()
  }
  let bi = b.reinterpret_as_int()
  bi - (if au < (bi * bi).reinterpret_as_uint() { 1 } else { 0 })
}

///|
/// Bit-exact `sqrt(val / 2)`. */
fn g7231_square_root(val : Int32) -> Int32 {
  (g7231_sqrt((val.reinterpret_as_uint() << 1).reinterpret_as_int()) >> 1) & -2
}

///|
/// `ff_dot_product` (celp_math.c): 64-bit accumulation. */
fn g7231_dot64(
  a : Array[Int32],
  a_off : Int32,
  b : Array[Int32],
  b_off : Int32,
  length : Int32,
) -> Int64 {
  let mut sum : Int64 = 0L
  for i in 0..<length {
    sum += (a[a_off + i] * b[b_off + i]).to_int64()
  }
  sum
}

///|
/// `ff_g723_1_dot_product`: 64-bit dot truncated to `int`, then
/// `av_sat_add32(sum, sum)`. */
fn g7231_dot(
  a : Array[Int32],
  a_off : Int32,
  b : Array[Int32],
  b_off : Int32,
  length : Int32,
) -> Int32 {
  let sum = g7231_dot64(a, a_off, b, b_off, length).to_int()
  g7231_sat_add32(sum, sum)
}

///|
/// `MULL2`: bit-exact `2ab / 2^16`. */
fn g7231_mull2(a : Int32, b : Int32) -> Int32 {
  (a >> 16) * b * 2 + (((a & 0xFFFF) * b) >> 15)
}

///|
/// Little-endian bit reader (`BITSTREAM_READER_LE`): bits come out of each
/// byte least-significant first. Reads past the end return zero bits, as the
/// C reads into zero-padded buffers. */
priv struct G7231Bits {
  data : Bytes
  size_bits : Int32
  mut pos : Int32
}

///|
fn G7231Bits::new(data : Bytes) -> G7231Bits {
  { data, size_bits: data.length() * 8, pos: 0, }
}

///|
fn G7231Bits::bit_at(self : G7231Bits, bitpos : Int32) -> Int32 {
  if bitpos < 0 || bitpos >= self.size_bits {
    return 0
  }
  (self.data[bitpos >> 3].to_int() >> (bitpos & 7)) & 1
}

///|
fn G7231Bits::read(self : G7231Bits, n : Int32) -> Int32 {
  let mut v = 0
  for i = 0; i < n; i = i + 1 {
    v = v | (self.bit_at(self.pos + i) << i)
  }
  self.pos += n
  v
}

///|
fn G7231Bits::read1(self : G7231Bits) -> Int32 {
  self.read(1)
}

///|
fn G7231Bits::skip(self : G7231Bits, n : Int32) -> Unit {
  self.pos += n
}

///|
/// One decoded subframe (`G723_1_Subframe`). */
priv struct G7231Subframe {
  mut ad_cb_lag : Int32
  mut ad_cb_gain : Int32
  mut dirac_train : Int32
  mut pulse_sign : Int32
  mut grid_index : Int32
  mut amp_index : Int32
  mut pulse_pos : Int32
}

///|
fn G7231Subframe::make() -> G7231Subframe {
  {
    ad_cb_lag: 0,
    ad_cb_gain: 0,
    dirac_train: 0,
    pulse_sign: 0,
    grid_index: 0,
    amp_index: 0,
    pulse_pos: 0,
  }
}

///|
/// Pitch postfilter parameters (`PPFParam`). */
priv struct G7231Ppf {
  mut index : Int32
  mut opt_gain : Int32
  mut sc_gain : Int32
}

///|
fn G7231Ppf::make() -> G7231Ppf {
  { index: 0, opt_gain: 0, sc_gain: 0x7FFF, }
}

///|
/// The excitation buffer's base inside `G7231Channel::exc_buf`: the C lays
/// `prev_excitation[PITCH_MAX]` immediately before
/// `excitation[PITCH_MAX + FRAME_LEN + 4]`, and `get_residual` for lags
/// above 143 reads `excitation[-4..-1]` — the tail of the previous frame's
/// history. One array replicates that layout. */
let g7231_exc_base : Int32 = g7231_pitch_max

///|
/// Per-channel state (`G723_1_ChannelContext`, decoder fields only). */
struct G7231Channel {
  subframe : Array[G7231Subframe]
  mut cur_frame_type : Int32
  mut past_frame_type : Int32
  mut cur_rate : Int32
  lsp_index : Array[Int32]
  pitch_lag : Array[Int32]
  mut erased_frames : Int32
  prev_lsp : Array[Int32]
  sid_lsp : Array[Int32]
  /// `exc_buf[0..145)` is the previous frame's excitation history
  /// (`prev_excitation`), `exc_buf[145..534)` is `excitation`.
  exc_buf : Array[Int32]
  synth_mem : Array[Int32]
  fir_mem : Array[Int32]
  iir_mem : Array[Int32]
  mut random_seed : Int32
  mut cng_random_seed : Int32
  mut interp_index : Int32
  mut interp_gain : Int32
  mut sid_gain : Int32
  mut cur_gain : Int32
  mut reflection_coef : Int32
  mut pf_gain : Int32
  audio : Array[Int32]
}

///|
fn G7231Channel::make() -> G7231Channel {
  let dc = Array::make(g7231_lpc_order, 0)
  for i in 0..<g7231_lpc_order {
    dc[i] = g7231_dc_lsp[i]
  }
  let subframes : Array[G7231Subframe] = []
  for _i in 0..<g7231_subframes {
    subframes.push(G7231Subframe::make())
  }
  {
    subframe: subframes,
    cur_frame_type: g7231_active,
    past_frame_type: g7231_sid,
    cur_rate: g7231_rate_6300,
    lsp_index: Array::make(3, 0),
    pitch_lag: Array::make(2, 0),
    erased_frames: 0,
    prev_lsp: dc.copy(),
    sid_lsp: dc.copy(),
    exc_buf: Array::make(
      g7231_pitch_max + g7231_pitch_max + g7231_frame_len + 4,
      0,
    ),
    synth_mem: Array::make(g7231_lpc_order, 0),
    fir_mem: Array::make(g7231_lpc_order, 0),
    iir_mem: Array::make(g7231_lpc_order, 0),
    random_seed: 0,
    cng_random_seed: g7231_cng_random_seed,
    interp_index: 0,
    interp_gain: 0,
    sid_gain: 0,
    cur_gain: 0,
    reflection_coef: 0,
    pf_gain: 1 << 12,
    audio: Array::make(
      g7231_frame_len + g7231_lpc_order + g7231_pitch_max + 4,
      0,
    ),
  }
}

///|
pub struct G7231Decoder {
  postfilter : Bool
  channels : Int32
  ch : Array[G7231Channel]
}

///|
/// One channel per stream in the containers this port knows; stereo is
/// accepted like the C. */
pub fn G7231Decoder::new(
  channels : Int32,
  postfilter~ : Bool = true,
) -> Result[G7231Decoder, String] {
  if channels < 1 || channels > 2 {
    return Err("g723_1: only mono and stereo are supported")
  }
  Ok({
    postfilter,
    channels,
    ch: Array::make(channels.to_int(), G7231Channel::make()),
  })
}

///|
/// `unpack_bitstream`: parse one frame into the channel's subframes. Returns
/// false on a forbidden pitch lag or gain index (bad frame). */
fn g7231_unpack_bitstream(p : G7231Channel, buf : Bytes) -> Bool {
  let gb = G7231Bits::new(buf)
  let info_bits = gb.read(2)
  if info_bits == 3 {
    p.cur_frame_type = g7231_untransmitted
    return true
  }
  p.lsp_index[2] = gb.read(8)
  p.lsp_index[1] = gb.read(8)
  p.lsp_index[0] = gb.read(8)
  if info_bits == 2 {
    p.cur_frame_type = g7231_sid
    p.subframe[0].amp_index = gb.read(6)
    return true
  }
  p.cur_rate = if info_bits != 0 { g7231_rate_5300 } else { g7231_rate_6300 }
  p.cur_frame_type = g7231_active
  p.pitch_lag[0] = gb.read(7)
  if p.pitch_lag[0] > 123 {
    return false
  }
  p.pitch_lag[0] += g7231_pitch_min
  p.subframe[1].ad_cb_lag = gb.read(2)
  p.pitch_lag[1] = gb.read(7)
  if p.pitch_lag[1] > 123 {
    return false
  }
  p.pitch_lag[1] += g7231_pitch_min
  p.subframe[3].ad_cb_lag = gb.read(2)
  p.subframe[0].ad_cb_lag = 1
  p.subframe[2].ad_cb_lag = 1
  for i in 0..<g7231_subframes {
    let mut temp = gb.read(12)
    let mut ad_cb_len = 170
    p.subframe[i].dirac_train = 0
    if p.cur_rate == g7231_rate_6300 &&
      p.pitch_lag[i >> 1] < g7231_subframe_len - 2 {
      p.subframe[i].dirac_train = temp >> 11
      temp = temp & 0x7FF
      ad_cb_len = 85
    }
    p.subframe[i].ad_cb_gain = temp / g7231_gain_levels
    if p.subframe[i].ad_cb_gain < ad_cb_len {
      p.subframe[i].amp_index = temp -
        p.subframe[i].ad_cb_gain * g7231_gain_levels
    } else {
      return false
    }
  }
  p.subframe[0].grid_index = gb.read1()
  p.subframe[1].grid_index = gb.read1()
  p.subframe[2].grid_index = gb.read1()
  p.subframe[3].grid_index = gb.read1()
  if p.cur_rate == g7231_rate_6300 {
    gb.skip(1)
    let mut temp = gb.read(13)
    p.subframe[0].pulse_pos = temp / 810
    temp -= p.subframe[0].pulse_pos * 810
    p.subframe[1].pulse_pos = temp / 90
    temp -= p.subframe[1].pulse_pos * 90
    p.subframe[2].pulse_pos = temp / 9
    p.subframe[3].pulse_pos = temp - p.subframe[2].pulse_pos * 9
    p.subframe[0].pulse_pos = (p.subframe[0].pulse_pos << 16) + gb.read(16)
    p.subframe[1].pulse_pos = (p.subframe[1].pulse_pos << 14) + gb.read(14)
    p.subframe[2].pulse_pos = (p.subframe[2].pulse_pos << 16) + gb.read(16)
    p.subframe[3].pulse_pos = (p.subframe[3].pulse_pos << 14) + gb.read(14)
    p.subframe[0].pulse_sign = gb.read(6)
    p.subframe[1].pulse_sign = gb.read(5)
    p.subframe[2].pulse_sign = gb.read(6)
    p.subframe[3].pulse_sign = gb.read(5)
  } else {
    p.subframe[0].pulse_pos = gb.read(12)
    p.subframe[1].pulse_pos = gb.read(12)
    p.subframe[2].pulse_pos = gb.read(12)
    p.subframe[3].pulse_pos = gb.read(12)
    p.subframe[0].pulse_sign = gb.read(4)
    p.subframe[1].pulse_sign = gb.read(4)
    p.subframe[2].pulse_sign = gb.read(4)
    p.subframe[3].pulse_sign = gb.read(4)
  }
  true
}

///|
/// `ff_g723_1_get_residual`. */
fn g7231_get_residual(
  residual : Array[Int32],
  prev_excitation : Array[Int32],
  prev_off : Int32,
  lag : Int32,
) -> Unit {
  let mut offset = prev_off + g7231_pitch_max - g7231_pitch_order / 2 - lag
  residual[0] = prev_excitation[offset]
  residual[1] = prev_excitation[offset + 1]
  offset += 2
  for i in 2..<(g7231_subframe_len + g7231_pitch_order - 1) {
    residual[i] = prev_excitation[offset + (i - 2) % lag]
  }
}

///|
/// `ff_g723_1_gen_dirac_train`. */
fn g7231_gen_dirac_train(buf : Array[Int32], pitch_lag : Int32) -> Unit {
  let vector = Array::make(g7231_subframe_len, 0)
  for i in 0..<g7231_subframe_len {
    vector[i] = buf[i]
  }
  for i = pitch_lag; i < g7231_subframe_len; i = i + pitch_lag {
    for j in 0..<(g7231_subframe_len - i) {
      buf[i + j] = g7231_i16(buf[i + j] + vector[j])
    }
  }
}

///|
/// `ff_g723_1_gen_acb_excitation`. `vector` and `prev_excitation` may be the
/// same buffer with equal offsets, as in `generate_noise`. */
fn g7231_gen_acb_excitation(
  vector : Array[Int32],
  vector_off : Int32,
  prev_excitation : Array[Int32],
  prev_off : Int32,
  pitch_lag : Int32,
  subfrm : G7231Subframe,
  cur_rate : Int32,
) -> Unit {
  let residual = Array::make(g7231_subframe_len + g7231_pitch_order - 1, 0)
  let lag = pitch_lag + subfrm.ad_cb_lag - 1
  g7231_get_residual(residual, prev_excitation, prev_off, lag)
  let cb_ptr : FixedArray[Int32] = if cur_rate == g7231_rate_6300 &&
    pitch_lag < g7231_subframe_len - 2 {
    g7231_adaptive_cb_gain85
  } else {
    g7231_adaptive_cb_gain170
  }
  let cb_base = subfrm.ad_cb_gain * 20
  let cb = Array::make(g7231_pitch_order, 0)
  for k in 0..<g7231_pitch_order {
    cb[k] = cb_ptr[cb_base + k]
  }
  for i in 0..<g7231_subframe_len {
    let sum = g7231_dot64(residual, i, cb, 0, g7231_pitch_order)
    vector[vector_off + i] = g7231_sat_dadd32(
        1 << 15,
        g7231_sat_add32(sum.to_int(), sum.to_int()),
      ) >>
      16
  }
}

///|
/// `lsp2lpc` (g723_1.c). */
fn g7231_lsp2lpc(lpc : Array[Int32], lpc_off : Int32) -> Unit {
  let f1 = Array::make(g7231_lpc_order / 2 + 1, 0)
  let f2 = Array::make(g7231_lpc_order / 2 + 1, 0)
  for j in 0..<g7231_lpc_order {
    let index = (lpc[lpc_off + j] >> 7) & 0x1FF
    let offset = lpc[lpc_off + j] & 0x7f
    let temp1 = g7231_cos_tab[index] * (1 << 16)
    let temp2 = (g7231_cos_tab[index + 1] - g7231_cos_tab[index]) *
      (((offset << 8) + 0x80) << 1)
    lpc[lpc_off + j] = -(g7231_sat_dadd32(1 << 15, temp1 + temp2) >> 16)
  }
  f1[0] = 1 << 28
  f1[1] = (lpc[lpc_off] + lpc[lpc_off + 2]) * (1 << 14)
  f1[2] = lpc[lpc_off] * lpc[lpc_off + 2] + (2 << 28)
  f2[0] = 1 << 28
  f2[1] = (lpc[lpc_off + 1] + lpc[lpc_off + 3]) * (1 << 14)
  f2[2] = lpc[lpc_off + 1] * lpc[lpc_off + 3] + (2 << 28)
  for i in 2..<(g7231_lpc_order / 2) {
    f1[i + 1] = g7231_clipl32(
      f1[i - 1].to_int64() + g7231_mull2(f1[i], lpc[lpc_off + 2 * i]).to_int64(),
    )
    f2[i + 1] = g7231_clipl32(
      f2[i - 1].to_int64() +
      g7231_mull2(f2[i], lpc[lpc_off + 2 * i + 1]).to_int64(),
    )
    for j = i; j >= 2; j = j - 1 {
      f1[j] = g7231_mull2(f1[j - 1], lpc[lpc_off + 2 * i]) +
        (f1[j] >> 1) +
        (f1[j - 2] >> 1)
      f2[j] = g7231_mull2(f2[j - 1], lpc[lpc_off + 2 * i + 1]) +
        (f2[j] >> 1) +
        (f2[j - 2] >> 1)
    }
    f1[0] = f1[0] >> 1
    f2[0] = f2[0] >> 1
    f1[1] = (((lpc[lpc_off + 2 * i] * 65536) >> i) + f1[1]) >> 1
    f2[1] = (((lpc[lpc_off + 2 * i + 1] * 65536) >> i) + f2[1]) >> 1
  }
  for i in 0..<(g7231_lpc_order / 2) {
    let ff1 = f1[i + 1].to_int64() + f1[i].to_int64()
    let ff2 = f2[i + 1].to_int64() - f2[i].to_int64()
    lpc[lpc_off + i] = g7231_clipl32((ff1 + ff2) * 8 + (1 << 15)) >> 16
    lpc[lpc_off + g7231_lpc_order - i - 1] = g7231_clipl32(
        (ff1 - ff2) * 8 + (1 << 15),
      ) >>
      16
  }
}

///|
/// `ff_acelp_weighted_vector_sum`. */
fn g7231_weighted_vector_sum(
  out : Array[Int32],
  out_off : Int32,
  a : Array[Int32],
  a_off : Int32,
  b : Array[Int32],
  b_off : Int32,
  weight_coeff_a : Int32,
  weight_coeff_b : Int32,
  rounder : Int32,
  shift : Int32,
  length : Int32,
) -> Unit {
  for i in 0..<length {
    out[out_off + i] = g7231_clip_int16(
      (a[a_off + i] * weight_coeff_a + b[b_off + i] * weight_coeff_b + rounder) >>
      shift,
    )
  }
}

///|
/// `ff_g723_1_lsp_interpolate`. */
fn g7231_lsp_interpolate(
  lpc : Array[Int32],
  cur_lsp : Array[Int32],
  prev_lsp : Array[Int32],
) -> Unit {
  g7231_weighted_vector_sum(
    lpc,
    0,
    cur_lsp,
    0,
    prev_lsp,
    0,
    4096,
    12288,
    1 << 13,
    14,
    g7231_lpc_order,
  )
  g7231_weighted_vector_sum(
    lpc,
    g7231_lpc_order,
    cur_lsp,
    0,
    prev_lsp,
    0,
    8192,
    8192,
    1 << 13,
    14,
    g7231_lpc_order,
  )
  g7231_weighted_vector_sum(
    lpc,
    2 * g7231_lpc_order,
    cur_lsp,
    0,
    prev_lsp,
    0,
    12288,
    4096,
    1 << 13,
    14,
    g7231_lpc_order,
  )
  for i in 0..<g7231_lpc_order {
    lpc[3 * g7231_lpc_order + i] = cur_lsp[i]
  }
  for i in 0..<g7231_subframes {
    g7231_lsp2lpc(lpc, i * g7231_lpc_order)
  }
}

///|
/// `ff_g723_1_inverse_quant`. */
fn g7231_inverse_quant(
  cur_lsp : Array[Int32],
  prev_lsp : Array[Int32],
  lsp_index : Array[Int32],
  bad_frame : Bool,
) -> Unit {
  let min_dist = if bad_frame { 0x200 } else { 0x100 }
  let pred = if bad_frame { 23552 } else { 12288 }
  if bad_frame {
    lsp_index[0] = 0
    lsp_index[1] = 0
    lsp_index[2] = 0
  }
  cur_lsp[0] = g7231_lsp_band0[lsp_index[0] * 3]
  cur_lsp[1] = g7231_lsp_band0[lsp_index[0] * 3 + 1]
  cur_lsp[2] = g7231_lsp_band0[lsp_index[0] * 3 + 2]
  cur_lsp[3] = g7231_lsp_band1[lsp_index[1] * 3]
  cur_lsp[4] = g7231_lsp_band1[lsp_index[1] * 3 + 1]
  cur_lsp[5] = g7231_lsp_band1[lsp_index[1] * 3 + 2]
  cur_lsp[6] = g7231_lsp_band2[lsp_index[2] * 4]
  cur_lsp[7] = g7231_lsp_band2[lsp_index[2] * 4 + 1]
  cur_lsp[8] = g7231_lsp_band2[lsp_index[2] * 4 + 2]
  cur_lsp[9] = g7231_lsp_band2[lsp_index[2] * 4 + 3]
  for i in 0..<g7231_lpc_order {
    let temp = ((prev_lsp[i] - g7231_dc_lsp[i]) * pred + (1 << 14)) >> 15
    cur_lsp[i] = g7231_i16(cur_lsp[i] + g7231_dc_lsp[i] + temp)
  }
  let mut stable = 0
  for _i in 0..<g7231_lpc_order {
    cur_lsp[0] = g7231_i16(g7231_max2(cur_lsp[0], 0x180))
    cur_lsp[g7231_lpc_order - 1] = g7231_i16(
      g7231_min2(cur_lsp[g7231_lpc_order - 1], 0x7e00),
    )
    for j in 1..<g7231_lpc_order {
      let mut temp = min_dist + cur_lsp[j - 1] - cur_lsp[j]
      if temp > 0 {
        temp = temp >> 1
        cur_lsp[j - 1] = g7231_i16(cur_lsp[j - 1] - temp)
        cur_lsp[j] = g7231_i16(cur_lsp[j] + temp)
      }
    }
    stable = 1
    for j in 1..<g7231_lpc_order {
      let temp = cur_lsp[j - 1] + min_dist - cur_lsp[j] - 4
      if temp > 0 {
        stable = 0
        break
      }
    }
    if stable == 1 {
      break
    }
  }
  if stable != 1 {
    for i in 0..<g7231_lpc_order {
      cur_lsp[i] = prev_lsp[i]
    }
  }
}

///|
/// `gen_fcb_excitation` into `vector[0..60)`. */
fn g7231_gen_fcb_excitation(
  vector : Array[Int32],
  subfrm : G7231Subframe,
  cur_rate : Int32,
  pitch_lag : Int32,
  index : Int32,
) -> Unit {
  for i in 0..<g7231_subframe_len {
    vector[i] = 0
  }
  if cur_rate == g7231_rate_6300 {
    if subfrm.pulse_pos >= g7231_max_pos[index] {
      return
    }
    let mut j = g7231_pulse_max - g7231_pulses[index]
    let mut temp = subfrm.pulse_pos
    for i in 0..<(g7231_subframe_len / g7231_grid_size) {
      temp -= g7231_combinatorial_table[j * 30 + i]
      if temp >= 0 {
        continue
      }
      temp += g7231_combinatorial_table[j * 30 + i]
      j += 1
      let gain = g7231_fixed_cb_gain[subfrm.amp_index]
      if (subfrm.pulse_sign & (1 << (g7231_pulse_max - j))) != 0 {
        vector[subfrm.grid_index + g7231_grid_size * i] = -gain
      } else {
        vector[subfrm.grid_index + g7231_grid_size * i] = gain
      }
      if j == g7231_pulse_max {
        break
      }
    }
    if subfrm.dirac_train == 1 {
      g7231_gen_dirac_train(vector, pitch_lag)
    }
  } else {
    let cb_gain = g7231_fixed_cb_gain[subfrm.amp_index]
    let cb_shift = subfrm.grid_index
    let mut cb_sign = subfrm.pulse_sign
    let mut cb_pos = subfrm.pulse_pos
    for i = 0; i < 8; i = i + 2 {
      let offset = ((cb_pos & 7) << 3) + cb_shift + i
      vector[offset] = if (cb_sign & 1) != 0 { cb_gain } else { -cb_gain }
      cb_pos = cb_pos >> 3
      cb_sign = cb_sign >> 1
    }
    let lag = g7231_pitch_contrib[subfrm.ad_cb_gain << 1] +
      pitch_lag +
      subfrm.ad_cb_lag -
      1
    let beta = g7231_pitch_contrib[(subfrm.ad_cb_gain << 1) + 1]
    if lag < g7231_subframe_len - 2 {
      for i in lag..<g7231_subframe_len {
        vector[i] = g7231_i16(vector[i] + ((beta * vector[i - lag]) >> 15))
      }
    }
  }
}

///|
/// `ff_g723_1_scale_vector` over `length` values starting at `vector_off`. */
fn g7231_scale_vector(
  dst : Array[Int32],
  dst_off : Int32,
  vector : Array[Int32],
  vector_off : Int32,
  length : Int32,
) -> Int32 {
  let mut max = 0
  for i in 0..<length {
    let v = vector[vector_off + i]
    max = max | (if v < 0 { -v } else { v })
  }
  let mut bits = 14 - g7231_log2_16bit(max)
  bits = g7231_max2(bits, 0)
  for i in 0..<length {
    dst[dst_off + i] = (vector[vector_off + i] * (1 << bits)) >> 3
  }
  bits - 3
}

///|
/// `ff_g723_1_normalize_bits`. */
fn g7231_normalize_bits(num : Int32, width : Int32) -> Int32 {
  width - g7231_log2(num) - 1
}

///|
/// `autocorr_max`. `offset` is the excitation offset used by the limit
/// computation; the dot products run over `buf[buf_off ..]`. */
fn g7231_autocorr_max(
  buf : Array[Int32],
  buf_off : Int32,
  ccr_max : Ref[Int32],
  offset : Int32,
  pitch_lag_in : Int32,
  length : Int32,
  dir : Int32,
) -> Int32 {
  let pitch_lag = g7231_min2(g7231_pitch_max - 3, pitch_lag_in)
  let limit = if dir > 0 {
    g7231_min2(
      g7231_frame_len + g7231_pitch_max - offset - length,
      pitch_lag + 3,
    )
  } else {
    pitch_lag + 3
  }
  let mut lag = 0
  for i = pitch_lag - 3; i <= limit; i = i + 1 {
    let ccr = g7231_dot(buf, buf_off, buf, buf_off + dir * i, length)
    if ccr > ccr_max.val {
      ccr_max.val = ccr
      lag = i
    }
  }
  lag
}

///|
/// `comp_ppf_gains`. */
fn g7231_comp_ppf_gains(
  ppf : G7231Ppf,
  lag : Int32,
  cur_rate : Int32,
  tgt_eng : Int32,
  ccr : Int32,
  res_eng : Int32,
) -> Unit {
  ppf.index = lag
  let mut temp1 = (tgt_eng * res_eng) >> 1
  let temp2 = (ccr * ccr) << 1
  if temp2 > temp1 {
    if ccr >= res_eng {
      ppf.opt_gain = g7231_ppf_gain_weight[cur_rate]
    } else {
      ppf.opt_gain = ((ccr << 15) / res_eng * g7231_ppf_gain_weight[cur_rate]) >>
        15
    }
    temp1 = (tgt_eng << 15) + ((ccr * ppf.opt_gain) << 1)
    let temp2b = ((ppf.opt_gain * ppf.opt_gain) >> 15) * res_eng
    let pf_residual = g7231_sat_add32(temp1, temp2b + (1 << 15)) >> 16
    if tgt_eng >= pf_residual << 1 {
      temp1 = 0x7FFF
    } else {
      temp1 = (tgt_eng << 14) / pf_residual
    }
    ppf.sc_gain = g7231_square_root(temp1 << 16)
  } else {
    ppf.opt_gain = 0
    ppf.sc_gain = 0x7FFF
  }
  ppf.opt_gain = g7231_clip_int16((ppf.opt_gain * ppf.sc_gain) >> 15)
}

///|
/// `comp_ppf_coeff`. */
fn g7231_comp_ppf_coeff(
  p : G7231Channel,
  offset : Int32,
  pitch_lag : Int32,
  ppf : G7231Ppf,
  cur_rate : Int32,
) -> Unit {
  let energy = Array::make(5, 0)
  let buf_off = g7231_lpc_order + offset
  let fwd_max : Ref[Int32] = Ref(0)
  let back_max : Ref[Int32] = Ref(0)
  let fwd_lag = g7231_autocorr_max(
    p.audio,
    buf_off,
    fwd_max,
    offset,
    pitch_lag,
    g7231_subframe_len,
    1,
  )
  let back_lag = g7231_autocorr_max(
    p.audio,
    buf_off,
    back_max,
    offset,
    pitch_lag,
    g7231_subframe_len,
    -1,
  )
  energy[1] = fwd_max.val
  energy[3] = back_max.val
  ppf.index = 0
  ppf.opt_gain = 0
  ppf.sc_gain = 0x7FFF
  if back_lag == 0 && fwd_lag == 0 {
    return
  }
  energy[0] = g7231_dot(p.audio, buf_off, p.audio, buf_off, g7231_subframe_len)
  if fwd_lag != 0 {
    energy[2] = g7231_dot(
      p.audio,
      buf_off + fwd_lag,
      p.audio,
      buf_off + fwd_lag,
      g7231_subframe_len,
    )
  }
  if back_lag != 0 {
    energy[4] = g7231_dot(
      p.audio,
      buf_off - back_lag,
      p.audio,
      buf_off - back_lag,
      g7231_subframe_len,
    )
  }
  let mut temp1 = 0
  for i in 0..<5 {
    temp1 = g7231_max2(energy[i], temp1)
  }
  let scale = g7231_normalize_bits(temp1, 31)
  for i in 0..<5 {
    energy[i] = energy[i] << scale >> 16
  }
  if fwd_lag != 0 && back_lag == 0 {
    g7231_comp_ppf_gains(
      ppf,
      fwd_lag,
      cur_rate,
      energy[0],
      energy[1],
      energy[2],
    )
  } else if fwd_lag == 0 {
    g7231_comp_ppf_gains(
      ppf,
      -back_lag,
      cur_rate,
      energy[0],
      energy[3],
      energy[4],
    )
  } else {
    let t1 = energy[4] * ((energy[1] * energy[1] + (1 << 14)) >> 15)
    let t2 = energy[2] * ((energy[3] * energy[3] + (1 << 14)) >> 15)
    if t1 >= t2 {
      g7231_comp_ppf_gains(
        ppf,
        fwd_lag,
        cur_rate,
        energy[0],
        energy[1],
        energy[2],
      )
    } else {
      g7231_comp_ppf_gains(
        ppf,
        -back_lag,
        cur_rate,
        energy[0],
        energy[3],
        energy[4],
      )
    }
  }
}

///|
/// `comp_interp_index`. */
fn g7231_comp_interp_index(
  p : G7231Channel,
  pitch_lag : Int32,
  exc_eng : Ref[Int32],
  scale : Ref[Int32],
) -> Int32 {
  let offset = g7231_pitch_max + 2 * g7231_subframe_len
  let buf_off = g7231_lpc_order
  scale.val = g7231_scale_vector(
    p.audio,
    buf_off,
    p.exc_buf,
    g7231_exc_base,
    g7231_frame_len + g7231_pitch_max,
  )
  let ccr_max : Ref[Int32] = Ref(0)
  let index = g7231_autocorr_max(
    p.audio,
    buf_off + offset,
    ccr_max,
    offset,
    pitch_lag,
    g7231_subframe_len * 2,
    -1,
  )
  let ccr = g7231_sat_add32(ccr_max.val, 1 << 15) >> 16
  let tgt_eng = g7231_dot(
    p.audio,
    buf_off + offset,
    p.audio,
    buf_off + offset,
    g7231_subframe_len * 2,
  )
  exc_eng.val = g7231_sat_add32(tgt_eng, 1 << 15) >> 16
  if ccr <= 0 {
    return 0
  }
  let best_eng = g7231_dot(
    p.audio,
    buf_off + offset - index,
    p.audio,
    buf_off + offset - index,
    g7231_subframe_len * 2,
  )
  let best = g7231_sat_add32(best_eng, 1 << 15) >> 16
  let temp = (best * exc_eng.val) >> 3
  if temp < ccr * ccr {
    index
  } else {
    0
  }
}

///|
/// `av_memcpy_backptr` in int16 units: `back` is the repeat distance and
/// `cnt` the count, both in units. */
fn g7231_memcpy_backptr(
  out : Array[Int32],
  dst_off : Int32,
  back : Int32,
  cnt : Int32,
) -> Unit {
  if back <= 0 || cnt <= 0 {
    return
  }
  if back == 1 {
    let v = out[dst_off - 1]
    for i in 0..<cnt {
      out[dst_off + i] = v
    }
    return
  }
  if back == 2 {
    for i in 0..<cnt {
      out[dst_off + i] = out[dst_off - 2 + (i & 1)]
    }
    return
  }
  if cnt >= 8 {
    let mut dst = dst_off
    let mut left = cnt
    let mut blocklen = back
    while left > blocklen {
      for i in 0..<blocklen {
        out[dst + i] = out[dst_off - back + i]
      }
      dst += blocklen
      left -= blocklen
      blocklen = blocklen << 1
    }
    for i in 0..<left {
      out[dst + i] = out[dst_off - back + i]
    }
    return
  }
  let mut src = dst_off - back
  let mut dst = dst_off
  let mut left = cnt
  if left >= 4 {
    for i in 0..<4 {
      out[dst + i] = out[src + i]
    }
    src += 4
    dst += 4
    left -= 4
  }
  if left >= 2 {
    for i in 0..<2 {
      out[dst + i] = out[src + i]
    }
    src += 2
    dst += 2
    left -= 2
  }
  if left >= 1 {
    out[dst] = out[src]
  }
}

///|
/// `residual_interp`. */
fn g7231_residual_interp(
  buf : Array[Int32],
  out : Array[Int32],
  out_off : Int32,
  lag : Int32,
  gain : Int32,
  rseed : Ref[Int32],
) -> Unit {
  if lag != 0 {
    let vector_off = g7231_exc_base + g7231_pitch_max
    for i in 0..<lag {
      out[out_off + i] = (buf[vector_off + i - lag] * 3) >> 2
    }
    g7231_memcpy_backptr(out, out_off + lag, lag, g7231_frame_len - lag)
  } else {
    for i in 0..<g7231_frame_len {
      rseed.val = g7231_i16(rseed.val * 521 + 259)
      out[out_off + i] = (gain * rseed.val) >> 15
    }
    for i in 0..<(g7231_frame_len + g7231_pitch_max) {
      buf[g7231_exc_base + i] = 0
    }
  }
}

///|
/// `ff_celp_lp_synthesis_filter` (stop_on_overflow always 0 here). */
fn g7231_lp_synthesis_filter(
  out : Array[Int32],
  out_off : Int32,
  filter_coeffs : Array[Int32],
  filter_off : Int32,
  input : Array[Int32],
  in_off : Int32,
  buffer_length : Int32,
  filter_length : Int32,
  shift : Int32,
  rounder : Int32,
) -> Unit {
  for n2 in 0..<buffer_length {
    let mut sum = rounder
    for i = 1; i <= filter_length; i = i + 1 {
      sum -= filter_coeffs[filter_off + i - 1] * out[out_off + n2 - i]
    }
    let sum1 = ((sum >> 12) + input[in_off + n2]) >> shift
    out[out_off + n2] = g7231_clip_int16(sum1)
  }
}

///|
/// `gain_scale` over `buf[buf_off .. buf_off + 60)`. */
fn g7231_gain_scale(
  p : G7231Channel,
  buf : Array[Int32],
  buf_off : Int32,
  energy : Int32,
) -> Unit {
  let mut num = energy
  let mut denom = 0
  for i in 0..<g7231_subframe_len {
    let temp = buf[buf_off + i] >> 2
    denom = g7231_sat_dadd32(denom, temp * temp)
  }
  let gain = if num != 0 && denom != 0 {
    let bits1 = g7231_normalize_bits(num, 31)
    let bits2 = g7231_normalize_bits(denom, 31)
    num = num << bits1 >> 1
    denom = denom << bits2
    let bits2c = g7231_clip_uintp2(5 + bits1 - bits2, 5)
    let g = (num >> 1) / (denom >> 16)
    g7231_square_root(g << 16 >> bits2c)
  } else {
    1 << 12
  }
  for i in 0..<g7231_subframe_len {
    p.pf_gain = (15 * p.pf_gain + gain + (1 << 3)) >> 4
    buf[buf_off + i] = g7231_clip_int16(
      (buf[buf_off + i] * (p.pf_gain + (p.pf_gain >> 4)) + (1 << 10)) >> 11,
    )
  }
}

///|
/// `iir_filter` with `width` 0 or 1 (the decoder only uses 1). */
fn g7231_iir_filter(
  fir_coef : Array[Int32],
  fir_off : Int32,
  iir_coef : Array[Int32],
  iir_off : Int32,
  src : Array[Int32],
  src_off : Int32,
  dest : Array[Int32],
  dest_off : Int32,
  width : Int32,
) -> Unit {
  let res_shift = 16 & (-width ^ -1)
  let in_shift = 16 - res_shift
  for m2 in 0..<g7231_subframe_len {
    let mut filter : Int64 = 0L
    for n in 1..<=g7231_lpc_order {
      filter -= (fir_coef[fir_off + n - 1] * src[src_off + m2 - n] -
      iir_coef[iir_off + n - 1] * (dest[dest_off + m2 - n] >> in_shift)).to_int64()
    }
    dest[dest_off + m2] = g7231_clipl32(
        (src[src_off + m2] * 65536).to_int64() + filter * 8 + (1 << 15),
      ) >>
      res_shift
  }
}

///|
/// `formant_postfilter`: reads `p.audio`, writes 240 samples at
/// `out[out_off..]`. */
fn g7231_formant_postfilter(
  p : G7231Channel,
  lpc : Array[Int32],
  out : Array[Int32],
  out_off : Int32,
) -> Unit {
  let filter_coef = Array::make(2 * g7231_lpc_order, 0)
  let filter_signal = Array::make(g7231_lpc_order + g7231_frame_len, 0)
  for k in 0..<g7231_lpc_order {
    p.audio[k] = p.fir_mem[k]
  }
  for k in 0..<g7231_lpc_order {
    filter_signal[k] = p.iir_mem[k]
  }
  let mut lpc_off = 0
  for j in 0..<g7231_subframes {
    let i = g7231_lpc_order + j * g7231_subframe_len
    for k in 0..<g7231_lpc_order {
      filter_coef[k] = (-lpc[lpc_off + k] * g7231_postfilter_tbl[k] + (1 << 14)) >>
        15
      filter_coef[g7231_lpc_order + k] = (
          -lpc[lpc_off + k] * g7231_postfilter_tbl[g7231_lpc_order + k] +
          (1 << 14)
        ) >>
        15
    }
    g7231_iir_filter(
      filter_coef,
      0,
      filter_coef,
      g7231_lpc_order,
      p.audio,
      i,
      filter_signal,
      i,
      1,
    )
    lpc_off += g7231_lpc_order
  }
  for k in 0..<g7231_lpc_order {
    p.fir_mem[k] = g7231_i16(p.audio[g7231_frame_len + k])
  }
  for k in 0..<g7231_lpc_order {
    p.iir_mem[k] = filter_signal[g7231_frame_len + k]
  }
  let mut buf_off = g7231_lpc_order
  let mut signal_off = g7231_lpc_order
  let mut dst_off = out_off
  for _i in 0..<g7231_subframes {
    let scale = g7231_scale_vector(
      out,
      dst_off,
      p.audio,
      buf_off,
      g7231_subframe_len,
    )
    let auto_corr0 = g7231_dot(
      out,
      dst_off,
      out,
      dst_off + 1,
      g7231_subframe_len - 1,
    )
    let auto_corr1 = g7231_dot(out, dst_off, out, dst_off, g7231_subframe_len)
    let mut temp = auto_corr1 >> 16
    if temp != 0 {
      temp = (auto_corr0 >> 2) / temp
    }
    p.reflection_coef = (3 * p.reflection_coef + temp + 2) >> 2
    let temp2 = (-p.reflection_coef >> 1) & -4
    for j in 0..<g7231_subframe_len {
      out[dst_off + j] = g7231_sat_dadd32(
          filter_signal[signal_off + j],
          (filter_signal[signal_off + j - 1] >> 16) * temp2,
        ) >>
        16
    }
    let temp3 = 2 * scale + 4
    let energy = if temp3 < 0 {
      g7231_clipl32(auto_corr1.to_int64() << -temp3)
    } else {
      auto_corr1 >> temp3
    }
    g7231_gain_scale(p, out, dst_off, energy)
    buf_off += g7231_subframe_len
    signal_off += g7231_subframe_len
    dst_off += g7231_subframe_len
  }
}

///|
/// `sid_gain_to_lsp_index`. */
fn g7231_sid_gain_to_lsp_index(gain : Int32) -> Int32 {
  if gain < 0x10 {
    gain << 6
  } else if gain < 0x20 {
    (gain - 8) << 7
  } else {
    (gain - 20) << 8
  }
}

///|
/// `cng_rand`: mutates the channel's CNG seed. */
fn g7231_cng_rand(p : G7231Channel, base : Int32) -> Int32 {
  p.cng_random_seed = (p.cng_random_seed * 521 + 259) & 0xFFFF
  ((p.cng_random_seed & 0x7FFF) * base) >> 15
}

///|
/// `estimate_sid_gain`. */
fn g7231_estimate_sid_gain(p : G7231Channel) -> Int32 {
  let mut shift = 16 - p.cur_gain * 2
  let t : Int32 = if shift > 0 {
    if p.sid_gain == 0 {
      0
    } else if shift >= 31 ||
      (p.sid_gain.reinterpret_as_uint() << shift).reinterpret_as_int() >> shift !=
      p.sid_gain {
      if p.sid_gain < 0 {
        -2147483648
      } else {
        2147483647
      }
    } else {
      p.sid_gain * (1 << shift)
    }
  } else if shift < -31 {
    if p.sid_gain < 0 {
      -1
    } else {
      0
    }
  } else {
    p.sid_gain >> -shift
  }
  let x = g7231_clipl32((t.to_int64() * g7231_cng_filt[0].to_int64()) >> 16)
  if x >= g7231_cng_bseg[2] {
    return 0x3F
  }
  let pair = if x >= g7231_cng_bseg[1] {
    (3, 4)
  } else {
    (if x >= g7231_cng_bseg[0] { 1 } else { 0 }, 3)
  }
  let seg = pair.0
  shift = pair.1
  let seg2 = g7231_min2(seg, 3)
  let mut val = 1 << shift
  let mut val_add = val >> 1
  for _i in 0..<shift {
    let mut t2 = seg * 32 + (val << seg2)
    t2 = t2 * t2
    if x >= t2 {
      val += val_add
    } else {
      val -= val_add
    }
    val_add = val_add >> 1
  }
  let t2 = seg * 32 + (val << seg2)
  let y = t2 * t2 - x
  if y <= 0 {
    let t3 = seg * 32 + ((val + 1) << seg2)
    let t4 = t3 * t3 - x
    val = (seg2 - 1) * 16 + val
    if t4 >= y {
      val += 1
    }
  } else {
    let t3 = seg * 32 + ((val - 1) << seg2)
    let t4 = t3 * t3 - x
    val = (seg2 - 1) * 16 + val
    if t4 >= y {
      val -= 1
    }
  }
  val
}

///|
/// `generate_noise`. */
fn g7231_generate_noise(p : G7231Channel) -> Unit {
  let off = Array::make(g7231_subframes, 0)
  let signs = Array::make(g7231_subframes / 2 * 11, 0)
  let pos = Array::make(g7231_subframes / 2 * 11, 0)
  let tmp = Array::make(g7231_subframe_len * 2, 0)
  p.pitch_lag[0] = g7231_cng_rand(p, 21) + 123
  p.pitch_lag[1] = g7231_cng_rand(p, 19) + 123
  for i in 0..<g7231_subframes {
    p.subframe[i].ad_cb_gain = g7231_cng_rand(p, 50) + 1
    p.subframe[i].ad_cb_lag = g7231_cng_acb_lag[i]
  }
  for i in 0..<(g7231_subframes / 2) {
    let mut t = g7231_cng_rand(p, 1 << 13)
    off[i * 2] = t & 1
    off[i * 2 + 1] = ((t >> 1) & 1) + g7231_subframe_len
    t = t >> 2
    for j in 0..<11 {
      signs[i * 11 + j] = ((t & 1) * 2 - 1) * (1 << 14)
      t = t >> 1
    }
  }
  let mut idx = 0
  for i in 0..<g7231_subframes {
    for j in 0..<(g7231_subframe_len / 2) {
      tmp[j] = j
    }
    let mut t = g7231_subframe_len / 2
    for _j in 0..<g7231_pulses[i] {
      let idx2 = g7231_cng_rand(p, t)
      pos[idx] = tmp[idx2] * 2 + off[i]
      t -= 1
      tmp[idx2] = tmp[t]
      idx += 1
    }
  }
  let mut vector_off = g7231_lpc_order
  for k in 0..<g7231_pitch_max {
    p.audio[vector_off + k] = p.exc_buf[k]
  }
  for i = 0; i < g7231_subframes; i = i + 2 {
    g7231_gen_acb_excitation(
      p.audio,
      vector_off,
      p.audio,
      vector_off,
      p.pitch_lag[i >> 1],
      p.subframe[i],
      p.cur_rate,
    )
    g7231_gen_acb_excitation(
      p.audio,
      vector_off + g7231_subframe_len,
      p.audio,
      vector_off + g7231_subframe_len,
      p.pitch_lag[i >> 1],
      p.subframe[i + 1],
      p.cur_rate,
    )
    let mut t = 0
    for j in 0..<(g7231_subframe_len * 2) {
      let v = p.audio[vector_off + j]
      t = t | (if v < 0 { -v } else { v })
    }
    t = g7231_min2(t, 0x7FFF)
    let shift : Int32 = if t == 0 {
      0
    } else {
      let s = -10 + g7231_log2(t)
      if s < -2 {
        -2
      } else {
        s
      }
    }
    let mut sum : Int64 = 0L
    if shift < 0 {
      for j in 0..<(g7231_subframe_len * 2) {
        let t2 = p.audio[vector_off + j] * (1 << -shift)
        sum += (t2 * t2).to_int64()
        tmp[j] = t2
      }
    } else {
      for j in 0..<(g7231_subframe_len * 2) {
        let t2 = p.audio[vector_off + j] >> shift
        sum += (t2 * t2).to_int64()
        tmp[j] = t2
      }
    }
    let mut b0 = 0
    for j in 0..<11 {
      b0 += tmp[pos[i / 2 * 11 + j]] * signs[i / 2 * 11 + j]
    }
    b0 = ((b0.to_int64() * 2 * 2979L + (1 << 29)) >> 30).to_int()
    let mut c = p.cur_gain * ((p.cur_gain * g7231_subframe_len) >> 5)
    if shift * 2 + 3 >= 0 {
      c = c >> (shift * 2 + 3)
    } else {
      c = c << -(shift * 2 + 3)
    }
    let diff = g7231_clipl32(sum << 1) - c
    c = ((diff.to_int64() * 2979L) >> 15).to_int()
    let delta = b0 * b0 * 2 - c
    let x0 = if delta <= 0 {
      -b0
    } else {
      let delta_sqrt = g7231_square_root(delta)
      let xa = delta_sqrt - b0
      let t3 = delta_sqrt + b0
      if (if t3 < 0 { -t3 } else { t3 }) < (if xa < 0 { -xa } else { xa }) {
        -t3
      } else {
        xa
      }
    }
    let mut x = x0
    let shift1 = shift + 1
    if shift1 < 0 {
      x = x >> -shift1
    } else {
      x = x * (1 << shift1)
    }
    x = g7231_clip(x, -10000, 10000)
    for j in 0..<11 {
      let idx2 = i / 2 * 11 + j
      p.audio[vector_off + pos[idx2]] = g7231_clip_int16(
        p.audio[vector_off + pos[idx2]] + ((x * signs[idx2]) >> 15),
      )
    }
    for k in 0..<(g7231_subframe_len * 2) {
      p.audio[vector_off + g7231_pitch_max + k] = p.audio[vector_off + k]
    }
    vector_off += g7231_subframe_len * 2
  }
  for k in 0..<g7231_pitch_max {
    p.exc_buf[k] = p.audio[g7231_lpc_order + g7231_frame_len + k]
  }
}

///|
/// `g723_1_decode_frame` for one channel, then interleave. Returns the
/// consumed byte count and, when a frame was produced, the interleaved s16
/// samples (`240 * channels` values). A packet shorter than the frame type
/// its first byte declares is skipped whole, like the C. */
pub fn G7231Decoder::decode_packet(
  self : G7231Decoder,
  data : Bytes,
) -> Result[(Int32, Array[Int32]?), String] {
  let buf_size = data.length()
  if buf_size == 0 {
    return Ok((0, None))
  }
  let dec_mode = data[0].to_int() & 3
  let channels = self.channels.to_int()
  let need = g7231_frame_size[dec_mode] * channels
  if buf_size < need {
    return Ok((buf_size, None))
  }
  let stride = buf_size / channels
  let outs : Array[Array[Int32]] = []
  for ch in 0..<channels {
    let p = self.ch[ch]
    let out = Array::make(g7231_frame_len, 0)
    let lpc = Array::make(g7231_subframes * g7231_lpc_order, 0)
    let mut bad_frame = false
    if not(
        g7231_unpack_bitstream(
          p,
          data[stride * ch:stride * ch + stride].to_owned(),
        ),
      ) {
      bad_frame = true
      if p.past_frame_type == g7231_active {
        p.cur_frame_type = g7231_active
      } else {
        p.cur_frame_type = g7231_untransmitted
      }
    }
    // The C's `audio` pointer for the postfilter path is the base of
    // `p->audio` — the LPC_ORDER offset already sits in the loop index.
    let mut audio_off = 0
    let mut audio_arr = p.audio
    if p.cur_frame_type == g7231_active {
      if not(bad_frame) {
        p.erased_frames = 0
      } else if p.erased_frames != 3 {
        p.erased_frames += 1
      }
      let cur_lsp = Array::make(g7231_lpc_order, 0)
      let acb_vector = Array::make(g7231_subframe_len, 0)
      g7231_inverse_quant(cur_lsp, p.prev_lsp, p.lsp_index, bad_frame)
      g7231_lsp_interpolate(lpc, cur_lsp, p.prev_lsp)
      for i in 0..<g7231_lpc_order {
        p.prev_lsp[i] = cur_lsp[i]
      }
      // Generate the excitation for the frame: copy the previous frame's
      // history into the excitation region.
      for k in 0..<g7231_pitch_max {
        p.exc_buf[g7231_exc_base + k] = p.exc_buf[k]
      }
      if p.erased_frames == 0 {
        let vector_ptr = g7231_pitch_max
        p.interp_gain = g7231_fixed_cb_gain[(
            p.subframe[2].amp_index + p.subframe[3].amp_index
          ) >>
          1]
        for i in 0..<g7231_subframes {
          let voff = vector_ptr + g7231_subframe_len * i
          // The C's local `vector[SUBFRAME_LEN]` can be written past its end
          // (offset up to 63) by malformed 5300-mode pulse positions; those
          // slots are never read back, so eight extra lanes replicate the
          // tolerated overflow without trapping.
          let fcb = Array::make(g7231_subframe_len + 8, 0)
          g7231_gen_fcb_excitation(
            fcb,
            p.subframe[i],
            p.cur_rate,
            p.pitch_lag[i >> 1],
            i,
          )
          for k in 0..<g7231_subframe_len {
            p.exc_buf[g7231_exc_base + voff + k] = fcb[k]
          }
          g7231_gen_acb_excitation(
            acb_vector,
            0,
            p.exc_buf,
            g7231_exc_base + g7231_subframe_len * i,
            p.pitch_lag[i >> 1],
            p.subframe[i],
            p.cur_rate,
          )
          for k in 0..<g7231_subframe_len {
            let v = g7231_clip_int16(p.exc_buf[g7231_exc_base + voff + k] * 2)
            p.exc_buf[g7231_exc_base + voff + k] = g7231_clip_int16(
              v + acb_vector[k],
            )
          }
        }
        let exc_eng : Ref[Int32] = Ref(0)
        let scale_eng : Ref[Int32] = Ref(0)
        p.interp_index = g7231_comp_interp_index(
          p,
          p.pitch_lag[1],
          exc_eng,
          scale_eng,
        )
        p.sid_gain = exc_eng.val
        p.cur_gain = scale_eng.val
        if self.postfilter {
          let ppfs : Array[G7231Ppf] = []
          for _i in 0..<g7231_subframes {
            ppfs.push(G7231Ppf::make())
          }
          let ppf = ppfs
          let mut i = g7231_pitch_max
          for j in 0..<g7231_subframes {
            g7231_comp_ppf_coeff(p, i, p.pitch_lag[j >> 1], ppf[j], p.cur_rate)
            i += g7231_subframe_len
          }
          for i2 in 0..<g7231_subframes {
            let i = i2 * g7231_subframe_len
            g7231_weighted_vector_sum(
              p.audio,
              g7231_lpc_order + i,
              p.exc_buf,
              g7231_exc_base + vector_ptr + i,
              p.exc_buf,
              g7231_exc_base + vector_ptr + i + ppf[i2].index,
              ppf[i2].sc_gain,
              ppf[i2].opt_gain,
              1 << 14,
              15,
              g7231_subframe_len,
            )
          }
        } else {
          audio_arr = p.exc_buf
          audio_off = g7231_exc_base + g7231_pitch_max - g7231_lpc_order
        }
        for k in 0..<g7231_pitch_max {
          p.exc_buf[k] = p.exc_buf[g7231_exc_base + g7231_frame_len + k]
        }
      } else {
        p.interp_gain = (p.interp_gain * 3 + 2) >> 2
        if p.erased_frames == 3 {
          for k in 0..<(g7231_frame_len + g7231_pitch_max) {
            p.exc_buf[g7231_exc_base + k] = 0
          }
          for k in 0..<g7231_pitch_max {
            p.exc_buf[k] = 0
          }
          // Mute: zero the synthesis input itself, for every channel. The
          // synthesis below then only decays its filter memory (FFmpeg
          // 9.0.3; 9.0.2 zeroed the output plane 0 and let stale `p->audio`
          // drive the synthesis).
          for k in g7231_lpc_order..<(g7231_lpc_order + g7231_frame_len) {
            p.audio[k] = 0
          }
        } else {
          let buf_off = g7231_lpc_order
          let seed : Ref[Int32] = Ref(p.random_seed)
          g7231_residual_interp(
            p.exc_buf,
            p.audio,
            buf_off,
            p.interp_index,
            p.interp_gain,
            seed,
          )
          p.random_seed = seed.val
          for k in 0..<g7231_pitch_max {
            p.exc_buf[k] = p.audio[buf_off +
              (g7231_frame_len - g7231_pitch_max) +
              k]
          }
        }
      }
      p.cng_random_seed = g7231_cng_random_seed
    } else {
      if p.cur_frame_type == g7231_sid {
        p.sid_gain = g7231_sid_gain_to_lsp_index(p.subframe[0].amp_index)
        g7231_inverse_quant(p.sid_lsp, p.prev_lsp, p.lsp_index, false)
      } else if p.past_frame_type == g7231_active {
        p.sid_gain = g7231_estimate_sid_gain(p)
      }
      if p.past_frame_type == g7231_active {
        p.cur_gain = p.sid_gain
      } else {
        p.cur_gain = (p.cur_gain * 7 + p.sid_gain) >> 3
      }
      g7231_generate_noise(p)
      g7231_lsp_interpolate(lpc, p.sid_lsp, p.prev_lsp)
      for i in 0..<g7231_lpc_order {
        p.prev_lsp[i] = p.sid_lsp[i]
      }
    }
    p.past_frame_type = p.cur_frame_type
    for k in 0..<g7231_lpc_order {
      p.audio[k] = p.synth_mem[k]
    }
    for j in 0..<g7231_subframes {
      let i = g7231_lpc_order + j * g7231_subframe_len
      g7231_lp_synthesis_filter(
        p.audio,
        i,
        lpc,
        j * g7231_lpc_order,
        audio_arr,
        audio_off + i,
        g7231_subframe_len,
        g7231_lpc_order,
        1,
        1 << 12,
      )
    }
    for k in 0..<g7231_lpc_order {
      p.synth_mem[k] = p.audio[g7231_frame_len + k]
    }
    if self.postfilter {
      g7231_formant_postfilter(p, lpc, out, 0)
    } else {
      for i in 0..<g7231_frame_len {
        out[i] = g7231_clip_int16(2 * p.audio[g7231_lpc_order + i])
      }
    }
    outs.push(out)
  }
  let pcm : Array[Int32] = []
  for i in 0..<g7231_frame_len {
    for c in 0..<channels {
      pcm.push(outs[c][i])
    }
  }
  Ok((need, Some(pcm)))
}
