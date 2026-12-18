///|
/// MoonBit port of the Microsoft RLE video decoder of FFmpeg 9.0.3
/// (`libavcodec/msrle.c` and `libavcodec/msrledec.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project, decoder by Mike Melanson.
/// Copyright (C) 2008 Konstantin Shishkov.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// FFmpeg's MSRLE decoder stores PAL8 / MONOWHITE / BGR24 frames; this port
/// keeps a packed RGB24 canvas and expands palette indices and BGR bytes as
/// it draws. The RLE decoder is shared with the TSCC/Camtasia slice in this
/// package (`msrle_decode_8_16_24_32` and `msrle_decode_pal4`).

///|
fn msrle_put_index(
  canvas : Array[Byte],
  width : Int,
  line : Int,
  col : Int,
  palette : Array[Byte],
  idx : Int,
) -> Unit {
  legacy_put_palette_pixel(canvas, (line * width + col) * 3, palette, idx)
}

///|
fn msrle_decode_pal4(
  canvas : Array[Byte],
  width : Int,
  height : Int,
  palette : Array[Byte],
  data : Bytes,
) -> Bool {
  let mut line = height - 1
  let mut pixel_ptr = 0
  let mut pos = 0
  while line >= 0 && pixel_ptr <= width {
    if pos >= data.length() {
      return false
    }
    let mut rle_code = data[pos].to_int()
    pos += 1
    let mut stream_byte = rle_code
    if rle_code == 0 {
      if pos >= data.length() {
        return false
      }
      stream_byte = data[pos].to_int()
      pos += 1
      if stream_byte == 0 {
        line -= 1
        pixel_ptr = 0
      } else if stream_byte == 1 {
        return true
      } else if stream_byte == 2 {
        if pos + 2 > data.length() {
          return false
        }
        let dx = data[pos].to_int()
        let dy = data[pos + 1].to_int()
        pos += 2
        pixel_ptr += dx
        line -= dy
      } else {
        let odd_pixel = stream_byte & 1
        rle_code = (stream_byte + 1) / 2
        let extra_byte = rle_code & 1
        if pixel_ptr + 2 * rle_code - odd_pixel > width ||
          data.length() - pos < rle_code {
          return false
        }
        let mut i = 0
        while i < rle_code {
          if pixel_ptr >= width {
            break
          }
          if pos >= data.length() {
            return false
          }
          let b = data[pos].to_int()
          pos += 1
          if line >= 0 {
            msrle_put_index(canvas, width, line, pixel_ptr, palette, b >> 4)
          }
          pixel_ptr += 1
          if i + 1 == rle_code && odd_pixel != 0 {
            break
          }
          if pixel_ptr >= width {
            break
          }
          if line >= 0 {
            msrle_put_index(canvas, width, line, pixel_ptr, palette, b & 0x0F)
          }
          pixel_ptr += 1
          i += 1
        }
        if extra_byte != 0 {
          if pos >= data.length() {
            return false
          }
          pos += 1
        }
      }
    } else {
      if pixel_ptr + rle_code > width + 1 {
        return false
      }
      if pos >= data.length() {
        return false
      }
      let b = data[pos].to_int()
      pos += 1
      let mut i = 0
      while i < rle_code {
        if pixel_ptr >= width {
          break
        }
        let idx = if (i & 1) == 0 { b >> 4 } else { b & 0x0F }
        if line >= 0 {
          msrle_put_index(canvas, width, line, pixel_ptr, palette, idx)
        }
        pixel_ptr += 1
        i += 1
      }
    }
  }
  if pos < data.length() {
    return false
  }
  true
}

