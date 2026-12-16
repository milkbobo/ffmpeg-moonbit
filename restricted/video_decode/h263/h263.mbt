///|
/// MoonBit port of the H.263 and FLV1 (Sorenson Spark) video decoder of
/// FFmpeg 9.0.3: `libavcodec/ituh263dec.c`, `libavcodec/h263dec.c`,
/// `libavcodec/h263.c`, `libavcodec/h263data.c`, `libavcodec/flvdec.c`,
/// `libavcodec/h263dsp.c` and the H.263 paths of
/// `libavcodec/mpegvideo_dec.c`, `libavcodec/mpegvideo_motion.c` and
/// `libavcodec/mpegvideo_unquantize.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard,
/// Copyright (c) 2001 Juan J. Sierralta P. and
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license.
///
/// Ported on 2026-12-16. Scope: baseline H.263 (I/P, 8-bit 4:2:0, half-pel
/// MC, unrestricted MV, modified quant, loop filter), H.263 v1/v2 short and
/// long headers, and FLV1/Sorenson Spark. Not ported: advanced intra coding
/// (AIC), overlapped block motion compensation (OBMC/4MV), PB frames,
/// H.263+ B frames, data partitioning, slice-structured mode, reference
/// picture selection / independent segment decoding, and error concealment.
/// Streams using those modes are rejected instead of decoded incorrectly.

///|
/// One variable-length code table: the next `width` bits index a flat table
/// holding `(length << 16) | (symbol + 1)`, or 0 for an invalid prefix.
priv struct H263Vlc {
  width : Int
  lut : Array[Int]
}

///|
fn h263_vlc_build(
  codes : Array[Int],
  lens : Array[Int],
  count : Int,
) -> H263Vlc {
  let mut width = 0
  for i in 0..<count {
    if lens[i] > width {
      width = lens[i]
    }
  }
  let lut = Array::make(1 << width, 0)
  for i in 0..<count {
    let len = lens[i]
    if len <= 0 {
      continue
    }
    let base = codes[i] << (width - len)
    let entry = (len << 16) | (i + 1)
    for k in 0..<(1 << (width - len)) {
      lut[base + k] = entry
    }
  }
  { width, lut }
}

///|
fn h263_pairs_build(rows : Array[Int], count : Int) -> H263Vlc {
  let codes : Array[Int] = []
  let lens : Array[Int] = []
  for i in 0..<count {
    codes.push(rows[i * 2])
    lens.push(rows[i * 2 + 1])
  }
  h263_vlc_build(codes, lens, count)
}

///|
priv struct H263Bits {
  buf : Bytes
  mut pos : Int
  size : Int
}

///|
fn H263Bits::new(data : Bytes) -> H263Bits {
  { buf: data, pos: 0, size: data.length() * 8 }
}

///|
fn H263Bits::peek(self : H263Bits, n : Int) -> Int {
  if n == 0 {
    return 0
  }
  let p = self.pos >> 3
  let sh = self.pos & 7
  let mut v : UInt64 = 0
  for i in 0..<8 {
    let b = if p + i < self.buf.length() {
      self.buf[p + i].to_int()
    } else {
      0
    }
    v = (v << 8) | b.to_uint64()
  }
  ((v << sh) >> (64 - n)).to_int()
}

///|
fn H263Bits::skip(self : H263Bits, n : Int) -> Unit {
  self.pos = self.pos + n
}

///|
fn H263Bits::bit(self : H263Bits) -> Int {
  let v = self.peek(1)
  self.pos = self.pos + 1
  v
}

///|
fn H263Bits::bits(self : H263Bits, n : Int) -> Int {
  let v = self.peek(n)
  self.pos = self.pos + n
  v
}

///|
fn H263Bits::sbits(self : H263Bits, n : Int) -> Int {
  let v = self.bits(n)
  (v << (32 - n)) >> (32 - n)
}

///|
fn H263Bits::bits_left(self : H263Bits) -> Int {
  self.size - self.pos
}

///|
fn H263Bits::vlc(self : H263Bits, table : H263Vlc) -> Int {
  let idx = self.peek(table.width)
  let e = table.lut[idx]
  if e == 0 {
    return -1
  }
  let len = e >> 16
  let sym = (e & 0xFFFF) - 1
  self.pos = self.pos + len
  sym
}

///|
/// `skip_1stop_8data_bits`.
fn H263Bits::skip_1stop_8data(self : H263Bits) -> Bool {
  if self.bits_left() <= 0 {
    return false
  }
  while self.bit() == 1 {
    self.skip(8)
    if self.bits_left() <= 0 {
      return false
    }
  }
  true
}

///|
/// Run-length VLC table for H.263 TCOEF: `len == 0` marks an invalid code,
/// `flags & 1` marks the escape symbol. Last symbols carry the `192` marker
/// in `run` exactly as `ff_rl_init_vlc` encodes it.
priv struct H263Rl {
  width : Int
  len : Array[Int]
  run : Array[Int]
  level : Array[Int]
  flags : Array[Int]
}

///|
fn h263_rl_build() -> H263Rl {
  let mut width = 0
  for i in 0..<103 {
    let l = h263_inter_vlc[i * 2 + 1]
    if l > width {
      width = l
    }
  }
  let size = 1 << width
  let lens = Array::make(size, 0)
  let runs = Array::make(size, 0)
  let levels = Array::make(size, 0)
  let flags = Array::make(size, 0)
  for i in 0..<103 {
    let code = h263_inter_vlc[i * 2]
    let len = h263_inter_vlc[i * 2 + 1]
    if len == 0 {
      continue
    }
    let base = code << (width - len)
    let fill = 1 << (width - len)
    if i == 102 {
      for k in 0..<fill {
        lens[base + k] = len
        flags[base + k] = 1
      }
    } else {
      let actual = h263_inter_run[i] + 1
      let run = if i >= 58 { actual + 192 } else { actual }
      for k in 0..<fill {
        lens[base + k] = len
        runs[base + k] = run
        levels[base + k] = h263_inter_level[i]
      }
    }
  }
  { width, len: lens, run: runs, level: levels, flags }
}

