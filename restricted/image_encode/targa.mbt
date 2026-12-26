///|
/// Truevision Targa (TGA) image encoder: `targaenc.c` of libavcodec.
/// Copyright (c) 2007 Bobby Bingham
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted encoder package on 2026-12-08.

///|
priv suberror TargaFailure {
  TargaFailure(String)
}

///|
/// `ff_rle_encode` as the Targa encoder calls it: one line of `w` pixels at
/// `from` of `data`, appended to `out`; `None` when `limit` is passed.
fn targa_rle_line(
  out : Array[Byte],
  data : Bytes,
  from : Int,
  bpp : Int,
  w : Int,
  limit : Int,
) -> Result[Int, Unit] {
  let begin = out.length()
  let mut x = 0
  let mut at = from
  while x < w {
    let mut count = @shared.ff_rle_count_pixels(data, at, w - x, bpp, true)
    if count > 1 {
      if out.length() + bpp + 1 > limit {
        return Err(())
      }
      out.push(((count + 0x7F) & 0xFF).to_byte())
      for k in 0..<bpp {
        out.push(data[at + k])
      }
    } else {
      count = @shared.ff_rle_count_pixels(data, at, w - x, bpp, false)
      if out.length() + bpp * count >= limit {
        return Err(())
      }
      out.push(((count - 1) & 0xFF).to_byte())
      for k in 0..<(bpp * count) {
        out.push(data[at + k])
      }
    }
    x = x + count
    at = at + bpp * count
  }
  Ok(out.length() - begin)
}

///|
fn targa_encode(image : @shared.TargaImage, rle : Bool) -> Bytes raise {
  let w = image.width.to_int()
  let h = image.height.to_int()
  if w <= 0 || h <= 0 || w > 65535 || h > 65535 {
    raise TargaFailure("image dimensions too large")
  }
  let mut pal_bpp = 0
  let typ = match image.pix_fmt {
    "pal8" => {
      if image.palette.length() < 1024 {
        raise TargaFailure("a pal8 picture needs its palette")
      }
      pal_bpp = 24
      // a 32-bit palette only when some entry is not opaque
      for i in 0..<256 {
        if image.palette[i * 4 + 3] != b'\xFF' {
          pal_bpp = 32
          break
        }
      }
      1
    }
    "gray8" => 3
    "rgb555le" | "bgr24" | "bgra" => 2
    _ => raise TargaFailure("Pixel format not supported")
  }
  let bpp = @shared.targa_bytes_per_pixel(image.pix_fmt)
  let picsize = w * h * bpp
  // FFmpeg measures the room for the run-length coding in the whole picture
  // buffer, the palette of a `pal8` picture included
  let room = picsize + (if image.pix_fmt == "pal8" { 1024 } else { 0 })
  let data = image.data
  if data.length() < picsize {
    raise TargaFailure("the frame is shorter than the picture")
  }
  let out : Array[Byte] = []
  for _ in 0..<18 {
    out.push(0)
  }
  // the header: most fields stay zero
  out[1] = if image.pix_fmt == "pal8" { 1 } else { 0 }
  out[2] = typ.to_byte()
  if image.pix_fmt == "pal8" {
    out[6] = 1 // the palette has 256 entries
    out[7] = pal_bpp.to_byte()
  }
  out[12] = (w & 0xFF).to_byte()
  out[13] = (w >> 8).to_byte()
  out[14] = (h & 0xFF).to_byte()
  out[15] = (h >> 8).to_byte()
  out[16] = (bpp * 8).to_byte()
  // the origin is top left; the low bits give the alpha depth
  out[17] = if image.pix_fmt == "bgra" { 0x28 } else { 0x20 }
  if image.pix_fmt == "pal8" {
    for i in 0..<256 {
      out.push(image.palette[i * 4])
      out.push(image.palette[i * 4 + 1])
      out.push(image.palette[i * 4 + 2])
      if pal_bpp == 32 {
        out.push(image.palette[i * 4 + 3])
      }
    }
  }
  // run-length coding is used when it fits in the size of the plain picture
  let header_end = out.length()
  let mut coded = false
  if rle {
    let limit = out.length() + room
    coded = true
    for y in 0..<h {
      if targa_rle_line(out, data, y * w * bpp, bpp, w, limit) is Err(_) {
        coded = false
        break
      }
    }
  }
  if !coded {
    // the lines that were coded already go
    while out.length() > header_end {
      let _ = out.pop()
    }
    for k in 0..<picsize {
      out.push(data[k])
    }
  } else {
    out[2] = (out[2].to_int() | 8).to_byte()
  }
  // the footer the standard recommends
  for b in b"\x00\x00\x00\x00\x00\x00\x00\x00TRUEVISION-XFILE.\x00" {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Encode a picture as a Targa file, run-length coded when `rle` is set (the
/// default) and the coding does not make the picture larger.
pub fn av_targa_encode(
  image : @shared.TargaImage,
  rle~ : Bool = true,
) -> Result[Bytes, String] {
  try {
    Ok(targa_encode(image, rle))
  } catch {
    TargaFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