///|
fn msrle_decode_8_16_24_32(
  canvas : Array[Byte],
  width : Int,
  height : Int,
  depth : Int,
  palette : Array[Byte],
  data : Bytes,
) -> Bool {
  let bytespp = depth >> 3
  let mut line = height - 1
  let mut pos_col = 0
  let mut p = 0
  while p < data.length() {
    let p1 = data[p].to_int()
    p += 1
    if p1 == 0 {
      if p >= data.length() {
        return false
      }
      let p2 = data[p].to_int()
      p += 1
      if p2 == 0 {
        line -= 1
        if line < 0 {
          if p + 2 > data.length() {
            return false
          }
          let v = (data[p].to_int() << 8) | data[p + 1].to_int()
          p += 2
          return v == 1
        }
        pos_col = 0
      } else if p2 == 1 {
        return true
      } else if p2 == 2 {
        if p + 2 > data.length() {
          return false
        }
        let dx = data[p].to_int()
        let dy = data[p + 1].to_int()
        p += 2
        line -= dy
        pos_col += dx
        if line < 0 || pos_col >= width {
          return false
        }
      } else {
        if pos_col + p2 > width {
          // FFmpeg skips 2 pixels' worth of bytes when the copy would
          // overrun the row and continues without advancing the row pointer.
          p += 2 * bytespp
          if p > data.length() {
            return false
          }
          continue
        } else if data.length() - p < p2 * bytespp {
          return false
        }
        if depth == 8 || depth == 24 {
          for _i in 0..<p2 {
            if depth == 8 {
              let idx = data[p].to_int()
              p += 1
              if line >= 0 {
                msrle_put_index(
                  canvas,
                  width,
                  line,
                  pos_col,
                  palette,
                  idx,
                )
              }
              pos_col += 1
            } else {
              let b = data[p].to_int()
              let g = data[p + 1].to_int()
              let r = data[p + 2].to_int()
              p += 3
              if line >= 0 {
                let off = (line * width + pos_col) * 3
                canvas[off] = r.to_byte()
                canvas[off + 1] = g.to_byte()
                canvas[off + 2] = b.to_byte()
              }
              pos_col += 1
            }
          }
          if depth == 8 && (p2 & 1) != 0 {
            if p >= data.length() {
              return false
            }
            p += 1
          }
        } else if depth == 16 {
          for _i in 0..<p2 {
            let color = data[p].to_int() | (data[p + 1].to_int() << 8)
            p += 2
            if line >= 0 {
              legacy_put_rgb555(canvas, (line * width + pos_col) * 3, color)
            }
            pos_col += 1
          }
        } else {
          for _i in 0..<p2 {
            let b = data[p].to_int()
            let g = data[p + 1].to_int()
            let r = data[p + 2].to_int()
            p += 4
            if line >= 0 {
              let off = (line * width + pos_col) * 3
              canvas[off] = r.to_byte()
              canvas[off + 1] = g.to_byte()
              canvas[off + 2] = b.to_byte()
            }
            pos_col += 1
          }
        }
      }
    } else {
      if pos_col + p1 > width {
        continue
      }
      if depth == 8 {
        if p >= data.length() {
          return false
        }
        let idx = data[p].to_int()
        p += 1
        for _i in 0..<p1 {
          if line >= 0 {
            msrle_put_index(canvas, width, line, pos_col, palette, idx)
          }
          pos_col += 1
        }
      } else if depth == 16 {
        if p + 2 > data.length() {
          return false
        }
        let color = data[p].to_int() | (data[p + 1].to_int() << 8)
        p += 2
        for _i in 0..<p1 {
          if line >= 0 {
            legacy_put_rgb555(canvas, (line * width + pos_col) * 3, color)
          }
          pos_col += 1
        }
      } else if depth == 24 {
        if p + 3 > data.length() {
          return false
        }
        let b = data[p].to_int()
        let g = data[p + 1].to_int()
        let r = data[p + 2].to_int()
        p += 3
        for _i in 0..<p1 {
          if line >= 0 {
            let off = (line * width + pos_col) * 3
            canvas[off] = r.to_byte()
            canvas[off + 1] = g.to_byte()
            canvas[off + 2] = b.to_byte()
          }
          pos_col += 1
        }
      } else {
        if p + 4 > data.length() {
          return false
        }
        let b = data[p].to_int()
        let g = data[p + 1].to_int()
        let r = data[p + 2].to_int()
        p += 4
        for _i in 0..<p1 {
          if line >= 0 {
            let off = (line * width + pos_col) * 3
            canvas[off] = r.to_byte()
            canvas[off + 1] = g.to_byte()
            canvas[off + 2] = b.to_byte()
          }
          pos_col += 1
        }
      }
    }
  }
  true
}