///|
/// One decoded picture: visible yuv420p planes packed Y, Cb, Cr.
pub struct H263Frame {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
  /// 1 = I, 2 = P.
  pict_type : Int32
  keyframe : Bool
  /// FLV droppable P frame (picture type code 3/4).
  droppable : Bool
}

///|
priv struct H263State {
  mut width : Int
  mut height : Int
  mut mb_width : Int
  mut mb_height : Int
  mut gob_index : Int
  mut y_stride : Int
  mut c_stride : Int
  mut cur_y : Array[Int32]
  mut cur_u : Array[Int32]
  mut cur_v : Array[Int32]
  mut ref_y : Array[Int32]
  mut ref_u : Array[Int32]
  mut ref_v : Array[Int32]
  mut mv_x : Array[Int]
  mut mv_y : Array[Int]
  mut b8_stride : Int
  mut mb_skip : Array[Bool]
  mut mb_qscale : Array[Int]
  mut qscale : Int
  mut chroma_qscale : Int
  mut pict_type : Int
  mut flv_format : Int
  mut long_vectors : Bool
  mut umvplus : Bool
  mut no_rounding : Bool
  mut modified_quant : Bool
  mut loop_filter : Bool
  mut custom_pcf : Bool
  mut obmc : Bool
  mut h263_aic : Bool
  mut slice_structured : Bool
  mut alt_inter_vlc : Bool
  mut rps : Bool
  mut isd : Bool
  mut pb_frame : Int
  mut mb_x : Int
  mut mb_y : Int
  mut first_slice_line : Bool
  mut resync_mb_x : Int
  mut resync_mb_y : Int
  mut last_resync_pos : Int
}

///|
fn H263State::new() -> H263State {
  {
    width: 0,
    height: 0,
    mb_width: 0,
    mb_height: 0,
    gob_index: 1,
    y_stride: 0,
    c_stride: 0,
    cur_y: [],
    cur_u: [],
    cur_v: [],
    ref_y: [],
    ref_u: [],
    ref_v: [],
    mv_x: [],
    mv_y: [],
    b8_stride: 0,
    mb_skip: [],
    mb_qscale: [],
    qscale: 1,
    chroma_qscale: 1,
    pict_type: 2,
    flv_format: 0,
    long_vectors: false,
    umvplus: false,
    no_rounding: false,
    modified_quant: false,
    loop_filter: false,
    custom_pcf: false,
    obmc: false,
    h263_aic: false,
    slice_structured: false,
    alt_inter_vlc: false,
    rps: false,
    isd: false,
    pb_frame: 0,
    mb_x: 0,
    mb_y: 0,
    first_slice_line: true,
    resync_mb_x: 0,
    resync_mb_y: 0,
    last_resync_pos: 0,
  }
}

///|
fn H263State::reset(self : H263State) -> Unit {
  self.width = 0
  self.height = 0
  self.mb_width = 0
  self.mb_height = 0
  self.cur_y = []
  self.cur_u = []
  self.cur_v = []
  self.ref_y = []
  self.ref_u = []
  self.ref_v = []
  self.mv_x = []
  self.mv_y = []
  self.mb_skip = []
  self.mb_qscale = []
  self.qscale = 1
  self.chroma_qscale = 1
  self.pict_type = 2
  self.pb_frame = 0
  self.mb_x = 0
  self.mb_y = 0
  self.first_slice_line = true
}

///|
fn H263State::set_dimensions(
  self : H263State,
  width : Int,
  height : Int,
) -> Unit {
  if self.width == width && self.height == height && self.ref_y.length() > 0 {
    return
  }
  self.width = width
  self.height = height
  self.mb_width = (width + 15) / 16
  self.mb_height = (height + 15) / 16
  self.gob_index = if height <= 400 {
    1
  } else if height <= 800 {
    2
  } else {
    4
  }
  self.y_stride = self.mb_width * 16
  self.c_stride = self.mb_width * 8
  self.b8_stride = self.mb_width * 2 + 1
  let y_len = self.y_stride * self.mb_height * 16
  let c_len = self.c_stride * self.mb_height * 8
  self.ref_y = Array::make(y_len, 16)
  self.ref_u = Array::make(c_len, 128)
  self.ref_v = Array::make(c_len, 128)
  let mv_len = self.b8_stride * (self.mb_height * 2 + 1) + 16
  self.mv_x = Array::make(mv_len, 0)
  self.mv_y = Array::make(mv_len, 0)
  let mb_num = self.mb_width * self.mb_height
  self.mb_skip = Array::make(mb_num, false)
  self.mb_qscale = Array::make(mb_num, 0)
}

///|
fn H263State::start_frame(self : H263State) -> Unit {
  let y_len = self.y_stride * self.mb_height * 16
  let c_len = self.c_stride * self.mb_height * 8
  self.cur_y = Array::make(y_len, 0)
  self.cur_u = Array::make(c_len, 0)
  self.cur_v = Array::make(c_len, 0)
  for i in 0..<self.mv_x.length() {
    self.mv_x[i] = 0
    self.mv_y[i] = 0
  }
  for i in 0..<self.mb_skip.length() {
    self.mb_skip[i] = false
    self.mb_qscale[i] = 0
  }
}

