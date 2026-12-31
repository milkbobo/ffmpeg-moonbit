///|
/// Sequence, picture and GOP header parsing and the start-code loop of the
/// MPEG-1/2 decoder: `decode_chunks` of `libavcodec/mpeg12dec.c` and its
/// header functions, plus the picture bookkeeping of
/// `libavcodec/mpegvideo_dec.c` (`ff_mpv_frame_start`, `ff_mpv_frame_end`).
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2000,2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// See `mpeg12_dec.mbt` for the scope and the license notice.

///|
/// Point the bit reader at a buffer.
pub fn M12Ctx::set_buf(self : M12Ctx, data : Bytes) -> Unit {
  self.gbuf = data
  self.gpos = 0
  self.gsize = data.length() * 8
}

///|
/// `load_matrix`: 64 eight-bit values in zigzag order. Returns false when a
/// value is zero ("matrix damaged").
pub fn M12Ctx::load_matrix(
  self : M12Ctx,
  matrix0 : Array[Int],
  matrix1 : Array[Int]?,
  intra : Bool,
) -> Bool {
  for i in 0..<64 {
    let j = m12_zigzag_scan[i]
    let mut v = self.bits(8)
    if v == 0 {
      return false
    }
    if intra && i == 0 && v != 8 {
      v = 8
    }
    matrix0[j] = v
    match matrix1 {
      Some(m1) => m1[j] = v
      None => ()
    }
  }
  true
}

///|
/// Check the fixed sequence header and both optional matrices before parsing.
fn m12_sequence_header_complete(self : M12Ctx) -> Bool {
  if self.bits_left() < 64 { return false }
  let start = self.gpos
  self.skip(62)
  if self.bit() == 1 { self.skip(512) }
  if self.bits_left() < 1 {
    self.gpos = start
    return false
  }
  if self.bit() == 1 { self.skip(512) }
  let complete = self.bits_left() >= 0
  self.gpos = start
  complete
}

///|
/// `mpeg1_decode_sequence`. A damaged header leaves the matrices it loaded,
/// as upstream does, and is otherwise ignored.
pub fn M12Ctx::decode_sequence(self : M12Ctx) -> Unit {
  let width = self.bits(12)
  let height = self.bits(12)
  self.aspect_ratio_info = self.bits(4)
  self.frame_rate_index = self.bits(4)
  if self.frame_rate_index == 0 || self.frame_rate_index > 13 {
    self.frame_rate_index = 1
  }
  ignore(self.bits(18)) // bit_rate
  if self.bit() == 0 {
    return
  }
  ignore(self.bits(10)) // vbv_buffer_size
  ignore(self.bit()) // constrained_parameters_flag
  if self.bit() == 1 {
    ignore(self.load_matrix(self.chroma_intra_matrix, Some(self.intra_matrix), true))
  } else {
    for i in 0..<64 {
      self.intra_matrix[i] = m12_default_intra_matrix[i]
      self.chroma_intra_matrix[i] = m12_default_intra_matrix[i]
    }
  }
  if self.bit() == 1 {
    ignore(self.load_matrix(self.chroma_inter_matrix, Some(self.inter_matrix), false))
  } else {
    for i in 0..<64 {
      self.inter_matrix[i] = m12_default_non_intra_matrix[i]
      self.chroma_inter_matrix[i] = m12_default_non_intra_matrix[i]
    }
  }
  if self.peek(23) != 0 {
    return
  }
  self.width = width
  self.height = height
  self.video_format = -1
  self.color_primaries = 2
  self.color_transfer = 2
  self.color_matrix = 2
  self.display_width = 0
  self.display_height = 0
  self.display_offsets = []
  // MPEG-1 parameters are set so that MPEG-2 emulates MPEG-1.
  self.progressive_sequence = true
  self.progressive_frame = true
  self.picture_structure = M12_PICT_FRAME
  self.first_field = false
  self.frame_pred_frame_dct = true
  self.chroma_format = 1
  self.is_mpeg2 = false
}

