///|
/// MoonBit port of the MPEG-4 Part 2 Visual decoder of FFmpeg 9.0.3:
/// `libavcodec/mpeg4videodec.c`, `libavcodec/mpeg4video.c`,
/// `libavcodec/mpeg4data.h`, the H.263/MPEG-4 paths of
/// `libavcodec/ituh263dec.c` and `libavcodec/h263.c`, and the MPEG video
/// reconstruction paths of `libavcodec/mpegvideo_dec.c`,
/// `libavcodec/mpegvideo_motion.c` and `libavcodec/mpegvideo_unquantize.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2010 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices.
///
/// Ported on 2026-12-16, GMC and Studio profile added on 2026-12-24. Scope:
/// 8-bit 4:2:0 rectangular progressive Simple/Advanced Simple Profile streams
/// (VOL/VOP headers, I/P/B VOPs, MPEG and H.263 quantization, intra DC/AC
/// prediction, half- and quarter-pel 16x16 and 8x8 motion compensation,
/// B-frame direct mode), 1/3-point affine GMC S-VOPs, and 8/10-bit Studio
/// profile DPCM/IDCT slices (4:2:0/4:2:2/4:4:4).
/// Not ported: binary/gray shapes, data partitioning, RVLC, scalability,
/// newpred and error concealment.
/// Streams requesting those modes are rejected or counted as errors instead
/// of being decoded incorrectly.

///|
/// One decoded picture: visible yuv420p planes packed Y, Cb, Cr.
pub struct Mpeg4Frame {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
  /// 1 = I, 2 = P, 3 = B.
  pict_type : Int32
  keyframe : Bool
}

///|
priv struct M4Pic {
  width : Int
  height : Int
  pict_type : Int
  mb_height : Int
  y_stride : Int
  c_stride : Int
  y : Array[Int32]
  u : Array[Int32]
  v : Array[Int32]
  grid_w : Int
  cw : Int
  mv_x : Array[Int]
  mv_y : Array[Int]
  mb_8x8 : Array[Bool]
  mb_skip : Array[Bool]
  qscale : Array[Int]
  dc_y : Array[Int]
  dc_u : Array[Int]
  dc_v : Array[Int]
  ac_y : Array[Int32]
  ac_u : Array[Int32]
  ac_v : Array[Int32]
  pix_fmt : String
  c_vis_w : Int
  c_vis_h : Int
}

///|
fn M4Pic::new(
  width : Int,
  height : Int,
  pict_type : Int,
  dummy : Bool,
) -> M4Pic {
  let mb_width = (width + 15) / 16
  let mb_height = (height + 15) / 16
  let y_stride = mb_width * 16
  let c_stride = mb_width * 8
  let y_len = y_stride * mb_height * 16
  let c_len = c_stride * mb_height * 8
  let mut fill = 0
  if dummy {
    fill = 128
  }
  let grid_w = mb_width * 2 + 2
  let grid_h = mb_height * 2 + 2
  let cw = mb_width + 2
  let ch = mb_height + 2
  let dc_y = Array::make(grid_w * grid_h, 1024)
  let dc_u = Array::make(cw * ch, 1024)
  let dc_v = Array::make(cw * ch, 1024)
  {
    width,
    height,
    pict_type,
    mb_height,
    y_stride,
    c_stride,
    y: Array::make(y_len, fill),
    u: Array::make(c_len, fill),
    v: Array::make(c_len, fill),
    grid_w,
    cw,
    mv_x: Array::make(grid_w * grid_h, 0),
    mv_y: Array::make(grid_w * grid_h, 0),
    mb_8x8: Array::make(mb_width * mb_height, false),
    mb_skip: Array::make(mb_width * mb_height, false),
    qscale: Array::make(mb_width * mb_height, 0),
    dc_y,
    dc_u,
    dc_v,
    ac_y: Array::make(grid_w * grid_h * 16, 0),
    ac_u: Array::make(cw * ch * 16, 0),
    ac_v: Array::make(cw * ch * 16, 0),
    pix_fmt: "yuv420p",
    c_vis_w: (width + 1) / 2,
    c_vis_h: (height + 1) / 2,
  }
}

///|
fn M4Pic::new_studio(
  width : Int,
  height : Int,
  pict_type : Int,
  cx_shift : Int,
  cy_shift : Int,
  pix_fmt : String,
) -> M4Pic {
  let mb_width = (width + 15) / 16
  let mb_height = (height + 15) / 16
  let y_stride = mb_width * 16
  let cw_mb = 16 >> cx_shift
  let ch_mb = 16 >> cy_shift
  let c_stride = mb_width * cw_mb
  let y_len = y_stride * mb_height * 16
  let c_len = c_stride * mb_height * ch_mb
  let cw_vis = (width + (1 << cx_shift) - 1) >> cx_shift
  let ch_vis = (height + (1 << cy_shift) - 1) >> cy_shift
  {
    width,
    height,
    pict_type,
    mb_height,
    y_stride,
    c_stride,
    y: Array::make(y_len, 0),
    u: Array::make(c_len, 0),
    v: Array::make(c_len, 0),
    grid_w: 1,
    cw: 1,
    mv_x: Array::make(1, 0),
    mv_y: Array::make(1, 0),
    mb_8x8: Array::make(mb_width * mb_height, false),
    mb_skip: Array::make(mb_width * mb_height, false),
    qscale: Array::make(mb_width * mb_height, 0),
    dc_y: Array::make(1, 0),
    dc_u: Array::make(1, 0),
    dc_v: Array::make(1, 0),
    ac_y: Array::make(1, 0),
    ac_u: Array::make(1, 0),
    ac_v: Array::make(1, 0),
    pix_fmt,
    c_vis_w: cw_vis,
    c_vis_h: ch_vis,
  }
}

