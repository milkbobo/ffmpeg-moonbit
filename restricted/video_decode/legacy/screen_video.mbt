///|
/// MoonBit port of the Flash Screen Video v1/v2 decoder of FFmpeg 9.0.3
/// (`libavcodec/flashsv.c` / `flashsv2`), LGPL-2.1-or-later:
/// Copyright (c) 2004 Alex Beregszaszi, 2006 Benjamin Larsson,
/// Daniel Verkamp, Konstantin Shishkov.
///
/// Output is packed BGR24 matching FFmpeg's `AV_PIX_FMT_BGR24`. Version 2
/// keyframe/diff blocks and `zlibprime_prev` priming are supported;
/// `zlibprime_curr` and custom palettes are rejected as in FFmpeg.

///|
let screen_video_v2_palette : Array[Int] = [
  0x000000, 0x333333, 0x666666, 0x999999, 0xCCCCCC, 0xFFFFFF,
  0x330000, 0x660000, 0x990000, 0xCC0000, 0xFF0000, 0x003300,
  0x006600, 0x009900, 0x00CC00, 0x00FF00, 0x000033, 0x000066,
  0x000099, 0x0000CC, 0x0000FF, 0x333300, 0x666600, 0x999900,
  0xCCCC00, 0xFFFF00, 0x003333, 0x006666, 0x009999, 0x00CCCC,
  0x00FFFF, 0x330033, 0x660066, 0x990099, 0xCC00CC, 0xFF00FF,
  0xFFFF33, 0xFFFF66, 0xFFFF99, 0xFFFFCC, 0xFF33FF, 0xFF66FF,
  0xFF99FF, 0xFFCCFF, 0x33FFFF, 0x66FFFF, 0x99FFFF, 0xCCFFFF,
  0xCCCC33, 0xCCCC66, 0xCCCC99, 0xCCCCFF, 0xCC33CC, 0xCC66CC,
  0xCC99CC, 0xCCFFCC, 0x33CCCC, 0x66CCCC, 0x99CCCC, 0xFFCCCC,
  0x999933, 0x999966, 0x9999CC, 0x9999FF, 0x993399, 0x996699,
  0x99CC99, 0x99FF99, 0x339999, 0x669999, 0xCC9999, 0xFF9999,
  0x666633, 0x666699, 0x6666CC, 0x6666FF, 0x663366, 0x669966,
  0x66CC66, 0x66FF66, 0x336666, 0x996666, 0xCC6666, 0xFF6666,
  0x333366, 0x333399, 0x3333CC, 0x3333FF, 0x336633, 0x339933,
  0x33CC33, 0x33FF33, 0x663333, 0x993333, 0xCC3333, 0xFF3333,
  0x003366, 0x336600, 0x660033, 0x006633, 0x330066, 0x663300,
  0x336699, 0x669933, 0x993366, 0x339966, 0x663399, 0x996633,
  0x6699CC, 0x99CC66, 0xCC6699, 0x66CC99, 0x9966CC, 0xCC9966,
  0x99CCFF, 0xCCFF99, 0xFF99CC, 0x99FFCC, 0xCC99FF, 0xFFCC99,
  0x111111, 0x222222, 0x444444, 0x555555, 0xAAAAAA, 0xBBBBBB,
  0xDDDDDD, 0xEEEEEE,
]

///|
priv struct SvBits {
  data : Bytes
  mut pos : Int
  end : Int
}

///|
fn SvBits::new(data : Bytes) -> SvBits {
  { data, pos: 0, end: data.length() * 8 }
}

///|
fn SvBits::left(self : SvBits) -> Int {
  self.end - self.pos
}

///|
fn SvBits::get(self : SvBits, n : Int) -> Int {
  let mut v = 0
  for i in 0..<n {
    let p = self.pos + i
    let bit = if p >= 0 && p < self.end {
      (self.data[p >> 3].to_int() >> (7 - (p & 7))) & 1
    } else {
      0
    }
    v = (v << 1) | bit
  }
  self.pos += n
  v
}

///|
fn SvBits::skip(self : SvBits, n : Int) -> Unit {
  self.pos += n
}