///|
fn H263State::set_qscale(self : H263State, qscale : Int) -> Unit {
  let mut q = qscale
  if q < 1 {
    q = 1
  } else if q > 31 {
    q = 31
  }
  self.qscale = q
  self.chroma_qscale = if self.modified_quant {
    h263_chroma_qscale_table[q]
  } else {
    q
  }
}

///|
/// H.263 / FLV1 video decoder session.
pub struct H263Decoder {
  priv s : H263State
  priv mut errors : Int
  priv mut is_flv : Bool
  priv v_intra_mcbpc : H263Vlc
  priv v_inter_mcbpc : H263Vlc
  priv v_cbpy : H263Vlc
  priv v_mv : H263Vlc
  priv rl : H263Rl
}

///|
pub fn H263Decoder::new() -> H263Decoder {
  {
    s: H263State::new(),
    errors: 0,
    is_flv: false,
    v_intra_mcbpc: h263_vlc_build(
      h263_intra_mcbpc_code,
      h263_intra_mcbpc_bits,
      9,
    ),
    v_inter_mcbpc: h263_vlc_build(
      h263_inter_mcbpc_code,
      h263_inter_mcbpc_bits,
      28,
    ),
    v_cbpy: h263_pairs_build(h263_cbpy_tab, 16),
    v_mv: h263_pairs_build(h263_mv_tab, 33),
    rl: h263_rl_build(),
  }
}

///|
/// Construct a decoder for FLV1 / Sorenson Spark packets.
pub fn H263Decoder::new_flv1() -> H263Decoder {
  let d = H263Decoder::new()
  d.is_flv = true
  d
}

///|
pub fn H263Decoder::error_count(self : H263Decoder) -> Int {
  self.errors
}

///|
pub fn H263Decoder::reset(self : H263Decoder) -> Unit {
  self.s.reset()
  self.errors = 0
}

///|
pub fn H263Decoder::flush(self : H263Decoder) -> Array[H263Frame] {
  ignore(self)
  []
}

///|
fn h263_clip_int(a : Int, lo : Int, hi : Int) -> Int {
  if a < lo {
    lo
  } else if a > hi {
    hi
  } else {
    a
  }
}

///|
fn h263_mid_pred(a : Int, b : Int, c : Int) -> Int {
  if a > b {
    if b > c {
      b
    } else if a > c {
      c
    } else {
      a
    }
  } else if a > c {
    a
  } else if b > c {
    c
  } else {
    b
  }
}

///|
fn H263Decoder::decode_motion(
  self : H263Decoder,
  gb : H263Bits,
  pred : Int,
  f_code : Int,
) -> Int {
  let code = gb.vlc(self.v_mv)
  if code == 0 {
    return pred
  }
  if code < 0 {
    return 0xffff
  }
  let sign = gb.bit()
  let shift = f_code - 1
  let mut val = code
  if shift != 0 {
    val = (val - 1) << shift
    val = val | gb.bits(shift)
    val += 1
  }
  if sign != 0 {
    val = -val
  }
  val += pred
  if !self.s.long_vectors {
    let n = 5 + f_code
    val = (val << (32 - n)) >> (32 - n)
  } else {
    if pred < -31 && val < -63 {
      val += 64
    }
    if pred > 32 && val > 63 {
      val -= 64
    }
  }
  val
}

///|
fn H263Decoder::decode_umotion(
  self : H263Decoder,
  gb : H263Bits,
  pred : Int,
) -> Int {
  ignore(self)
  if gb.bit() == 1 {
    return pred
  }
  let mut code = 2 + gb.bit()
  while gb.bit() == 1 {
    code = code << 1
    code += gb.bit()
    if code >= 32768 {
      return 0xffff
    }
  }
  let sign = code & 1
  code = code >> 1
  if sign != 0 {
    pred - code
  } else {
    pred + code
  }
}

///|
fn H263Decoder::decode_dquant(self : H263Decoder, gb : H263Bits) -> Unit {
  let s = self.s
  let mut qscale = s.qscale
  if s.modified_quant {
    if gb.bit() == 1 {
      let row = gb.bit()
      qscale = h263_modified_quant_tab[row * 32 + s.qscale]
    } else {
      qscale = gb.bits(5)
    }
  } else {
    qscale = s.qscale + h263_quant_tab[gb.bits(2)]
  }
  s.set_qscale(qscale)
}

///|
fn H263Decoder::decode_block(
  self : H263Decoder,
  gb : H263Bits,
  blk : Array[Int32],
  n : Int,
  coded : Bool,
  intra : Bool,
) -> Bool {
  ignore(n)
  let mut i = 0
  if intra {
    let level = gb.bits(8)
    let dc = if level == 255 { 128 } else { level }
    blk[0] = dc
    i = 1
  } else {
    i = 0
  }
  if !coded {
    return true
  }
  i -= 1
  let rl = self.rl
  while true {
    let idx = gb.peek(rl.width)
    let len = rl.len[idx]
    if len == 0 {
      return false
    }
    let flags = rl.flags[idx]
    gb.skip(len)
    let mut run = 0
    let mut level = 0
    if (flags & 1) != 0 {
      if self.s.flv_format != 0 {
        let is11 = gb.bit()
        run = gb.bits(7) + 1
        if is11 != 0 {
          level = gb.sbits(11)
        } else {
          level = gb.sbits(7)
        }
      } else {
        run = gb.bits(7) + 1
        let u8 = gb.bits(8)
        let s8 = if u8 >= 128 { u8 - 256 } else { u8 }
        if s8 == -128 {
          let low = gb.bits(5)
          let high = gb.sbits(6)
          level = low + high * 32
        } else {
          level = s8
        }
      }
    } else {
      run = rl.run[idx]
      level = rl.level[idx]
      if gb.bit() == 1 {
        level = -level
      }
    }
    i += run
    if i >= 64 {
      let ni = i - run + ((run - 1) & 63) + 1
      if ni < 64 {
        blk[h263_zigzag[ni]] = level
        break
      }
      return false
    }
    blk[h263_zigzag[i]] = level
  }
  true
}

