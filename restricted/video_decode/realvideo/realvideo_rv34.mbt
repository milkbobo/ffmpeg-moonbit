///|
/// RealVideo RV30 (RealVideo 3.0) and RV40 (RealVideo 4.0) video decoder
/// port, top-level state, slice header parsing, slice decoding, frame
/// lifecycle and the public decoder API.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv34.c` (`ff_rv34_decode_init`,
/// `ff_rv34_decode_frame`, `rv34_decode_slice`, `check_slice_end`,
/// `finish_frame`, `ff_rv34_get_start_offset`), `libavcodec/rv30.c`
/// (`rv30_parse_slice_header`, `rv30_decode_init`),
/// `libavcodec/rv40.c` (`rv40_parse_slice_header`, `get_dimension`,
/// `rv40_parse_picture_size`, `rv40_decode_init`),
/// `libavcodec/mpegvideo_dec.c` (`ff_mpv_frame_start`,
/// `ff_mpv_alloc_dummy_frames`, `ff_mpeg_flush`) and
/// `libavcodec/mpegpicture.c` (picture table allocation).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Mike Melanson, Konstantin Shishkov,
/// Copyright (c) 2007 Konstantin Shishkov,
/// Copyright (c) 2000,2001 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// Scope: 8-bit 4:2:0 RV30/RV40 I/P/B frames with the full macroblock
/// prediction, residual decoding, motion compensation and loop filter
/// paths of the C decoder. Error concealment (`ff_er_*`) and frame
/// threading are not ported: on a malformed slice the decoder reports an
/// error and returns no picture instead of concealing the frame.

let rv34_margin : Int = 32

///|
/// `SliceInfo`.
priv struct Rv34SliceInfo {
  mut type_ : Int
  mut quant : Int
  mut vlc_set : Int
  mut start : Int
  mut end : Int
  mut width : Int
  mut height : Int
  mut pts : Int
}

///|
fn Rv34SliceInfo::new() -> Rv34SliceInfo {
  {
    type_: 0,
    quant: 0,
    vlc_set: 0,
    start: 0,
    end: 0,
    width: 0,
    height: 0,
    pts: 0,
  }
}

///|
/// One decoded or reference picture with its motion vectors and per-MB
/// tables.
priv struct Rv34Pic {
  y : Array[Int]
  u : Array[Int]
  v : Array[Int]
  mb_type : Array[Int]
  qscale_table : Array[Int]
  mv0x : Array[Int]
  mv0y : Array[Int]
  mv1x : Array[Int]
  mv1y : Array[Int]
  pict_type : Int
}

///|
/// Decoder state, roughly `RV34DecContext` plus the parts of
/// `MpegEncContext` it reads.
priv struct Rv34State {
  rv30 : Bool
  max_rpr : Int
  orig_width : Int
  orig_height : Int
  mut width : Int
  mut height : Int
  mut mb_width : Int
  mut mb_height : Int
  mut mb_stride : Int
  mut mb_border : Int
  mut mb_num : Int
  mut b8_stride : Int
  extradata : Bytes
  mut y_stride : Int
  mut uv_stride : Int
  mut y_origin : Int
  mut uv_origin : Int
  mut cur_pic : Rv34Pic?
  mut last_pic : Rv34Pic?
  mut next_pic : Rv34Pic?
  si : Rv34SliceInfo
  mut mb_num_left : Int
  mut mb_skip_run : Int
  mut intra_types : Array[Int]
  mut intra_types_stride : Int
  mut intra_base : Int
  mut mb_type_arr : Array[Int]
  mut cbp_luma : Array[Int]
  mut cbp_chroma : Array[Int]
  mut deblock_coefs : Array[Int]
  block : Array[Int]
  avail_cache : Array[Int]
  dmvx : Array[Int]
  dmvy : Array[Int]
  mut luma_vlc : Int
  mut chroma_vlc : Int
  mut is16 : Bool
  mut cur_vlcs_inter : Bool
  mut cur_vlcs_idx : Int
  mut scaled_weight : Int
  mut weight1 : Int
  mut weight2 : Int
  mut mv_weight1 : Int
  mut mv_weight2 : Int
  mut cur_pts : Int
  mut last_pts : Int
  mut next_pts : Int
  mut mb_x : Int
  mut mb_y : Int
  mut first_slice_line : Bool
  mut resync_mb_x : Int
  mut resync_mb_y : Int
  mut pict_type : Int
  mut qscale : Int
  mut gb : RvBits
  mut tmp_y0 : Array[Int]
  mut tmp_y1 : Array[Int]
  mut tmp_u0 : Array[Int]
  mut tmp_v0 : Array[Int]
  mut tmp_u1 : Array[Int]
  mut tmp_v1 : Array[Int]
  mut emu_y : Array[Int]
  mut emu_uv : Array[Int]
}