///|
fn M4Pic::to_frame(self : M4Pic) -> Mpeg4Frame {
  let w = self.width
  let h = self.height
  if self.pix_fmt == "yuv420p" {
    let cw = (w + 1) / 2
    let ch = (h + 1) / 2
    let out = Array::make(w * h + 2 * cw * ch, b'\x00')
    for y in 0..<h {
      for x in 0..<w {
        out[y * w + x] = self.y[y * self.y_stride + x].to_byte()
      }
    }
    let off = w * h
    for y in 0..<ch {
      for x in 0..<cw {
        out[off + y * cw + x] = self.u[y * self.c_stride + x].to_byte()
        out[off + cw * ch + y * cw + x] = self.v[y * self.c_stride + x].to_byte()
      }
    }
    return {
      width: w,
      height: h,
      pix_fmt: "yuv420p",
      data: Bytes::from_array(out),
      pict_type: self.pict_type,
      keyframe: self.pict_type == 1,
    }
  }
  let cw = self.c_vis_w
  let ch = self.c_vis_h
  let luma_bytes = w * h * 2
  let plane_bytes = cw * ch * 2
  let out = Array::make(luma_bytes + 2 * plane_bytes, b'\x00')
  for y in 0..<h {
    for x in 0..<w {
      let v = self.y[y * self.y_stride + x]
      let o = (y * w + x) * 2
      out[o] = (v & 255).to_byte()
      out[o + 1] = ((v >> 8) & 255).to_byte()
    }
  }
  for y in 0..<ch {
    for x in 0..<cw {
      let u = self.u[y * self.c_stride + x]
      let v = self.v[y * self.c_stride + x]
      let ou = luma_bytes + (y * cw + x) * 2
      out[ou] = (u & 255).to_byte()
      out[ou + 1] = ((u >> 8) & 255).to_byte()
      let ov = luma_bytes + plane_bytes + (y * cw + x) * 2
      out[ov] = (v & 255).to_byte()
      out[ov + 1] = ((v >> 8) & 255).to_byte()
    }
  }
  {
    width: w,
    height: h,
    pix_fmt: self.pix_fmt,
    data: Bytes::from_array(out),
    pict_type: self.pict_type,
    keyframe: self.pict_type == 1,
  }
}

///|
/// MPEG-4 Part 2 video decoder session.
pub struct Mpeg4Decoder {
  priv v_intra_mcbpc : M4Vlc
  priv v_inter_mcbpc : M4Vlc
  priv v_cbpy : M4Vlc
  priv v_mv : M4Vlc
  priv v_dc_lum : M4Vlc
  priv v_dc_chrom : M4Vlc
  priv v_mb_b : M4Vlc
  priv rl_intra : M4Rl
  priv rl_inter : M4Rl
  priv mut gb : M4Bits
  priv mut errors : Int
  // VOL state
  priv mut width : Int
  priv mut height : Int
  priv mut mb_width : Int
  priv mut mb_height : Int
  priv mut vol_valid : Bool
  priv mut vo_type : Int
  priv mut vol_control_parameters : Bool
  priv mut low_delay : Bool
  priv mut shape : Int
  priv mut quant_precision : Int
  priv mut time_increment_bits : Int
  priv mut framerate_num : Int
  priv mut fixed_vop_time_increment : Int
  priv mut progressive_sequence : Bool
  priv mut mpeg_quant : Bool
  priv mut quarter_sample : Bool
  priv mut profile : Int
  priv mut level : Int
  priv mut divx_packed : Bool
  priv mut sar_num : Int
  priv mut sar_den : Int
  priv mut data_partitioning : Bool
  priv mut new_pred : Bool
  priv mut scalability : Bool
  priv mut cplx_i : Int
  priv mut cplx_p : Int
  priv mut cplx_b : Int
  priv mut intra_dc_threshold : Int
  priv intra_matrix : Array[Int]
  priv inter_matrix : Array[Int]
  priv mut time_base : Int64
  priv mut last_time_base : Int64
  priv mut time : Int64
  priv mut last_non_b_time : Int64
  priv mut pp_time : Int64
  priv mut pb_time : Int64
  priv mut picture_number : Int
  priv mut skipped_last_frame : Bool
  priv mut last_pic : M4Pic?
  priv mut next_pic : M4Pic?
  // current VOP state
  priv mut pict_type : Int
  priv mut f_code : Int
  priv mut b_code : Int
  priv mut no_rounding : Bool
  priv mut qscale : Int
  priv mut y_dc_scale : Int
  priv mut c_dc_scale : Int
  priv mut mb_x : Int
  priv mut mb_y : Int
  priv mut resync_markers : Bool
  priv mut slice_mb_x : Int
  priv mut slice_mb_y : Int
  priv mut first_slice_line : Bool
  priv mut mb_intra : Bool
  priv mut ac_pred : Bool
  priv mv0x : Array[Int]
  priv mv0y : Array[Int]
  priv mv1x : Array[Int]
  priv mv1y : Array[Int]
  priv b_last : Array[Int]
  priv mut mv_dir_fwd : Bool
  priv mut mv_dir_bwd : Bool
  priv mut mv_is_8x8 : Bool
  priv blocks : Array[Array[Int32]]
  priv block_coded : Array[Bool]
  priv idct_tmp : Array[Int32]
  priv mut studio_profile : Bool
  priv mut studio_pix_fmt : String
  priv mut rgb : Bool
  priv mut chroma_format : Int
  priv mut chroma_x_shift : Int
  priv mut chroma_y_shift : Int
  priv mut studio_alternate_scan : Bool
  priv mut dct_precision : Int
  priv mut intra_dc_precision : Int
  priv mut q_scale_type : Bool
  priv mut dpcm_direction : Int
  priv studio_dc_luma : M4Vlc
  priv studio_dc_chroma : M4Vlc
  priv studio_ac : Array[M4Vlc]
  priv sprite_traj_vlc : M4Vlc
  priv studio_chroma_intra_matrix : Array[Int]
  priv last_dc : Array[Int]
  priv block32 : Array[Array[Int]]
  priv dpcm_mb : Array[Array[Int]]
  priv mut mcsel : Bool
  priv mut vol_sprite_usage : Int
  priv mut num_sprite_warping_points : Int
  priv mut sprite_warping_accuracy : Int
  priv mut real_sprite_warping_points : Int
  priv sprite_offset : Array[Int]
  priv sprite_delta : Array[Int]
  priv sprite_shift : Array[Int]
}

