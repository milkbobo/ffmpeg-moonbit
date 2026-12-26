///|
/// The GIF encoder (`gif.c` of libavcodec, `lzwenc.c`, and the `gif` muxer):
/// a stream of palette (`pal8`) pictures, each with a 256-entry palette of
/// 0xAARRGGBB values.
/// Copyright (c) 2000 Fabrice Bellard
/// Copyright (c) 2002 Francois Revol
/// Copyright (c) 2006 Baptiste Coudurier
/// Copyright (c) 2018 Bjorn Roche
/// Copyright (c) 2018 Paul B Mahol
/// Copyright (c) 2007 Bartlomiej Wolowiec
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted encoder package on 2026-12-08.

///|
const GIF_DEFAULT_TRANSPARENCY_INDEX : Int = 0x1f

///|
/// One pass of GIF encoding. `offsetting` crops each picture to the part
/// that differs from the previous one; `transdiff` also marks the pixels
/// that did not change as transparent. Both are on in FFmpeg by default.
pub struct GifEncoder {
  width : Int
  height : Int
  offsetting : Bool
  transdiff : Bool
  /// the pixel aspect byte of the header (`num * 64 / den - 15`, 0 for none)
  aspect : Int
  /// NETSCAPE loop count: 0 loops for ever, -1 writes no extension
  loops : Int
  mut started : Bool
  /// the palette of the first picture, and the transparent entry of it
  mut palette : Array[Int]
  mut palette_loaded : Bool
  mut transparent_index : Int
  mut last_frame : Array[Byte]
}

///|
pub fn gif_encoder_new(
  width : Int32,
  height : Int32,
  offsetting~ : Bool = true,
  transdiff~ : Bool = true,
  aspect~ : Int32 = 0,
  loops~ : Int32 = 0,
) -> Result[GifEncoder, String] {
  if width <= 0 || height <= 0 || width > 65535 || height > 65535 {
    return Err("EINVAL: GIF does not support resolutions above 65535x65535")
  }
  Ok({
    width: width.to_int(),
    height: height.to_int(),
    offsetting,
    transdiff,
    aspect: aspect.to_int(),
    loops: loops.to_int(),
    started: false,
    palette: Array::make(256, 0),
    palette_loaded: false,
    transparent_index: -1,
    last_frame: [],
  })
}

///|
/// `get_palette_transparency_index`: the entry with the smallest alpha, when
/// that is below 128, else -1.
fn gif_palette_transparency(palette : Array[Int]?) -> Int {
  let pal = match palette {
    Some(p) => p
    None => return -1
  }
  let mut index = -1
  let mut smallest = 0xff
  for i in 0..<256 {
    let alpha = (pal[i] >> 24) & 0xff
    if alpha < smallest {
      smallest = alpha
      index = i
    }
  }
  if smallest < 128 {
    index
  } else {
    -1
  }
}

///|
/// `shrink_palette`: the distinct colors in order of first appearance, with
/// the map from the old entries to the new ones. Returns the count.
fn gif_shrink_palette(
  src : Array[Int],
  map : Array[Int],
  dst : Array[Int],
) -> Int {
  let mut count = 0
  for i in 0..<256 {
    let mut seen = false
    for c in 0..<count {
      if src[i] == dst[c] {
        seen = true
        break
      }
    }
    if !seen {
      dst[count] = src[i]
      map[i] = count
      count = count + 1
    }
  }
  count
}

///|
fn gif_put_byte(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xff).to_byte())
}

///|
fn gif_put_le16(out : Array[Byte], v : Int) -> Unit {
  gif_put_byte(out, v)
  gif_put_byte(out, v >> 8)
}

///|
fn gif_put_be24(out : Array[Byte], v : Int) -> Unit {
  gif_put_byte(out, v >> 16)
  gif_put_byte(out, v >> 8)
  gif_put_byte(out, v)
}

///|
/// `av_log2`
fn gif_log2(v : Int) -> Int {
  let mut v = v
  let mut n = 0
  while v > 1 {
    v = v >> 1
    n = n + 1
  }
  n
}

///|
/// `is_image_translucent`: the picture uses its transparent entry.
fn gif_is_translucent(trans : Int, buf : Array[Byte], width : Int, height : Int) -> Bool {
  if trans < 0 {
    return false
  }
  for y in 0..<height {
    for x in 0..<width {
      if buf[y * width + x].to_int() == trans {
        return true
      }
    }
  }
  false
}

///|
/// `pick_palette_entry`: the first entry no pixel of the rectangle uses.
fn gif_pick_entry(buf : Array[Byte], linesize : Int, width : Int, height : Int, at : Int) -> Int {
  let histogram = Array::make(256, 0)
  for y in 0..<height {
    for x in 0..<width {
      let idx = buf[at + y * linesize + x].to_int()
      histogram[idx] = histogram[idx] + 1
    }
  }
  for i in 0..<256 {
    if histogram[i] == 0 {
      return i
    }
  }
  -1
}

