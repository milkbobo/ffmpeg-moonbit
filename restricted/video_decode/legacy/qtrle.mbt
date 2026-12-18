///|
/// MoonBit port of the QuickTime Animation (RLE) video decoder of FFmpeg
/// 9.0.3 (`libavcodec/qtrle.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2004 The FFmpeg project, decoder by Mike Melanson. This
/// port keeps the same license and notices.
///
/// Ported on 2026-12-16. Covers 1/2/4/8 bpp indexed, 16 bpp RGB555, 24 bpp
/// RGB24 and 32 bpp ARGB RLE streams, the optional start-line header and
/// unchanged-frame duplication. Output is packed RGB24; indexed streams are
/// expanded through a supplied 256-entry RGB palette (or greyscale).

///|
priv struct QtrleReader {
  data : Bytes
  mut pos : Int
}

///|
fn QtrleReader::remaining(self : QtrleReader) -> Int {
  self.data.length() - self.pos
}

///|
fn QtrleReader::byte(self : QtrleReader) -> Int {
  if self.pos >= self.data.length() {
    return 0
  }
  let v = self.data[self.pos].to_int()
  self.pos += 1
  v
}

///|
fn QtrleReader::sbyte(self : QtrleReader) -> Int {
  legacy_s8(self.byte())
}

///|
fn QtrleReader::be16(self : QtrleReader) -> Int {
  (self.byte() << 8) | self.byte()
}

///|
fn QtrleReader::skip(self : QtrleReader, n : Int) -> Unit {
  self.pos += n
  if self.pos > self.data.length() {
    self.pos = self.data.length()
  }
}

///|
/// QuickTime Animation decoder session. The RGB canvas persists between
/// frames so skipped lines/pixels retain the previous picture.
pub struct QtrleDecoder {
  priv width : Int
  priv height : Int
  priv bpp : Int
  priv palette : Array[Byte]
  priv canvas : Array[Byte]
  priv mut has_frame : Bool
  priv mut errors : Int
}

///|
pub fn QtrleDecoder::new(
  width : Int32,
  height : Int32,
  bits_per_pixel~ : Int = 24,
  palette~ : Bytes? = None,
) -> QtrleDecoder {
  let w = width
  let h = height
  {
    width: w,
    height: h,
    bpp: bits_per_pixel,
    palette: legacy_palette(palette),
    canvas: legacy_rgb24_canvas(w, h),
    has_frame: false,
    errors: 0,
  }
}

///|
pub fn QtrleDecoder::error_count(self : QtrleDecoder) -> Int {
  self.errors
}

///|
pub fn QtrleDecoder::flush(self : QtrleDecoder) -> Array[LegacyFrame] {
  self.has_frame = false
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
  []
}

///|
pub fn QtrleDecoder::reset(self : QtrleDecoder) -> Unit {
  self.has_frame = false
  self.errors = 0
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
}

///|
fn QtrleDecoder::set_index(self : QtrleDecoder, pixel : Int, index : Int) -> Unit {
  legacy_put_palette_pixel(self.canvas, pixel * 3, self.palette, index)
}

///|
fn QtrleDecoder::set_rgb(
  self : QtrleDecoder,
  pixel : Int,
  r : Int,
  g : Int,
  b : Int,
) -> Unit {
  let off = pixel * 3
  self.canvas[off] = legacy_clip_u8(r)
  self.canvas[off + 1] = legacy_clip_u8(g)
  self.canvas[off + 2] = legacy_clip_u8(b)
}

///|
fn QtrleDecoder::set_rgb555(self : QtrleDecoder, pixel : Int, color : Int) -> Unit {
  legacy_put_rgb555(self.canvas, pixel * 3, color)
}

