///|
/// Sun Rasterfile decoder and encoder: `sunrast.c` and `sunrastenc.c` of
/// libavcodec. 1, 4 and 8 bits per pixel (with or without a colormap), 24 and
/// 32 bits, uncompressed or run-length coded.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A Sun Rasterfile picture: `width` x `height` pixels in the native packing
/// of `pix_fmt` (an FFmpeg pixel-format name: `monow`, `pal8`, `gray`,
/// `bgr24`, `rgb24`, `0bgr` or `0rgb`), its rows from top to bottom.
/// `palette` holds the entries of a `pal8` picture as BGRA bytes, zeros
/// otherwise.
pub(all) struct SunrastImage {
  width : Int32
  height : Int32
  pix_fmt : String
  palette : Bytes
  data : Bytes
}

///|
pub fn SunrastImage::width(self : SunrastImage) -> Int32 {
  self.width
}

///|
pub fn SunrastImage::height(self : SunrastImage) -> Int32 {
  self.height
}

///|
pub fn SunrastImage::pix_fmt(self : SunrastImage) -> String {
  self.pix_fmt
}

///|
pub fn SunrastImage::palette(self : SunrastImage) -> Bytes {
  self.palette
}

///|
pub fn SunrastImage::data(self : SunrastImage) -> Bytes {
  self.data
}

///|
priv suberror SunrastFailure {
  SunrastFailure(String)
}

///|
/// The bytes of one row of the packed frame.
fn sunrast_rowbytes(pix_fmt : String, w : Int) -> Int {
  match pix_fmt {
    "monow" => (w + 7) >> 3
    "pal8" | "gray" => w
    "bgr24" | "rgb24" => w * 3
    _ => w * 4
  }
}

///|
fn sunrast_be32(data : Bytes, at : Int) -> Int {
  (data[at].to_int() << 24) |
  (data[at + 1].to_int() << 16) |
  (data[at + 2].to_int() << 8) |
  data[at + 3].to_int()
}

///|
fn sunrast_decode(data : Bytes) -> SunrastImage raise {
  let size = data.length()
  if size < 32 {
    raise SunrastFailure("Invalid data")
  }
  if sunrast_be32(data, 0) != 0x59A66A95 {
    raise SunrastFailure("this is not sunras encoded data")
  }
  let w = sunrast_be32(data, 4)
  let h = sunrast_be32(data, 8)
  let depth = sunrast_be32(data, 12)
  let typ = sunrast_be32(data, 20)
  let maptype = sunrast_be32(data, 24)
  let maplength = sunrast_be32(data, 28)
  let mut pos = 32
  if typ == 0xFFFF {
    raise SunrastFailure("TIFF/IFF/EXPERIMENTAL (compression) type")
  }
  if typ > 5 {
    raise SunrastFailure("invalid (compression) type")
  }
  if maptype == 2 {
    raise SunrastFailure("Unknown colormap type")
  }
  if maptype > 2 {
    raise SunrastFailure("invalid colormap type")
  }
  if typ == 4 || typ == 5 {
    raise SunrastFailure("unsupported (compression) type")
  }
  if maplength > 768 {
    raise SunrastFailure("invalid colormap length")
  }
  let rgb = typ == 3
  let pix_fmt = match depth {
    1 => if maplength > 0 { "pal8" } else { "monow" }
    4 => if maplength > 0 { "pal8" } else { raise SunrastFailure("none") }
    8 => if maplength > 0 { "pal8" } else { "gray" }
    24 => if rgb { "rgb24" } else { "bgr24" }
    32 => if rgb { "0rgb" } else { "0bgr" }
    _ => raise SunrastFailure("invalid depth")
  }
  if w <= 0 || h <= 0 {
    raise SunrastFailure("Invalid dimension")
  }
  // scanlines are aligned on 16 bit boundaries
  let len = (depth * w + 7) >> 3
  let alen = len + (len & 1)
  if size - pos < maplength + (len * h) * 3 / 256 {
    raise SunrastFailure("Invalid data")
  }
  let stride_frame = sunrast_rowbytes(pix_fmt, w)
  let palette = Array::make(1024, b'\x00')
  let out = Array::make(stride_frame * h, b'\x00')
  if depth > 8 && maplength > 0 {
    // a useless colormap: skipped
  } else if maplength > 0 {
    if maplength % 3 != 0 {
      raise SunrastFailure("invalid colormap length")
    }
    let n = maplength / 3
    for x in 0..<n {
      palette[x * 4] = data[pos + 2 * n + x]
      palette[x * 4 + 1] = data[pos + n + x]
      palette[x * 4 + 2] = data[pos + x]
      palette[x * 4 + 3] = b'\xFF'
    }
  }
  pos = pos + maplength
  // the packed rows of a palettized 1- or 4-bit picture are expanded later
  let packed = maplength > 0 && depth < 8
  let buf : Array[Byte] = if packed { Array::make((w + 15) * h, b'\x00') } else { out }
  let stride = if packed { ((w + 15) >> 3) * depth } else { stride_frame }
  let end = h * stride
  let mut ptr = 0
  let mut x = 0
  if typ == 2 {
    while ptr != end && pos < size {
      let mut run = 1
      let mut value = data[pos].to_int()
      pos = pos + 1
      if value == 0x80 {
        // past the end of the packet FFmpeg reads its zero padding
        run = (if pos < size { data[pos].to_int() } else { 0 }) + 1
        pos = pos + 1
        if run != 1 {
          value = if pos < size { data[pos].to_int() } else { 0 }
          pos = pos + 1
        }
      }
      while run > 0 {
        run = run - 1
        if x < len {
          buf[ptr + x] = value.to_byte()
        }
        x = x + 1
        if x >= alen {
          x = 0
          ptr = ptr + stride
          if ptr == end {
            break
          }
        }
      }
    }
  } else {
    for _ in 0..<h {
      if size - pos < alen {
        break
      }
      for k in 0..<len {
        buf[ptr + k] = data[pos + k]
      }
      ptr = ptr + stride
      pos = pos + alen
    }
  }
  while ptr != end {
    for k in x..<len {
      buf[ptr + k] = b'\x00'
    }
    ptr = ptr + stride
    x = 0
  }
  if packed {
    // every pixel gets the index of its bits
    let mut from = 0
    for y in 0..<h {
      let to = y * stride_frame
      for k in 0..<len {
        let v = buf[from + k].to_int()
        if depth == 1 {
          for bit in 0..<8 {
            let px = k * 8 + bit
            if px < w {
              out[to + px] = ((v >> (7 - bit)) & 1).to_byte()
            }
          }
        } else {
          for bit in 0..<2 {
            let px = k * 2 + bit
            if px < w {
              out[to + px] = ((v >> (4 * (1 - bit))) & 0xF).to_byte()
            }
          }
        }
      }
      from = from + stride
    }
  }
  {
    width: w,
    height: h,
    pix_fmt,
    palette: Bytes::from_array(palette),
    data: Bytes::from_array(out),
  }
}

