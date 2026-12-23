///|
/// MoonBit port of the Microsoft MPEG-4 (MSMPEG4 v1/v2/v3), Windows Media
/// Video 7 (WMV1) and Windows Media Video 8 (WMV2) decoders of FFmpeg 9.0.3:
/// `libavcodec/msmpeg4dec.c`, `libavcodec/msmpeg4.c`,
/// `libavcodec/msmpeg4data.c`, `libavcodec/msmpeg4_vc1_data.c`,
/// `libavcodec/wmv2dec.c`, `libavcodec/wmv2data.c`, the MSMPEG4 paths of
/// `libavcodec/h263.c`, `libavcodec/mpegvideo_dec.c`,
/// `libavcodec/mpegvideo_motion.c`, `libavcodec/mpegvideo_unquantize.c`,
/// `libavcodec/simple_idct.c` and `libavcodec/hpel_template.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2001 Fabrice Bellard,
/// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
/// and Copyright (c) 2002 The FFmpeg Project.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// Scope: 8-bit 4:2:0 I/P frames, MSMPEG4 v1/v2/v3, WMV1 and WMV2,
/// including WMV1/WMV2 intra/DC/AC prediction, WMV2 mspel interpolation,
/// WMV2 adaptive block transforms (8x4 / 4x8) and the optional H.263 loop
/// filter, WMV2 IntraX8 (`j_type`) I frames and the optional H.263 loop
/// filter. Not ported: error concealment.

///|
/// MSMPEG4 / WMV version codes (ordered like FFmpeg's enum).
let wmv_ver_v1 : Int = 1

///|
let wmv_ver_v2 : Int = 2

///|
let wmv_ver_v3 : Int = 3

///|
let wmv_ver_wmv1 : Int = 4

///|
let wmv_ver_wmv2 : Int = 5

///|
let wmv_mbac_bitrate : Int = 50 * 1024

///|
let wmv_ii_bitrate : Int = 128 * 1024

///|
let wmv_dc_max : Int = 119

///|
/// One decoded picture: visible yuv420p planes packed Y, Cb, Cr.
pub struct WmvFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
  /// 1 = I, 2 = P.
  pict_type : Int32
  keyframe : Bool
}

///|
/// One MSMPEG4 / WMV decoder session.
pub struct WmvDecoder {
  priv version : Int
  priv valid_dims : Bool
  priv width : Int
  priv height : Int
  priv mb_width : Int
  priv mb_height : Int
  priv y_stride : Int
  priv c_stride : Int
  priv luma_wrap : Int
  priv chroma_wrap : Int
  // Picture planes: current decode target and last-reference planes.
  priv mut cur_y : Array[Int32]
  priv mut cur_u : Array[Int32]
  priv mut cur_v : Array[Int32]
  priv mut ref_y : Array[Int32]
  priv mut ref_u : Array[Int32]
  priv mut ref_v : Array[Int32]
  // Frame-level predictor grids (persist across frames like FFmpeg's
  // dc_val / ac_val / coded_block buffers; motion vectors reset per frame).
  priv dc_y : Array[Int]
  priv dc_u : Array[Int]
  priv dc_v : Array[Int]
  priv ac_y : Array[Int32]
  priv ac_u : Array[Int32]
  priv ac_v : Array[Int32]
  priv coded_block : Array[Int]
  priv mv_x : Array[Int]
  priv mv_y : Array[Int]
  priv qscale_tab : Array[Int]
  priv skip_tab : Array[Bool]
  priv last_dc : Array[Int]
  priv blocks : Array[Array[Int32]]
  priv abt_block2 : Array[Array[Int32]]
  priv block_last_index : Array[Int]
  priv idct_tmp : Array[Int32]
  priv abt_type_table : Array[Int]
  priv mut gb : WmvBits
  priv mut errors : Int
  // Frame header state.
  priv mut qscale : Int
  priv mut y_dc_scale : Int
  priv mut c_dc_scale : Int
  priv mut pict_type : Int
  priv mut no_rounding : Bool
  priv mut slice_height : Int
  priv mut mb_intra : Bool
  priv mut ac_pred : Bool
  priv mut h263_aic_dir : Int
  priv mut inter_intra_pred : Bool
  priv mut use_skip_mb_code : Bool
  priv mut per_mb_rl_table : Bool
  priv mut rl_table_index : Int
  priv mut rl_chroma_table_index : Int
  priv mut dc_table_index : Int
  priv mut mv_table_index : Int
  priv mut bit_rate : Int
  priv mut flipflop_rounding : Bool
  priv mut esc3_level_length : Int
  priv mut esc3_run_length : Int
  priv mut mb_x : Int
  priv mut mb_y : Int
  priv mut first_slice_line : Bool
  priv mut mv_x_cur : Int
  priv mut mv_y_cur : Int
  priv mut hshift : Int
  priv mut abt_flag : Bool
  priv mut abt_type : Int
  priv mut per_block_abt : Bool
  priv mut per_mb_abt : Bool
  priv mut mspel_bit : Bool
  priv mut mspel : Bool
  priv mut loop_filter : Bool
  priv mut j_type_bit : Bool
  priv mut j_type : Bool
  priv mut top_left_mv_flag : Bool
  priv mut per_mb_rl_bit : Bool
  priv mut cbp_table_index : Int
  // VLC / RL tables.
  priv v_intra_mcbpc : WmvVlc
  priv v_inter_mcbpc : WmvVlc
  priv v_cbpy : WmvVlc
  priv v_mv : WmvVlc
  priv v_non_intra : Array[WmvVlc]
  priv v_mb_i : WmvVlc
  priv v_inter_intra : WmvVlc
  priv v_dc : Array[WmvVlc]
  priv v_v2_dc_lum : WmvVlc
  priv v_v2_dc_chrom : WmvVlc
  priv v_v2_mb_type : WmvVlc
  priv v_v2_cbpc : WmvVlc
  priv v_mv0 : WmvVlc
  priv v_mv1 : WmvVlc
  priv rl : Array[WmvRl]
  priv mut x8 : X8State?
}

