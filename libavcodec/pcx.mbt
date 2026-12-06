// PC Paintbrush decoder, adapted from FFmpeg libavcodec/pcx.c.
// Copyright (c) 2007, 2008 Ivo van Poorten
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// Packed RGB24 or PAL8. For PAL8, data contains the tightly packed index
/// rows followed by 256 BGRA entries, matching FFmpeg's rawvideo layout.
pub(all) struct PcxImage {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
}

///|
priv suberror PcxFailure {
  PcxFailure(String)
}

///|
fn pcx_read_row(
  input : BytesView,
  start : Int32,
  row : FixedArray[Byte],
  compressed : Bool,
) -> Int32 raise PcxFailure {
  let mut pos = start
  let mut written = 0
  while written < row.length() {
    if pos >= input.length() {
      raise PcxFailure("Truncated PCX scanline")
    }
    let mut value = input[pos]
    pos += 1
    let count = if compressed && value >= 0xc0 {
      let count = value.to_int() & 63
      if count == 0 || pos >= input.length() || count > row.length() - written {
        raise PcxFailure("Invalid PCX run")
      }
      value = input[pos]
      pos += 1
      count
    } else {
      1
    }
    for i in written..<(written + count) {
      row[i] = value
    }
    written += count
  }
  pos
}

///|
/// Decode a PCX image, including packed and planar 1–4 bit indices, 8-bit
/// indices with a trailing palette, and 24-bit planar RGB.
///
/// ```mbt check
/// test {
///   let rgb = b"\xff\x00\x00"
///   let file = @libavcodec.av_pcx_encode(1, 1, rgb, format="rgb24").unwrap()
///   let image = @libavcodec.av_pcx_decode(file).unwrap()
///   assert_eq(image.data, rgb)
/// }
/// ```
pub fn av_pcx_decode(input : BytesView) -> Result[PcxImage, String] {
  Ok(pcx_decode(input)) catch {
    PcxFailure(message) => Err(message)
  }
}

///|
fn pcx_decode(input : BytesView) -> PcxImage raise PcxFailure {
  if input.length() < 128 || input[0] != 10 || input[1] > 5 || input[2] > 1 {
    raise PcxFailure("Invalid PCX header")
  }
  let width = input.unsafe_read_uint16_le(8).to_int() -
    input.unsafe_read_uint16_le(4).to_int() +
    1
  let height = input.unsafe_read_uint16_le(10).to_int() -
    input.unsafe_read_uint16_le(6).to_int() +
    1
  let bits = input[3].to_int()
  let planes = input[65].to_int()
  let stride = input.unsafe_read_uint16_le(66).to_int()
  let channels = match (planes, bits) {
    (3, 8) => 3
    (1, 1 | 2 | 4 | 8) | (2 | 3 | 4, 1) => 1
    _ => raise PcxFailure("Unsupported PCX plane layout")
  }
  let size = width.to_int64() * height.to_int64() * channels.to_int64()
  if width <= 0 ||
    height <= 0 ||
    size > 0x8000000L ||
    stride < (width * bits + 7) / 8 {
    raise PcxFailure("Invalid PCX dimensions or plane stride")
  }
  let trailing_palette = channels == 1 && bits == 8
  let end = if trailing_palette { input.length() - 769 } else { input.length() }
  if end < 128 || (trailing_palette && input[end] != 12) {
    raise PcxFailure("Missing PCX palette")
  }
  let row_size = stride * planes
  let compressed = input[2] == 1
  let minimum_row_size = if compressed {
    (row_size + 62) / 63
  } else {
    row_size
  }
  if minimum_row_size > (end - 128) / height {
    raise PcxFailure("Truncated PCX image data")
  }
  let palette_size = if channels == 1 { 1024 } else { 0 }
  let pixels = FixedArray::make(size.to_int() + palette_size, (0 : Byte))
  let row = FixedArray::make(row_size, (0 : Byte))
  let raster = input[:end]
  let mut pos = 128
  for y in 0..<height {
    pos = pcx_read_row(raster, pos, row, compressed)
    let start = y * width * channels
    if channels == 3 {
      for x in 0..<width {
        for plane in 0..<3 {
          pixels[start + 3 * x + plane] = row[plane * stride + x]
        }
      }
    } else if planes == 1 {
      let mask = (1 << bits) - 1
      for x in 0..<width {
        let bit = x * bits
        pixels[start + x] = ((row[bit / 8].to_int() >> (8 - bits - bit % 8)) &
        mask).to_byte()
      }
    } else {
      for x in 0..<width {
        let mut index = 0
        for plane in 0..<planes {
          let value = (row[plane * stride + x / 8].to_int() >> (7 - x % 8)) & 1
          index = index | (value << plane)
        }
        pixels[start + x] = index.to_byte()
      }
    }
  }
  let palette_start = size.to_int()
  if trailing_palette || (channels == 1 && bits * planes > 1) {
    let (start, count) = if trailing_palette {
      (end + 1, 256)
    } else {
      (16, 16)
    }
    for i in 0..<count {
      let src = start + 3 * i
      let dst = palette_start + 4 * i
      pixels[dst] = input[src + 2]
      pixels[dst + 1] = input[src + 1]
      pixels[dst + 2] = input[src]
      pixels[dst + 3] = 255
    }
  } else if channels == 1 {
    pixels[palette_start + 3] = 255
    for i in 4..<8 {
      pixels[palette_start + i] = 255
    }
  }
  {
    width,
    height,
    pix_fmt: if channels == 3 {
      "rgb24"
    } else {
      "pal8"
    },
    data: Bytes::from_array(pixels[:]),
  }
}
