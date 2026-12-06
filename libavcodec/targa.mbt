///|
/// Truevision Targa (TGA) image decoder and encoder: `targa.c` and
/// `targaenc.c` of libavcodec. Gray, palettized, 15/16-bit (RGB555), 24-bit
/// and 32-bit pictures, uncompressed or run-length coded, every orientation
/// and the two- and four-way interleavings.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A Targa picture: `width` x `height` pixels in the native packing of
/// `pix_fmt` (an FFmpeg pixel-format name: `gray8`, `pal8`, `rgb555le`,
/// `bgr24` or `bgra`), its rows from top to bottom. `palette` holds the 256
/// entries of a `pal8` picture as BGRA bytes, zeros otherwise.
pub(all) struct TargaImage {
  width : Int32
  height : Int32
  pix_fmt : String
  palette : Bytes
  data : Bytes
}

///|
pub fn TargaImage::width(self : TargaImage) -> Int32 {
  self.width
}

///|
pub fn TargaImage::height(self : TargaImage) -> Int32 {
  self.height
}

///|
pub fn TargaImage::pix_fmt(self : TargaImage) -> String {
  self.pix_fmt
}

///|
pub fn TargaImage::palette(self : TargaImage) -> Bytes {
  self.palette
}

///|
/// The rows one after the other, packed formats as they are stored.
pub fn TargaImage::data(self : TargaImage) -> Bytes {
  self.data
}

///|
priv suberror TargaFailure {
  TargaFailure(String)
}

