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
/// MPEG-2 video intra-only encoder.
///
/// Scope: 8-bit 4:2:0 progressive frame pictures, intra-coded pictures only
/// (every picture is a random-access I picture), MPEG-2 Main Profile
/// sequence/picture extensions, default intra quantiser matrix, MPEG-1 intra
/// VLC table and linear quantiser scale. It writes a valid MPEG-2 elementary
/// stream that FFmpeg's `mpeg2video` decoder and this repository's
/// `Mpeg12Decoder` decode. Inter prediction (P/B pictures), 4:2:2/4:4:4,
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
/// Encode one 8-bit yuv420p frame as an MPEG-2 I picture (picture header,
/// picture coding extension and slices). `y` has `width * height` bytes; `u`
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
      // Y0..Y3
      for (bx, by) in [(0, 0), (8, 0), (0, 8), (8, 8)] {
        m2e_read_block(py, pw, lx + bx, ly + by, block)
        m2e_quantize_block(block, q, coeffs)
        m2e_write_block(w, coeffs, 0, last_dc)
      }
      let cx = mb_x * 8
      let cy = mb_y * 8
      m2e_read_block(pu, pcw, cx, cy, block)
      m2e_quantize_block(block, q, coeffs)
      m2e_write_block(w, coeffs, 1, last_dc)
      m2e_read_block(pv, pcw, cx, cy, block)
      m2e_quantize_block(block, q, coeffs)
      m2e_write_block(w, coeffs, 2, last_dc)
    }
  }
  self.temporal_reference = (self.temporal_reference + 1) & 0x3FF
  w.finish()
}

///|
/// End-of-sequence start code. Optional for decoders, but makes a complete
/// elementary stream termination explicit.
pub fn mpeg2_sequence_end() -> Bytes {
  b"\x00\x00\x01\xB7"
}