///|
fn wmv_zip_pairs(codes : Array[Int], lens : Array[Int], count : Int) -> Array[Int] {
  let out = Array::make(count * 2, 0)
  for i in 0..<count {
    out[i * 2] = codes[i]
    out[i * 2 + 1] = lens[i]
  }
  out
}

///|
fn WmvDecoder::create(width : Int32, height : Int32, version : Int) -> WmvDecoder {
  let mut valid = true
  let mut w = width
  let mut h = height
  if w <= 0 || h <= 0 {
    valid = false
    w = 16
    h = 16
  }
  let wi = w
  let hi = h
  let mb_width = (wi + 15) / 16
  let mb_height = (hi + 15) / 16
  let y_stride = mb_width * 16
  let c_stride = mb_width * 8
  let luma_wrap = mb_width * 2 + 1
  let chroma_wrap = mb_width + 1
  let y_len = y_stride * mb_height * 16
  let c_len = c_stride * mb_height * 8
  let luma_cells = luma_wrap * (mb_height * 2 + 1)
  let chroma_cells = chroma_wrap * (mb_height + 1)
  let ref_y = Array::make(y_len, 128)
  let ref_u = Array::make(c_len, 128)
  let ref_v = Array::make(c_len, 128)
  let non_intra : Array[WmvVlc] = [
    wmv_vlc_from_pairs(wmv_mb_non_intra2, 128),
    wmv_vlc_from_pairs(wmv_mb_non_intra3, 128),
    wmv_vlc_from_pairs(wmv_mb_non_intra4, 128),
    wmv_vlc_from_pairs(wmv_table_mb_non_intra, 128),
  ]
  let dc_tables : Array[WmvVlc] = [
    wmv_vlc_from_pairs(wmv_dc_tab0_lum, 120),
    wmv_vlc_from_pairs(wmv_dc_tab0_chrom, 120),
    wmv_vlc_from_pairs(wmv_dc_tab1_lum, 120),
    wmv_vlc_from_pairs(wmv_dc_tab1_chrom, 120),
  ]
  let rl : Array[WmvRl] = [
    wmv_rl_build(wmv_rl0_vlc, 132, 85, wmv_rl0_run, wmv_rl0_level),
    wmv_rl_build(wmv_rl2_vlc, 185, 119, wmv_rl2_run, wmv_rl2_level),
    wmv_rl_build(
      wmv_mpeg4_intra_vlc,
      102,
      67,
      wmv_mpeg4_intra_run,
      wmv_mpeg4_intra_level,
    ),
    wmv_rl_build(wmv_rl1_vlc, 148, 81, wmv_rl1_run, wmv_rl1_level),
    wmv_rl_build(wmv_rl4_vlc, 168, 99, wmv_rl4_run, wmv_rl4_level),
    wmv_rl_build(
      wmv_h263_inter_vlc,
      102,
      58,
      wmv_h263_inter_run,
      wmv_h263_inter_level,
    ),
  ]
  {
    version,
    valid_dims: valid,
    width: wi,
    height: hi,
    mb_width,
    mb_height,
    y_stride,
    c_stride,
    luma_wrap,
    chroma_wrap,
    cur_y: Array::make(y_len, 0),
    cur_u: Array::make(c_len, 0),
    cur_v: Array::make(c_len, 0),
    ref_y,
    ref_u,
    ref_v,
    dc_y: Array::make(luma_cells, 1024),
    dc_u: Array::make(chroma_cells, 1024),
    dc_v: Array::make(chroma_cells, 1024),
    ac_y: Array::make(luma_cells * 16, 0),
    ac_u: Array::make(chroma_cells * 16, 0),
    ac_v: Array::make(chroma_cells * 16, 0),
    coded_block: Array::make(luma_cells, 0),
    mv_x: Array::make(luma_cells, 0),
    mv_y: Array::make(luma_cells, 0),
    qscale_tab: Array::make(mb_width * mb_height, 0),
    skip_tab: Array::make(mb_width * mb_height, false),
    last_dc: [128, 128, 128],
    blocks: Array::makei(6, fn(_i : Int) -> Array[Int32] {
      Array::make(64, 0)
    }),
    abt_block2: Array::makei(6, fn(_i : Int) -> Array[Int32] {
      Array::make(64, 0)
    }),
    block_last_index: Array::make(6, -1),
    idct_tmp: Array::make(64, 0),
    abt_type_table: Array::make(6, 0),
    gb: WmvBits::new(Bytes::make(0, b'\x00')),
    errors: if valid { 0 } else { 1 },
    qscale: 1,
    y_dc_scale: 8,
    c_dc_scale: 8,
    pict_type: 0,
    no_rounding: false,
    slice_height: mb_height,
    mb_intra: false,
    ac_pred: false,
    h263_aic_dir: 0,
    inter_intra_pred: false,
    use_skip_mb_code: false,
    per_mb_rl_table: false,
    rl_table_index: 2,
    rl_chroma_table_index: 2,
    dc_table_index: 0,
    mv_table_index: 0,
    bit_rate: 0,
    flipflop_rounding: false,
    esc3_level_length: 0,
    esc3_run_length: 0,
    mb_x: 0,
    mb_y: 0,
    first_slice_line: true,
    mv_x_cur: 0,
    mv_y_cur: 0,
    hshift: 0,
    abt_flag: false,
    abt_type: 0,
    per_block_abt: false,
    per_mb_abt: false,
    mspel_bit: false,
    mspel: false,
    loop_filter: false,
    j_type_bit: false,
    j_type: false,
    top_left_mv_flag: false,
    per_mb_rl_bit: false,
    cbp_table_index: 0,
    v_intra_mcbpc: wmv_vlc_from_pairs(
      wmv_zip_pairs(wmv_h263_intra_mcbpc_code, wmv_h263_intra_mcbpc_bits, 9),
      9,
    ),
    v_inter_mcbpc: wmv_vlc_from_pairs(
      wmv_zip_pairs(wmv_h263_inter_mcbpc_code, wmv_h263_inter_mcbpc_bits, 28),
      28,
    ),
    v_cbpy: wmv_vlc_from_pairs(wmv_h263_cbpy_tab, 16),
    v_mv: wmv_vlc_from_pairs(wmv_h263_mv_tab, 33),
    v_non_intra: non_intra,
    v_mb_i: wmv_vlc_from_pairs(wmv_msmp4_mb_i_table, 64),
    v_inter_intra: wmv_vlc_from_pairs(wmv_table_inter_intra, 4),
    v_dc: dc_tables,
    v_v2_dc_lum: wmv_build_v2_dc_vlc(wmv_mpeg4_dc_lum),
    v_v2_dc_chrom: wmv_build_v2_dc_vlc(wmv_mpeg4_dc_chrom),
    v_v2_mb_type: wmv_vlc_from_pairs(wmv_v2_mb_type, 8),
    v_v2_cbpc: wmv_vlc_from_pairs(wmv_v2_intra_cbpc, 4),
    v_mv0: wmv_vlc_from_lengths(wmv_mv_table0_lens, wmv_mv_table0, 1100),
    v_mv1: wmv_vlc_from_lengths(wmv_mv_table1_lens, wmv_mv_table1, 1100),
    rl,
    x8: None,
  }
}

