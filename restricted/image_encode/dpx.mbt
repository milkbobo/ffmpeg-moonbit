///|
/// Digital Picture Exchange encoder, adapted from FFmpeg libavcodec/dpxenc.c.
/// Copyright (c) 2011 Peter Ross <pross@xvid.org>
/// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
/// Moved to the restricted encoder package on 2026-12-08.

///|
priv suberror DpxFailure {
  DpxFailure(String)
}

///|
fn dpx_write16(
  out : FixedArray[Byte],
  offset : Int32,
  value : Int32,
  big : Bool,
) -> Unit {
  if big {
    out.unsafe_write_uint16_be(offset, value.to_uint16())
  } else {
    out.unsafe_write_uint16_le(offset, value.to_uint16())
  }
}

///|
fn dpx_write32(
  out : FixedArray[Byte],
  offset : Int32,
  value : Int32,
  big : Bool,
) -> Unit {
  if big {
    out.unsafe_write_uint32_be(offset, value.reinterpret_as_uint())
  } else {
    out.unsafe_write_uint32_le(offset, value.reinterpret_as_uint())
  }
}

///|
/// Write a DPX image from tightly packed gray, RGB, RGBA or ABGR pixels,
/// or from concatenated G, B, R planes for GBRP10/12 input. The main tree
/// calls it back through the `libavcodec` bridge:
///
/// ```text
/// let file = @libavcodec.av_dpx_encode(1, 1, rgb, format="rgb24").unwrap()
/// assert_eq(@libavcodec.av_dpx_decode(file).unwrap().data, rgb)
/// ```
pub fn av_dpx_encode(
  width : Int32,
  height : Int32,
  pixels : BytesView,
  format~ : String,
) -> Result[Bytes, String] {
  Ok(dpx_encode(width, height, pixels, format)) catch {
    DpxFailure(message) => Err(message)
  }
}

///|
fn dpx_encode(
  width : Int32,
  height : Int32,
  pixels : BytesView,
  format : String,
) -> Bytes raise DpxFailure {
  let (descriptor, depth) = match format {
    "gray" | "gray8" => (6, 8)
    "gray16le" | "gray16be" => (6, 16)
    "rgb24" => (50, 8)
    "rgb48le" | "rgb48be" => (50, 16)
    "rgba" => (51, 8)
    "rgba64le" | "rgba64be" => (51, 16)
    "abgr" => (52, 8)
    "gbrp10le" | "gbrp10be" => (50, 10)
    "gbrp12le" | "gbrp12be" => (50, 12)
    _ => raise DpxFailure("Unsupported DPX encoder pixel format")
  }
  let big = format.has_suffix("be")
  let (channels, _) = match @shared.dpx_pixels(descriptor, depth, big) {
    Ok(v) => v
    Err(m) => raise DpxFailure(m)
  }
  let bytes_per_sample = if depth == 8 { 1 } else { 2 }
  let native_stride = channels * bytes_per_sample
  let count = width.to_int64() * height.to_int64()
  if width <= 0 ||
    height <= 0 ||
    count > 0x8000000L / native_stride.to_int64() ||
    pixels.length().to_int64() != count * native_stride.to_int64() {
    raise DpxFailure("Invalid DPX encoder dimensions or input size")
  }
  let row_bytes = if depth == 10 { width * 4 } else { width * native_stride }
  let stride = (row_bytes + 3) & -4
  let header_size = 1664
  let output_size = header_size + height * stride
  let output = FixedArray::make(output_size, (0 : Byte))
  let magic = if big { b"SDPX" } else { b"XPDS" }
  for i, byte in magic {
    output[i] = byte
  }
  for i, byte in b"V1.0" {
    output[8 + i] = byte
  }
  dpx_write32(output, 4, header_size, big)
  dpx_write32(output, 16, output_size, big)
  dpx_write32(output, 20, 1, big)
  dpx_write32(output, 24, header_size, big)
  dpx_write32(output, 660, -1, big)
  dpx_write16(output, 770, 1, big)
  dpx_write32(output, 772, width, big)
  dpx_write32(output, 776, height, big)
  output[800] = descriptor.to_byte()
  output[801] = 4
  output[802] = 4
  output[803] = depth.to_byte()
  dpx_write16(output, 804, if depth == 10 || depth == 12 { 1 } else { 0 }, big)
  dpx_write32(output, 808, header_size, big)
  dpx_write32(output, 1632, 1, big)
  let plane_bytes = count.to_int() * 2
  for y in 0..<height {
    let dest = header_size + y * stride
    if depth == 8 || depth == 16 {
      for i in 0..<row_bytes {
        output[dest + i] = pixels[y * row_bytes + i]
      }
    } else {
      let max_sample = (1 << depth) - 1
      for x in 0..<width {
        let index = (y * width + x) * 2
        let g = @shared.dpx_u16(pixels, index, big)
        let b = @shared.dpx_u16(pixels, index + plane_bytes, big)
        let r = @shared.dpx_u16(pixels, index + 2 * plane_bytes, big)
        if (r | g | b) > max_sample {
          raise DpxFailure("DPX planar sample exceeds the specified depth")
        }
        if depth == 10 {
          dpx_write32(
            output,
            dest + 4 * x,
            (r << 22) | (g << 12) | (b << 2),
            big,
          )
        } else {
          let at = dest + 6 * x
          dpx_write16(output, at, r << 4, big)
          dpx_write16(output, at + 2, g << 4, big)
          dpx_write16(output, at + 4, b << 4, big)
        }
      }
    }
  }
  Bytes::from_array(output[:])
}
