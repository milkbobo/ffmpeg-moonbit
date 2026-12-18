///|
/// MoonBit port of the H.261 video decoder of FFmpeg 9.0.3:
/// `libavcodec/h261dec.c`, `libavcodec/h261.c` and
/// `libavcodec/h261data.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// and Copyright (c) 2004 Maarten Daniels.
/// This port keeps the same license and notices.
///
/// Scope: QCIF (176x144) and CIF (352x288), 8-bit 4:2:0, picture/GOB
/// headers, MBA/MTYPE/MVD/CBP VLCs, intra and inter macroblocks, integer
/// motion compensation with edge replication and the optional loop filter.
/// Ported on 2026-12-16.

///|
/// One variable-length code table: the next `width` bits index a flat table
/// holding `(length << 16) | (symbol + 1)`, or 0 for an invalid prefix.
priv struct H261Vlc {
  width : Int
  lut : Array[Int]
}

///|
fn h261_vlc_build(
  codes : Array[Int],
  lens : Array[Int],
  count : Int,
) -> H261Vlc {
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
fn h261_table_build(rows : Array[Int], count : Int) -> H261Vlc {
  let codes : Array[Int] = []
  let lens : Array[Int] = []
  for i in 0..<count {
    codes.push(rows[i * 2])
    lens.push(rows[i * 2 + 1])
  }
  h261_vlc_build(codes, lens, count)
}

// H.261 tables from libavcodec/h261data.c. The `mba` table includes the
// stuffing (symbol 33) and start-code (symbol 34) entries.

///|
let h261_mba_code : Array[Int] = [
  1, 3, 2, 3, 2, 3, 2, 7, 6, 11, 10, 9, 8, 7, 6, 23, 22, 21, 20, 19, 18, 35, 34,
  33, 32, 31, 30, 29, 28, 27, 26, 25, 24, 15, 1,
]

///|
let h261_mba_bits : Array[Int] = [
  1, 3, 3, 4, 4, 5, 5, 7, 7, 8, 8, 8, 8, 8, 8, 10, 10, 10, 10, 10, 10, 11, 11,
  11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 16,
]

///|
let h261_mtype_bits : Array[Int] = [4, 7, 1, 5, 9, 8, 10, 3, 2, 6]

///|
/// MTYPE flags: bit0 intra, bit1 16x16 MC, bit2 coded block pattern
/// present, bit3 new quantizer, bit4 loop filter. Derived from
/// `ff_h261_mtype_map` in `h261data.c`.
let h261_mtype_flags : Array[Int] = [
  1,
  1 | 8,
  4,
  4 | 8,
  2,
  2 | 4,
  2 | 4 | 8,
  2 | 16,
  2 | 16 | 4,
  2 | 16 | 4 | 8,
]

///|
let h261_mv_tab : Array[Int] = [
  1, 1, 1, 2, 1, 3, 1, 4, 3, 6, 5, 7, 4, 7, 3, 7, 11, 9, 10, 9, 9, 9, 17, 10,
  16, 10, 15, 10, 14, 10, 13, 10, 12, 10,
]

///|
let h261_cbp_tab : Array[Int] = [
  11, 5, 9, 5, 13, 6, 13, 4, 23, 7, 19, 7, 31, 8, 12, 4, 22, 7, 18, 7, 30, 8,
  19, 5, 27, 8, 23, 8, 19, 8, 11, 4, 21, 7, 17, 7, 29, 8, 17, 5, 25, 8, 21, 8,
  17, 8, 15, 6, 15, 8, 13, 8, 3, 9, 15, 5, 11, 8, 7, 8, 7, 9, 10, 4, 20, 7, 16,
  7, 28, 8, 14, 6, 14, 8, 12, 8, 2, 9, 16, 5, 24, 8, 20, 8, 16, 8, 14, 5, 10,
  8, 6, 8, 6, 9, 18, 5, 26, 8, 22, 8, 18, 8, 13, 5, 9, 8, 5, 8, 5, 9, 12, 5, 8,
  8, 4, 8, 4, 9, 7, 3, 10, 5, 8, 5, 12, 6,
]

///|
let h261_tcoeff_vlc : Array[Int] = [
  0x2, 2, 0x3, 2, 0x4, 4, 0x5, 5, 0x6, 7, 0x26, 8, 0x21, 8, 0xa, 10, 0x1d, 12,
  0x18, 12, 0x13, 12, 0x10, 12, 0x1a, 13, 0x19, 13, 0x18, 13, 0x17, 13, 0x3, 3,
  0x6, 6, 0x25, 8, 0xc, 10, 0x1b, 12, 0x16, 13, 0x15, 13, 0x5, 4, 0x4, 7, 0xb,
  10, 0x14, 12, 0x14, 13, 0x7, 5, 0x24, 8, 0x1c, 12, 0x13, 13, 0x6, 5, 0xf, 10,
  0x12, 12, 0x7, 6, 0x9, 10, 0x12, 13, 0x5, 6, 0x1e, 12, 0x4, 6, 0x15, 12, 0x7,
  7, 0x11, 12, 0x5, 7, 0x11, 13, 0x27, 8, 0x10, 13, 0x23, 8, 0x22, 8, 0x20, 8,
  0xe, 10, 0xd, 10, 0x8, 10, 0x1f, 12, 0x1a, 12, 0x19, 12, 0x17, 12, 0x16, 12,
  0x1f, 13, 0x1e, 13, 0x1d, 13, 0x1c, 13, 0x1b, 13, 0x1, 6,
]

///|
let h261_tcoeff_run : Array[Int] = [
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 2, 2,
  2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 12,
  13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26,
]

///|
let h261_tcoeff_level : Array[Int] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 1, 2, 3, 4, 5, 6, 7, 1,
  2, 3, 4, 5, 1, 2, 3, 4, 1, 2, 3, 1, 2, 3, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 1,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
]

