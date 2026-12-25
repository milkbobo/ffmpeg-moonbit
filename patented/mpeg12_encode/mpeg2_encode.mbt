// Ported from FFmpeg libavcodec/mpeg12enc.c, mpeg12data.c and mpegvideo_enc.c:
// Copyright (c) 2000,2001 Fabrice Bellard
// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
//
// This file is part of FFmpeg.
//
// FFmpeg is free software; you can redistribute it and/or
// modify it under the terms of the GNU Lesser General Public
// License as published by the Free Software Foundation; either
// version 2.1 of the License, or (at your option) any later version.
//
// FFmpeg is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
// Lesser General Public License for more details.
//
// Distributed without warranty.
// LGPL-2.1-or-later. See LICENSE.md.

///|
/// MPEG-2 video encoder with I and P pictures.
///
/// Scope: 8-bit 4:2:0 progressive frame pictures, MPEG-2 Main Profile
/// sequence/picture extensions, default quantiser matrices and linear
/// quantiser scale. I pictures are intra-coded; P pictures use the previous
/// reconstructed picture with zero motion vectors, skipped macroblocks and
/// intra macroblock refresh. It writes a valid MPEG-2 elementary stream that
/// FFmpeg's `mpeg2video` decoder and this repository's `Mpeg12Decoder` decode.
/// B pictures, motion estimation (non-zero motion vectors), 4:2:2/4:4:4,
/// interlaced coding and custom quantiser matrices are not implemented.
///
/// The forward DCT is a double-precision 8x8 transform; quantisation follows
/// FFmpeg's `dct_quantize_c` scaling (16 * F / (q * W), with the DC level
/// carried separately as F(0,0)/8), using the tables in
/// `mpeg12_encode_tables.mbt`.

///|
pub struct Mpeg2Encoder {
  width : Int
  height : Int
  mb_width : Int
  mb_height : Int
  mut aspect_ratio : Int
  mut frame_rate_code : Int
  mut quantiser_scale_code : Int
  mut temporal_reference : Int
  mut has_ref : Bool
  mut ref_y : Array[Int]
  mut ref_u : Array[Int]
  mut ref_v : Array[Int]
}

///|
pub fn Mpeg2Encoder::new(width : Int, height : Int) -> Mpeg2Encoder raise {
  if width <= 0 || height <= 0 || width > 4095 || height > 4095 {
    fail("Mpeg2Encoder: width and height must be in 1..=4095")
  }
  let mb_width = (width + 15) / 16
  let mb_height = (height + 15) / 16
  // Main Profile @ Main Level covers up to 720x576 (1620 macroblocks per
  // frame, 4:2:0). Larger pictures are signalled as Main Profile @ High
  // Level (level_id 4) so the sequence header stays honest; the practical
  // ceiling here is 8192 macroblocks per picture (about 1920x1088).
  if mb_width * mb_height > 8192 {
    fail("Mpeg2Encoder: picture has too many macroblocks")
  }
  {
    width,
    height,
    mb_width,
    mb_height,
    aspect_ratio: 1,
    frame_rate_code: 3,
    quantiser_scale_code: 4,
    temporal_reference: 0,
    has_ref: false,
    ref_y: [],
    ref_u: [],
    ref_v: [],
  }
}

///|
pub fn Mpeg2Encoder::set_aspect_ratio(self : Mpeg2Encoder, aspect : Int) -> Unit raise {
  if aspect < 1 || aspect > 14 {
    fail("Mpeg2Encoder: aspect_ratio_information must be 1..=14")
  }
  self.aspect_ratio = aspect
}

///|
pub fn Mpeg2Encoder::set_frame_rate_code(self : Mpeg2Encoder, code : Int) -> Unit raise {
  if code < 1 || code > 8 {
    fail("Mpeg2Encoder: frame_rate_code must be 1..=8")
  }
  self.frame_rate_code = code
}

///|
/// `code` is the 5-bit `quantiser_scale_code`. The effective quantiser step
/// is `2 * code` because `q_scale_type` is zero.
pub fn Mpeg2Encoder::set_quantiser_scale_code(
  self : Mpeg2Encoder,
  code : Int,
) -> Unit raise {
  if code < 1 || code > 31 {
    fail("Mpeg2Encoder: quantiser_scale_code must be 1..=31")
  }
  self.quantiser_scale_code = code
}

