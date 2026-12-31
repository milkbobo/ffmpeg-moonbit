// Ported from FFmpeg libavcodec/pnm.c, libavcodec/pnmdec.c and libavcodec/pnmenc.c:
// Copyright (c) 2002, 2003 Fabrice Bellard
///|
/// PNM image decoder for P1 to P7 (PBM, PGM, PPM, PAM), binary and ASCII,
/// plus PFM/PHM (PF, Pf, PH, Ph) float and half-float images.
/// FFmpeg n9.0.3 libavcodec/pnm.c and pnmdec.c, copyright (c) 2002, 2003
/// Fabrice Bellard.
///
/// LGPL-2.1-or-later, distributed without warranty, including implied
/// merchantability or fitness for a particular purpose. See LICENSE.md.
/// Moved to the independent MoonBit decoder package on 2026-12-08.

///|
fn pnm_log2(v : Int32) -> Int32 {
  let mut n = 0
  let mut v = v
  while v > 1 {
    v = v / 2
    n = n + 1
  }
  n
}

///|
fn pnm_space(c : Int32) -> Bool {
  c == 0x20 || c == 0x0a || c == 0x0d || c == 0x09
}

///|
/// The cursor of the header parser.
priv struct PnmCursor {
  data : Bytes
  mut pos : Int32
}

///|
/// `pnm_get`: the next token, with the spaces and comments before it and the
/// space after it skipped.
fn PnmCursor::get(self : PnmCursor) -> Array[Byte] {
  let end = self.data.length()
  let mut c = 0
  // skip spaces and comments
  while self.pos < end {
    c = self.data[self.pos].to_int()
    self.pos = self.pos + 1
    if c == 0x23 {
      while c != 0x0a && self.pos < end {
        c = self.data[self.pos].to_int()
        self.pos = self.pos + 1
      }
    } else if !pnm_space(c) {
      break
    }
  }
  let out : Array[Byte] = []
  while self.pos < end && !pnm_space(c) && out.length() < 31 {
    out.push(c.to_byte())
    c = self.data[self.pos].to_int()
    self.pos = self.pos + 1
  }
  out
}

///|
/// `atoi`: the decimal number at the start of a token, as far as it fits an
/// `int`.
fn pnm_atoi(token : Array[Byte]) -> Int32 {
  let mut v = 0L
  let mut negative = false
  for b in token {
    if b == b' ' || b == b'+' {
      continue
    } else if b == b'-' {
      negative = !negative
    } else if b >= b'0' && b <= b'9' {
      v = v * 10 + (b.to_int() - 0x30).to_int64()
      if v > 0x7fffffffL {
        v = 0x7fffffffL
      }
    } else {
      break
    }
  }
  if negative {
    -v.to_int()
  } else {
    v.to_int()
  }
}

///|
/// The character the last token ended with is a space.
fn pnm_token_ended_with_space(data : Bytes, pos : Int32) -> Bool {
  pos > 0 && pnm_space(data[pos - 1].to_int())
}

///|
/// The scaled value of an ASCII sample.
fn pnm_scale(v : Int32, maxval : Int32, sample_len : Int32) -> Int32 {
  (((1 << sample_len) - 1) * v + maxval / 2) / maxval
}

///|
fn pnm_be16(d : Bytes, at : Int32) -> Int32 {
  (d[at].to_int() << 8) | d[at + 1].to_int()
}

///|
/// Byte `j` of a row in the frame, from a file that holds big-endian words
/// when the samples are 16-bit and scales the samples of an unusual maximum.
fn pnm_file_sample(
  data : Bytes,
  row : Int32,
  j : Int32,
  pix_fmt : String,
  maxval : Int32,
) -> Byte {
  if pnm_is_16(pix_fmt) {
    let v = pnm_be16(data, row + j / 2 * 2)
    let scaled = if pix_fmt == "yuv420p9" || pix_fmt == "yuv420p10" {
      v
    } else if maxval < 65535 {
      let f = (65535 * 32768 + maxval / 2) / maxval
      (v * f + 16384) >> 15
    } else {
      v
    }
    if j % 2 == 0 {
      (scaled & 0xff).to_byte()
    } else {
      (scaled >> 8).to_byte()
    }
  } else if (pix_fmt == "rgb24" || pix_fmt == "gray8") && maxval < 255 {
    let f = (255 * 128 + maxval / 2) / maxval
    ((data[row + j].to_int() * f + 64) >> 7).to_byte()
  } else {
    data[row + j]
  }
}