///|
fn Rv34State::new_state(
  rv30 : Bool,
  max_rpr : Int,
  orig_width : Int,
  orig_height : Int,
  extradata : Bytes,
) -> Rv34State {
  {
    rv30,
    max_rpr,
    orig_width,
    orig_height,
    width: 0,
    height: 0,
    mb_width: 0,
    mb_height: 0,
    mb_stride: 0,
    mb_border: 0,
    mb_num: 0,
    b8_stride: 0,
    extradata,
    y_stride: 0,
    uv_stride: 0,
    y_origin: 0,
    uv_origin: 0,
    cur_pic: None,
    last_pic: None,
    next_pic: None,
    si: Rv34SliceInfo::new(),
    mb_num_left: 0,
    mb_skip_run: 0,
    intra_types: [],
    intra_types_stride: 0,
    intra_base: 0,
    mb_type_arr: [],
    cbp_luma: [],
    cbp_chroma: [],
    deblock_coefs: [],
    block: Array::make(16, 0),
    avail_cache: Array::make(12, 0),
    dmvx: Array::make(4, 0),
    dmvy: Array::make(4, 0),
    luma_vlc: 0,
    chroma_vlc: 0,
    is16: false,
    cur_vlcs_inter: false,
    cur_vlcs_idx: 0,
    scaled_weight: 0,
    weight1: 8192,
    weight2: 8192,
    mv_weight1: 8192,
    mv_weight2: 8192,
    cur_pts: 0,
    last_pts: 0,
    next_pts: 0,
    mb_x: 0,
    mb_y: 0,
    first_slice_line: false,
    resync_mb_x: 0,
    resync_mb_y: 0,
    pict_type: 1,
    qscale: 0,
    gb: RvBits::new(b""),
    tmp_y0: [],
    tmp_y1: [],
    tmp_u0: [],
    tmp_v0: [],
    tmp_u1: [],
    tmp_v1: [],
    emu_y: [],
    emu_uv: [],
  }
}

///|
/// Check picture dimensions like `av_image_check_size`.
fn rv34_image_check_size(w : Int, h : Int) -> Bool {
  if w <= 0 || h <= 0 {
    return false
  }
  if w > 16384 || h > 16384 {
    return false
  }
  if w * h > 1 << 24 {
    return false
  }
  true
}