///|
fn H263Decoder::pred_motion0(self : H263Decoder) -> (Int, Int) {
  let s = self.s
  let wrap = s.b8_stride
  let grid = wrap * (s.mb_y * 2) + s.mb_x * 2
  let idx = 4 + grid
  let mvx = s.mv_x
  let mvy = s.mv_y
  if s.first_slice_line {
    if s.mb_x == s.resync_mb_x {
      (0, 0)
    } else {
      (mvx[idx - 1], mvy[idx - 1])
    }
  } else {
    let a = idx - 1
    let b = idx - wrap
    let c = idx + 2 - wrap
    (
      h263_mid_pred(mvx[a], mvx[b], mvx[c]),
      h263_mid_pred(mvy[a], mvy[b], mvy[c]),
    )
  }
}

///|
fn H263Decoder::store_mv16(
  self : H263Decoder,
  mb_x : Int,
  mb_y : Int,
  mx : Int,
  my : Int,
) -> Unit {
  let s = self.s
  let wrap = s.b8_stride
  let grid = wrap * (mb_y * 2) + mb_x * 2
  let i0 = 4 + grid
  for idx in [i0, i0 + 1, i0 + wrap, i0 + wrap + 1] {
    s.mv_x[idx] = mx
    s.mv_y[idx] = my
  }
}

///|
fn h263_unquant_intra(blk : Array[Int32], qscale : Int) -> Unit {
  let qmul = qscale << 1
  let qadd = (qscale - 1) | 1
  blk[0] = blk[0] * 8
  for i in 1..<64 {
    let level = blk[i].to_int()
    if level != 0 {
      blk[i] = if level < 0 {
        level * qmul - qadd
      } else {
        level * qmul + qadd
      }
    }
  }
}

///|
fn h263_unquant_inter(blk : Array[Int32], qscale : Int) -> Unit {
  let qmul = qscale << 1
  let qadd = (qscale - 1) | 1
  for i in 0..<64 {
    let level = blk[i].to_int()
    if level != 0 {
      blk[i] = if level < 0 {
        level * qmul - qadd
      } else {
        level * qmul + qadd
      }
    }
  }
}

///|
fn h263_idct_put_at(
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  @shared.ff_simple_idct_put_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = tmp[r * 8 + x]
    }
  }
}

///|
fn h263_idct_add_at(
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  for r in 0..<8 {
    for x in 0..<8 {
      tmp[r * 8 + x] = plane[off + r * stride + x]
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = tmp[r * 8 + x]
    }
  }
}

///|
fn h263_get_clamped(
  src : Array[Int32],
  stride : Int,
  w : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Int {
  let cx = h263_clip_int(x, 0, w - 1)
  let cy = h263_clip_int(y, 0, h - 1)
  src[cy * stride + cx].to_int()
}

///|
fn h263_mc_put(
  src : Array[Int32],
  src_stride : Int,
  src_w : Int,
  src_h : Int,
  dst : Array[Int32],
  dst_stride : Int,
  dx : Int,
  dy : Int,
  sx : Int,
  sy : Int,
  w : Int,
  h : Int,
  dxy : Int,
  no_rounding : Bool,
) -> Unit {
  let rnd_half = if no_rounding { 0 } else { 1 }
  let rnd_diag = if no_rounding { 1 } else { 2 }
  for r in 0..<h {
    for c in 0..<w {
      let x0 = sx + c
      let y0 = sy + r
      let v = match dxy {
        0 => h263_get_clamped(src, src_stride, src_w, src_h, x0, y0)
        1 =>
          (
            h263_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            h263_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0) +
            rnd_half
          ) >>
          1
        2 =>
          (
            h263_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            h263_get_clamped(src, src_stride, src_w, src_h, x0, y0 + 1) +
            rnd_half
          ) >>
          1
        _ =>
          (
            h263_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            h263_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0) +
            h263_get_clamped(src, src_stride, src_w, src_h, x0, y0 + 1) +
            h263_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0 + 1) +
            rnd_diag
          ) >>
          2
      }
      dst[(dy + r) * dst_stride + dx + c] = v
    }
  }
}

///|
fn H263Decoder::mc_mb(
  self : H263Decoder,
  mb_x : Int,
  mb_y : Int,
  mv_x : Int,
  mv_y : Int,
) -> Unit {
  let s = self.s
  let src_x = mb_x * 16 + (mv_x >> 1)
  let src_y = mb_y * 16 + (mv_y >> 1)
  let dxy = ((mv_y & 1) << 1) | (mv_x & 1)
  let uvsrc_x = src_x >> 1
  let uvsrc_y = src_y >> 1
  let uvdxy = dxy | (mv_y & 2) | ((mv_x & 2) >> 1)
  h263_mc_put(
    s.ref_y, s.y_stride, s.y_stride, s.mb_height * 16, s.cur_y, s.y_stride,
    mb_x * 16, mb_y * 16, src_x, src_y, 16, 16, dxy, s.no_rounding,
  )
  h263_mc_put(
    s.ref_u, s.c_stride, s.c_stride, s.mb_height * 8, s.cur_u, s.c_stride,
    mb_x * 8, mb_y * 8, uvsrc_x, uvsrc_y, 8, 8, uvdxy, s.no_rounding,
  )
  h263_mc_put(
    s.ref_v, s.c_stride, s.c_stride, s.mb_height * 8, s.cur_v, s.c_stride,
    mb_x * 8, mb_y * 8, uvsrc_x, uvsrc_y, 8, 8, uvdxy, s.no_rounding,
  )
}

