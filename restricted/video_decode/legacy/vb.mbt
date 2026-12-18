///|
/// MoonBit port of the Beam Software VB decoder of FFmpeg 9.0.3
/// (`libavcodec/vb.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Konstantin Shishkov.
/// This port keeps the same license and notices.
///
/// FFmpeg's decoder produces PAL8 pictures with a 256-entry palette carried
/// across frames; this port expands each frame to packed RGB24 using the same
/// palette formulas as FFmpeg's pixel conversion path.

///|
let vb_patterns : FixedArray[Int] = [
  0x0660, 0xFF00, 0xCCCC, 0xF000, 0x8888, 0x000F, 0x1111, 0xFEC8, 0x8CEF, 0x137F, 0xF731,
  0xC800, 0x008C, 0x0013, 0x3100, 0xCC00, 0x00CC, 0x0033, 0x3300, 0x0FF0, 0x6666, 0x00F0,
  0x0F00, 0x2222, 0x4444, 0xF600, 0x8CC8, 0x006F, 0x1331, 0x318C, 0xC813, 0x33CC, 0x6600,
  0x0CC0, 0x0066, 0x0330, 0xF900, 0xC88C, 0x009F, 0x3113, 0x6000, 0x0880, 0x0006, 0x0110,
  0xCC88, 0xFC00, 0x00CF, 0x88CC, 0x003F, 0x1133, 0x3311, 0xF300, 0x6FF6, 0x0603, 0x08C6,
  0x8C63, 0xC631, 0x6310, 0xC060, 0x0136, 0x136C, 0x36C8, 0x6C80, 0x324C,
]

///|
priv struct VbReader {
  data : Bytes
  mut pos : Int
}

///|
fn VbReader::new(data : Bytes) -> VbReader {
  { data, pos: 0 }
}

///|
fn VbReader::left(self : VbReader) -> Int {
  self.data.length() - self.pos
}

///|
fn VbReader::get_u8(self : VbReader) -> Int {
  if self.pos >= self.data.length() {
    0
  } else {
    let v = self.data[self.pos].to_int()
    self.pos += 1
    v
  }
}

///|
fn VbReader::get_le16(self : VbReader) -> Int {
  let lo = self.get_u8()
  let hi = self.get_u8()
  lo | (hi << 8)
}