///|
fn QtrleDecoder::decode_1bpp(
  self : QtrleDecoder,
  r : QtrleReader,
  row_ptr : Int,
  lines_to_change : Int,
) -> Bool {
  let stride = self.width
  let limit = self.width * self.height
  let mut row = row_ptr - stride
  let mut pixel_ptr = row
  let mut lines = lines_to_change + 1
  while lines > 0 {
    if r.remaining() < 2 {
      return false
    }
    let skip = r.byte()
    let rle_code = r.sbyte()
    if rle_code == 0 {
      break
    }
    if (skip & 0x80) != 0 {
      lines -= 1
      row += stride
      pixel_ptr = row + 2 * 8 * (skip & 0x7F)
    } else {
      pixel_ptr += 2 * 8 * skip
    }
    if pixel_ptr < 0 || pixel_ptr > limit {
      return false
    }
    if rle_code == -1 {
      continue
    }
    if rle_code < 0 {
      let count = -rle_code
      if r.remaining() < 2 {
        return false
      }
      let pi0 = r.byte()
      let pi1 = r.byte()
      if pixel_ptr + count * 16 > limit {
        return false
      }
      for _ in 0..<count {
        for bit in 0..<8 {
          self.set_index(pixel_ptr, (pi0 >> (7 - bit)) & 1)
          pixel_ptr += 1
        }
        for bit in 0..<8 {
          self.set_index(pixel_ptr, (pi1 >> (7 - bit)) & 1)
          pixel_ptr += 1
        }
      }
    } else {
      let count = rle_code * 2
      if pixel_ptr + count * 8 > limit {
        return false
      }
      for _ in 0..<count {
        if r.remaining() < 1 {
          return false
        }
        let x = r.byte()
        for bit in 0..<8 {
          self.set_index(pixel_ptr, (x >> (7 - bit)) & 1)
          pixel_ptr += 1
        }
      }
    }
  }
  true
}

///|
fn QtrleDecoder::decode_2n4bpp(
  self : QtrleDecoder,
  r : QtrleReader,
  row_ptr : Int,
  lines_to_change : Int,
  bpp : Int,
) -> Bool {
  let stride = self.width
  let limit = self.width * self.height
  let num_pixels = if bpp == 4 { 8 } else { 16 }
  let mask = (1 << bpp) - 1
  let mut row = row_ptr
  let mut lines = lines_to_change
  while lines > 0 {
    lines -= 1
    if r.remaining() < 1 {
      return false
    }
    let mut pixel_ptr = row + num_pixels * (r.byte() - 1)
    if pixel_ptr < 0 || pixel_ptr > limit {
      return false
    }
    while true {
      if r.remaining() < 1 {
        return false
      }
      let code = r.sbyte()
      if code == -1 {
        break
      }
      if r.remaining() < 1 {
        return false
      }
      if code == 0 {
        let skip = r.byte()
        pixel_ptr += num_pixels * (skip - 1)
        if pixel_ptr < 0 || pixel_ptr > limit {
          return false
        }
      } else if code < 0 {
        let count = -code
        if r.remaining() < 4 {
          return false
        }
        let pi = Array::make(num_pixels, 0)
        let step_mask = (num_pixels >> 2) - 1
        for k in 0..<num_pixels {
          let i = num_pixels - 1 - k
          let shift = (i * bpp) & 7
          let peek = r.data[r.pos].to_int()
          pi[num_pixels - 1 - i] = (peek >> shift) & mask
          if (i & step_mask) == 0 {
            r.skip(1)
          }
        }
        if pixel_ptr + count * num_pixels > limit {
          return false
        }
        for _ in 0..<count {
          for j in 0..<num_pixels {
            self.set_index(pixel_ptr, pi[j])
            pixel_ptr += 1
          }
        }
      } else {
        let count = code * 4
        if pixel_ptr + count * (num_pixels >> 2) > limit {
          return false
        }
        for _ in 0..<count {
          if r.remaining() < 1 {
            return false
          }
          let x = r.byte()
          if bpp == 4 {
            self.set_index(pixel_ptr, (x >> 4) & 0x0F)
            pixel_ptr += 1
            self.set_index(pixel_ptr, x & 0x0F)
            pixel_ptr += 1
          } else {
            self.set_index(pixel_ptr, (x >> 6) & 0x03)
            pixel_ptr += 1
            self.set_index(pixel_ptr, (x >> 4) & 0x03)
            pixel_ptr += 1
            self.set_index(pixel_ptr, (x >> 2) & 0x03)
            pixel_ptr += 1
            self.set_index(pixel_ptr, x & 0x03)
            pixel_ptr += 1
          }
        }
      }
    }
    row += stride
  }
  true
}