///|
fn h263_h_loop_filter(
  src : Array[Int32],
  base : Int,
  stride : Int,
  qscale : Int,
) -> Unit {
  let strength = h263_loop_filter_strength[qscale]
  for y in 0..<8 {
    let off = base + y * stride
    let p0 = src[off - 2].to_int()
    let mut p1 = src[off - 1].to_int()
    let mut p2 = src[off].to_int()
    let p3 = src[off + 1].to_int()
    let d = (p0 - p3 + 4 * (p2 - p1)) / 8
    let d1 = if d < -2 * strength {
      0
    } else if d < -strength {
      -2 * strength - d
    } else if d < strength {
      d
    } else if d < 2 * strength {
      2 * strength - d
    } else {
      0
    }
    p1 += d1
    p2 -= d1
    if (p1 & 256) != 0 {
      p1 = if p1 < 0 { 0 } else { 255 }
    }
    if (p2 & 256) != 0 {
      p2 = if p2 < 0 { 0 } else { 255 }
    }
    src[off - 1] = p1
    src[off] = p2
    let ad1 = (if d1 < 0 { -d1 } else { d1 }) >> 1
    let d2 = h263_clip_int((p0 - p3) / 4, -ad1, ad1)
    src[off - 2] = p0 - d2
    src[off + 1] = p3 + d2
  }
}

///|
fn h263_v_loop_filter(
  src : Array[Int32],
  base : Int,
  stride : Int,
  qscale : Int,
) -> Unit {
  let strength = h263_loop_filter_strength[qscale]
  for x in 0..<8 {
    let off = base + x
    let p0 = src[off - 2 * stride].to_int()
    let mut p1 = src[off - stride].to_int()
    let mut p2 = src[off].to_int()
    let p3 = src[off + stride].to_int()
    let d = (p0 - p3 + 4 * (p2 - p1)) / 8
    let d1 = if d < -2 * strength {
      0
    } else if d < -strength {
      -2 * strength - d
    } else if d < strength {
      d
    } else if d < 2 * strength {
      2 * strength - d
    } else {
      0
    }
    p1 += d1
    p2 -= d1
    if (p1 & 256) != 0 {
      p1 = if p1 < 0 { 0 } else { 255 }
    }
    if (p2 & 256) != 0 {
      p2 = if p2 < 0 { 0 } else { 255 }
    }
    src[off - stride] = p1
    src[off] = p2
    let ad1 = (if d1 < 0 { -d1 } else { d1 }) >> 1
    let d2 = h263_clip_int((p0 - p3) / 4, -ad1, ad1)
    src[off - 2 * stride] = p0 - d2
    src[off + stride] = p3 + d2
  }
}

///|
fn H263Decoder::loop_filter_mb(
  self : H263Decoder,
  mb_x : Int,
  mb_y : Int,
) -> Unit {
  let s = self.s
  let stride = s.y_stride
  let uvstride = s.c_stride
  let dest_y = mb_y * 16 * stride + mb_x * 16
  let dest_cb = mb_y * 8 * uvstride + mb_x * 8
  let dest_cr = mb_y * 8 * uvstride + mb_x * 8
  let mb_stride = s.mb_width
  let xy = mb_y * mb_stride + mb_x
  let skip = s.mb_skip
  let qtab = s.mb_qscale
  let qp_c = if !skip[xy] {
    let q = s.qscale
    h263_v_loop_filter(s.cur_y, dest_y + 8 * stride, stride, q)
    h263_v_loop_filter(s.cur_y, dest_y + 8 * stride + 8, stride, q)
    q
  } else {
    0
  }
  if mb_y > 0 {
    let qp_tt = if skip[xy - mb_stride] { 0 } else { qtab[xy - mb_stride] }
    let qp_tc = if qp_c != 0 { qp_c } else { qp_tt }
    if qp_tc != 0 {
      let chroma_qp = h263_chroma_qscale_table[qp_tc]
      h263_v_loop_filter(s.cur_y, dest_y, stride, qp_tc)
      h263_v_loop_filter(s.cur_y, dest_y + 8, stride, qp_tc)
      h263_v_loop_filter(s.cur_u, dest_cb, uvstride, chroma_qp)
      h263_v_loop_filter(s.cur_v, dest_cr, uvstride, chroma_qp)
    }
    if qp_tt != 0 {
      h263_h_loop_filter(s.cur_y, dest_y - 8 * stride + 8, stride, qp_tt)
    }
    if mb_x > 0 {
      let qp_dt = if qp_tt != 0 || skip[xy - 1 - mb_stride] {
        qp_tt
      } else {
        qtab[xy - 1 - mb_stride]
      }
      if qp_dt != 0 {
        let chroma_qp = h263_chroma_qscale_table[qp_dt]
        h263_h_loop_filter(s.cur_y, dest_y - 8 * stride, stride, qp_dt)
        h263_h_loop_filter(s.cur_u, dest_cb - 8 * uvstride, uvstride, chroma_qp)
        h263_h_loop_filter(s.cur_v, dest_cr - 8 * uvstride, uvstride, chroma_qp)
      }
    }
  }
  if qp_c != 0 {
    h263_h_loop_filter(s.cur_y, dest_y + 8, stride, qp_c)
    if mb_y + 1 == s.mb_height {
      h263_h_loop_filter(s.cur_y, dest_y + 8 * stride + 8, stride, qp_c)
    }
  }
  if mb_x > 0 {
    let qp_lc = if qp_c != 0 || skip[xy - 1] {
      qp_c
    } else {
      qtab[xy - 1]
    }
    if qp_lc != 0 {
      h263_h_loop_filter(s.cur_y, dest_y, stride, qp_lc)
      if mb_y + 1 == s.mb_height {
        let chroma_qp = h263_chroma_qscale_table[qp_lc]
        h263_h_loop_filter(s.cur_y, dest_y + 8 * stride, stride, qp_lc)
        h263_h_loop_filter(s.cur_u, dest_cb, uvstride, chroma_qp)
        h263_h_loop_filter(s.cur_v, dest_cr, uvstride, chroma_qp)
      }
    }
  }
}