///|
priv struct M2eWriter {
  out : Array[Byte]
  mut acc : UInt
  mut nbits : Int
}

///|
fn M2eWriter::new() -> M2eWriter {
  { out: [], acc: 0U, nbits: 0 }
}

///|
fn M2eWriter::write(self : M2eWriter, value : Int, n : Int) -> Unit {
  if n <= 0 {
    return
  }
  let mask : UInt = (1U << n) - 1U
  self.acc = (self.acc << n) | (value.reinterpret_as_uint() & mask)
  self.nbits += n
  while self.nbits >= 8 {
    let shift = self.nbits - 8
    self.out.push(((self.acc >> shift) & 0xFFU).reinterpret_as_int().to_byte())
    self.nbits -= 8
    if self.nbits == 0 {
      self.acc = 0U
    } else {
      self.acc = self.acc & ((1U << self.nbits) - 1U)
    }
  }
}

///|
fn M2eWriter::align_zero(self : M2eWriter) -> Unit {
  if self.nbits != 0 {
    let pad = 8 - self.nbits
    self.out.push(((self.acc << pad) & 0xFFU).reinterpret_as_int().to_byte())
    self.acc = 0U
    self.nbits = 0
  }
}

///|
fn M2eWriter::start_code(self : M2eWriter, code : Int) -> Unit {
  self.align_zero()
  self.out.push((0).to_byte())
  self.out.push((0).to_byte())
  self.out.push((1).to_byte())
  self.out.push((code & 0xFF).to_byte())
}

///|
fn M2eWriter::finish(self : M2eWriter) -> Bytes {
  self.align_zero()
  Bytes::from_array(self.out)
}

///|
/// `sequence_header` followed by `sequence_extension` and a closed GOP
/// header. Emit once before the pictures of an elementary stream.
pub fn Mpeg2Encoder::sequence_header(self : Mpeg2Encoder) -> Bytes {
  let w = M2eWriter::new()
  w.start_code(0xB3)
  w.write(self.width, 12)
  w.write(self.height, 12)
  w.write(self.aspect_ratio, 4)
  w.write(self.frame_rate_code, 4)
  // VBR bit_rate_value (18 bits all ones), marker bit, vbv_buffer_size_value.
  w.write(0x3FFFF, 18)
  w.write(1, 1)
  w.write(1023, 10)
  w.write(0, 1) // constrained_parameters_flag
  w.write(0, 1) // load_intra_quantizer_matrix
  w.write(0, 1) // load_non_intra_quantizer_matrix
  // sequence_extension
  w.start_code(0xB5)
  w.write(1, 4)
  w.write(0, 1) // profile_and_level_indication_escape
  w.write(4, 3) // Main Profile
  let level = if self.mb_width * self.mb_height > 1620 { 4 } else { 8 }
  w.write(level, 4) // Main Level, or High Level for pictures above 720x576
  w.write(1, 1) // progressive_sequence
  w.write(1, 2) // chroma_format 4:2:0
  w.write(self.width >> 12, 2)
  w.write(self.height >> 12, 2)
  w.write(0, 12) // bit_rate_extension
  w.write(1, 1) // marker
  w.write(0, 8) // vbv_buffer_size_extension
  w.write(0, 1) // low_delay
  w.write(0, 2) // frame_rate_extension_n = 0 -> 1
  w.write(0, 5) // frame_rate_extension_d = 0 -> 1
  // GOP header: time_code 00:00:00:00, closed_gop = 1.
  w.start_code(0xB8)
  w.write(0, 1) // drop_frame_flag
  w.write(0, 5) // hours
  w.write(0, 6) // minutes
  w.write(1, 1) // marker
  w.write(0, 6) // seconds
  w.write(0, 6) // frames
  w.write(1, 1) // closed_gop
  w.write(0, 1) // broken_link
  w.finish()
}

