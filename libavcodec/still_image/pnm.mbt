///|
/// PNM image decoder and encoder: `pnm.c`, `pnmdec.c` and `pnmenc.c` of
/// libavcodec. The types P1 to P7 (PBM, PGM, PPM, PAM), binary and ASCII.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A PNM picture: `width` x `height` pixels in the native packing of `pix_fmt`
/// (an FFmpeg pixel-format name), its planes one after the other. The 16-bit
/// formats (`gray16`, `rgb48`, `ya16`, `rgba64`, `yuv420p9`, `yuv420p10`,
/// `yuv420p16`) hold little-endian words as FFmpeg's frames do; the file has
/// big-endian ones.
pub(all) struct PnmImage {
  width : Int32
  height : Int32
  pix_fmt : String
  /// `av_log2(maxval) + 1`
  bit_depth : Int32
  data : Bytes
}

///|
pub fn PnmImage::width(self : PnmImage) -> Int32 {
  self.width
}

///|
pub fn PnmImage::height(self : PnmImage) -> Int32 {
  self.height
}

///|
pub fn PnmImage::pix_fmt(self : PnmImage) -> String {
  self.pix_fmt
}

///|
pub fn PnmImage::bit_depth(self : PnmImage) -> Int32 {
  self.bit_depth
}

///|
/// The planes one after the other, packed formats as they are stored.
pub fn PnmImage::data(self : PnmImage) -> Bytes {
  self.data
}

///|
fn pnm_is_yuv(pix_fmt : String) -> Bool {
  pix_fmt.has_prefix("yuv420p")
}

///|
/// The samples of the pixel format are 16-bit words (two bytes each).
fn pnm_is_16(pix_fmt : String) -> Bool {
  match pix_fmt {
    "gray16" | "ya16" | "rgb48" | "rgba64" => true
    _ => pnm_is_yuv(pix_fmt) && pix_fmt != "yuv420p"
  }
}

///|
/// The bytes one row of the luma (or only) plane takes.
fn pnm_row_bytes(pix_fmt : String, width : Int) -> Int {
  if pix_fmt == "monowhite" || pix_fmt == "monoblack" {
    (width + 7) >> 3
  } else if pnm_is_yuv(pix_fmt) {
    width * (if pnm_is_16(pix_fmt) { 2 } else { 1 })
  } else {
    width *
    (match pix_fmt {
      "gray8" => 1
      "gray8a" => 2
      "gray16" => 2
      "ya16" => 4
      "rgb24" => 3
      "rgb48" => 6
      "rgba" => 4
      _ => 8
    })
  }
}

///|
fn pnm_log2(v : Int) -> Int {
  let mut n = 0
  let mut v = v
  while v > 1 {
    v = v / 2
    n = n + 1
  }
  n
}

///|
fn pnm_space(c : Int) -> Bool {
  c == 0x20 || c == 0x0a || c == 0x0d || c == 0x09
}

///|
/// The cursor of the header parser.
priv struct PnmCursor {
  data : Bytes
  mut pos : Int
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
    } else if not(pnm_space(c)) {
      break
    }
  }
  let out : Array[Byte] = []
  while self.pos < end && not(pnm_space(c)) && out.length() < 31 {
    out.push(c.to_byte())
    c = self.data[self.pos].to_int()
    self.pos = self.pos + 1
  }
  out
}

///|
/// `atoi`: the decimal number at the start of a token, as far as it fits an
/// `int`.
fn pnm_atoi(token : Array[Byte]) -> Int {
  let mut v = 0L
  let mut negative = false
  for b in token {
    if b == b' ' || b == b'+' {
      continue
    } else if b == b'-' {
      negative = not(negative)
    } else if b >= b'0' && b <= b'9' {
      v = v * 10 + (b.to_int() - 0x30).to_int64()
      if v > 0x7fffffffL {
        v = 0x7fffffffL
      }
    } else {
      break
    }
  }
  if negative { -(v.to_int()) } else { v.to_int() }
}

///|
/// The character the last token ended with is a space.
fn pnm_token_ended_with_space(data : Bytes, pos : Int) -> Bool {
  pos > 0 && pnm_space(data[pos - 1].to_int())
}

///|
/// The scaled value of an ASCII sample.
fn pnm_scale(v : Int, maxval : Int, sample_len : Int) -> Int {
  (((1 << sample_len) - 1) * v + (maxval / 2)) / maxval
}

///|
fn pnm_be16(d : Bytes, at : Int) -> Int {
  (d[at].to_int() << 8) | d[at + 1].to_int()
}