///|
fn H263Decoder::reconstruct_intra(
  self : H263Decoder,
  mb_x : Int,
  mb_y : Int,
  blocks : Array[Array[Int32]],
) -> Unit {
  let s = self.s
  let y_stride = s.y_stride
  let c_stride = s.c_stride
  let yoff = mb_y * 16 * y_stride + mb_x * 16
  let coff = mb_y * 8 * c_stride + mb_x * 8
  for i in 0..<4 {
    h263_unquant_intra(blocks[i], s.qscale)
  }
  h263_unquant_intra(blocks[4], s.chroma_qscale)
  h263_unquant_intra(blocks[5], s.chroma_qscale)
  h263_idct_put_at(s.cur_y, yoff, y_stride, blocks[0])
  h263_idct_put_at(s.cur_y, yoff + 8, y_stride, blocks[1])
  h263_idct_put_at(s.cur_y, yoff + 8 * y_stride, y_stride, blocks[2])
  h263_idct_put_at(s.cur_y, yoff + 8 * y_stride + 8, y_stride, blocks[3])
  h263_idct_put_at(s.cur_u, coff, c_stride, blocks[4])
  h263_idct_put_at(s.cur_v, coff, c_stride, blocks[5])
}

///|
fn H263Decoder::reconstruct_inter(
  self : H263Decoder,
  mb_x : Int,
  mb_y : Int,
  mv_x : Int,
  mv_y : Int,
  blocks : Array[Array[Int32]],
  coded : Array[Bool],
  skip : Bool,
) -> Unit {
  let s = self.s
  let y_stride = s.y_stride
  let c_stride = s.c_stride
  let yoff = mb_y * 16 * y_stride + mb_x * 16
  let coff = mb_y * 8 * c_stride + mb_x * 8
  self.mc_mb(
    mb_x, mb_y, if skip { 0 } else { mv_x }, if skip { 0 } else { mv_y },
  )
  if !skip {
    for i in 0..<4 {
      if coded[i] {
        h263_unquant_inter(blocks[i], s.qscale)
        let off = if i == 0 {
          yoff
        } else if i == 1 {
          yoff + 8
        } else if i == 2 {
          yoff + 8 * y_stride
        } else {
          yoff + 8 * y_stride + 8
        }
        h263_idct_add_at(s.cur_y, off, y_stride, blocks[i])
      }
    }
    if coded[4] {
      h263_unquant_inter(blocks[4], s.chroma_qscale)
      h263_idct_add_at(s.cur_u, coff, c_stride, blocks[4])
    }
    if coded[5] {
      h263_unquant_inter(blocks[5], s.chroma_qscale)
      h263_idct_add_at(s.cur_v, coff, c_stride, blocks[5])
    }
  }
}

///|
fn H263Decoder::decode_mb(self : H263Decoder, gb : H263Bits) -> Int {
  let s = self.s
  let mb_x = s.mb_x
  let mb_y = s.mb_y
  let xy = mb_y * s.mb_width + mb_x
  let blocks : Array[Array[Int32]] = Array::makei(
    6,
    fn(_i : Int) -> Array[Int32] { Array::make(64, 0) },
  )
  let coded : Array[Bool] = [false, false, false, false, false, false]
  let mut mb_intra = false
  let mut skip_mb = false
  let mut mv_x = 0
  let mut mv_y = 0
  let mut cbp = 0
  let mut dquant = false
  let mut cbpc = 0
  if s.pict_type == 2 {
    while true {
      if gb.bit() == 1 {
        skip_mb = true
        break
      }
      cbpc = gb.vlc(self.v_inter_mcbpc)
      if cbpc < 0 {
        return -1
      }
      if cbpc == 20 {
        continue
      }
      break
    }
    if !skip_mb {
      dquant = (cbpc & 8) != 0
      mb_intra = (cbpc & 4) != 0
      if !mb_intra {
        let cbpy = gb.vlc(self.v_cbpy)
        if cbpy < 0 {
          return -1
        }
        let cbp_val = cbpy ^ 0xF
        cbp = (cbpc & 3) | (cbp_val << 2)
        if dquant {
          self.decode_dquant(gb)
        }
        if (cbpc & 16) != 0 {
          return -1
        }
        let (px, py) = self.pred_motion0()
        mv_x = if s.umvplus {
          self.decode_umotion(gb, px)
        } else {
          self.decode_motion(gb, px, 1)
        }
        if mv_x >= 0xffff {
          return -1
        }
        mv_y = if s.umvplus {
          self.decode_umotion(gb, py)
        } else {
          self.decode_motion(gb, py, 1)
        }
        if mv_y >= 0xffff {
          return -1
        }
        if s.umvplus && mv_x - px == 1 && mv_y - py == 1 {
          gb.skip(1)
        }
      }
    }
  }
  if s.pict_type == 1 || (s.pict_type == 2 && mb_intra) {
    mb_intra = true
    if s.pict_type == 1 {
      while true {
        cbpc = gb.vlc(self.v_intra_mcbpc)
        if cbpc < 0 {
          return -1
        }
        if cbpc != 8 {
          break
        }
      }
      dquant = (cbpc & 4) != 0
    }
    let cbpy = gb.vlc(self.v_cbpy)
    if cbpy < 0 {
      return -1
    }
    cbp = (cbpc & 3) | (cbpy << 2)
    if dquant {
      self.decode_dquant(gb)
    }
  }
  let mut cbp_shift = cbp
  for i in 0..<6 {
    let bit = (cbp_shift & 32) != 0
    coded[i] = bit
    if !self.decode_block(gb, blocks[i], i, bit, mb_intra) {
      return -1
    }
    cbp_shift = cbp_shift << 1
  }
  if mb_intra {
    self.reconstruct_intra(mb_x, mb_y, blocks)
    self.store_mv16(mb_x, mb_y, 0, 0)
  } else {
    let mov_x = if skip_mb { 0 } else { mv_x }
    let mov_y = if skip_mb { 0 } else { mv_y }
    self.reconstruct_inter(mb_x, mb_y, mov_x, mov_y, blocks, coded, skip_mb)
    self.store_mv16(mb_x, mb_y, mov_x, mov_y)
  }
  s.mb_skip[xy] = skip_mb
  s.mb_qscale[xy] = s.qscale
  if s.loop_filter {
    self.loop_filter_mb(mb_x, mb_y)
  }
  if gb.bits_left() < 0 {
    return -1
  }
  if gb.peek(16) == 0 {
    return -2
  }
  0
}