///|
pub fn WmvDecoder::new_wmv1(width : Int32, height : Int32) -> WmvDecoder {
  WmvDecoder::create(width, height, wmv_ver_wmv1)
}

///|
pub fn WmvDecoder::new_wmv2(width : Int32, height : Int32) -> WmvDecoder {
  WmvDecoder::create(width, height, wmv_ver_wmv2)
}

///|
pub fn WmvDecoder::new_msmpeg4v1(width : Int32, height : Int32) -> WmvDecoder {
  WmvDecoder::create(width, height, wmv_ver_v1)
}

///|
pub fn WmvDecoder::new_msmpeg4v2(width : Int32, height : Int32) -> WmvDecoder {
  WmvDecoder::create(width, height, wmv_ver_v2)
}

///|
pub fn WmvDecoder::new_msmpeg4v3(width : Int32, height : Int32) -> WmvDecoder {
  WmvDecoder::create(width, height, wmv_ver_v3)
}

///|
pub fn WmvDecoder::error_count(self : WmvDecoder) -> Int {
  self.errors
}

///|
pub fn WmvDecoder::flush(self : WmvDecoder) -> Array[WmvFrame] {
  ignore(self)
  []
}

///|
pub fn WmvDecoder::reset(self : WmvDecoder) -> Unit {
  self.errors = if self.valid_dims { 0 } else { 1 }
  for i in 0..<self.cur_y.length() {
    self.cur_y[i] = 0
  }
  for i in 0..<self.cur_u.length() {
    self.cur_u[i] = 0
  }
  for i in 0..<self.cur_v.length() {
    self.cur_v[i] = 0
  }
  for i in 0..<self.ref_y.length() {
    self.ref_y[i] = 128
  }
  for i in 0..<self.ref_u.length() {
    self.ref_u[i] = 128
  }
  for i in 0..<self.ref_v.length() {
    self.ref_v[i] = 128
  }
  for i in 0..<self.dc_y.length() {
    self.dc_y[i] = 1024
  }
  for i in 0..<self.dc_u.length() {
    self.dc_u[i] = 1024
  }
  for i in 0..<self.dc_v.length() {
    self.dc_v[i] = 1024
  }
  for i in 0..<self.ac_y.length() {
    self.ac_y[i] = 0
  }
  for i in 0..<self.ac_u.length() {
    self.ac_u[i] = 0
  }
  for i in 0..<self.ac_v.length() {
    self.ac_v[i] = 0
  }
  for i in 0..<self.coded_block.length() {
    self.coded_block[i] = 0
  }
  for i in 0..<self.mv_x.length() {
    self.mv_x[i] = 0
    self.mv_y[i] = 0
  }
  for i in 0..<self.qscale_tab.length() {
    self.qscale_tab[i] = 0
    self.skip_tab[i] = false
  }
  self.last_dc[0] = 128
  self.last_dc[1] = 128
  self.last_dc[2] = 128
  for b in 0..<6 {
    self.block_last_index[b] = -1
    self.abt_type_table[b] = 0
    for j in 0..<64 {
      self.blocks[b][j] = 0
      self.abt_block2[b][j] = 0
    }
  }
  self.qscale = 1
  self.y_dc_scale = 8
  self.c_dc_scale = 8
  self.pict_type = 0
  self.no_rounding = false
  self.slice_height = self.mb_height
  self.mb_intra = false
  self.ac_pred = false
  self.h263_aic_dir = 0
  self.inter_intra_pred = false
  self.use_skip_mb_code = false
  self.per_mb_rl_table = false
  self.rl_table_index = 2
  self.rl_chroma_table_index = 2
  self.dc_table_index = 0
  self.mv_table_index = 0
  self.bit_rate = 0
  self.flipflop_rounding = false
  self.esc3_level_length = 0
  self.esc3_run_length = 0
  self.mb_x = 0
  self.mb_y = 0
  self.first_slice_line = true
  self.mv_x_cur = 0
  self.mv_y_cur = 0
  self.hshift = 0
  self.abt_flag = false
  self.abt_type = 0
  self.per_block_abt = false
  self.per_mb_abt = false
  self.mspel_bit = false
  self.mspel = false
  self.loop_filter = false
  self.j_type_bit = false
  self.j_type = false
  self.top_left_mv_flag = false
  self.per_mb_rl_bit = false
  self.cbp_table_index = 0
}

