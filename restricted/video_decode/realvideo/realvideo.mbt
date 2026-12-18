///|
/// MoonBit port of the RealVideo RV10 (RealVideo 1.0) and RV20 (RealVideo
/// 2.0) video decoders of FFmpeg 9.0.3: `libavcodec/rv10.c` together with
/// the H.263 decode paths it reuses from `libavcodec/ituh263dec.c`,
/// `libavcodec/h263dec.c`, `libavcodec/h263.c`,
/// `libavcodec/mpegvideo_dec.c`, `libavcodec/mpegvideo_motion.c`,
/// `libavcodec/mpegvideo_unquantize.c` and `libavcodec/hpeldsp.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000,2001 Fabrice Bellard,
/// Copyright (c) 2001 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>,
/// Copyright (c) 2000, 2001, 2002 Fabrice Bellard.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// Scope: 8-bit 4:2:0 I/P frames (RV10/RV20) and B frames (RV20 low-delay
/// off, H.263+ B frames), RV10 version 1 and 3 DC coding, RV20 AIC intra
/// coding, H.263+ modified quantization, half-pel MC, H.263 loop filter on
/// RV20, slice tables with multiple slices and RV20 resolution changes.
/// Rejected instead of decoded incorrectly: RV10 OBMC (extradata micro
/// version 2), H.263 4MV macroblocks, PB frames, and RV20 B direct blocks
/// whose future reference is an 8x8-inter MB.

///|
/// One decoded picture: visible yuv420p planes packed Y, Cb, Cr.
pub struct RvFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
  /// 1 = I, 2 = P, 3 = B.
  pict_type : Int32
  keyframe : Bool
}

///|
/// One decoded picture buffer plus the per-picture motion vector grid used
/// by RV20 B-frame direct prediction.
priv struct RvPic {
  y : Array[Int32]
  u : Array[Int32]
  v : Array[Int32]
  pict_type : Int
  mv0_x : Array[Int]
  mv0_y : Array[Int]
  mv1_x : Array[Int]
  mv1_y : Array[Int]
  is8x8 : Array[Bool]
}

///|
priv struct RvState {
  is_rv20 : Bool
  mut rv10_version : Int
  mut minor_ver : Int
  mut obmc : Bool
  mut low_delay : Bool
  mut long_vectors : Bool
  mut modified_quant : Bool
  mut h263_aic : Bool
  mut rpr_max : Int
  mut extradata : Bytes
  mut orig_width : Int
  mut orig_height : Int
  mut width : Int
  mut height : Int
  mut mb_width : Int
  mut mb_height : Int
  mut mb_num : Int
  mut y_stride : Int
  mut c_stride : Int
  mut b8w : Int
  mut cw : Int
  mut cur : RvPic?
  mut last : RvPic?
  mut next : RvPic?
  mut pict_type : Int
  mut qscale : Int
  mut chroma_qscale : Int
  mut y_dc_scale : Int
  mut c_dc_scale : Int
  mut no_rounding : Bool
  mut loop_filter : Bool
  mut ac_pred : Bool
  mut aic_dir : Int
  mut mb_x : Int
  mut mb_y : Int
  mut first_slice_line : Bool
  mut resync_mb_x : Int
  mut mb_intra : Bool
  mut mb_skip : Array[Bool]
  mut mb_qscale : Array[Int]
  mut mv_dir : Int
  mut mv0x : Int
  mut mv0y : Int
  mut mv1x : Int
  mut mv1y : Int
  blocks : Array[Array[Int32]]
  coded : Array[Bool]
  mut dc_y : Array[Int]
  mut dc_u : Array[Int]
  mut dc_v : Array[Int]
  mut ac_y : Array[Int32]
  mut ac_u : Array[Int32]
  mut ac_v : Array[Int32]
  mut time : Int64
  mut last_non_b_time : Int64
  mut pp_time : Int
  mut pb_time : Int
  last_dc : Array[Int]
  first_dc_coded : Array[Bool]
  direct_scale : Array[Int]
}