///|
fn H263Decoder::decode_gob_header(
  self : H263Decoder,
  gb : H263Bits,
) -> Bool {
  let s = self.s
  if gb.peek(16) != 0 {
    return false
  }
  gb.skip(16)
  let mut left = gb.bits_left()
  if left > 32 {
    left = 32
  }
  let mut found = false
  while left > 13 {
    if gb.bit() == 1 {
      found = true
      break
    }
    left -= 1
  }
  if !found {
    return false
  }
  let gob_number = gb.bits(5)
  gb.skip(2)
  let qscale = gb.bits(5)
  if qscale == 0 {
    return false
  }
  let mby = s.gob_index * gob_number
  if mby >= s.mb_height {
    return false
  }
  s.mb_x = 0
  s.mb_y = mby
  s.set_qscale(qscale)
  true
}

///|
fn H263Decoder::resync(self : H263Decoder, gb : H263Bits) -> Bool {
  if gb.peek(16) == 0 {
    let save = gb.pos
    if self.decode_gob_header(gb) {
      return true
    }
    gb.pos = save
  }
  gb.pos = self.s.last_resync_pos
  gb.pos = (gb.pos + 7) / 8 * 8
  let mut left = gb.bits_left()
  while left > 27 {
    if gb.peek(16) == 0 {
      let save = gb.pos
      if self.decode_gob_header(gb) {
        return true
      }
      gb.pos = save
    }
    gb.pos += 8
    left -= 8
  }
  false
}

///|
fn H263Decoder::parse_h263_header(
  self : H263Decoder,
  gb : H263Bits,
) -> Bool {
  let s = self.s
  let mut startcode = gb.bits(14)
  let mut i = gb.bits_left()
  while i > 24 {
    startcode = ((startcode << 8) | gb.bits(8)) & 0x3FFFFF
    if startcode == 0x20 {
      break
    }
    i -= 8
  }
  if startcode != 0x20 {
    return false
  }
  ignore(gb.bits(8))
  if gb.bit() != 1 {
    return false
  }
  if gb.bit() != 0 {
    return false
  }
  gb.skip(3)
  let mut format = gb.bits(3)
  let h263_plus = format == 7 || format == 6
  let mut width = s.width
  let mut height = s.height
  if !h263_plus {
    s.custom_pcf = false
    s.umvplus = false
    s.obmc = false
    s.h263_aic = false
    s.loop_filter = false
    s.slice_structured = false
    s.alt_inter_vlc = false
    s.modified_quant = false
    s.rps = false
    s.isd = false
    s.pb_frame = 0
    if format == 0 || format > 5 {
      return false
    }
    width = h263_formats[format * 2]
    height = h263_formats[format * 2 + 1]
    if width == 0 || height == 0 {
      return false
    }
    s.pict_type = 1 + gb.bit()
    s.long_vectors = gb.bit() != 0
    if gb.bit() != 0 {
      return false
    }
    s.obmc = gb.bit() != 0
    s.pb_frame = gb.bit()
    s.set_qscale(gb.bits(5))
    gb.skip(1)
    s.no_rounding = false
  } else {
    let ufep = gb.bits(3)
    if ufep == 1 {
      format = gb.bits(3)
      s.custom_pcf = gb.bit() != 0
      s.umvplus = gb.bit() != 0
      if gb.bit() != 0 {
        return false
      }
      s.obmc = gb.bit() != 0
      s.h263_aic = gb.bit() != 0
      s.loop_filter = gb.bit() != 0
      s.slice_structured = gb.bit() != 0
      s.rps = gb.bit() != 0
      s.isd = gb.bit() != 0
      s.alt_inter_vlc = gb.bit() != 0
      s.modified_quant = gb.bit() != 0
      gb.skip(1)
      gb.skip(3)
    } else if ufep != 0 {
      return false
    }
    let ptype = gb.bits(3)
    match ptype {
      0 => s.pict_type = 1
      1 => s.pict_type = 2
      2 => {
        s.pict_type = 2
        s.pb_frame = 3
      }
      3 => s.pict_type = 3
      7 => s.pict_type = 1
      _ => return false
    }
    gb.skip(2)
    s.no_rounding = gb.bit() != 0
    gb.skip(4)
    if ufep == 1 {
      if format == 6 {
        let aspect = gb.bits(4)
        width = (gb.bits(9) + 1) * 4
        gb.skip(1)
        height = gb.bits(9) * 4
        if aspect == 15 {
          gb.skip(16)
        }
      } else if format >= 1 && format <= 5 {
        width = h263_formats[format * 2]
        height = h263_formats[format * 2 + 1]
      } else {
        return false
      }
      if width == 0 || height == 0 {
        return false
      }
    }
    if s.custom_pcf {
      gb.skip(8)
    }
    if s.custom_pcf {
      gb.skip(2)
    }
    if ufep == 1 {
      if s.umvplus {
        if gb.bit() == 0 {
          gb.skip(1)
        }
      }
      if s.slice_structured {
        gb.skip(2)
      }
      if s.pict_type == 3 {
        gb.skip(4)
        gb.skip(4)
      }
    }
    s.set_qscale(gb.bits(5))
  }
  if s.pb_frame != 0 {
    gb.skip(3)
    if s.custom_pcf {
      gb.skip(2)
    }
    gb.skip(2)
  }
  if !gb.skip_1stop_8data() {
    return false
  }
  if s.slice_structured {
    if gb.bit() != 1 {
      return false
    }
  }
  if s.pict_type == 3 || s.obmc || s.h263_aic || s.pb_frame != 0 ||
    s.slice_structured || s.rps || s.isd || s.alt_inter_vlc {
    return false
  }
  s.set_dimensions(width, height)
  true
}