///|
/// Allocate / reallocate all dimension-dependent tables, dropping the
/// picture references (matches `ff_mpv_common_frame_size_change` plus
/// `rv34_decoder_realloc`).
fn Rv34State::set_dimensions(self : Rv34State, width : Int, height : Int) -> Unit {
  self.width = width
  self.height = height
  self.mb_width = (width + 15) / 16
  self.mb_height = (height + 15) / 16
  self.mb_stride = self.mb_width + 1
  self.mb_border = self.mb_stride + 1
  self.mb_num = self.mb_width * self.mb_height
  self.b8_stride = self.mb_width * 2 + 1
  self.y_stride = self.mb_width * 16 + 2 * rv34_margin
  self.uv_stride = self.mb_width * 8 + 2 * rv34_margin
  self.y_origin = rv34_margin * self.y_stride + rv34_margin
  self.uv_origin = rv34_margin * self.uv_stride + rv34_margin
  self.intra_types_stride = self.mb_width * 4 + 4
  self.intra_base = self.intra_types_stride * 4
  self.intra_types = Array::make(self.intra_types_stride * 8, -1)
  let mb_size = self.mb_border +
    self.mb_height * self.mb_stride +
    self.mb_stride +
    4
  self.mb_type_arr = Array::make(mb_size, 0)
  self.cbp_luma = Array::make(mb_size, 0)
  self.cbp_chroma = Array::make(mb_size, 0)
  self.deblock_coefs = Array::make(mb_size, 0)
  self.tmp_y0 = Array::make(16 * self.y_stride, 0)
  self.tmp_y1 = Array::make(16 * self.y_stride, 0)
  self.tmp_u0 = Array::make(8 * self.uv_stride, 0)
  self.tmp_v0 = Array::make(8 * self.uv_stride, 0)
  self.tmp_u1 = Array::make(8 * self.uv_stride, 0)
  self.tmp_v1 = Array::make(8 * self.uv_stride, 0)
  self.emu_y = Array::make(24 * self.y_stride, 0)
  self.emu_uv = Array::make(20 * self.uv_stride, 0)
  self.cur_pic = None
  self.last_pic = None
  self.next_pic = None
  self.mb_x = 0
  self.mb_y = 0
  self.mb_num_left = 0
  self.mb_skip_run = 0
  self.first_slice_line = false
  self.resync_mb_x = 0
  self.resync_mb_y = 0
}

///|
fn Rv34State::alloc_picture(self : Rv34State, pict_type : Int) -> Rv34Pic {
  let y_rows = self.mb_height * 16 + 2 * rv34_margin
  let uv_rows = self.mb_height * 8 + 2 * rv34_margin
  let y_len = y_rows * self.y_stride
  let uv_len = uv_rows * self.uv_stride
  let mb_size = self.mb_border +
    self.mb_height * self.mb_stride +
    self.mb_stride +
    4
  let mv_size = 4 + self.b8_stride * (2 * self.mb_height) + 8
  {
    y: Array::make(y_len, 0x80),
    u: Array::make(uv_len, 128),
    v: Array::make(uv_len, 128),
    mb_type: Array::make(mb_size, 0),
    qscale_table: Array::make(mb_size, 0),
    mv0x: Array::make(mv_size, 0),
    mv0y: Array::make(mv_size, 0),
    mv1x: Array::make(mv_size, 0),
    mv1y: Array::make(mv_size, 0),
    pict_type,
  }
}

///|
/// `ff_mpv_frame_start` + `ff_mpv_alloc_dummy_frames`.
fn Rv34State::frame_start(self : Rv34State) -> Unit {
  let cur = self.alloc_picture(self.pict_type)
  self.cur_pic = Some(cur)
  if self.pict_type != 3 {
    self.last_pic = self.next_pic
    self.next_pic = Some(cur)
  }
  if self.last_pic is None && self.pict_type != 1 {
    let dummy = self.alloc_picture(self.pict_type)
    self.last_pic = Some(dummy)
  }
  if self.next_pic is None && self.pict_type == 3 {
    let dummy = self.alloc_picture(self.pict_type)
    self.next_pic = Some(dummy)
  }
}

///|
/// `ff_rv34_get_start_offset`.
fn rv34_get_start_offset(gb : RvBits, mb_size : Int) -> Int {
  let mut i = 0
  while i < 5 {
    if rv34_mb_max_sizes[i] >= mb_size - 1 {
      break
    }
    i += 1
  }
  gb.bits(rv34_mb_bits_sizes[i])
}

///|
/// `get_dimension` of rv40.c.
fn rv40_get_dimension(gb : RvBits, dim : Array[Int]) -> Int {
  let t0 = gb.bits(3)
  let mut val = dim[t0]
  if val < 0 {
    let bit = gb.bit()
    let idx = bit - val
    if idx < 0 || idx >= dim.length() {
      return -1
    }
    val = dim[idx]
  }
  if val == 0 {
    while true {
      if gb.bits_left() < 8 {
        return -1
      }
      let t = gb.bits(8)
      val += t << 2
      if t != 0xFF {
        break
      }
    }
  }
  val
}