///|
fn RvState::new(is_rv20 : Bool) -> RvState {
  {
    is_rv20,
    rv10_version: 1,
    minor_ver: 0,
    obmc: false,
    low_delay: true,
    long_vectors: false,
    modified_quant: is_rv20,
    h263_aic: false,
    rpr_max: 0,
    extradata: b"",
    orig_width: 0,
    orig_height: 0,
    width: 0,
    height: 0,
    mb_width: 0,
    mb_height: 0,
    mb_num: 0,
    y_stride: 0,
    c_stride: 0,
    b8w: 0,
    cw: 0,
    cur: None,
    last: None,
    next: None,
    pict_type: 1,
    qscale: 1,
    chroma_qscale: 1,
    y_dc_scale: 8,
    c_dc_scale: 8,
    no_rounding: false,
    loop_filter: false,
    ac_pred: false,
    aic_dir: 0,
    mb_x: 0,
    mb_y: 0,
    first_slice_line: false,
    resync_mb_x: 0,
    mb_intra: false,
    mb_skip: [],
    mb_qscale: [],
    mv_dir: 0,
    mv0x: 0,
    mv0y: 0,
    mv1x: 0,
    mv1y: 0,
    blocks: Array::makei(6, fn(_i) { Array::make(64, 0) }),
    coded: Array::make(6, false),
    dc_y: [],
    dc_u: [],
    dc_v: [],
    ac_y: [],
    ac_u: [],
    ac_v: [],
    time: 0L,
    last_non_b_time: 0L,
    pp_time: 0,
    pb_time: 0,
    last_dc: Array::make(3, 0),
    first_dc_coded: Array::make(3, false),
    direct_scale: Array::make(128, 0),
  }
}

///|
fn RvState::set_qscale(self : RvState, qscale : Int) -> Unit {
  let mut q = qscale
  if q < 1 {
    q = 1
  } else if q > 31 {
    q = 31
  }
  self.qscale = q
  self.chroma_qscale = if self.modified_quant {
    rv_chroma_qscale_table[q]
  } else {
    q
  }
  let scale = if self.h263_aic { rv_aic_dc_scale[q] } else { 8 }
  self.y_dc_scale = scale
  self.c_dc_scale = if self.h263_aic {
    rv_aic_dc_scale[self.chroma_qscale]
  } else {
    8
  }
}

///|
fn RvState::reset_grids(self : RvState) -> Unit {
  let lc = self.dc_y.length()
  let cc = self.dc_u.length()
  for i in 0..<lc {
    self.dc_y[i] = 1024
  }
  for i in 0..<cc {
    self.dc_u[i] = 1024
    self.dc_v[i] = 1024
  }
  for i in 0..<(lc * 16) {
    self.ac_y[i] = 0
  }
  for i in 0..<(cc * 16) {
    self.ac_u[i] = 0
    self.ac_v[i] = 0
  }
  for i in 0..<self.mb_skip.length() {
    self.mb_skip[i] = false
    self.mb_qscale[i] = 0
  }
}

///|
fn RvState::set_dimensions(self : RvState, w : Int, h : Int) -> Unit {
  self.width = w
  self.height = h
  self.mb_width = (w + 15) / 16
  self.mb_height = (h + 15) / 16
  self.mb_num = self.mb_width * self.mb_height
  self.y_stride = self.mb_width * 16
  self.c_stride = self.mb_width * 8
  self.b8w = self.mb_width * 2 + 2
  self.cw = self.mb_width + 2
  let lc = (self.mb_height * 2 + 2) * self.b8w
  let cc = (self.mb_height + 2) * self.cw
  self.dc_y = Array::make(lc, 1024)
  self.dc_u = Array::make(cc, 1024)
  self.dc_v = Array::make(cc, 1024)
  self.ac_y = Array::make(lc * 16, 0)
  self.ac_u = Array::make(cc * 16, 0)
  self.ac_v = Array::make(cc * 16, 0)
  self.mb_skip = Array::make(self.mb_num, false)
  self.mb_qscale = Array::make(self.mb_num, 0)
  self.cur = None
  self.last = None
  self.next = None
  self.mb_x = 0
  self.mb_y = 0
  self.resync_mb_x = 0
  self.first_slice_line = false
}