///|
fn m2e_clamp(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn m2e_round(v : Double) -> Int {
  if v >= 0.0 {
    (v + 0.5).to_int()
  } else {
    (v - 0.5).to_int()
  }
}

///|
fn m2e_bit_length(v : Int) -> Int {
  let mut x = v
  let mut n = 0
  while x > 0 {
    x = x >> 1
    n += 1
  }
  n
}

///|
/// Orthonormal 8x8 forward DCT of one block, output at natural `[v*8 + u]`.
fn m2e_dct(block : Array[Int]) -> Array[Double] {
  let tmp : Array[Double] = Array::make(64, 0.0)
  let out : Array[Double] = Array::make(64, 0.0)
  let a0 = 0.35355339059327373
  let a1 = 0.5
  for y in 0..<8 {
    for u in 0..<8 {
      let mut s = 0.0
      for x in 0..<8 {
        s += block[y * 8 + x].to_double() * mpeg2e_cos[u * 8 + x]
      }
      tmp[y * 8 + u] = s * (if u == 0 { a0 } else { a1 })
    }
  }
  for v in 0..<8 {
    let av = if v == 0 { a0 } else { a1 }
    for u in 0..<8 {
      let mut s = 0.0
      for y in 0..<8 {
        s += tmp[y * 8 + u] * mpeg2e_cos[v * 8 + y]
      }
      out[v * 8 + u] = s * av
    }
  }
  out
}

///|
fn m2e_write_dc(
  w : M2eWriter,
  diff : Int,
  component : Int,
) -> Unit {
  let size = if diff == 0 { 0 } else { m2e_bit_length(if diff < 0 { -diff } else { diff }) }
  let b = if diff >= 0 {
    diff
  } else {
    diff + (1 << size) - 1
  }
  if component == 0 {
    w.write(mpeg2e_dc_lum_code[size], mpeg2e_dc_lum_bits[size])
  } else {
    w.write(mpeg2e_dc_chroma_code[size], mpeg2e_dc_chroma_bits[size])
  }
  if size > 0 {
    w.write(b, size)
  }
}

///|
fn m2e_write_block(
  w : M2eWriter,
  coeffs : Array[Int],
  component : Int,
  last_dc : Array[Int],
) -> Unit {
  let dc = coeffs[0]
  m2e_write_dc(w, dc - last_dc[component], component)
  last_dc[component] = dc
  let mut last_nonzero = 0
  for i in 1..<64 {
    let level = coeffs[i]
    if level != 0 {
      let run = i - last_nonzero - 1
      let alevel = if level < 0 { -level } else { level }
      let mut found = false
      let mut code = 0
      let mut bits = 0
      for k in 0..<111 {
        if !found && mpeg2e_ac_run[k] == run && mpeg2e_ac_level[k] == alevel {
          code = mpeg2e_ac_code[k]
          bits = mpeg2e_ac_bits[k]
          found = true
        }
      }
      if found {
        let sign = if level < 0 { 1 } else { 0 }
        w.write((code << 1) | sign, bits + 1)
      } else {
        // Escape: 000001 + 6-bit run + 12-bit signed level.
        w.write(1, 6)
        w.write(run, 6)
        w.write(level & 0xFFF, 12)
      }
      last_nonzero = i
    }
  }
  w.write(mpeg2e_eob_code, mpeg2e_eob_bits)
}

///|
fn m2e_quantize_block(
  block : Array[Int],
  q : Int,
  coeffs : Array[Int],
) -> Unit {
  let f = m2e_dct(block)
  coeffs[0] = m2e_clamp(m2e_round(f[0] / 8.0), 0, 255)
  let qd = q.to_double()
  for i in 1..<64 {
    let j = mpeg2e_zigzag[i]
    let m = mpeg2e_intra_matrix[j].to_double()
    let level = m2e_round(f[j] * 16.0 / (qd * m))
    coeffs[i] = m2e_clamp(level, -2047, 2047)
  }
}

///|
fn m2e_pad_plane(
  src : Bytes,
  sw : Int,
  sh : Int,
  pw : Int,
  ph : Int,
) -> Array[Int] {
  let out : Array[Int] = Array::make(pw * ph, 0)
  for y in 0..<ph {
    let sy = if y < sh { y } else { sh - 1 }
    for x in 0..<pw {
      let sx = if x < sw { x } else { sw - 1 }
      out[y * pw + x] = src[sy * sw + sx].to_int()
    }
  }
  out
}

///|
fn m2e_read_block(
  plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  block : Array[Int],
) -> Unit {
  for y in 0..<8 {
    for x in 0..<8 {
      block[y * 8 + x] = plane[(y0 + y) * stride + x0 + x]
    }
  }
}

///|
fn m2e_i16(v : Int) -> Int32 {
  (v << 16) >> 16
}

///|
fn m2e_copy_plane(src : Array[Int]) -> Array[Int] {
  let out : Array[Int] = Array::make(src.length(), 0)
  for i, value in src {
    out[i] = value
  }
  out
}

///|
fn m2e_idct_put(
  plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  @shared.ff_simple_idct_put_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[(y0 + r) * stride + x0 + x] = tmp[r * 8 + x].to_int()
    }
  }
}