///|
///|
/// Parse a decimal floating-point token (`%f` subset used by PFM/PHM scale
/// headers). Returns NaN when the token is not a finite number.
fn pnm_parse_float(token : Array[Byte]) -> Double {
  let mut i = 0
  let n = token.length()
  let mut negative = false
  if i < n && (token[i] == b'-' || token[i] == b'+') {
    negative = token[i] == b'-'
    i = i + 1
  }
  let mut value = 0.0
  let mut digits = 0
  while i < n && token[i] >= b'0' && token[i] <= b'9' {
    value = value * 10.0 + (token[i].to_int() - 0x30).to_double()
    digits = digits + 1
    i = i + 1
  }
  if i < n && token[i] == b'.' {
    i = i + 1
    let mut scale = 0.1
    while i < n && token[i] >= b'0' && token[i] <= b'9' {
      value = value + (token[i].to_int() - 0x30).to_double() * scale
      scale = scale * 0.1
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 {
    return 0.0 / 0.0
  }
  if i < n && (token[i] == b'e' || token[i] == b'E') {
    i = i + 1
    let mut exp_negative = false
    if i < n && (token[i] == b'-' || token[i] == b'+') {
      exp_negative = token[i] == b'-'
      i = i + 1
    }
    let mut exponent = 0
    let mut exp_digits = 0
    while i < n && token[i] >= b'0' && token[i] <= b'9' {
      if exponent < 10000 {
        exponent = exponent * 10 + (token[i].to_int() - 0x30)
      }
      exp_digits = exp_digits + 1
      i = i + 1
    }
    if exp_digits == 0 {
      return 0.0 / 0.0
    }
    let factor = if exp_negative { 1.0 / 10.0 } else { 10.0 }
    for _ in 0..<exponent {
      value = value * factor
    }
  }
  if i != n {
    return 0.0 / 0.0
  }
  if negative {
    -value
  } else {
    value
  }
}

///|
/// Convert an IEEE 754 binary16 bit pattern to the binary32 bit pattern,
/// matching FFmpeg's `half2float`.
fn pnm_half_to_float_bits(h : Int) -> UInt {
  let sign = ((h & 0x8000).to_uint()) << 16
  let exp = (h >> 10) & 0x1F
  let mant = h & 0x3FF
  if exp == 0 {
    if mant == 0 {
      return sign
    }
    // Subnormal halves are exact in binary32; scale by 2^-24.
    let value = Float::from_double(mant.to_double() * (1.0 / 16777216.0))
    return value.reinterpret_as_uint() | sign
  }
  if exp == 0x1F {
    return sign | 0x7F800000U | (mant.to_uint() << 13)
  }
  sign | (((exp + 112).to_uint()) << 23) | (mant.to_uint() << 13)
}

///|
fn pnm_u16(d : Bytes, at : Int, little : Bool) -> Int {
  if little {
    d[at].to_int() | (d[at + 1].to_int() << 8)
  } else {
    (d[at].to_int() << 8) | d[at + 1].to_int()
  }
}

///|
fn pnm_u32(d : Bytes, at : Int, little : Bool) -> UInt {
  if little {
    d[at].to_uint() |
    (d[at + 1].to_uint() << 8) |
    (d[at + 2].to_uint() << 16) |
    (d[at + 3].to_uint() << 24)
  } else {
    (d[at].to_uint() << 24) |
    (d[at + 1].to_uint() << 16) |
    (d[at + 2].to_uint() << 8) |
    d[at + 3].to_uint()
  }
}

///|
/// `pnm_decode_frame`. With `yuv` set the picture is a `pgmyuv` one: a P5
/// file of planar YUV.
pub fn av_pnm_decode(
  data : Bytes,
  yuv~ : Bool = false,
) -> Result[@shared.PnmImage, String] {
  let invalid = "Invalid data found when processing input"
  let cur : PnmCursor = { data, pos: 0, }
  if data.length() < 3 || data[0] != b'P' {
    return Err(invalid)
  }
  let float_magic = data[1] == b'f' ||
    data[1] == b'F' ||
    data[1] == b'h' ||
    data[1] == b'H'
  if data[1] < b'1' || data[1] > b'7' && !float_magic {
    return Err(invalid)
  }
  if float_magic {
    // PFM (PF/Pf) and PHM (PH/Ph): width, height, signed scale (negative
    // scale means little-endian samples), bottom-up rows, planar GBR or gray.
    let _ = cur.get()
    let width = pnm_atoi(cur.get())
    let height = pnm_atoi(cur.get())
    if width <= 0 || height <= 0 ||
      width.to_int64() * height.to_int64() > 0x7fffffffL ||
      cur.pos >= data.length() {
      return Err(invalid)
    }
    let scale_token = cur.get()
    if !pnm_token_ended_with_space(data, cur.pos) {
      return Err(invalid)
    }
    let scale_double = pnm_parse_float(scale_token)
    let scale_float = Float::from_double(scale_double)
    if !scale_double.is_finite() ||
      !scale_float.is_finite() ||
      scale_float == 0.0 {
      return Err(invalid)
    }
    let little = scale_float < 0.0
    let abs_scale = if little {
      -scale_float
    } else {
      scale_float
    }
    let factor : Float = 1.0 / abs_scale
    let gray = data[1] == b'f' || data[1] == b'h'
    let half = data[1] == b'h' || data[1] == b'H'
    let channels = if gray {
      1
    } else {
      3
    }
    let sample_bytes = if half {
      2
    } else {
      4
    }
    let row_bytes = width * channels * sample_bytes
    let total = row_bytes.to_int64() * height.to_int64()
    if total > (data.length() - cur.pos).to_int64() {
      return Err(invalid)
    }
    let pixels = width * height
    let out : Array[Byte] = Array::make(pixels * channels * 4, 0)
    let mut pos = cur.pos
    for file_row in 0..<height {
      let out_row = height - 1 - file_row
      for x in 0..<width {
        let components : Array[UInt] = []
        for _c in 0..<channels {
          let bits = if half {
            let h = pnm_u16(data, pos, little)
            pos = pos + 2
            pnm_half_to_float_bits(h)
          } else {
            let bits = pnm_u32(data, pos, little)
            pos = pos + 4
            bits
          }
          let value = Float::reinterpret_from_uint(bits) * factor
          components.push(value.reinterpret_as_uint())
        }
        if gray {
          let at = (out_row * width + x) * 4
          let bits = components[0]
          for b in 0..<4 {
            out[at + b] = ((bits >> (8 * b)) & 0xFFU).to_byte()
          }
        } else {
          // Frame layout is gbrpf32le: plane 0 G, plane 1 B, plane 2 R.
          let order : Array[Int] = [1, 2, 0]
          for plane in 0..<3 {
            let bits = components[order[plane]]
            let at = (plane * pixels + out_row * width + x) * 4
            for b in 0..<4 {
              out[at + b] = ((bits >> (8 * b)) & 0xFFU).to_byte()
            }
          }
        }
      }
    }
    return Ok({
      width,
      height,
      pix_fmt: if gray { "grayf32le" } else { "gbrpf32le" },
      bit_depth: 32,
      data: Bytes::from_array(out),
    })
  }
  let kind = data[1].to_int() - 0x30
  // the magic is the first token
  let _ = cur.get()
  let mut pix_fmt = if kind == 1 || kind == 4 {
    "monowhite"
  } else if (kind == 2 || kind == 5) && yuv {
    "yuv420p"
  } else if kind == 2 || kind == 5 {
    "gray8"
  } else {
    "rgb24"
  }
  let mut width = 0
  let mut height = 0
  let mut maxval = 1
  if kind == 7 {
    let mut w = -1
    let mut h = -1
    let mut mv = -1
    let mut depth = -1
    let mut tuple = false
    while true {
      let tag = Bytes::from_array(cur.get())
      if tag == b"WIDTH" {
        w = pnm_atoi(cur.get())
      } else if tag == b"HEIGHT" {
        h = pnm_atoi(cur.get())
      } else if tag == b"DEPTH" {
        depth = pnm_atoi(cur.get())
      } else if tag == b"MAXVAL" {
        mv = pnm_atoi(cur.get())
      } else if tag == b"TUPLTYPE" ||
        // libavcodec used to write invalid files
        tag == b"TUPLETYPE" {
        tuple = cur.get().length() > 0
      } else if tag == b"ENDHDR" {
        break
      } else {
        return Err(invalid)
      }
    }
    if !pnm_token_ended_with_space(data, cur.pos) {
      return Err(invalid)
    }
    if w <= 0 ||
      h <= 0 ||
      mv <= 0 ||
      mv > 65535 ||
      depth <= 0 ||
      !tuple ||
      cur.pos >= data.length() {
      return Err(invalid)
    }
    width = w
    height = h
    maxval = mv
    pix_fmt = if depth == 1 {
      if mv == 1 {
        "monoblack"
      } else if mv < 256 {
        "gray8"
      } else {
        "gray16"
      }
    } else if depth == 2 {
      if mv < 256 {
        "gray8a"
      } else {
        "ya16"
      }
    } else if depth == 3 {
      if mv < 256 {
        "rgb24"
      } else {
        "rgb48"
      }
    } else if depth == 4 {
      if mv < 256 {
        "rgba"
      } else {
        "rgba64"
      }
    } else {
      return Err(invalid)
    }
  } else {
    width = pnm_atoi(cur.get())
    height = pnm_atoi(cur.get())
    if width <= 0 ||
      height <= 0 ||
      width.to_int64() * height.to_int64() > 0x7fffffffL ||
      cur.pos >= data.length() {
      return Err(invalid)
    }
    if pix_fmt != "monowhite" {
      maxval = pnm_atoi(cur.get())
      // an impossible maximum only gets a warning
      if maxval <= 0 || maxval > 65535 {
        maxval = 255
      }
      if maxval >= 256 {
        if pix_fmt == "gray8" {
          pix_fmt = "gray16"
        } else if pix_fmt == "rgb24" {
          pix_fmt = "rgb48"
        } else if pix_fmt == "yuv420p" {
          if maxval < 512 {
            pix_fmt = "yuv420p9"
          } else if maxval < 1024 {
            pix_fmt = "yuv420p10"
          } else {
            pix_fmt = "yuv420p16"
          }
        } else {
          return Err(invalid)
        }
      }
    }
    if !pnm_token_ended_with_space(data, cur.pos) {
      return Err(invalid)
    }
  }
  // the height of a YUV file counts the rows of all three planes
  if pnm_is_yuv(pix_fmt) && ((width & 1) != 0 || height * 2 % 3 != 0) {
    return Err(invalid)
  }
  let yuv_h = if pnm_is_yuv(pix_fmt) { height * 2 / 3 } else { height }
  if width * yuv_h / 8 > data.length() - cur.pos {
    return Err(invalid)
  }
  height = yuv_h
  let mono = pix_fmt == "monowhite" || pix_fmt == "monoblack"
  let components = match pix_fmt {
    "monowhite" | "monoblack" | "gray8" | "gray16" => 1
    "gray8a" | "ya16" => 2
    "rgb24" | "rgb48" => 3
    _ => 4
  }
  let sample_len = if mono { 1 } else if pnm_is_16(pix_fmt) { 16 } else { 8 }
  let row = pnm_row_bytes(pix_fmt, width)
  // the rows of the file, an U and a V row counting for one luma row
  let rows = if pnm_is_yuv(pix_fmt) { height * 3 / 2 } else { height }
  if row * rows > data.length() - cur.pos {
    return Err(invalid)
  }
  let out : Array[Byte] = []
  // the ASCII samples are not aligned to the rows
  let mut pos = cur.pos
  for i in 0..<height {
    let from = cur.pos + i * row
    if kind < 4 || (mono && kind == 7) {
      // ASCII samples, at most six digits and the character after them
      for _j in 0..<(width * components) {
        if kind < 4 {
          // the separators between the samples
          while pos < data.length() && (data[pos] < b'0' || data[pos] > b'9') {
            pos = pos + 1
          }
        }
        if pos >= data.length() {
          return Err(invalid)
        }
        let v = if mono {
          // a single digit
          let d = data[pos].to_int() & 1
          pos = pos + 1
          d
        } else {
          let mut v = 0
          let mut c = 0
          let mut k = 0
          while k < 6 && c >= 0 && c <= 9 {
            v = 10 * v + c
            c = data[pos].to_int() - 0x30
            pos = pos + 1
            k = k + 1
          }
          if v > maxval {
            return Err(invalid)
          }
          v
        }
        let scaled = pnm_scale(v, maxval, sample_len)
        if sample_len == 16 {
          out.push((scaled & 0xff).to_byte())
          out.push((scaled >> 8).to_byte())
        } else if mono {
          // eight samples to a byte, the first one in the high bit
          let bit = _j % 8
          if bit == 0 {
            out.push((scaled << 7).to_byte())
          } else {
            let last = out.length() - 1
            out[last] = out[last] | (scaled << (7 - bit)).to_byte()
          }
        } else {
          out.push(scaled.to_byte())
        }
      }
    } else {
      for j in 0..<row {
        out.push(pnm_file_sample(data, from, j, pix_fmt, maxval))
      }
    }
  }
  if pnm_is_yuv(pix_fmt) {
    // the file gives a row of each chroma plane in turn; the frame keeps
    // the whole U plane before the V plane
    let crow = row / 2
    let from = cur.pos + height * row
    for plane in 0..<2 {
      for i in 0..<(height / 2) {
        let r = from + (i * 2 + plane) * crow
        for j in 0..<crow {
          out.push(pnm_file_sample(data, r, j, pix_fmt, maxval))
        }
      }
    }
  }
  Ok({
    width,
    height,
    pix_fmt,
    bit_depth: pnm_log2(maxval) + 1,
    data: Bytes::from_array(out),
  })
}
