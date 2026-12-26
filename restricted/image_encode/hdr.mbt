///|
/// Radiance HDR (RGBE) image encoder: `hdrenc.c` of libavcodec.
/// Upstream libavcodec/hdrenc.c carries no copyright line (LGPL-2.1-or-later only).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted encoder package on 2026-12-08.

///|
priv suberror HdrFailure {
  HdrFailure(String)
}

///|
/// The exponent of `v` as `frexpf` gives it: `v / 2 ** (e - 1)` is in [0.5, 1).
fn hdr_exponent(v : Double) -> Int {
  let mut e = 0
  let mut m = v
  while m >= 1.0 {
    m = m / 2.0
    e = e + 1
  }
  while m < 0.5 {
    m = m * 2.0
    e = e - 1
  }
  e
}

///|
/// A mantissa byte: the float cut off, not below 0 or above 255.
fn hdr_clip(x : Double) -> Byte {
  let n = x.to_int()
  if n < 0 {
    0
  } else if n > 255 {
    255
  } else {
    n.to_byte()
  }
}

///|
/// `float2rgbe`: the shared exponent of the three samples and the mantissas.
fn hdr_float2rgbe(
  out : Array[Byte],
  at : Int,
  red : Double,
  green : Double,
  blue : Double,
) -> Unit {
  let v = if red > green { (if red > blue { red } else { blue }) } else {
    if green > blue {
      green
    } else {
      blue
    }
  }
  if v < 1.0e-32 {
    for k in 0..<4 {
      out[at + k] = 0
    }
  } else {
    let e = hdr_exponent(v)
    let f = @shared.hdr_pow2(8 - e)

    out[at] = hdr_clip(red * f)
    out[at + 1] = hdr_clip(green * f)
    out[at + 2] = hdr_clip(blue * f)
    out[at + 3] = (e + 128).to_byte()
  }
}

///|
/// `rle`: one component of a line, every fourth byte of the scanline.
fn hdr_rle(out : Array[Byte], scan : Array[Byte], from : Int, width : Int) -> Unit {
  let mut cur = 0
  while cur < width {
    let mut run_count = 0
    let mut old_run_count = 0
    let mut beg_run = cur
    while run_count < 4 && beg_run < width {
      beg_run = beg_run + run_count
      old_run_count = run_count
      run_count = 1
      while beg_run + run_count < width &&
        run_count < 127 &&
        scan[from + beg_run * 4] ==
        scan[from + (beg_run + run_count) * 4] {
        run_count = run_count + 1
      }
    }
    if old_run_count > 1 && old_run_count == beg_run - cur {
      out.push((128 + old_run_count).to_byte())
      out.push(scan[from + cur * 4])
      cur = beg_run
    }
    while cur < beg_run {
      let n = if 128 < beg_run - cur { 128 } else { beg_run - cur }
      out.push(n.to_byte())
      for k in 0..<n {
        out.push(scan[from + (cur + k) * 4])
      }
      cur = cur + n
    }
    if run_count >= 4 {
      out.push((128 + run_count).to_byte())
      out.push(scan[from + beg_run * 4])
      cur = cur + run_count
    }
  }
}

///|
fn hdr_encode(image : @shared.HdrImage) -> Bytes raise {
  let w = image.width.to_int()
  let h = image.height.to_int()
  if w <= 0 || h <= 0 || w > 65535 || h > 65535 {
    raise HdrFailure("Invalid picture size")
  }
  let data = image.data
  if data.length() < w * h * 12 {
    raise HdrFailure("the frame is shorter than the picture")
  }
  let out : Array[Byte] = []
  let put = fn(text : String) -> Unit {
    for c in text {
      out.push((c.to_int() & 0xFF).to_byte())
    }
  }
  put("#?RADIANCE\n")
  put("SOFTWARE=lavc\n")
  // the pixel aspect ratio is left at its default of 1
  put("PIXASPECT=1.000000\n")
  put("FORMAT=32-bit_rle_rgbe\n\n")
  put("-Y \{h} +X \{w}\n")
  let scan = Array::make(w * 4, b'\x00')
  let sample = fn(row : Int, plane : Int, x : Int) -> Double {
    let at = (plane * h + row) * w * 4 + x * 4
    let bits = data[at].to_int().reinterpret_as_uint() |
      (data[at + 1].to_int().reinterpret_as_uint() << 8) |
      (data[at + 2].to_int().reinterpret_as_uint() << 16) |
      (data[at + 3].to_int().reinterpret_as_uint() << 24)
    Float::reinterpret_from_uint(bits).to_double()
  }
  for y in 0..<h {
    // the planes are green, blue and red
    if w < 8 || w > 0x7FFF {
      for x in 0..<w {
        hdr_float2rgbe(scan, 0, sample(y, 2, x), sample(y, 0, x), sample(y, 1, x))
        for k in 0..<4 {
          out.push(scan[k])
        }
      }
    } else {
      out.push(2)
      out.push(2)
      out.push((w >> 8).to_byte())
      out.push((w & 0xFF).to_byte())
      for x in 0..<w {
        hdr_float2rgbe(scan, x * 4, sample(y, 2, x), sample(y, 0, x), sample(y, 1, x))
      }
      for p in 0..<4 {
        hdr_rle(out, scan, p, w)
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// Encode an `gbrpf32le` picture as an HDR file.
pub fn av_hdr_encode(image : @shared.HdrImage) -> Result[Bytes, String] {
  try {
    Ok(hdr_encode(image))
  } catch {
    HdrFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