///|
/// Decoder session for Flash Screen Video (v1 or v2). The BGR24 canvas
/// persists across packets; v2 also keeps the last keyframe packet and
/// frame for inter-frame diff/priming.
pub struct ScreenVideoDecoder {
  priv version : Int
  priv mut width : Int
  priv mut height : Int
  priv mut block_width : Int
  priv mut block_height : Int
  priv mut block_size : Int
  priv mut frame : Array[Byte]
  priv mut keyframe : Array[Byte]?
  priv mut keyframedata : Bytes?
  priv mut blocks : Array[(Int, Int)]
  priv mut errors : Int
}

///|
pub fn ScreenVideoDecoder::new(version : Int32) -> ScreenVideoDecoder {
  {
    version: version.to_int(),
    width: 0,
    height: 0,
    block_width: 0,
    block_height: 0,
    block_size: 0,
    frame: [],
    keyframe: None,
    keyframedata: None,
    blocks: [],
    errors: 0,
  }
}

///|
pub fn ScreenVideoDecoder::error_count(self : ScreenVideoDecoder) -> Int {
  self.errors
}

///|
pub fn ScreenVideoDecoder::flush(self : ScreenVideoDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn ScreenVideoDecoder::reset(self : ScreenVideoDecoder) -> Unit {
  self.width = 0
  self.height = 0
  self.block_width = 0
  self.block_height = 0
  self.block_size = 0
  self.frame = []
  self.keyframe = None
  self.keyframedata = None
  self.blocks = []
  self.errors = 0
}

///|
/// Inflate a v2 block primed with `prev` decoded bytes: synthesize a zlib
/// header plus stored blocks carrying `prev` (the same stream prefix
/// FFmpeg's `flashsv2_prime` builds), then append the raw deflate block.
fn screen_inflate_with_prev(
  prev : Bytes,
  current : Bytes,
  max_output : Int,
) -> Result[Bytes, String] {
  let buf : Array[Byte] = [b'\x78', b'\x01']
  let mut pos = 0
  while pos < prev.length() {
    let remaining = prev.length() - pos
    let n = if remaining < 65535 { remaining } else { 65535 }
    buf.push(b'\x00')
    buf.push((n & 0xff).to_byte())
    buf.push(((n >> 8) & 0xff).to_byte())
    let nlen = n ^ 0xffff
    buf.push((nlen & 0xff).to_byte())
    buf.push(((nlen >> 8) & 0xff).to_byte())
    for i in 0..<n {
      buf.push(prev[pos + i])
    }
    pos += n
  }
  for b in current {
    buf.push(b)
  }
  let bits : InflateBits = { data: Bytes::from_array(buf), bitpos: 16 }
  let all = match inflate_deflate(bits, prev.length() + max_output) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if all.length() < prev.length() {
    return Err("flashsv: primed inflate produced too little data")
  }
  let out : Array[Byte] = []
  for i in prev.length()..<all.length() {
    out.push(all[i])
  }
  Ok(Bytes::from_array(out))
}

///|
/// Port of `decode_hybrid`: expand the hybrid 15-bit/palette stream to
/// BGR24, writing rows bottom-up in the block exactly like FFmpeg.
fn screen_decode_hybrid(
  src : Bytes,
  dx : Int,
  dy : Int,
  h : Int,
  w : Int,
  stride : Int,
  dst : Array[Byte],
) -> Bool {
  let mut sptr = 0
  let end = src.length()
  for yi in 0..<h {
    let y = dx + h - yi
    let row = y * stride + dy * 3
    if row < 0 || row + w * 3 > dst.length() {
      return false
    }
    let mut x = 0
    while x < w {
      if sptr >= end {
        return false
      }
      let b0 = src[sptr].to_int()
      if (b0 & 0x80) != 0 {
        if sptr + 2 > end {
          return false
        }
        let b1 = src[sptr + 1].to_int()
        let c = ((b0 << 8) | b1) & 0x7fff
        let b = c & 0x1f
        let g = (c >> 5) & 0x1f
        let r = (c >> 10) & 0x1f
        dst[row + x * 3] = ((b << 3) | (b >> 2)).to_byte()
        dst[row + x * 3 + 1] = ((g << 3) | (g >> 2)).to_byte()
        dst[row + x * 3 + 2] = ((r << 3) | (r >> 2)).to_byte()
        sptr += 2
      } else {
        if b0 >= screen_video_v2_palette.length() {
          return false
        }
        let c = screen_video_v2_palette[b0]
        dst[row + x * 3] = (c & 0xff).to_byte()
        dst[row + x * 3 + 1] = ((c >> 8) & 0xff).to_byte()
        dst[row + x * 3 + 2] = ((c >> 16) & 0xff).to_byte()
        sptr += 1
      }
      x += 1
    }
  }
  true
}

///|
fn ScreenVideoDecoder::decode_inner(
  self : ScreenVideoDecoder,
  data : Bytes,
  keyframe_flag : Bool,
) -> Bool raise {
  if data.length() < 4 {
    fail("flashsv: packet too short")
  }
  let bits = SvBits::new(data)
  let block_width = 16 * (bits.get(4) + 1)
  let image_width = bits.get(12)
  let block_height = 16 * (bits.get(4) + 1)
  let image_height = bits.get(12)
  if image_width <= 0 || image_height <= 0 ||
    block_width <= 0 || block_height <= 0 ||
    image_width > 8192 || image_height > 8192 {
    fail("flashsv: invalid dimensions")
  }
  if self.version == 2 {
    ignore(bits.get(6))
    if bits.get(1) != 0 {
      fail("flashsv: v2 iframe unsupported")
    }
    if bits.get(1) != 0 {
      fail("flashsv: v2 custom palette unsupported")
    }
  }
  let h_blocks = image_width / block_width
  let h_part = image_width % block_width
  let v_blocks = image_height / block_height
  let v_part = image_height % block_height
  let cols = h_blocks + (if h_part > 0 { 1 } else { 0 })
  let rows = v_blocks + (if v_part > 0 { 1 } else { 0 })
  guard h_blocks * v_blocks * 16 <= bits.left() else {
    fail("flashsv: truncated block headers")
  }
  let block_size = block_width * block_height
  let geom_changed = self.block_width != block_width ||
    self.block_height != block_height
  if geom_changed {
    self.blocks = []
    self.keyframedata = None
  }
  self.block_width = block_width
  self.block_height = block_height
  self.block_size = block_size
  if self.width == 0 && self.height == 0 {
    self.width = image_width
    self.height = image_height
    self.frame = Array::make(image_width * image_height * 3, b'\x00')
  } else if self.width != image_width || self.height != image_height {
    fail("flashsv: frame dimensions changed")
  }
  if self.frame.length() != image_width * image_height * 3 {
    self.frame = Array::make(image_width * image_height * 3, b'\x00')
  }
  let is_keyframe = keyframe_flag && self.version == 2
  if self.version == 2 {
    if self.blocks.length() != cols * rows {
      self.blocks = Array::make(cols * rows, (0, 0))
    }
    if is_keyframe {
      self.blocks = Array::make(cols * rows, (0, 0))
      self.keyframedata = Some(data)
    }
  }
  let stride = image_width * 3
  for j in 0..<rows {
    let y_pos_base = j * block_height
    let cur_blk_height = if j < v_blocks {
      block_height
    } else {
      v_part
    }
    for i in 0..<cols {
      let x_pos = i * block_width
      let cur_blk_width = if i < h_blocks {
        block_width
      } else {
        h_part
      }
      let blk_idx = i + j * cols
      let mut size = bits.get(16)
      let mut color_depth = 0
      let mut zlibprime_curr = false
      let mut zlibprime_prev = false
      let mut diff_start = 0
      let mut diff_height = cur_blk_height
      let mut has_diff = false
      if 8 * size > bits.left() {
        fail("flashsv: block exceeds packet")
      }
      if self.version == 2 && size != 0 {
        let flags = bits.get(8)
        color_depth = (flags >> 3) & 3
        has_diff = ((flags >> 2) & 1) != 0
        zlibprime_curr = ((flags >> 1) & 1) != 0
        zlibprime_prev = (flags & 1) != 0
        if color_depth != 0 && color_depth != 2 {
          fail("flashsv: invalid color depth")
        }
        if has_diff {
          if size < 3 {
            fail("flashsv: size too small for diff")
          }
          match self.keyframe {
            Some(_) => ()
            None => fail("flashsv: inter frame without keyframe")
          }
          diff_start = bits.get(8)
          diff_height = bits.get(8)
          if diff_start + diff_height > cur_blk_height {
            fail("flashsv: invalid diff range")
          }
          size -= 2
        }
        if zlibprime_curr {
          if size < 3 {
            fail("flashsv: size too small for zlibprime_curr")
          }
          ignore(bits.get(8))
          ignore(bits.get(8))
          size -= 2
          fail("flashsv: zlibprime_curr unsupported")
        }
        if (zlibprime_curr || zlibprime_prev) && self.blocks.length() == 0 {
          fail("flashsv: no block data for zlib priming")
        }
        size -= 1
      }
      if size < 0 {
        fail("flashsv: negative block size")
      }
      if has_diff {
        let kf = match self.keyframe {
          Some(k) => k
          None => fail("flashsv: missing keyframe")
        }
        let block_top = (image_height - y_pos_base - 1) * stride
        for k in 0..<cur_blk_height {
          let row_off = block_top - k * stride + x_pos * 3
          for b in 0..<(cur_blk_width * 3) {
            self.frame[row_off + b] = kf[row_off + b]
          }
        }
      }
      if size > 0 {
        let block_off = bits.pos / 8
        if block_off + size > data.length() {
          fail("flashsv: block data exceeds packet")
        }
        let block_slice = data[block_off:block_off + size].to_owned()
        bits.skip(size * 8)
        let tmp = if zlibprime_prev {
          if blk_idx >= self.blocks.length() {
            fail("flashsv: invalid prime block index")
          }
          let (ppos, psize) = self.blocks[blk_idx]
          if psize <= 0 {
            fail("flashsv: no keyframe block for priming")
          }
          let kd = match self.keyframedata {
            Some(k) => k
            None => fail("flashsv: missing keyframe data")
          }
          if ppos < 0 || ppos + psize > kd.length() {
            fail("flashsv: invalid keyframe block range")
          }
          let prev_comp = kd[ppos:ppos + psize].to_owned()
          let prev_data = match inflate_zlib(prev_comp, block_size * 3) {
            Ok(v) => v
            Err(_) => fail("flashsv: priming inflate failed")
          }
          match screen_inflate_with_prev(prev_data, block_slice, block_size * 3) {
            Ok(v) => v
            Err(_) => fail("flashsv: primed block inflate failed")
          }
        } else {
          match inflate_zlib(block_slice, block_size * 3) {
            Ok(v) => v
            Err(_) => fail("flashsv: block inflate failed")
          }
        }
        if self.version == 2 && is_keyframe && blk_idx < self.blocks.length() {
          self.blocks[blk_idx] = (block_off, size)
        }
        let y_pos = y_pos_base + diff_start
        if color_depth == 0 {
          let row_bytes = cur_blk_width * 3
          if tmp.length() < diff_height * row_bytes {
            fail("flashsv: short block data")
          }
          for k in 1..<=diff_height {
            let dst_row = image_height - y_pos - k
            if dst_row < 0 || dst_row >= image_height {
              fail("flashsv: block row out of range")
            }
            let dst_off = dst_row * stride + x_pos * 3
            let src_off = (k - 1) * row_bytes
            for b in 0..<row_bytes {
              self.frame[dst_off + b] = tmp[src_off + b]
            }
          }
        } else {
          let dx = image_height - (y_pos + 1 + diff_height)
          if !screen_decode_hybrid(
            tmp,
            dx,
            x_pos,
            diff_height,
            cur_blk_width,
            stride,
            self.frame,
          ) {
            fail("flashsv: hybrid decode failed")
          }
        }
      }
    }
  }
  if is_keyframe {
    self.keyframe = Some(self.frame.copy())
  }
  true
}
///|
pub fn ScreenVideoDecoder::decode(
  self : ScreenVideoDecoder,
  data : Bytes,
  keyframe : Bool,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  let ok = self.decode_inner(data, keyframe) catch { _ => false }
  if !ok {
    self.errors += 1
    return out
  }
  out.push({
    width: self.width,
    height: self.height,
    pix_fmt: "bgr24",
    data: Bytes::from_array(self.frame),
  })
  out
}