///|
/// Parse the 32-bit WMV2 stream extradata (FRAME/EXT header words).
pub fn WmvDecoder::parse_extradata(self : WmvDecoder, data : Bytes) -> Unit {
  if self.version != wmv_ver_wmv2 {
    return
  }
  if data.length() < 4 {
    self.errors += 1
    return
  }
  let gb = WmvBits::new(data)
  ignore(gb.bits(5)) // fps
  self.bit_rate = gb.bits(11) * 1024
  self.mspel_bit = gb.bit() != 0
  self.loop_filter = gb.bit() != 0
  self.abt_flag = gb.bit() != 0
  self.j_type_bit = gb.bit() != 0
  self.top_left_mv_flag = gb.bit() != 0
  self.per_mb_rl_bit = gb.bit() != 0
  let code = gb.bits(3)
  if code == 0 {
    self.errors += 1
    return
  }
  let sh = self.mb_height / code
  self.slice_height = if sh < 1 { 1 } else { sh }
}

///|
fn WmvDecoder::set_qscale(self : WmvDecoder, q : Int) -> Unit {
  let qs = wmv_clip_int(q, 1, 31)
  self.qscale = qs
  if self.version == wmv_ver_v3 {
    self.y_dc_scale = wmv_mpeg4_y_dc_scale[qs]
    self.c_dc_scale = wmv_mpeg4_c_dc_scale[qs]
  } else if self.version >= wmv_ver_wmv1 {
    self.y_dc_scale = wmv1_y_dc_scale[qs]
    self.c_dc_scale = wmv1_c_dc_scale[qs]
  } else {
    self.y_dc_scale = 8
    self.c_dc_scale = 8
  }
}

