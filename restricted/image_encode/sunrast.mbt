///|
/// Sun Rasterfile encoder: `sunrastenc.c` of libavcodec.
/// Copyright (c) 2012 Aneesh Dogra (lionaneesh) <lionaneesh@gmail.com>
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted encoder package on 2026-12-08.

///|
priv suberror SunrastFailure {
  SunrastFailure(String)
}

///|
fn sunrast_encode(image : @shared.SunrastImage, rle : Bool) -> Bytes raise {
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
  image : @shared.SunrastImage,
  rle~ : Bool = true,
) -> Result[Bytes, String] {
  try {
    Ok(sunrast_encode(image, rle))
  } catch {
    SunrastFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
