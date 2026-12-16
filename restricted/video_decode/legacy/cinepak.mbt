///|
/// MoonBit port of the Cinepak video decoder of FFmpeg 9.0.3
/// (`libavcodec/cinepak.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project, with the Cinepak decoder by
/// Ewald Snel and colorspace support by Rl, Aetey Global Technologies AB.
/// This port keeps the same license and notices.
///
/// Ported on 2026-12-16. Covers the 4- and 6-element codebooks, v1/v4 vector
/// chunks, strip chaining across frames, and the Sega FILM leading-byte
/// heuristic. Output is packed RGB24; indexed streams are expanded through
/// a supplied 256-entry RGB palette (or the identity greyscale ramp).

///|
priv struct CinepakStrip {
  mut x1 : Int
  mut y1 : Int
  mut x2 : Int
  mut y2 : Int
  v4 : Array[Byte]
  v1 : Array[Byte]
}

///|
fn CinepakStrip::new() -> CinepakStrip {
  {
    x1: 0,
    y1: 0,
    x2: 0,
    y2: 0,
    v4: Array::make(256 * 12, b'\x00'),
    v1: Array::make(256 * 12, b'\x00'),
  }
}

///|
/// Cinepak decoder session. The RGB canvas and strip codebooks persist across
/// frames, as in FFmpeg's decoder context.
pub struct CinepakDecoder {
  priv width : Int
  priv height : Int
  priv rounded_width : Int
  priv rounded_height : Int
  priv palette_video : Bool
  priv palette : Array[Byte]
  priv canvas : Array[Byte]
  priv strips : Array[CinepakStrip]
  priv mut sega_film_skip_bytes : Int
  priv mut errors : Int
}

///|
pub fn CinepakDecoder::new(width : Int32, height : Int32) -> CinepakDecoder {
  CinepakDecoder::new_mode(width, height, false, None)
}

///|
/// Construct the indexed variant corresponding to
/// `bits_per_coded_sample == 8`.
pub fn CinepakDecoder::new_palette(
  width : Int32,
  height : Int32,
  palette~ : Bytes? = None,
) -> CinepakDecoder {
  CinepakDecoder::new_mode(width, height, true, palette)
}

///|
fn CinepakDecoder::new_mode(
  width : Int32,
  height : Int32,
  palette_video : Bool,
  palette : Bytes?,
) -> CinepakDecoder {
  let w = width
  let h = height
  let rw = (w + 3) / 4 * 4
  let rh = (h + 3) / 4 * 4
  {
    width: w,
    height: h,
    rounded_width: rw,
    rounded_height: rh,
    palette_video,
    palette: legacy_palette(palette),
    canvas: legacy_rgb24_canvas(w, h),
    strips: Array::makei(32, fn(_i : Int) -> CinepakStrip {
      CinepakStrip::new()
    }),
    sega_film_skip_bytes: -1,
    errors: 0,
  }
}

///|
pub fn CinepakDecoder::error_count(self : CinepakDecoder) -> Int {
  self.errors
}