///|
/// Parse the FFmpeg MSMPEG4 ext header with a fixed bit budget (used by WMV1
/// right after the first 12 header bits and by V1-V3 at the end of I frames).
fn WmvDecoder::parse_ext_header_budget(self : WmvDecoder, total_bits : Int) -> Unit {
  let left = total_bits - self.gb.pos
  let length = if self.version >= wmv_ver_v3 { 17 } else { 16 }
  if left >= length && left < length + 8 {
    self.gb.skip(5) // fps
    self.bit_rate = self.gb.bits(11) * 1024
    if self.version >= wmv_ver_v3 {
      self.flipflop_rounding = self.gb.bit() != 0
    } else {
      self.flipflop_rounding = false
    }
  } else if left < length + 8 {
    self.flipflop_rounding = false
  }
}

///|
/// Parse the MSMPEG4 v1/v2/v3 and WMV1 picture header.
/// Returns -1 on error, 0 on a normal frame header.
fn WmvDecoder::parse_msmpeg4_header(self : WmvDecoder) -> Int {
  let gb = self.gb
  if gb.left() * 8 < self.mb_width * self.mb_height {
    return -1
  }
  if self.version == wmv_ver_v1 {
    if gb.bits(32) != 0x00000100 {
      return -1
    }
    gb.skip(5) // frame number
  }
  self.pict_type = gb.bits(2) + 1
  if self.pict_type != 1 && self.pict_type != 2 {
    return -1
  }
  let q = gb.bits(5)
  if q == 0 {
    return -1
  }
  self.set_qscale(q)
  if self.pict_type == 1 {
    let code = gb.bits(5)
    if self.version == wmv_ver_v1 {
      if code == 0 || code > self.mb_height {
        return -1
      }
      self.slice_height = code
    } else {
      if code < 0x17 {
        return -1
      }
      let div = code - 0x16
      let sh = self.mb_height / div
      self.slice_height = if sh < 1 { 1 } else { sh }
    }
    if self.version == wmv_ver_v1 || self.version == wmv_ver_v2 {
      self.rl_chroma_table_index = 2
      self.rl_table_index = 2
      self.dc_table_index = 0
    } else if self.version == wmv_ver_v3 {
      self.rl_chroma_table_index = gb.decode012()
      self.rl_table_index = gb.decode012()
      self.dc_table_index = gb.bit()
    } else {
      // WMV1
      self.parse_ext_header_budget(32)
      if self.bit_rate > wmv_mbac_bitrate {
        self.per_mb_rl_table = gb.bit() != 0
      } else {
        self.per_mb_rl_table = false
      }
      if !self.per_mb_rl_table {
        self.rl_chroma_table_index = gb.decode012()
        self.rl_table_index = gb.decode012()
      }
      self.dc_table_index = gb.bit()
      self.inter_intra_pred = false
    }
    self.no_rounding = true
  } else {
    if self.version == wmv_ver_v1 || self.version == wmv_ver_v2 {
      if self.version == wmv_ver_v1 {
        self.use_skip_mb_code = true
      } else {
        self.use_skip_mb_code = gb.bit() != 0
      }
      self.rl_table_index = 2
      self.rl_chroma_table_index = 2
      self.dc_table_index = 0
      self.mv_table_index = 0
    } else if self.version == wmv_ver_v3 {
      self.use_skip_mb_code = gb.bit() != 0
      self.rl_table_index = gb.decode012()
      self.rl_chroma_table_index = self.rl_table_index
      self.dc_table_index = gb.bit()
      self.mv_table_index = gb.bit()
    } else {
      // WMV1
      self.use_skip_mb_code = gb.bit() != 0
      if self.bit_rate > wmv_mbac_bitrate {
        self.per_mb_rl_table = gb.bit() != 0
      } else {
        self.per_mb_rl_table = false
      }
      if !self.per_mb_rl_table {
        self.rl_table_index = gb.decode012()
        self.rl_chroma_table_index = self.rl_table_index
      }
      self.dc_table_index = gb.bit()
      self.mv_table_index = gb.bit()
      self.inter_intra_pred = self.width * self.height < 320 * 240 &&
        self.bit_rate <= wmv_ii_bitrate
    }
    if self.flipflop_rounding {
      self.no_rounding = !self.no_rounding
    } else {
      self.no_rounding = false
    }
  }
  self.esc3_level_length = 0
  self.esc3_run_length = 0
  0
}

