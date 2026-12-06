///|
/// Radiance HDR (RGBE) image decoder and encoder: `hdrdec.c` and `hdrenc.c`
/// of libavcodec. The frame is `gbrpf32le`: the green, blue and red planes
/// one after the other, 32-bit floats little-endian.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// An HDR picture: `width` x `height` pixels, the planes of `gbrpf32le`.
pub(all) struct HdrImage {
  width : Int32
  height : Int32
  data : Bytes
}

///|
pub fn HdrImage::width(self : HdrImage) -> Int32 {
  self.width
}

///|
pub fn HdrImage::height(self : HdrImage) -> Int32 {
  self.height
}

///|
/// Green, blue and red planes, 32-bit floats little-endian.
pub fn HdrImage::data(self : HdrImage) -> Bytes {
  self.data
}

///|
priv suberror HdrFailure {
  HdrFailure(String)
}

///|
/// `2 ** n` for `n` between -300 and 300, exact.
fn hdr_pow2(n : Int) -> Double {
  let mut v = 1.0
  let mut k = n
  while k > 0 {
    v = v * 2.0
    k = k - 1
  }
  while k < 0 {
    v = v / 2.0
    k = k + 1
  }
  v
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
/// `hdr_get_line`: one line of the header, without its newline.
fn hdr_get_line(data : Bytes, pos : Int) -> (Array[Byte], Int) {
  let out : Array[Byte] = []
  let mut at = pos
  while at < data.length() {
    let c = data[at]
    at = at + 1
    if out.length() < 511 {
      out.push(c)
    }
    if c == b'\n' {
      break
    }
  }
  (out, at)
}

///|
fn hdr_line_is(line : Array[Byte], text : String) -> Bool {
  let chars = text.to_array()
  if line.length() < chars.length() {
    return false
  }
  for i in 0..<chars.length() {
    if line[i].to_int() != chars[i].to_int() {
      return false
    }
  }
  true
}

///|

///|
/// The value and the position after the decimal number at `at` (-1 when there
/// is none).
fn hdr_number(line : Array[Byte], at : Int) -> (Int, Int) {
  let mut i = at
  let mut n = -1
  while i < line.length() && line[i] >= b'0' && line[i] <= b'9' {
    if n < 0 {
      n = 0
    }
    n = n * 10 + (line[i].to_int() - 48)
    i = i + 1
  }
  (n, i)
}

///|
/// The resolution line: (width, height); (0, 0) when it is not understood,
/// as in FFmpeg. The signs are read but the orientation is not acted on.
fn hdr_resolution(line : Array[Byte]) -> (Int, Int) {
  let clean : Array[Byte] = []
  for b in line {
    if b != b' ' && b != b'\n' && b != b'\r' {
      clean.push(b)
    }
  }
  // sign, axis, number: twice
  let at = fn(i : Int) -> Byte {
    if i < clean.length() {
      clean[i]
    } else {
      0
    }
  }
  let sign1 = at(0)
  let axis1 = at(1)
  let (v1, a) = hdr_number(clean, 2)
  let sign2 = at(a)
  let axis2 = at(a + 1)
  let (v2, _) = hdr_number(clean, a + 2)
  let n1 = v1
  let n2 = v2
  if v1 < 0 || v2 < 0 || (sign1 != b'-' && sign1 != b'+') ||
    (sign2 != b'-' && sign2 != b'+') {
    return (0, 0)
  }
  if axis1 == b'Y' && axis2 == b'X' {
    (n2, n1)
  } else if axis1 == b'X' && axis2 == b'Y' {
    (n1, n2)
  } else {
    (0, 0)
  }
}

///|
/// `decompress`: the old run-length coding, four bytes per pixel with run
/// packets of `1 1 1 count`. `from` is the line in `scan`, `to` the pixel
/// there where the writing starts.
fn hdr_decompress(
  data : Bytes,
  pos : Int,
  scan : Array[Byte],
  from : Int,
  to : Int,
  w0 : Int,
) -> Int raise {
  let mut at = pos
  let mut scanline = to
  let mut w = w0
  let mut rshift = 0
  while w > 0 {
    if data.length() - at < 4 {
      raise HdrFailure("Invalid data")
    }
    for k in 0..<4 {
      scan[scanline + k] = data[at + k]
    }
    at = at + 4
    if scan[scanline] == 1 && scan[scanline + 1] == 1 && scan[scanline + 2] == 1 {
      let run = scan[scanline + 3].to_int()
      let mut i = run << rshift
      while i > 0 && w > 0 && scanline >= from + 4 {
        for k in 0..<4 {
          scan[scanline + k] = scan[scanline - 4 + k]
        }
        scanline = scanline + 4
        w = w - 1
        i = i - 1
      }
      rshift = rshift + 8
      if rshift > 16 {
        break
      }
    } else {
      scanline = scanline + 4
      w = w - 1
      rshift = 0
    }
  }
  at
}

///|
/// `convert`: one sample of a pixel to a float.
fn hdr_convert(expo : Int, val : Int) -> Double {
  if expo == -128 {
    0.0
  } else {
    val.to_double() * hdr_pow2(expo - 8)
  }
}

///|
fn hdr_decode(data : Bytes) -> HdrImage raise {
  let (line, pos0) = hdr_get_line(data, 0)
  let mut pos = pos0
  if !(hdr_line_is(line, "#?RADIANCE\n") || hdr_line_is(line, "#?RGBE\n")) {
    raise HdrFailure("Invalid data")
  }
  // the header ends with an empty line
  while true {
    let (l, next) = hdr_get_line(data, pos)
    pos = next
    if l.length() == 0 || l[0] == b'\n' || l[0] == 0 {
      break
    }
  }
  let (res, next) = hdr_get_line(data, pos)
  pos = next
  let (w, h) = hdr_resolution(res)
  if w <= 0 || h <= 0 {
    raise HdrFailure("Invalid resolution")
  }
  if w > 65536 || h > 65536 || w * h > 0x2000000 {
    raise HdrFailure("Picture is too large")
  }
  if data.length() - pos < h * 4 {
    raise HdrFailure("Invalid data")
  }
  let frame = Array::make(w * h * 12, b'\x00')
  let scan = Array::make(w * 4, b'\x00')
  for y in 0..<h {
    if w >= 8 && w <= 0x7FFF && pos < data.length() && data[pos] == 2 {
      // the new-style header of the line
      pos = pos + 1
      let c1 = if pos < data.length() { data[pos].to_int() } else { 0 }
      let c2 = if pos + 1 < data.length() { data[pos + 1].to_int() } else { 0 }
      let c3 = if pos + 2 < data.length() { data[pos + 2].to_int() } else { 0 }
      pos = pos + 3
      if c1 != 2 || (c2 & 128) != 0 {
        scan[0] = 2
        scan[1] = c1.to_byte()
        scan[2] = c2.to_byte()
        scan[3] = c3.to_byte()
        pos = hdr_decompress(data, pos, scan, 0, 4, w - 1)
      } else {

        // the four components are coded one after the other
        for p in 0..<4 {
          let mut j = p
          while j < w * 4 && pos < data.length() {
            let run = data[pos].to_int()
            pos = pos + 1
            if run > 128 {
              let val = if pos < data.length() { data[pos] } else { 0 }
              pos = pos + 1
              let mut n = run & 127
              while n > 0 {
                if j >= w * 4 {
                  break
                }
                scan[j] = val
                j = j + 4
                n = n - 1
              }
            } else if run > 0 {
              let mut n = run
              while n > 0 {
                if j >= w * 4 {
                  break
                }
                scan[j] = if pos < data.length() { data[pos] } else { 0 }
                pos = pos + 1
                j = j + 4
                n = n - 1
              }
            }
          }
        }
      }
    } else {
      pos = hdr_decompress(data, pos, scan, 0, 0, w)
    }
    // the RGBE pixels become float planes, green, blue and red
    let g = y * w * 4
    let b = w * h * 4 + g
    let r = 2 * w * h * 4 + g
    for x in 0..<w {
      let expo = scan[x * 4 + 3].to_int() - 128
      hdr_put(
        frame,
        g + x * 4,
        Float::from_double(hdr_convert(expo, scan[x * 4 + 1].to_int())).reinterpret_as_uint(),
      )
      hdr_put(
        frame,
        b + x * 4,
        Float::from_double(hdr_convert(expo, scan[x * 4 + 2].to_int())).reinterpret_as_uint(),
      )
      hdr_put(
        frame,
        r + x * 4,
        Float::from_double(hdr_convert(expo, scan[x * 4].to_int())).reinterpret_as_uint(),
      )
    }
  }
  HdrImage::{ width: w, height: h, data: Bytes::from_array(frame) }
}

///|
/// A float as four little-endian bytes at `at`.
fn hdr_put(frame : Array[Byte], at : Int, bits : UInt32) -> Unit {
  frame[at] = (bits & 0xFFU).to_byte()
  frame[at + 1] = ((bits >> 8) & 0xFFU).to_byte()
  frame[at + 2] = ((bits >> 16) & 0xFFU).to_byte()
  frame[at + 3] = ((bits >> 24) & 0xFFU).to_byte()
}

///|
/// Decode an HDR picture.
pub fn av_hdr_decode(data : Bytes) -> Result[HdrImage, String] {
  try {
    Ok(hdr_decode(data))
  } catch {
    HdrFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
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
fn hdr_float2rgbe(out : Array[Byte], at : Int, red : Double, green : Double, blue : Double) -> Unit {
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
    let f = hdr_pow2(8 - e)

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
fn hdr_encode(image : HdrImage) -> Bytes raise {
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
pub fn av_hdr_encode(image : HdrImage) -> Result[Bytes, String] {
  try {
    Ok(hdr_encode(image))
  } catch {
    HdrFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

