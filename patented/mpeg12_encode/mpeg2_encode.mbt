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
/// MPEG-2 video encoder with I, P and B pictures.
///
/// Scope: 8-bit 4:2:0, 4:2:2 and 4:4:4 frame pictures, progressive or
/// interlaced, using MPEG-2 Simple, Main, 4:2:2 or High Profile
/// sequence/picture extensions (profile and level selectable), configurable
/// quantiser matrices and linear quantiser scale. I pictures are intra-coded; P pictures use the previous
/// reconstructed picture with skipped macroblocks and intra macroblock refresh.
/// Optional motion search supports integer and half-pixel prediction.
/// It writes a valid MPEG-2 elementary stream that
/// FFmpeg's `mpeg2video` decoder and this repository's `Mpeg12Decoder` decode.
/// Paired I, motion-compensated P, and bidirectionally predicted B field pictures are supported.
///
/// The forward DCT is a double-precision 8x8 transform; quantisation follows
/// FFmpeg's `dct_quantize_c` scaling (16 * F / (q * W), with the DC level
/// carried separately as F(0,0)/8). Default matrices can be overridden.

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
  mut has_previous_ref : Bool
  mut motion_search : Bool
  mut motion_range : Int
  mut half_pel : Bool
  mut chroma_422 : Bool
  mut chroma_444 : Bool
  mut interlaced : Bool
  mut top_field_first : Bool
  mut field_dct : Bool
  mut field_motion : Bool
  mut field_16x8 : Bool
  mut field_dual_prime : Bool
  mut frame_dual_prime : Bool
  /// Write ISO/IEC 11172-2 (MPEG-1 Video) syntax instead of MPEG-2: no
  /// sequence or picture coding extension, f_code in the picture header and
  /// MPEG-1 block escapes. Selected by `Mpeg1Encoder`.
  mut mpeg1 : Bool
  /// MPEG-2 profile (`profile_and_level_indication`): -1 = automatic from
  /// the chroma format, 0 = 4:2:2, 1 = High, 4 = Main, 5 = Simple.
  mut profile : Int
  /// MPEG-2 level: -1 = automatic from size/profile, otherwise 1..=15.
  mut level : Int
  /// MPEG-2 picture coding extension options: non-linear quantiser scale
  /// (`q_scale_type`), the alternate intra VLC table B.15 and the alternate
  /// scan.
  mut q_scale_type : Bool
  mut intra_vlc_format : Bool
  mut alternate_scan : Bool
  /// Closed-loop rate control: target bit rate in bits/s (0 = constant
  /// quantiser `quantiser_scale_code`), VBV buffer size in units of 16 kbit
  /// (0 = one second of target bits) and controller state.
  mut bit_rate : Int
  mut vbv_buffer_size : Int
  mut vbv_explicit : Bool
  mut rc_q : Int
  mut rc_fullness : Int
  mut custom_intra_matrix : Array[Int]?
  mut custom_inter_matrix : Array[Int]?
  mut ref_y : Array[Int]
  mut ref_u : Array[Int]
  mut ref_v : Array[Int]
  mut previous_y : Array[Int]
  mut previous_u : Array[Int]
  mut previous_v : Array[Int]
}

///|
pub fn Mpeg2Encoder::new(width : Int, height : Int) -> Mpeg2Encoder raise {
  if width <= 0 || height <= 0 || width > 4095 || height > 2800 {
    fail("Mpeg2Encoder: width must be in 1..=4095 and height in 1..=2800")
  }
  let mb_width = (width + 15) / 16
  let mb_height = (height + 15) / 16
  // Slice start codes 0x01..=0xAF allow at most 175 slices (2800 lines).
  // The macroblock budget is the High Level ceiling of 1920x1152 (8640
  // macroblocks); Main Profile @ Main Level is 720x576 (1620), High 1440 is
  // 1440x1152 and High Level covers the rest of the 4:2:0, 4:2:2 and 4:4:4
  // paths.
  if mb_width * mb_height > 8640 {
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
    has_previous_ref: false,
    motion_search: false,
    motion_range: 6,
    half_pel: false,
    chroma_422: false,
    chroma_444: false,
    interlaced: false,
    top_field_first: false,
    field_dct: false,
    field_motion: false,
    field_16x8: false,
    field_dual_prime: false,
    frame_dual_prime: false,
    mpeg1: false,
    profile: -1,
    level: -1,
    q_scale_type: false,
    intra_vlc_format: false,
    alternate_scan: false,
    bit_rate: 0,
    vbv_buffer_size: 1023,
    vbv_explicit: false,
    rc_q: 0,
    rc_fullness: 0,
    custom_intra_matrix: None,
    custom_inter_matrix: None,
    ref_y: [],
    ref_u: [],
    ref_v: [],
    previous_y: [],
    previous_u: [],
    previous_v: [],
  }
}

///|
/// Select planar 4:2:2 input before encoding the first picture.
pub fn Mpeg2Encoder::set_chroma_422(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: chroma format cannot change after encoding begins")
  }
  self.chroma_422 = enabled
  if enabled { self.chroma_444 = false }
}

///|
/// Select planar 4:4:4 High Profile input before encoding the first picture.
pub fn Mpeg2Encoder::set_chroma_444(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: chroma format cannot change after encoding begins")
  }
  self.chroma_444 = enabled
  if enabled { self.chroma_422 = false }
}

///|
/// Select the MPEG-2 profile written to the sequence extension:
/// 0 = 4:2:2 Profile, 1 = High Profile, 4 = Main Profile, 5 = Simple Profile;
/// -1 restores automatic selection (4:2:2 input -> 4:2:2, 4:4:4 -> High,
/// otherwise Main). Simple Profile requires 4:2:0 progressive input and
/// forbids B pictures; Main Profile requires 4:2:0 and 4:2:2 Profile forbids
/// 4:4:4. Those constraints are checked when a picture is encoded.
pub fn Mpeg2Encoder::set_profile(self : Mpeg2Encoder, profile : Int) -> Unit raise {
  if profile != -1 &&
    profile != 0 &&
    profile != 1 &&
    profile != 4 &&
    profile != 5 {
    fail("Mpeg2Encoder::set_profile: profile must be -1, 0 (4:2:2), 1 (High), 4 (Main) or 5 (Simple)")
  }
  self.profile = profile
}

///|
/// Select the MPEG-2 level written to the sequence extension (1..=15), or
/// -1 to derive it from the picture size and profile.
pub fn Mpeg2Encoder::set_level(self : Mpeg2Encoder, level : Int) -> Unit raise {
  if level != -1 && (level < 1 || level > 15) {
    fail("Mpeg2Encoder::set_level: level must be -1 or 1..=15")
  }
  self.level = level
}

///|
/// MPEG-2 profile id actually written: explicit value or automatic.
fn Mpeg2Encoder::effective_profile(self : Mpeg2Encoder) -> Int {
  if self.profile >= 0 {
    self.profile
  } else if self.chroma_422 {
    0
  } else if self.chroma_444 {
    1
  } else {
    4
  }
}

///|
/// Check profile constraints that depend on the chroma format / coding mode.
fn Mpeg2Encoder::check_profile(self : Mpeg2Encoder) -> Unit raise {
  if self.mpeg1 {
    return
  }
  match self.effective_profile() {
    5 => if self.chroma_422 || self.chroma_444 {
      fail("Mpeg2Encoder: Simple Profile only supports 4:2:0")
    } else if self.interlaced {
      fail("Mpeg2Encoder: Simple Profile only supports progressive pictures")
    }
    4 => if self.chroma_422 || self.chroma_444 {
      fail("Mpeg2Encoder: Main Profile only supports 4:2:0 (use 4:2:2 or High)")
    }
    0 => if self.chroma_444 {
      fail("Mpeg2Encoder: 4:2:2 Profile does not support 4:4:4")
    }
    _ => ()
  }
}

///|
/// Select interlaced frame pictures and field order before the first picture.
/// Pictures support frame or field motion and frame or field DCT.
pub fn Mpeg2Encoder::set_interlaced(
  self : Mpeg2Encoder,
  enabled : Bool,
  top_field_first~ : Bool = true,
) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: field order cannot change after encoding begins")
  }
  if !enabled && (self.field_dct || self.field_motion || self.field_16x8 || self.field_dual_prime || self.frame_dual_prime) {
    fail("Mpeg2Encoder: field coding requires interlaced pictures")
  }
  self.interlaced = enabled
  self.top_field_first = top_field_first
}

///|
/// Enable field DCT for interlaced frame pictures before the first picture.
pub fn Mpeg2Encoder::set_field_dct(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: field DCT cannot change after encoding begins")
  }
  if enabled && !self.interlaced {
    fail("Mpeg2Encoder: field DCT requires interlaced pictures")
  }
  self.field_dct = enabled
}

///|
/// Enable independent field motion for interlaced frames.
pub fn Mpeg2Encoder::set_field_motion(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: field motion cannot change after encoding begins")
  }
  if enabled && !self.interlaced {
    fail("Mpeg2Encoder: field motion requires interlaced pictures")
  }
  if !enabled && self.frame_dual_prime { fail("Mpeg2Encoder: frame dual-prime requires field motion") }
  self.field_motion = enabled
}

///|
/// Enable 16x8 motion search for P and B field pictures when motion search is on.
pub fn Mpeg2Encoder::set_field_16x8(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref { fail("Mpeg2Encoder: field motion mode cannot change after encoding begins") }
  if enabled && !self.interlaced { fail("Mpeg2Encoder: 16x8 field motion requires interlaced pictures") }
  self.field_16x8 = enabled
}

///|
/// Enable dual-prime prediction for P field pictures when motion search is on.
pub fn Mpeg2Encoder::set_field_dual_prime(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref { fail("Mpeg2Encoder: field motion mode cannot change after encoding begins") }
  if enabled && !self.interlaced { fail("Mpeg2Encoder: dual-prime motion requires interlaced pictures") }
  self.field_dual_prime = enabled
}

///|
/// Enable dual-prime prediction for interlaced P frame pictures. This also
/// enables field motion; motion search must be enabled separately.
pub fn Mpeg2Encoder::set_frame_dual_prime(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if self.has_ref { fail("Mpeg2Encoder: frame motion mode cannot change after encoding begins") }
  if enabled && !self.interlaced { fail("Mpeg2Encoder: frame dual-prime requires interlaced pictures") }
  self.frame_dual_prime = enabled
  if enabled { self.field_motion = true }
}

///|
/// Set a row-major 8x8 intra quantizer matrix before encoding.
pub fn Mpeg2Encoder::set_intra_matrix(self : Mpeg2Encoder, matrix : Array[Int]) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: quantizer matrices cannot change after encoding begins")
  }
  if matrix.length() != 64 || matrix[0] != 8 || !matrix.all(value => value >= 1 && value <= 255) {
    fail("Mpeg2Encoder: intra matrix must contain 64 values in 1..=255 and start with 8")
  }
  self.custom_intra_matrix = Some(matrix.copy())
}