///|
pub fn Mpeg4Decoder::new() -> Mpeg4Decoder {
  {
    v_intra_mcbpc: m4_vlc_build(m4_intra_mcbpc_code, m4_intra_mcbpc_bits),
    v_inter_mcbpc: m4_vlc_build(m4_inter_mcbpc_code, m4_inter_mcbpc_bits),
    v_cbpy: m4_vlc_build_pairs(m4_cbpy_tab, 16),
    v_mv: m4_vlc_build_pairs(m4_mv_tab, 33),
    v_dc_lum: m4_vlc_build_pairs(m4_dc_lum_tab, 13),
    v_dc_chrom: m4_vlc_build_pairs(m4_dc_chrom_tab, 13),
    v_mb_b: m4_vlc_build_pairs(m4_mb_type_b_tab, 4),
    rl_intra: m4_rl_build(m4_intra_vlc, 102, 67, m4_intra_run, m4_intra_level),
    rl_inter: m4_rl_build(m4_inter_vlc, 102, 58, m4_inter_run, m4_inter_level),
    gb: M4Bits::new_at(Bytes::make(0, b'\x00'), 0),
    errors: 0,
    width: 0,
    height: 0,
    mb_width: 0,
    mb_height: 0,
    vol_valid: false,
    vo_type: 0,
    vol_control_parameters: false,
    low_delay: false,
    shape: 0,
    quant_precision: 5,
    time_increment_bits: 4,
    framerate_num: 0,
    fixed_vop_time_increment: 0,
    progressive_sequence: true,
    mpeg_quant: false,
    quarter_sample: false,
    profile: -99,
    level: -99,
    divx_packed: false,
    sar_num: 0,
    sar_den: 0,
    data_partitioning: false,
    new_pred: false,
    scalability: false,
    cplx_i: 0,
    cplx_p: 0,
    cplx_b: 0,
    intra_dc_threshold: 99,
    intra_matrix: m4_default_intra_matrix.copy(),
    inter_matrix: m4_default_non_intra_matrix.copy(),
    time_base: 0L,
    last_time_base: 0L,
    time: 0L,
    last_non_b_time: 0L,
    pp_time: 0L,
    pb_time: 0L,
    picture_number: 0,
    skipped_last_frame: false,
    last_pic: None,
    next_pic: None,
    pict_type: 0,
    f_code: 1,
    b_code: 1,
    no_rounding: false,
    qscale: 1,
    y_dc_scale: 8,
    c_dc_scale: 8,
    mb_x: 0,
    mb_y: 0,
    resync_markers: false,
    slice_mb_x: 0,
    slice_mb_y: 0,
    first_slice_line: true,
    mb_intra: false,
    ac_pred: false,
    mv0x: Array::make(4, 0),
    mv0y: Array::make(4, 0),
    mv1x: Array::make(4, 0),
    mv1y: Array::make(4, 0),
    b_last: Array::make(4, 0),
    mv_dir_fwd: false,
    mv_dir_bwd: false,
    mv_is_8x8: false,
    blocks: Array::makei(6, fn(_i : Int) -> Array[Int32] {
      Array::make(64, 0)
    }),
    block_coded: Array::make(6, false),
    idct_tmp: Array::make(64, 0),
    studio_profile: false,
    studio_pix_fmt: "yuv422p10le",
    rgb: false,
    chroma_format: 1,
    chroma_x_shift: 1,
    chroma_y_shift: 1,
    studio_alternate_scan: false,
    dct_precision: 0,
    intra_dc_precision: 0,
    q_scale_type: false,
    dpcm_direction: 0,
    studio_dc_luma: m4_studio_dc_luma_build(),
    studio_dc_chroma: m4_studio_dc_chroma_build(),
    studio_ac: m4_studio_ac_build_all(),
    sprite_traj_vlc: m4_sprite_traj_build(),
    studio_chroma_intra_matrix: m4_default_intra_matrix.copy(),
    last_dc: Array::make(3, 0),
    block32: Array::makei(12, fn(_i : Int) -> Array[Int] { Array::make(64, 0) }),
    dpcm_mb: Array::makei(3, fn(_i : Int) -> Array[Int] { Array::make(256, 0) }),
    mcsel: false,
    vol_sprite_usage: 0,
    num_sprite_warping_points: 0,
    sprite_warping_accuracy: 0,
    real_sprite_warping_points: 0,
    sprite_offset: Array::make(4, 0),
    sprite_delta: Array::make(4, 0),
    sprite_shift: Array::make(2, 0),
  }
}