///|
fn QtrleDecoder::decode_8bpp(
  self : QtrleDecoder,
  r : QtrleReader,
  row_ptr : Int,
  lines_to_change : Int,
) -> Bool {
  let stride = self.width
  let limit = self.width * self.height
  let mut row = row_ptr
  let mut lines = lines_to_change
  while lines > 0 {
    lines -= 1
    if r.remaining() < 1 {
      return false
    }
    let mut pixel_ptr = row + 4 * (r.byte() - 1)
    if pixel_ptr < 0 || pixel_ptr > limit {
      return false
    }
    while true {
      if r.remaining() < 1 {
        return false
      }
      let code = r.sbyte()
      if code == -1 {
        break
      }
      if r.remaining() < 1 {
        return false
      }
      if code == 0 {
        let skip = r.byte()
        pixel_ptr += 4 * (skip - 1)
        if pixel_ptr < 0 || pixel_ptr > limit {
          return false
        }
      } else if code < 0 {
        let count = -code
        if r.remaining() < 4 {
          return false
        }
        let pi1 = r.byte()
        let pi2 = r.byte()
        let pi3 = r.byte()
        let pi4 = r.byte()
        if pixel_ptr + count * 4 > limit {
          return false
        }
        for _ in 0..<count {
          self.set_index(pixel_ptr, pi1)
          pixel_ptr += 1
          self.set_index(pixel_ptr, pi2)
          pixel_ptr += 1
          self.set_index(pixel_ptr, pi3)
          pixel_ptr += 1
          self.set_index(pixel_ptr, pi4)
          pixel_ptr += 1
        }
      } else {
        let count = code * 4
        if pixel_ptr + count > limit {
          return false
        }
        if r.remaining() < count {
          return false
        }
        for _ in 0..<count {
          self.set_index(pixel_ptr, r.byte())
          pixel_ptr += 1
        }
      }
    }
    row += stride
  }
  true
}

///|
fn QtrleDecoder::decode_16bpp(
  self : QtrleDecoder,
  r : QtrleReader,
  row_ptr : Int,
  lines_to_change : Int,
) -> Bool {
  let stride = self.width
  let limit = self.width * self.height
  let mut row = row_ptr
  let mut lines = lines_to_change
  while lines > 0 {
    lines -= 1
    if r.remaining() < 1 {
      return false
    }
    let mut pixel_ptr = row + (r.byte() - 1)
    if pixel_ptr < 0 || pixel_ptr > limit {
      return false
    }
    while true {
      if r.remaining() < 1 {
        return false
      }
      let code = r.sbyte()
      if code == -1 {
        break
      }
      if r.remaining() < 1 {
        return false
      }
      if code == 0 {
        let skip = r.byte()
        pixel_ptr += skip - 1
        if pixel_ptr < 0 || pixel_ptr > limit {
          return false
        }
      } else if code < 0 {
        let count = -code
        if r.remaining() < 2 {
          return false
        }
        let color = r.be16()
        if pixel_ptr + count > limit {
          return false
        }
        for _ in 0..<count {
          self.set_rgb555(pixel_ptr, color)
          pixel_ptr += 1
        }
      } else {
        let count = code
        if pixel_ptr + count > limit {
          return false
        }
        for _ in 0..<count {
          if r.remaining() < 2 {
            return false
          }
          let color = r.be16()
          self.set_rgb555(pixel_ptr, color)
          pixel_ptr += 1
        }
      }
    }
    row += stride
  }
  true
}

///|
fn QtrleDecoder::decode_24bpp(
  self : QtrleDecoder,
  r : QtrleReader,
  row_ptr : Int,
  lines_to_change : Int,
) -> Bool {
  let stride = self.width
  let limit = self.width * self.height
  let mut row = row_ptr
  let mut lines = lines_to_change
  while lines > 0 {
    lines -= 1
    if r.remaining() < 1 {
      return false
    }
    let mut pixel_ptr = row + (r.byte() - 1)
    if pixel_ptr < 0 || pixel_ptr > limit {
      return false
    }
    while true {
      if r.remaining() < 1 {
        return false
      }
      let code = r.sbyte()
      if code == -1 {
        break
      }
      if r.remaining() < 1 {
        return false
      }
      if code == 0 {
        let skip = r.byte()
        pixel_ptr += skip - 1
        if pixel_ptr < 0 || pixel_ptr > limit {
          return false
        }
      } else if code < 0 {
        let count = -code
        if r.remaining() < 3 {
          return false
        }
        let red = r.byte()
        let green = r.byte()
        let blue = r.byte()
        if pixel_ptr + count > limit {
          return false
        }
        for _ in 0..<count {
          self.set_rgb(pixel_ptr, red, green, blue)
          pixel_ptr += 1
        }
      } else {
        let count = code
        if pixel_ptr + count > limit {
          return false
        }
        for _ in 0..<count {
          if r.remaining() < 3 {
            return false
          }
          let red = r.byte()
          let green = r.byte()
          let blue = r.byte()
          self.set_rgb(pixel_ptr, red, green, blue)
          pixel_ptr += 1
        }
      }
    }
    row += stride
  }
  true
}