///|
fn VbReader::get_le32(self : VbReader) -> Int64 {
  let b0 = self.get_u8().to_int64()
  let b1 = self.get_u8().to_int64()
  let b2 = self.get_u8().to_int64()
  let b3 = self.get_u8().to_int64()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn VbReader::get_be24(self : VbReader) -> Int {
  let a = self.get_u8()
  let b = self.get_u8()
  let c = self.get_u8()
  (a << 16) | (b << 8) | c
}

///|
fn VbReader::skip(self : VbReader, n : Int) -> Unit {
  if n > 0 {
    let left = self.left()
    self.pos += if n < left { n } else { left }
  }
}

///|
fn vb_s16(v : Int) -> Int {
  if v >= 32768 {
    v - 65536
  } else {
    v
  }
}

///|
/// Decoder session for Beam Software VB (SIFF VBV1 video). The decoder keeps
/// the previous decoded picture for skip/motion/pattern prediction and a
/// 256-entry `0xFFRRGGBB` palette updated by palette chunks.
pub struct VbDecoder {
  priv width : Int
  priv height : Int
  priv mut frame : Array[Byte]
  priv mut prev_frame : Array[Byte]
  priv pal : Array[Int]
  priv mut errors : Int
}

///|
pub fn VbDecoder::new(width : Int32, height : Int32) -> VbDecoder {
  let w = width.to_int()
  let h = height.to_int()
  let n = if w > 0 && h > 0 { w * h } else { 0 }
  {
    width: w,
    height: h,
    frame: Array::make(n, b'\x00'),
    prev_frame: Array::make(n, b'\x00'),
    pal: Array::make(256, 0),
    errors: 0,
  }
}

///|
pub fn VbDecoder::error_count(self : VbDecoder) -> Int {
  self.errors
}

///|
pub fn VbDecoder::flush(self : VbDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn VbDecoder::reset(self : VbDecoder) -> Unit {
  self.errors = 0
}

///|
fn vb_decode_palette(
  pal : Array[Int],
  reader : VbReader,
  data_size : Int,
) -> Unit {
  let start = reader.get_u8()
  let size = (reader.get_u8() - 1) & 0xFF
  if start + size > 255 {
    return
  }
  if size * 3 + 2 > data_size {
    return
  }
  let stop = start + size + 1
  for i in start..<stop {
    pal[i] = 0xff000000 | reader.get_be24()
  }
}

///|
fn VbDecoder::decode_framedata(
  self : VbDecoder,
  g : VbReader,
  offset : Int,
) -> Bool {
  let width = self.width
  let height = self.height
  let framesize = width * height
  let blocks = (width >> 2) * (height >> 2)
  let mut blocktypes = 0
  let mut blk2 = 0
  let mut cur_pos = 0
  let mut prev_pos = offset
  for blk in 0..<blocks {
    if (blk & 3) == 0 {
      if g.left() < 1 {
        return false
      }
      blocktypes = g.get_u8()
    }
    match blocktypes & 0xC0 {
      0x00 => {
        // Skip: copy the co-located block from the previous frame.
        for y in 0..<4 {
          let src = prev_pos + y * width
          let dst = cur_pos + y * width
          if src >= 0 && src + 4 <= framesize {
            for i in 0..<4 {
              self.frame[dst + i] = self.prev_frame[src + i]
            }
          } else {
            for i in 0..<4 {
              self.frame[dst + i] = b'\x00'
            }
          }
        }
      }
      0x40 => {
        let t = g.get_u8()
        if t == 0 {
          // Raw block.
          if g.left() < 16 {
            return false
          }
          for y in 0..<4 {
            let dst = cur_pos + y * width
            for i in 0..<4 {
              self.frame[dst + i] = g.data[g.pos + y * 4 + i]
            }
          }
          g.pos += 16
        } else {
          // Motion compensation from the previous frame.
          let x = ((t & 0xF) ^ 8) - 8
          let yy = ((t >> 4) ^ 8) - 8
          let mt = x + yy * width
          for y in 0..<4 {
            let src = prev_pos + mt + y * width
            let dst = cur_pos + y * width
            if src >= 0 && src + 4 <= framesize {
              for i in 0..<4 {
                self.frame[dst + i] = self.prev_frame[src + i]
              }
            } else {
              for i in 0..<4 {
                self.frame[dst + i] = b'\x00'
              }
            }
          }
        }
      }
      0x80 => {
        // Fill with one colour.
        let t = g.get_u8().to_byte()
        for y in 0..<4 {
          let dst = cur_pos + y * width
          for i in 0..<4 {
            self.frame[dst + i] = t
          }
        }
      }
      _ => {
        // Pattern fill.
        let t = g.get_u8()
        let pattype = t >> 6
        let base_pattern = vb_patterns[t & 0x3F]
        if pattype == 0 {
          let a = g.get_u8().to_byte()
          let b = g.get_u8().to_byte()
          let mut pattern = base_pattern
          for y in 0..<4 {
            for x in 0..<4 {
              self.frame[cur_pos + x + y * width] = if (pattern & 1) != 0 {
                b
              } else {
                a
              }
              pattern = pattern >> 1
            }
          }
        } else if pattype == 1 || pattype == 2 {
          let mut pattern = if pattype == 1 {
            base_pattern ^ 0xFFFF
          } else {
            base_pattern
          }
          let a = g.get_u8().to_byte()
          for y in 0..<4 {
            for x in 0..<4 {
              let dst = cur_pos + x + y * width
              let src = prev_pos + x + y * width
              self.frame[dst] = if (pattern & 1) != 0 &&
                src >= 0 &&
                src < framesize {
                self.prev_frame[src]
              } else {
                a
              }
              pattern = pattern >> 1
            }
          }
        } else {
          return false
        }
      }
    }
    blocktypes = blocktypes << 2
    cur_pos += 4
    prev_pos += 4
    blk2 += 1
    if blk2 == (width >> 2) {
      blk2 = 0
      cur_pos += width * 3
      prev_pos += width * 3
    }
  }
  true
}

///|
fn VbDecoder::decode_inner(self : VbDecoder, data : Bytes) -> Bytes? {
  if self.width <= 0 || self.height <= 0 || data.length() < 2 {
    return None
  }
  let reader = VbReader::new(data)
  let flags = reader.get_le16()
  let mut offset = 0
  if (flags & 0x01) != 0 {
    let i = vb_s16(reader.get_le16())
    let j = vb_s16(reader.get_le16())
    if j < -self.height || j > self.height {
      return None
    }
    offset = i + j * self.width
  }
  if (flags & 0x08) != 0 {
    let size = reader.get_le32()
    if size < 4L || size > reader.left().to_int64() + 4L {
      return None
    }
    let g = VbReader::new(data)
    g.pos = reader.pos
    if !self.decode_framedata(g, offset) {
      return None
    }
    reader.skip(size.to_int() - 4)
  }
  if (flags & 0x10) != 0 {
    let raw_size = reader.get_le32()
    let data_size = if raw_size > 2147483647L {
      2147483647
    } else if raw_size < 0L {
      0
    } else {
      raw_size.to_int()
    }
    vb_decode_palette(self.pal, reader, data_size)
  }
  let pixels = self.width * self.height
  let rgb = Array::make(pixels * 3, b'\x00')
  for i in 0..<pixels {
    let color = self.pal[self.frame[i].to_int()]
    rgb[i * 3] = ((color >> 16) & 0xFF).to_byte()
    rgb[i * 3 + 1] = ((color >> 8) & 0xFF).to_byte()
    rgb[i * 3 + 2] = (color & 0xFF).to_byte()
  }
  let old = self.frame
  self.frame = self.prev_frame
  self.prev_frame = old
  Some(Bytes::from_array(rgb))
}

///|
pub fn VbDecoder::decode(
  self : VbDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  match self.decode_inner(data) {
    Some(rgb) =>
      out.push({
        width: self.width,
        height: self.height,
        pix_fmt: "rgb24",
        data: rgb,
      })
    None => self.errors += 1
  }
  out
}