///|
fn H263Decoder::parse_flv_header(
  self : H263Decoder,
  gb : H263Bits,
) -> Int {
  let s = self.s
  if gb.bits(17) != 1 {
    return -1
  }
  let format = gb.bits(5)
  if format != 0 && format != 1 {
    return -1
  }
  s.flv_format = format
  ignore(gb.bits(8))
  let fmt = gb.bits(3)
  let width = match fmt {
    0 => gb.bits(8)
    1 => gb.bits(16)
    2 => 352
    3 => 176
    4 => 128
    5 => 320
    6 => 160
    _ => 0
  }
  let height = match fmt {
    0 => gb.bits(8)
    1 => gb.bits(16)
    2 => 288
    3 => 144
    4 => 96
    5 => 240
    6 => 120
    _ => 0
  }
  if width <= 0 || height <= 0 {
    return -1
  }
  s.long_vectors = false
  s.umvplus = false
  s.no_rounding = false
  s.modified_quant = false
  s.loop_filter = false
  s.custom_pcf = false
  s.obmc = false
  s.h263_aic = false
  s.slice_structured = false
  s.alt_inter_vlc = false
  s.rps = false
  s.isd = false
  s.pb_frame = 0
  let mut ptype = 1 + gb.bits(2)
  let droppable = ptype > 2
  if droppable {
    ptype = 2
  }
  s.pict_type = ptype
  gb.skip(1)
  s.set_qscale(gb.bits(5))
  if !gb.skip_1stop_8data() {
    return -1
  }
  s.set_dimensions(width, height)
  if droppable { 1 } else { 0 }
}

///|
pub fn H263Decoder::decode(
  self : H263Decoder,
  data : Bytes,
) -> Array[H263Frame] {
  let out : Array[H263Frame] = []
  if data.length() == 0 {
    return out
  }
  let gb = H263Bits::new(data)
  let mut droppable = false
  if self.is_flv {
    let r = self.parse_flv_header(gb)
    if r < 0 {
      self.errors = self.errors + 1
      return out
    }
    droppable = r == 1
  } else {
    gb.pos = (gb.pos + 7) / 8 * 8
    if !self.parse_h263_header(gb) {
      self.errors = self.errors + 1
      return out
    }
  }
  let s = self.s
  s.start_frame()
  s.mb_x = 0
  s.mb_y = 0
  s.first_slice_line = true
  s.resync_mb_x = 0
  s.resync_mb_y = 0
  s.last_resync_pos = gb.pos
  let mut loops = 0
  let limit = s.mb_width * s.mb_height * 8 + 1024
  while s.mb_y < s.mb_height && loops < limit {
    loops += 1
    if s.mb_x == s.resync_mb_x && s.mb_y == s.resync_mb_y + 1 {
      s.first_slice_line = false
    }
    let ret = self.decode_mb(gb)
    if ret < 0 {
      if ret == -2 {
        s.mb_x += 1
        if s.mb_x >= s.mb_width {
          s.mb_x = 0
          s.mb_y += 1
        }
        if s.mb_y >= s.mb_height {
          break
        }
      }
      if !self.resync(gb) {
        break
      }
      s.last_resync_pos = gb.pos
      s.first_slice_line = true
      s.resync_mb_x = s.mb_x
      s.resync_mb_y = s.mb_y
      continue
    }
    s.mb_x += 1
    if s.mb_x >= s.mb_width {
      s.mb_x = 0
      s.mb_y += 1
    }
  }
  if loops >= limit {
    self.errors = self.errors + 1
  }
  let w = s.width
  let h = s.height
  let cw = w / 2
  let ch = h / 2
  let out_bytes = Array::make(w * h + 2 * cw * ch, b'\x00')
  for y in 0..<h {
    for x in 0..<w {
      out_bytes[y * w + x] = s.cur_y[y * s.y_stride + x].to_byte()
    }
  }
  let coff = w * h
  for y in 0..<ch {
    for x in 0..<cw {
      out_bytes[coff + y * cw + x] = s.cur_u[y * s.c_stride + x].to_byte()
      out_bytes[coff + cw * ch + y * cw + x] = s.cur_v[y * s.c_stride +
      x].to_byte()
    }
  }
  out.push({
    width: w,
    height: h,
    pix_fmt: "yuv420p",
    data: Bytes::from_array(out_bytes),
    pict_type: s.pict_type,
    keyframe: s.pict_type == 1,
    droppable,
  })
  s.ref_y = s.cur_y
  s.ref_u = s.cur_u
  s.ref_v = s.cur_v
  out
}