///|
/// `mpeg_decode_sequence_extension`. The reader sits after the 4-bit
/// extension id.
pub fn M12Ctx::decode_sequence_extension(self : M12Ctx) -> Unit {
  self.skip(1) // profile and level escape
  self.profile = self.bits(3)
  self.level = self.bits(4)
  self.progressive_sequence = self.bit() == 1
  self.chroma_format = self.bits(2)
  if self.chroma_format == 0 {
    self.chroma_format = 1
  }
  self.width = self.width | (self.bits(2) << 12)
  self.height = self.height | (self.bits(2) << 12)
  self.skip(12) // bit_rate_extension
  self.skip(1) // marker
  self.skip(8) // vbv_buffer_size_extension
  self.low_delay = self.bit() == 1
  self.frame_rate_ext_num = self.bits(2) + 1
  self.frame_rate_ext_den = self.bits(5) + 1
  self.is_mpeg2 = true
}

///|
/// Decode the sequence display extension within its start-code boundaries.
pub fn M12Ctx::decode_sequence_display_extension(self : M12Ctx) -> Bool {
  if self.bits_left() < 4 { return false }
  let video_format = self.bits(3)
  let has_color = self.bit() == 1
  let needed = if has_color { 53 } else { 29 }
  if self.bits_left() < needed { return false }
  let primaries = if has_color { self.bits(8) } else { 2 }
  let transfer = if has_color { self.bits(8) } else { 2 }
  let matrix = if has_color { self.bits(8) } else { 2 }
  let width = self.bits(14)
  if self.bit() != 1 { return false }
  let height = self.bits(14)
  self.video_format = video_format
  self.color_primaries = primaries
  self.color_transfer = transfer
  self.color_matrix = matrix
  self.display_width = width
  self.display_height = height
  true
}

///|
/// Decode picture display offsets in their original sixteenth-pixel units.
pub fn M12Ctx::decode_picture_display_extension(self : M12Ctx) -> Bool {
  let count = if self.progressive_sequence {
    if self.repeat_first_field { if self.top_field_first { 3 } else { 2 } } else { 1 }
  } else if self.picture_structure == M12_PICT_FRAME {
    if self.repeat_first_field { 3 } else { 2 }
  } else { 1 }
  if self.bits_left() < count * 34 { return false }
  let offsets : Array[(Int32, Int32)] = []
  for _ in 0..<count {
    let x = self.sbits(16)
    if self.bit() != 1 { return false }
    let y = self.sbits(16)
    if self.bit() != 1 { return false }
    offsets.push((x, y))
  }
  if self.picture_structure != M12_PICT_FRAME && self.first_field {
    let combined = self.display_offsets.copy()
    for offset in offsets { combined.push(offset) }
    self.display_offsets = combined
  } else {
    self.display_offsets = offsets
  }
  true
}

///|
fn m12_extension_end(buf : Bytes, start : Int) -> Int {
  let mut i = start
  while i + 3 < buf.length() {
    if buf[i] == b'\x00' && buf[i + 1] == b'\x00' && buf[i + 2] == b'\x01' { return i }
    i += 1
  }
  buf.length()
}

///|
/// `mpeg_decode_quant_matrix_extension`.
pub fn M12Ctx::decode_quant_matrix_extension(self : M12Ctx) -> Unit {
  if self.bit() == 1 {
    ignore(
      self.load_matrix(self.chroma_intra_matrix, Some(self.intra_matrix), true),
    )
  }
  if self.bit() == 1 {
    ignore(
      self.load_matrix(self.chroma_inter_matrix, Some(self.inter_matrix), false),
    )
  }
  if self.bit() == 1 {
    ignore(self.load_matrix(self.chroma_intra_matrix, None, true))
  }
  if self.bit() == 1 {
    ignore(self.load_matrix(self.chroma_inter_matrix, None, false))
  }
}