///|
/// Slice header parser dispatch (`parse_slice_header` callback).
fn Rv34State::parse_slice_header(
  self : Rv34State,
  gb : RvBits,
  si : Rv34SliceInfo,
) -> Bool {
  si.type_ = 0
  si.quant = 0
  si.vlc_set = 0
  si.start = 0
  si.end = 0
  si.width = 0
  si.height = 0
  si.pts = 0
  let mut w = self.width
  let mut h = self.height
  if self.rv30 {
    if gb.bits(3) != 0 {
      return false
    }
    si.type_ = gb.bits(2)
    if si.type_ == 1 {
      si.type_ = 0
    }
    if gb.bit() != 0 {
      return false
    }
    si.quant = gb.bits(5)
    gb.skip(1)
    si.pts = gb.bits(13)
    let rpr = gb.bits(rv_log2(self.max_rpr) + 1)
    if rpr != 0 {
      if rpr > self.max_rpr {
        return false
      }
      if self.extradata.length() < rpr * 2 + 8 {
        return false
      }
      w = self.extradata[6 + rpr * 2].to_int() << 2
      h = self.extradata[7 + rpr * 2].to_int() << 2
    } else {
      w = self.orig_width
      h = self.orig_height
    }
    si.width = w
    si.height = h
    let mb_size = ((w + 15) >> 4) * ((h + 15) >> 4)
    si.start = rv34_get_start_offset(gb, mb_size)
    gb.skip(1)
    true
  } else {
    if gb.bit() != 0 {
      return false
    }
    si.type_ = gb.bits(2)
    if si.type_ == 1 {
      si.type_ = 0
    }
    si.quant = gb.bits(5)
    if gb.bits(2) != 0 {
      return false
    }
    si.vlc_set = gb.bits(2)
    gb.skip(1)
    si.pts = gb.bits(13)
    if si.type_ == 0 || gb.bit() == 0 {
      let ww = rv40_get_dimension(gb, rv40_standard_widths)
      if ww < 0 {
        return false
      }
      let hh = rv40_get_dimension(gb, rv40_standard_heights)
      if hh < 0 {
        return false
      }
      w = ww
      h = hh
    }
    if !rv34_image_check_size(w, h) {
      return false
    }
    si.width = w
    si.height = h
    let mb_size = ((w + 15) >> 4) * ((h + 15) >> 4)
    si.start = rv34_get_start_offset(gb, mb_size)
    true
  }
}

///|
/// `check_slice_end`.
fn Rv34State::check_slice_end(self : Rv34State) -> Bool {
  if self.mb_y >= self.mb_height {
    return true
  }
  if self.mb_num_left == 0 {
    return true
  }
  if self.mb_skip_run > 1 {
    return false
  }
  let bits = self.gb.bits_left()
  if bits <= 0 {
    return true
  }
  if bits < 8 && self.gb.peek(bits) == 0 {
    return true
  }
  false
}

