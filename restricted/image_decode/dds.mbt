// DirectDraw Surface image decoder, adapted from FFmpeg libavcodec/dds.c.
// Copyright (C) 2015 Vittorio Giovara <vittorio.giovara@gmail.com>
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Moved to the restricted decoder package on 2026-12-08.

///|
/// The top-level DDS image, with tightly packed rows in FFmpeg pixel format.
pub struct DdsImage {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
}

///|
pub fn DdsImage::width(self : DdsImage) -> Int32 {
  self.width
}

///|
pub fn DdsImage::height(self : DdsImage) -> Int32 {
  self.height
}

///|
pub fn DdsImage::pix_fmt(self : DdsImage) -> String {
  self.pix_fmt
}

///|
pub fn DdsImage::data(self : DdsImage) -> Bytes {
  self.data
}

///|
priv suberror DdsFailure {
  DdsFailure(String)
}

///|
priv enum DdsBlock {
  Bc1
  Bc2(premultiplied~ : Bool)
  Bc3(premultiplied~ : Bool)
  Bc4(signed~ : Bool)
  Bc5(signed~ : Bool, swap_rg~ : Bool)
}

///|
fn dds_block_format(data : BytesView) -> (DdsBlock, Int32) raise DdsFailure {
  match data[84:88] {
    [b'D', b'X', b'T', b'1'] => (Bc1, 128)
    [b'D', b'X', b'T', b'2'] => (Bc2(premultiplied=true), 128)
    [b'D', b'X', b'T', b'3'] => (Bc2(premultiplied=false), 128)
    [b'D', b'X', b'T', b'4'] => (Bc3(premultiplied=true), 128)
    [b'D', b'X', b'T', b'5'] => (Bc3(premultiplied=false), 128)
    [b'A', b'T', b'I', b'1'] | [b'B', b'C', b'4', b'U'] =>
      (Bc4(signed=false), 128)
    [b'B', b'C', b'4', b'S'] => (Bc4(signed=true), 128)
    [b'A', b'T', b'I', b'2'] => (Bc5(signed=false, swap_rg=true), 128)
    [b'B', b'C', b'5', b'U'] => (Bc5(signed=false, swap_rg=false), 128)
    [b'B', b'C', b'5', b'S'] => (Bc5(signed=true, swap_rg=false), 128)
    [b'D', b'X', b'1', b'0'] => {
      if data.length() < 148 {
        raise DdsFailure("Truncated DDS DX10 header")
      }
      let format = match data.unsafe_read_uint32_le(128) {
        70..<=72 => Bc1
        73..<=75 => Bc2(premultiplied=false)
        76..<=78 => Bc3(premultiplied=false)
        79 | 80 => Bc4(signed=false)
        81 => Bc4(signed=true)
        82 | 83 => Bc5(signed=false, swap_rg=false)
        84 => Bc5(signed=true, swap_rg=false)
        _ => raise DdsFailure("Unsupported DDS DXGI format")
      }
      (format, 148)
    }
    _ => raise DdsFailure("Unsupported DDS FourCC")
  }
}

///|
fn dds_raw_format(data : BytesView) -> (String, Int32) raise DdsFailure {
  let bits = data.unsafe_read_uint32_le(88)
  let red = data.unsafe_read_uint32_le(92)
  let green = data.unsafe_read_uint32_le(96)
  let blue = data.unsafe_read_uint32_le(100)
  let alpha = data.unsafe_read_uint32_le(104)
  match (bits, red, green, blue, alpha) {
    (8, 0xff, 0, 0, 0) | (8, 0, 0, 0, 0xff) => ("gray", 1)
    (16, 0xff, 0, 0, 0xff00) => ("ya8", 2)
    (16, 0xffff, 0, 0, 0) => ("gray16le", 2)
    (16, 0x7c00, 0x3e0, 0x1f, 0 | 0x8000) => ("rgb555le", 2)
    (16, 0xf800, 0x7e0, 0x1f, 0) => ("rgb565le", 2)
    (24, 0xff0000, 0xff00, 0xff, 0) => ("bgr24", 3)
    (32, 0xff0000, 0xff00, 0xff, 0) => ("bgr0", 4)
    (32, 0xff, 0xff00, 0xff0000, 0) => ("rgb0", 4)
    (32, 0xff0000, 0xff00, 0xff, 0xff000000) => ("bgra", 4)
    (32, 0xff, 0xff00, 0xff0000, 0xff000000) => ("rgba", 4)
    _ => raise DdsFailure("Unsupported DDS pixel masks")
  }
}

///|
/// Decode the first surface at level zero of a DirectDraw Surface image.
/// Supports DXT1–DXT5,
/// ATI1/ATI2, BC1–BC5 (including DX10 headers), and common packed legacy
/// RGB and grayscale formats. BC images decode to RGBA.
///
/// ```text
/// test {
///   assert_true(@libavcodec.av_dds_decode(b"DDS ") is Err(_))
/// }
/// ```
pub fn av_dds_decode(data : BytesView) -> Result[DdsImage, String] {
  Ok(dds_decode(data)) catch {
    DdsFailure(message) => Err(message)
  }
}

///|
fn dds_decode(data : BytesView) -> DdsImage raise DdsFailure {
  if data.length() < 128 ||
    data[:4] != b"DDS " ||
    data.unsafe_read_uint32_le(4) != 124 ||
    data.unsafe_read_uint32_le(76) != 32 {
    raise DdsFailure("Invalid DDS header")
  }
  let width = data.unsafe_read_uint32_le(16).reinterpret_as_int()
  let height = data.unsafe_read_uint32_le(12).reinterpret_as_int()
  let pixels = width.to_int64() * height.to_int64()
  if width <= 0 || height <= 0 || pixels > 0x2000000L {
    raise DdsFailure("Invalid DDS dimensions")
  }
  let flags = data.unsafe_read_uint32_le(80)
  let compressed = (flags & 4) != 0
  let special = match data[44:48] {
    [b'A', b'E', b'X', b'P']
    | [b'Y', b'C', b'G', b'1']
    | [b'Y', b'C', b'G', b'2'] => true
    _ => false
  }
  // A compressed surface can store a vendor swizzle tag in rgbBitCount.
  let swizzled = match data[88:92] {
    [b'A', b'2', b'X', b'Y']
    | [b'x', b'G', b'B', b'R']
    | [b'x', b'R', b'B', b'G']
    | [b'R', b'B', b'x', b'G']
    | [b'R', b'G', b'x', b'B']
    | [b'R', b'x', b'B', b'G']
    | [b'x', b'G', b'x', b'R']
    | [b'A', b'2', b'D', b'5'] => true
    _ => false
  }
  if special || swizzled || (flags & 0x80000000) != 0 {
    raise DdsFailure("Unsupported DDS texture post-processing")
  }
  let (pix_fmt, pixels) = if compressed {
    let (format, offset) = dds_block_format(data)
    ("rgba", dds_decode_blocks(data[offset:], width, height, format))
  } else {
    if (flags & 32) != 0 {
      raise DdsFailure("Unsupported DDS palette")
    }
    let (pix_fmt, bytes_per_pixel) = dds_raw_format(data)
    let size = pixels.to_int() * bytes_per_pixel
    if size > data.length() - 128 {
      raise DdsFailure("Truncated DDS pixels")
    }
    (pix_fmt, data[128:128 + size].to_owned())
  }
  { width, height, pix_fmt, data: pixels, }
}