///|
fn RvState::alloc_picture(self : RvState, pict_type : Int) -> RvPic {
  let y_len = self.y_stride * self.mb_height * 16
  let c_len = self.c_stride * self.mb_height * 8
  let mv_cells = (self.mb_height * 2 + 2) * self.b8w
  {
    y: Array::make(y_len, 0),
    u: Array::make(c_len, 128),
    v: Array::make(c_len, 128),
    pict_type,
    mv0_x: Array::make(mv_cells, 0),
    mv0_y: Array::make(mv_cells, 0),
    mv1_x: Array::make(mv_cells, 0),
    mv1_y: Array::make(mv_cells, 0),
    is8x8: Array::make(self.mb_num, false),
  }
}

///|
fn RvState::alloc_gray_picture(self : RvState) -> RvPic {
  let y_len = self.y_stride * self.mb_height * 16
  let c_len = self.c_stride * self.mb_height * 8
  let mv_cells = (self.mb_height * 2 + 2) * self.b8w
  {
    y: Array::make(y_len, 0x80),
    u: Array::make(c_len, 0x80),
    v: Array::make(c_len, 0x80),
    pict_type: 1,
    mv0_x: Array::make(mv_cells, 0),
    mv0_y: Array::make(mv_cells, 0),
    mv1_x: Array::make(mv_cells, 0),
    mv1_y: Array::make(mv_cells, 0),
    is8x8: Array::make(self.mb_num, false),
  }
}

///|
/// `ff_mpv_frame_start` picture rotation plus `ff_mpv_alloc_dummy_frames`.
/// Called after the picture header set `pict_type`.
fn RvState::start_frame(self : RvState) -> Unit {
  let pic = self.alloc_picture(self.pict_type)
  self.cur = Some(pic)
  if self.pict_type != 3 {
    self.last = self.next
    self.next = Some(pic)
  }
  if self.last is None && self.pict_type != 1 {
    self.last = Some(self.alloc_gray_picture())
  }
  if self.next is None && self.pict_type == 3 {
    self.next = Some(self.alloc_gray_picture())
  }
  self.reset_grids()
}

///|
/// RealVideo RV10 / RV20 video decoder session.
pub struct RvDecoder {
  priv s : RvState
  priv mut errors : Int
  priv v_intra_mcbpc : RvVlc
  priv v_inter_mcbpc : RvVlc
  priv v_cbpy : RvVlc
  priv v_mv : RvVlc
  priv v_mbtype_b : RvVlc
  priv v_cbpc_b : RvVlc
  priv rl_inter : RvRl
  priv rl_aic : RvRl
  priv dc_lum : RvDcVlc
  priv dc_chrom : RvDcVlc
}

///|
fn rv_make_decoder(
  is_rv20 : Bool,
  width : Int32,
  height : Int32,
  extradata : Bytes,
) -> RvDecoder {
  let s = RvState::new(is_rv20)
  let dec : RvDecoder = {
    s,
    errors: 0,
    v_intra_mcbpc: rv_vlc_build(rv_intra_mcbpc_code, rv_intra_mcbpc_bits),
    v_inter_mcbpc: rv_vlc_build(rv_inter_mcbpc_code, rv_inter_mcbpc_bits),
    v_cbpy: rv_vlc_from_pairs(rv_cbpy_tab, 16),
    v_mv: rv_vlc_from_pairs(rv_mv_tab, 33),
    v_mbtype_b: rv_vlc_from_pairs(rv_mbtype_b_tab, 15),
    v_cbpc_b: rv_vlc_from_pairs(rv_cbpc_b_tab, 4),
    rl_inter: rv_rl_build(
      rv_inter_vlc, 102, 58, rv_inter_run, rv_inter_level,
    ),
    rl_aic: rv_rl_build(rv_aic_vlc, 102, 58, rv_aic_run, rv_aic_level),
    dc_lum: rv_dc_vlc_build(rv_lum_len_count, rv_sym_run_len, 19, 7, 0x7F, 18, 255),
    dc_chrom: rv_dc_vlc_build(
      rv_chrom_len_count, rv_sym_run_len, 17, 9, 0x1FE, 18, 255,
    ),
  }
  let w = width
  let h = height
  if w <= 0 || h <= 0 || w > 16384 || h > 16384 {
    dec.errors += 1
    dec.s.set_dimensions(16, 16)
  } else {
    dec.s.set_dimensions(w, h)
  }
  dec.init_config(extradata)
  dec
}