///|
fn m2e_idct_add(
  plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  pred : Array[Int],
  pred_stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  for r in 0..<8 {
    for x in 0..<8 {
      tmp[r * 8 + x] = m2e_i16(pred[(y0 + r) * pred_stride + x0 + x])
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[(y0 + r) * stride + x0 + x] = tmp[r * 8 + x].to_int()
    }
  }
}

///|
/// Rebuild the decoder's intra block coefficients (dequantisation, mismatch
/// control and int16 wrap) so the encoder reference matches the decoder.
fn m2e_intra_recon_block(
  coeffs : Array[Int],
  qcode : Int,
  blk : Array[Int32],
) -> Unit {
  for i in 0..<64 {
    blk[i] = m2e_i16(0)
  }
  let q = qcode * 2
  let dc = coeffs[0] << 3
  blk[0] = m2e_i16(dc)
  let mut mismatch = dc ^ 1
  for i in 1..<64 {
    let level = coeffs[i]
    if level != 0 {
      let j = mpeg2e_zigzag[i]
      let m = mpeg2e_intra_matrix[j]
      let d = if level < 0 {
        -(((-level) * q * m) >> 4)
      } else {
        (level * q * m) >> 4
      }
      mismatch = mismatch ^ d
      blk[j] = m2e_i16(d)
    }
  }
  blk[63] = m2e_i16(blk[63].to_int() ^ (mismatch & 1))
}

///|
fn m2e_quantize_block_inter(
  block : Array[Int],
  qcode : Int,
  coeffs : Array[Int],
) -> Bool {
  let f = m2e_dct(block)
  let qd = qcode.to_double()
  let mut nonzero = false
  for i in 0..<64 {
    let j = mpeg2e_zigzag[i]
    let v = f[j]
    let av = if v < 0.0 {
      -v
    } else {
      v
    }
    let t = av / qd
    let mut level = 0
    if t > 1.5 {
      level = m2e_round((t - 1.0) / 2.0)
      if level < 1 {
        level = 1
      }
    }
    if level > 2047 {
      level = 2047
    }
    let signed = if v < 0.0 {
      -level
    } else {
      level
    }
    coeffs[i] = signed
    if signed != 0 {
      nonzero = true
    }
  }
  nonzero
}