///|
/// `rv34_decode_slice`. Returns 1 when the last macroblock row was
/// finished, 0 otherwise and -1 on error.
fn Rv34State::decode_slice(self : Rv34State, end : Int, buf : Bytes) -> Int {
  let gb = RvBits::new(buf)
  self.gb = gb
  if !self.parse_slice_header(gb, self.si) {
    return -1
  }
  let slice_type = if self.si.type_ != 0 { self.si.type_ } else { 1 }
  if slice_type != self.pict_type {
    return -1
  }
  if self.width != self.si.width || self.height != self.si.height {
    return -1
  }
  self.si.end = end
  self.mb_num_left = self.si.end - self.si.start
  self.mb_skip_run = 0
  let mb_pos_cur = self.mb_x + self.mb_y * self.mb_width
  if self.si.start != mb_pos_cur {
    self.mb_x = self.si.start % self.mb_width
    self.mb_y = self.si.start / self.mb_width
  }
  let hist_len = self.intra_types_stride * 8
  for i in 0..<hist_len {
    self.intra_types[i] = -1
  }
  self.first_slice_line = true
  self.resync_mb_x = self.mb_x
  self.resync_mb_y = self.mb_y
  while !self.check_slice_end() {
    let intra_off = self.intra_base + self.mb_x * 4 + 4
    let res = if self.si.type_ != 0 {
      self.decode_inter_macroblock(intra_off)
    } else {
      self.decode_intra_macroblock(intra_off)
    }
    if res < 0 {
      return -1
    }
    self.mb_x += 1
    if self.mb_x == self.mb_width {
      self.mb_x = 0
      self.mb_y += 1
      let half = self.intra_types_stride * 4
      for i in 0..<half {
        self.intra_types[i] = self.intra_types[self.intra_base + i]
      }
      for i in 0..<half {
        self.intra_types[self.intra_base + i] = -1
      }
      if self.mb_y >= 2 {
        self.apply_loop_filter(self.mb_y - 2)
      }
    }
    if self.mb_x == self.resync_mb_x {
      self.first_slice_line = false
    }
    self.mb_num_left -= 1
  }
  if self.mb_y == self.mb_height {
    1
  } else {
    0
  }
}

///|
fn rv_rl32(data : Bytes, off : Int) -> Int {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
fn rv_rb32(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 24) |
  (data[off + 1].to_int() << 16) |
  (data[off + 2].to_int() << 8) |
  data[off + 3].to_int()
}

///|
/// `get_slice_offset`: slice table entries live at `data + 1 + 8*n`.
fn rv34_slice_offset(
  data : Bytes,
  n : Int,
  slice_count : Int,
  payload_size : Int,
) -> Int {
  if n < slice_count {
    let le = rv_rl32(data, 1 + n * 8)
    if le == 1 {
      rv_rl32(data, 5 + n * 8)
    } else {
      rv_rb32(data, 5 + n * 8)
    }
  } else {
    payload_size
  }
}

///|
fn rv34_get_pts_diff(a : Int, b : Int) -> Int {
  (a - b + 8192) & 0x1FFF
}

///|
/// Pack a decoded picture into the visible yuv420p layout.
fn Rv34State::pack_frame(self : Rv34State, pic : Rv34Pic) -> RvFrame {
  let w = self.width
  let h = self.height
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let out = Array::make(w * h + 2 * cw * ch, b'\x00')
  let ys = self.y_stride
  let uvs = self.uv_stride
  for y in 0..<h {
    let row = self.y_origin + y * ys
    for x in 0..<w {
      out[y * w + x] = pic.y[row + x].to_byte()
    }
  }
  let coff = w * h
  for y in 0..<ch {
    let row = self.uv_origin + y * uvs
    for x in 0..<cw {
      out[coff + y * cw + x] = pic.u[row + x].to_byte()
      out[coff + cw * ch + y * cw + x] = pic.v[row + x].to_byte()
    }
  }
  {
    width: w,
    height: h,
    pix_fmt: "yuv420p",
    data: Bytes::from_array(out),
    pict_type: pic.pict_type,
    keyframe: pic.pict_type == 1,
  }
}

///|
/// `finish_frame`: emit the current B picture or the previous reference
/// picture.
fn Rv34State::finish_frame(self : Rv34State) -> RvFrame? {
  self.mb_num_left = 0
  if self.pict_type == 3 {
    match self.cur_pic {
      Some(p) => Some(self.pack_frame(p))
      None => None
    }
  } else {
    match self.last_pic {
      Some(p) => Some(self.pack_frame(p))
      None => None
    }
  }
}

///|
/// RealVideo RV30 / RV40 video decoder session.
pub struct Rv34Decoder {
  priv s : Rv34State
  priv mut errors : Int
}