///|
/// `gif_crop_translucent`: the bounds of the non-transparent part, as
/// (x, y, width, height). The rectangles follow FFmpeg's loops exactly.
fn gif_crop_translucent(
  buf : Array[Byte],
  width : Int,
  height : Int,
  trans : Int,
) -> (Int, Int, Int, Int) {
  let mut x_start = 0
  let mut y_start = 0
  let mut x_end = width - 1
  let mut y_end = height - 1
  // crop top
  while y_start < y_end {
    let mut is_trans = true
    for i in 0..<width {
      if buf[y_start * width + i].to_int() != trans {
        is_trans = false
        break
      }
    }
    if !is_trans {
      break
    }
    y_start = y_start + 1
  }
  // crop bottom
  while y_end > y_start {
    let mut is_trans = true
    for i in 0..<width {
      if buf[y_end * width + i].to_int() != trans {
        is_trans = false
        break
      }
    }
    if !is_trans {
      break
    }
    y_end = y_end - 1
  }
  // crop left (the bottom line is not looked at, as in FFmpeg)
  while x_start < x_end {
    let mut is_trans = true
    for i in y_start..<y_end {
      if buf[i * width + x_start].to_int() != trans {
        is_trans = false
        break
      }
    }
    if !is_trans {
      break
    }
    x_start = x_start + 1
  }
  // crop right
  while x_end > x_start {
    let mut is_trans = true
    for i in y_start..<y_end {
      if buf[i * width + x_end].to_int() != trans {
        is_trans = false
        break
      }
    }
    if !is_trans {
      break
    }
    x_end = x_end - 1
  }
  (x_start, y_start, x_end + 1 - x_start, y_end + 1 - y_start)
}

///|
/// `gif_crop_opaque`: the bounds of the part that differs from the previous
/// picture, as (x, y, width, height).
fn gif_crop_opaque(buf : Array[Byte], prev : Array[Byte], width : Int, height : Int) -> (Int, Int, Int, Int) {
  let mut x_start = 0
  let mut y_start = 0
  let mut x_end = width - 1
  let mut y_end = height - 1
  // skip common lines
  while y_start < y_end {
    let mut same = true
    for i in 0..<width {
      if prev[y_start * width + i] != buf[y_start * width + i] {
        same = false
        break
      }
    }
    if !same {
      break
    }
    y_start = y_start + 1
  }
  while y_end > y_start {
    let mut same = true
    for i in 0..<width {
      if prev[y_end * width + i] != buf[y_end * width + i] {
        same = false
        break
      }
    }
    if !same {
      break
    }
    y_end = y_end - 1
  }
  // skip common columns
  while x_start < x_end {
    let mut same = true
    for y in y_start..<(y_end + 1) {
      if prev[y * width + x_start] != buf[y * width + x_start] {
        same = false
        break
      }
    }
    if !same {
      break
    }
    x_start = x_start + 1
  }
  while x_end > x_start {
    let mut same = true
    for y in y_start..<(y_end + 1) {
      if prev[y * width + x_end] != buf[y * width + x_end] {
        same = false
        break
      }
    }
    if !same {
      break
    }
    x_end = x_end - 1
  }
  (x_start, y_start, x_end + 1 - x_start, y_end + 1 - y_start)
}

