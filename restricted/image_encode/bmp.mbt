///|
/// BMP (Windows and OS/2 bitmap) encoder: `bmpenc.c` of libavcodec.
/// Copyright (c) 2006, 2007 Michel Bardiaux
/// Copyright (c) 2009 Daniel Verkamp <daniel at drv.nu>
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted encoder package on 2026-12-08.

///|
/// `bmp_encode_frame`: a bottom-up BMP with a 40-byte information header.
/// `pixels` holds the rows from top to bottom, each `width` pixels in the
/// packing of `pix_fmt` (`bgra`, `bgr24`, `rgb565le`, `rgb555le`, `rgb444le`,
/// `pal8`, `gray8` or `monob`, whose rows are bits packed seven to a byte
/// from the left); `palette` the 256 R, G, B, A entries of a `pal8` picture.
pub fn av_bmp_encode(
  pixels : Bytes,
  width : Int32,
  height : Int32,
  pix_fmt : String,
  palette~ : Bytes = b"",
) -> Result[Bytes, String] {
  let invalid = "Invalid argument"
  let (bit_count, compression, pal_entries, masks) = match pix_fmt {
    "bgra" => (32, @shared.BMP_RGB, 0, [0L, 0L, 0L])
    "bgr24" => (24, @shared.BMP_RGB, 0, [0L, 0L, 0L])
    "rgb565le" => (16, @shared.BMP_BITFIELDS, 3, [0xF800L, 0x07E0L, 0x001FL])
    "rgb444le" => (16, @shared.BMP_BITFIELDS, 3, [0x0F00L, 0x00F0L, 0x000FL])
    "rgb555le" => (16, @shared.BMP_RGB, 0, [0L, 0L, 0L])
    "pal8" => (8, @shared.BMP_RGB, 256, [0L, 0L, 0L])
    "gray8" => (8, @shared.BMP_RGB, 256, [0L, 0L, 0L])
    "monob" => (1, @shared.BMP_RGB, 2, [0L, 0L, 0L])
    _ => return Err("pixel format not supported: \{pix_fmt}")
  }
  let bytes_per_row = width.to_int() * bit_count
  let bytes_per_row = (bytes_per_row + 7) / 8
  let pad = (4 - bytes_per_row) & 3
  if width <= 0 || height <= 0 || width > 65535 || height > 65535 {
    return Err(invalid)
  }
  if pixels.length() < bytes_per_row * height.to_int() {
    return Err(invalid)
  }
  if pix_fmt == "pal8" && palette.length() < 1024 {
    return Err(invalid)
  }
  let n_bytes_image = height.to_int() * (bytes_per_row + pad)
  let hsize = 14 + 40 + (pal_entries << 2)
  let n_bytes = n_bytes_image + hsize
  let out : Array[Byte] = []
  // BITMAPFILEHEADER
  out.push(b'B')
  out.push(b'M')
  bmp_put_le32(out, n_bytes.to_int64())
  bmp_put_le16(out, 0)
  bmp_put_le16(out, 0)
  bmp_put_le32(out, hsize.to_int64())
  // BITMAPINFOHEADER
  bmp_put_le32(out, 40L)
  bmp_put_le32(out, width.to_int64())
  bmp_put_le32(out, height.to_int64())
  bmp_put_le16(out, 1)
  bmp_put_le16(out, bit_count)
  bmp_put_le32(out, compression)
  bmp_put_le32(out, n_bytes_image.to_int64())
  bmp_put_le32(out, 0L)
  bmp_put_le32(out, 0L)
  bmp_put_le32(out, 0L)
  bmp_put_le32(out, 0L)
  for i in 0..<pal_entries {
    let v = if compression == @shared.BMP_BITFIELDS {
      // the color masks stand in for the palette
      masks[i]
    } else if pix_fmt == "gray8" {
      // the systematic palette of a gray picture is a ramp
      (i.to_int64() << 16) | (i.to_int64() << 8) | i.to_int64()
    } else if pix_fmt == "monob" {
      if i == 0 { 0L } else { 0xFFFFFFL }
    } else {
      // the palette is stored blue, green, red in the file
      (palette[i * 4 + 2].to_int64() << 16) |
      (palette[i * 4 + 1].to_int64() << 8) |
      palette[i * 4].to_int64()
    }
    bmp_put_le32(out, v)
  }
  let row_stride = (width.to_int() * bit_count + 7) / 8
  // the rows go from the bottom up
  for i in 0..<height.to_int() {
    let from = (height.to_int() - 1 - i) * row_stride
    for j in 0..<bytes_per_row {
      out.push(pixels[from + j])
    }
    for _j in 0..<pad {
      out.push(0)
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn bmp_put_le16(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
fn bmp_put_le32(out : Array[Byte], v : Int64) -> Unit {
  bmp_put_le16(out, v.to_int())
  bmp_put_le16(out, (v >> 16).to_int())
}