///|
/// `mpeg_decode_picture_coding_extension`. The reader sits after the
/// extension id. Returns false only when the picture type is missing.
pub fn M12Ctx::decode_picture_coding_extension(self : M12Ctx) -> Bool {
  self.full_pel[0] = 0
  self.full_pel[1] = 0
  for i in 0..<4 {
    let v = self.bits(4)
    self.mpeg_f_code[i] = if v == 0 { 1 } else { v }
  }
  if self.pict_type == 0 && self.inited {
    // Guess the picture type from the motion vector ranges.
    if self.mpeg_f_code[2] == 15 && self.mpeg_f_code[3] == 15 {
      self.pict_type = if self.mpeg_f_code[0] == 15 &&
        self.mpeg_f_code[1] == 15 {
        1
      } else {
        2
      }
    } else {
      self.pict_type = 3
    }
  }
  self.intra_dc_precision = self.bits(2)
  self.picture_structure = self.bits(2)
  self.top_field_first = self.bit() == 1
  self.frame_pred_frame_dct = self.bit() == 1
  self.concealment_motion_vectors = self.bit() == 1
  self.q_scale_type = self.bit() == 1
  self.intra_vlc_format = self.bit() == 1
  self.alternate_scan = self.bit() == 1
  self.repeat_first_field = self.bit() == 1
  ignore(self.bit()) // chroma_420_type
  self.progressive_frame = self.bit() == 1
  // composite_display_flag (MPEG-2 picture coding extension): when set, five
  // further fields follow: v_axis (1), field_sequence (3), sub_carrier (1),
  // burst_amplitude (5), sub_carrier_phase (8).
  self.composite_display_flag = self.bit() == 1
  if self.composite_display_flag {
    self.v_axis = self.bit() == 1
    self.field_sequence = self.bits(3)
    self.sub_carrier = self.bit() == 1
    self.burst_amplitude = self.bits(5)
    self.sub_carrier_phase = self.bits(8)
  } else {
    self.v_axis = false
    self.field_sequence = 0
    self.sub_carrier = false
    self.burst_amplitude = 0
    self.sub_carrier_phase = 0
  }
  self.scan = if self.alternate_scan { m12_alternate_scan } else { m12_zigzag_scan }
  true
}

///|
/// `mpeg1_decode_picture`. Returns false on an invalid picture type.
pub fn M12Ctx::decode_picture(self : M12Ctx) -> Bool {
  self.temporal_reference = self.bits(10)
  self.pict_type = self.bits(3)
  if self.pict_type == 0 || self.pict_type > 3 {
    return false
  }
  ignore(self.bits(16)) // vbv_delay
  if self.pict_type == 2 || self.pict_type == 3 {
    self.full_pel[0] = self.bit()
    let f_code = self.bits(3)
    let f_code = if f_code == 0 { 1 } else { f_code }
    self.mpeg_f_code[0] = f_code
    self.mpeg_f_code[1] = f_code
  }
  if self.pict_type == 3 {
    self.full_pel[1] = self.bit()
    let f_code = self.bits(3)
    let f_code = if f_code == 0 { 1 } else { f_code }
    self.mpeg_f_code[2] = f_code
    self.mpeg_f_code[3] = f_code
  }
  true
}

///|
/// `mpeg_decode_gop`.
pub fn M12Ctx::decode_gop(self : M12Ctx) -> Unit {
  self.timecode_frame_start = self.bits(25).to_int64()
  self.closed_gop = self.bit() == 1
  ignore(self.bit()) // broken_link
}

///|
pub fn m12_gcd(a : Int, b : Int) -> Int {
  let mut x = a
  let mut y = b
  while y != 0 {
    let t = x % y
    x = y
    y = t
  }
  if x == 0 { 1 } else { x }
}

///|
pub fn M12Ctx::frame_rate(self : M12Ctx) -> (Int, Int) {
  let idx = if self.frame_rate_index >= 1 && self.frame_rate_index <= 8 {
    self.frame_rate_index - 1
  } else {
    0
  }
  let (num, den) = m12_frame_rate_tab[idx]
  if self.is_mpeg2 {
    let n = num * self.frame_rate_ext_num
    let d = den * self.frame_rate_ext_den
    let g = m12_gcd(n, d)
    (n / g, d / g)
  } else {
    (num, den)
  }
}