///|
/// Construct a decoder for RealVideo 1.0 (RV10) packets. `extradata` is the
/// RealMedia video header (at least 8 bytes).
pub fn RvDecoder::new_rv10(
  width : Int32,
  height : Int32,
  extradata : Bytes,
) -> RvDecoder {
  rv_make_decoder(false, width, height, extradata)
}

///|
/// Construct a decoder for RealVideo 2.0 (RV20) packets. `extradata` is the
/// RealMedia video header (at least 8 bytes).
pub fn RvDecoder::new_rv20(
  width : Int32,
  height : Int32,
  extradata : Bytes,
) -> RvDecoder {
  rv_make_decoder(true, width, height, extradata)
}

///|
/// `rv10_decode_init`: read long-vector flag, sub-version and version
/// specific flags from the RealMedia extradata.
fn RvDecoder::init_config(self : RvDecoder, extradata : Bytes) -> Unit {
  if extradata.length() < 8 {
    self.errors += 1
    return
  }
  let s = self.s
  s.long_vectors = (extradata[3].to_int() & 1) != 0
  let sub_id = (extradata[4].to_int() << 24) |
    (extradata[5].to_int() << 16) |
    (extradata[6].to_int() << 8) |
    extradata[7].to_int()
  let major = (sub_id >> 28) & 0xF
  let minor = (sub_id >> 20) & 0xFF
  let micro = (sub_id >> 12) & 0xFF
  s.minor_ver = minor
  match major {
    1 => {
      s.rv10_version = if micro != 0 { 3 } else { 1 }
      s.obmc = micro == 2
    }
    2 => {
      if minor >= 2 {
        s.low_delay = false
      } else {
        s.low_delay = true
      }
    }
    _ => {
      self.errors += 1
      return
    }
  }
  s.modified_quant = s.is_rv20
  s.rpr_max = extradata[1].to_int() & 7
  s.extradata = extradata
  s.orig_width = s.width
  s.orig_height = s.height
}

///|
/// Number of decode errors recorded so far.
pub fn RvDecoder::error_count(self : RvDecoder) -> Int {
  self.errors
}

///|
/// Reset the decoder state (pictures, timing, grids) but keep the stream
/// configuration and dimensions.
pub fn RvDecoder::reset(self : RvDecoder) -> Unit {
  let s = self.s
  s.cur = None
  s.last = None
  s.next = None
  s.mb_x = 0
  s.mb_y = 0
  s.resync_mb_x = 0
  s.first_slice_line = false
  s.qscale = 1
  s.chroma_qscale = 1
  s.y_dc_scale = 8
  s.c_dc_scale = 8
  s.pict_type = 1
  s.no_rounding = false
  s.ac_pred = false
  s.aic_dir = 0
  s.mb_intra = false
  s.mv_dir = 0
  s.mv0x = 0
  s.mv0y = 0
  s.mv1x = 0
  s.mv1y = 0
  s.time = 0L
  s.last_non_b_time = 0L
  s.pp_time = 0
  s.pb_time = 0
  for i in 0..<3 {
    s.last_dc[i] = 0
    s.first_dc_coded[i] = false
  }
  for i in 0..<128 {
    s.direct_scale[i] = 0
  }
  s.reset_grids()
  self.errors = 0
}

///|
fn rv_log2(x : Int) -> Int {
  let mut v = x
  let mut n = 0
  while v > 1 {
    v = v >> 1
    n += 1
  }
  n
}