///|
pub fn Mpeg4Decoder::error_count(self : Mpeg4Decoder) -> Int {
  self.errors
}

///|
/// Probe VOL dimensions and frame rate (resolution / frame period) without
/// decoding a frame. Falls back to the smallest positive VOP time delta
/// when the VOL does not set `fixed_vop_rate`.
pub fn Mpeg4Decoder::probe_stream(
  self : Mpeg4Decoder,
  data : Bytes,
) -> (Int, Int, Int, Int) {
  ignore(self.scan(data, false))
  if self.errors != 0 || self.width <= 0 || self.height <= 0 {
    return (0, 0, 0, 0)
  }
  if self.fixed_vop_time_increment > 0 {
    return (
      self.width,
      self.height,
      self.framerate_num,
      self.fixed_vop_time_increment,
    )
  }
  let times : Array[Int] = []
  let n = data.length()
  let mut i = 0
  while i + 4 <= n && times.length() < 8 {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 &&
      data[i + 3].to_int() == 0xb6 {
      let gb = M4Bits::new_at(data, i + 4)
      let pict_type = gb.bits(2)
      if pict_type != 3 {
        let mut time_incr = 0
        let mut ok = true
        while gb.bit() != 0 {
          time_incr += 1
          if time_incr > 64 {
            ok = false
            break
          }
        }
        if ok {
          ignore(gb.bit())
          let bits = if self.time_increment_bits > 0 {
            self.time_increment_bits
          } else {
            1
          }
          let time_increment = gb.bits(bits)
          times.push(time_incr * self.framerate_num + time_increment)
        }
      }
    }
    i += 1
  }
  let mut best = 0
  for a in 0..<times.length() {
    for b in (a + 1)..<times.length() {
      let diff = if times[b] > times[a] {
        times[b] - times[a]
      } else {
        times[a] - times[b]
      }
      if diff > 0 && (best == 0 || diff < best) {
        best = diff
      }
    }
  }
  (self.width, self.height, self.framerate_num, best)
}

///|
pub fn Mpeg4Decoder::reset(self : Mpeg4Decoder) -> Unit {
  self.errors = 0
  self.width = 0
  self.height = 0
  self.mb_width = 0
  self.mb_height = 0
  self.vol_valid = false
  self.quant_precision = 5
  self.time_increment_bits = 4
  self.framerate_num = 0
  self.fixed_vop_time_increment = 0
  self.mpeg_quant = false
  self.low_delay = false
  self.last_pic = None
  self.next_pic = None
  self.time_base = 0L
  self.last_time_base = 0L
  self.time = 0L
  self.last_non_b_time = 0L
  self.pp_time = 0L
  self.pb_time = 0L
  self.picture_number = 0
  self.skipped_last_frame = false
  for i in 0..<64 {
    self.intra_matrix[i] = m4_default_intra_matrix[i]
    self.inter_matrix[i] = m4_default_non_intra_matrix[i]
  }
  self.studio_profile = false
  self.vol_sprite_usage = 0
  self.mcsel = false
}

///|
/// Flush the delayed reference frame produced by non-low-delay streams.
pub fn Mpeg4Decoder::flush(self : Mpeg4Decoder) -> Array[Mpeg4Frame] {
  let out : Array[Mpeg4Frame] = []
  if (!self.low_delay || self.skipped_last_frame) && self.next_pic is Some(p) {
    out.push(p.to_frame())
    self.next_pic = None
    self.skipped_last_frame = false
  }
  out
}

///|
/// Parse a VOL/Visual Object header from extradata without decoding a VOP.
pub fn Mpeg4Decoder::parse_extradata(self : Mpeg4Decoder, data : Bytes) -> Unit {
  ignore(self.scan(data, false))
}

///|
pub fn Mpeg4Decoder::decode(
  self : Mpeg4Decoder,
  data : Bytes,
) -> Array[Mpeg4Frame] {
  self.scan(data, true)
}

///|
fn Mpeg4Decoder::set_qscale(self : Mpeg4Decoder, q : Int) -> Unit {
  let mut qs = q
  if qs < 1 {
    qs = 1
  } else if qs > 31 {
    qs = 31
  }
  self.qscale = qs
  self.y_dc_scale = m4_y_dc_scale_table[qs]
  self.c_dc_scale = m4_c_dc_scale_table[qs]
}

///|
fn Mpeg4Decoder::load_default_matrices(self : Mpeg4Decoder) -> Unit {
  for i in 0..<64 {
    self.intra_matrix[i] = m4_default_intra_matrix[i]
    self.inter_matrix[i] = m4_default_non_intra_matrix[i]
    self.studio_chroma_intra_matrix[i] = m4_default_intra_matrix[i]
  }
}

