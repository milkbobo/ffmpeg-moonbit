///|
/// Truevision Targa (TGA) image decoder: `targa.c` of libavcodec. Gray,
/// palettized, 15/16-bit (RGB555), 24-bit and 32-bit pictures, uncompressed
/// or run-length coded, every orientation and the two- and four-way
/// interleavings.
/// Copyright (c) 2006 Konstantin Shishkov
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted decoder package on 2026-12-08.

///|
priv suberror TargaFailure {
  TargaFailure(String)
}

///|
/// `advance_line`: the next line to fill and its number; a negative line ends
/// the picture. `line` is the offset of the current line in the frame,
/// `stride` may be negative (a picture stored upside down).
fn targa_advance_line(
  start : Int,
  line : Int,
  stride : Int,
  y : Int,
  h : Int,
  interleave : Int,
) -> (Int, Int) {
  let mut yy = y + interleave
  if yy >= h {
    // the next pass of the interleaving
    yy = (yy + 1) & (interleave - 1)
    if yy == 0 || yy >= h {
      return (-1, yy)
    }
    return (start + yy * stride, yy)
  }
  (line + interleave * stride, yy)
}

///|
/// `targa_decode_rle`: the packets of the picture into the lines from
/// `start`, `stride` bytes apart.
fn targa_decode_rle(
  data : Bytes,
  pos0 : Int,
  frame : Array[Byte],
  start : Int,
  w : Int,
  h : Int,
  stride : Int,
  bpp : Int,
  interleave : Int,
) -> Unit raise {
  let depth = (bpp + 1) >> 3
  let mut pos = pos0
  let mut line = start
  let mut dst = line
  let mut x = 0
  let mut y = 0
  let mut count = 0
  while dst >= 0 {
    if pos >= data.length() {
      raise TargaFailure("Ran out of data before end-of-image")
    }
    let typ = data[pos].to_int()
    pos = pos + 1
    count = (typ & 0x7F) + 1
    if (typ & 0x80) == 0 {
      // a run of single pixels
      while true {
        let n = if count < w - x { count } else { w - x }
        if data.length() - pos < n * depth {
          raise TargaFailure("Not enough data for raw RLE packet")
        }
        for k in 0..<(n * depth) {
          frame[dst + k] = data[pos + k]
        }
        pos = pos + n * depth
        count = count - n
        dst = dst + n * depth
        x = x + n
        if x == w {
          x = 0
          let (line2, y2) = targa_advance_line(start, line, stride, y, h, interleave)
          line = line2
          y = y2
          dst = line
                    if dst < 0 {
            break
          }
        }
        if count <= 0 {
          break
        }
      }
    } else {
      // one pixel repeated
      if data.length() - pos < depth {
        raise TargaFailure("Not enough data for RLE pixel")
      }
      let tmp = Array::make(depth, b'\x00')
      for k in 0..<depth {
        tmp[k] = data[pos + k]
      }
      pos = pos + depth
      while dst >= 0 && count > 0 {
        let n = if count < w - x { count } else { w - x }
        count = count - n
        x = x + n
        for _ in 0..<n {
          if dst < 0 || dst + depth > frame.length() {
            raise TargaFailure("Invalid data")
          }
          for k in 0..<depth {
            frame[dst + k] = tmp[k]
          }
          dst = dst + depth
        }
        if x == w {
          x = 0
          let (line2, y2) = targa_advance_line(start, line, stride, y, h, interleave)
          line = line2
          y = y2
          dst = line
                  }
      }
    }
  }
  if count != 0 {
    raise TargaFailure("Packet went out of bounds")
  }
}

///|
fn targa_le16(data : Bytes, at : Int) -> Int {
  data[at].to_int() | (data[at + 1].to_int() << 8)
}