///|
/// Parse the WMV2 picture header. Returns -1 error, 0 normal, 1 skipped.
fn WmvDecoder::parse_wmv2_header(self : WmvDecoder) -> Int {
  let gb = self.gb
  self.pict_type = gb.bit() + 1
  if self.pict_type == 1 {
    ignore(gb.bits(7))
  }
  let q = gb.bits(5)
  if q <= 0 {
    return -1
  }
  self.set_qscale(q)
  if self.pict_type != 1 && gb.left() > 0 && gb.peek(1) != 0 {
    let save = gb.pos
    let skip_type = gb.bits(2)
    let mut run = if skip_type == 3 {
      self.mb_width
    } else {
      self.mb_height
    }
    while run > 0 {
      let block = if run < 25 { run } else { 25 }
      let v = gb.bits(block)
      if v + 1 != 1 << block {
        break
      }
      run -= block
    }
    gb.pos = save
    if run == 0 {
      return 1
    }
  }
  self.esc3_level_length = 0
  self.esc3_run_length = 0
  0
}

///|
/// WMV2 `parse_mb_skip`: fill the per-frame P macroblock skip map.
fn WmvDecoder::parse_mb_skip(self : WmvDecoder) -> Bool {
  let gb = self.gb
  let mw = self.mb_width
  let mh = self.mb_height
  let skip_type = gb.bits(2)
  if skip_type == 0 {
    for i in 0..<(mw * mh) {
      self.skip_tab[i] = false
    }
  } else if skip_type == 1 {
    if gb.left() < mh * mw {
      return false
    }
    for y in 0..<mh {
      for x in 0..<mw {
        self.skip_tab[y * mw + x] = gb.bit() != 0
      }
    }
  } else if skip_type == 2 {
    for y in 0..<mh {
      if gb.left() < 1 {
        return false
      }
      if gb.bit() != 0 {
        for x in 0..<mw {
          self.skip_tab[y * mw + x] = true
        }
      } else {
        if gb.left() < mw {
          return false
        }
        for x in 0..<mw {
          self.skip_tab[y * mw + x] = gb.bit() != 0
        }
      }
    }
  } else {
    for x in 0..<mw {
      if gb.left() < 1 {
        return false
      }
      if gb.bit() != 0 {
        for y in 0..<mh {
          self.skip_tab[y * mw + x] = true
        }
      } else {
        if gb.left() < mh {
          return false
        }
        for y in 0..<mh {
          self.skip_tab[y * mw + x] = gb.bit() != 0
        }
      }
    }
  }
  let mut coded = 0
  for i in 0..<(mw * mh) {
    if !self.skip_tab[i] {
      coded += 1
    }
  }
  if coded > gb.left() {
    return false
  }
  true
}