///|
fn Mpeg4Decoder::decode_vol_header(self : Mpeg4Decoder) -> Bool {
  let gb = self.gb
  ignore(gb.bit()) // random_accessible_vol
  self.vo_type = gb.bits(8)
  if self.vo_type == 14 || self.vo_type == 15 {
    return self.decode_studio_vol_header()
  }
  let mut vo_ver_id = 1
  if gb.bit() != 0 {
    vo_ver_id = gb.bits(4)
    ignore(gb.bits(3))
  }
  // the VOL aspect code, as a sample aspect ratio
  let aspect = gb.bits(4)
  if aspect == 15 {
    let par_width = gb.bits(8)
    let par_height = gb.bits(8)
    if par_width > 0 && par_height > 0 {
      let g = m4_gcd(par_width, par_height)
      self.sar_num = par_width / g
      self.sar_den = par_height / g
    } else {
      self.sar_num = 0
      self.sar_den = 0
    }
  } else {
    let table = m4_aspect_table[aspect]
    self.sar_num = table.0
    self.sar_den = table.1
  }
  self.vol_control_parameters = gb.bit() != 0
  if self.vol_control_parameters {
    let chroma_format = gb.bits(2)
    if chroma_format != 1 {
      return false
    }
    self.low_delay = gb.bit() != 0
    if gb.bit() != 0 {
      ignore(gb.bits(15))
      ignore(gb.bit())
      ignore(gb.bits(15))
      ignore(gb.bit())
      ignore(gb.bits(15))
      ignore(gb.bit())
      ignore(gb.bits(3))
      ignore(gb.bits(11))
      ignore(gb.bit())
      ignore(gb.bits(15))
      ignore(gb.bit())
    }
  } else if self.picture_number == 0 {
    self.low_delay = self.vo_type == 1 || self.vo_type == 17
  }
  self.shape = gb.bits(2)
  if self.shape != 0 {
    return false
  }
  ignore(gb.bit()) // marker before time_increment_resolution
  let res = gb.bits(16)
  if res == 0 {
    return false
  }
  self.framerate_num = res
  let mut bits = 0
  let mut x = res - 1
  while x > 0 {
    bits += 1
    x = x >> 1
  }
  self.time_increment_bits = if bits < 1 { 1 } else { bits }
  ignore(gb.bit()) // marker before fixed_vop_rate
  if gb.bit() != 0 {
    self.fixed_vop_time_increment = gb.bits(self.time_increment_bits)
  } else {
    self.fixed_vop_time_increment = 0
  }
  // RECT shape fields.
  ignore(gb.bit()) // marker
  let width = gb.bits(13)
  ignore(gb.bit()) // marker
  let height = gb.bits(13)
  ignore(gb.bit()) // marker
  if width == 0 || height == 0 {
    return false
  }
  if self.width != 0 && (self.width != width || self.height != height) {
    self.last_pic = None
    self.next_pic = None
  }
  self.width = width
  self.height = height
  self.mb_width = (width + 15) / 16
  self.mb_height = (height + 15) / 16
  let interlaced = gb.bit() != 0
  self.progressive_sequence = !interlaced
  if interlaced {
    return false
  }
  if gb.bit() == 0 { // obmc_disable == 0: OBMC requested
    return false
  }
  let sprite = if vo_ver_id == 1 { gb.bit() } else { gb.bits(2) }
  self.vol_sprite_usage = sprite
  if sprite == 1 || sprite == 2 {
    if sprite == 1 {
      for _ in 0..<4 {
        gb.skip(13)
        ignore(gb.bit())
      }
    }
    self.num_sprite_warping_points = gb.bits(6)
    if self.num_sprite_warping_points > 3 {
      self.num_sprite_warping_points = 0
      return false
    }
    self.sprite_warping_accuracy = gb.bits(2)
    ignore(gb.bit())
    if sprite == 1 {
      gb.skip(1)
    }
  }
  if gb.bit() != 0 { // not_8_bit
    self.quant_precision = gb.bits(4)
    let bpp = gb.bits(4)
    if bpp != 8 {
      return false
    }
    if self.quant_precision < 3 || self.quant_precision > 9 {
      self.quant_precision = 5
    }
  } else {
    self.quant_precision = 5
  }
  self.mpeg_quant = gb.bit() != 0
  if self.mpeg_quant {
    self.load_default_matrices()
    if gb.bit() != 0 {
      let mut last = 0
      let mut i = 0
      while i < 64 {
        let v = gb.bits(8)
        if v == 0 {
          break
        }
        last = v
        self.intra_matrix[m4_zigzag[i]] = v
        i += 1
      }
      for j in i..<64 {
        self.intra_matrix[m4_zigzag[j]] = last
      }
    }
    if gb.bit() != 0 {
      let mut last = 0
      let mut i = 0
      while i < 64 {
        let v = gb.bits(8)
        if v == 0 {
          break
        }
        last = v
        self.inter_matrix[m4_zigzag[i]] = v
        i += 1
      }
      for j in i..<64 {
        self.inter_matrix[m4_zigzag[j]] = last
      }
    }
  }
  if vo_ver_id != 1 {
    self.quarter_sample = gb.bit() != 0
  } else {
    self.quarter_sample = false
  }
  self.cplx_i = 0
  self.cplx_p = 0
  self.cplx_b = 0
  if gb.bit() == 0 { // complexity_estimation_disable == 0
    let pos = gb.pos
    let method_code = gb.bits(2)
    if method_code < 2 {
      if gb.bit() == 0 {
        for _ in 0..<6 {
          self.cplx_i += 8 * gb.bit()
        }
      }
      if gb.bit() == 0 {
        self.cplx_i += 8 * gb.bit()
        self.cplx_p += 8 * gb.bit()
        self.cplx_p += 8 * gb.bit()
        self.cplx_i += 8 * gb.bit()
      }
      if gb.bit() == 0 {
        gb.set_pos(pos)
        self.cplx_i = 0
        self.cplx_p = 0
        self.cplx_b = 0
      } else {
        if gb.bit() == 0 {
          self.cplx_i += 8 * gb.bit()
          self.cplx_i += 8 * gb.bit()
          self.cplx_i += 8 * gb.bit()
          self.cplx_i += 4 * gb.bit()
        }
        if gb.bit() == 0 {
          self.cplx_p += 8 * gb.bit()
          self.cplx_p += 8 * gb.bit()
          self.cplx_b += 8 * gb.bit()
          self.cplx_p += 8 * gb.bit()
          self.cplx_p += 8 * gb.bit()
          self.cplx_p += 8 * gb.bit()
        }
        if gb.bit() == 0 {
          gb.set_pos(pos)
          self.cplx_i = 0
          self.cplx_p = 0
          self.cplx_b = 0
        } else if method_code == 1 {
          self.cplx_i += 8 * gb.bit()
          self.cplx_p += 8 * gb.bit()
        }
      }
    }
  }
  self.resync_markers = gb.bit() == 0
  self.data_partitioning = gb.bit() != 0
  if self.data_partitioning {
    ignore(gb.bit()) // rvlc
    return false
  }
  self.new_pred = false
  if vo_ver_id != 1 {
    self.new_pred = gb.bit() != 0
    if self.new_pred {
      return false
    }
    if gb.bit() != 0 { // reduced_res_vop
      return false
    }
  }
  self.scalability = gb.bit() != 0
  if self.scalability {
    return false
  }
  if gb.left() < 0 {
    return false
  }
  self.vol_valid = true
  true
}

