///|
/// Sun Rasterfile decoder: `sunrast.c` of libavcodec. 1, 4 and 8 bits per
/// pixel (with or without a colormap), 24 and 32 bits, uncompressed or
/// run-length coded.
/// Copyright (c) 2007, 2008 Ivo van Poorten
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted decoder package on 2026-12-08.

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
fn sunrast_decode(data : Bytes) -> @shared.SunrastImage raise {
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
  @shared.SunrastImage::{
    width: w,
    height: h,
    pix_fmt,
    palette: Bytes::from_array(palette),
    data: Bytes::from_array(out),
  }
}

///|
/// Decode a Sun Rasterfile picture (`sunrast.c`).
pub fn av_sunrast_decode(data : Bytes) -> Result[@shared.SunrastImage, String] {
  try {
    Ok(sunrast_decode(data))
  } catch {
    SunrastFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