///|
/// `rv10_decode_picture_header`: read the RV10 picture header, return the
/// number of macroblocks in this slice or a negative error.
fn RvDecoder::parse_rv10_header(self : RvDecoder, gb : RvBits) -> Int {
  let s = self.s
  let _marker = gb.bit()
  s.pict_type = if gb.bit() != 0 { 2 } else { 1 }
  let pb_frame = gb.bit()
  if pb_frame != 0 {
    return -1
  }
  s.qscale = gb.bits(5)
  if s.qscale == 0 {
    return -1
  }
  if s.pict_type == 1 && s.rv10_version == 3 {
    s.last_dc[0] = gb.bits(8)
    s.last_dc[1] = gb.bits(8)
    s.last_dc[2] = gb.bits(8)
  }
  let mb_xy = s.mb_x + s.mb_y * s.mb_width
  let mb_count : Int = if gb.peek(12) == 0 || (mb_xy != 0 && mb_xy < s.mb_num) {
    s.mb_x = gb.bits(6)
    s.mb_y = gb.bits(6)
    gb.bits(12)
  } else {
    s.mb_x = 0
    s.mb_y = 0
    s.mb_num
  }
  gb.skip(3)
  mb_count
}

///|
/// `rv20_decode_picture_header`: read the RV20 picture header, update the
/// picture timestamp state and resolution changes, return the macroblock
/// count from the coded start position, or a negative error (-123 is the
/// `ERROR_SKIP_FRAME` marker).
fn RvDecoder::parse_rv20_header(
  self : RvDecoder,
  gb : RvBits,
  whole_size : Int,
) -> Int {
  let s = self.s
  let pict_sel = gb.bits(2)
  s.pict_type = match pict_sel {
    0 | 1 => 1
    2 => 2
    _ => 3
  }
  if s.low_delay && s.pict_type == 3 {
    return -1
  }
  if s.last is None && s.pict_type == 3 {
    return -1
  }
  if gb.bit() != 0 {
    return -1
  }
  s.qscale = gb.bits(5)
  if s.qscale == 0 {
    return -1
  }
  if s.minor_ver >= 2 {
    s.loop_filter = gb.bit() != 0
  }
  let seq_bits = if s.minor_ver <= 1 {
    gb.bits(8) << 7
  } else {
    gb.bits(13) << 2
  }
  if s.rpr_max != 0 {
    let rpr_bits = rv_log2(s.rpr_max) + 1
    let f = gb.bits(rpr_bits)
    let mut new_w = s.orig_width
    let mut new_h = s.orig_height
    if f != 0 {
      if s.extradata.length() < 8 + 2 * f {
        return -1
      }
      new_w = 4 * s.extradata[6 + 2 * f].to_int()
      new_h = 4 * s.extradata[7 + 2 * f].to_int()
    }
    if new_w != s.width || new_h != s.height {
      if new_w <= 0 || new_h <= 0 || new_w > 16384 || new_h > 16384 {
        return -1
      }
      let nmb = ((new_w + 15) / 16) * ((new_h + 15) / 16)
      if whole_size < nmb / 8 {
        return -1
      }
      s.set_dimensions(new_w, new_h)
    }
  }
  if s.width <= 0 || s.height <= 0 {
    return -1
  }
  // ff_h263_decode_mba
  let mut i = 0
  while i < 6 && !(s.mb_num - 1 <= rv_mba_max[i]) {
    i += 1
  }
  let mba_bits = if i < 7 { rv_mba_length[i] } else { rv_mba_length[6] }
  let mb_pos = gb.bits(mba_bits)
  s.mb_x = mb_pos % s.mb_width
  s.mb_y = mb_pos / s.mb_width
  // timestamp / B-frame timing
  let mut seq : Int64 = (s.time & -0x8000L) | seq_bits.to_int64()
  if seq - s.time > 0x4000L {
    seq -= 0x8000L
  }
  if seq - s.time < -0x4000L {
    seq += 0x8000L
  }
  if seq != s.time {
    if s.pict_type != 3 {
      s.time = seq
      s.pp_time = ((seq - s.last_non_b_time) & 0xFFFFL).to_int()
      s.last_non_b_time = seq
    } else {
      s.time = seq
      let d = s.pp_time.to_int64() - (s.last_non_b_time - seq)
      s.pb_time = (d & 0xFFFFL).to_int()
    }
  }
  if s.pict_type == 3 {
    if s.pp_time <= s.pb_time ||
      s.pp_time <= s.pp_time - s.pb_time ||
      s.pp_time <= 0 {
      return -123
    }
    let pp = s.pp_time
    let pb = s.pb_time
    for k in 0..<64 {
      let d = k - 32
      s.direct_scale[k] = (d * pb) / pp
      s.direct_scale[64 + k] = (d * (pb - pp)) / pp
    }
  }
  s.no_rounding = gb.bit() != 0
  if s.minor_ver <= 1 && s.pict_type == 3 {
    gb.skip(5)
  }
  s.h263_aic = s.pict_type == 1
  // ffmpeg overrides the header loop_filter flag when lowres == 0.
  s.loop_filter = true
  s.mb_num - mb_pos
}