///|
fn rv34_make_decoder(
  rv30 : Bool,
  width : Int,
  height : Int,
  extradata : Bytes,
) -> Rv34Decoder {
  let mut max_rpr = 0
  let mut init_errors = 0
  if rv30 {
    if extradata.length() < 2 {
      init_errors = 1
    } else {
      max_rpr = extradata[1].to_int() & 7
    }
  }
  let orig_w = if rv30 { width } else { 0 }
  let orig_h = if rv30 { height } else { 0 }
  let s = Rv34State::new_state(rv30, max_rpr, orig_w, orig_h, extradata)
  let dec : Rv34Decoder = { s, errors: init_errors }
  if width != 0 || height != 0 {
    if rv34_image_check_size(width, height) {
      s.set_dimensions(width, height)
    } else {
      dec.errors += 1
      s.set_dimensions(16, 16)
    }
  }
  dec
}

///|
/// Construct a decoder for RealVideo 3.0 (RV30) packets. `extradata` is the
/// RealMedia video header (at least 2 bytes; the resolution-change table
/// behind it is read when a slice signals an RPR change).
pub fn Rv34Decoder::new_rv30(
  width : Int32,
  height : Int32,
  extradata : Bytes,
) -> Rv34Decoder {
  rv34_make_decoder(true, width.to_int(), height.to_int(), extradata)
}

///|
/// Construct a decoder for RealVideo 4.0 (RV40) packets.
pub fn Rv34Decoder::new_rv40(
  width : Int32,
  height : Int32,
  extradata : Bytes,
) -> Rv34Decoder {
  rv34_make_decoder(false, width.to_int(), height.to_int(), extradata)
}

///|
/// Number of decode errors recorded so far.
pub fn Rv34Decoder::error_count(self : Rv34Decoder) -> Int {
  self.errors
}