///|
fn QtrleDecoder::decode_32bpp(
  self : QtrleDecoder,
  r : QtrleReader,
  row_ptr : Int,
  lines_to_change : Int,
) -> Bool {
  let stride = self.width
  let limit = self.width * self.height
  let mut row = row_ptr
  let mut lines = lines_to_change
  while lines > 0 {
    lines -= 1
    if r.remaining() < 1 {
      return false
    }
    let mut pixel_ptr = row + (r.byte() - 1)
    if pixel_ptr < 0 || pixel_ptr > limit {
      return false
    }
    while true {
      if r.remaining() < 1 {
        return false
      }
      let code = r.sbyte()
      if code == -1 {
        break
      }
      if r.remaining() < 1 {
        return false
      }
      if code == 0 {
        let skip = r.byte()
        pixel_ptr += skip - 1
        if pixel_ptr < 0 || pixel_ptr > limit {
          return false
        }
      } else if code < 0 {
        let count = -code
        if r.remaining() < 4 {
          return false
        }
        ignore(r.byte())
        let red = r.byte()
        let green = r.byte()
        let blue = r.byte()
        if pixel_ptr + count > limit {
          return false
        }
        for _ in 0..<count {
          self.set_rgb(pixel_ptr, red, green, blue)
          pixel_ptr += 1
        }
      } else {
        let count = code
        if pixel_ptr + count > limit {
          return false
        }
        for _ in 0..<count {
          if r.remaining() < 4 {
            return false
          }
          ignore(r.byte())
          let red = r.byte()
          let green = r.byte()
          let blue = r.byte()
          self.set_rgb(pixel_ptr, red, green, blue)
          pixel_ptr += 1
        }
      }
    }
    row += stride
  }
  true
}

///|
pub fn QtrleDecoder::decode(
  self : QtrleDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  if self.width <= 0 || self.height <= 0 {
    self.errors = self.errors + 1
    return out
  }
  let mut duplicate = false
  if data.length() < 8 {
    duplicate = true
  }
  let mut start_line = 0
  let mut height = self.height
  let mut payload_start = 0
  if !duplicate {
    let size = (legacy_be32u(data, 0) & 0x3FFFFFFF).to_int()
    if size > data.length() {
      self.errors = self.errors + 1
      return out
    }
    let header = legacy_be16(data, 4)
    payload_start = 6
    if (header & 0x0008) != 0 {
      if data.length() < 14 {
        duplicate = true
      } else {
        start_line = legacy_be16(data, 6)
        height = legacy_be16(data, 10)
        payload_start = 14
        if height > self.height - start_line {
          duplicate = true
        }
      }
    }
  }
  if duplicate {
    if !self.has_frame {
      self.errors = self.errors + 1
      return out
    }
    out.push(legacy_copy_frame(self.width, self.height, self.canvas, None))
    return out
  }
  if start_line < 0 || start_line > self.height || height < 0 {
    self.errors = self.errors + 1
    return out
  }
  let r : QtrleReader = { data: data, pos: payload_start }
  let row_ptr = start_line * self.width
  let ok = match self.bpp {
    1 | 33 => self.decode_1bpp(r, row_ptr, height)
    2 | 34 => self.decode_2n4bpp(r, row_ptr, height, 2)
    4 | 36 => self.decode_2n4bpp(r, row_ptr, height, 4)
    8 | 40 => self.decode_8bpp(r, row_ptr, height)
    16 => self.decode_16bpp(r, row_ptr, height)
    24 => self.decode_24bpp(r, row_ptr, height)
    32 => self.decode_32bpp(r, row_ptr, height)
    _ => false
  }
  if !ok {
    self.errors = self.errors + 1
  }
  self.has_frame = true
  out.push(legacy_copy_frame(self.width, self.height, self.canvas, None))
  out
}