///|
/// Write one non-intra block: special first-coefficient syntax for |level|=1,
/// run-level VLC/escape for the rest, EOB, and reconstruct the dequantised
/// block exactly as the decoder does.
fn m2e_write_inter_block(
  w : M2eWriter,
  coeffs : Array[Int],
  qcode : Int,
  blk : Array[Int32],
) -> Unit {
  for i in 0..<64 {
    blk[i] = m2e_i16(0)
  }
  let q2 = qcode * 2
  let mut mismatch = 1
  let mut last_nonzero = -1
  let mut i = 0
  if coeffs[0] == 1 || coeffs[0] == -1 {
    let sign = if coeffs[0] < 0 {
      1
    } else {
      0
    }
    w.write(2 | sign, 2)
    last_nonzero = 0
    i = 1
  }
  while i < 64 {
    let level = coeffs[i]
    if level != 0 {
      let run = i - last_nonzero - 1
      let alevel = if level < 0 {
        -level
      } else {
        level
      }
      let mut found = false
      let mut code = 0
      let mut bits = 0
      for k in 0..<111 {
        if !found && mpeg2e_ac_run[k] == run && mpeg2e_ac_level[k] == alevel {
          code = mpeg2e_ac_code[k]
          bits = mpeg2e_ac_bits[k]
          found = true
        }
      }
      if found {
        let sign = if level < 0 {
          1
        } else {
          0
        }
        w.write((code << 1) | sign, bits + 1)
      } else {
        w.write(1, 6)
        w.write(run, 6)
        w.write(level & 0xFFF, 12)
      }
      last_nonzero = i
    }
    i += 1
  }
  w.write(mpeg2e_eob_code, mpeg2e_eob_bits)
  for idx in 0..<64 {
    let level = coeffs[idx]
    if level != 0 {
      let j = mpeg2e_zigzag[idx]
      let alevel = if level < 0 {
        -level
      } else {
        level
      }
      let mut d = ((alevel * 2 + 1) * q2 * 16) >> 5
      if level < 0 {
        d = -d
      }
      mismatch = mismatch ^ d
      blk[j] = m2e_i16(d)
    }
  }
  blk[63] = m2e_i16(blk[63].to_int() ^ (mismatch & 1))
}

///|
fn m2e_has_nonzero(coeffs : Array[Int]) -> Bool {
  for i in 0..<64 {
    if coeffs[i] != 0 {
      return true
    }
  }
  false
}

///|
/// Write the macroblock_address_increment code for `skipped` skipped
/// macroblocks (0..32 directly, longer runs use the 33-step escape).
fn m2e_write_mb_incr(w : M2eWriter, skipped : Int) -> Unit {
  let mut left = skipped
  while left >= 33 {
    w.write(mpeg2e_mbincr_code[33], mpeg2e_mbincr_bits[33])
    left -= 33
  }
  w.write(mpeg2e_mbincr_code[left], mpeg2e_mbincr_bits[left])
}

///|
fn m2e_read_residual(
  cur : Array[Int],
  reference : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  block : Array[Int],
) -> Unit {
  for y in 0..<8 {
    for x in 0..<8 {
      let off = (y0 + y) * stride + x0 + x
      block[y * 8 + x] = cur[off] - reference[off]
    }
  }
}

///|
fn m2e_mb_sad(
  py : Array[Int],
  pu : Array[Int],
  pv : Array[Int],
  ref_y : Array[Int],
  ref_u : Array[Int],
  ref_v : Array[Int],
  pw : Int,
  pcw : Int,
  lx : Int,
  ly : Int,
  cx : Int,
  cy : Int,
) -> Int {
  let mut sad = 0
  for y in 0..<16 {
    for x in 0..<16 {
      let off = (ly + y) * pw + lx + x
      let d = py[off] - ref_y[off]
      sad += if d < 0 {
        -d
      } else {
        d
      }
    }
  }
  for y in 0..<8 {
    for x in 0..<8 {
      let off = (cy + y) * pcw + cx + x
      let du = pu[off] - ref_u[off]
      sad += if du < 0 {
        -du
      } else {
        du
      }
      let dv = pv[off] - ref_v[off]
      sad += if dv < 0 {
        -dv
      } else {
        dv
      }
    }
  }
  sad
}