///|
/// Decode one RealVideo packet (the 1+8*slice_count byte table header and
/// the slices produced by the RealMedia demuxer). Returns the pictures
/// completed by this packet (at most one, matching FFmpeg's one-frame-per-
/// packet output with its reference-frame delay).
pub fn Rv34Decoder::decode(
  self : Rv34Decoder,
  data : Bytes,
) -> Array[RvFrame] {
  let out : Array[RvFrame] = []
  let s = self.s
  if data.length() == 0 {
    match s.next_pic {
      Some(p) => {
        out.push(s.pack_frame(p))
        s.next_pic = None
      }
      None => ()
    }
    return out
  }
  let slice_count = data[0].to_int() + 1
  let hdr_end = 1 + 8 * slice_count
  if data.length() < hdr_end {
    self.errors += 1
    return out
  }
  let payload_size = data.length() - hdr_end
  let payload = rv_slice_bytes(data, hdr_end, payload_size)
  let offset0 = rv34_slice_offset(data, 0, slice_count, payload_size)
  if offset0 < 0 || offset0 > payload_size {
    self.errors += 1
    return out
  }
  let first_gb = RvBits::new(
    rv_slice_bytes(payload, offset0, payload_size - offset0),
  )
  let si_first = Rv34SliceInfo::new()
  if !s.parse_slice_header(first_gb, si_first) || si_first.start != 0 {
    self.errors += 1
    return out
  }
  let mut faulty_b = false
  if s.last_pic is None && si_first.type_ == 3 {
    faulty_b = true
  }
  if si_first.start == 0 {
    if s.width != si_first.width ||
      s.height != si_first.height ||
      s.mb_width == 0 ||
      s.mb_height == 0 {
      if !rv34_image_check_size(si_first.width, si_first.height) {
        self.errors += 1
        return out
      }
      s.set_dimensions(si_first.width, si_first.height)
    }
    if faulty_b {
      self.errors += 1
      return out
    }
    s.pict_type = if si_first.type_ != 0 { si_first.type_ } else { 1 }
    s.frame_start()
    s.cur_pts = si_first.pts
    if s.pict_type != 3 {
      s.last_pts = s.next_pts
      s.next_pts = s.cur_pts
    } else {
      let refdist = rv34_get_pts_diff(s.next_pts, s.last_pts)
      let dist0 = rv34_get_pts_diff(s.cur_pts, s.last_pts)
      let dist1 = rv34_get_pts_diff(s.next_pts, s.cur_pts)
      if refdist == 0 {
        s.mv_weight1 = 8192
        s.mv_weight2 = 8192
        s.weight1 = 8192
        s.weight2 = 8192
        s.scaled_weight = 0
      } else {
        s.mv_weight1 = (dist0 << 14) / refdist
        s.mv_weight2 = (dist1 << 14) / refdist
        if ((s.mv_weight1 | s.mv_weight2) & 511) != 0 {
          s.weight1 = s.mv_weight1
          s.weight2 = s.mv_weight2
          s.scaled_weight = 0
        } else {
          s.weight1 = s.mv_weight1 >> 9
          s.weight2 = s.mv_weight2 >> 9
          s.scaled_weight = 1
        }
      }
    }
    s.mb_x = 0
    s.mb_y = 0
  } else if s.cur_pic is None {
    self.errors += 1
    return out
  }
  let mut last = 0
  for i in 0..<slice_count {
    let offset = rv34_slice_offset(data, i, slice_count, payload_size)
    let offset1 = rv34_slice_offset(data, i + 1, slice_count, payload_size)
    if offset < 0 || offset > offset1 || offset1 > payload_size {
      break
    }
    let mut size = offset1 - offset
    s.si.end = s.mb_width * s.mb_height
    s.mb_num_left = s.mb_x + s.mb_y * s.mb_width - s.si.start
    if i + 1 < slice_count {
      let offset2 = rv34_slice_offset(data, i + 2, slice_count, payload_size)
      if offset2 < offset1 || offset2 > payload_size {
        break
      }
      let next_gb = RvBits::new(
        rv_slice_bytes(payload, offset1, payload_size - offset1),
      )
      let nsi = Rv34SliceInfo::new()
      if s.parse_slice_header(next_gb, nsi) {
        s.si.end = nsi.start
      } else {
        size = offset2 - offset
      }
    }
    let slice_len = if size < 0 { 0 } else { size }
    if offset + slice_len > payload_size {
      break
    }
    let slice = rv_slice_bytes(payload, offset, slice_len)
    last = s.decode_slice(s.si.end, slice)
    if last != 0 {
      break
    }
  }
  if s.cur_pic is Some(_) && last != 0 {
    if last < 0 {
      self.errors += 1
      return out
    }
    s.apply_loop_filter(s.mb_height - 1)
    match s.finish_frame() {
      Some(f) => out.push(f)
      None => ()
    }
  }
  out
}

///|
/// Flush the decoder: emit the delayed reference picture, if any, and
/// clear the picture references (like an empty packet followed by
/// `ff_mpeg_flush`).
pub fn Rv34Decoder::flush(self : Rv34Decoder) -> Array[RvFrame] {
  let out : Array[RvFrame] = []
  let s = self.s
  match s.next_pic {
    Some(p) => out.push(s.pack_frame(p))
    None => ()
  }
  s.cur_pic = None
  s.last_pic = None
  s.next_pic = None
  s.mb_x = 0
  s.mb_y = 0
  out
}

///|
/// Reset decoder state but keep the stream configuration and dimensions.
pub fn Rv34Decoder::reset(self : Rv34Decoder) -> Unit {
  let s = self.s
  s.cur_pic = None
  s.last_pic = None
  s.next_pic = None
  s.mb_x = 0
  s.mb_y = 0
  s.mb_num_left = 0
  s.mb_skip_run = 0
  s.first_slice_line = false
  s.resync_mb_x = 0
  s.resync_mb_y = 0
  s.pict_type = 1
  s.qscale = 0
  s.is16 = false
  s.cur_pts = 0
  s.last_pts = 0
  s.next_pts = 0
  s.weight1 = 8192
  s.weight2 = 8192
  s.mv_weight1 = 8192
  s.mv_weight2 = 8192
  s.scaled_weight = 0
  for i in 0..<16 {
    s.block[i] = 0
  }
  self.errors = 0
}
