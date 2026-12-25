///|
/// MoonBit port of the Apple ProRes decoder from FFmpeg 9.0.3
/// `libavcodec/proresdec.c`, `libavcodec/proresdec.h`, `libavcodec/proresdsp.c`,
/// `libavcodec/proresdsp.h`, `libavcodec/proresdata.c`,
/// `libavcodec/proresdata.h` and `libavcodec/simple_idct_template.c`
/// (LGPL-2.1-or-later).
/// Copyright (c) 2010-2011 Maxim Poliakovski, Elvis Presley, Michael Niedermayer.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Kept under patented/ rather than restricted/: Apple runs a separate ProRes
/// licensing and certification program and lists unauthorized implementations
/// as unsupported. This package therefore stays outside the default restricted
/// snapshot. The decoder handles the standard intra ProRes bitstream (Proxy,
/// LT, Standard, HQ, 4444 and 4444 XQ): 10-bit 4:2:2 / 4:4:4, 12-bit
/// 4:2:2 / 4:4:4, 8-bit and 16-bit alpha, progressive and interlaced fields.
/// ProRes RAW is intentionally not included.

///|
pub struct ProresFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  data : Bytes
}

///|
pub struct ProresDecoder {
  bit_depth : Int32
}

///|
pub fn ProresDecoder::new(bit_depth~ : Int32 = 10) -> ProresDecoder {
  { bit_depth, }
}

///|
pub fn ProresDecoder::bit_depth(self : ProresDecoder) -> Int32 {
  self.bit_depth
}

///|
fn pr_dc_codebook(idx : Int32) -> Int32 {
  match idx {
    0 => 0x04
    1 => 0x28
    2 => 0x28
    3 => 0x4D
    4 => 0x4D
    5 => 0x70
    _ => 0x70
  }
}

///|
fn pr_run_to_cb(idx : Int32) -> Int32 {
  match idx {
    0 => 0x06
    1 => 0x06
    2 => 0x05
    3 => 0x05
    4 => 0x04
    5 => 0x29
    6 => 0x29
    7 => 0x29
    8 => 0x29
    9 => 0x28
    10 => 0x28
    11 => 0x28
    12 => 0x28
    13 => 0x28
    14 => 0x28
    _ => 0x4C
  }
}

///|
fn pr_lev_to_cb(idx : Int32) -> Int32 {
  match idx {
    0 => 0x04
    1 => 0x0A
    2 => 0x05
    3 => 0x06
    4 => 0x04
    5 => 0x28
    6 => 0x28
    7 => 0x28
    8 => 0x28
    _ => 0x4C
  }
}