///|
/// `mpeg_decode_postinit`: allocate the macroblock grid when the geometry
/// changed.
pub fn M12Ctx::postinit(self : M12Ctx) -> Unit {
  let a16 = (self.height + 15) / 16 * 16
  let a32 = (self.height + 31) / 32 * 32
  let need = !self.inited ||
    self.mb_coded_width != self.width ||
    self.mb_coded_height != self.height ||
    self.save_chroma_format != self.chroma_format ||
    (self.save_progressive_seq != (if self.progressive_sequence { 1 } else { 0 }) &&
      a16 != a32)
  if !need {
    return
  }
  self.inited = false
  self.cur = None
  self.last = None
  self.next = None
  self.mb_coded_width = self.width
  self.mb_coded_height = self.height
  self.mb_width = (self.width + 15) / 16
  self.mb_height = if self.is_mpeg2 && !self.progressive_sequence {
    (self.height + 31) / 32 * 2
  } else {
    (self.height + 15) / 16
  }
  let shifts = match self.chroma_format {
    1 => (1, 1)
    2 => (1, 0)
    _ => (0, 0)
  }
  self.cxs = shifts.0
  self.cys = shifts.1
  self.save_progressive_seq = if self.progressive_sequence { 1 } else { 0 }
  self.save_chroma_format = self.chroma_format
  self.mb_type_buf = Array::make(self.mb_width * self.mb_height, 0)
  self.inited = true
}

///|
pub fn m12_pix_fmt_name(chroma_format : Int) -> String {
  match chroma_format {
    1 => "yuv420p"
    2 => "yuv422p"
    _ => "yuv444p"
  }
}

///|
/// Box-filter one plane down by `1 << shift` in each direction and append
/// the samples to `out` (rows of `ceil(w / 2^shift)` samples). Used by the
/// reduced-resolution output path; a partial edge cell averages only the
/// samples that exist.
fn m12_downsample_plane(
  src : Array[Int32],
  stride : Int,
  w : Int,
  h : Int,
  shift : Int,
  out : Array[Byte],
) -> Unit {
  let n = 1 << shift
  let ow = (w + n - 1) >> shift
  let oh = (h + n - 1) >> shift
  for r in 0..<oh {
    let y0 = r << shift
    let y1 = if y0 + n < h { y0 + n } else { h }
    for c in 0..<ow {
      let x0 = c << shift
      let x1 = if x0 + n < w { x0 + n } else { w }
      let mut sum = 0
      for y in y0..<y1 {
        let base = y * stride
        for x in x0..<x1 {
          sum += src[base + x].to_int()
        }
      }
      let count = (y1 - y0) * (x1 - x0)
      out.push(((sum + count / 2) / count).to_byte())
    }
  }
}