///|
/// Parse a Group of VOP start code header (`mpeg4_decode_gop_header` in
/// FFmpeg): the time_code sets the baseline time_base in seconds.
fn Mpeg4Decoder::decode_gop_header(
  self : Mpeg4Decoder,
  data : Bytes,
  payload : Int,
) -> Unit {
  let gb = M4Bits::new_at(data, payload)
  if gb.peek(23) == 0 {
    return
  }
  let hours = gb.bits(5)
  let minutes = gb.bits(6)
  ignore(gb.bit()) // marker
  let seconds = gb.bits(6)
  self.time_base = (seconds + 60 * (minutes + 60 * hours)).to_int64()
  ignore(gb.bit())
  ignore(gb.bit())
}

///|
fn Mpeg4Decoder::decode_vop_header(self : Mpeg4Decoder) -> Int {
  let gb = self.gb
  self.skipped_last_frame = false
  if !self.vol_valid {
    return -1
  }
  self.pict_type = gb.bits(2) + 1
  if self.pict_type == 3 && self.low_delay && !self.vol_control_parameters {
    self.low_delay = false
  }
  let mut time_incr = 0
  while gb.bit() != 0 {
    time_incr += 1
    if time_incr > 64 {
      return -1
    }
  }
  ignore(gb.bit()) // marker before time_increment
  if self.time_increment_bits == 0 ||
    (gb.peek(self.time_increment_bits + 1) & 1) == 0 {
    for b in 1..<16 {
      self.time_increment_bits = b
      if (self.pict_type == 2 || (self.pict_type == 4 && self.vol_sprite_usage == 2)) &&
        (gb.peek(b + 6) & 0x37) == 0x30 {
        break
      } else if self.pict_type != 2 &&
        (gb.peek(b + 5) & 0x1F) == 0x18 {
        break
      }
    }
  }
  let time_increment = gb.bits(self.time_increment_bits)
  if self.pict_type != 3 {
    self.last_time_base = self.time_base
    self.time_base = self.time_base + time_incr.to_int64()
    self.time = self.time_base * self.framerate_num.to_int64() +
      time_increment.to_int64()
    self.pp_time = self.time - self.last_non_b_time
    self.last_non_b_time = self.time
  } else {
    self.time = (self.last_time_base + time_incr.to_int64()) *
      self.framerate_num.to_int64() +
      time_increment.to_int64()
    self.pb_time = self.pp_time - (self.last_non_b_time - self.time)
    if self.pp_time <= self.pb_time ||
      self.pp_time <= self.pp_time - self.pb_time ||
      self.pp_time <= 0L {
      return 0
    }
  }
  ignore(gb.bit()) // marker before vop_coded
  if gb.bit() != 1 {
    self.skipped_last_frame = true
    return 0
  }
  if self.new_pred {
    let len = if self.time_increment_bits + 3 < 15 {
      self.time_increment_bits + 3
    } else {
      15
    }
    gb.skip(len)
    if gb.bit() != 0 {
      gb.skip(len)
    }
    ignore(gb.bit()) // marker
  }
  if self.pict_type == 2 || (self.pict_type == 4 && self.vol_sprite_usage == 2) {
    self.no_rounding = gb.bit() != 0
  } else {
    self.no_rounding = false
  }
  gb.skip(self.cplx_i)
  if self.pict_type != 1 {
    gb.skip(self.cplx_p)
  }
  if self.pict_type == 3 {
    gb.skip(self.cplx_b)
  }
  if gb.left() < 3 {
    return -1
  }
  self.intra_dc_threshold = m4_dc_threshold[gb.bits(3)]
  if !self.progressive_sequence {
    ignore(gb.bit()) // top_field_first
    ignore(gb.bit()) // alternate_scan
  }
  if self.pict_type == 4 {
    if self.vol_sprite_usage == 1 || self.vol_sprite_usage == 2 {
      if !self.decode_sprite_trajectory() {
        return -1
      }
    } else {
      for i in 0..<4 {
        self.sprite_offset[i] = 0
        self.sprite_delta[i] = 0
      }
    }
  }
  self.f_code = 1
  self.b_code = 1
  let q = gb.bits(self.quant_precision)
  if q == 0 {
    return -1
  }
  self.set_qscale(q)
  if self.pict_type != 1 {
    self.f_code = gb.bits(3)
    if self.f_code == 0 {
      return -1
    }
  }
  if self.pict_type == 3 {
    self.b_code = gb.bits(3)
    if self.b_code == 0 {
      return -1
    }
  }
  if gb.left() < 0 {
    return -1
  }
  // FFmpeg forces low_delay for old DivX4/XviD/OpenDivX streams that omit
  // vol_control_parameters and signal vo_type 0.
  if self.vo_type == 0 && !self.vol_control_parameters &&
    self.picture_number == 0 {
    self.low_delay = true
  }
  self.picture_number += 1
  1
}