///|
fn pr_min(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn pr_rb16(data : Bytes, off : Int32) -> Int32 {
  (data[off.to_int()].to_int() << 8) | data[(off + 1).to_int()].to_int()
}

///|
fn pr_rb32(data : Bytes, off : Int32) -> Int32 {
  (data[off.to_int()].to_int() << 24) |
  (data[(off + 1).to_int()].to_int() << 16) |
  (data[(off + 2).to_int()].to_int() << 8) |
  data[(off + 3).to_int()].to_int()
}

///|
fn pr_ilog2_pow2(v : Int32) -> Int32 {
  let mut n = 0
  let mut x = v
  while x > 1 {
    x = x >> 1
    n += 1
  }
  n
}

///|
/// MSB-first bit reader matching `GetBitContext`'s unchecked 32-bit cache for
/// ProRes codewords plus the zero-padded safe reader used by alpha unpacking.
priv struct PrBitReader {
  data : Bytes
  base : Int32
  size_bits : Int32
  mut index : Int32
  mut failed : Bool
}

///|
fn PrBitReader::new(
  data : Bytes,
  base : Int32,
  byte_len : Int32,
) -> PrBitReader {
  { data, base, size_bits: byte_len * 8, index: 0, failed: false, }
}

///|
fn PrBitReader::byte_at(self : PrBitReader, rel : Int32) -> Int32 {
  let pos = self.base + rel
  if pos < 0 || pos >= self.data.length() {
    0
  } else {
    self.data[pos.to_int()].to_int()
  }
}

///|
/// Equivalent to `UPDATE_CACHE_32`: the next 32 bits starting at absolute bit
/// position `bit_index`, big-endian, with bytes beyond the packet zeroed.
fn PrBitReader::fetch32_at(self : PrBitReader, bit_index : Int32) -> Int32 {
  let byte_index = bit_index >> 3
  let bit_off = bit_index & 7
  let mut w : Int64 = 0
  for j in 0..<8 {
    w = (w << 8) | self.byte_at(byte_index + j).to_int64()
  }
  let shifted = w << bit_off >> 32
  shifted.to_int()
}

///|
fn PrBitReader::show_ubits(self : PrBitReader, n : Int32) -> Int32 {
  if n <= 0 {
    return 0
  }
  let cache = self.fetch32_at(self.index)
  if n >= 32 {
    cache
  } else {
    (cache.reinterpret_as_uint() >> (32 - n)).reinterpret_as_int()
  }
}

///|
fn PrBitReader::advance(self : PrBitReader, n : Int32) -> Unit {
  let max_index = self.size_bits + 8
  let next = self.index + n
  self.index = if next > max_index { max_index } else { next }
}

///|
fn PrBitReader::get_bits1(self : PrBitReader) -> Int32 {
  if self.index >= self.size_bits {
    self.advance(1)
    return 0
  }
  let v = self.show_ubits(1)
  self.advance(1)
  v
}

///|
fn PrBitReader::get_bits(self : PrBitReader, n : Int32) -> Int32 {
  if n <= 0 {
    return 0
  }
  if self.index >= self.size_bits {
    self.advance(n)
    return 0
  }
  let v = self.show_ubits(n)
  self.advance(n)
  v
}

///|
/// `DECODE_CODEWORD` from `proresdec.c`.
fn PrBitReader::decode_codeword(self : PrBitReader, codebook : Int32) -> Int32 {
  let switch_bits = codebook & 3
  let rice_order = codebook >> 5
  let exp_order = (codebook >> 2) & 7
  let cache = self.fetch32_at(self.index)
  let q = if cache == 0 { 31 } else { cache.clz() }
  if q > switch_bits {
    let bits = exp_order - switch_bits + (q << 1)
    if bits > 31 {
      self.failed = true
      return 0
    }
    let val = self.show_ubits(bits) -
      (1 << exp_order) +
      ((switch_bits + 1) << rice_order)
    self.advance(bits)
    val
  } else if rice_order != 0 {
    self.advance(q + 1)
    let val = (q << rice_order) + self.show_ubits(rice_order)
    self.advance(rice_order)
    val
  } else {
    let val = q
    self.advance(q + 1)
    val
  }
}

///|
fn pr_to_signed16(x : Int32) -> Int32 {
  pr_wrap_s16((x >> 1) ^ -(x & 1))
}

///|
fn pr_decode_dc(
  gb : PrBitReader,
  out : FixedArray[Int16],
  blocks_per_slice : Int32,
) -> Bool {
  let mut code = gb.decode_codeword(0xB8)
  if gb.failed {
    return false
  }
  let mut prev = pr_to_signed16(code)
  out[0] = Int16::from_int(prev)
  let mut off = 64
  let mut sign = 0
  code = 5
  for _i in 1..<blocks_per_slice {
    code = gb.decode_codeword(pr_dc_codebook(pr_min(code, 6)))
    if gb.failed {
      return false
    }
    if code != 0 {
      sign = sign ^ -(code & 1)
    } else {
      sign = 0
    }
    prev = pr_wrap_s16(prev + (((code + 1) >> 1) ^ sign) - sign)
    out[off.to_int()] = Int16::from_int(prev)
    off += 64
  }
  true
}

///|
fn pr_decode_ac(
  gb : PrBitReader,
  out : FixedArray[Int16],
  blocks_per_slice : Int32,
  scan : FixedArray[Int32],
) -> Bool {
  let log2_block_count = pr_ilog2_pow2(blocks_per_slice)
  let mut run = 4
  let mut level = 2
  let max_coeffs = 64 << log2_block_count
  let block_mask = blocks_per_slice - 1
  let mut pos = block_mask
  while true {
    let bits_left = gb.size_bits - gb.index
    if bits_left <= 0 || (bits_left < 32 && gb.show_ubits(bits_left) == 0) {
      break
    }
    run = gb.decode_codeword(pr_run_to_cb(pr_min(run, 15)))
    if gb.failed {
      return false
    }
    pos = pos + run + 1
    if pos >= max_coeffs {
      return false
    }
    level = gb.decode_codeword(pr_lev_to_cb(pr_min(level, 9)))
    if gb.failed {
      return false
    }
    level = level + 1
    let coeff_idx = pos >> log2_block_count
    let sign = if gb.get_bits1() != 0 { -1 } else { 0 }
    let val = (level ^ sign) - sign
    let block_idx = (pos & block_mask) << 6
    let scan_idx = scan[coeff_idx.to_int()]
    out[(block_idx + scan_idx).to_int()] = Int16::from_int(val)
  }
  true
}

///|
fn pr_alpha_shift(
  alpha_val : Int32,
  num_bits : Int32,
  precision : Int32,
) -> Int32 {
  if num_bits == 16 {
    if precision == 10 {
      alpha_val >> 6
    } else {
      alpha_val >> 4
    }
  } else if precision == 10 {
    (alpha_val << 2) | (alpha_val >> 6)
  } else {
    (alpha_val << 4) | (alpha_val >> 4)
  }
}

///|
/// `unpack_alpha` from `proresdec.c` (used for ProRes 4444 alpha planes).
fn pr_unpack_alpha(
  gb : PrBitReader,
  dst : FixedArray[Int32],
  num_coeffs : Int32,
  num_bits : Int32,
  precision : Int32,
) -> Unit {
  let mask = (1 << num_bits) - 1
  let mut idx = 0
  let mut alpha_val = mask
  while idx < num_coeffs {
    let mut more = true
    while more && idx < num_coeffs {
      let val = if gb.get_bits1() != 0 {
        gb.get_bits(num_bits)
      } else {
        let raw = gb.get_bits(if num_bits == 16 { 7 } else { 4 })
        let sign = raw & 1
        let mut v = (raw + 2) >> 1
        if sign != 0 {
          v = -v
        }
        v
      }
      alpha_val = (alpha_val + val) & mask
      dst[idx.to_int()] = pr_alpha_shift(alpha_val, num_bits, precision)
      idx += 1
      if idx >= num_coeffs {
        more = false
      } else {
        more = gb.size_bits - gb.index > 0 && gb.get_bits1() != 0
      }
    }
    if idx >= num_coeffs {
      break
    }
    let mut run = gb.get_bits(4)
    if run == 0 {
      run = gb.get_bits(11)
    }
    if idx + run > num_coeffs {
      run = num_coeffs - idx
    }
    let shifted = pr_alpha_shift(alpha_val, num_bits, precision)
    for _i in 0..<run.to_int() {
      dst[idx.to_int()] = shifted
      idx += 1
    }
  }
}

///|
priv struct PrSliceLayout {
  width : Int32
  height : Int32
  bits : Int32
  alpha_info : Int32
  frame_type : Int32
  is444 : Bool
  has_alpha : Bool
  y_data : Array[Byte]
  u_data : Array[Byte]
  v_data : Array[Byte]
  a_data : Array[Byte]
}

///|
fn pr_put_plane_block(
  block : FixedArray[Int16],
  qmat : FixedArray[Int16],
  layout : PrSliceLayout,
  dst : Array[Byte],
  plane_w : Int32,
  x0 : Int32,
  y0 : Int32,
  row_step : Int32,
) -> Unit {
  pr_idct_put(
    block,
    qmat,
    layout.bits,
    dst,
    plane_w,
    layout.height,
    x0,
    y0,
    row_step,
  )
}

///|
fn pr_decode_slice_luma(
  gb : PrBitReader,
  qmat : FixedArray[Int16],
  mb_count : Int32,
  layout : PrSliceLayout,
  base_x : Int32,
  base_y : Int32,
  row_step : Int32,
) -> Bool {
  let blocks_per_slice = mb_count << 2
  let blocks = FixedArray::makei(blocks_per_slice.to_int() * 64, _ => {
    Int16::from_int(0)
  })
  let scan = if layout.frame_type == 0 {
    pr_scan_progressive()
  } else {
    pr_scan_interlaced()
  }
  if !pr_decode_dc(gb, blocks, blocks_per_slice) {
    return false
  }
  if !pr_decode_ac(gb, blocks, blocks_per_slice, scan) {
    return false
  }
  let mut block_off = 0
  for mb in 0..<mb_count {
    let bx = base_x + (mb << 4)
    let by = base_y
    pr_put_plane_block(
      pr_slice_block(blocks, block_off),
      qmat,
      layout,
      layout.y_data,
      layout.width,
      bx,
      by,
      row_step,
    )
    pr_put_plane_block(
      pr_slice_block(blocks, block_off + 64),
      qmat,
      layout,
      layout.y_data,
      layout.width,
      bx + 8,
      by,
      row_step,
    )
    pr_put_plane_block(
      pr_slice_block(blocks, block_off + 128),
      qmat,
      layout,
      layout.y_data,
      layout.width,
      bx,
      by + 8 * row_step,
      row_step,
    )
    pr_put_plane_block(
      pr_slice_block(blocks, block_off + 192),
      qmat,
      layout,
      layout.y_data,
      layout.width,
      bx + 8,
      by + 8 * row_step,
      row_step,
    )
    block_off += 256
  }
  true
}

///|
/// A per-block copy is acceptable here only for clarity; IDCT mutates the
/// block in place, so FFmpeg's block array mutates too but never re-reads it.
/// Keeping a fresh 64-entry slice lets us reuse the single shared helper.
fn pr_slice_block(blocks : FixedArray[Int16], off : Int32) -> FixedArray[Int16] {
  let out = FixedArray::makei(64, _ => Int16::from_int(0))
  for i in 0..<64 {
    out[i] = blocks[(off + i).to_int()]
  }
  out
}

///|
fn pr_decode_slice_chroma(
  gb : PrBitReader,
  qmat : FixedArray[Int16],
  mb_count : Int32,
  log2_blocks_per_mb : Int32,
  layout : PrSliceLayout,
  dst : Array[Byte],
  plane_w : Int32,
  base_x : Int32,
  base_y : Int32,
  row_step : Int32,
) -> Bool {
  let blocks_per_slice = mb_count << log2_blocks_per_mb
  let blocks = FixedArray::makei(blocks_per_slice.to_int() * 64, _ => {
    Int16::from_int(0)
  })
  let scan = if layout.frame_type == 0 {
    pr_scan_progressive()
  } else {
    pr_scan_interlaced()
  }
  if gb.size_bits != 0 {
    if !pr_decode_dc(gb, blocks, blocks_per_slice) {
      return false
    }
    if !pr_decode_ac(gb, blocks, blocks_per_slice, scan) {
      return false
    }
  }
  let mb_x_step = if layout.is444 { 16 } else { 8 }
  let mut block_off = 0
  for mb in 0..<mb_count {
    for j in 0..<log2_blocks_per_mb {
      let bx = base_x + mb * mb_x_step + (j << 3)
      pr_put_plane_block(
        pr_slice_block(blocks, block_off),
        qmat,
        layout,
        dst,
        plane_w,
        bx,
        base_y,
        row_step,
      )
      pr_put_plane_block(
        pr_slice_block(blocks, block_off + 64),
        qmat,
        layout,
        dst,
        plane_w,
        bx,
        base_y + 8 * row_step,
        row_step,
      )
      block_off += 128
    }
  }
  true
}

///|
fn pr_decode_slice_alpha(
  gb : PrBitReader,
  mb_count : Int32,
  layout : PrSliceLayout,
  base_x : Int32,
  base_y : Int32,
  row_step : Int32,
) -> Unit {
  let num_coeffs = mb_count << 8
  let samples = FixedArray::makei(num_coeffs.to_int(), _ => 0)
  let num_bits = if layout.alpha_info == 2 { 16 } else { 8 }
  pr_unpack_alpha(gb, samples, num_coeffs, num_bits, layout.bits)
  let row_width = mb_count << 4
  let visible_rows = if 16 < layout.height - base_y {
    16
  } else if layout.height - base_y > 0 {
    layout.height - base_y
  } else {
    0
  }
  let mut src : Int32 = 0
  for y in 0..<visible_rows {
    let py = base_y + y * row_step
    if py < layout.height {
      let max_x = if row_width < layout.width - base_x {
        row_width
      } else {
        layout.width - base_x
      }
      for x in 0..<max_x {
        let v = samples[(src + x).to_int()] & 0xFFFF
        let off = ((py * layout.width + base_x + x) << 1).to_int()
        layout.a_data[off] = (v & 0xFF).to_byte()
        layout.a_data[off + 1] = ((v >> 8) & 0xFF).to_byte()
      }
    }
    src += row_width
  }
}

///|
fn pr_decode_slice(
  packet : Bytes,
  slice_off : Int32,
  slice_size : Int32,
  mb_x : Int32,
  mb_y : Int32,
  mb_count : Int32,
  qmat_luma : FixedArray[Int16],
  qmat_chroma : FixedArray[Int16],
  layout : PrSliceLayout,
  top_field_first : Bool,
  first_field : Bool,
) -> Result[Unit, String] {
  if slice_size < 6 {
    return Err("prores: slice too small")
  }
  let hdr_size = packet[slice_off.to_int()].to_int() >> 3
  if hdr_size <= 0 || hdr_size > slice_size {
    return Err("prores: invalid slice header")
  }
  let mut qscale = packet[(slice_off + 1).to_int()].to_int()
  if qscale < 1 {
    qscale = 1
  } else if qscale > 224 {
    qscale = 224
  }
  if qscale > 128 {
    qscale = (qscale - 96) << 2
  }
  let y_size = pr_rb16(packet, slice_off + 2)
  let u_size = pr_rb16(packet, slice_off + 4)
  let mut v_size = slice_size - y_size - u_size - hdr_size
  if hdr_size > 7 {
    if slice_size < 8 {
      return Err("prores: truncated slice header")
    }
    v_size = pr_rb16(packet, slice_off + 6)
  }
  let a_size = slice_size - y_size - u_size - v_size - hdr_size
  if y_size < 0 ||
    u_size < 0 ||
    v_size < 0 ||
    a_size < 0 ||
    hdr_size + y_size + u_size + v_size > slice_size {
    return Err("prores: invalid plane data size")
  }
  let scaled_luma = FixedArray::makei(64, i => {
    Int16::from_int(Int16::from_int(qmat_luma[i].to_int() * qscale).to_int())
  })
  let scaled_chroma = FixedArray::makei(64, i => {
    Int16::from_int(Int16::from_int(qmat_chroma[i].to_int() * qscale).to_int())
  })
  let payload = slice_off + hdr_size
  let row_step = if layout.frame_type == 0 { 1 } else { 2 }
  let add_line = layout.frame_type != 0 && first_field != top_field_first
  let field_line = if add_line { 1 } else { 0 }
  let base_y = (mb_y << 4) * row_step + field_line
  let luma_x = mb_x << 4
  let chroma_x = mb_x << (if layout.is444 { 4 } else { 3 })
  let log2_chroma = if layout.is444 { 2 } else { 1 }
  let gb_y = PrBitReader::new(packet, payload, y_size)
  if !pr_decode_slice_luma(
      gb_y, scaled_luma, mb_count, layout, luma_x, base_y, row_step,
    ) {
    return Err("prores: invalid luma slice")
  }
  let gb_u = PrBitReader::new(packet, payload + y_size, u_size)
  if !pr_decode_slice_chroma(
      gb_u,
      scaled_chroma,
      mb_count,
      log2_chroma,
      layout,
      layout.u_data,
      if layout.is444 {
        layout.width
      } else {
        layout.width >> 1
      },
      chroma_x,
      base_y,
      row_step,
    ) {
    return Err("prores: invalid u slice")
  }
  let gb_v = PrBitReader::new(packet, payload + y_size + u_size, v_size)
  if !pr_decode_slice_chroma(
      gb_v,
      scaled_chroma,
      mb_count,
      log2_chroma,
      layout,
      layout.v_data,
      if layout.is444 {
        layout.width
      } else {
        layout.width >> 1
      },
      chroma_x,
      base_y,
      row_step,
    ) {
    return Err("prores: invalid v slice")
  }
  if layout.has_alpha && a_size > 0 {
    let gb_a = PrBitReader::new(
      packet,
      payload + y_size + u_size + v_size,
      a_size,
    )
    pr_decode_slice_alpha(gb_a, mb_count, layout, luma_x, base_y, row_step)
  }
  Ok(())
}

///|
/// Decode one picture header at `pic_off` and all of its slices. Returns the
/// `pic_data_size` used to advance to a possible second field.
fn pr_decode_picture(
  packet : Bytes,
  pic_off : Int32,
  layout : PrSliceLayout,
  qmat_luma : FixedArray[Int16],
  qmat_chroma : FixedArray[Int16],
  top_field_first : Bool,
  first_field : Bool,
) -> Result[Int32, String] {
  let buf_size = packet.length() - pic_off
  if buf_size < 8 {
    return Err("prores: truncated picture header")
  }
  let hdr_size = packet[pic_off.to_int()].to_int() >> 3
  if hdr_size < 8 || hdr_size > buf_size {
    return Err("prores: wrong picture header size")
  }
  let pic_data_size = pr_rb32(packet, pic_off + 1)
  if pic_data_size < 0 || pic_data_size > buf_size {
    return Err("prores: wrong picture data size")
  }
  let log2_w = packet[(pic_off + 7).to_int()].to_int() >> 4
  let log2_h = packet[(pic_off + 7).to_int()].to_int() & 0xF
  if log2_w > 3 || log2_h != 0 {
    return Err("prores: unsupported slice resolution")
  }
  let slice_mb_width = 1 << log2_w
  let mb_width = (layout.width + 15) >> 4
  let mb_height = if layout.frame_type != 0 {
    (layout.height + 31) >> 5
  } else {
    (layout.height + 15) >> 4
  }
  let slices_per_row = (mb_width >> log2_w) +
    (mb_width & (slice_mb_width - 1)).popcnt()
  let slice_count = mb_height * slices_per_row
  if slice_count <= 0 {
    return Err("prores: empty slice table")
  }
  if hdr_size + slice_count * 2 > buf_size {
    return Err("prores: wrong slice count")
  }
  let index_ptr = pic_off + hdr_size
  let mut data_ptr = index_ptr + slice_count * 2
  let packet_end = pic_off + buf_size
  let mut slice_mb_count = slice_mb_width
  let mut mb_x = 0
  let mut mb_y = 0
  for i in 0..<slice_count.to_int() {
    let slice_size = pr_rb16(packet, index_ptr + i * 2)
    if slice_size < 6 {
      return Err("prores: wrong slice data size")
    }
    if data_ptr + slice_size > packet_end {
      return Err("prores: slice out of bounds")
    }
    while mb_width - mb_x < slice_mb_count {
      slice_mb_count = slice_mb_count >> 1
    }
    match
      pr_decode_slice(
        packet, data_ptr, slice_size, mb_x, mb_y, slice_mb_count, qmat_luma, qmat_chroma,
        layout, top_field_first, first_field,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    data_ptr += slice_size
    mb_x += slice_mb_count
    if mb_x == mb_width {
      slice_mb_count = slice_mb_width
      mb_x = 0
      mb_y += 1
    }
  }
  if mb_x != 0 || mb_y != mb_height {
    return Err("prores: wrong macroblock count")
  }
  Ok(pic_data_size)
}

///|
fn pr_parse_frame_header(
  packet : Bytes,
) -> Result[
  (
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Int32,
    Bool,
    Bool,
    FixedArray[Int16],
    FixedArray[Int16],
  ),
  String,
] {
  let data_size = packet.length() - 8
  if data_size < 20 {
    return Err("prores: truncated frame header")
  }
  let hdr_size = pr_rb16(packet, 8)
  if hdr_size > data_size || hdr_size < 20 {
    return Err("prores: wrong frame header size")
  }
  let version = pr_rb16(packet, 10)
  if version > 1 {
    return Err("prores: unsupported version")
  }
  let width = pr_rb16(packet, 16)
  let height = pr_rb16(packet, 18)
  if width <= 0 || height <= 0 || width > 16384 || height > 16384 {
    return Err("prores: invalid dimensions")
  }
  let b12 = packet[20].to_int()
  let frame_type = (b12 >> 2) & 3
  let alpha_info = packet[25].to_int() & 0xF
  if alpha_info > 2 {
    return Err("prores: invalid alpha mode")
  }
  let flags = packet[27].to_int()
  let qmat_luma = FixedArray::makei(64, _ => Int16::from_int(0))
  let qmat_chroma = FixedArray::makei(64, _ => Int16::from_int(0))
  let mut ptr = 28
  if (flags & 2) != 0 {
    if ptr + 64 > packet.length() {
      return Err("prores: header truncated (luma qmat)")
    }
    for i in 0..<64 {
      qmat_luma[i] = Int16::from_int(packet[(ptr + i).to_int()].to_int())
    }
    ptr += 64
  } else {
    for i in 0..<64 {
      qmat_luma[i] = Int16::from_int(4)
    }
  }
  if (flags & 1) != 0 {
    if ptr + 64 > packet.length() {
      return Err("prores: header truncated (chroma qmat)")
    }
    for i in 0..<64 {
      qmat_chroma[i] = Int16::from_int(packet[(ptr + i).to_int()].to_int())
    }
  } else {
    for i in 0..<64 {
      qmat_chroma[i] = qmat_luma[i]
    }
  }
  let is444 = (b12 & 0xC0) == 0xC0
  let top_field_first = frame_type == 1
  Ok(
    (
      hdr_size,
      width,
      height,
      frame_type,
      alpha_info,
      if is444 {
        0
      } else {
        1
      },
      is444,
      top_field_first,
      qmat_luma,
      qmat_chroma,
    ),
  )
}

///|
fn pr_pix_fmt(is444 : Bool, has_alpha : Bool, bit_depth : Int32) -> String {
  let base = if bit_depth == 10 {
    if is444 {
      "yuv444p10le"
    } else {
      "yuv422p10le"
    }
  } else if is444 {
    "yuv444p12le"
  } else {
    "yuv422p12le"
  }
  if has_alpha {
    // Insert the alpha marker after "yuv".
    let alpha_base = if bit_depth == 10 {
      if is444 {
        "yuva444p10le"
      } else {
        "yuva422p10le"
      }
    } else if is444 {
      "yuva444p12le"
    } else {
      "yuva422p12le"
    }
    alpha_base
  } else {
    base
  }
}

///|
fn pr_decode_packet(
  self : ProresDecoder,
  packet : Bytes,
) -> Result[Array[ProresFrame], String] {
  if packet.length() < 28 {
    return Err("prores: invalid frame header")
  }
  if packet[4].to_int() != 0x69 ||
    packet[5].to_int() != 0x63 ||
    packet[6].to_int() != 0x70 ||
    packet[7].to_int() != 0x66 {
    return Err("prores: missing icpf frame magic")
  }
  if self.bit_depth != 10 && self.bit_depth != 12 {
    return Err("prores: bit depth must be 10 or 12")
  }
  let (
    hdr_size,
    width,
    height,
    frame_type,
    alpha_info,
    log2_chroma_w,
    is444,
    top_field_first,
    qmat_luma,
    qmat_chroma,
  ) = match pr_parse_frame_header(packet) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let has_alpha = alpha_info != 0
  let cw = if is444 { width } else { width >> 1 }
  let y_data : Array[Byte] = Array::make((width * height * 2).to_int(), b'\x00')
  let u_data : Array[Byte] = Array::make((cw * height * 2).to_int(), b'\x00')
  let v_data : Array[Byte] = Array::make((cw * height * 2).to_int(), b'\x00')
  let a_data : Array[Byte] = Array::make(
    (if has_alpha { width * height * 2 } else { 0 }).to_int(),
    b'\x00',
  )
  let layout : PrSliceLayout = {
    width,
    height,
    bits: self.bit_depth,
    alpha_info,
    frame_type,
    is444,
    has_alpha,
    y_data,
    u_data,
    v_data,
    a_data,
  }
  let mut pic_off = 8 + hdr_size
  let first_size = match
    pr_decode_picture(
      packet, pic_off, layout, qmat_luma, qmat_chroma, top_field_first, true,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  pic_off += first_size
  if frame_type != 0 && pic_off < packet.length() {
    match
      pr_decode_picture(
        packet, pic_off, layout, qmat_luma, qmat_chroma, top_field_first, false,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let total = layout.y_data.length() +
    layout.u_data.length() +
    layout.v_data.length() +
    layout.a_data.length()
  let out : Array[Byte] = Array::make(total, b'\x00')
  let mut p = 0
  for plane in [layout.y_data, layout.u_data, layout.v_data, layout.a_data] {
    for b in plane {
      out[p.to_int()] = b
      p += 1
    }
  }
  Ok([
    {
      width,
      height,
      pix_fmt: pr_pix_fmt(is444, has_alpha, self.bit_depth),
      bit_depth: self.bit_depth,
      log2_chroma_w,
      log2_chroma_h: 0,
      has_chroma: true,
      data: Bytes::from_array(out),
    },
  ])
}

///|
/// Decode one ProRes packet (one progressive frame, or both fields of an
/// interlaced packet already interleaved into one frame).
pub fn ProresDecoder::decode(
  self : ProresDecoder,
  packet : Bytes,
) -> Result[Array[ProresFrame], String] {
  pr_decode_packet(self, packet)
}
