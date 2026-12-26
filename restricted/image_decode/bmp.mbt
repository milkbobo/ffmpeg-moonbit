///|
/// BMP (Windows and OS/2 bitmap) decoder: `bmp.c` and the run-length part
/// `msrledec.c` of libavcodec.
/// Copyright (c) 2005 Mans Rullgard
/// Copyright (C) 2008 Konstantin Shishkov
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted decoder package on 2026-12-08.

///|
fn bmp_le16(d : Bytes, at : Int) -> Int {
  d[at].to_int() | (d[at + 1].to_int() << 8)
}

///|
fn bmp_le32(d : Bytes, at : Int) -> Int64 {
  bmp_le16(d, at).to_int64() | ((bmp_le16(d, at + 2) << 16).to_int64())
}

///|
/// A 32-bit little-endian value read as a signed `int`.
fn bmp_s32(d : Bytes, at : Int) -> Int {
  let v = bmp_le32(d, at)
  if v >= 0x80000000L {
    (v - 0x100000000L).to_int()
  } else {
    v.to_int()
  }
}

///|
/// The number of bytes one pixel of a format takes.
fn bmp_bytes_per_pixel(pix_fmt : String) -> Int32 {
  match pix_fmt {
    "bgr24" => 3
    "rgb565le" | "rgb555le" | "rgb444le" => 2
    "pal8" | "gray8" => 1
    _ => 4
  }
}