///|
/// `pnm_decode_frame`. With `yuv` set the picture is a `pgmyuv` one: a P5
/// file of planar YUV.
pub fn av_pnm_decode(data : Bytes, yuv~ : Bool = false) -> Result[PnmImage, String] {
  let invalid = "Invalid data found when processing input"
  let cur : PnmCursor = { data, pos: 0 }
  if data.length() < 3 || data[0] != b'P' {
    return Err(invalid)
  }
  if data[1] < b'1' || data[1] > b'7' {
    // the float formats (PFM, PHM) are not ported
    if data[1] == b'f' || data[1] == b'F' || data[1] == b'h' || data[1] == b'H' {
      return Err("not implemented")
    }
    return Err(invalid)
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
    if not(pnm_token_ended_with_space(data, cur.pos)) {
    return Err(invalid)
    }
    if w <= 0 ||
      h <= 0 ||
      mv <= 0 ||
      mv > 65535 ||
      depth <= 0 ||
      not(tuple) ||
      cur.pos >= data.length() {
    return Err(invalid)
    }
    width = w
    height = h
    maxval = mv
    pix_fmt = if depth == 1 {
      if mv == 1 { "monoblack" } else if mv < 256 { "gray8" } else { "gray16" }
    } else if depth == 2 {
      if mv < 256 { "gray8a" } else { "ya16" }
    } else if depth == 3 {
      if mv < 256 { "rgb24" } else { "rgb48" }
    } else if depth == 4 {
      if mv < 256 { "rgba" } else { "rgba64" }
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
    if not(pnm_token_ended_with_space(data, cur.pos)) {
    return Err(invalid)
    }
  }
  // the height of a YUV file counts the rows of all three planes
  if pnm_is_yuv(pix_fmt) && ((width & 1) != 0 || (height * 2) % 3 != 0) {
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
    width: width,
    height: height,
    pix_fmt,
    bit_depth: pnm_log2(maxval) + 1,
    data: Bytes::from_array(out),
  })
}

///|
/// Byte `j` of a row in the frame, from a file that holds big-endian words
/// when the samples are 16-bit and scales the samples of an unusual maximum.
fn pnm_file_sample(
  data : Bytes,
  row : Int,
  j : Int,
  pix_fmt : String,
  maxval : Int,
) -> Byte {
  if pnm_is_16(pix_fmt) {
    let v = pnm_be16(data, row + (j / 2) * 2)
    let scaled = if pix_fmt == "yuv420p9" || pix_fmt == "yuv420p10" {
      v
    } else if maxval < 65535 {
      let f = (65535 * 32768 + maxval / 2) / maxval
      (v * f + 16384) >> 15
    } else {
      v
    }
    if j % 2 == 0 { (scaled & 0xff).to_byte() } else { (scaled >> 8).to_byte() }
  } else if (pix_fmt == "rgb24" || pix_fmt == "gray8") && maxval < 255 {
    let f = (255 * 128 + maxval / 2) / maxval
    ((data[row + j].to_int() * f + 64) >> 7).to_byte()
  } else {
    data[row + j]
  }
}

///|
/// `pnm_encode_frame`: a P4, P5 or P6 file. `image.data` holds the planes as
/// `av_pnm_decode` gives them: `monowhite` (its bits packed from the left, a
/// set bit a white pixel), `gray8`, `gray16`, `rgb24`, `rgb48`, or the Y, U
/// and V planes of a `yuv420p` or `yuv420p16` picture.
pub fn av_pnm_encode(image : PnmImage) -> Result[Bytes, String] {
  let (c, depth) = match image.pix_fmt {
    "monowhite" => (b'4', 0)
    "gray8" => (b'5', 255)
    "gray16" => (b'5', 65535)
    "rgb24" => (b'6', 255)
    "rgb48" => (b'6', 65535)
    "yuv420p" => (b'5', 255)
    "yuv420p16" => (b'5', 65535)
    _ => return Err("pixel format not supported: \{image.pix_fmt}")
  }
  let width = image.width.to_int()
  let height = image.height.to_int()
  if width <= 0 || height <= 0 {
    return Err("Invalid argument")
  }
  let yuv = pnm_is_yuv(image.pix_fmt)
  if yuv && ((width & 1) != 0 || (height & 1) != 0) {
    return Err("pgmyuv needs even width and height")
  }
  // a YUV file gives the row count of all three planes
  let header_height = if yuv { height * 3 / 2 } else { height }
  let out : Array[Byte] = []
  out.push(b'P')
  out.push(c)
  out.push(b'\n')
  pnm_put_decimal(out, width)
  out.push(b' ')
  pnm_put_decimal(out, header_height)
  out.push(b'\n')
  if depth != 0 {
    pnm_put_decimal(out, depth)
    out.push(b'\n')
  }
  let row = pnm_row_bytes(image.pix_fmt, width)
  // the rows of the luma (or only) plane, then `height` rows of chroma:
  // one of U and one of V for every second luma row
  let rows = if yuv { height * 2 } else { height }
  for i in 0..<rows {
    let (at, len) = if i < height {
      (i * row, row)
    } else {
      // the frame keeps the whole U plane before the V plane
      let c = i - height
      let crow = row / 2
      (height * row + (c / 2 + (c % 2) * (height / 2)) * crow, crow)
    }
    for j in 0..<len {
      out.push(
        if pnm_is_16(image.pix_fmt) {
          image.data[at + (j / 2) * 2 + (1 - j % 2)]
        } else {
          image.data[at + j]
        },
      )
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn pnm_put_decimal(out : Array[Byte], v : Int) -> Unit {
  let digits : Array[Byte] = []
  let mut v = v
  while v >= 10 {
    digits.push((v % 10 + 0x30).to_byte())
    v = v / 10
  }
  out.push((v + 0x30).to_byte())
  let mut i = digits.length() - 1
  while i >= 0 {
    out.push(digits[i])
    i = i - 1
  }
}