///|
/// Decode a Sun Rasterfile picture (`sunrast.c`).
pub fn av_sunrast_decode(data : Bytes) -> Result[SunrastImage, String] {
  try {
    Ok(sunrast_decode(data))
  } catch {
    SunrastFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

///|
fn sunrast_encode(image : SunrastImage, rle : Bool) -> Bytes raise {
  let w = image.width.to_int()
  let h = image.height.to_int()
  let data = image.data
  if w <= 0 || h <= 0 {
    raise SunrastFailure("image dimensions too small")
  }
  let mut maplength = 0
  let depth = match image.pix_fmt {
    "monow" => 1
    "pal8" => {
      if image.palette.length() < 768 {
        raise SunrastFailure("a pal8 picture needs its palette")
      }
      maplength = 768
      8
    }
    "gray" => 8
    "bgr24" => 24
    _ => raise SunrastFailure("Pixel format not supported")
  }
  let len = (depth * w + 7) >> 3
  let alen = len + (len & 1)
  if data.length() < len * h {
    raise SunrastFailure("the frame is shorter than the picture")
  }
  let typ = if rle { 2 } else { 1 }
  let out : Array[Byte] = []
  let put32 = fn(v : Int) {
    out.push((v >> 24).to_byte())
    out.push((v >> 16).to_byte())
    out.push((v >> 8).to_byte())
    out.push(v.to_byte())
  }
  put32(0x59A66A95)
  put32(w)
  put32(h)
  put32(depth)
  put32(h * alen)
  put32(typ)
  put32(if maplength > 0 { 1 } else { 0 })
  put32(maplength)
  if maplength > 0 {
    // the planes of the colormap
    let pal = image.palette
    for x in 0..<256 {
      out.push(pal[x * 4 + 2])
    }
    for x in 0..<256 {
      out.push(pal[x * 4 + 1])
    }
    for x in 0..<256 {
      out.push(pal[x * 4])
    }
  }
  // the value at column `x` of the line at `row`, the padding column repeats
  // the last one
  let value = fn(row : Int, x : Int) -> Int {
    data[row + (if x >= len { len - 1 } else { x })].to_int()
  }
  if rle {
    let mut row = 0
    let mut x = 0
    let mut y = 0
    let mut value2 = value(row, x)
    while y < h {
      let mut run = 1
      let v = value2
      x = x + 1
      if x >= alen {
        x = 0
        row = row + len
        y = y + 1
      }
      value2 = if y < h { value(row, x) } else { 0 }
      while y < h && value2 == v && run < 256 {
        x = x + 1
        run = run + 1
        if x >= alen {
          x = 0
          row = row + len
          y = y + 1
        }
        value2 = if y < h { value(row, x) } else { 0 }
      }
      if run > 2 || v == 0x80 {
        out.push(b'\x80')
        out.push((run - 1).to_byte())
        if run > 1 {
          out.push(v.to_byte())
        }
      } else if run == 1 {
        out.push(v.to_byte())
      } else {
        out.push(v.to_byte())
        out.push(v.to_byte())
      }
    }
    // the length of the data goes into the header
    let length = out.length() - 32 - maplength
    at32(out, 16, length)
  } else {
    for y in 0..<h {
      for k in 0..<len {
        out.push(data[y * len + k])
      }
      if len < alen {
        out.push(0)
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// Encode a picture as a Sun Rasterfile, run-length coded when `rle` is set
/// (the default).
pub fn av_sunrast_encode(
  image : SunrastImage,
  rle~ : Bool = true,
) -> Result[Bytes, String] {
  try {
    Ok(sunrast_encode(image, rle))
  } catch {
    SunrastFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