///|
/// Set a row-major 8x8 non-intra quantizer matrix before encoding.
pub fn Mpeg2Encoder::set_inter_matrix(self : Mpeg2Encoder, matrix : Array[Int]) -> Unit raise {
  if self.has_ref {
    fail("Mpeg2Encoder: quantizer matrices cannot change after encoding begins")
  }
  if matrix.length() != 64 || !matrix.all(value => value >= 1 && value <= 255) {
    fail("Mpeg2Encoder: inter matrix must contain 64 values in 1..=255")
  }
  self.custom_inter_matrix = Some(matrix.copy())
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
/// Enable MPEG-2 non-linear quantiser scale (`q_scale_type = 1`). The 5-bit
/// `quantiser_scale_code` then maps through `ff_mpeg12_non_linear_qscale`
/// instead of `2 * code`. MPEG-1 has no such switch.
pub fn Mpeg2Encoder::set_non_linear_quant(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if enabled && self.mpeg1 {
    fail("Mpeg2Encoder: non-linear quantisation is MPEG-2 only")
  }
  self.q_scale_type = enabled
}

///|
/// Select the alternate intra VLC table (MPEG-2 table B.15，
/// `intra_vlc_format = 1`) for intra blocks. Non-intra blocks keep table B.14.
pub fn Mpeg2Encoder::set_intra_vlc_format(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if enabled && self.mpeg1 {
    fail("Mpeg2Encoder: alternate intra VLC is MPEG-2 only")
  }
  self.intra_vlc_format = enabled
}

///|
/// Select the MPEG-2 alternate scan (`alternate_scan = 1`).
pub fn Mpeg2Encoder::set_alternate_scan(self : Mpeg2Encoder, enabled : Bool) -> Unit raise {
  if enabled && self.mpeg1 {
    fail("Mpeg2Encoder: alternate scan is MPEG-2 only")
  }
  self.alternate_scan = enabled
}

///|
/// Set the target bit rate in bits/s for closed-loop rate control; 0 restores
/// the constant `quantiser_scale_code` mode. With a target rate the encoder
/// adjusts its quantiser after every picture to keep a virtual VBV buffer
/// near its midpoint; the sequence header then carries the real bit rate
/// instead of the VBR all-ones value.
pub fn Mpeg2Encoder::set_bit_rate(self : Mpeg2Encoder, bits_per_second : Int) -> Unit raise {
  if bits_per_second != 0 && (bits_per_second < 400 || bits_per_second > 0x3FFFE * 400) {
    fail("Mpeg2Encoder: bit rate must be 0 or in 400..=429493452800 bits/s")
  }
  self.bit_rate = bits_per_second
  self.rc_q = 0
  self.rc_fullness = 0
}

///|
/// Set the VBV buffer size in bits; 0 uses one second of the target bit rate.
/// The value is stored in `vbv_buffer_size_value` units of 16 kbit (max 1023
/// units, about 2 MB).
pub fn Mpeg2Encoder::set_vbv_buffer_size(self : Mpeg2Encoder, bits : Int) -> Unit raise {
  if bits < 0 || bits > 1023 * 16384 {
    fail("Mpeg2Encoder: VBV buffer size must be 0..=16760832 bits")
  }
  if bits > 0 && bits < 16384 {
    fail("Mpeg2Encoder: VBV buffer size must be at least 16384 bits")
  }
  self.vbv_buffer_size = if bits == 0 { 1023 } else { (bits + 16383) / 16384 }
  self.vbv_explicit = bits > 0
  self.rc_q = 0
  self.rc_fullness = 0
}

///|
/// Current virtual VBV buffer fullness in bits (0 before the first picture
/// under rate control).
pub fn Mpeg2Encoder::virtual_buffer_fullness(self : Mpeg2Encoder) -> Int {
  self.rc_fullness
}

///|
/// The 5-bit quantiser_scale_code of the next picture.
fn Mpeg2Encoder::m2e_picture_qcode(self : Mpeg2Encoder) -> Int {
  if self.bit_rate > 0 && self.rc_q != 0 {
    self.rc_q
  } else {
    self.quantiser_scale_code
  }
}

///|
fn m2e_qscale(mpeg1 : Bool, q_scale_type : Bool, qcode : Int) -> Int {
  if !mpeg1 && q_scale_type {
    mpeg2e_non_linear_qscale[qcode]
  } else {
    qcode * 2
  }
}

///|
fn m2e_frame_rate(code : Int) -> Double {
  match code {
    1 => 24000.0 / 1001.0
    2 => 24.0
    3 => 25.0
    4 => 30000.0 / 1001.0
    5 => 30.0
    6 => 50.0
    7 => 60000.0 / 1001.0
    8 => 60.0
    _ => 25.0
  }
}

///|
/// Picture coding extension options for this encoder (all zero for MPEG-1,
/// which has no extension).
fn Mpeg2Encoder::m2e_scan(self : Mpeg2Encoder) -> Array[Int] {
  if !self.mpeg1 && self.alternate_scan {
    mpeg2e_alternate_scan
  } else {
    mpeg2e_zigzag
  }
}

///|
/// Update the rate controller after a coded picture/field of `bits` bits.
/// The virtual buffer starts at `vbv_buffer_size` (or one second of target
/// bits), drains by the per-picture target and fills by the coded size; the
/// next quantiser moves up when it is fuller than 60% and down below 40%.
fn Mpeg2Encoder::m2e_rc_picture_done(self : Mpeg2Encoder, bits : Int) -> Unit {
  if self.bit_rate <= 0 {
    return
  }
  let fps = m2e_frame_rate(self.frame_rate_code)
  let target = (self.bit_rate.to_double() / fps).to_int()
  let target = if target < 1 { 1 } else { target }
  let cap = if self.vbv_explicit {
    self.vbv_buffer_size * 16384
  } else if target * 8 > 16384 {
    target * 8
  } else {
    16384
  }
  if self.rc_q == 0 {
    self.rc_q = self.quantiser_scale_code
    self.rc_fullness = cap
  }
  let mut full = self.rc_fullness - target + bits
  if full < 0 {
    full = 0
  }
  if full > cap {
    full = cap
  }
  self.rc_fullness = full
  let mut q = self.rc_q
  if full * 10 > cap * 6 {
    q = q + q / 4 + 1
  } else if full * 10 < cap * 4 {
    q = q - q / 4 - 1
  }
  if q < 1 {
    q = 1
  }
  if q > 31 {
    q = 31
  }
  self.rc_q = q
}

///|
priv struct M2eWriter {
  out : Array[Byte]
  mut acc : UInt
  mut nbits : Int
  /// MPEG-1 block syntax (8/16-bit escapes) and reconstruction rules.
  mpeg1 : Bool
  /// Effective quantiser scale (`2 * qcode` linear, `non_linear[qcode]`
  /// when `q_scale_type == 1`).
  qscale : Int
  /// Zig-zag scan used for this picture (normal or alternate).
  scan : Array[Int]
  /// MPEG-2 alternate intra VLC table (table B.15) selected by
  /// `intra_vlc_format`.
  intra_vlc : Bool
}

///|
fn M2eWriter::new(
  mpeg1~ : Bool = false,
  qscale~ : Int = 8,
  scan~ : Array[Int] = mpeg2e_zigzag,
  intra_vlc~ : Bool = false,
) -> M2eWriter {
  { out: [], acc: 0U, nbits: 0, mpeg1, qscale, scan, intra_vlc }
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
  // VBR bit_rate_value (18 bits all ones) when no target rate is set,
  // otherwise bit_rate in units of 400 bits/s; marker bit; VBV size in
  // units of 16 kbit.
  if self.bit_rate > 0 {
    w.write((self.bit_rate + 200) / 400, 18)
  } else {
    w.write(0x3FFFF, 18)
  }
  w.write(1, 1)
  w.write(self.vbv_buffer_size, 10)
  w.write(0, 1) // constrained_parameters_flag
  match self.custom_intra_matrix {
    Some(matrix) => {
      w.write(1, 1)
      for i in 0..<64 { w.write(matrix[mpeg2e_zigzag[i]], 8) }
    }
    None => w.write(0, 1)
  }
  match self.custom_inter_matrix {
    Some(matrix) => {
      w.write(1, 1)
      for i in 0..<64 { w.write(matrix[mpeg2e_zigzag[i]], 8) }
    }
    None => w.write(0, 1)
  }
  // sequence_extension (MPEG-2 only; MPEG-1 ends the sequence header here)
  if !self.mpeg1 {
    w.start_code(0xB5)
    w.write(1, 4)
    let profile = self.effective_profile()
    // escx is 1 for the escaped 4:2:2 profile id (same as FFmpeg).
    w.write(if profile == 0 { 1 } else { 0 }, 1)
    w.write(profile, 3)
    let level = if self.level >= 0 {
      self.level
    } else if profile == 0 {
      if self.width <= 720 && self.height <= 608 { 5 } else { 2 }
    } else if self.chroma_444 {
      4
    } else if self.width <= 720 && self.height <= 576 {
      8
    } else if self.width <= 1440 && self.height <= 1152 {
      6
    } else {
      4
    }
    w.write(level, 4)
    w.write(if self.interlaced { 0 } else { 1 }, 1) // progressive_sequence
    w.write(if self.chroma_444 { 3 } else if self.chroma_422 { 2 } else { 1 }, 2)
    w.write(self.width >> 12, 2)
    w.write(self.height >> 12, 2)
    w.write(0, 12) // bit_rate_extension
    w.write(1, 1) // marker
    w.write(0, 8) // vbv_buffer_size_extension
    w.write(0, 1) // low_delay
    w.write(0, 2) // frame_rate_extension_n = 0 -> 1
    w.write(0, 5) // frame_rate_extension_d = 0 -> 1
  }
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
/// The MPEG-1 escape level after the 6-bit run (`mpeg12dec.c` /
/// `mpeg12enc.c`): an 8-bit two's complement value for -127..127; levels
/// outside that range use the 16-bit form (first byte 0x00 for positive
/// levels 128..255, first byte 0x80 followed by a second byte for negative
/// levels -255..-128).
fn m2e_write_escape_level(w : M2eWriter, level : Int) -> Unit {
  let alevel = if level < 0 { -level } else { level }
  if alevel < 128 {
    w.write(level & 0xFF, 8)
  } else if level < 0 {
    // -256..-128: 0x8000 + (level + 256)
    w.write(0x8000 + level + 256, 16)
  } else {
    w.write(level & 0xFFFF, 16)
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
  let ac_codes = if w.intra_vlc { mpeg2e_mpeg2_rl_code } else { mpeg2e_ac_code }
  let ac_bits = if w.intra_vlc { mpeg2e_mpeg2_rl_bits } else { mpeg2e_ac_bits }
  let ac_len = if w.intra_vlc { 111 } else { 111 }
  let mut last_nonzero = 0
  for i in 1..<64 {
    let level = coeffs[i]
    if level != 0 {
      let run = i - last_nonzero - 1
      let alevel = if level < 0 { -level } else { level }
      let mut found = false
      let mut code = 0
      let mut bits = 0
      for k in 0..<ac_len {
        if !found && mpeg2e_ac_run[k] == run && mpeg2e_ac_level[k] == alevel {
          code = ac_codes[k]
          bits = ac_bits[k]
          found = true
        }
      }
      if found {
        let sign = if level < 0 { 1 } else { 0 }
        w.write((code << 1) | sign, bits + 1)
      } else if w.mpeg1 {
        // MPEG-1 escape: 000001 + 6-bit run + 8-bit signed level, extended
        // to 16 bits for levels outside -127..127.
        w.write(1, 6)
        w.write(run, 6)
        m2e_write_escape_level(w, level)
      } else {
        // Escape: 000001 + 6-bit run + 12-bit signed level.
        w.write(1, 6)
        w.write(run, 6)
        w.write(level & 0xFFF, 12)
      }
      last_nonzero = i
    }
  }
  let eob_code = if w.intra_vlc { mpeg2e_mpeg2_rl_code[112] } else { mpeg2e_eob_code }
  let eob_bits = if w.intra_vlc { mpeg2e_mpeg2_rl_bits[112] } else { mpeg2e_eob_bits }
  w.write(eob_code, eob_bits)
}

///|
fn m2e_quantize_block(
  block : Array[Int],
  q : Int,
  coeffs : Array[Int],
  matrix : Array[Int],
  mpeg1 : Bool,
  scan : Array[Int],
) -> Unit {
  let f = m2e_dct(block)
  coeffs[0] = m2e_clamp(m2e_round(f[0] / 8.0), 0, 255)
  let qd = q.to_double()
  // MPEG-1 escapes carry at most 8 magnitude bits.
  let max_level = if mpeg1 { 255 } else { 2047 }
  for i in 1..<64 {
    let j = scan[i]
    let m = matrix[j].to_double()
    let level = m2e_round(f[j] * 16.0 / (qd * m))
    coeffs[i] = m2e_clamp(level, -max_level, max_level)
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
fn m2e_pad_field(src : Bytes, sw : Int, sh : Int, pw : Int, ph : Int, parity : Int) -> Array[Int] {
  let field_height = (sh + 1 - parity) / 2
  let out : Array[Int] = Array::make(pw * ph, 0)
  for y in 0..<ph {
    let sy = (if y < field_height { y } else { field_height - 1 }) * 2 + parity
    for x in 0..<pw {
      let sx = if x < sw { x } else { sw - 1 }
      out[y * pw + x] = src[sy * sw + sx].to_int()
    }
  }
  out
}

///|
fn m2e_reference_field(src : Array[Int], stride : Int, full_height : Int, field_height : Int, parity : Int) -> Array[Int] {
  let field_rows = (full_height + 1 - parity) / 2
  let out : Array[Int] = Array::make(stride * field_height, 0)
  for row in 0..<field_height {
    let source = (if row < field_rows { row } else { field_rows - 1 }) * 2 + parity
    for x in 0..<stride { out[row * stride + x] = src[source * stride + x] }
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
  row_step~ : Int = 1,
) -> Unit {
  for y in 0..<8 {
    for x in 0..<8 {
      block[y * 8 + x] = plane[(y0 + y * row_step) * stride + x0 + x]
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
  row_step~ : Int = 1,
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  @shared.ff_simple_idct_put_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[(y0 + r * row_step) * stride + x0 + x] = tmp[r * 8 + x].to_int()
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
  row_step~ : Int = 1,
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  for r in 0..<8 {
    for x in 0..<8 {
      tmp[r * 8 + x] = m2e_i16(pred[(y0 + r * row_step) * pred_stride + x0 + x])
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[(y0 + r * row_step) * stride + x0 + x] = tmp[r * 8 + x].to_int()
    }
  }
}

///|
/// Rebuild the decoder's intra block coefficients (dequantisation, mismatch
/// control and int16 wrap) so the encoder reference matches the decoder.
/// MPEG-1 has no mismatch control and oddifies the reconstructed AC levels.
fn m2e_intra_recon_block(
  coeffs : Array[Int],
  q : Int,
  blk : Array[Int32],
  matrix : Array[Int],
  mpeg1 : Bool,
  scan : Array[Int],
) -> Unit {
  for i in 0..<64 {
    blk[i] = m2e_i16(0)
  }
  let dc = coeffs[0] << 3
  blk[0] = m2e_i16(dc)
  let mut mismatch = dc ^ 1
  for i in 1..<64 {
    let level = coeffs[i]
    if level != 0 {
      let j = scan[i]
      let m = matrix[j]
      let magnitude = if level < 0 { -level } else { level }
      let v = (magnitude * q * m) >> 4
      let d = if mpeg1 {
        let odd = (v - 1) | 1
        if level < 0 { -odd } else { odd }
      } else if level < 0 {
        -v
      } else {
        v
      }
      mismatch = mismatch ^ d
      blk[j] = m2e_i16(d)
    }
  }
  if !mpeg1 {
    blk[63] = m2e_i16(blk[63].to_int() ^ (mismatch & 1))
  }
}

///|
fn m2e_quantize_block_inter(
  block : Array[Int],
  qscale : Int,
  coeffs : Array[Int],
  matrix : Array[Int],
  mpeg1 : Bool,
  scan : Array[Int],
) -> Bool {
  let f = m2e_dct(block)
  // `qscale` is the effective scale (2*qcode linear, non-linear table
  // otherwise); the dead-zone quantiser is 16/(qcode*matrix).
  let qd = qscale.to_double() * 0.5
  let max_level = if mpeg1 { 255 } else { 2047 }
  let mut nonzero = false
  for i in 0..<64 {
    let j = scan[i]
    let v = f[j]
    let av = if v < 0.0 {
      -v
    } else {
      v
    }
    // The decoder reconstructs (2*|level|+1)*qscale*matrix >> 5.
    let t = av * 16.0 / (qd * matrix[j].to_double())
    let mut level = 0
    if t > 1.5 {
      level = m2e_round((t - 1.0) / 2.0)
      if level < 1 {
        level = 1
      }
    }
    if level > max_level {
      level = max_level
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
  blk : Array[Int32],
  matrix : Array[Int],
) -> Unit {
  for i in 0..<64 {
    blk[i] = m2e_i16(0)
  }
  let q2 = w.qscale
  let scan = w.scan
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
      } else if w.mpeg1 {
        // MPEG-1 escape (see `m2e_write_escape_level`).
        w.write(1, 6)
        w.write(run, 6)
        m2e_write_escape_level(w, level)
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
      let j = scan[idx]
      let alevel = if level < 0 {
        -level
      } else {
        level
      }
      let mut d = ((alevel * 2 + 1) * q2 * matrix[j]) >> 5
      if w.mpeg1 {
        // MPEG-1 non-intra dequantisation oddifies the level; the sign follows.
        d = (d - 1) | 1
      }
      if level < 0 {
        d = -d
      }
      mismatch = mismatch ^ d
      blk[j] = m2e_i16(d)
    }
  }
  if !w.mpeg1 {
    blk[63] = m2e_i16(blk[63].to_int() ^ (mismatch & 1))
  }
}

///|
/// Enable motion search for P and B pictures.
pub fn Mpeg2Encoder::set_motion_search(self : Mpeg2Encoder, enabled : Bool) -> Unit {
  self.motion_search = enabled
}

///|
/// Enable half-pixel refinement when motion search is enabled.
pub fn Mpeg2Encoder::set_half_pel(self : Mpeg2Encoder, enabled : Bool) -> Unit {
  self.half_pel = enabled
}

///|
/// Set the maximum integer-pixel displacement searched in each direction.
pub fn Mpeg2Encoder::set_motion_range(self : Mpeg2Encoder, range : Int) -> Unit raise {
  if range < 1 || range > 15 {
    fail("Mpeg2Encoder: motion range must be in 1..=15")
  }
  self.motion_range = range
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
fn m2e_write_motion(w : M2eWriter, value : Int, previous : Int, fcode : Int) -> Unit {
  let codes = [1, 1, 1, 1, 3, 5, 4, 3, 11, 10, 9, 17, 16, 15, 14, 13, 12]
  let lengths = [1, 2, 3, 4, 6, 7, 7, 7, 9, 9, 9, 10, 10, 10, 10, 10, 10]
  let mut diff = value - previous
  let limit = 16 << (fcode - 1)
  if diff >= limit { diff -= limit * 2 }
  if diff < -limit { diff += limit * 2 }
  let magnitude = if diff < 0 { -diff } else { diff }
  if magnitude == 0 {
    w.write(codes[0], lengths[0])
  } else {
    let shift = fcode - 1
    let code = ((magnitude - 1) >> shift) + 1
    w.write(codes[code], lengths[code])
    w.write(if diff < 0 { 1 } else { 0 }, 1)
    if shift != 0 {
      w.write((magnitude - 1) & ((1 << shift) - 1), shift)
    }
  }
}

///|
fn m2e_write_field_motion(
  w : M2eWriter,
  horizontal : Array[Int],
  vertical : Array[Int],
  reference_fields : Array[Int],
  previous_horizontal : Array[Int],
  previous_vertical : Array[Int],
  fcode : Int,
) -> Unit {
  for field in 0..<2 {
    w.write(reference_fields[field], 1)
    m2e_write_motion(w, horizontal[field], previous_horizontal[field], fcode)
    m2e_write_motion(w, vertical[field], previous_vertical[field] >> 1, fcode)
    previous_horizontal[field] = horizontal[field]
    previous_vertical[field] = vertical[field] * 2
  }
}

///|
fn m2e_write_field_picture_motion(w : M2eWriter, split : Bool, xs : Array[Int], ys : Array[Int], fields : Array[Int], previous_x : Array[Int], previous_y : Array[Int], fcode : Int, write_type~ : Bool = true) -> Unit {
  if write_type { w.write(if split { 2 } else { 1 }, 2) }
  let count = if split { 2 } else { 1 }
  for i in 0..<count {
    w.write(fields[i], 1)
    m2e_write_motion(w, xs[i], previous_x[i], fcode)
    m2e_write_motion(w, ys[i], previous_y[i], fcode)
    previous_x[i] = xs[i]
    previous_y[i] = ys[i]
  }
  if !split {
    previous_x[1] = previous_x[0]
    previous_y[1] = previous_y[0]
  }
}

///|
fn m2e_write_prediction_motion(
  w : M2eWriter,
  field_motion : Bool,
  field_x : Array[Int],
  field_y : Array[Int],
  reference_fields : Array[Int],
  vx : Int,
  vy : Int,
  previous_x : Array[Int],
  previous_y : Array[Int],
  fcode : Int,
) -> Unit {
  if field_motion {
    m2e_write_field_motion(w, field_x, field_y, reference_fields, previous_x, previous_y, fcode)
  } else {
    m2e_write_motion(w, vx, previous_x[0], fcode)
    m2e_write_motion(w, vy, previous_y[0], fcode)
    for field in 0..<2 {
      previous_x[field] = vx
      previous_y[field] = vy
    }
  }
}

///|
fn m2e_find_motion(
  current : Array[Int], reference : Array[Int], stride : Int, height : Int,
  x0 : Int, y0 : Int, range : Int,
) -> (Int, Int) {
  let mut best = 2147483647
  let mut best_x = 0
  let mut best_y = 0
  let offsets = [0]
  for distance in 1..=range {
    offsets.push(-distance)
    offsets.push(distance)
  }
  for dy in offsets {
    for dx in offsets {
      if x0 + dx >= 0 && y0 + dy >= 0 &&
        x0 + dx + 16 <= stride && y0 + dy + 16 <= height {
        let mut sad = if dx == 0 && dy == 0 { 0 } else { 64 }
        for y in 0..<16 {
          for x in 0..<16 {
            let delta = current[(y0 + y) * stride + x0 + x] -
              reference[(y0 + dy + y) * stride + x0 + dx + x]
            sad += if delta < 0 { -delta } else { delta }
          }
          if sad >= best {
            break
          }
        }
        if sad < best {
          best = sad
          best_x = dx
          best_y = dy
        }
      }
    }
  }
  (best_x, best_y)
}

///|
fn m2e_field_motion_cost(current : Array[Int], reference : Array[Int], stride : Int, x0 : Int, y0 : Int, vx : Int, vy : Int, other : Bool) -> Int {
  let mut sad = if vx != 0 || vy != 0 || other { 64 } else { 0 }
  for y in 0..<16 {
    for x in 0..<16 {
      let d = current[(y0 + y) * stride + x0 + x] - m2e_halfpel_prediction(reference, stride, x0 + x, y0 + y, vx, vy)
      sad += if d < 0 { -d } else { d }
    }
  }
  sad
}

///|
fn m2e_choose_field_reference(current : Array[Int], same : Array[Int], other : Array[Int], stride : Int, height : Int, x : Int, y : Int, range : Int, half : Bool, parity : Int) -> (Int, Int, Int) {
  let (dx, dy) = m2e_find_motion(current, same, stride, height, x, y, range)
  let (vx, vy) = if half { m2e_refine_half_motion(current, same, stride, height, x, y, range, dx, dy) } else { (dx * 2, dy * 2) }
  let (odx, ody) = m2e_find_motion(current, other, stride, height, x, y, range)
  let (ovx, ovy) = if half { m2e_refine_half_motion(current, other, stride, height, x, y, range, odx, ody) } else { (odx * 2, ody * 2) }
  if m2e_field_motion_cost(current, other, stride, x, y, ovx, ovy, true) < m2e_field_motion_cost(current, same, stride, x, y, vx, vy, false) {
    (ovx, ovy, 1 - parity)
  } else {
    (vx, vy, parity)
  }
}

///|
fn m2e_find_field_16x8(current : Array[Int], same : Array[Int], other : Array[Int], stride : Int, height : Int, x0 : Int, y0 : Int, range : Int, half : Bool, parity : Int) -> (Int, Int, Int, Int) {
  let offsets = [0]
  for d in 1..=range { offsets.push(-d); offsets.push(d) }
  let mut best = 2147483647
  let mut best_x = 0
  let mut best_y = 0
  let mut best_field = parity
  for reference_field in [parity, 1 - parity] {
    let reference = if reference_field == parity { same } else { other }
    for dy in offsets {
      for dx in offsets {
        if x0 + dx >= 0 && x0 + dx + 16 <= stride && y0 + dy >= 0 && y0 + dy + 8 <= height {
          let mut sad = if dx != 0 || dy != 0 || reference_field != parity { 64 } else { 0 }
          for yy in 0..<8 {
            for xx in 0..<16 {
              let d = current[(y0 + yy) * stride + x0 + xx] - reference[(y0 + yy + dy) * stride + x0 + xx + dx]
              sad += if d < 0 { -d } else { d }
            }
            if sad >= best { break }
          }
          if sad < best { best = sad; best_x = dx * 2; best_y = dy * 2; best_field = reference_field }
        }
      }
    }
  }
  if half {
    let initial_x = best_x
    let initial_y = best_y
    let reference = if best_field == parity { same } else { other }
    for oy in [-1, 0, 1] {
      for ox in [-1, 0, 1] {
        let vx = initial_x + ox
        let vy = initial_y + oy
        if vx >= -range * 2 && vx <= range * 2 && vy >= -range * 2 && vy <= range * 2 &&
          x0 * 2 + vx >= 0 && x0 * 2 + vx <= (stride - 16) * 2 &&
          y0 * 2 + vy >= 0 && y0 * 2 + vy <= (height - 8) * 2 {
          let mut sad = if vx != 0 || vy != 0 || best_field != parity { 64 } else { 0 }
          for yy in 0..<8 {
            for xx in 0..<16 {
              let d = current[(y0 + yy) * stride + x0 + xx] - m2e_halfpel_prediction(reference, stride, x0 + xx, y0 + yy, vx, vy)
              sad += if d < 0 { -d } else { d }
            }
            if sad >= best { break }
          }
          if sad < best { best = sad; best_x = vx; best_y = vy }
        }
      }
    }
  }
  (best_x, best_y, best_field, best)
}

///|
fn m2e_find_field_dual_prime(current : Array[Int], same : Array[Int], other : Array[Int], stride : Int, height : Int, x0 : Int, y0 : Int, range : Int, half : Bool, parity : Int) -> (Int, Int, Int, Int, Int) {
  let (dx, dy) = m2e_find_motion(current, same, stride, height, x0, y0, range)
  let (vx, vy) = if half { m2e_refine_half_motion(current, same, stride, height, x0, y0, range, dx, dy) } else { (dx * 2, dy * 2) }
  let mut best = 2147483647
  let mut best_dx = 0
  let mut best_dy = 0
  for dmx in [-1, 0, 1] {
    for dmy in [-1, 0, 1] {
      let ox = ((vx + (if vx > 0 { 1 } else { 0 })) >> 1) + dmx
      let oy = ((vy + (if vy > 0 { 1 } else { 0 })) >> 1) + dmy + (if parity == 0 { -1 } else { 1 })
      if x0 * 2 + ox >= 0 && x0 * 2 + ox <= (stride - 16) * 2 && y0 * 2 + oy >= 0 && y0 * 2 + oy <= (height - 16) * 2 {
        let mut sad = 96
        for yy in 0..<16 {
          for xx in 0..<16 {
            let a = m2e_halfpel_prediction(same, stride, x0 + xx, y0 + yy, vx, vy)
            let b = m2e_halfpel_prediction(other, stride, x0 + xx, y0 + yy, ox, oy)
            let d = current[(y0 + yy) * stride + x0 + xx] - ((a + b + 1) >> 1)
            sad += if d < 0 { -d } else { d }
          }
          if sad >= best { break }
        }
        if sad < best { best = sad; best_dx = dmx; best_dy = dmy }
      }
    }
  }
  (vx, vy, best_dx, best_dy, best)
}

///|
fn m2e_write_dmv(w : M2eWriter, value : Int) -> Unit {
  if value == 0 { w.write(0, 1) } else { w.write(if value > 0 { 2 } else { 3 }, 2) }
}

///|
fn m2e_write_field_dual_prime(w : M2eWriter, vx : Int, vy : Int, dmx : Int, dmy : Int, previous_x : Array[Int], previous_y : Array[Int], fcode : Int) -> Unit {
  w.write(3, 2)
  m2e_write_motion(w, vx, previous_x[0], fcode)
  m2e_write_dmv(w, dmx)
  m2e_write_motion(w, vy, previous_y[0], fcode)
  m2e_write_dmv(w, dmy)
  previous_x[0] = vx; previous_x[1] = vx
  previous_y[0] = vy; previous_y[1] = vy
}

///|
fn m2e_write_frame_dual_prime(w : M2eWriter, vx : Int, vy : Int, dmx : Int, dmy : Int, previous_x : Array[Int], previous_y : Array[Int], fcode : Int) -> Unit {
  m2e_write_motion(w, vx, previous_x[0], fcode)
  m2e_write_dmv(w, dmx)
  m2e_write_motion(w, vy, previous_y[0] >> 1, fcode)
  m2e_write_dmv(w, dmy)
  for field in 0..<2 { previous_x[field] = vx; previous_y[field] = vy * 2 }
}

///|
/// Half-pixel prediction with the MPEG-2 rounding rules.
fn m2e_halfpel_prediction(
  plane : Array[Int],
  stride : Int,
  x : Int,
  y : Int,
  dx : Int,
  dy : Int,
) -> Int {
  let pos = (y + (dy >> 1)) * stride + x + (dx >> 1)
  let hx = dx & 1
  let hy = dy & 1
  let a = plane[pos]
  if hx == 0 && hy == 0 {
    a
  } else if hy == 0 {
    (a + plane[pos + 1] + 1) >> 1
  } else if hx == 0 {
    (a + plane[pos + stride] + 1) >> 1
  } else {
    (a + plane[pos + 1] + plane[pos + stride] + plane[pos + stride + 1] + 2) >> 2
  }
}

///|
/// Refine an integer motion vector over its half-pixel neighbors.
fn m2e_refine_half_motion(
  current : Array[Int],
  reference : Array[Int],
  stride : Int,
  height : Int,
  x0 : Int,
  y0 : Int,
  range : Int,
  dx : Int,
  dy : Int,
) -> (Int, Int) {
  let mut best = 2147483647
  let mut best_x = dx * 2
  let mut best_y = dy * 2
  for oy in [0, -1, 1] {
    for ox in [0, -1, 1] {
      let vx = dx * 2 + ox
      let vy = dy * 2 + oy
      if vx >= -range * 2 && vx <= range * 2 &&
        vy >= -range * 2 && vy <= range * 2 &&
        x0 * 2 + vx >= 0 && y0 * 2 + vy >= 0 &&
        x0 * 2 + vx <= (stride - 16) * 2 &&
        y0 * 2 + vy <= (height - 16) * 2 {
        let mut sad = if vx == 0 && vy == 0 { 0 } else { 64 }
        for y in 0..<16 {
          for x in 0..<16 {
            let value = m2e_halfpel_prediction(reference, stride, x0 + x, y0 + y, vx, vy)
            let delta = current[(y0 + y) * stride + x0 + x] - value
            sad += if delta < 0 { -delta } else { delta }
          }
          if sad >= best { break }
        }
        if sad < best {
          best = sad
          best_x = vx
          best_y = vy
        }
      }
    }
  }
  (best_x, best_y)
}

///|
/// Predict a sample from one interleaved field using half-pixel vectors.
fn m2e_field_prediction(
  plane : Array[Int],
  stride : Int,
  x : Int,
  field_y : Int,
  parity : Int,
  vx : Int,
  vy : Int,
) -> Int {
  let pos = ((field_y + (vy >> 1)) * 2 + parity) * stride + x + (vx >> 1)
  let hx = vx & 1
  let hy = vy & 1
  let a = plane[pos]
  if hx == 0 && hy == 0 {
    a
  } else if hy == 0 {
    (a + plane[pos + 1] + 1) >> 1
  } else if hx == 0 {
    (a + plane[pos + stride * 2] + 1) >> 1
  } else {
    (a + plane[pos + 1] + plane[pos + stride * 2] +
      plane[pos + stride * 2 + 1] + 2) >> 2
  }
}

///|
fn m2e_frame_dual_derived(vx : Int, vy : Int, dmx : Int, dmy : Int, parity : Int, top_first : Bool) -> (Int, Int) {
  let multiplier = if (parity == 0) == top_first { 1 } else { 3 }
  (((vx * multiplier + (if vx > 0 { 1 } else { 0 })) >> 1) + dmx,
   ((vy * multiplier + (if vy > 0 { 1 } else { 0 })) >> 1) + dmy + (if parity == 0 { -1 } else { 1 }))
}

///|
fn m2e_find_frame_dual_prime(current : Array[Int], reference : Array[Int], stride : Int, height : Int, x0 : Int, field_y0 : Int, top_first : Bool, xs : Array[Int], ys : Array[Int], fields : Array[Int]) -> (Int, Int, Int, Int, Int) {
  let candidates : Array[(Int, Int)] = [(0, 0)]
  for parity in 0..<2 {
    if fields[parity] == parity { candidates.push((xs[parity], ys[parity])) }
  }
  let mut best = 2147483647
  let mut best_x = 0
  let mut best_y = 0
  let mut best_dmx = 0
  let mut best_dmy = 0
  for (vx, vy) in candidates {
    for dmx in [-1, 0, 1] {
      for dmy in [-1, 0, 1] {
        let (x0d, y0d) = m2e_frame_dual_derived(vx, vy, dmx, dmy, 0, top_first)
        let (x1d, y1d) = m2e_frame_dual_derived(vx, vy, dmx, dmy, 1, top_first)
        let mut valid = true
        for (xv, yv) in [(vx, vy), (x0d, y0d), (x1d, y1d)] {
          if x0 * 2 + xv < 0 || x0 * 2 + xv > (stride - 16) * 2 || field_y0 * 2 + yv < 0 || field_y0 * 2 + yv > (height / 2 - 8) * 2 { valid = false }
        }
        if valid {
          let mut sad = 96
          for parity in 0..<2 {
            let (ox, oy) = if parity == 0 { (x0d, y0d) } else { (x1d, y1d) }
            for yy in 0..<8 {
              for xx in 0..<16 {
                let a = m2e_field_prediction(reference, stride, x0 + xx, field_y0 + yy, parity, vx, vy)
                let b = m2e_field_prediction(reference, stride, x0 + xx, field_y0 + yy, 1 - parity, ox, oy)
                let pos = ((field_y0 + yy) * 2 + parity) * stride + x0 + xx
                let d = current[pos] - ((a + b + 1) >> 1)
                sad += if d < 0 { -d } else { d }
              }
            }
          }
          if sad < best { best = sad; best_x = vx; best_y = vy; best_dmx = dmx; best_dmy = dmy }
        }
      }
    }
  }
  (best_x, best_y, best_dmx, best_dmy, best)
}

///|
fn m2e_trunc_half(v : Int) -> Int {
  if v < 0 { -((-v) / 2) } else { v / 2 }
}

///|
fn m2e_apply_frame_dual_prime(source : Array[Int], output : Array[Int], stride : Int, x0 : Int, field_y0 : Int, block_width : Int, field_height : Int, sub_x : Bool, sub_y : Bool, vx : Int, vy : Int, dmx : Int, dmy : Int, top_first : Bool) -> Unit {
  for parity in 0..<2 {
    let (ox, oy) = m2e_frame_dual_derived(vx, vy, dmx, dmy, parity, top_first)
    let mx0 = if sub_x { m2e_trunc_half(vx) } else { vx }
    let my0 = if sub_y { m2e_trunc_half(vy) } else { vy }
    let mx1 = if sub_x { m2e_trunc_half(ox) } else { ox }
    let my1 = if sub_y { m2e_trunc_half(oy) } else { oy }
    for yy in 0..<field_height {
      for xx in 0..<block_width {
        let a = m2e_field_prediction(source, stride, x0 + xx, field_y0 + yy, parity, mx0, my0)
        let b = m2e_field_prediction(source, stride, x0 + xx, field_y0 + yy, 1 - parity, mx1, my1)
        output[((field_y0 + yy) * 2 + parity) * stride + x0 + xx] = (a + b + 1) >> 1
      }
    }
  }
}

///|
fn m2e_find_field_motion(
  current : Array[Int],
  reference : Array[Int],
  stride : Int,
  height : Int,
  x0 : Int,
  field_y0 : Int,
  parity : Int,
  range : Int,
  half_pel : Bool,
) -> (Int, Int, Int) {
  let offsets = [0]
  for distance in 1..=range {
    offsets.push(-distance)
    offsets.push(distance)
  }
  let mut best = 2147483647
  let mut best_x = 0
  let mut best_y = 0
  let mut best_field = parity
  for source_field in [parity, 1 - parity] {
    for dy in offsets {
      for dx in offsets {
        if x0 + dx >= 0 && x0 + dx + 16 <= stride &&
          field_y0 + dy >= 0 && field_y0 + dy + 8 <= height / 2 {
          let mut sad = if dx == 0 && dy == 0 && source_field == parity { 0 } else { 32 }
          for y in 0..<8 {
            for x in 0..<16 {
              let current_pos = ((field_y0 + y) * 2 + parity) * stride + x0 + x
              let source_pos = ((field_y0 + dy + y) * 2 + source_field) * stride + x0 + dx + x
              let delta = current[current_pos] - reference[source_pos]
              sad += if delta < 0 { -delta } else { delta }
            }
            if sad >= best { break }
          }
          if sad < best {
            best = sad
            best_x = dx * 2
            best_y = dy * 2
            best_field = source_field
          }
        }
      }
    }
  }
  if !half_pel {
    return (best_x, best_y, best_field)
  }
  let center_x = best_x
  let center_y = best_y
  for oy in [0, -1, 1] {
    for ox in [0, -1, 1] {
      let vx = center_x + ox
      let vy = center_y + oy
      if vx >= -range * 2 && vx <= range * 2 &&
        vy >= -range * 2 && vy <= range * 2 &&
        x0 * 2 + vx >= 0 && x0 * 2 + vx <= (stride - 16) * 2 &&
        field_y0 * 2 + vy >= 0 &&
        field_y0 * 2 + vy <= (height / 2 - 8) * 2 {
        let mut sad = if vx == 0 && vy == 0 && best_field == parity { 0 } else { 32 }
        for y in 0..<8 {
          for x in 0..<16 {
            let current_pos = ((field_y0 + y) * 2 + parity) * stride + x0 + x
            let value = m2e_field_prediction(reference, stride, x0 + x, field_y0 + y, best_field, vx, vy)
            let delta = current[current_pos] - value
            sad += if delta < 0 { -delta } else { delta }
          }
          if sad >= best { break }
        }
        if sad < best {
          best = sad
          best_x = vx
          best_y = vy
        }
      }
    }
  }
  (best_x, best_y, best_field)
}

///|
fn m2e_predict_fields(
  current : Array[Int],
  source_y : Array[Int],
  source_u : Array[Int],
  source_v : Array[Int],
  output_y : Array[Int],
  output_u : Array[Int],
  output_v : Array[Int],
  width : Int,
  height : Int,
  chroma_stride : Int,
  chroma_width : Int,
  chroma_height : Int,
  mb_x : Int,
  mb_y : Int,
  range : Int,
  search : Bool,
  half_pel : Bool,
) -> (Array[Int], Array[Int], Array[Int]) {
  let horizontal = [0, 0]
  let vertical = [0, 0]
  let reference_fields = [0, 1]
  let lx = mb_x * 16
  let field_y = mb_y * 8
  let cx = mb_x * chroma_width
  let chroma_field_y = mb_y * (chroma_height / 2)
  for field in 0..<2 {
    let (vx, vy, source_field) = if search {
      m2e_find_field_motion(current, source_y, width, height, lx, field_y, field, range, half_pel)
    } else {
      (0, 0, field)
    }
    horizontal[field] = vx
    vertical[field] = vy
    reference_fields[field] = source_field
    for y in 0..<8 {
      for x in 0..<16 {
        let pos = ((field_y + y) * 2 + field) * width + lx + x
        output_y[pos] = m2e_field_prediction(source_y, width, lx + x, field_y + y, source_field, vx, vy)
      }
    }
    let chroma_x = if chroma_width == 16 {
      vx
    } else if vx < 0 {
      -((-vx) / 2)
    } else {
      vx / 2
    }
    let chroma_y = if chroma_height == 16 {
      vy
    } else if vy < 0 {
      -((-vy) / 2)
    } else {
      vy / 2
    }
    for y in 0..<(chroma_height / 2) {
      for x in 0..<chroma_width {
        let pos = ((chroma_field_y + y) * 2 + field) * chroma_stride + cx + x
        output_u[pos] = m2e_field_prediction(
          source_u, chroma_stride, cx + x, chroma_field_y + y, source_field, chroma_x, chroma_y,
        )
        output_v[pos] = m2e_field_prediction(
          source_v, chroma_stride, cx + x, chroma_field_y + y, source_field, chroma_x, chroma_y,
        )
      }
    }
  }
  (horizontal, vertical, reference_fields)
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
  row_step~ : Int = 1,
) -> Unit {
  for y in 0..<8 {
    for x in 0..<8 {
      let off = (y0 + y * row_step) * stride + x0 + x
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
  chroma_width : Int,
  chroma_height : Int,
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
  for y in 0..<chroma_height {
    for x in 0..<chroma_width {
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
fn m2e_average_sad(
  current : Array[Int],
  forward : Array[Int],
  backward : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  size : Int,
) -> Int {
  let mut sad = 0
  for y in 0..<size {
    for x in 0..<size {
      let pos = (y0 + y) * stride + x0 + x
      let prediction = (forward[pos] + backward[pos] + 1) >> 1
      let delta = current[pos] - prediction
      sad += if delta < 0 { -delta } else { delta }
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
  chroma_422 : Bool,
  chroma_444 : Bool,
  field_dct : Bool,
  last_dc : Array[Int],
  block : Array[Int],
  coeffs : Array[Int],
  deq : Array[Int32],
  matrix : Array[Int],
) -> Unit {
  let luma_step = if field_dct { 2 } else { 1 }
  let chroma_step = if field_dct && (chroma_422 || chroma_444) { 2 } else { 1 }
  let chroma_lower = if chroma_step == 2 { 1 } else { 8 }
  for (bx, by) in [(0, 0), (8, 0), (0, 8), (8, 8)] {
    let block_y = ly + (if field_dct { by / 8 } else { by })
    m2e_read_block(py, pw, lx + bx, block_y, block, row_step=luma_step)
    m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
    m2e_write_block(w, coeffs, 0, last_dc)
    m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
    m2e_idct_put(cur_y, pw, lx + bx, block_y, deq, row_step=luma_step)
  }
  m2e_read_block(pu, pcw, cx, cy, block, row_step=chroma_step)
  m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
  m2e_write_block(w, coeffs, 1, last_dc)
  m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
  m2e_idct_put(cur_u, pcw, cx, cy, deq, row_step=chroma_step)
  m2e_read_block(pv, pcw, cx, cy, block, row_step=chroma_step)
  m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
  m2e_write_block(w, coeffs, 2, last_dc)
  m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
  m2e_idct_put(cur_v, pcw, cx, cy, deq, row_step=chroma_step)
  if chroma_422 || chroma_444 {
    m2e_read_block(pu, pcw, cx, cy + chroma_lower, block, row_step=chroma_step)
    m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
    m2e_write_block(w, coeffs, 1, last_dc)
    m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
    m2e_idct_put(cur_u, pcw, cx, cy + chroma_lower, deq, row_step=chroma_step)
    m2e_read_block(pv, pcw, cx, cy + chroma_lower, block, row_step=chroma_step)
    m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
    m2e_write_block(w, coeffs, 2, last_dc)
    m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
    m2e_idct_put(cur_v, pcw, cx, cy + chroma_lower, deq, row_step=chroma_step)
  }
  if chroma_444 {
    for (offset_x, offset_y) in [(8, 0), (8, chroma_lower)] {
      m2e_read_block(pu, pcw, cx + offset_x, cy + offset_y, block, row_step=chroma_step)
      m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
      m2e_write_block(w, coeffs, 1, last_dc)
      m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
      m2e_idct_put(cur_u, pcw, cx + offset_x, cy + offset_y, deq, row_step=chroma_step)
      m2e_read_block(pv, pcw, cx + offset_x, cy + offset_y, block, row_step=chroma_step)
      m2e_quantize_block(block, q, coeffs, matrix, w.mpeg1, w.scan)
      m2e_write_block(w, coeffs, 2, last_dc)
      m2e_intra_recon_block(coeffs, q, deq, matrix, w.mpeg1, w.scan)
      m2e_idct_put(cur_v, pcw, cx + offset_x, cy + offset_y, deq, row_step=chroma_step)
    }
  }
}

///|
fn m2e_encode_inter_block(
  w : M2eWriter,
  coeffs : Array[Int],
  cur_plane : Array[Int],
  ref_plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  deq : Array[Int32],
  matrix : Array[Int],
  row_step~ : Int = 1,
) -> Unit {
  if m2e_has_nonzero(coeffs) {
    m2e_write_inter_block(w, coeffs, deq, matrix)
    m2e_idct_add(cur_plane, stride, x0, y0, ref_plane, stride, deq, row_step~)
  } else {
    // Forced CBP block with an immediate EOB: the decoder leaves the
    // prediction untouched and skips mismatch control for this block.
    w.write(0, 1)
    w.write(mpeg2e_eob_code, mpeg2e_eob_bits)
  }
}

///|
/// Encode one 8-bit planar 4:2:0, 4:2:2 or 4:4:4 frame as an MPEG-2 I picture (picture header,
/// picture coding extension and slices), and keep its reconstruction as the
/// reference for following P pictures. `y` has `width * height` bytes; `u`
/// and `v` follow the selected chroma format. The caller writes
/// `sequence_header()` once before the first picture.
pub fn Mpeg2Encoder::encode_frame(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  self.check_profile()
  self.encode_intra_picture(y, u, v)
}

///|
/// Encode a complete interlaced frame as two I field pictures in display order.
/// The sequence must be configured as interlaced before its header is emitted.
pub fn Mpeg2Encoder::encode_i_field_pair(self : Mpeg2Encoder, y : Bytes, u : Bytes, v : Bytes) -> Bytes raise {
  self.encode_field_pair(y, u, v, 1, self.temporal_reference)
}

///|
/// Encode two P fields using optional field motion search and inter
/// residuals, with intra coding for large changes. Requires a reference frame.
pub fn Mpeg2Encoder::encode_p_field_pair(self : Mpeg2Encoder, y : Bytes, u : Bytes, v : Bytes) -> Bytes raise {
  if !self.has_ref { fail("Mpeg2Encoder: P fields require a previous reference frame") }
  self.encode_field_pair(y, u, v, 2, self.temporal_reference)
}

///|
/// Encode two B fields after both reference frames using forward, backward or
/// bidirectional prediction, with intra coding for large changes.
pub fn Mpeg2Encoder::encode_b_field_pair(self : Mpeg2Encoder, y : Bytes, u : Bytes, v : Bytes, temporal_reference~ : Int) -> Bytes raise {
  if !self.has_previous_ref { fail("Mpeg2Encoder: B fields require two reference frames") }
  if temporal_reference < 0 || temporal_reference > 1023 { fail("Mpeg2Encoder: temporal reference must be in 0..=1023") }
  self.encode_field_pair(y, u, v, 3, temporal_reference)
}

///|
fn Mpeg2Encoder::encode_field_pair(self : Mpeg2Encoder, y : Bytes, u : Bytes, v : Bytes, picture_type : Int, temporal_reference : Int) -> Bytes raise {
  let p_picture = picture_type == 2
  let b_picture = picture_type == 3
  if !self.interlaced {
    fail("Mpeg2Encoder: field pictures require an interlaced sequence")
  }
  let cw = if self.chroma_444 { self.width } else { (self.width + 1) / 2 }
  let ch = if self.chroma_422 || self.chroma_444 { self.height } else { (self.height + 1) / 2 }
  if self.height < 2 || ch < 2 || y.length() != self.width * self.height || u.length() != cw * ch || v.length() != cw * ch {
    fail("Mpeg2Encoder: field pictures require two nonempty fields and matching plane sizes")
  }
  let pw = self.mb_width * 16
  let chroma_width = if self.chroma_444 { 16 } else { 8 }
  let chroma_height = if self.chroma_422 || self.chroma_444 { 16 } else { 8 }
  let pcw = self.mb_width * chroma_width
  let field_mb_height = (self.height + 31) / 32
  let field_height = field_mb_height * 16
  let field_chroma_height = field_mb_height * chroma_height
  let full_y : Array[Int] = Array::make(pw * field_height * 2, 0)
  let full_u : Array[Int] = Array::make(pcw * field_chroma_height * 2, 0)
  let full_v : Array[Int] = Array::make(pcw * field_chroma_height * 2, 0)
  let qcode = self.m2e_picture_qcode()
  let q = m2e_qscale(self.mpeg1, self.q_scale_type, qcode)
  let matrix = match self.custom_intra_matrix { Some(m) => m; None => mpeg2e_intra_matrix }
  let inter_matrix = match self.custom_inter_matrix { Some(m) => m; None => Array::make(64, 16) }
  let w = M2eWriter::new(mpeg1=self.mpeg1, qscale=q, scan=self.m2e_scan(), intra_vlc=!self.mpeg1 && self.intra_vlc_format)
  let mut first_y : Array[Int] = []
  let mut first_u : Array[Int] = []
  let mut first_v : Array[Int] = []
  for field in 0..<2 {
    let parity = if self.top_field_first { field } else { 1 - field }
    let py = m2e_pad_field(y, self.width, self.height, pw, field_height, parity)
    let pu = m2e_pad_field(u, cw, ch, pcw, field_chroma_height, parity)
    let pv = m2e_pad_field(v, cw, ch, pcw, field_chroma_height, parity)
    let source_y = if b_picture { self.previous_y } else { self.ref_y }
    let source_u = if b_picture { self.previous_u } else { self.ref_u }
    let source_v = if b_picture { self.previous_v } else { self.ref_v }
    let old_y : Array[Int] = if p_picture || b_picture { m2e_reference_field(source_y, pw, source_y.length() / pw, field_height, parity) } else { Array::make(pw * field_height, 0) }
    let old_u : Array[Int] = if p_picture || b_picture { m2e_reference_field(source_u, pcw, source_u.length() / pcw, field_chroma_height, parity) } else { Array::make(pcw * field_chroma_height, 0) }
    let old_v : Array[Int] = if p_picture || b_picture { m2e_reference_field(source_v, pcw, source_v.length() / pcw, field_chroma_height, parity) } else { Array::make(pcw * field_chroma_height, 0) }
    let back_y = if b_picture { m2e_reference_field(self.ref_y, pw, self.ref_y.length() / pw, field_height, parity) } else { [] }
    let back_u = if b_picture { m2e_reference_field(self.ref_u, pcw, self.ref_u.length() / pcw, field_chroma_height, parity) } else { [] }
    let back_v = if b_picture { m2e_reference_field(self.ref_v, pcw, self.ref_v.length() / pcw, field_chroma_height, parity) } else { [] }
    // For the second P field, the opposite field belongs to the current frame.
    let other_y = if p_picture && field == 1 && self.motion_search { first_y } else if (p_picture || b_picture) && self.motion_search { m2e_reference_field(source_y, pw, source_y.length() / pw, field_height, 1 - parity) } else { [] }
    let other_u = if p_picture && field == 1 && self.motion_search { first_u } else if (p_picture || b_picture) && self.motion_search { m2e_reference_field(source_u, pcw, source_u.length() / pcw, field_chroma_height, 1 - parity) } else { [] }
    let other_v = if p_picture && field == 1 && self.motion_search { first_v } else if (p_picture || b_picture) && self.motion_search { m2e_reference_field(source_v, pcw, source_v.length() / pcw, field_chroma_height, 1 - parity) } else { [] }
    let other_back_y = if b_picture && self.motion_search { m2e_reference_field(self.ref_y, pw, self.ref_y.length() / pw, field_height, 1 - parity) } else { [] }
    let other_back_u = if b_picture && self.motion_search { m2e_reference_field(self.ref_u, pcw, self.ref_u.length() / pcw, field_chroma_height, 1 - parity) } else { [] }
    let other_back_v = if b_picture && self.motion_search { m2e_reference_field(self.ref_v, pcw, self.ref_v.length() / pcw, field_chroma_height, 1 - parity) } else { [] }
    let average_y = if b_picture { old_y.copy() } else { [] }
    let average_u = if b_picture { old_u.copy() } else { [] }
    let average_v = if b_picture { old_v.copy() } else { [] }
    let cy = old_y.copy()
    let cu = old_u.copy()
    let cv = old_v.copy()
    let pred_y = old_y.copy()
    let pred_u = old_u.copy()
    let pred_v = old_v.copy()
    let back_pred_y = if b_picture { back_y.copy() } else { [] }
    let back_pred_u = if b_picture { back_u.copy() } else { [] }
    let back_pred_v = if b_picture { back_v.copy() } else { [] }
    w.start_code(0x00)
    w.write(temporal_reference, 10)
    w.write(picture_type, 3)
    w.write(0xFFFF, 16)
    if picture_type != 1 {
      w.write(0, 1) // full_pel_forward_vector
      w.write(7, 3) // forward_f_code; MPEG-2 uses the extension
    }
    if picture_type == 3 {
      w.write(0, 1) // full_pel_backward_vector
      w.write(1, 3) // backward_f_code
    }
    w.start_code(0xB5)
    w.write(8, 4)
    let fcode = if self.motion_search && self.motion_range >= 8 { 2 } else { 1 }
    w.write(if p_picture { (fcode << 12) | (fcode << 8) | 0xFF } else if b_picture { (fcode << 12) | (fcode << 8) | (fcode << 4) | fcode } else { 0xFFFF }, 16)
    w.write(0, 2)
    w.write(parity + 1, 2) // top or bottom field
    w.write(0, 1) // top_field_first
    w.write(0, 1) // frame_pred_frame_dct
    w.write(0, 1) // concealment_motion_vectors
    w.write(if self.q_scale_type && !self.mpeg1 { 1 } else { 0 }, 1) // q_scale_type
    w.write(if self.intra_vlc_format && !self.mpeg1 { 1 } else { 0 }, 1) // intra_vlc_format
    w.write(if self.alternate_scan && !self.mpeg1 { 1 } else { 0 }, 1) // alternate_scan
    w.write(0, 1) // repeat_first_field
    w.write(0, 1) // chroma_420_type
    w.write(0, 1) // progressive_frame
    w.write(0, 1) // composite_display_flag
    let block : Array[Int] = Array::make(64, 0)
    let coeffs : Array[Int] = Array::make(64, 0)
    let deq : Array[Int32] = Array::make(64, 0)
    let block_count = if self.chroma_444 { 12 } else if self.chroma_422 { 8 } else { 6 }
    let inter_coeffs : Array[Array[Int]] = Array::makei(block_count, _ => Array::make(64, 0))
    for mb_y in 0..<field_mb_height {
      w.start_code(1 + mb_y)
      w.write(qcode, 5)
      w.write(0, 1)
      let last_dc = [128, 128, 128]
      let mut skipped = 0
      let mut mv_x = 0
      let mut mv_y = 0
      let mut mv_x2 = 0
      let mut mv_y2 = 0
      let mut back_mv_x = 0
      let mut back_mv_y = 0
      let mut back_mv_x2 = 0
      let mut back_mv_y2 = 0
      for mb_x in 0..<self.mb_width {
        let lx = mb_x * 16
        let ly = mb_y * 16
        let cx = mb_x * chroma_width
        let chroma_y = mb_y * chroma_height
        let (vx, vy, selected) = if (p_picture || b_picture) && self.motion_search { m2e_choose_field_reference(py, old_y, other_y, pw, field_height, lx, ly, self.motion_range, self.half_pel, parity) } else { (0, 0, parity) }
        let part_x = [vx, vx]
        let part_y = [vy, vy]
        let part_field = [selected, selected]
        let mut use_16x8 = false
        if (p_picture || b_picture) && self.field_16x8 && self.motion_search {
          let (x0, y0, s0, cost0) = m2e_find_field_16x8(py, old_y, other_y, pw, field_height, lx, ly, self.motion_range, self.half_pel, parity)
          let (x1, y1, s1, cost1) = m2e_find_field_16x8(py, old_y, other_y, pw, field_height, lx, ly + 8, self.motion_range, self.half_pel, parity)
          let chosen = if selected == parity { old_y } else { other_y }
          let full_cost = m2e_field_motion_cost(py, chosen, pw, lx, ly, vx, vy, selected != parity)
          if cost0 + cost1 + 128 < full_cost {
            use_16x8 = true
            part_x[0] = x0; part_x[1] = x1
            part_y[0] = y0; part_y[1] = y1
            part_field[0] = s0; part_field[1] = s1
          }
        }
        let moving = use_16x8 || vx != 0 || vy != 0 || selected != parity
        if moving {
          for part in 0..<2 {
            let reference_y = if part_field[part] == parity { old_y } else { other_y }
            let reference_u = if part_field[part] == parity { old_u } else { other_u }
            let reference_v = if part_field[part] == parity { old_v } else { other_v }
            let px = part_x[part]
            let pyv = part_y[part]
            let mx = if self.chroma_444 { px } else if px < 0 { -((-px) / 2) } else { px / 2 }
            let my = if self.chroma_422 || self.chroma_444 { pyv } else if pyv < 0 { -((-pyv) / 2) } else { pyv / 2 }
            for yy in 0..<8 {
              for xx in 0..<16 { let row = ly + part * 8 + yy; pred_y[row * pw + lx + xx] = m2e_halfpel_prediction(reference_y, pw, lx + xx, row, px, pyv) }
            }
            for yy in 0..<(chroma_height / 2) {
              for xx in 0..<chroma_width {
                let row = chroma_y + part * (chroma_height / 2) + yy
                let pos = row * pcw + cx + xx
                pred_u[pos] = m2e_halfpel_prediction(reference_u, pcw, cx + xx, row, mx, my)
                pred_v[pos] = m2e_halfpel_prediction(reference_v, pcw, cx + xx, row, mx, my)
              }
            }
          }
        }
        let (dual_x, dual_y, dual_dmx, dual_dmy, dual_cost) = if p_picture && self.field_dual_prime && self.motion_search {
          m2e_find_field_dual_prime(py, old_y, other_y, pw, field_height, lx, ly, self.motion_range, self.half_pel, parity)
        } else { (0, 0, 0, 0, 2147483647) }
        let mut dual_prime = false
        if dual_cost < 2147483647 {
          let mut selected_cost = 0
          for yy in 0..<16 {
            for xx in 0..<16 {
              let pos = (ly + yy) * pw + lx + xx
              let d = py[pos] - pred_y[pos]
              selected_cost += if d < 0 { -d } else { d }
            }
          }
          if dual_cost < selected_cost {
            dual_prime = true
            let ox = ((dual_x + (if dual_x > 0 { 1 } else { 0 })) >> 1) + dual_dmx
            let oy = ((dual_y + (if dual_y > 0 { 1 } else { 0 })) >> 1) + dual_dmy + (if parity == 0 { -1 } else { 1 })
            for yy in 0..<16 {
              for xx in 0..<16 {
                let pos = (ly + yy) * pw + lx + xx
                let a = m2e_halfpel_prediction(old_y, pw, lx + xx, ly + yy, dual_x, dual_y)
                let b = m2e_halfpel_prediction(other_y, pw, lx + xx, ly + yy, ox, oy)
                pred_y[pos] = (a + b + 1) >> 1
              }
            }
            let mx0 = if self.chroma_444 { dual_x } else if dual_x < 0 { -((-dual_x) / 2) } else { dual_x / 2 }
            let my0 = if self.chroma_422 || self.chroma_444 { dual_y } else if dual_y < 0 { -((-dual_y) / 2) } else { dual_y / 2 }
            let mx1 = if self.chroma_444 { ox } else if ox < 0 { -((-ox) / 2) } else { ox / 2 }
            let my1 = if self.chroma_422 || self.chroma_444 { oy } else if oy < 0 { -((-oy) / 2) } else { oy / 2 }
            for yy in 0..<chroma_height {
              for xx in 0..<chroma_width {
                let pos = (chroma_y + yy) * pcw + cx + xx
                let u0 = m2e_halfpel_prediction(old_u, pcw, cx + xx, chroma_y + yy, mx0, my0)
                let u1 = m2e_halfpel_prediction(other_u, pcw, cx + xx, chroma_y + yy, mx1, my1)
                let v0 = m2e_halfpel_prediction(old_v, pcw, cx + xx, chroma_y + yy, mx0, my0)
                let v1 = m2e_halfpel_prediction(other_v, pcw, cx + xx, chroma_y + yy, mx1, my1)
                pred_u[pos] = (u0 + u1 + 1) >> 1
                pred_v[pos] = (v0 + v1 + 1) >> 1
              }
            }
          }
        }
        let (back_vx, back_vy, back_selected) = if b_picture && self.motion_search { m2e_choose_field_reference(py, back_y, other_back_y, pw, field_height, lx, ly, self.motion_range, self.half_pel, parity) } else { (0, 0, parity) }
        let back_part_x = [back_vx, back_vx]
        let back_part_y = [back_vy, back_vy]
        let back_part_field = [back_selected, back_selected]
        let mut back_split = false
        if b_picture && self.field_16x8 && self.motion_search {
          let (x0, y0, s0, cost0) = m2e_find_field_16x8(py, back_y, other_back_y, pw, field_height, lx, ly, self.motion_range, self.half_pel, parity)
          let (x1, y1, s1, cost1) = m2e_find_field_16x8(py, back_y, other_back_y, pw, field_height, lx, ly + 8, self.motion_range, self.half_pel, parity)
          let chosen = if back_selected == parity { back_y } else { other_back_y }
          let full_cost = m2e_field_motion_cost(py, chosen, pw, lx, ly, back_vx, back_vy, back_selected != parity)
          if cost0 + cost1 + 128 < full_cost {
            back_split = true
            back_part_x[0] = x0; back_part_x[1] = x1
            back_part_y[0] = y0; back_part_y[1] = y1
            back_part_field[0] = s0; back_part_field[1] = s1
          }
        }
        if b_picture && (back_split || back_vx != 0 || back_vy != 0 || back_selected != parity) {
          for part in 0..<2 {
            let reference_y = if back_part_field[part] == parity { back_y } else { other_back_y }
            let reference_u = if back_part_field[part] == parity { back_u } else { other_back_u }
            let reference_v = if back_part_field[part] == parity { back_v } else { other_back_v }
            let px = back_part_x[part]
            let pyv = back_part_y[part]
            let mx = if self.chroma_444 { px } else if px < 0 { -((-px) / 2) } else { px / 2 }
            let my = if self.chroma_422 || self.chroma_444 { pyv } else if pyv < 0 { -((-pyv) / 2) } else { pyv / 2 }
            for yy in 0..<8 {
              for xx in 0..<16 { let row = ly + part * 8 + yy; back_pred_y[row * pw + lx + xx] = m2e_halfpel_prediction(reference_y, pw, lx + xx, row, px, pyv) }
            }
            for yy in 0..<(chroma_height / 2) {
              for xx in 0..<chroma_width {
                let row = chroma_y + part * (chroma_height / 2) + yy
                let pos = row * pcw + cx + xx
                back_pred_u[pos] = m2e_halfpel_prediction(reference_u, pcw, cx + xx, row, mx, my)
                back_pred_v[pos] = m2e_halfpel_prediction(reference_v, pcw, cx + xx, row, mx, my)
              }
            }
          }
        }
        let mut direction = 0 // 0 forward, 1 backward, 2 bidirectional
        let mut sad = if p_picture || b_picture { m2e_mb_sad(py, pu, pv, pred_y, pred_u, pred_v, pw, pcw, lx, ly, cx, chroma_y, chroma_width, chroma_height) } else { 0 }
        if b_picture {
          for yy in 0..<16 { for xx in 0..<16 { let pos = (ly + yy) * pw + lx + xx; average_y[pos] = (pred_y[pos] + back_pred_y[pos] + 1) >> 1 } }
          for yy in 0..<chroma_height { for xx in 0..<chroma_width { let pos = (chroma_y + yy) * pcw + cx + xx; average_u[pos] = (pred_u[pos] + back_pred_u[pos] + 1) >> 1; average_v[pos] = (pred_v[pos] + back_pred_v[pos] + 1) >> 1 } }
          let backward_sad = m2e_mb_sad(py, pu, pv, back_pred_y, back_pred_u, back_pred_v, pw, pcw, lx, ly, cx, chroma_y, chroma_width, chroma_height)
          let average_sad = m2e_mb_sad(py, pu, pv, average_y, average_u, average_v, pw, pcw, lx, ly, cx, chroma_y, chroma_width, chroma_height)
          if backward_sad < sad { sad = backward_sad; direction = 1 }
          if average_sad < sad { sad = average_sad; direction = 2 }
          if direction != 0 {
            let chosen_y = if direction == 1 { back_pred_y } else { average_y }
            let chosen_u = if direction == 1 { back_pred_u } else { average_u }
            let chosen_v = if direction == 1 { back_pred_v } else { average_v }
            for yy in 0..<16 { for xx in 0..<16 { let pos = (ly + yy) * pw + lx + xx; pred_y[pos] = chosen_y[pos] } }
            for yy in 0..<chroma_height { for xx in 0..<chroma_width { let pos = (chroma_y + yy) * pcw + cx + xx; pred_u[pos] = chosen_u[pos]; pred_v[pos] = chosen_v[pos] } }
          }
        }
        let inter = (p_picture || b_picture) && sad <= 7680
        if inter {
          let sources : Array[Array[Int]] = [py, py, py, py, pu, pv, pu, pv, pu, pv, pu, pv]
          let predictions : Array[Array[Int]] = [pred_y, pred_y, pred_y, pred_y, pred_u, pred_v, pred_u, pred_v, pred_u, pred_v, pred_u, pred_v]
          let outputs : Array[Array[Int]] = [cy, cy, cy, cy, cu, cv, cu, cv, cu, cv, cu, cv]
          let xs = [lx, lx + 8, lx, lx + 8, cx, cx, cx, cx, cx + 8, cx + 8, cx + 8, cx + 8]
          let ys = [ly, ly, ly + 8, ly + 8, chroma_y, chroma_y, chroma_y + 8, chroma_y + 8, chroma_y, chroma_y, chroma_y + 8, chroma_y + 8]
          let strides = [pw, pw, pw, pw, pcw, pcw, pcw, pcw, pcw, pcw, pcw, pcw]
          let mut cbp = 0
          for bi in 0..<block_count {
            m2e_read_residual(sources[bi], predictions[bi], strides[bi], xs[bi], ys[bi], block)
            if m2e_quantize_block_inter(block, q, inter_coeffs[bi], inter_matrix, w.mpeg1, w.scan) {
              cbp = cbp | (1 << (block_count - 1 - bi))
            }
          }
          if p_picture && cbp == 0 && !moving && !dual_prime && mb_x > 0 && mb_x < self.mb_width - 1 {
            skipped += 1
            for c in 0..<3 { last_dc[c] = 128 }
            mv_x = 0
            mv_y = 0
            mv_x2 = 0
            mv_y2 = 0
            continue
          }
          m2e_write_mb_incr(w, skipped)
          skipped = 0
          if moving || b_picture || dual_prime {
            for yy in 0..<16 { for xx in 0..<16 { let pos = (ly + yy) * pw + lx + xx; cy[pos] = pred_y[pos] } }
            for yy in 0..<chroma_height { for xx in 0..<chroma_width { let pos = (chroma_y + yy) * pcw + cx + xx; cu[pos] = pred_u[pos]; cv[pos] = pred_v[pos] } }
          }
          if b_picture {
            if cbp == 0 {
              if direction == 0 { w.write(2, 4) } else if direction == 1 { w.write(2, 3) } else { w.write(2, 2) }
            } else {
              if direction == 0 { w.write(3, 4) } else if direction == 1 { w.write(3, 3) } else { w.write(3, 2) }
            }
            let split = use_16x8 || back_split
            w.write(if split { 2 } else { 1 }, 2)
            if direction != 1 {
              let last_x = [mv_x, mv_x2]
              let last_y = [mv_y, mv_y2]
              m2e_write_field_picture_motion(w, split, part_x, part_y, part_field, last_x, last_y, fcode, write_type=false)
              mv_x = last_x[0]; mv_x2 = last_x[1]
              mv_y = last_y[0]; mv_y2 = last_y[1]
            }
            if direction != 0 {
              let last_x = [back_mv_x, back_mv_x2]
              let last_y = [back_mv_y, back_mv_y2]
              m2e_write_field_picture_motion(w, split, back_part_x, back_part_y, back_part_field, last_x, last_y, fcode, write_type=false)
              back_mv_x = last_x[0]; back_mv_x2 = last_x[1]
              back_mv_y = last_y[0]; back_mv_y2 = last_y[1]
            }
          } else if cbp == 0 {
            w.write(1, 3) // P macroblock with forward motion only
            let last_x = [mv_x, mv_x2]
            let last_y = [mv_y, mv_y2]
            if dual_prime { m2e_write_field_dual_prime(w, dual_x, dual_y, dual_dmx, dual_dmy, last_x, last_y, fcode) } else { m2e_write_field_picture_motion(w, use_16x8, part_x, part_y, part_field, last_x, last_y, fcode) }
            mv_x = last_x[0]; mv_x2 = last_x[1]
            mv_y = last_y[0]; mv_y2 = last_y[1]
          } else {
            if moving || dual_prime {
              w.write(1, 1) // forward motion and coded block pattern
              let last_x = [mv_x, mv_x2]
              let last_y = [mv_y, mv_y2]
              if dual_prime { m2e_write_field_dual_prime(w, dual_x, dual_y, dual_dmx, dual_dmy, last_x, last_y, fcode) } else { m2e_write_field_picture_motion(w, use_16x8, part_x, part_y, part_field, last_x, last_y, fcode) }
              mv_x = last_x[0]; mv_x2 = last_x[1]
              mv_y = last_y[0]; mv_y2 = last_y[1]
            } else {
              w.write(1, 2) // coded block pattern, implicit zero motion
              mv_x = 0
              mv_y = 0
              mv_x2 = 0
              mv_y2 = 0
            }
          }
          if cbp != 0 {
            let extra = block_count - 6
            let base = cbp >> extra
            w.write(mpeg2e_mbpat_code[base], mpeg2e_mbpat_bits[base])
            if extra != 0 { w.write(cbp & ((1 << extra) - 1), extra) }
            for bi in 0..<block_count {
              if (cbp & (1 << (block_count - 1 - bi))) != 0 {
                m2e_encode_inter_block(w, inter_coeffs[bi], outputs[bi], predictions[bi], strides[bi], xs[bi], ys[bi], deq, inter_matrix)
              }
            }
          }
          for c in 0..<3 { last_dc[c] = 128 }
          continue
        }
        m2e_write_mb_incr(w, skipped)
        skipped = 0
        mv_x = 0
        mv_y = 0
        mv_x2 = 0
        mv_y2 = 0
        back_mv_x = 0
        back_mv_y = 0
        back_mv_x2 = 0
        back_mv_y2 = 0
        if picture_type != 1 { w.write(3, 5) } else { w.write(1, 1) }
        m2e_encode_intra_mb(
          w, py, pu, pv, cy, cu, cv, pw, pcw, lx, ly,
          cx, chroma_y, q,
          self.chroma_422, self.chroma_444, false, last_dc, block, coeffs, deq, matrix,
        )
      }
    }
    if field == 0 {
      first_y = cy
      first_u = cu
      first_v = cv
    }
    for row in 0..<field_height {
      let target = row * 2 + parity
      if target < field_height * 2 {
        for x in 0..<pw { full_y[target * pw + x] = cy[row * pw + x] }
      }
    }
    for row in 0..<field_chroma_height {
      let target = row * 2 + parity
      if target < field_chroma_height * 2 {
        for x in 0..<pcw {
          full_u[target * pcw + x] = cu[row * pcw + x]
          full_v[target * pcw + x] = cv[row * pcw + x]
        }
      }
    }
  }
  if picture_type != 3 {
    self.previous_y = self.ref_y
    self.previous_u = self.ref_u
    self.previous_v = self.ref_v
    self.has_previous_ref = self.has_ref
    self.ref_y = full_y
    self.ref_u = full_u
    self.ref_v = full_v
    self.has_ref = true
    self.temporal_reference = (self.temporal_reference + 1) & 0x3FF
  }
  let out = w.finish()
  self.m2e_rc_picture_done(out.length() * 8)
  out
}

///|
/// Encode a B picture after its following reference picture.
pub fn Mpeg2Encoder::encode_b_frame(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  temporal_reference~ : Int,
) -> Bytes raise {
  if !self.mpeg1 && self.effective_profile() == 5 {
    fail("Mpeg2Encoder: Simple Profile does not allow B pictures")
  }
  self.check_profile()
  if !self.has_previous_ref {
    fail("Mpeg2Encoder: B frame requires two reference pictures")
  }
  if temporal_reference < 0 || temporal_reference > 1023 {
    fail("Mpeg2Encoder: temporal reference must be in 0..=1023")
  }
  self.encode_inter_picture(y, u, v, true, temporal_reference)
}

///|
/// Set the display-order temporal reference for the next I or P picture.
pub fn Mpeg2Encoder::set_temporal_reference(
  self : Mpeg2Encoder,
  temporal_reference : Int,
) -> Unit raise {
  if temporal_reference < 0 || temporal_reference > 1023 {
    fail("Mpeg2Encoder: temporal reference must be in 0..=1023")
  }
  self.temporal_reference = temporal_reference
}

///|
fn Mpeg2Encoder::encode_intra_picture(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  let cw = if self.chroma_444 { self.width } else { (self.width + 1) / 2 }
  let ch = if self.chroma_422 || self.chroma_444 { self.height } else { (self.height + 1) / 2 }
  if y.length() != self.width * self.height ||
    u.length() != cw * ch ||
    v.length() != cw * ch {
    fail("Mpeg2Encoder: plane size does not match width/height and chroma format")
  }
  let pw = self.mb_width * 16
  let ph = self.mb_height * 16
  let chroma_width = if self.chroma_444 { 16 } else { 8 }
  let pcw = self.mb_width * chroma_width
  let chroma_height = if self.chroma_422 || self.chroma_444 { 16 } else { 8 }
  let pch = self.mb_height * chroma_height
  let py = m2e_pad_plane(y, self.width, self.height, pw, ph)
  let pu = m2e_pad_plane(u, cw, ch, pcw, pch)
  let pv = m2e_pad_plane(v, cw, ch, pcw, pch)
  let cur_y : Array[Int] = Array::make(pw * ph, 0)
  let cur_u : Array[Int] = Array::make(pcw * pch, 0)
  let cur_v : Array[Int] = Array::make(pcw * pch, 0)
  let qcode = self.m2e_picture_qcode()
  let q = m2e_qscale(self.mpeg1, self.q_scale_type, qcode)
  let w = M2eWriter::new(mpeg1=self.mpeg1, qscale=q, scan=self.m2e_scan(), intra_vlc=!self.mpeg1 && self.intra_vlc_format)
  w.start_code(0x00)
  w.write(self.temporal_reference, 10)
  w.write(1, 3) // pict_type = I
  w.write(0xFFFF, 16) // vbv_delay
  if self.mpeg1 {
    w.write(0, 1) // extra_bit_picture (MPEG-1 has no picture coding extension)
  } else {
    // picture_coding_extension
    w.start_code(0xB5)
    w.write(8, 4) // extension id
    w.write(0xFFFF, 16) // f_code
    w.write(0, 2) // intra_dc_precision = 0
    w.write(3, 2) // picture_structure = frame
    w.write(if self.interlaced && self.top_field_first { 1 } else { 0 }, 1)
    w.write(if self.field_dct || self.field_motion { 0 } else { 1 }, 1) // frame_pred_frame_dct
    w.write(0, 1) // concealment_motion_vectors
    w.write(if self.q_scale_type { 1 } else { 0 }, 1) // q_scale_type
    w.write(if self.intra_vlc_format { 1 } else { 0 }, 1) // intra_vlc_format
    w.write(if self.alternate_scan { 1 } else { 0 }, 1) // alternate_scan
    w.write(0, 1) // repeat_first_field
    w.write(if self.chroma_422 || self.chroma_444 || self.interlaced { 0 } else { 1 }, 1) // chroma_420_type
    w.write(if self.interlaced { 0 } else { 1 }, 1) // progressive_frame
    w.write(0, 1) // composite_display_flag
  }
  let intra_matrix = match self.custom_intra_matrix {
    Some(matrix) => matrix
    None => mpeg2e_intra_matrix
  }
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
      w.write(1, 1) // I-picture intra macroblock
      if self.field_dct || self.field_motion { w.write(if self.field_dct { 1 } else { 0 }, 1) }
      let lx = mb_x * 16
      let ly = mb_y * 16
      let cx = mb_x * chroma_width
      let cy = mb_y * chroma_height
      m2e_encode_intra_mb(
        w, py, pu, pv, cur_y, cur_u, cur_v, pw, pcw, lx, ly, cx, cy, q,
        self.chroma_422, self.chroma_444, self.field_dct, last_dc, block, coeffs, deq, intra_matrix,
      )
    }
  }
  self.previous_y = self.ref_y
  self.previous_u = self.ref_u
  self.previous_v = self.ref_v
  self.has_previous_ref = self.has_ref
  self.ref_y = cur_y
  self.ref_u = cur_u
  self.ref_v = cur_v
  self.has_ref = true
  self.temporal_reference = (self.temporal_reference + 1) & 0x3FF
  let out = w.finish()
  self.m2e_rc_picture_done(out.length() * 8)
  out
}

///|
/// Encode one 8-bit planar 4:2:0, 4:2:2 or 4:4:4 frame as an MPEG-2 P picture referring to the
/// previously encoded (I or P) reconstructed picture. Inter macroblocks use a
/// zero motion vector by default. Optional motion search uses integer-pixel
/// shifts and optional half-pixel refinement. Large changes are coded intra.
pub fn Mpeg2Encoder::encode_p_frame(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  self.check_profile()
  if !self.has_ref {
    fail("Mpeg2Encoder: P frame requires a previous I or P frame")
  }
  self.encode_inter_picture(y, u, v, false, self.temporal_reference)
}

///|
fn Mpeg2Encoder::encode_inter_picture(
  self : Mpeg2Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  b_picture : Bool,
  temporal_reference : Int,
) -> Bytes raise {
  let cw = if self.chroma_444 { self.width } else { (self.width + 1) / 2 }
  let ch = if self.chroma_422 || self.chroma_444 { self.height } else { (self.height + 1) / 2 }
  if y.length() != self.width * self.height ||
    u.length() != cw * ch ||
    v.length() != cw * ch {
    fail("Mpeg2Encoder: plane size does not match width/height and chroma format")
  }
  let pw = self.mb_width * 16
  let ph = self.mb_height * 16
  let chroma_width = if self.chroma_444 { 16 } else { 8 }
  let pcw = self.mb_width * chroma_width
  let chroma_height = if self.chroma_422 || self.chroma_444 { 16 } else { 8 }
  let pch = self.mb_height * chroma_height
  let py = m2e_pad_plane(y, self.width, self.height, pw, ph)
  let pu = m2e_pad_plane(u, cw, ch, pcw, pch)
  let pv = m2e_pad_plane(v, cw, ch, pcw, pch)
  let old_y = if b_picture { self.previous_y } else { self.ref_y }
  let old_u = if b_picture { self.previous_u } else { self.ref_u }
  let old_v = if b_picture { self.previous_v } else { self.ref_v }
  let cur_y = m2e_copy_plane(old_y)
  let cur_u = m2e_copy_plane(old_u)
  let cur_v = m2e_copy_plane(old_v)
  let pred_y = m2e_copy_plane(old_y)
  let pred_u = m2e_copy_plane(old_u)
  let pred_v = m2e_copy_plane(old_v)
  let back_y = if b_picture { m2e_copy_plane(self.ref_y) } else { [] }
  let back_u = if b_picture { m2e_copy_plane(self.ref_u) } else { [] }
  let back_v = if b_picture { m2e_copy_plane(self.ref_v) } else { [] }
  let dual_y = if self.frame_dual_prime && !b_picture { m2e_copy_plane(old_y) } else { [] }
  let dual_u = if self.frame_dual_prime && !b_picture { m2e_copy_plane(old_u) } else { [] }
  let dual_v = if self.frame_dual_prime && !b_picture { m2e_copy_plane(old_v) } else { [] }
  let fcode = if self.motion_search && self.motion_range >= 8 { 2 } else { 1 }
  let qcode = self.m2e_picture_qcode()
  let q = m2e_qscale(self.mpeg1, self.q_scale_type, qcode)
  let w = M2eWriter::new(mpeg1=self.mpeg1, qscale=q, scan=self.m2e_scan(), intra_vlc=!self.mpeg1 && self.intra_vlc_format)
  w.start_code(0x00)
  w.write(temporal_reference, 10)
  w.write(if b_picture { 3 } else { 2 }, 3)
  w.write(0xFFFF, 16) // vbv_delay
  w.write(0, 1) // full_pel_forward_vector
  // MPEG-1 carries the real f_code in the picture header; MPEG-2 uses the extension.
  w.write(if self.mpeg1 { fcode } else { 7 }, 3) // forward_f_code
  if b_picture {
    w.write(0, 1) // full_pel_backward_vector
    w.write(if self.mpeg1 { fcode } else { 1 }, 3) // backward_f_code
  }
  w.write(0, 1) // extra_bit_picture
  if !self.mpeg1 {
    // picture_coding_extension
    w.start_code(0xB5)
    w.write(8, 4) // extension id
    w.write(fcode, 4) // f_code[0][0] (forward horizontal)
    w.write(fcode, 4) // f_code[0][1] (forward vertical)
    w.write(if b_picture { (fcode << 4) | fcode } else { 0xFF }, 8)
    w.write(0, 2) // intra_dc_precision = 0
    w.write(3, 2) // picture_structure = frame
    w.write(if self.interlaced && self.top_field_first { 1 } else { 0 }, 1)
    w.write(if self.field_dct || self.field_motion { 0 } else { 1 }, 1) // frame_pred_frame_dct
    w.write(0, 1) // concealment_motion_vectors
    w.write(if self.q_scale_type { 1 } else { 0 }, 1) // q_scale_type
    w.write(if self.intra_vlc_format { 1 } else { 0 }, 1) // intra_vlc_format
    w.write(if self.alternate_scan { 1 } else { 0 }, 1) // alternate_scan
    w.write(0, 1) // repeat_first_field
    w.write(if self.chroma_422 || self.chroma_444 || self.interlaced { 0 } else { 1 }, 1) // chroma_420_type
    w.write(if self.interlaced { 0 } else { 1 }, 1) // progressive_frame
    w.write(0, 1) // composite_display_flag
  }
  let intra_matrix = match self.custom_intra_matrix {
    Some(matrix) => matrix
    None => mpeg2e_intra_matrix
  }
  let inter_matrix = match self.custom_inter_matrix {
    Some(matrix) => matrix
    None => Array::make(64, 16)
  }
  let block : Array[Int] = Array::make(64, 0)
  let deq : Array[Int32] = Array::make(64, 0)
  let mb_coeffs : Array[Array[Int]] = []
  let block_count = if self.chroma_444 { 12 } else if self.chroma_422 { 8 } else { 6 }
  for _i in 0..<block_count {
    mb_coeffs.push(Array::make(64, 0))
  }
  for mb_y in 0..<self.mb_height {
    w.start_code(1 + mb_y)
    w.write(qcode, 5)
    w.write(0, 1) // extra_bit_slice
    let last_dc = [128, 128, 128]
    let mut skipped = 0
    let mv_x = [0, 0]
    let mv_y = [0, 0]
    let backward_mv_x = [0, 0]
    let backward_mv_y = [0, 0]
    for mb_x in 0..<self.mb_width {
      let lx = mb_x * 16
      let ly = mb_y * 16
      let cx = mb_x * chroma_width
      let cy = mb_y * chroma_height
      let sad = m2e_mb_sad(
        py, pu, pv, old_y, old_u, old_v, pw, pcw, lx, ly, cx, cy, chroma_width, chroma_height,
      )
      let (dx, dy) = if self.motion_search && !self.field_motion {
        m2e_find_motion(py, old_y, pw, ph, lx, ly, self.motion_range)
      } else {
        (0, 0)
      }
      let (vx, vy) = if self.motion_search && self.half_pel && !self.field_motion {
        m2e_refine_half_motion(py, old_y, pw, ph, lx, ly, self.motion_range, dx, dy)
      } else {
        (dx * 2, dy * 2)
      }
      let (field_x, field_y, reference_fields) = if self.field_motion {
        m2e_predict_fields(
          py, old_y, old_u, old_v, pred_y, pred_u, pred_v,
          pw, ph, pcw, chroma_width, chroma_height, mb_x, mb_y,
          self.motion_range, self.motion_search, self.half_pel,
        )
      } else {
        ([0, 0], [0, 0], [0, 1])
      }
      let moving = vx != 0 || vy != 0 ||
        field_x[0] != 0 || field_x[1] != 0 ||
        field_y[0] != 0 || field_y[1] != 0 ||
        reference_fields[0] != 0 || reference_fields[1] != 1
      if moving && !self.field_motion {
        let chroma_x = if self.chroma_444 { vx } else if vx < 0 { -((-vx) / 2) } else { vx / 2 }
        let chroma_y = if self.chroma_422 || self.chroma_444 {
          vy
        } else if vy < 0 {
          -((-vy) / 2)
        } else {
          vy / 2
        }
        for yy in 0..<16 {
          for xx in 0..<16 {
            pred_y[(ly + yy) * pw + lx + xx] =
              m2e_halfpel_prediction(old_y, pw, lx + xx, ly + yy, vx, vy)
          }
        }
        for yy in 0..<chroma_height {
          for xx in 0..<chroma_width {
            let pos = (cy + yy) * pcw + cx + xx
            pred_u[pos] = m2e_halfpel_prediction(old_u, pcw, cx + xx, cy + yy, chroma_x, chroma_y)
            pred_v[pos] = m2e_halfpel_prediction(old_v, pcw, cx + xx, cy + yy, chroma_x, chroma_y)
          }
        }
      }
      let mut predicted_sad = if moving {
        m2e_mb_sad(py, pu, pv, pred_y, pred_u, pred_v, pw, pcw, lx, ly, cx, cy, chroma_width, chroma_height)
      } else {
        sad
      }
      let (dual_x, dual_yv, dual_dmx, dual_dmy, dual_cost) = if self.frame_dual_prime && self.motion_search && !b_picture {
        m2e_find_frame_dual_prime(py, old_y, pw, ph, lx, mb_y * 8, self.top_field_first, field_x, field_y, reference_fields)
      } else { (0, 0, 0, 0, 2147483647) }
      let mut dual_prime = false
      if dual_cost < 2147483647 {
        m2e_apply_frame_dual_prime(old_y, dual_y, pw, lx, mb_y * 8, 16, 8, false, false, dual_x, dual_yv, dual_dmx, dual_dmy, self.top_field_first)
        m2e_apply_frame_dual_prime(old_u, dual_u, pcw, cx, mb_y * (chroma_height / 2), chroma_width, chroma_height / 2, !self.chroma_444, chroma_height == 8, dual_x, dual_yv, dual_dmx, dual_dmy, self.top_field_first)
        m2e_apply_frame_dual_prime(old_v, dual_v, pcw, cx, mb_y * (chroma_height / 2), chroma_width, chroma_height / 2, !self.chroma_444, chroma_height == 8, dual_x, dual_yv, dual_dmx, dual_dmy, self.top_field_first)
        let actual = m2e_mb_sad(py, pu, pv, dual_y, dual_u, dual_v, pw, pcw, lx, ly, cx, cy, chroma_width, chroma_height)
        if actual + 96 < predicted_sad {
          dual_prime = true
          predicted_sad = actual
          for yy in 0..<16 { for xx in 0..<16 { let pos = (ly + yy) * pw + lx + xx; pred_y[pos] = dual_y[pos] } }
          for yy in 0..<chroma_height { for xx in 0..<chroma_width { let pos = (cy + yy) * pcw + cx + xx; pred_u[pos] = dual_u[pos]; pred_v[pos] = dual_v[pos] } }
        }
      }
      // B-picture modes: forward, backward, or the average of both.
      let mut direction = 0
      let (back_dx, back_dy) = if b_picture && self.motion_search && !self.field_motion {
        m2e_find_motion(py, self.ref_y, pw, ph, lx, ly, self.motion_range)
      } else {
        (0, 0)
      }
      let (back_vx, back_vy) = if b_picture && self.motion_search && self.half_pel && !self.field_motion {
        m2e_refine_half_motion(py, self.ref_y, pw, ph, lx, ly, self.motion_range, back_dx, back_dy)
      } else {
        (back_dx * 2, back_dy * 2)
      }
      let (back_field_x, back_field_y, back_reference_fields) = if b_picture && self.field_motion {
        m2e_predict_fields(
          py, self.ref_y, self.ref_u, self.ref_v, back_y, back_u, back_v,
          pw, ph, pcw, chroma_width, chroma_height, mb_x, mb_y,
          self.motion_range, self.motion_search, self.half_pel,
        )
      } else {
        ([0, 0], [0, 0], [0, 1])
      }
      if b_picture {
        if back_vx != 0 || back_vy != 0 {
          let chroma_x = if self.chroma_444 { back_vx } else if back_vx < 0 { -((-back_vx) / 2) } else { back_vx / 2 }
          let chroma_y = if self.chroma_422 || self.chroma_444 {
            back_vy
          } else if back_vy < 0 {
            -((-back_vy) / 2)
          } else {
            back_vy / 2
          }
          for yy in 0..<16 {
            for xx in 0..<16 {
              let pos = (ly + yy) * pw + lx + xx
              back_y[pos] = m2e_halfpel_prediction(self.ref_y, pw, lx + xx, ly + yy, back_vx, back_vy)
            }
          }
          for yy in 0..<chroma_height {
            for xx in 0..<chroma_width {
              let pos = (cy + yy) * pcw + cx + xx
              back_u[pos] = m2e_halfpel_prediction(self.ref_u, pcw, cx + xx, cy + yy, chroma_x, chroma_y)
              back_v[pos] = m2e_halfpel_prediction(self.ref_v, pcw, cx + xx, cy + yy, chroma_x, chroma_y)
            }
          }
        }
        let backward_sad = m2e_mb_sad(
          py, pu, pv, back_y, back_u, back_v, pw, pcw, lx, ly, cx, cy, chroma_width, chroma_height,
        )
        let mut average_sad = m2e_average_sad(py, pred_y, back_y, pw, lx, ly, 16) +
          m2e_average_sad(pu, pred_u, back_u, pcw, cx, cy, 8) +
          m2e_average_sad(pv, pred_v, back_v, pcw, cx, cy, 8)
        if self.chroma_422 || self.chroma_444 {
          average_sad += m2e_average_sad(pu, pred_u, back_u, pcw, cx, cy + 8, 8)
          average_sad += m2e_average_sad(pv, pred_v, back_v, pcw, cx, cy + 8, 8)
        }
        if self.chroma_444 {
          for offset_y in [0, 8] {
            average_sad += m2e_average_sad(pu, pred_u, back_u, pcw, cx + 8, cy + offset_y, 8)
            average_sad += m2e_average_sad(pv, pred_v, back_v, pcw, cx + 8, cy + offset_y, 8)
          }
        }
        if backward_sad < predicted_sad {
          direction = 1
          predicted_sad = backward_sad
        }
        if average_sad < predicted_sad {
          direction = 2
          predicted_sad = average_sad
        }
        if direction != 0 {
          for yy in 0..<16 {
            for xx in 0..<16 {
              let pos = (ly + yy) * pw + lx + xx
              pred_y[pos] = if direction == 1 {
                back_y[pos]
              } else {
                (pred_y[pos] + back_y[pos] + 1) >> 1
              }
            }
          }
          for yy in 0..<chroma_height {
            for xx in 0..<chroma_width {
              let pos = (cy + yy) * pcw + cx + xx
              pred_u[pos] = if direction == 1 {
                back_u[pos]
              } else {
                (pred_u[pos] + back_u[pos] + 1) >> 1
              }
              pred_v[pos] = if direction == 1 {
                back_v[pos]
              } else {
                (pred_v[pos] + back_v[pos] + 1) >> 1
              }
            }
          }
        }
      }
      if predicted_sad > 7680 {
        // Scene change or large local change: code this macroblock as intra.
        m2e_write_mb_incr(w, skipped)
        skipped = 0
        w.write(3, 5) // P-picture macroblock_type = intra (Table B-3)
        if self.field_dct || self.field_motion { w.write(if self.field_dct { 1 } else { 0 }, 1) }
        m2e_encode_intra_mb(
          w, py, pu, pv, cur_y, cur_u, cur_v, pw, pcw, lx, ly, cx, cy, q,
          self.chroma_422, self.chroma_444, self.field_dct, last_dc, block, mb_coeffs[0], deq, intra_matrix,
        )
        for field in 0..<2 {
          mv_x[field] = 0
          mv_y[field] = 0
          backward_mv_x[field] = 0
          backward_mv_y[field] = 0
        }
      } else {
        let mut cbp = 0
        let luma_step = if self.field_dct { 2 } else { 1 }
        let chroma_step = if self.field_dct && chroma_height == 16 { 2 } else { 1 }
        let chroma_lower = if chroma_step == 2 { 1 } else { 8 }
        for (bi, bx, by) in [(0, 0, 0), (1, 8, 0), (2, 0, 8), (3, 8, 8)] {
          let block_y = ly + (if self.field_dct { by / 8 } else { by })
          m2e_read_residual(py, pred_y, pw, lx + bx, block_y, block, row_step=luma_step)
          if m2e_quantize_block_inter(block, q, mb_coeffs[bi], inter_matrix, w.mpeg1, w.scan) {
            cbp = cbp | (1 << (block_count - 1 - bi))
          }
        }
        m2e_read_residual(pu, pred_u, pcw, cx, cy, block, row_step=chroma_step)
        if m2e_quantize_block_inter(block, q, mb_coeffs[4], inter_matrix, w.mpeg1, w.scan) {
          cbp = cbp | (1 << (block_count - 5))
        }
        m2e_read_residual(pv, pred_v, pcw, cx, cy, block, row_step=chroma_step)
        if m2e_quantize_block_inter(block, q, mb_coeffs[5], inter_matrix, w.mpeg1, w.scan) {
          cbp = cbp | (1 << (block_count - 6))
        }
        if self.chroma_422 || self.chroma_444 {
          m2e_read_residual(pu, pred_u, pcw, cx, cy + chroma_lower, block, row_step=chroma_step)
          if m2e_quantize_block_inter(block, q, mb_coeffs[6], inter_matrix, w.mpeg1, w.scan) {
            cbp = cbp | (1 << (block_count - 7))
          }
          m2e_read_residual(pv, pred_v, pcw, cx, cy + chroma_lower, block, row_step=chroma_step)
          if m2e_quantize_block_inter(block, q, mb_coeffs[7], inter_matrix, w.mpeg1, w.scan) {
            cbp = cbp | (1 << (block_count - 8))
          }
        }
        if self.chroma_444 {
          for (base, by) in [(8, 0), (10, chroma_lower)] {
            m2e_read_residual(pu, pred_u, pcw, cx + 8, cy + by, block, row_step=chroma_step)
            if m2e_quantize_block_inter(block, q, mb_coeffs[base], inter_matrix, w.mpeg1, w.scan) {
              cbp = cbp | (1 << (block_count - 1 - base))
            }
            m2e_read_residual(pv, pred_v, pcw, cx + 8, cy + by, block, row_step=chroma_step)
            if m2e_quantize_block_inter(block, q, mb_coeffs[base + 1], inter_matrix, w.mpeg1, w.scan) {
              cbp = cbp | (1 << (block_count - 2 - base))
            }
          }
        }
        let last_in_row = mb_x == self.mb_width - 1
        if !b_picture && cbp == 0 && !moving && !dual_prime && mb_x != 0 && !last_in_row {
          skipped += 1
          for field in 0..<2 {
            mv_x[field] = 0
            mv_y[field] = 0
          }
          for c in 0..<3 {
            last_dc[c] = 128
          }
          continue
        }
        m2e_write_mb_incr(w, skipped)
        skipped = 0
        if moving || dual_prime || direction != 0 {
          for yy in 0..<16 {
            for xx in 0..<16 {
              let pos = (ly + yy) * pw + lx + xx
              cur_y[pos] = pred_y[pos]
            }
          }
          for yy in 0..<chroma_height {
            for xx in 0..<chroma_width {
              let pos = (cy + yy) * pcw + cx + xx
              cur_u[pos] = pred_u[pos]
              cur_v[pos] = pred_v[pos]
            }
          }
        }
        if cbp == 0 {
          // Write motion-only macroblocks for zero residuals that cannot be skipped.
          if b_picture {
            if direction == 1 {
              w.write(2, 3) // backward motion
            } else if direction == 2 {
              w.write(2, 2) // bidirectional motion
            } else {
              w.write(2, 4) // forward motion
            }
          } else {
            w.write(1, 3) // P macroblock: forward motion
          }
          if self.field_dct || self.field_motion { w.write(if dual_prime { 3 } else if self.field_motion { 1 } else { 2 }, 2) }
          if direction != 1 {
            if dual_prime { m2e_write_frame_dual_prime(w, dual_x, dual_yv, dual_dmx, dual_dmy, mv_x, mv_y, fcode) } else {
              m2e_write_prediction_motion(w, self.field_motion, field_x, field_y, reference_fields, vx, vy, mv_x, mv_y, fcode)
            }
          }
          if direction != 0 {
            m2e_write_prediction_motion(
              w, self.field_motion, back_field_x, back_field_y, back_reference_fields, back_vx, back_vy,
              backward_mv_x, backward_mv_y, fcode,
            )
          }
        } else {
          if moving || dual_prime || b_picture {
            if b_picture {
              if direction == 1 {
                w.write(3, 3) // backward motion and pattern
              } else if direction == 2 {
                w.write(3, 2) // bidirectional motion and pattern
              } else {
                w.write(3, 4) // forward motion and pattern
              }
            } else {
              w.write(1, 1) // P macroblock: forward motion and pattern
            }
            if self.field_dct || self.field_motion {
              w.write(if dual_prime { 3 } else if self.field_motion { 1 } else { 2 }, 2)
              w.write(if self.field_dct { 1 } else { 0 }, 1)
            }
            if direction != 1 {
              if dual_prime { m2e_write_frame_dual_prime(w, dual_x, dual_yv, dual_dmx, dual_dmy, mv_x, mv_y, fcode) } else {
                m2e_write_prediction_motion(w, self.field_motion, field_x, field_y, reference_fields, vx, vy, mv_x, mv_y, fcode)
              }
            }
            if direction != 0 {
              m2e_write_prediction_motion(
                w, self.field_motion, back_field_x, back_field_y, back_reference_fields, back_vx, back_vy,
                backward_mv_x, backward_mv_y, fcode,
              )
            }
          } else {
            w.write(1, 2) // coded block pattern with zero motion
            if self.field_dct || self.field_motion { w.write(if self.field_dct { 1 } else { 0 }, 1) }
            for field in 0..<2 {
              mv_x[field] = 0
              mv_y[field] = 0
            }
          }
          let extra_cbp_bits = block_count - 6
          let base_cbp = cbp >> extra_cbp_bits
          w.write(mpeg2e_mbpat_code[base_cbp], mpeg2e_mbpat_bits[base_cbp])
          if extra_cbp_bits != 0 {
            w.write(cbp & ((1 << extra_cbp_bits) - 1), extra_cbp_bits)
          }
          for (bi, bx, by) in [(0, 0, 0), (1, 8, 0), (2, 0, 8), (3, 8, 8)] {
            if (cbp & (1 << (block_count - 1 - bi))) != 0 {
              let block_y = ly + (if self.field_dct { by / 8 } else { by })
              m2e_encode_inter_block(
                w, mb_coeffs[bi], cur_y, pred_y, pw, lx + bx, block_y,
                deq, inter_matrix, row_step=luma_step,
              )
            }
          }
          if (cbp & (1 << (block_count - 5))) != 0 {
            m2e_encode_inter_block(
              w, mb_coeffs[4], cur_u, pred_u, pcw, cx, cy, deq, inter_matrix, row_step=chroma_step,
            )
          }
          if (cbp & (1 << (block_count - 6))) != 0 {
            m2e_encode_inter_block(
              w, mb_coeffs[5], cur_v, pred_v, pcw, cx, cy, deq, inter_matrix, row_step=chroma_step,
            )
          }
          if self.chroma_422 || self.chroma_444 {
            if (cbp & (1 << (block_count - 7))) != 0 {
              m2e_encode_inter_block(
                w, mb_coeffs[6], cur_u, pred_u, pcw, cx, cy + chroma_lower, deq, inter_matrix, row_step=chroma_step,
              )
            }
            if (cbp & (1 << (block_count - 8))) != 0 {
              m2e_encode_inter_block(
                w, mb_coeffs[7], cur_v, pred_v, pcw, cx, cy + chroma_lower, deq, inter_matrix, row_step=chroma_step,
              )
            }
          }
          if self.chroma_444 {
            for (base, by) in [(8, 0), (10, chroma_lower)] {
              if (cbp & (1 << (block_count - 1 - base))) != 0 {
                m2e_encode_inter_block(
                  w, mb_coeffs[base], cur_u, pred_u, pcw, cx + 8, cy + by, deq, inter_matrix, row_step=chroma_step,
                )
              }
              if (cbp & (1 << (block_count - 2 - base))) != 0 {
                m2e_encode_inter_block(
                  w, mb_coeffs[base + 1], cur_v, pred_v, pcw, cx + 8, cy + by, deq, inter_matrix, row_step=chroma_step,
                )
              }
            }
          }
        }
        for c in 0..<3 {
          last_dc[c] = 128
        }
      }
    }
  }
  if !b_picture {
    self.previous_y = self.ref_y
    self.previous_u = self.ref_u
    self.previous_v = self.ref_v
    self.has_previous_ref = true
    self.ref_y = cur_y
    self.ref_u = cur_u
    self.ref_v = cur_v
    self.temporal_reference = (self.temporal_reference + 1) & 0x3FF
  }
  let out = w.finish()
  self.m2e_rc_picture_done(out.length() * 8)
  out
}

///|
/// End-of-sequence start code. Optional for decoders, but makes a complete
/// elementary stream termination explicit.
pub fn mpeg2_sequence_end() -> Bytes {
  b"\x00\x00\x01\xB7"
}