///|
pub fn CinepakDecoder::flush(self : CinepakDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn CinepakDecoder::reset(self : CinepakDecoder) -> Unit {
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
  for i in 0..<self.strips.length() {
    let strip = self.strips[i]
    strip.x1 = 0
    strip.y1 = 0
    strip.x2 = 0
    strip.y2 = 0
    for j in 0..<(256 * 12) {
      strip.v4[j] = b'\x00'
      strip.v1[j] = b'\x00'
    }
  }
  self.sega_film_skip_bytes = -1
  self.errors = 0
}

///|
fn CinepakDecoder::put_rgb_pixel(
  self : CinepakDecoder,
  row : Int,
  col : Int,
  r : Byte,
  g : Byte,
  b : Byte,
) -> Unit {
  if row < 0 || row >= self.height || col < 0 || col >= self.width {
    return
  }
  let off = (row * self.width + col) * 3
  self.canvas[off] = r
  self.canvas[off + 1] = g
  self.canvas[off + 2] = b
}

///|
fn CinepakDecoder::put_palette_pixel(
  self : CinepakDecoder,
  row : Int,
  col : Int,
  index : Int,
) -> Unit {
  if row < 0 || row >= self.height || col < 0 || col >= self.width {
    return
  }
  let off = (row * self.width + col) * 3
  legacy_put_palette_pixel(self.canvas, off, self.palette, index)
}

///|
fn CinepakDecoder::write_cb_rgb(
  self : CinepakDecoder,
  row : Int,
  col : Int,
  cb : Array[Byte],
  off : Int,
) -> Unit {
  self.put_rgb_pixel(row, col, cb[off], cb[off + 1], cb[off + 2])
}

///|
fn CinepakDecoder::write_cb_index(
  self : CinepakDecoder,
  row : Int,
  col : Int,
  cb : Array[Byte],
  off : Int,
) -> Unit {
  self.put_palette_pixel(row, col, cb[off].to_int())
}

///|
fn CinepakDecoder::fill_v1_color(
  self : CinepakDecoder,
  row : Int,
  col : Int,
  cb : Array[Byte],
  off : Int,
) -> Unit {
  if self.palette_video {
    let idx = cb[off].to_int()
    self.put_palette_pixel(row, col, idx)
    self.put_palette_pixel(row, col + 1, idx)
  } else {
    let r = cb[off]
    let g = cb[off + 1]
    let b = cb[off + 2]
    self.put_rgb_pixel(row, col, r, g, b)
    self.put_rgb_pixel(row, col + 1, r, g, b)
  }
}

///|
fn CinepakDecoder::write_v1_block(
  self : CinepakDecoder,
  r0 : Int,
  r1 : Int,
  r2 : Int,
  r3 : Int,
  x : Int,
  cb : Array[Byte],
  base : Int,
) -> Unit {
  // FFmpeg writes the bottom half first so a cropped row alias ends with the
  // visible top half of the block.
  self.fill_v1_color(r3, x, cb, base + 6)
  self.fill_v1_color(r3, x + 2, cb, base + 9)
  self.fill_v1_color(r2, x, cb, base + 6)
  self.fill_v1_color(r2, x + 2, cb, base + 9)
  self.fill_v1_color(r1, x, cb, base + 0)
  self.fill_v1_color(r1, x + 2, cb, base + 3)
  self.fill_v1_color(r0, x, cb, base + 0)
  self.fill_v1_color(r0, x + 2, cb, base + 3)
}

///|
fn CinepakDecoder::write_v4_pair(
  self : CinepakDecoder,
  row : Int,
  x : Int,
  cb : Array[Byte],
  base : Int,
  off : Int,
) -> Unit {
  if self.palette_video {
    self.write_cb_index(row, x, cb, base + off)
    self.write_cb_index(row, x + 1, cb, base + off + 3)
  } else {
    self.write_cb_rgb(row, x, cb, base + off)
    self.write_cb_rgb(row, x + 1, cb, base + off + 3)
  }
}

///|
fn CinepakDecoder::write_v4_row_indices(
  self : CinepakDecoder,
  row : Int,
  x : Int,
  cb2 : Array[Byte],
  b2 : Int,
  cb3 : Array[Byte],
  b3 : Int,
  off2 : Int,
  off3 : Int,
  left : Bool,
) -> Unit {
  if left {
    self.write_cb_index(row, x, cb2, b2 + off2)
    self.write_cb_index(row, x + 1, cb2, b2 + off2 + 3)
    self.write_cb_index(row, x + 2, cb3, b3 + off3)
    self.write_cb_index(row, x + 3, cb3, b3 + off3 + 3)
  } else {
    self.write_cb_index(row, x, cb2, b2 + off2)
    self.write_cb_index(row, x + 1, cb2, b2 + off2 + 3)
    self.write_cb_index(row, x + 2, cb3, b3 + off3)
    self.write_cb_index(row, x + 3, cb3, b3 + off3 + 3)
  }
}

///|
fn CinepakDecoder::write_v4_block(
  self : CinepakDecoder,
  r0 : Int,
  r1 : Int,
  r2 : Int,
  r3 : Int,
  x : Int,
  v4 : Array[Byte],
  i0 : Int,
  i1 : Int,
  i2 : Int,
  i3 : Int,
) -> Unit {
  let b0 = i0 * 12
  let b1 = i1 * 12
  let b2 = i2 * 12
  let b3 = i3 * 12
  if self.palette_video {
    self.write_v4_row_indices(r3, x, v4, b2, v4, b3, 6, 6, true)
    self.write_v4_row_indices(r2, x, v4, b2, v4, b3, 0, 0, true)
    self.write_v4_row_indices(r1, x, v4, b0, v4, b1, 6, 6, true)
    self.write_v4_row_indices(r0, x, v4, b0, v4, b1, 0, 0, true)
  } else {
    self.write_v4_pair(r3, x, v4, b2, 6)
    self.write_v4_pair(r3, x + 2, v4, b3, 6)
    self.write_v4_pair(r2, x, v4, b2, 0)
    self.write_v4_pair(r2, x + 2, v4, b3, 0)
    self.write_v4_pair(r1, x, v4, b0, 6)
    self.write_v4_pair(r1, x + 2, v4, b1, 6)
    self.write_v4_pair(r0, x, v4, b0, 0)
    self.write_v4_pair(r0, x + 2, v4, b1, 0)
  }
}

///|
fn CinepakDecoder::decode_codebook(
  self : CinepakDecoder,
  cb : Array[Byte],
  chunk_id : Int,
  data : Bytes,
  start : Int,
  end : Int,
) -> Unit {
  ignore(self)
  let n = if (chunk_id & 0x04) != 0 { 4 } else { 6 }
  let one : UInt64 = 1
  let mut flag : UInt64 = 0
  let mut mask : UInt64 = 0
  let mut pos = start
  let mut p = 0
  for _i in 0..<256 {
    if (chunk_id & 0x01) != 0 {
      mask = mask >> 1
      if mask == 0 {
        if pos + 4 > end {
          break
        }
        flag = legacy_be32u(data, pos)
        pos += 4
        mask = one << 31
      }
    }
    if (chunk_id & 0x01) == 0 || (flag & mask) != 0 {
      if pos + n > end {
        break
      }
      let base = p
      for k in 0..<4 {
        let r = legacy_rd8(data, pos)
        pos += 1
        cb[base + k * 3] = r.to_byte()
        cb[base + k * 3 + 1] = r.to_byte()
        cb[base + k * 3 + 2] = r.to_byte()
      }
      if n == 6 {
        let u = legacy_s8(legacy_rd8(data, pos))
        let v = legacy_s8(legacy_rd8(data, pos + 1))
        pos += 2
        for k in 0..<4 {
          let r = cb[base + k * 3].to_int() + v * 2
          let g = cb[base + k * 3 + 1].to_int() - (u / 2) - v
          let b = cb[base + k * 3 + 2].to_int() + u * 2
          cb[base + k * 3] = legacy_clip_u8(r)
          cb[base + k * 3 + 1] = legacy_clip_u8(g)
          cb[base + k * 3 + 2] = legacy_clip_u8(b)
        }
      }
    }
    p += 12
  }
}

///|
fn CinepakDecoder::decode_vectors(
  self : CinepakDecoder,
  strip : CinepakStrip,
  chunk_id : Int,
  data : Bytes,
  start : Int,
  end : Int,
) -> Bool {
  let one : UInt64 = 1
  let mut flag : UInt64 = 0
  let mut mask : UInt64 = 0
  let mut pos = start
  let mut y = strip.y1
  while y < strip.y2 {
    let r0 = if y < self.height { y } else { -1 }
    let r1 = if y + 1 < self.height { y + 1 } else { r0 }
    let r2 = if y + 2 < self.height { y + 2 } else { r1 }
    let r3 = if y + 3 < self.height { y + 3 } else { r2 }
    let mut x = strip.x1
    while x < strip.x2 {
      if (chunk_id & 0x01) != 0 {
        mask = mask >> 1
        if mask == 0 {
          if pos + 4 > end {
            return false
          }
          flag = legacy_be32u(data, pos)
          pos += 4
          mask = one << 31
        }
      }
      if (chunk_id & 0x01) == 0 || (flag & mask) != 0 {
        if (chunk_id & 0x02) == 0 {
          mask = mask >> 1
          if mask == 0 {
            if pos + 4 > end {
              return false
            }
            flag = legacy_be32u(data, pos)
            pos += 4
            mask = one << 31
          }
        }
        if (chunk_id & 0x02) != 0 || (flag & mask) == 0 {
          if pos >= end {
            return false
          }
          let idx = legacy_rd8(data, pos)
          pos += 1
          self.write_v1_block(
            r0, r1, r2, r3, x, strip.v1, idx * 12,
          )
        } else if (flag & mask) != 0 {
          if pos + 4 > end {
            return false
          }
          let i0 = legacy_rd8(data, pos)
          let i1 = legacy_rd8(data, pos + 1)
          let i2 = legacy_rd8(data, pos + 2)
          let i3 = legacy_rd8(data, pos + 3)
          pos += 4
          self.write_v4_block(r0, r1, r2, r3, x, strip.v4, i0, i1, i2, i3)
        }
      }
      x += 4
    }
    y += 4
  }
  true
}

///|
fn CinepakDecoder::decode_strip(
  self : CinepakDecoder,
  strip : CinepakStrip,
  data : Bytes,
  start : Int,
  end : Int,
) -> Bool {
  if strip.x2 > self.rounded_width ||
    strip.y2 > self.rounded_height ||
    strip.x1 >= strip.x2 ||
    strip.y1 >= strip.y2 ||
    strip.x1 < 0 ||
    strip.y1 < 0 {
    return false
  }
  let mut pos = start
  while pos + 4 <= end {
    let chunk_id = legacy_rd8(data, pos)
    let chunk_size = legacy_be24(data, pos + 1) - 4
    if chunk_size < 0 {
      return false
    }
    pos += 4
    let cend = if pos + chunk_size > end { end } else { pos + chunk_size }
    match chunk_id {
      0x20 | 0x21 | 0x24 | 0x25 =>
        self.decode_codebook(strip.v4, chunk_id, data, pos, cend)
      0x22 | 0x23 | 0x26 | 0x27 =>
        self.decode_codebook(strip.v1, chunk_id, data, pos, cend)
      0x30 | 0x31 | 0x32 =>
        return self.decode_vectors(strip, chunk_id, data, pos, cend)
      _ => ()
    }
    pos = cend
  }
  false
}

///|
pub fn CinepakDecoder::decode(
  self : CinepakDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  if self.width <= 0 || self.height <= 0 || data.length() < 10 {
    self.errors = self.errors + 1
    return out
  }
  let encoded_buf_size = legacy_be24(data, 1)
  let num_strips_raw = legacy_be16(data, 8)
  if num_strips_raw == 0 {
    return out
  }
  if encoded_buf_size == 0 || data.length() < encoded_buf_size {
    self.errors = self.errors + 1
    return out
  }
  if self.sega_film_skip_bytes < 0 {
    if encoded_buf_size != data.length() &&
      data.length() % encoded_buf_size != 0 {
      if data.length() >= 16 &&
        data[10].to_int() == 0xFE &&
        data[11].to_int() == 0x00 &&
        data[12].to_int() == 0x00 &&
        data[13].to_int() == 0x06 &&
        data[14].to_int() == 0x00 &&
        data[15].to_int() == 0x00 {
        self.sega_film_skip_bytes = 6
      } else {
        self.sega_film_skip_bytes = 2
      }
    } else {
      self.sega_film_skip_bytes = 0
    }
  }
  let skip = self.sega_film_skip_bytes
  if data.length() < 10 + skip + num_strips_raw * 12 {
    self.errors = self.errors + 1
    return out
  }
  if num_strips_raw > 0 {
    let hdr = 10 + skip
    let strip_size = legacy_be24(data, hdr + 1)
    if strip_size < 12 || strip_size > encoded_buf_size {
      self.errors = self.errors + 1
      return out
    }
  }
  let frame_flags = legacy_rd8(data, 0)
  let num_strips = if num_strips_raw > 32 {
    32
  } else {
    num_strips_raw
  }
  let mut pos = 10 + skip
  let mut y0 = 0
  for i in 0..<num_strips {
    if pos + 12 > data.length() {
      self.errors = self.errors + 1
      return out
    }
    let strip = self.strips[i]
    let raw_y1 = legacy_be16(data, pos + 4)
    if raw_y1 == 0 {
      strip.y1 = y0
      strip.y2 = y0 + legacy_be16(data, pos + 8)
    } else {
      strip.y1 = raw_y1
      strip.y2 = legacy_be16(data, pos + 8)
    }
    strip.x1 = legacy_be16(data, pos + 6)
    strip.x2 = legacy_be16(data, pos + 10)
    let strip_size = legacy_be24(data, pos + 1) - 12
    if strip_size < 0 {
      self.errors = self.errors + 1
      return out
    }
    pos += 12
    let end = if pos + strip_size > data.length() {
      data.length()
    } else {
      pos + strip_size
    }
    if i > 0 && (frame_flags & 0x01) == 0 {
      let prev = self.strips[i - 1]
      for j in 0..<(256 * 12) {
        strip.v4[j] = prev.v4[j]
        strip.v1[j] = prev.v1[j]
      }
    }
    if !self.decode_strip(strip, data, pos, end) {
      self.errors = self.errors + 1
      return out
    }
    pos = end
    y0 = strip.y2
  }
  out.push(
    legacy_copy_frame(self.width, self.height, self.canvas, None),
  )
  out
}