///|
/// Port of `ff_msrle_decode`: depth selects the nibble, palette-byte,
/// RGB555, BGR24 or BGR0 layout used by MSRLE and TSCC.
fn legacy_msrle_decode(
  canvas : Array[Byte],
  width : Int,
  height : Int,
  depth : Int,
  palette : Array[Byte],
  data : Bytes,
) -> Bool {
  match depth {
    4 => msrle_decode_pal4(canvas, width, height, palette, data)
    8 | 16 | 24 | 32 =>
      msrle_decode_8_16_24_32(
        canvas,
        width,
        height,
        depth,
        palette,
        data,
      )
    _ => false
  }
}

///|
/// Microsoft RLE decoder session. The canvas persists across packets, as
/// FFmpeg reuses its frame buffer for delta frames.
pub struct MsrleDecoder {
  priv width : Int
  priv height : Int
  priv bpp : Int
  priv palette : Array[Byte]
  priv canvas : Array[Byte]
  priv mut errors : Int
}

///|
pub fn MsrleDecoder::new(
  width : Int32,
  height : Int32,
  bits_per_pixel~ : Int = 8,
  palette~ : Bytes? = None,
) -> MsrleDecoder {
  let w = width
  let h = height
  {
    width: w,
    height: h,
    bpp: bits_per_pixel,
    palette: legacy_palette(palette),
    canvas: legacy_rgb24_canvas(w, h),
    errors: 0,
  }
}

///|
pub fn MsrleDecoder::error_count(self : MsrleDecoder) -> Int {
  self.errors
}

///|
pub fn MsrleDecoder::flush(self : MsrleDecoder) -> Array[LegacyFrame] {
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
  []
}

///|
pub fn MsrleDecoder::reset(self : MsrleDecoder) -> Unit {
  self.errors = 0
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
}

///|
fn MsrleDecoder::decode_uncompressed(self : MsrleDecoder, data : Bytes) -> Unit {
  let istride = ((self.width * self.bpp + 31) / 32) * 4
  for i in 0..<self.height {
    let src = (self.height - 1 - i) * istride
    if self.bpp == 4 {
      let mut j = 0
      while j < self.width - 1 {
        let b = legacy_rd8(data, src + (j >> 1))
        legacy_put_palette_pixel(
          self.canvas,
          (i * self.width + j) * 3,
          self.palette,
          b >> 4,
        )
        legacy_put_palette_pixel(
          self.canvas,
          (i * self.width + j + 1) * 3,
          self.palette,
          b & 0x0F,
        )
        j += 2
      }
      if (self.width & 1) != 0 {
        let b = legacy_rd8(data, src + (j >> 1))
        legacy_put_palette_pixel(
          self.canvas,
          (i * self.width + j) * 3,
          self.palette,
          b >> 4,
        )
      }
    } else if self.bpp == 8 {
      for x in 0..<self.width {
        let idx = legacy_rd8(data, src + x)
        legacy_put_palette_pixel(
          self.canvas,
          (i * self.width + x) * 3,
          self.palette,
          idx,
        )
      }
    } else {
      for x in 0..<self.width {
        let b = legacy_rd8(data, src + x * 3)
        let g = legacy_rd8(data, src + x * 3 + 1)
        let r = legacy_rd8(data, src + x * 3 + 2)
        let off = (i * self.width + x) * 3
        self.canvas[off] = r.to_byte()
        self.canvas[off + 1] = g.to_byte()
        self.canvas[off + 2] = b.to_byte()
      }
    }
  }
}

///|
pub fn MsrleDecoder::decode(
  self : MsrleDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  if self.width <= 0 || self.height <= 0 || data.length() < 2 ||
    (self.bpp != 4 && self.bpp != 8 && self.bpp != 24) {
    self.errors += 1
    return out
  }
  let istride = ((self.width * self.bpp + 31) / 32) * 4
  if self.height * istride == data.length() {
    self.decode_uncompressed(data)
  } else if !legacy_msrle_decode(
    self.canvas,
    self.width,
    self.height,
    self.bpp,
    self.palette,
    data,
  ) {
    self.errors += 1
    return out
  }
  out.push(
    legacy_copy_frame(self.width, self.height, self.canvas, None),
  )
  out
}