///|
/// Crop the visible area and pack the planes. With `lowres` above zero the
/// packed output is box-filtered to `ceil(size / 2^lowres)` per dimension.
pub fn m12_crop(p : M12Pic, lowres~ : Int = 0) -> Mpeg12Frame {
  let w = p.meta.width.to_int()
  let h = p.meta.height.to_int()
  let lw = p.meta.log2_chroma_w.to_int()
  let lh = p.meta.log2_chroma_h.to_int()
  if lowres > 0 {
    let n = 1 << lowres
    let ow = (w + n - 1) >> lowres
    let oh = (h + n - 1) >> lowres
    let output_u = if p.meta.codec_tag == "VCR2" { p.v } else { p.u }
    let output_v = if p.meta.codec_tag == "VCR2" { p.u } else { p.v }
    let exp_stride = ((((w + 15) >> 4) << 4) >> lowres)
    if exp_stride > 0 && p.stride.to_int() == exp_stride {
      // Reference pictures were decoded at reduced resolution: crop only.
      let out : Array[Byte] = []
      let st = p.stride.to_int()
      for r in 0..<oh {
        for i in 0..<ow {
          out.push(p.y[r * st + i].to_byte())
        }
      }
      let cw = (ow + (1 << lw) - 1) >> lw
      let ch = (oh + (1 << lh) - 1) >> lh
      let cst = p.cstride.to_int()
      for r in 0..<ch {
        for i in 0..<cw {
          out.push(output_u[r * cst + i].to_byte())
        }
      }
      for r in 0..<ch {
        for i in 0..<cw {
          out.push(output_v[r * cst + i].to_byte())
        }
      }
      return {
        ..p.meta,
        width: ow,
        height: oh,
        data: Bytes::from_array(out),
      }
    }
    // Fallback for a picture allocated before lowres was enabled.
    let out : Array[Byte] = []
    let cw0 = (w + (1 << lw) - 1) >> lw
    let ch0 = (h + (1 << lh) - 1) >> lh
    m12_downsample_plane(p.y, p.stride.to_int(), w, h, lowres, out)
    m12_downsample_plane(output_u, p.cstride.to_int(), cw0, ch0, lowres, out)
    m12_downsample_plane(output_v, p.cstride.to_int(), cw0, ch0, lowres, out)
    return {
      ..p.meta,
      width: ow,
      height: oh,
      data: Bytes::from_array(out),
    }
  }
  let cw = (w + (1 << lw) - 1) >> lw
  let ch = (h + (1 << p.meta.log2_chroma_h.to_int()) - 1) >>
    p.meta.log2_chroma_h.to_int()
  let out : Array[Byte] = []
  let stride = p.stride.to_int()
  for r = 0; r < h; r = r + 1 {
    let base = r * stride
    for i = 0; i < w; i = i + 1 {
      out.push(p.y[base + i].to_byte())
    }
  }
  let cstride = p.cstride.to_int()
  // FFmpeg's VCR2 path exposes the coded chroma planes in the opposite order.
  let output_u = if p.meta.codec_tag == "VCR2" { p.v } else { p.u }
  let output_v = if p.meta.codec_tag == "VCR2" { p.u } else { p.v }
  for r = 0; r < ch; r = r + 1 {
    let base = r * cstride
    for i = 0; i < cw; i = i + 1 {
      out.push(output_u[base + i].to_byte())
    }
  }
  for r = 0; r < ch; r = r + 1 {
    let base = r * cstride
    for i = 0; i < cw; i = i + 1 {
      out.push(output_v[base + i].to_byte())
    }
  }
  { ..p.meta, data: Bytes::from_array(out) }
}

///|
/// How many extra fields the picture repeats (`repeat_pict`).
pub fn M12Ctx::picture_repeat(self : M12Ctx) -> Int {
  if self.repeat_first_field {
    if self.progressive_sequence {
      if self.top_field_first { 4 } else { 2 }
    } else if self.progressive_frame {
      1
    } else {
      0
    }
  } else {
    0
  }
}

///|
/// `ff_mpv_frame_start`: take a new current picture and rotate the
/// references.
pub fn M12Ctx::frame_start(self : M12Ctx) -> Unit {
  self.decoded_mb = Array::make(self.mb_width * self.mb_height, false)
  self.handled_missing_mb = Array::make(self.mb_width * self.mb_height, false)
  self.decoded_motion = Array::make(self.mb_width * self.mb_height, None)
  self.decoded_field_motion = Array::make(self.mb_width * self.mb_height, None)
  self.picture_had_error = false
  let mb_size = 16 >> self.lowres
  let bw = self.mb_width * mb_size
  let bh = self.mb_height * mb_size
  let cxs = self.cxs
  let cys = self.cys
  let cw = bw >> cxs
  let ch = bh >> cys
  let (fr_num, fr_den) = self.frame_rate()
  let cc = Bytes::from_array(self.pending_cc)
  self.pending_cc.clear()
  let afd = self.pending_afd
  let stereo_3d = self.pending_stereo_3d
  self.pending_afd = -1
  self.pending_stereo_3d = ""
  let pic : M12Pic = {
    y: Array::make(bw * bh, 128),
    u: Array::make(cw * ch, 128),
    v: Array::make(cw * ch, 128),
    stride: bw,
    cstride: cw,
    dummy: false,
    meta: {
      width: self.width,
      height: self.height,
      pix_fmt: m12_pix_fmt_name(self.chroma_format),
      codec_tag: self.codec_tag,
      log2_chroma_w: cxs,
      log2_chroma_h: cys,
      data: b"",
      pict_type: self.pict_type,
      interlaced_frame: !self.progressive_frame && !self.progressive_sequence,
      top_field_first: if self.picture_structure == M12_PICT_FRAME {
        self.top_field_first
      } else {
        self.picture_structure == 1
      },
      repeat_pict: self.picture_repeat(),
      temporal_reference: self.temporal_reference,
      closed_gop: self.closed_gop,
      progressive_sequence: self.progressive_sequence,
      frame_rate_num: fr_num,
      frame_rate_den: fr_den,
      profile: self.profile,
      level: self.level,
      gop_timecode: self.timecode_frame_start.to_int(),
      aspect_ratio_info: self.aspect_ratio_info,
      video_format: self.video_format,
      color_primaries: self.color_primaries,
      color_transfer: self.color_transfer,
      color_matrix: self.color_matrix,
      display_width: self.display_width,
      display_height: self.display_height,
      display_offsets: self.display_offsets.copy(),
      a53_cc: cc,
      afd,
      stereo_3d,
      corrupt: false,
      concealed_macroblocks: 0,
      composite_display_flag: self.composite_display_flag,
      v_axis: self.v_axis,
      field_sequence: self.field_sequence,
      sub_carrier: self.sub_carrier,
      burst_amplitude: self.burst_amplitude,
      sub_carrier_phase: self.sub_carrier_phase,
    },
  }
  self.cur = Some(pic)
  if self.pict_type != 3 {
    self.last = self.next
    self.next = Some(pic)
  }
}

