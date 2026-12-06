// Digital Picture Exchange decoder, adapted from FFmpeg libavcodec/dpx.c.
// Copyright (c) 2009 Jimmy Christensen
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// DPX pixels in FFmpeg's native layout. GBR(P/A) planes are concatenated
/// in G, B, R, A order, with 10- and 12-bit samples in little-endian words.
pub(all) struct DpxImage {
  width : Int32
  height : Int32
  bit_depth : Int32
  pix_fmt : String
  data : Bytes
}

///|
priv suberror DpxFailure {
  DpxFailure(String)
}

///|
fn dpx_u16(data : BytesView, offset : Int32, big_endian : Bool) -> Int32 {
  if big_endian {
    data.unsafe_read_uint16_be(offset).to_int()
  } else {
    data.unsafe_read_uint16_le(offset).to_int()
  }
}

///|
fn dpx_u32(data : BytesView, offset : Int32, big_endian : Bool) -> UInt32 {
  if big_endian {
    data.unsafe_read_uint32_be(offset)
  } else {
    data.unsafe_read_uint32_le(offset)
  }
}

///|
fn dpx_pixels(
  descriptor : Int32,
  depth : Int32,
  big_endian : Bool,
) -> (Int32, String) raise DpxFailure {
  let order = if big_endian { "be" } else { "le" }
  match (descriptor, depth) {
    (1 | 2 | 3 | 4 | 6, 8) => (1, "gray")
    (6, 10) => (1, "gray10le")
    (6, 12) => (1, "gray12le")
    (6, 16) => (1, "gray16" + order)
    (50, 8) => (3, "rgb24")
    (50, 10) => (3, "gbrp10le")
    (50, 12) => (3, "gbrp12le")
    (50, 16) => (3, "rgb48" + order)
    (51, 8) => (4, "rgba")
    (51, 10) => (4, "gbrap10le")
    (51, 12) => (4, "gbrap12le")
    (51, 16) => (4, "rgba64" + order)
    (52, 8) => (4, "abgr")
    _ => raise DpxFailure("Unsupported DPX descriptor or bit depth")
  }
}

///|
fn dpx_unpack_sample(
  data : BytesView,
  row : Int32,
  index : Int32,
  depth : Int32,
  packing : Int32,
  gray : Bool,
  big_endian : Bool,
) -> Int32 {
  let value = if depth == 10 {
    let word = dpx_u32(data, row + index / 3 * 4, big_endian)
    let slot = if gray { index % 3 } else { 2 - index % 3 }
    word >> (10 * slot + (if packing == 1 { 2 } else { 0 }))
  } else if packing != 0 {
    let word = dpx_u16(data, row + index * 2, big_endian)
    (word >> (if packing == 1 { 4 } else { 0 })).reinterpret_as_uint()
  } else {
    let bit = index * 12
    let offset = row + bit / 32 * 4
    let shift = bit % 32
    let word = dpx_u32(data, offset, big_endian) >> shift
    if shift > 20 {
      word | (dpx_u32(data, offset + 4, big_endian) << (32 - shift))
    } else {
      word
    }
  }
  value.reinterpret_as_int() & ((1 << depth) - 1)
}

///|
/// Decode one uncompressed grayscale, RGB, RGBA or ABGR image element.
pub fn av_dpx_decode(data : BytesView) -> Result[DpxImage, String] {
  Ok(dpx_decode(data)) catch {
    DpxFailure(message) => Err(message)
  }
}

///|
fn dpx_decode(data : BytesView) -> DpxImage raise DpxFailure {
  if data.length() <= 1634 {
    raise DpxFailure("Truncated DPX header")
  }
  let big_endian = if data[:4] == b"SDPX" {
    true
  } else if data[:4] == b"XPDS" {
    false
  } else {
    raise DpxFailure("Invalid DPX magic")
  }
  if dpx_u16(data, 770, big_endian) != 1 || dpx_u16(data, 806, big_endian) != 0 {
    raise DpxFailure("DPX requires one uncompressed image element")
  }
  let sign = dpx_u32(data, 780, big_endian)
  if dpx_u32(data, 660, big_endian) != 0xffffffff ||
    (sign != 0 && sign != 0xffffffff) {
    raise DpxFailure("Encrypted or signed DPX samples are unsupported")
  }
  let offset = dpx_u32(data, 4, big_endian).reinterpret_as_int()
  let width = dpx_u32(data, 772, big_endian).reinterpret_as_int()
  let height = dpx_u32(data, 776, big_endian).reinterpret_as_int()
  let depth = data[803].to_int()
  let packing = dpx_u16(data, 804, big_endian)
  let (channels, pix_fmt) = dpx_pixels(data[800].to_int(), depth, big_endian)
  let native_bytes = if depth == 8 { 1 } else { 2 }
  let pixel_count = width.to_int64() * height.to_int64()
  if width <= 0 ||
    height <= 0 ||
    offset < 1634 ||
    offset >= data.length() ||
    pixel_count > 0x8000000L / (channels * native_bytes).to_int64() {
    raise DpxFailure("Invalid DPX dimensions or pixel offset")
  }
  if packing > 2 ||
    (depth == 10 && packing == 0) ||
    ((depth == 8 || depth == 16) && packing != 0) {
    raise DpxFailure("Unsupported DPX packing")
  }
  let samples = width * channels
  let row_bytes = match depth {
    10 => (samples + 2) / 3 * 4
    12 if packing == 0 => (samples * 12 + 31) / 32 * 4
    _ => samples * native_bytes
  }
  let available = (data.length() - offset).to_int64()
  let declared_pad = dpx_u32(data, 812, big_endian)
  let stride = if declared_pad != 0 && declared_pad != 0xffffffff {
    let wide_stride = row_bytes.to_int64() + declared_pad.to_int64()
    if wide_stride > available / height.to_int64() {
      raise DpxFailure("Truncated DPX row padding")
    }
    wide_stride.to_int()
  } else {
    let aligned = (row_bytes + 3) & -4
    if aligned.to_int64() * height.to_int64() <= available {
      aligned
    } else {
      row_bytes
    }
  }
  if stride.to_int64() * height.to_int64() > available {
    raise DpxFailure("Truncated DPX raster")
  }
  let size = pixel_count.to_int() * channels * native_bytes
  let pixels = if depth == 8 || depth == 16 {
    Bytes::makei(size, i => {
      data[offset + i / row_bytes * stride + i % row_bytes]
    })
  } else {
    let output = FixedArray::make(size, (0 : Byte))
    let plane_size = pixel_count.to_int()
    for y in 0..<height {
      let row = offset + y * stride
      for x in 0..<width {
        for component in 0..<channels {
          let sample = dpx_unpack_sample(
            data,
            row,
            x * channels + component,
            depth,
            packing,
            channels == 1,
            big_endian,
          )
          let plane = if channels == 1 || component == 3 {
            component
          } else {
            (component + 2) % 3
          }
          let at = (plane * plane_size + y * width + x) * 2
          output[at] = sample.to_byte()
          output[at + 1] = (sample >> 8).to_byte()
        }
      }
    }
    Bytes::from_array(output[:])
  }
  { width, height, bit_depth: depth, pix_fmt, data: pixels, }
}