///|
/// One slice of RV10/RV20 macroblocks (`rv10_decode_packet`). Returns the
/// active bit size on success, or a negative error.
fn RvDecoder::decode_packet(
  self : RvDecoder,
  gb : RvBits,
  size : Int,
  size2 : Int,
  whole_size : Int,
) -> Int {
  let s = self.s
  let mut active = size * 8
  let mb_count = if s.is_rv20 {
    self.parse_rv20_header(gb, whole_size)
  } else {
    self.parse_rv10_header(gb)
  }
  if mb_count < 0 {
    return -1
  }
  if s.mb_x >= s.mb_width || s.mb_y >= s.mb_height {
    return -1
  }
  let mb_pos = s.mb_y * s.mb_width + s.mb_x
  let left = s.mb_num - mb_pos
  if mb_count > left {
    return -1
  }
  if whole_size < s.mb_num / 8 {
    return -1
  }
  if (s.mb_x == 0 && s.mb_y == 0) || s.cur is None {
    if s.cur is Some(_) {
      s.cur = None
      s.mb_x = 0
      s.mb_y = 0
      s.resync_mb_x = 0
    }
    s.start_frame()
  } else {
    match s.cur {
      Some(p) =>
        if p.pict_type != s.pict_type {
          return -1
        }
      None => ()
    }
  }
  if !s.is_rv20 {
    if s.mb_y == 0 {
      s.first_slice_line = true
    }
  } else {
    s.first_slice_line = true
    s.resync_mb_x = s.mb_x
  }
  s.set_qscale(s.qscale)
  s.first_dc_coded[0] = false
  s.first_dc_coded[1] = false
  s.first_dc_coded[2] = false
  let mut mb_num_left = mb_count
  while mb_num_left > 0 {
    mb_num_left -= 1
    s.mv_dir = 1
    s.mv0x = 0
    s.mv0y = 0
    s.mv1x = 0
    s.mv1y = 0
    let mut ret = self.decode_mb(gb)
    if ret != -1 && active >= gb.pos {
      let mut v = gb.peek(16)
      if gb.pos + 16 > active {
        v = v >> (gb.pos + 16 - active)
      }
      if v == 0 {
        ret = -2
      }
    }
    if ret != -1 && active < gb.pos && 8 * size2 >= gb.pos {
      active = 8 * size2
      ret = 0
    }
    if ret == -1 || active < gb.pos {
      return -1
    }
    if s.pict_type != 3 {
      s.update_motion_val()
    }
    self.reconstruct_mb()
    if s.loop_filter {
      s.loop_filter_mb()
    }
    s.mb_x += 1
    if s.mb_x == s.mb_width {
      s.mb_x = 0
      s.mb_y += 1
    }
    if s.mb_x == s.resync_mb_x {
      s.first_slice_line = false
    }
    if ret == -2 {
      break
    }
  }
  active
}