///|
/// A stand-in for a missing reference picture with every sample set to
/// `value`.
pub fn M12Ctx::dummy_picture(self : M12Ctx, value : Int) -> M12Pic {
  let mb_size = 16 >> self.lowres
  let bw = self.mb_width * mb_size
  let bh = self.mb_height * mb_size
  let cw = bw >> self.cxs
  let ch = bh >> self.cys
  {
    y: Array::make(bw * bh, value),
    u: Array::make(cw * ch, value),
    v: Array::make(cw * ch, value),
    stride: bw,
    cstride: cw,
    dummy: true,
    meta: {
      width: self.width,
      height: self.height,
      pix_fmt: m12_pix_fmt_name(self.chroma_format),
      codec_tag: self.codec_tag,
      log2_chroma_w: self.cxs,
      log2_chroma_h: self.cys,
      data: b"",
      pict_type: 0,
      interlaced_frame: false,
      top_field_first: false,
      repeat_pict: 0,
      temporal_reference: 0,
      closed_gop: false,
      progressive_sequence: self.progressive_sequence,
      frame_rate_num: 0,
      frame_rate_den: 1,
      profile: self.profile,
      level: self.level,
      gop_timecode: 0,
      aspect_ratio_info: self.aspect_ratio_info,
      video_format: self.video_format,
      color_primaries: self.color_primaries,
      color_transfer: self.color_transfer,
      color_matrix: self.color_matrix,
      display_width: self.display_width,
      display_height: self.display_height,
      display_offsets: [],
      a53_cc: b"",
      afd: -1,
      stereo_3d: "",
      corrupt: false,
      concealed_macroblocks: 0,
      composite_display_flag: false,
      v_axis: false,
      field_sequence: 0,
      sub_carrier: false,
      burst_amplitude: 0,
      sub_carrier_phase: 0,
    },
  }
}

///|
/// `ff_mpv_alloc_dummy_frames`: a missing forward reference becomes a
/// mid-grey picture, a missing backward one a black picture.
pub fn M12Ctx::alloc_dummy_frames(self : M12Ctx) -> Unit {
  if self.last is None && self.pict_type != 1 {
    self.last = Some(self.dummy_picture(128))
  }
  if self.next is None && self.pict_type == 3 {
    self.next = Some(self.dummy_picture(0))
  }
}