///|
/// `bmp_decode_frame`
pub fn av_bmp_decode(data : Bytes) -> Result[@shared.BmpImage, String] {
  let invalid = "Invalid data found when processing input"
  if data.length() < 14 || data[0] != b'B' || data[1] != b'M' {
    return Err(invalid)
  }
  let buf_size = data.length()
  let mut fsize = bmp_le32(data, 2)
  if buf_size.to_int64() < fsize {
    // not enough data: decode anyway
    fsize = buf_size.to_int64()
  }
  let hsize = bmp_le32(data, 10)
  let ihsize = bmp_le32(data, 14)
  if ihsize + 14L > hsize {
    return Err("invalid header size")
  }
  // some files give the size of the headers only
  if fsize == 14L || fsize == ihsize + 14L {
    fsize = (buf_size - 2).to_int64()
  }
  if fsize <= hsize {
    return Err("Declared file size is less than header size")
  }
  let hsize = hsize.to_int()
  let ihsize = ihsize.to_int()
  let (width, height, header_at) = match ihsize {
    12 => (bmp_le16(data, 18), bmp_le16(data, 20), 22)
    40 | 56 | 64 | 108 | 124 => (bmp_s32(data, 18), bmp_s32(data, 22), 26)
    _ => return Err("Information header size not supported")
  }
  let mut at = header_at
  if bmp_le16(data, at) != 1 {
    return Err("invalid BMP header")
  }
  let depth = bmp_le16(data, at + 2)
  at = at + 4
  let comp = if ihsize >= 40 {
    let c = bmp_le32(data, at)
    at = at + 4
    c
  } else {
    @shared.BMP_RGB
  }
  if comp != @shared.BMP_RGB &&
    comp != @shared.BMP_BITFIELDS &&
    comp != @shared.BMP_RLE4 &&
    comp != @shared.BMP_RLE8 {
    return Err("BMP coding not supported")
  }
  let rgb = [0L, 0L, 0L]
  let mut alpha = 0L
  if comp == @shared.BMP_BITFIELDS {
    at = at + 20
    rgb[0] = bmp_le32(data, at)
    rgb[1] = bmp_le32(data, at + 4)
    rgb[2] = bmp_le32(data, at + 8)
    if ihsize > 40 {
      alpha = bmp_le32(data, at + 12)
    }
  }
  let top_down = height < 0
  let abs_height = if top_down { -height } else { height }
  if width <= 0 || abs_height <= 0 {
    return Err(invalid)
  }
  let pal_entries = hsize - ihsize - 14
  let pix_fmt = match depth {
    32 =>
      if comp == @shared.BMP_BITFIELDS {
        if rgb[0] == 0xFF000000L && rgb[1] == 0x00FF0000L && rgb[2] == 0x0000FF00L {
          if alpha != 0L { "abgr" } else { "0bgr" }
        } else if rgb[0] == 0x00FF0000L && rgb[1] == 0x0000FF00L && rgb[2] == 0x000000FFL {
          if alpha != 0L { "bgra" } else { "bgr0" }
        } else if rgb[0] == 0x0000FF00L && rgb[1] == 0x00FF0000L && rgb[2] == 0xFF000000L {
          if alpha != 0L { "argb" } else { "0rgb" }
        } else if rgb[0] == 0x000000FFL && rgb[1] == 0x0000FF00L && rgb[2] == 0x00FF0000L {
          if alpha != 0L { "rgba" } else { "rgb0" }
        } else {
          return Err("Unknown bitfields")
        }
      } else {
        "bgra"
      }
    24 => "bgr24"
    16 =>
      if comp == @shared.BMP_RGB {
        "rgb555le"
      } else if rgb[0] == 0xF800 && rgb[1] == 0x07E0 && rgb[2] == 0x001F {
        "rgb565le"
      } else if rgb[0] == 0x7C00 && rgb[1] == 0x03E0 && rgb[2] == 0x001F {
        "rgb555le"
      } else if rgb[0] == 0x0F00 && rgb[1] == 0x00F0 && rgb[2] == 0x000F {
        "rgb444le"
      } else {
        return Err("Unknown bitfields")
      }
    8 => if pal_entries > 0 { "pal8" } else { "gray8" }
    1 | 4 =>
      if pal_entries > 0 {
        "pal8"
      } else {
        return Err("Unknown palette")
      }
    _ => return Err("depth not supported")
  }
  let stride = width * bmp_bytes_per_pixel(pix_fmt)
  // the line size in the file is a multiple of four
  let dsize = buf_size - hsize
  let rle = comp == @shared.BMP_RLE4 || comp == @shared.BMP_RLE8
  let mut n = (((width * depth + 31) / 8) & -4)
  if n * abs_height > dsize && !rle {
    n = (width * depth + 7) / 8
    if n * abs_height > dsize {
      return Err("not enough data")
    }
  }
  let out : Array[Byte] = []
  out.resize(abs_height * stride, b'\x00')
  // the palette
  let palette : Array[Byte] = []
  if pix_fmt == "pal8" {
    let mut colors = 1 << depth
    if ihsize >= 36 {
      let t = bmp_s32(data, 46)
      if t >= 0 && t <= (1 << depth) && t != 0 {
        colors = t
      }
    } else {
      colors = if pal_entries / 3 < 256 { pal_entries / 3 } else { 256 }
    }
    if pal_entries < colors * 4 {
      if pal_entries < colors * 3 {
        return Err("palette doesn't fit in packet")
      }
      for i in 0..<colors {
        let v = bmp_le16(data, 14 + ihsize + i * 3) |
          (data[14 + ihsize + i * 3 + 2].to_int() << 16)
        palette.push((v >> 16).to_byte())
        palette.push(((v >> 8) & 0xff).to_byte())
        palette.push((v & 0xff).to_byte())
        palette.push(0xff)
      }
    } else {
      for i in 0..<colors {
        let v = bmp_le32(data, 14 + ihsize + i * 4)
        palette.push((v >> 16).to_byte())
        palette.push(((v >> 8) & 0xff).to_byte())
        palette.push((v & 0xff).to_byte())
        // the alpha is always opaque, whatever the reserved byte holds
        palette.push(0xff)
      }
    }
  }
  while palette.length() < 1024 {
    palette.push(0)
  }
  if rle {
    // the run-length stream gives the rows from the bottom up, except a
    // top-down 8-bit one, which FFmpeg reads from the top
    let stream_top_down = comp == @shared.BMP_RLE8 && top_down
    match bmp_msrle_decode(data, hsize, depth, out, stride, width, abs_height, stream_top_down) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  } else if depth == 1 || depth == 4 {
    for i in 0..<abs_height {
      let row = if top_down { i } else { abs_height - 1 - i }
      for j in 0..<width {
        let byte = data[hsize + i * n + (j * depth / 8)].to_int()
        let shift = if depth == 1 {
          7 - (j & 7)
        } else if (j & 1) == 0 {
          4
        } else {
          0
        }
        out[row * stride + j] = ((byte >> shift) & ((1 << depth) - 1)).to_byte()
      }
    }
  } else {
    for i in 0..<abs_height {
      let row = if top_down { i } else { abs_height - 1 - i }
      let copy = if n < stride { n } else { stride }
      for j in 0..<copy {
        out[row * stride + j] = data[hsize + i * n + j]
      }
    }
  }
  // an unpadded 32-bit picture without any alpha is opaque
  let pix_fmt = if pix_fmt == "bgra" {
    let mut any_alpha = false
    for i in 0..<out.length() {
      if i % 4 == 3 && out[i] != 0 {
        any_alpha = true
        break
      }
    }
    if any_alpha {
      "bgra"
    } else {
      "bgr0"
    }
  } else {
    pix_fmt
  }
  Ok(@shared.BmpImage::{
    width,
    height: abs_height,
    pix_fmt,
    bytes_per_row: stride,
    pixels: Bytes::from_array(out),
    palette: Bytes::from_array(palette),
  })
}

///|
/// A byte of the stream at `pos` (0 past the end, which does not move).
priv struct BmpRleCursor {
  data : Bytes
  mut pos : Int
}

///|
fn BmpRleCursor::get(self : BmpRleCursor) -> Int {
  if self.pos < self.data.length() {
    let v = self.data[self.pos].to_int()
    self.pos = self.pos + 1
    v
  } else {
    0
  }
}

///|
fn BmpRleCursor::left(self : BmpRleCursor) -> Int {
  self.data.length() - self.pos
}

///|
fn BmpRleCursor::skip(self : BmpRleCursor, n : Int) -> Unit {
  self.pos = if self.pos + n > self.data.length() {
    self.data.length()
  } else {
    self.pos + n
  }
}