///|
fn Mpeg4Decoder::decode_vop(self : Mpeg4Decoder) -> Array[Mpeg4Frame] {
  let out : Array[Mpeg4Frame] = []
  if self.studio_profile {
    return self.decode_studio_vop()
  }
  let status = self.decode_vop_header()
  if status < 0 {
    self.errors += 1
    return out
  }
  if status == 0 {
    return out
  }
  // Drop reference pictures from a previous resolution.
  if self.last_pic is Some(p) &&
    (p.width != self.width || p.height != self.height) {
    self.last_pic = None
  }
  if self.next_pic is Some(p) &&
    (p.width != self.width || p.height != self.height) {
    self.next_pic = None
  }
  if self.pict_type == 3 &&
    (self.last_pic is None || self.next_pic is None) {
    self.errors += 1
    return out
  }
  let old_last = self.last_pic
  let old_next = self.next_pic
  let pic = M4Pic::new(self.width, self.height, self.pict_type, false)
  if self.pict_type != 3 {
    self.last_pic = self.next_pic
    self.next_pic = Some(pic)
  }
  let mut ok = self.decode_mbs(pic)
  if ok && self.gb.pos > self.gb.size {
    ok = false
  }
  if !ok {
    self.last_pic = old_last
    self.next_pic = old_next
    self.errors += 1
    return out
  }
  if self.pict_type == 3 || self.low_delay {
    out.push(pic.to_frame())
  } else if self.last_pic is Some(last) {
    out.push(last.to_frame())
  }
  out
}

///|
fn Mpeg4Decoder::scan(
  self : Mpeg4Decoder,
  data : Bytes,
  allow_vop : Bool,
) -> Array[Mpeg4Frame] {
  let out : Array[Mpeg4Frame] = []
  let n = data.length()
  if n < 4 {
    return out
  }
  let mut i = 0
  while i + 3 < n {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      let code = data[i + 3].to_int()
      let payload = i + 4
      if code >= 0x20 && code <= 0x2F {
        self.gb = M4Bits::new_at(data, payload)
        if !self.decode_vol_header() {
          self.errors += 1
          return out
        }
        let nxt = self.gb.byte_pos()
        i = if nxt > payload { nxt } else { payload }
        continue
      } else if code == 0xB0 {
        if self.probe_studio_vos(data, payload) {
          let nxt = self.gb.byte_pos()
          i = if nxt > payload { nxt } else { payload }
        } else {
          // `mpeg4_decode_profile_level`
          self.gb = M4Bits::new_at(data, payload)
          let profile = self.gb.bits(4)
          let mut level = self.gb.bits(4)
          if profile == 0 && level == 8 {
            level = 0
          }
          self.profile = profile
          self.level = level
          i += 4
        }
        continue
      } else if code == 0xB5 && self.studio_profile {
        self.gb = M4Bits::new_at(data, payload)
        if !self.decode_studiovisualobject() {
          self.errors += 1
          return out
        }
        let nxt = self.gb.byte_pos()
        i = if nxt > payload { nxt } else { payload }
        continue
      } else if code == 0xB6 {
        if !allow_vop {
          break
        }
        self.gb = M4Bits::new_at(data, payload)
        let frames = self.decode_vop()
        for f in frames {
          out.push(f)
        }
        break
      } else if code == 0xB3 {
        self.decode_gop_header(data, payload)
        i += 4
        continue
      } else if code == 0xB2 {
        self.decode_user_data(data, payload)
        i += 4
        continue
      } else if code == 0xB1 ||
        code == 0xB5 ||
        code == 0xB7 ||
        code == 0xB8 {
        i += 4
        continue
      } else {
        i += 4
        continue
      }
    }
    i += 1
  }
  out
}

///|
/// `ff_h263_pixel_aspect`: the sample aspect ratio of each VOL aspect code
/// (index 0 leaves it unset).
let m4_aspect_table : Array[(Int, Int)] = [
  (0, 0),
  (1, 1),
  (12, 11),
  (10, 11),
  (16, 11),
  (40, 33),
  (24, 11),
  (20, 11),
  (32, 11),
  (80, 33),
  (18, 11),
  (15, 11),
  (64, 33),
  (160, 99),
  (4, 3),
]

///|
/// `decode_user_data`: the DivX build string says whether B-frames are
/// packed into one chunk ("DivX503b1394p" style).
fn Mpeg4Decoder::decode_user_data(
  self : Mpeg4Decoder,
  data : Bytes,
  payload : Int,
) -> Unit {
  let n = data.length()
  let mut i = payload
  let text : Array[Byte] = []
  while i < n &&
    i - payload < 255 &&
    data[i].to_int() != 0 &&
    !(i + 2 < n &&
      data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0) {
    text.push(data[i])
    i += 1
  }
  self.divx_packed = m4_divx_packed(text)
}