///|
/// `mpeg_field_start`: start the picture (or continue it with the second
/// field) and point it at the rows this field owns. Returns false when the
/// data cannot hold the picture or the first field is missing.
pub fn M12Ctx::field_start(self : M12Ctx, buf_size : Int) -> Bool {
  if self.mb_width * self.mb_height * 11 / (33 * 2 * 8) > buf_size {
    return false
  }
  let frame = self.picture_structure == M12_PICT_FRAME
  if self.first_field || frame {
    self.frame_start()
    let cur = self.cur.unwrap()
    self.cur_linesize = cur.stride
    self.cur_uvlinesize = cur.cstride
    self.cur_line_off = 0
    if !frame {
      self.cur_line_off = if self.picture_structure == 2 { 1 } else { 0 }
      self.cur_linesize = cur.stride * 2
      self.cur_uvlinesize = cur.cstride * 2
    }
  } else {
    if self.cur is None {
      return false
    }
    let cur = self.cur.unwrap()
    self.cur_linesize = cur.stride * 2
    self.cur_uvlinesize = cur.cstride * 2
    self.cur_line_off = if self.picture_structure == 2 { 1 } else { 0 }
  }
  self.alloc_dummy_frames()
  true
}

///|
/// `slice_end`: when the last field of a picture is done, hand out the
/// picture that upstream would output now. Returns true when a picture
/// became complete.
pub fn M12Ctx::slice_end(self : M12Ctx, out : Array[Mpeg12Frame]) -> Bool {
  if !self.inited || self.cur is None {
    return false
  }
  if self.first_slice {
    return false
  }
  if self.first_field {
    if self.lowres > 0 {
      self.conceal_missing_lowres(field_only=self.picture_structure - 1)
    } else {
      self.conceal_missing_macroblocks(field_only=self.picture_structure - 1)
    }
    return false
  }
  if self.lowres > 0 {
    self.conceal_missing_lowres()
  } else {
    self.conceal_missing_macroblocks()
  }
  if self.pict_type == 3 || self.low_delay {
    out.push(m12_crop(self.cur.unwrap(), lowres=self.lowres))
  } else {
    match self.last {
      Some(l) => if !l.dummy { out.push(m12_crop(l, lowres=self.lowres)) }
      None => ()
    }
  }
  true
}

///|
/// `last_code` after a picture header, and after a slice.
pub const PICTURE = 0x1FF

///|
pub const SLICE = 0x1FE

