///|
/// Radiance HDR (RGBE) image decoder: `hdrdec.c` of libavcodec. The frame is
/// `gbrpf32le`: the green, blue and red planes one after the other, 32-bit
/// floats little-endian.
/// Upstream libavcodec/hdrdec.c carries no copyright line (LGPL-2.1-or-later only).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted decoder package on 2026-12-08.

///|
priv suberror HdrFailure {
  HdrFailure(String)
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
    val.to_double() * @shared.hdr_pow2(expo - 8)
  }
}

///|
fn hdr_decode(data : Bytes) -> @shared.HdrImage raise {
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
  @shared.HdrImage::{ width: w, height: h, data: Bytes::from_array(frame) }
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
pub fn av_hdr_decode(data : Bytes) -> Result[@shared.HdrImage, String] {
  try {
    Ok(hdr_decode(data))
  } catch {
    HdrFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