///|
/// WMV2 secondary picture header (`ff_wmv2_decode_secondary_picture_header`).
/// Returns -1 error, 1 unsupported IntraX8 I frame, 0 ok.
fn WmvDecoder::parse_wmv2_secondary_header(self : WmvDecoder) -> Int {
  let gb = self.gb
  if self.pict_type == 1 {
    for i in 0..<(self.mb_width * self.mb_height) {
      self.skip_tab[i] = false
    }
    if self.j_type_bit {
      self.j_type = gb.bit() != 0
    } else {
      self.j_type = false
    }
    if self.j_type {
      return 1
    }
    if self.per_mb_rl_bit {
      self.per_mb_rl_table = gb.bit() != 0
    } else {
      self.per_mb_rl_table = false
    }
    if !self.per_mb_rl_table {
      self.rl_chroma_table_index = gb.decode012()
      self.rl_table_index = gb.decode012()
    }
    self.dc_table_index = gb.bit()
    if gb.left() * 8 < self.mb_width * self.mb_height {
      return -1
    }
    self.inter_intra_pred = false
    self.no_rounding = true
  } else {
    self.j_type = false
    if !self.parse_mb_skip() {
      return -1
    }
    let cbp_index = gb.decode012()
    self.cbp_table_index = wmv2_get_cbp_table_index(self.qscale, cbp_index)
    if self.mspel_bit {
      self.mspel = gb.bit() != 0
    } else {
      self.mspel = false
    }
    if self.abt_flag {
      self.per_mb_abt = gb.bit() == 0
      if !self.per_mb_abt {
        self.abt_type = gb.decode012()
      }
    }
    if self.per_mb_rl_bit {
      self.per_mb_rl_table = gb.bit() != 0
    } else {
      self.per_mb_rl_table = false
    }
    if !self.per_mb_rl_table {
      self.rl_table_index = gb.decode012()
      self.rl_chroma_table_index = self.rl_table_index
    }
    if gb.left() < 2 {
      return -1
    }
    self.dc_table_index = gb.bit()
    self.mv_table_index = gb.bit()
    self.inter_intra_pred = false
    self.no_rounding = !self.no_rounding
  }
  self.esc3_level_length = 0
  self.esc3_run_length = 0
  0
}

///|
fn WmvDecoder::start_frame_state(self : WmvDecoder) -> Unit {
  for i in 0..<self.mv_x.length() {
    self.mv_x[i] = 0
    self.mv_y[i] = 0
  }
  for i in 0..<self.skip_tab.length() {
    self.skip_tab[i] = false
  }
  self.mb_x = 0
  self.mb_y = 0
  self.first_slice_line = true
  self.mv_x_cur = 0
  self.mv_y_cur = 0
  self.hshift = 0
  self.mb_intra = false
  self.ac_pred = false
  self.h263_aic_dir = 0
  self.abt_type = 0
  self.per_block_abt = false
  self.mspel = false
  self.j_type = false
}