///|
/// One picture: `pixels` holds `width` x `height` palette indices, `palette`
/// the 256 ARGB entries (0xAARRGGBB) and `delay` the hundredths of a second
/// the picture is shown. The first picture carries the file header and the
/// NETSCAPE loop extension.
pub fn GifEncoder::write_frame(
  self : GifEncoder,
  pixels : Bytes,
  palette : Array[Int],
  delay : Int32,
) -> Result[Bytes, String] {
  if pixels.length() != self.width * self.height || palette.length() != 256 {
    return Err("EINVAL: picture size or palette does not match the encoder")
  }
  let out : Array[Byte] = []
  let buf : Array[Byte] = []
  for b in pixels {
    buf.push(b)
  }
  let mut width = self.width
  let mut height = self.height
  let mut x_start = 0
  let mut y_start = 0
  // the palette is local when it differs from the first one
  let local_palette = if !self.palette_loaded {
    self.palette = palette.copy()
    self.transparent_index = gif_palette_transparency(Some(palette))
    self.palette_loaded = true
    false
  } else {
    self.palette != palette
  }
  let mut trans = self.transparent_index
  let pal = if local_palette { palette } else { self.palette }
  let mut honor_transparency = self.transdiff &&
    self.last_frame.length() > 0 &&
    !local_palette
  let disposal = if gif_is_translucent(self.transparent_index, buf, self.width, self.height) {
    if self.offsetting && trans >= 0 {
      let (cx, cy, cw, ch) = gif_crop_translucent(buf, self.width, self.height, trans)
      x_start = cx
      y_start = cy
      width = cw
      height = ch
    }
    honor_transparency = false
    2
  } else {
    if self.offsetting && self.last_frame.length() > 0 && !local_palette {
      let (cx, cy, cw, ch) = gif_crop_opaque(buf, self.last_frame, self.width, self.height)
      x_start = cx
      y_start = cy
      width = cw
      height = ch
    }
    1
  }
  // the map of a local palette to its distinct colors
  let map = Array::make(256, 0)
  // filled with 0xff so that the unused tail reads as white
  let shrunk = Array::make(256, 0xffffffff)
  let mut shrunk_count = 0
  if local_palette {
    shrunk_count = gif_shrink_palette(pal, map, shrunk)
  }
  if !self.started {
    // GIF header
    let bcid = gif_palette_transparency(Some(self.palette))
    for b in b"GIF89a" {
      out.push(b)
    }
    gif_put_le16(out, self.width)
    gif_put_le16(out, self.height)
    // a global color table of 256 entries
    gif_put_byte(out, 0xf7)
    gif_put_byte(out, if bcid < 0 { GIF_DEFAULT_TRANSPARENCY_INDEX } else { bcid })
    gif_put_byte(out, self.aspect)
    for i in 0..<256 {
      gif_put_be24(out, self.palette[i] & 0xffffff)
    }
    if self.loops >= 0 {
      // "NETSCAPE EXTENSION" for looped animation GIF
      for b in b"\x21\xff\x0bNETSCAPE2.0\x03\x01" {
        out.push(b)
      }
      gif_put_le16(out, self.loops)
      gif_put_byte(out, 0)
    }
    self.started = true
  }
  if honor_transparency && trans < 0 {
    trans = gif_pick_entry(buf, self.width, width, height, y_start * self.width + x_start)
  }
  if trans < 0 {
    honor_transparency = false
  }
  let bcid = if honor_transparency || disposal == 2 {
    trans
  } else if local_palette {
    gif_palette_transparency(Some(palette))
  } else {
    -1
  }
  // graphic control extension
  gif_put_byte(out, 0x21)
  gif_put_byte(out, 0xf9)
  gif_put_byte(out, 0x04)
  gif_put_byte(out, (disposal << 2) | (if bcid >= 0 { 1 } else { 0 }))
  gif_put_le16(out, delay.to_int())
  gif_put_byte(
    out,
    if bcid < 0 {
      GIF_DEFAULT_TRANSPARENCY_INDEX
    } else if shrunk_count > 0 {
      map[bcid]
    } else {
      bcid
    },
  )
  gif_put_byte(out, 0)
  // image block
  gif_put_byte(out, 0x2c)
  gif_put_le16(out, x_start)
  gif_put_le16(out, y_start)
  gif_put_le16(out, width)
  gif_put_le16(out, height)
  if local_palette {
    let pow2_count = gif_log2(shrunk_count - 1)
    gif_put_byte(out, 0x80 | pow2_count)
    for i in 0..<(1 << (pow2_count + 1)) {
      gif_put_be24(out, shrunk[i])
    }
  } else {
    gif_put_byte(out, 0)
  }
  gif_put_byte(out, 0x08)
  // the LZW stream, one line at a time
  let lzw = @shared.LzwWriter::new()
  let tmpl = Array::make(width, b'\x00')
  for y in 0..<height {
    // the previous picture lies at the same place: pixels that did not
    // change become transparent
    let base = y_start * self.width + x_start + y * self.width
    if honor_transparency {
      for x in 0..<width {
        tmpl[x] = if self.last_frame[base + x] == buf[base + x] {
          trans.to_byte()
        } else {
          buf[base + x]
        }
      }
      lzw.encode(Bytes::from_array(tmpl[:]))
    } else if shrunk_count > 0 {
      let line : Array[Byte] = []
      for x in 0..<width {
        line.push(map[buf[base + x].to_int()].to_byte())
      }
      lzw.encode(Bytes::from_array(line))
    } else {
      lzw.encode(pixels[base:base + width].to_owned())
    }
  }
  let coded = lzw.finish()
  let mut at = 0
  while at < coded.length() {
    let size = if coded.length() - at < 255 { coded.length() - at } else { 255 }
    gif_put_byte(out, size)
    for i in 0..<size {
      out.push(coded[at + i])
    }
    at = at + size
  }
  gif_put_byte(out, 0)
  // end of image block
  self.last_frame = buf
  Ok(Bytes::from_array(out))
}

///|
/// The trailer that ends a GIF stream.
pub fn gif_trailer() -> Bytes {
  b"\x3b"
}