///|
fn m2e_encode_intra_mb(
  w : M2eWriter,
  py : Array[Int],
  pu : Array[Int],
  pv : Array[Int],
  cur_y : Array[Int],
  cur_u : Array[Int],
  cur_v : Array[Int],
  pw : Int,
  pcw : Int,
  lx : Int,
  ly : Int,
  cx : Int,
  cy : Int,
  q : Int,
  qcode : Int,
  last_dc : Array[Int],
  block : Array[Int],
  coeffs : Array[Int],
  deq : Array[Int32],
) -> Unit {
  for (bx, by) in [(0, 0), (8, 0), (0, 8), (8, 8)] {
    m2e_read_block(py, pw, lx + bx, ly + by, block)
    m2e_quantize_block(block, q, coeffs)
    m2e_write_block(w, coeffs, 0, last_dc)
    m2e_intra_recon_block(coeffs, qcode, deq)
    m2e_idct_put(cur_y, pw, lx + bx, ly + by, deq)
  }
  m2e_read_block(pu, pcw, cx, cy, block)
  m2e_quantize_block(block, q, coeffs)
  m2e_write_block(w, coeffs, 1, last_dc)
  m2e_intra_recon_block(coeffs, qcode, deq)
  m2e_idct_put(cur_u, pcw, cx, cy, deq)
  m2e_read_block(pv, pcw, cx, cy, block)
  m2e_quantize_block(block, q, coeffs)
  m2e_write_block(w, coeffs, 2, last_dc)
  m2e_intra_recon_block(coeffs, qcode, deq)
  m2e_idct_put(cur_v, pcw, cx, cy, deq)
}

///|
fn m2e_encode_inter_block(
  w : M2eWriter,
  coeffs : Array[Int],
  qcode : Int,
  cur_plane : Array[Int],
  ref_plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  deq : Array[Int32],
) -> Unit {
  if m2e_has_nonzero(coeffs) {
    m2e_write_inter_block(w, coeffs, qcode, deq)
    m2e_idct_add(cur_plane, stride, x0, y0, ref_plane, stride, deq)
  } else {
    // Forced CBP block with an immediate EOB: the decoder leaves the
    // prediction untouched and skips mismatch control for this block.
    w.write(0, 1)
    w.write(mpeg2e_eob_code, mpeg2e_eob_bits)
  }
}

///|
/// Encode one 8-bit yuv420p frame as an MPEG-2 I picture (picture header,
/// picture coding extension and slices), and keep its reconstruction as the
/// reference for following P pictures. `y` has `width * height` bytes; `u`
/// and `v` each have `ceil(width/2) * ceil(height/2)` bytes. The caller writes
/// `sequence_header()` once before the first picture.
pub fn Mpeg2Encoder::encode_frame(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  let cw = (self.width + 1) / 2
  let ch = (self.height + 1) / 2
  if y.length() != self.width * self.height ||
    u.length() != cw * ch ||
    v.length() != cw * ch {
    fail("Mpeg2Encoder: plane size does not match width/height (8-bit yuv420p)")
  }
  let pw = self.mb_width * 16
  let ph = self.mb_height * 16
  let pcw = self.mb_width * 8
  let pch = self.mb_height * 8
  let py = m2e_pad_plane(y, self.width, self.height, pw, ph)
  let pu = m2e_pad_plane(u, cw, ch, pcw, pch)
  let pv = m2e_pad_plane(v, cw, ch, pcw, pch)
  let cur_y : Array[Int] = Array::make(pw * ph, 0)
  let cur_u : Array[Int] = Array::make(pcw * pch, 0)
  let cur_v : Array[Int] = Array::make(pcw * pch, 0)
  let w = M2eWriter::new()
  w.start_code(0x00)
  w.write(self.temporal_reference, 10)
  w.write(1, 3) // pict_type = I
  w.write(0xFFFF, 16) // vbv_delay
  // picture_coding_extension
  w.start_code(0xB5)
  w.write(8, 4) // extension id
  w.write(0xFFFF, 16) // f_code[0..3] all 7 (invalid for I, as FFmpeg writes)
  w.write(0, 2) // intra_dc_precision = 0
  w.write(3, 2) // picture_structure = frame
  w.write(0, 1) // top_field_first
  w.write(1, 1) // frame_pred_frame_dct
  w.write(0, 1) // concealment_motion_vectors
  w.write(0, 1) // q_scale_type = linear
  w.write(0, 1) // intra_vlc_format = MPEG-1 table
  w.write(0, 1) // alternate_scan
  w.write(0, 1) // repeat_first_field
  w.write(1, 1) // chroma_420_type
  w.write(1, 1) // progressive_frame
  w.write(0, 1) // composite_display_flag
  let qcode = self.quantiser_scale_code
  let q = qcode * 2
  let block : Array[Int] = Array::make(64, 0)
  let coeffs : Array[Int] = Array::make(64, 0)
  let deq : Array[Int32] = Array::make(64, 0)
  for mb_y in 0..<self.mb_height {
    w.start_code(1 + mb_y)
    w.write(qcode, 5)
    w.write(0, 1) // extra_bit_slice
    let last_dc = [128, 128, 128]
    for mb_x in 0..<self.mb_width {
      w.write(1, 1) // macroblock_address_increment = 1
      w.write(1, 1) // macroblock_type = intra (no quant change)
      let lx = mb_x * 16
      let ly = mb_y * 16
      let cx = mb_x * 8
      let cy = mb_y * 8
      m2e_encode_intra_mb(
        w, py, pu, pv, cur_y, cur_u, cur_v, pw, pcw, lx, ly, cx, cy, q,
        qcode, last_dc, block, coeffs, deq,
      )
    }
  }
  self.ref_y = cur_y
  self.ref_u = cur_u
  self.ref_v = cur_v
  self.has_ref = true
  self.temporal_reference = (self.temporal_reference + 1) & 0x3FF
  w.finish()
}