///|
/// `ff_msrle_decode` over the stream from `from`. The rows are written the
/// way FFmpeg stores them: from the bottom up, or from the top for a
/// top-down 8-bit stream.
fn bmp_msrle_decode(
  data : Bytes,
  from : Int,
  depth : Int,
  out : Array[Byte],
  stride : Int,
  width : Int,
  height : Int,
  top_down : Bool,
) -> Result[Unit, String] {
  if depth == 4 {
    return bmp_msrle4(data, from, out, stride, width, height)
  }
  let bpp = depth >> 3
  let cur : BmpRleCursor = { data, pos: from }
  // the row of the stream being written, and the picture row it goes to
  let mut line = height - 1
  let mut out_at = 0
  // the picture row the stream row `line` goes to
  let mut row = 0
  while cur.left() > 0 {
    let p1 = cur.get()
    if p1 == 0 {
      // escape code
      let p2 = cur.get()
      if p2 == 0 {
        // end of line
        line = line - 1
        if line < 0 {
          let marker = (cur.get() << 8) | cur.get()
          if marker == 1 {
            return Ok(())
          }
          return Err("Next line is beyond picture bounds")
        }
        out_at = 0
        continue
      } else if p2 == 1 {
        // end of picture
        return Ok(())
      } else if p2 == 2 {
        // skip
        let dx = cur.get()
        let dy = cur.get()
        line = line - dy
        out_at = out_at + dx * bpp
        if line < 0 || out_at / bpp >= width {
          return Err("Skip beyond picture bounds")
        }
        continue
      }
      // absolute run
      if out_at + p2 * bpp > stride {
        cur.skip(2 * bpp)
        continue
      } else if cur.left() < p2 * bpp {
        return Err("bytestream overrun")
      }
      row = if top_down { height - 1 - line } else { line }
      for i in 0..<(p2 * bpp) {
        if cur.pos < data.length() {
          out[row * stride + out_at + i] = data[cur.pos]
        }
        cur.pos = cur.pos + 1
      }
      out_at = out_at + p2 * bpp
      if depth == 8 && (p2 & 1) == 1 {
        cur.skip(1)
      }
    } else {
      // a run of equal pixels
      if out_at + p1 * bpp > stride {
        continue
      }
      row = if top_down { height - 1 - line } else { line }
      let pixel : Array[Byte] = []
      for _i in 0..<bpp {
        pixel.push(cur.get().to_byte())
      }
      for i in 0..<p1 {
        for b in 0..<bpp {
          out[row * stride + out_at + i * bpp + b] = pixel[b]
        }
      }
      out_at = out_at + p1 * bpp
    }
  }
  // no end-of-picture code: FFmpeg only warns
  Ok(())
}

///|
/// `msrle_decode_pal4`
fn bmp_msrle4(
  data : Bytes,
  from : Int,
  out : Array[Byte],
  stride : Int,
  width : Int,
  height : Int,
) -> Result[Unit, String] {
  let cur : BmpRleCursor = { data, pos: from }
  let mut pixel_ptr = 0
  let mut line = height - 1
  while line >= 0 && pixel_ptr <= width {
    if cur.left() <= 0 {
      return Err("MS RLE: bytestream overrun")
    }
    let stream_byte = cur.get()
    if stream_byte == 0 {
      let code = cur.get()
      if code == 0 {
        line = line - 1
        pixel_ptr = 0
      } else if code == 1 {
        return Ok(())
      } else if code == 2 {
        pixel_ptr = pixel_ptr + cur.get()
        line = line - cur.get()
      } else {
        // absolute run of 4-bit pixels
        let odd_pixel = code & 1
        let rle_code = (code + 1) / 2
        let extra_byte = rle_code & 1
        if pixel_ptr + 2 * rle_code - odd_pixel > width || cur.left() < rle_code {
          return Err("MS RLE: out of bounds (copy)")
        }
        for i in 0..<rle_code {
          if pixel_ptr >= width {
            break
          }
          let b = cur.get()
          out[line * stride + pixel_ptr] = (b >> 4).to_byte()
          pixel_ptr = pixel_ptr + 1
          if i + 1 == rle_code && odd_pixel == 1 {
            break
          }
          if pixel_ptr >= width {
            break
          }
          out[line * stride + pixel_ptr] = (b & 0x0F).to_byte()
          pixel_ptr = pixel_ptr + 1
        }
        if extra_byte == 1 {
          cur.skip(1)
        }
      }
    } else {
      // a run of equal pixels
      if pixel_ptr + stream_byte > width + 1 {
        return Err("MS RLE: out of bounds (run)")
      }
      let b = cur.get()
      for i in 0..<stream_byte {
        if pixel_ptr >= width {
          break
        }
        out[line * stride + pixel_ptr] =
          (if (i & 1) == 0 { b >> 4 } else { b & 0x0F }).to_byte()
        pixel_ptr = pixel_ptr + 1
      }
    }
  }
  if cur.left() > 0 {
    return Err("MS RLE: ended frame decode with bytes left over")
  }
  Ok(())
}
