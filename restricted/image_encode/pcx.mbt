///|
/// PC Paintbrush encoder, adapted from FFmpeg libavcodec/pcxenc.c.
/// Copyright (c) 2009 Daniel Verkamp <daniel at drv.nu>
/// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
/// Moved to the restricted encoder package on 2026-12-08.

///|
priv suberror PcxFailure {
  PcxFailure(String)
}

///|
fn pcx_put_run(output : Array[Byte], value : Byte, count : Int32) -> Unit {
  if count != 1 || value >= 0xc0 {
    output.push((0xc0 | count).to_byte())
  }
  output.push(value)
}

///|
fn pcx_palette_color(format : String, i : Int32, palette : BytesView) -> Int32 {
  let (r, g, b) = match format {
    "pal8" =>
      (
        palette[4 * i + 2].to_int(),
        palette[4 * i + 1].to_int(),
        palette[4 * i].to_int(),
      )
    "gray" | "gray8" => (i, i, i)
    "rgb8" => ((i >> 5) * 36, ((i >> 2) & 7) * 36, (i & 3) * 85)
    "bgr8" => ((i & 7) * 36, ((i >> 3) & 7) * 36, (i >> 6) * 85)
    "rgb4_byte" => ((i >> 3) * 255, ((i >> 1) & 3) * 85, (i & 1) * 255)
    "bgr4_byte" => ((i & 1) * 255, ((i >> 1) & 3) * 85, (i >> 3) * 255)
    "monob" if i == 1 => (255, 255, 255)
    _ => (0, 0, 0)
  }
  (r << 16) + (g << 8) + b
}

///|
fn pcx_put_palette(
  output : Array[Byte],
  format : String,
  count : Int32,
  palette : BytesView,
) -> Unit {
  for i in 0..<count {
    let color = pcx_palette_color(format, i, palette)
    output.push((color >> 16).to_byte())
    output.push((color >> 8).to_byte())
    output.push(color.to_byte())
  }
}

///|
/// Encode one tightly packed frame. For PAL8, append 1024 bytes of BGRA
/// palette to the indices. MONOB rows use MSB-first packed bits.
pub fn av_pcx_encode(
  width : Int32,
  height : Int32,
  pixels : BytesView,
  format~ : String,
) -> Result[Bytes, String] {
  Ok(pcx_encode(width, height, pixels, format)) catch {
    PcxFailure(message) => Err(message)
  }
}

///|
fn pcx_encode(
  width : Int32,
  height : Int32,
  pixels : BytesView,
  format : String,
) -> Bytes raise PcxFailure {
  if width <= 0 || height <= 0 || width > 65535 || height > 65535 {
    raise PcxFailure("Invalid PCX dimensions")
  }
  let (bits, planes) = match format {
    "rgb24" => (8, 3)
    "monob" => (1, 1)
    "gray" | "gray8" | "pal8" | "rgb8" | "bgr8" | "rgb4_byte" | "bgr4_byte" =>
      (8, 1)
    _ => raise PcxFailure("Unsupported PCX input pixel format")
  }
  let plane_size = (width * bits + 7) / 8
  let stride = (plane_size + 1) & -2
  let frame_size = plane_size.to_int64() * planes.to_int64() * height.to_int64()
  let palette_size = if format == "pal8" { 1024L } else { 0L }
  if stride > 65535 ||
    frame_size > 0x8000000L ||
    pixels.length().to_int64() != frame_size + palette_size {
    raise PcxFailure("Invalid PCX input size")
  }
  let palette = pixels[frame_size.to_int():]
  let output : Array[Byte] = [10, 5, 1, bits.to_byte(), 0, 0, 0, 0]
  for v in [width - 1, height - 1, 0, 1] {
    output.push(v.to_byte())
    output.push((v >> 8).to_byte())
  }
  pcx_put_palette(output, format, 16, palette)
  output.push(0)
  output.push(planes.to_byte())
  output.push(stride.to_byte())
  output.push((stride >> 8).to_byte())
  for _ in output.length()..<128 {
    output.push(0)
  }
  for y in 0..<height {
    for plane in 0..<planes {
      let start = y * plane_size * planes + plane
      let mut value = pixels[start]
      let mut count = 1
      for i in 1..<stride {
        let next : Byte = if i == plane_size {
          0
        } else {
          pixels[start + i * planes]
        }
        if next == value && count < 63 {
          count += 1
        } else {
          pcx_put_run(output, value, count)
          count = 1
          value = next
        }
      }
      pcx_put_run(output, value, count)
    }
  }
  if planes == 1 && bits == 8 {
    output.push(12)
    pcx_put_palette(output, format, 256, palette)
  }
  Bytes::from_array(output)
}