///|
/// Encode one 8-bit yuv420p frame as an MPEG-2 P picture referring to the
/// previously encoded (I or P) reconstructed picture. Inter macroblocks use a
/// zero motion vector: unchanged macroblocks are skipped, others carry a
/// quantised residual, and macroblocks with large changes are coded intra.
pub fn Mpeg2Encoder::encode_p_frame(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  if !self.has_ref {
    fail("Mpeg2Encoder: P frame requires a previous I or P frame")
  }
  let cw = (self.width + 1) / 2
  let ch = (self.height + 1) / 2
  if y.length() != self.width * self.height ||
    u.length() != cw * ch ||
    v.length() != cw * ch {
    fail("Mpeg2Encoder: plane size does not match width/height (8-bit yuv420p)")
  }
  let pw = self.mb_width * 16
  let ph = self.mb_height * 16
  let pcw = self.mb_width * 8
  let pch = self.mb_height * 8
  let py = m2e_pad_plane(y, self.width, self.height, pw, ph)
  let pu = m2e_pad_plane(u, cw, ch, pcw, pch)
  let pv = m2e_pad_plane(v, cw, ch, pcw, pch)
  let old_y = self.ref_y
  let old_u = self.ref_u
  let old_v = self.ref_v
  let cur_y = m2e_copy_plane(old_y)
  let cur_u = m2e_copy_plane(old_u)
  let cur_v = m2e_copy_plane(old_v)
  let w = M2eWriter::new()
  w.start_code(0x00)
  w.write(self.temporal_reference, 10)
  w.write(2, 3) // pict_type = P
  w.write(0xFFFF, 16) // vbv_delay
  w.write(0, 1) // full_pel_forward_vector
  w.write(7, 3) // forward_f_code placeholder (MPEG-2 uses the extension)
  w.write(0, 1) // extra_bit_picture
  // picture_coding_extension
  w.start_code(0xB5)
  w.write(8, 4) // extension id
  w.write(1, 4) // f_code[0][0] (forward horizontal)
  w.write(1, 4) // f_code[0][1] (forward vertical)
  w.write(0xFF, 8) // f_code[1][0..1] backward, unused in P pictures
  w.write(0, 2) // intra_dc_precision = 0
  w.write(3, 2) // picture_structure = frame
  w.write(0, 1) // top_field_first
  w.write(1, 1) // frame_pred_frame_dct
  w.write(0, 1) // concealment_motion_vectors
  w.write(0, 1) // q_scale_type = linear
  w.write(0, 1) // intra_vlc_format = MPEG-1 table
  w.write(0, 1) // alternate_scan
  w.write(0, 1) // repeat_first_field
  w.write(1, 1) // chroma_420_type
  w.write(1, 1) // progressive_frame
  w.write(0, 1) // composite_display_flag
  let qcode = self.quantiser_scale_code
  let q = qcode * 2
  let block : Array[Int] = Array::make(64, 0)
  let deq : Array[Int32] = Array::make(64, 0)
  let mb_coeffs : Array[Array[Int]] = []
  for _i in 0..<6 {
    mb_coeffs.push(Array::make(64, 0))
  }
  for mb_y in 0..<self.mb_height {
    w.start_code(1 + mb_y)
    w.write(qcode, 5)
    w.write(0, 1) // extra_bit_slice
    let last_dc = [128, 128, 128]
    let mut skipped = 0
    for mb_x in 0..<self.mb_width {
      let lx = mb_x * 16
      let ly = mb_y * 16
      let cx = mb_x * 8
      let cy = mb_y * 8
      let sad = m2e_mb_sad(
        py, pu, pv, old_y, old_u, old_v, pw, pcw, lx, ly, cx, cy,
      )
      if sad > 7680 {
        // Scene change or large local change: code this macroblock as intra.
        m2e_write_mb_incr(w, skipped)
        skipped = 0
        w.write(3, 5) // P-picture macroblock_type = intra (Table B-3)
        m2e_encode_intra_mb(
          w, py, pu, pv, cur_y, cur_u, cur_v, pw, pcw, lx, ly, cx, cy, q,
          qcode, last_dc, block, mb_coeffs[0], deq,
        )
      } else {
        let mut cbp = 0
        for (bi, bx, by) in [(0, 0, 0), (1, 8, 0), (2, 0, 8), (3, 8, 8)] {
          m2e_read_residual(py, old_y, pw, lx + bx, ly + by, block)
          if m2e_quantize_block_inter(block, qcode, mb_coeffs[bi]) {
            cbp = cbp | (1 << (5 - bi))
          }
        }
        m2e_read_residual(pu, old_u, pcw, cx, cy, block)
        if m2e_quantize_block_inter(block, qcode, mb_coeffs[4]) {
          cbp = cbp | (1 << 1)
        }
        m2e_read_residual(pv, old_v, pcw, cx, cy, block)
        if m2e_quantize_block_inter(block, qcode, mb_coeffs[5]) {
          cbp = cbp | 1
        }
        let last_in_row = mb_x == self.mb_width - 1
        if cbp == 0 && mb_x != 0 && !last_in_row {
          skipped += 1
          for c in 0..<3 {
            last_dc[c] = 128
          }
          continue
        }
        m2e_write_mb_incr(w, skipped)
        skipped = 0
        if cbp == 0 {
          // First or last macroblock of a slice with no residual: motion-only
          // macroblock with a zero vector (the first bitstream MB cannot be
          // skipped, and files cannot end a slice on a skip run).
          w.write(1, 3) // P macroblock_type: motion only
          w.write(1, 1) // motion_code 0 (horizontal)
          w.write(1, 1) // motion_code 0 (vertical)
        } else {
          w.write(1, 2) // P macroblock_type: pattern (zero motion vector)
          w.write(mpeg2e_mbpat_code[cbp], mpeg2e_mbpat_bits[cbp])
          for (bi, bx, by) in [(0, 0, 0), (1, 8, 0), (2, 0, 8), (3, 8, 8)] {
            if (cbp & (1 << (5 - bi))) != 0 {
              m2e_encode_inter_block(
                w, mb_coeffs[bi], qcode, cur_y, old_y, pw, lx + bx, ly + by,
                deq,
              )
            }
          }
          if (cbp & (1 << 1)) != 0 {
            m2e_encode_inter_block(
              w, mb_coeffs[4], qcode, cur_u, old_u, pcw, cx, cy, deq,
            )
          }
          if (cbp & 1) != 0 {
            m2e_encode_inter_block(
              w, mb_coeffs[5], qcode, cur_v, old_v, pcw, cx, cy, deq,
            )
          }
        }
        for c in 0..<3 {
          last_dc[c] = 128
        }
      }
    }
  }
  self.ref_y = cur_y
  self.ref_u = cur_u
  self.ref_v = cur_v
  self.temporal_reference = (self.temporal_reference + 1) & 0x3FF
  w.finish()
}

///|
/// End-of-sequence start code. Optional for decoders, but makes a complete
/// elementary stream termination explicit.
pub fn mpeg2_sequence_end() -> Bytes {
  b"\x00\x00\x01\xB7"
}