///|
fn targa_decode(data : Bytes) -> @shared.TargaImage raise {
  if data.length() < 18 {
    raise TargaFailure("Not enough data to read header")
  }
  let idlen = data[0].to_int()
  let pal = data[1].to_int()
  let compr = data[2].to_int()
  let mut first_clr = targa_le16(data, 3)
  let mut colors = targa_le16(data, 5)
  let mut csize = data[7].to_int()
  let w = targa_le16(data, 12)
  let h = targa_le16(data, 14)
  let bpp = data[16].to_int()
  let flags = data[17].to_int()
  if pal == 0 && (first_clr != 0 || colors != 0 || csize != 0) {
    // the specification says to ignore the colormap fields here
    first_clr = 0
    colors = 0
    csize = 0
  }
  if data.length() - 18 < idlen + 2 * colors {
    raise TargaFailure("Not enough data to read header")
  }
  if (compr & -9) == 0 {
    // no image data
    raise TargaFailure("This Targa file holds no image")
  }
  let pix_fmt = match bpp {
    8 => if (compr & -9) == 3 { "gray8" } else { "pal8" }
    15 | 16 => "rgb555le"
    24 => "bgr24"
    32 => "bgra"
    _ => raise TargaFailure("Bit depth is not supported")
  }
  if colors != 0 && colors + first_clr > 256 {
    raise TargaFailure("Incorrect palette")
  }
  if w <= 0 || h <= 0 || w > 65536 || h > 65536 {
    raise TargaFailure("Invalid picture size")
  }
  let rowbytes = w * @shared.targa_bytes_per_pixel(pix_fmt)
  if rowbytes * h > 0x8000000 {
    raise TargaFailure("Picture is too large")
  }
  let mut pos = 18 + idlen
  let depth = (bpp + 1) >> 3
  let img_size = w * depth
  if (compr & 8) == 0 && data.length() - pos < img_size * h {
    raise TargaFailure("Not enough data available for image")
  }
  let frame = Array::make(rowbytes * h, b'\x00')
  let palette = Array::make(1024, b'\x00')
  let top_to_bottom = (flags & 0x20) != 0
  let stride = if top_to_bottom { rowbytes } else { -rowbytes }
  let start = if top_to_bottom { 0 } else { (h - 1) * rowbytes }
  let interleave = if (flags & 0x40) != 0 {
    2
  } else if (flags & 0x80) != 0 {
    4
  } else {
    1
  }
  if colors != 0 {
    let pal_sample_size = match csize {
      32 => 4
      24 => 3
      15 | 16 => 2
      _ => raise TargaFailure("Palette entry size is not supported")
    }
    let pal_size = colors * pal_sample_size
    if pix_fmt != "pal8" {
      pos = pos + pal_size
    } else {
      if data.length() - pos < pal_size {
        raise TargaFailure("Not enough data to read palette")
      }
      for t in 0..<colors {
        let at = (first_clr + t) * 4
        if pal_sample_size == 4 {
          for k in 0..<4 {
            palette[at + k] = data[pos + 4 * t + k]
          }
        } else if pal_sample_size == 3 {
          palette[at] = data[pos + 3 * t]
          palette[at + 1] = data[pos + 3 * t + 1]
          palette[at + 2] = data[pos + 3 * t + 2]
          palette[at + 3] = b'\xFF'
        } else {
          let v = targa_le16(data, pos + 2 * t)
          // RGB555 to RGB888, with the top bits repeated
          let mut c = ((v & 0x7C00) << 9) | ((v & 0x03E0) << 6) | ((v & 0x1F) << 3)
          c = c | ((c & 0xE0E0E0) >> 5)
          palette[at] = (c & 0xFF).to_byte()
          palette[at + 1] = ((c >> 8) & 0xFF).to_byte()
          palette[at + 2] = ((c >> 16) & 0xFF).to_byte()
          palette[at + 3] = b'\xFF'
        }
      }
      pos = pos + pal_size
    }
  }
  if (compr & 8) != 0 {
    targa_decode_rle(data, pos, frame, start, w, h, stride, bpp, interleave)
  } else {
    let mut line = start
    let mut y = 0
    while line >= 0 {
      for k in 0..<img_size {
        frame[line + k] = data[pos + k]
      }
      pos = pos + img_size
      let (line2, y2) = targa_advance_line(start, line, stride, y, h, interleave)
      line = line2
      y = y2
          }
  }
  if (flags & 0x10) != 0 {
    // right to left: mirror every line
    for y in 0..<h {
      let base = y * rowbytes
      for x in 0..<(w >> 1) {
        for k in 0..<depth {
          let a = base + depth * x + k
          let b = base + depth * (w - x - 1) + k
          let t = frame[a]
          frame[a] = frame[b]
          frame[b] = t
        }
      }
    }
  }
  @shared.TargaImage::{
    width: w,
    height: h,
    pix_fmt,
    palette: Bytes::from_array(palette),
    data: Bytes::from_array(frame),
  }
}

///|
/// Decode a Targa picture.
pub fn av_targa_decode(data : Bytes) -> Result[@shared.TargaImage, String] {
  try {
    Ok(targa_decode(data))
  } catch {
    TargaFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