///|
fn rv_le32(data : Bytes, off : Int) -> Int {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
fn rv_slice_bytes(data : Bytes, start : Int, len : Int) -> Bytes {
  let out = Array::make(len, b'\x00')
  for i in 0..<len {
    out[i] = data[start + i]
  }
  Bytes::from_array(out)
}

///|
fn RvState::pack_frame(
  self : RvState,
  pic : RvPic,
  pict_type : Int,
) -> RvFrame {
  let w = self.width
  let h = self.height
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let out = Array::make(w * h + 2 * cw * ch, b'\x00')
  for y in 0..<h {
    for x in 0..<w {
      out[y * w + x] = pic.y[y * self.y_stride + x].to_byte()
    }
  }
  let coff = w * h
  for y in 0..<ch {
    for x in 0..<cw {
      out[coff + y * cw + x] = pic.u[y * self.c_stride + x].to_byte()
      out[coff + cw * ch + y * cw + x] = pic.v[y * self.c_stride + x].to_byte()
    }
  }
  {
    width: w,
    height: h,
    pix_fmt: "yuv420p",
    data: Bytes::from_array(out),
    pict_type,
    keyframe: pict_type == 1,
  }
}

///|
/// Decode one RealVideo packet (the 9-byte slice table and slices produced
/// by the RealMedia demuxer). Returns the pictures completed by this packet.
pub fn RvDecoder::decode(self : RvDecoder, data : Bytes) -> Array[RvFrame] {
  let out : Array[RvFrame] = []
  if data.length() == 0 {
    return out
  }
  let s = self.s
  if s.obmc {
    self.errors += 1
    return out
  }
  if data.length() <= 1 {
    self.errors += 1
    return out
  }
  let slice_count = data[0].to_int() + 1
  let buf_size = data.length() - 1
  if slice_count == 0 || buf_size <= 8 * slice_count {
    self.errors += 1
    return out
  }
  let hdr_base = 5
  let base = 1 + 8 * slice_count
  let payload_size = data.length() - base
  let mut i = 0
  while i < slice_count {
    let offset = rv_le32(data, hdr_base + i * 8)
    if offset >= payload_size {
      self.errors += 1
      return out
    }
    let size = if i + 1 == slice_count {
      payload_size - offset
    } else {
      rv_le32(data, hdr_base + (i + 1) * 8) - offset
    }
    let size2 = if i + 2 >= slice_count {
      payload_size - offset
    } else {
      rv_le32(data, hdr_base + (i + 2) * 8) - offset
    }
    let maxsz = if size > size2 { size } else { size2 }
    if size <= 0 || size2 <= 0 || offset + maxsz > payload_size {
      self.errors += 1
      return out
    }
    let slice = rv_slice_bytes(data, base + offset, maxsz)
    let gb = RvBits::new(slice)
    let ret = self.decode_packet(gb, size, size2, payload_size)
    if ret < 0 {
      self.errors += 1
      return out
    }
    if ret > 8 * size {
      i += 1
    }
    i += 1
  }
  match s.cur {
    Some(cur) =>
      if s.mb_y >= s.mb_height {
        if s.pict_type == 3 || s.low_delay {
          if s.last is Some(_) || s.low_delay {
            out.push(s.pack_frame(cur, s.pict_type))
          }
        } else {
          match s.last {
            Some(l) => out.push(s.pack_frame(l, l.pict_type))
            None => ()
          }
        }
        s.cur = None
      }
    None => ()
  }
  out
}

///|
/// Emit the delayed reference picture of a low-delay-off (RV20 with B
/// frames) stream and reset the picture references, like a decoder flush.
pub fn RvDecoder::flush(self : RvDecoder) -> Array[RvFrame] {
  let out : Array[RvFrame] = []
  let s = self.s
  if !s.low_delay {
    match s.next {
      Some(p) => out.push(s.pack_frame(p, p.pict_type))
      None => ()
    }
  }
  s.cur = None
  s.last = None
  s.next = None
  s.mb_x = 0
  s.mb_y = 0
  s.pp_time = 0
  out
}