///|
let h261_zigzag : Array[Int] = [
  0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40,
  48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29,
  22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54,
  47, 55, 62, 63,
]

///|
/// One decoded picture: visible yuv420p planes packed Y, Cb, Cr.
pub struct H261Frame {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
  /// 1 = I (freeze picture release off), 2 = P.
  pict_type : Int32
  keyframe : Bool
}

///|
priv struct H261Bits {
  buf : Bytes
  mut pos : Int
  size : Int
}

///|
fn H261Bits::new(data : Bytes) -> H261Bits {
  { buf: data, pos: 0, size: data.length() * 8 }
}

///|
fn H261Bits::peek(self : H261Bits, n : Int) -> Int {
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
fn H261Bits::skip(self : H261Bits, n : Int) -> Unit {
  self.pos = self.pos + n
}

///|
fn H261Bits::bit(self : H261Bits) -> Int {
  let v = self.peek(1)
  self.pos = self.pos + 1
  v
}

///|
fn H261Bits::bits(self : H261Bits, n : Int) -> Int {
  let v = self.peek(n)
  self.pos = self.pos + n
  v
}

///|
fn H261Bits::sbits(self : H261Bits, n : Int) -> Int {
  let v = self.bits(n)
  (v << (32 - n)) >> (32 - n)
}

///|
fn H261Bits::bits_left(self : H261Bits) -> Int {
  self.size - self.pos
}

///|
fn H261Bits::vlc(self : H261Bits, table : H261Vlc) -> Int {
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
/// `skip_1stop_8data_bits`: skip zero or more `1`-flagged 8-bit bytes
/// terminated by a `0` bit.
fn H261Bits::skip_1stop_8data(self : H261Bits) -> Bool {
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
priv struct H261State {
  mut width : Int
  mut height : Int
  mut mb_width : Int
  mut mb_height : Int
  mut y_stride : Int
  mut c_stride : Int
  mut cur_y : Array[Int32]
  mut cur_u : Array[Int32]
  mut cur_v : Array[Int32]
  mut ref_y : Array[Int32]
  mut ref_u : Array[Int32]
  mut ref_v : Array[Int32]
  mut qscale : Int
  mut gob_number : Int
  mut current_mba : Int
  mut mba_diff : Int
  mut current_mv_x : Int
  mut current_mv_y : Int
  mut gob_start_code_skipped : Bool
}

///|
fn H261State::new() -> H261State {
  {
    width: 0,
    height: 0,
    mb_width: 0,
    mb_height: 0,
    y_stride: 0,
    c_stride: 0,
    cur_y: [],
    cur_u: [],
    cur_v: [],
    ref_y: [],
    ref_u: [],
    ref_v: [],
    qscale: 1,
    gob_number: 0,
    current_mba: 0,
    mba_diff: 0,
    current_mv_x: 0,
    current_mv_y: 0,
    gob_start_code_skipped: false,
  }
}

///|
fn H261State::reset(self : H261State) -> Unit {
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
  self.qscale = 1
  self.gob_number = 0
  self.current_mba = 0
  self.mba_diff = 0
  self.current_mv_x = 0
  self.current_mv_y = 0
  self.gob_start_code_skipped = false
}

///|
fn H261State::set_dimensions(self : H261State, width : Int, height : Int) -> Unit {
  if self.width == width && self.height == height && self.ref_y.length() > 0 {
    return
  }
  self.width = width
  self.height = height
  self.mb_width = width / 16
  self.mb_height = height / 16
  self.y_stride = self.mb_width * 16
  self.c_stride = self.mb_width * 8
  let y_len = self.y_stride * self.mb_height * 16
  let c_len = self.c_stride * self.mb_height * 8
  let init128 : Array[Int32] = Array::make(y_len, 128)
  self.ref_y = init128.copy()
  self.ref_u = Array::make(c_len, 128)
  self.ref_v = Array::make(c_len, 128)
}

///|
fn H261State::start_frame(self : H261State) -> Unit {
  let y_len = self.y_stride * self.height
  let c_len = self.c_stride * (self.height / 2)
  self.cur_y = Array::make(y_len, 0)
  self.cur_u = Array::make(c_len, 0)
  self.cur_v = Array::make(c_len, 0)
}

///|
/// H.261 video decoder session.
pub struct H261Decoder {
  priv s : H261State
  priv mut errors : Int
  priv v_mba : H261Vlc
  priv v_mtype : H261Vlc
  priv v_mv : H261Vlc
  priv v_cbp : H261Vlc
  priv v_tc : H261Vlc
}

///|
pub fn H261Decoder::new() -> H261Decoder {
  let mtype_codes = Array::make(10, 1)
  {
    s: H261State::new(),
    errors: 0,
    v_mba: h261_vlc_build(h261_mba_code, h261_mba_bits, 35),
    v_mtype: h261_vlc_build(mtype_codes, h261_mtype_bits, 10),
    v_mv: h261_table_build(h261_mv_tab, 17),
    v_cbp: h261_table_build(h261_cbp_tab, 63),
    v_tc: h261_table_build(h261_tcoeff_vlc, 65),
  }
}

///|
pub fn H261Decoder::error_count(self : H261Decoder) -> Int {
  self.errors
}

///|
pub fn H261Decoder::reset(self : H261Decoder) -> Unit {
  self.s.reset()
  self.errors = 0
}

///|
pub fn H261Decoder::flush(self : H261Decoder) -> Array[H261Frame] {
  ignore(self)
  []
}

///|
fn H261Decoder::decode_mv_component(self : H261Decoder, gb : H261Bits, v : Int) -> Int {
  let mv_diff = gb.vlc(self.v_mv)
  if mv_diff < 0 {
    return v
  }
  let mut d = mv_diff
  if d != 0 && gb.bit() == 1 {
    d = -d
  }
  let mut out = v + d
  if out <= -16 {
    out += 32
  } else if out >= 16 {
    out -= 32
  }
  out
}

///|
fn H261Decoder::decode_block(
  self : H261Decoder,
  gb : H261Bits,
  blk : Array[Int32],
  coded : Bool,
  intra : Bool,
) -> Bool {
  let qscale = self.s.qscale
  let qmul = qscale << 1
  let qadd = (qscale - 1) | 1
  let mut i = 0
  if intra {
    let level = gb.bits(8)
    if (level & 0x7F) == 0 {
      return false
    }
    let dc = if level == 255 { 128 } else { level }
    blk[0] = dc * 8
    i = 1
  } else if coded {
    let check = gb.peek(2)
    if (check & 2) != 0 {
      gb.skip(2)
      let v = qmul + qadd
      blk[0] = if (check & 1) != 0 { -v } else { v }
      i = 1
    }
  } else {
    return true
  }
  if !coded {
    return true
  }
  i -= 1
  while true {
    let sym = gb.vlc(self.v_tc)
    if sym < 0 {
      return false
    }
    if sym == 64 {
      // Escape: 6-bit run, signed 8-bit level.
      let run = gb.bits(6) + 1
      let level = gb.sbits(8)
      let mut lv = level
      if level > 0 {
        lv = level * qmul + qadd
      } else if level < 0 {
        lv = level * qmul - qadd
      }
      i += run
      if i >= 64 {
        return false
      }
      blk[h261_zigzag[i]] = lv
    } else {
      let lvl = h261_tcoeff_level[sym]
      if lvl == 0 {
        break
      }
      let run = h261_tcoeff_run[sym] + 1
      let mut level = lvl * qmul + qadd
      if gb.bit() == 1 {
        level = -level
      }
      i += run
      if i >= 64 {
        return false
      }
      blk[h261_zigzag[i]] = level
    }
  }
  true
}

///|
fn h261_idct_put(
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
fn h261_idct_add(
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
fn h261_mc_copy(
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
) -> Unit {
  for r in 0..<h {
    let mut yy = sy + r
    if yy < 0 {
      yy = 0
    } else if yy >= src_h {
      yy = src_h - 1
    }
    for c in 0..<w {
      let mut xx = sx + c
      if xx < 0 {
        xx = 0
      } else if xx >= src_w {
        xx = src_w - 1
      }
      dst[(dy + r) * dst_stride + dx + c] = src[yy * src_stride + xx]
    }
  }
}

///|
fn h261_loop_filter_at(
  plane : Array[Int32],
  off : Int,
  stride : Int,
) -> Unit {
  let temp : Array[Int] = Array::make(64, 0)
  for x in 0..<8 {
    temp[x] = 4 * plane[off + x].to_int()
    temp[x + 56] = 4 * plane[off + 7 * stride + x].to_int()
  }
  for y in 1..<7 {
    for x in 0..<8 {
      let xy = off + y * stride + x
      let yz = y * 8 + x
      temp[yz] = plane[xy - stride].to_int() +
        2 * plane[xy].to_int() +
        plane[xy + stride].to_int()
    }
  }
  for y in 0..<8 {
    plane[off + y * stride] = (temp[y * 8] + 2) >> 2
    plane[off + y * stride + 7] = (temp[y * 8 + 7] + 2) >> 2
    for x in 1..<7 {
      let yz = y * 8 + x
      plane[off + y * stride + x] = (temp[yz - 1] +
        2 * temp[yz] +
        temp[yz + 1] +
        8) >>
      4
    }
  }
}

///|
fn H261Decoder::reconstruct_simple(
  self : H261Decoder,
  mb_x : Int,
  mb_y : Int,
  mv_x : Int,
  mv_y : Int,
  fil : Bool,
  blocks : Array[Array[Int32]],
  coded : Array[Bool],
) -> Unit {
  let s = self.s
  let yoff = mb_y * 16 * s.y_stride + mb_x * 16
  let coff = mb_y * 8 * s.c_stride + mb_x * 8
  let ysx = mb_x * 16 + mv_x
  let ysy = mb_y * 16 + mv_y
  let csx = mb_x * 8 + h261_trunc_div2(mv_x)
  let csy = mb_y * 8 + h261_trunc_div2(mv_y)
  h261_mc_copy(
    s.ref_y, s.y_stride, s.width, s.height, s.cur_y, s.y_stride, mb_x * 16,
    mb_y * 16, ysx, ysy, 16, 16,
  )
  h261_mc_copy(
    s.ref_u, s.c_stride, s.width / 2, s.height / 2, s.cur_u, s.c_stride, mb_x * 8,
    mb_y * 8, csx, csy, 8, 8,
  )
  h261_mc_copy(
    s.ref_v, s.c_stride, s.width / 2, s.height / 2, s.cur_v, s.c_stride, mb_x * 8,
    mb_y * 8, csx, csy, 8, 8,
  )
  if fil {
    h261_loop_filter_at(s.cur_y, yoff, s.y_stride)
    h261_loop_filter_at(s.cur_y, yoff + 8, s.y_stride)
    h261_loop_filter_at(s.cur_y, yoff + 8 * s.y_stride, s.y_stride)
    h261_loop_filter_at(s.cur_y, yoff + 8 * s.y_stride + 8, s.y_stride)
    h261_loop_filter_at(s.cur_u, coff, s.c_stride)
    h261_loop_filter_at(s.cur_v, coff, s.c_stride)
  }
  if coded[0] {
    h261_idct_add(s.cur_y, yoff, s.y_stride, blocks[0])
  }
  if coded[1] {
    h261_idct_add(s.cur_y, yoff + 8, s.y_stride, blocks[1])
  }
  if coded[2] {
    h261_idct_add(s.cur_y, yoff + 8 * s.y_stride, s.y_stride, blocks[2])
  }
  if coded[3] {
    h261_idct_add(
      s.cur_y, yoff + 8 * s.y_stride + 8, s.y_stride, blocks[3],
    )
  }
  if coded[4] {
    h261_idct_add(s.cur_u, coff, s.c_stride, blocks[4])
  }
  if coded[5] {
    h261_idct_add(s.cur_v, coff, s.c_stride, blocks[5])
  }
}

///|
fn h261_trunc_div2(v : Int) -> Int {
  if v >= 0 {
    v / 2
  } else {
    -((-v) / 2)
  }
}

///|
fn H261Decoder::reconstruct(
  self : H261Decoder,
  mb_x : Int,
  mb_y : Int,
  intra : Bool,
  mv_x : Int,
  mv_y : Int,
  fil : Bool,
  blocks : Array[Array[Int32]],
) -> Unit {
  let s = self.s
  ignore(intra)
  ignore(mv_x)
  ignore(mv_y)
  ignore(fil)
  let yoff = mb_y * 16 * s.y_stride + mb_x * 16
  let coff = mb_y * 8 * s.c_stride + mb_x * 8
  h261_idct_put(s.cur_y, yoff, s.y_stride, blocks[0])
  h261_idct_put(s.cur_y, yoff + 8, s.y_stride, blocks[1])
  h261_idct_put(s.cur_y, yoff + 8 * s.y_stride, s.y_stride, blocks[2])
  h261_idct_put(s.cur_y, yoff + 8 * s.y_stride + 8, s.y_stride, blocks[3])
  h261_idct_put(s.cur_u, coff, s.c_stride, blocks[4])
  h261_idct_put(s.cur_v, coff, s.c_stride, blocks[5])
}

///|
fn H261Decoder::decode_mb_skipped(
  self : H261Decoder,
  mba1 : Int,
  mba2 : Int,
) -> Unit {
  let s = self.s
  let empty : Array[Array[Int32]] = Array::makei(6, fn(_i : Int) -> Array[Int32] {
    Array::make(64, 0)
  })
  let coded : Array[Bool] = [false, false, false, false, false, false]
  for i in mba1..<mba2 {
    let mb_x = ((s.gob_number - 1) % 2) * 11 + i % 11
    let mb_y = ((s.gob_number - 1) / 2) * 3 + i / 11
    self.reconstruct_simple(mb_x, mb_y, 0, 0, false, empty, coded)
  }
}

///|
fn H261Decoder::decode_gob_header(self : H261Decoder, gb : H261Bits) -> Bool {
  let s = self.s
  if !s.gob_start_code_skipped {
    if gb.peek(15) != 0 {
      return false
    }
    gb.skip(16)
  }
  s.gob_start_code_skipped = false
  s.gob_number = gb.bits(4)
  s.qscale = gb.bits(5)
  if s.mb_height == 18 {
    if s.gob_number <= 0 || s.gob_number > 12 {
      return false
    }
  } else if s.gob_number != 1 && s.gob_number != 3 && s.gob_number != 5 {
    return false
  }
  if !gb.skip_1stop_8data() {
    return false
  }
  if s.qscale == 0 {
    s.qscale = 1
  }
  s.current_mba = 0
  s.mba_diff = 0
  true
}

///|
fn H261Decoder::decode_mb(self : H261Decoder, gb : H261Bits) -> Int {
  let s = self.s
  let mut mba_diff = 0
  while true {
    mba_diff = gb.vlc(self.v_mba)
    if mba_diff == 34 {
      s.gob_start_code_skipped = true
      return -2
    }
    if mba_diff != 33 {
      break
    }
  }
  if mba_diff < 0 {
    if gb.bits_left() <= 7 {
      return -2
    }
    return -1
  }
  mba_diff += 1
  s.mba_diff = mba_diff
  s.current_mba += mba_diff
  if s.current_mba > 33 {
    return -1
  }
  let mb_x = ((s.gob_number - 1) % 2) * 11 + ((s.current_mba - 1) % 11)
  let mb_y = ((s.gob_number - 1) / 2) * 3 + ((s.current_mba - 1) / 11)
  let mtype = gb.vlc(self.v_mtype)
  if mtype < 0 {
    return -1
  }
  let flags = h261_mtype_flags[mtype]
  let intra = (flags & 1) != 0
  let mc = (flags & 2) != 0
  let has_cbp = (flags & 4) != 0
  let quant = (flags & 8) != 0
  let fil = (flags & 16) != 0
  if quant {
    s.qscale = gb.bits(5)
    if s.qscale == 0 {
      s.qscale = 1
    }
  }
  if mc {
    if s.current_mba == 1 ||
      s.current_mba == 12 ||
      s.current_mba == 23 ||
      s.mba_diff != 1 {
      s.current_mv_x = 0
      s.current_mv_y = 0
    }
    s.current_mv_x = self.decode_mv_component(gb, s.current_mv_x)
    s.current_mv_y = self.decode_mv_component(gb, s.current_mv_y)
  } else {
    s.current_mv_x = 0
    s.current_mv_y = 0
  }
  let mut cbp = 63
  if has_cbp {
    let v = gb.vlc(self.v_cbp)
    if v < 0 {
      return -1
    }
    cbp = v + 1
  }
  let blocks : Array[Array[Int32]] = Array::makei(
    6,
    fn(_i : Int) -> Array[Int32] { Array::make(64, 0) },
  )
  let coded : Array[Bool] = [false, false, false, false, false, false]
  if intra || has_cbp {
    for i in 0..<6 {
      let bit = (cbp & 32) != 0
      coded[i] = bit
      if !self.decode_block(gb, blocks[i], bit, intra) {
        return -1
      }
      cbp += cbp
    }
  }
  if intra {
    self.reconstruct(mb_x, mb_y, true, 0, 0, false, blocks)
  } else {
    self.reconstruct_simple(
      mb_x, mb_y, s.current_mv_x, s.current_mv_y, fil, blocks, coded,
    )
  }
  0
}

///|
fn H261Decoder::decode_gob(self : H261Decoder, gb : H261Bits) -> Unit {
  let s = self.s
  while s.current_mba <= 33 {
    let ret = self.decode_mb(gb)
    if ret < 0 {
      if ret == -2 {
        self.decode_mb_skipped(s.current_mba, 33)
        return
      }
      self.errors = self.errors + 1
      return
    }
    self.decode_mb_skipped(s.current_mba - s.mba_diff, s.current_mba - 1)
  }
}

///|
fn H261Decoder::decode_picture_header(
  self : H261Decoder,
  gb : H261Bits,
) -> Int {
  let mut startcode = 0
  let mut i = gb.bits_left()
  while i > 24 {
    startcode = ((startcode << 1) | gb.bit()) & 0xFFFFF
    if startcode == 0x10 {
      break
    }
    i -= 1
  }
  if startcode != 0x10 {
    return -1
  }
  gb.skip(5) // temporal reference
  gb.skip(1) // split screen
  gb.skip(1) // camera
  let is_key = gb.bit()
  let format = gb.bit()
  let width = if format == 0 { 176 } else { 352 }
  let height = if format == 0 { 144 } else { 288 }
  gb.skip(1) // still image
  gb.skip(1) // reserved
  if !gb.skip_1stop_8data() {
    return -1
  }
  self.s.set_dimensions(width, height)
  self.s.gob_number = 0
  is_key
}

///|
pub fn H261Decoder::decode(
  self : H261Decoder,
  data : Bytes,
) -> Array[H261Frame] {
  let out : Array[H261Frame] = []
  if data.length() == 0 {
    return out
  }
  let gb = H261Bits::new(data)
  let is_key = self.decode_picture_header(gb)
  if is_key < 0 {
    self.errors = self.errors + 1
    return out
  }
  let s = self.s
  s.start_frame()
  s.gob_number = 0
  let max_gob = if s.mb_height == 18 { 12 } else { 5 }
  while s.gob_number < max_gob {
    if !self.decode_gob_header(gb) {
      break
    }
    self.decode_gob(gb)
  }
  let y_len = s.width * s.height
  let c_w = s.width / 2
  let c_h = s.height / 2
  let out_bytes = Array::make(y_len + 2 * c_w * c_h, b'\x00')
  for y in 0..<s.height {
    for x in 0..<s.width {
      out_bytes[y * s.width + x] = s.cur_y[y * s.y_stride + x].to_byte()
    }
  }
  let c_off = y_len
  for y in 0..<c_h {
    for x in 0..<c_w {
      out_bytes[c_off + y * c_w + x] = s.cur_u[y * s.c_stride + x].to_byte()
      out_bytes[c_off + c_w * c_h + y * c_w + x] = s.cur_v[y * s.c_stride +
      x].to_byte()
    }
  }
  out.push({
    width: s.width,
    height: s.height,
    pix_fmt: "yuv420p",
    data: Bytes::from_array(out_bytes),
    pict_type: if is_key == 1 { 1 } else { 2 },
    keyframe: is_key == 1,
  })
  // The current picture becomes the reference for the next one.
  s.ref_y = s.cur_y
  s.ref_u = s.cur_u
  s.ref_v = s.cur_v
  out
}