///|
fn m4_has_prefix(s : Array[Byte], prefix : Bytes, at : Int) -> Bool {
  let want = prefix
  if at + want.length() > s.length() {
    return false
  }
  for k, b in want {
    if s[at + k] != b {
      return false
    }
  }
  true
}

///|
fn m4_digit(b : Byte) -> Bool {
  b.to_int() >= '0'.to_int() && b.to_int() <= '9'.to_int()
}

///|
/// Reads the decimal `sscanf("%d")` takes at `from`; (-1, from) for none.
fn m4_scan_int(s : Array[Byte], from : Int) -> (Int, Int) {
  let mut i = from
  let mut sign = 1
  if i < s.length() && (s[i] == b"-"[0] || s[i] == b"+"[0]) {
    if s[i] == b"-"[0] {
      sign = -1
    }
    i += 1
  }
  if i >= s.length() || !m4_digit(s[i]) {
    return (-1, from)
  }
  let mut value = 0
  while i < s.length() && m4_digit(s[i]) {
    value = value * 10 + (s[i].to_int() - '0'.to_int())
    i += 1
  }
  (sign * value, i)
}

///|
/// `sscanf(buf, "DivX%dBuild%d%c", &ver, &build, &last)`, then the
/// `"DivX%db%d%c"` spelling: packed when the third field is a `p`.
fn m4_divx_packed(s : Array[Byte]) -> Bool {
  if !m4_has_prefix(s, b"DivX", 0) {
    return false
  }
  let (_, i) = m4_scan_int(s, 4)
  if i == 4 {
    return false
  }
  let j = if m4_has_prefix(s, b"Build", i) {
    i + 5
  } else if m4_has_prefix(s, b"b", i) {
    i + 1
  } else {
    return false
  }
  let (_, k) = m4_scan_int(s, j)
  k != j && k == s.length() - 1 && s[k] == b"p"[0]
}

///|
/// Probe a Visual Object Sequence header for the Studio profile.
fn Mpeg4Decoder::probe_studio_vos(
  self : Mpeg4Decoder,
  data : Bytes,
  payload : Int,
) -> Bool {
  self.gb = M4Bits::new_at(data, payload)
  if self.gb.left() < 16 {
    return false
  }
  let profile = self.gb.bits(8)
  let level = self.gb.bits(8)
  self.profile = profile
  self.level = level
  if profile == 14 && level > 0 && level < 9 {
    self.studio_profile = true
    m4_next_start_code_studio(self.gb)
    self.extension_and_user_data_studio(0)
    return true
  }
  false
}
///|
/// Parse VOL headers (if present) and the VOP header of one packet without
/// decoding macroblocks, advancing the stream timing state. Returns the
/// presentation time in units of 1/framerate_num seconds together with the
/// picture type (1 = I, 2 = P, 3 = B); (-1, 0) when the packet has no VOP
/// or an invalid header.
pub fn Mpeg4Decoder::read_vop_timing(
  self : Mpeg4Decoder,
  data : Bytes,
) -> (Int64, Int32) {
  let n = data.length()
  let mut i = 0
  while i + 3 < n {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      let code = data[i + 3].to_int()
      let payload = i + 4
      if code >= 0x20 && code <= 0x2F {
        self.gb = M4Bits::new_at(data, payload)
        if !self.decode_vol_header() {
          return (-1L, 0)
        }
        let nxt = self.gb.byte_pos()
        i = if nxt > payload { nxt } else { payload }
        continue
      } else if code == 0xB6 {
        self.gb = M4Bits::new_at(data, payload)
        if self.studio_profile {
          let st = self.decode_studio_vop_header()
          if st < 0 {
            return (-1L, 0)
          }
          return (self.time, self.pict_type)
        }
        let st = self.decode_vop_header()
        if st < 0 {
          return (-1L, 0)
        }
        return (self.time, self.pict_type)
      } else if code == 0xB3 {
        self.decode_gop_header(data, payload)
      }
      i += 4
      continue
    }
    i += 1
  }
  (-1L, 0)
}

///|
/// The Visual Object Sequence and Video Object Layer headers of a stream.
pub(all) struct Mpeg4VolInfo {
  /// The profile code of the VOS header (-99 when there is none).
  profile : Int
  /// The level code of the VOS header (-99 when there is none).
  level : Int
  /// The VOL picture size (0 without a VOL header).
  width : Int
  height : Int
  progressive : Bool
  quarter_sample : Bool
  divx_packed : Bool
  /// The VOL aspect ratio (0,0 when the header leaves it unset).
  sar_num : Int
  sar_den : Int
  /// The picture size in macroblocks.
  mb_width : Int
  mb_height : Int
}

///|
pub fn Mpeg4Decoder::vol_info(self : Mpeg4Decoder) -> Mpeg4VolInfo {
  {
    profile: self.profile,
    level: self.level,
    width: self.width,
    height: self.height,
    progressive: self.progressive_sequence,
    quarter_sample: self.quarter_sample,
    divx_packed: self.divx_packed,
    sar_num: self.sar_num,
    sar_den: self.sar_den,
    mb_width: self.mb_width,
    mb_height: self.mb_height,
  }
}

///|
fn m4_gcd(a : Int, b : Int) -> Int {
  let mut a = a
  let mut b = b
  while b != 0 {
    let t = a % b
    a = b
    b = t
  }
  a
}
