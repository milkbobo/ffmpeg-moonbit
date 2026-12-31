// Ported from FFmpeg libavcodec/pnmenc.c:
// Copyright (c) 2002, 2003 Fabrice Bellard
///|
/// PNM image encoder. FFmpeg n9.0.3 libavcodec/pnmenc.c,
/// copyright (c) 2002, 2003 Fabrice Bellard.
///
/// LGPL-2.1-or-later, distributed without warranty, including implied
/// merchantability or fitness for a particular purpose. See LICENSE.md.
/// Moved to the independent MoonBit encoder package on 2026-12-08.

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
      (height * row + (c / 2 + c % 2 * (height / 2)) * crow, crow)
    }
    for j in 0..<len {
      out.push(
        if pnm_is_16(image.pix_fmt) {
          image.data[at + j / 2 * 2 + (1 - j % 2)]
        } else {
          image.data[at + j]
        },
      )
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn pnm_put_decimal(out : Array[Byte], v : Int32) -> Unit {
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