///|
fn targa_bytes_per_pixel(pix_fmt : String) -> Int {
  match pix_fmt {
    "gray8" | "pal8" => 1
    "rgb555le" => 2
    "bgr24" => 3
    _ => 4
  }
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
fn targa_decode(data : Bytes) -> TargaImage raise {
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
  let rowbytes = w * targa_bytes_per_pixel(pix_fmt)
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
  TargaImage::{
    width: w,
    height: h,
    pix_fmt,
    palette: Bytes::from_array(palette),
    data: Bytes::from_array(frame),
  }
}

///|
/// Decode a Targa picture.
pub fn av_targa_decode(data : Bytes) -> Result[TargaImage, String] {
  try {
    Ok(targa_decode(data))
  } catch {
    TargaFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

///|
/// `ff_rle_count_pixels` over pixels of `bpp` bytes: the length of the run
/// of equal (or unequal) pixels at `start`, at most 127.
fn targa_rle_count(data : Bytes, start : Int, len : Int, bpp : Int, same : Bool) -> Int {
  let limit = if len < 127 { len } else { 127 }
  let mut count = 1
  let mut pos = start + bpp
  while count < limit {
    let mut equal = true
    for k in 0..<bpp {
      if data[pos - bpp + k] != data[pos + k] {
        equal = false
      }
    }
    if same != equal {
      if !same {
        // with one byte per pixel 0 1 1 0 is shorter as one raw block: go on
        if bpp == 1 && count + 1 < limit && data[pos] != data[pos + 1] {
          pos = pos + bpp
          count = count + 1
          continue
        }
        // leave all the equal pixels to the run that follows
        count = count - 1
      }
      break
    }
    pos = pos + bpp
    count = count + 1
  }
  count
}

///|
/// `ff_rle_encode` as the Targa encoder calls it: one line of `w` pixels at
/// `from` of `data`, appended to `out`; `None` when `limit` is passed.
fn targa_rle_line(
  out : Array[Byte],
  data : Bytes,
  from : Int,
  bpp : Int,
  w : Int,
  limit : Int,
) -> Result[Int, Unit] {
  let begin = out.length()
  let mut x = 0
  let mut at = from
  while x < w {
    let mut count = targa_rle_count(data, at, w - x, bpp, true)
    if count > 1 {
      if out.length() + bpp + 1 > limit {
        return Err(())
      }
      out.push(((count + 0x7F) & 0xFF).to_byte())
      for k in 0..<bpp {
        out.push(data[at + k])
      }
    } else {
      count = targa_rle_count(data, at, w - x, bpp, false)
      if out.length() + bpp * count >= limit {
        return Err(())
      }
      out.push(((count - 1) & 0xFF).to_byte())
      for k in 0..<(bpp * count) {
        out.push(data[at + k])
      }
    }
    x = x + count
    at = at + bpp * count
  }
  Ok(out.length() - begin)
}

///|
fn targa_encode(image : TargaImage, rle : Bool) -> Bytes raise {
  let w = image.width.to_int()
  let h = image.height.to_int()
  if w <= 0 || h <= 0 || w > 65535 || h > 65535 {
    raise TargaFailure("image dimensions too large")
  }
  let mut pal_bpp = 0
  let typ = match image.pix_fmt {
    "pal8" => {
      if image.palette.length() < 1024 {
        raise TargaFailure("a pal8 picture needs its palette")
      }
      pal_bpp = 24
      // a 32-bit palette only when some entry is not opaque
      for i in 0..<256 {
        if image.palette[i * 4 + 3] != b'\xFF' {
          pal_bpp = 32
          break
        }
      }
      1
    }
    "gray8" => 3
    "rgb555le" | "bgr24" | "bgra" => 2
    _ => raise TargaFailure("Pixel format not supported")
  }
  let bpp = targa_bytes_per_pixel(image.pix_fmt)
  let picsize = w * h * bpp
  // FFmpeg measures the room for the run-length coding in the whole picture
  // buffer, the palette of a `pal8` picture included
  let room = picsize + (if image.pix_fmt == "pal8" { 1024 } else { 0 })
  let data = image.data
  if data.length() < picsize {
    raise TargaFailure("the frame is shorter than the picture")
  }
  let out : Array[Byte] = []
  for _ in 0..<18 {
    out.push(0)
  }
  // the header: most fields stay zero
  out[1] = if image.pix_fmt == "pal8" { 1 } else { 0 }
  out[2] = typ.to_byte()
  if image.pix_fmt == "pal8" {
    out[6] = 1 // the palette has 256 entries
    out[7] = pal_bpp.to_byte()
  }
  out[12] = (w & 0xFF).to_byte()
  out[13] = (w >> 8).to_byte()
  out[14] = (h & 0xFF).to_byte()
  out[15] = (h >> 8).to_byte()
  out[16] = (bpp * 8).to_byte()
  // the origin is top left; the low bits give the alpha depth
  out[17] = if image.pix_fmt == "bgra" { 0x28 } else { 0x20 }
  if image.pix_fmt == "pal8" {
    for i in 0..<256 {
      out.push(image.palette[i * 4])
      out.push(image.palette[i * 4 + 1])
      out.push(image.palette[i * 4 + 2])
      if pal_bpp == 32 {
        out.push(image.palette[i * 4 + 3])
      }
    }
  }
  // run-length coding is used when it fits in the size of the plain picture
  let header_end = out.length()
  let mut coded = false
  if rle {
    let limit = out.length() + room
    coded = true
    for y in 0..<h {
      if targa_rle_line(out, data, y * w * bpp, bpp, w, limit) is Err(_) {
        coded = false
        break
      }
    }
  }
  if !coded {
    // the lines that were coded already go
    while out.length() > header_end {
      let _ = out.pop()
    }
    for k in 0..<picsize {
      out.push(data[k])
    }
  } else {
    out[2] = (out[2].to_int() | 8).to_byte()
  }
  // the footer the standard recommends
  for b in b"\x00\x00\x00\x00\x00\x00\x00\x00TRUEVISION-XFILE.\x00" {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Encode a picture as a Targa file, run-length coded when `rle` is set (the
/// default) and the coding does not make the picture larger.
pub fn av_targa_encode(image : TargaImage, rle~ : Bool = true) -> Result[Bytes, String] {
  try {
    Ok(targa_encode(image, rle))
  } catch {
    TargaFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