///|
/// `decode_chunks` over one packet: 1 when a picture was output, 0 when not,
/// -1 when the packet cannot be decoded further (upstream returns
/// AVERROR_INVALIDDATA from the same spots). A slice that fails is dropped
/// and counted in `pending_errors`.
pub fn M12Ctx::decode_chunks(
  self : M12Ctx,
  buf : Bytes,
  out : Array[Mpeg12Frame],
) -> Int {
  let n = buf.length()
  let mut pos = 0
  let mut last_code = 0
  let mut skip_frame = false
  let mut picture_seen = false
  let mut picture_header_error = false
  while true {
    // avpriv_find_start_code
    let mut sc = -1
    let mut i = pos
    while i + 3 < n {
      if buf[i].to_int() == 0 &&
        buf[i + 1].to_int() == 0 &&
        buf[i + 2].to_int() == 1 {
        sc = buf[i + 3].to_int()
        pos = i + 4
        break
      }
      i = i + 1
    }
    if sc < 0 {
      break
    }
    if sc == 0xB3 {
      // sequence_header_code
      if last_code == 0 {
        self.set_buf(buf)
        self.gpos = pos * 8
        self.gsize = m12_extension_end(buf, pos) * 8
        if m12_sequence_header_complete(self) {
          self.decode_sequence()
          self.sync = true
        } else {
          self.pending_errors += 1
        }
      }
    } else if sc == 0x00 {
      // picture_start_code
      if picture_seen && self.picture_structure == M12_PICT_FRAME {
        // A frame picture has one header; a repeated one is ignored.
      } else {
        picture_seen = true
        if self.width <= 0 || self.height <= 0 {
          return -1
        }
        if last_code == 0 || last_code == SLICE {
          if last_code == SLICE && self.first_field && !self.first_slice {
            if self.lowres > 0 {
              self.conceal_missing_lowres(field_only=self.picture_structure - 1)
            } else {
              self.conceal_missing_macroblocks(field_only=self.picture_structure - 1)
            }
          }
          if !self.first_field { self.display_offsets = [] }
          self.postinit()
          self.set_buf(buf)
          self.gpos = pos * 8
          if !self.decode_picture() {
            self.pict_type = 0
          }
          self.first_slice = true
          last_code = PICTURE
        }
      }
    } else if sc == 0xB5 {
      // extension_start_code
      self.set_buf(buf)
      self.gpos = pos * 8
      self.gsize = m12_extension_end(buf, pos) * 8
      match self.bits(4) {
        1 =>
          if last_code == 0 {
            if self.bits_left() >= 44 {
              self.decode_sequence_extension()
            } else {
              self.pending_errors += 1
            }
          }
        2 =>
          if last_code == 0 {
            ignore(self.decode_sequence_display_extension())
          }
        3 => self.decode_quant_matrix_extension()
        7 =>
          if last_code == PICTURE && self.decode_picture_display_extension() {
            if self.picture_structure != M12_PICT_FRAME && self.first_field {
              match self.cur {
                Some(p) => p.meta = { ..p.meta, display_offsets: self.display_offsets.copy() }
                None => ()
              }
            }
          }
        8 =>
          if last_code == PICTURE {
            if self.bits_left() >= 29 {
              ignore(self.decode_picture_coding_extension())
            } else {
              self.pending_errors += 1
              self.picture_had_error = true
              picture_header_error = true
            }
          }
        _ => () // display and other extensions do not affect pixels
      }
    } else if sc == 0xB2 {
      let end = m12_extension_end(buf, pos)
      self.decode_user_data(buf[pos:end].to_owned())
      if last_code == SLICE || (last_code == PICTURE && self.first_field) {
        self.attach_pending_user_data()
      }
    } else if sc == 0xB8 {
      // group_start_code
      if last_code == 0 {
        self.first_field = false
        self.set_buf(buf)
        self.gpos = pos * 8
        self.decode_gop()
        self.sync = true
      }
    }
    let is_slice = sc >= 0x01 && sc <= 0xAF
    if is_slice && last_code == PICTURE {
      // The first slice of a picture fixes the picture structure.
      if self.progressive_sequence && !self.progressive_frame {
        self.progressive_frame = true
      }
      if self.picture_structure == 0 ||
        (self.progressive_frame && self.picture_structure != M12_PICT_FRAME) {
        self.picture_structure = M12_PICT_FRAME
      }
      if self.picture_structure == M12_PICT_FRAME {
        self.first_field = false
        self.v_edge_pos = 16 * self.mb_height
      } else {
        self.first_field = !self.first_field
        self.v_edge_pos = 8 * self.mb_height
      }
    }
    if is_slice && last_code != 0 {
      let field_pic = if self.picture_structure == M12_PICT_FRAME { 0 } else { 1 }
      let mut mb_y = sc - 0x01
      last_code = SLICE
      // Do not count the next start code as part of a truncated slice header.
      if m12_extension_end(buf, pos) - pos < 2 {
        return -1
      }
      if self.is_mpeg2 && self.mb_height > 2800 / 16 {
        mb_y += (buf[pos].to_int() & 0xE0) << 2
      }
      mb_y = mb_y << field_pic
      if self.picture_structure == 2 {
        mb_y += 1
      }
      if mb_y >= self.mb_height {
        return -1
      }
      if self.last is None && self.pict_type == 3 && !self.closed_gop {
        // B pictures of an open GOP have no forward reference.
        skip_frame = true
        continue
      }
      if self.pict_type == 1 {
        self.sync = true
      }
      if self.next is None && self.pict_type == 2 && !self.sync {
        skip_frame = true
        continue
      }
      if !self.inited || self.pict_type == 0 {
        continue
      }
      if self.first_slice {
        skip_frame = false
        self.first_slice = false
        if !self.field_start(n) {
          return -1
        }
        self.picture_had_error = self.picture_had_error || picture_header_error
      }
      if self.cur is None {
        return -1
      }
      let consumed = self.decode_slice(buf, pos, mb_y)
      if consumed >= 0 {
        pos = pos + consumed
      } else {
        self.pending_errors = self.pending_errors + 1
        self.picture_had_error = true
      }
    }
  }
  let mut got = 0
  if !skip_frame && self.slice_end(out) {
    got = 1
  }
  self.pict_type = 0
  got
}