///|
fn WmvDecoder::decode_slice(self : WmvDecoder) -> Bool {
  let resync_x = self.mb_x
  let resync_y = self.mb_y
  self.first_slice_line = true
  while self.mb_y < self.mb_height {
    if resync_y + self.slice_height == self.mb_y {
      return true
    }
    if self.version == wmv_ver_v1 {
      self.last_dc[0] = 128
      self.last_dc[1] = 128
      self.last_dc[2] = 128
    }
    while self.mb_x < self.mb_width {
      if resync_x == self.mb_x && resync_y + 1 == self.mb_y {
        self.first_slice_line = false
      }
      if !self.decode_mb() {
        return false
      }
      if !self.mb_intra {
        self.clean_intra_tables()
      }
      self.update_motion_val()
      if !self.reconstruct_mb() {
        return false
      }
      if self.loop_filter {
        self.loop_filter_mb()
      }
      self.mb_x += 1
    }
    self.mb_x = 0
    self.mb_y += 1
  }
  true
}

///|
fn WmvDecoder::decode_frame_mbs(self : WmvDecoder) -> Bool {
  let mut ok = self.decode_slice()
  while self.mb_y < self.mb_height {
    if self.slice_height == 0 ||
      self.mb_x != 0 ||
      !ok ||
      self.mb_y % self.slice_height != 0 ||
      self.gb.left() < 0 {
      break
    }
    if self.version < wmv_ver_wmv1 {
      self.clean_buffers_slice()
    }
    ok = self.decode_slice()
  }
  ok
}

///|
fn WmvDecoder::make_frame(self : WmvDecoder) -> WmvFrame {
  let w = self.width
  let h = self.height
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let out = Array::make(w * h + 2 * cw * ch, b'\x00')
  for y in 0..<h {
    for x in 0..<w {
      out[y * w + x] = self.cur_y[y * self.y_stride + x].to_byte()
    }
  }
  let off = w * h
  for y in 0..<ch {
    for x in 0..<cw {
      out[off + y * cw + x] = self.cur_u[y * self.c_stride + x].to_byte()
      out[off + cw * ch + y * cw + x] = self.cur_v[y * self.c_stride +
      x].to_byte()
    }
  }
  {
    width: w,
    height: h,
    pix_fmt: "yuv420p",
    data: Bytes::from_array(out),
    pict_type: self.pict_type,
    keyframe: self.pict_type == 1,
  }
}

///|
pub fn WmvDecoder::decode(
  self : WmvDecoder,
  data : Bytes,
) -> Array[WmvFrame] {
  let out : Array[WmvFrame] = []
  if !self.valid_dims || data.length() == 0 {
    return out
  }
  self.gb = WmvBits::new(data)
  let hdr = if self.version == wmv_ver_wmv2 {
    self.parse_wmv2_header()
  } else {
    self.parse_msmpeg4_header()
  }
  if hdr < 0 {
    self.errors += 1
    return out
  }
  if hdr == 1 {
    return out
  }
  self.start_frame_state()
  let mut intrax8_done = false
  if self.version == wmv_ver_wmv2 {
    let sec = self.parse_wmv2_secondary_header()
    if sec < 0 {
      self.errors += 1
      return out
    }
    if sec == 1 {
      if !self.decode_intrax8_frame() {
        self.errors += 1
        return out
      }
      intrax8_done = true
    }
  }
  if !intrax8_done && !self.decode_frame_mbs() {
    self.errors += 1
    return out
  }
  if self.version < wmv_ver_wmv1 && self.pict_type == 1 {
    self.parse_ext_header_budget(data.length() * 8)
  }
  let frame = self.make_frame()
  out.push(frame)
  let ty = self.cur_y
  let tu = self.cur_u
  let tv = self.cur_v
  self.cur_y = self.ref_y
  self.cur_u = self.ref_u
  self.cur_v = self.ref_v
  self.ref_y = ty
  self.ref_u = tu
  self.ref_v = tv
  out
}
