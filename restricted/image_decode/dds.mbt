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
  palette : Bytes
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
pub fn DdsImage::palette(self : DdsImage) -> Bytes {
  self.palette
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
  Bc3Ycocg(scaled~ : Bool)
  Bc4(signed~ : Bool)
  Bc5(signed~ : Bool, swap_rg~ : Bool)
}

///|
priv enum DdsPostproc {
  NoPost
  AlphaExp
  NormalMap
  RawYcocg
  SwapAlpha
  SwizzleA2xy
  SwizzleRbxg
  SwizzleRgxb
  SwizzleRxbg
  SwizzleRxgb
  SwizzleXgbr
  SwizzleXrbg
  SwizzleXgxr
}

///|
fn dds_clip_u8(v : Int) -> Byte {
  if v < 0 {
    b'\x00'
  } else if v > 255 {
    b'\xff'
  } else {
    v.to_byte()
  }
}

///|
fn dds_swizzle(buf : Array[Byte], x : Int, y : Int) -> Unit {
  let mut i = 0
  while i + 3 < buf.length() {
    let t = buf[i + x]
    buf[i + x] = buf[i + y]
    buf[i + y] = t
    i += 4
  }
}

///|
fn dds_run_postproc(
  pixels : Bytes,
  postproc : DdsPostproc,
  tex_ratio_is_8 : Bool,
) -> Bytes {
  match postproc {
    NoPost => pixels
    AlphaExp => {
      let buf = pixels.to_array()
      let mut i = 0
      while i + 3 < buf.length() {
        let r = buf[i].to_int()
        let g = buf[i + 1].to_int()
        let b = buf[i + 2].to_int()
        let a = buf[i + 3].to_int()
        buf[i] = (r * a / 255).to_byte()
        buf[i + 1] = (g * a / 255).to_byte()
        buf[i + 2] = (b * a / 255).to_byte()
        buf[i + 3] = b'\xff'
        i += 4
      }
      Bytes::from_array(buf)
    }
    NormalMap => {
      let buf = pixels.to_array()
      let x_off = if tex_ratio_is_8 { 0 } else { 3 }
      let mut i = 0
      while i + 3 < buf.length() {
        let x = buf[i + x_off].to_int()
        let y = buf[i + 1].to_int()
        let d = (255 * 255 - x * x - y * y) / 2
        let z = if d > 0 {
          (d.to_double().sqrt() + 0.5).to_int()
        } else {
          127
        }
        buf[i] = x.to_byte()
        buf[i + 1] = y.to_byte()
        buf[i + 2] = z.to_byte()
        buf[i + 3] = b'\xff'
        i += 4
      }
      Bytes::from_array(buf)
    }
    RawYcocg => {
      let buf = pixels.to_array()
      let mut i = 0
      while i + 3 < buf.length() {
        let a = buf[i].to_int()
        let cg = buf[i + 1].to_int() - 128
        let co = buf[i + 2].to_int() - 128
        let y = buf[i + 3].to_int()
        buf[i] = dds_clip_u8(y + co - cg)
        buf[i + 1] = dds_clip_u8(y + cg)
        buf[i + 2] = dds_clip_u8(y - co - cg)
        buf[i + 3] = a.to_byte()
        i += 4
      }
      Bytes::from_array(buf)
    }
    SwapAlpha => {
      let buf = pixels.to_array()
      let mut i = 0
      while i + 1 < buf.length() {
        let t = buf[i]
        buf[i] = buf[i + 1]
        buf[i + 1] = t
        i += 2
      }
      Bytes::from_array(buf)
    }
    SwizzleA2xy => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 0, 1)
      Bytes::from_array(buf)
    }
    SwizzleRbxg => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 1, 3)
      dds_swizzle(buf, 2, 3)
      Bytes::from_array(buf)
    }
    SwizzleRgxb => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 2, 3)
      Bytes::from_array(buf)
    }
    SwizzleRxbg => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 1, 3)
      Bytes::from_array(buf)
    }
    SwizzleRxgb => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 0, 3)
      Bytes::from_array(buf)
    }
    SwizzleXgbr => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 2, 3)
      dds_swizzle(buf, 0, 3)
      Bytes::from_array(buf)
    }
    SwizzleXrbg => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 1, 3)
      dds_swizzle(buf, 0, 3)
      Bytes::from_array(buf)
    }
    SwizzleXgxr => {
      let buf = pixels.to_array()
      dds_swizzle(buf, 1, 3)
      dds_swizzle(buf, 0, 3)
      dds_swizzle(buf, 0, 1)
      Bytes::from_array(buf)
    }
  }
}

///|
fn dds_pixel_size(pix_fmt : String) -> Int raise DdsFailure {
  match pix_fmt {
    "gray" | "monob" => 1
    "ya8" | "gray16le" | "rgb555le" | "rgb565le" | "uyvy422" | "yuyv422" => 2
    "bgr24" => 3
    "bgra" | "rgba" | "bgr0" | "rgb0" => 4
    "bgra64le" => 8
    _ => raise DdsFailure("Unsupported DDS pixel format")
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
    (16, 0x7c00, 0x3e0, 0x1f, 0) | (16, 0x7c00, 0x3e0, 0x1f, 0x8000) =>
      ("rgb555le", 2)
    (16, 0xf800, 0x7e0, 0x1f, 0) => ("rgb565le", 2)
    (16, 0xff00, 0, 0, 0xff) => ("ya8", 2)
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
/// ATI1/ATI2, BC1–BC5 (including DX10 headers), common packed legacy
/// RGB and grayscale formats, 4/8-bit paletted surfaces and `G1  `
/// monochrome bitmaps. BC images decode to RGBA.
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
  let ddspf_flags = data.unsafe_read_uint32_le(80)
  let was_compressed = (ddspf_flags & 4) != 0
  let mut compressed = was_compressed
  let mut paletted = (ddspf_flags & 32) != 0
  let mut normal_map = (ddspf_flags & 0x80000000) != 0
  if compressed && paletted {
    paletted = false
  }
  let gimp = data[44:48].to_owned()
  let alpha_exponent = gimp == b"AEXP"
  let ycocg_classic = gimp == b"YCG1"
  let ycocg_scaled = gimp == b"YCG2"
  let bpp = data.unsafe_read_uint32_le(88)
  let mut pix_fmt = ""
  let mut block : DdsBlock? = None
  let mut data_offset = 128
  let mut tex_ratio = 0
  let mut postproc = NoPost
  if was_compressed {
    match data[84:88] {
      [b'D', b'X', b'T', b'1'] => {
        block = Some(Bc1)
        tex_ratio = 8
      }
      [b'D', b'X', b'T', b'2'] => {
        block = Some(Bc2(premultiplied=true))
        tex_ratio = 16
      }
      [b'D', b'X', b'T', b'3'] => {
        block = Some(Bc2(premultiplied=false))
        tex_ratio = 16
      }
      [b'D', b'X', b'T', b'4'] => {
        block = Some(Bc3(premultiplied=true))
        tex_ratio = 16
      }
      [b'D', b'X', b'T', b'5'] => {
        block = Some(
          if ycocg_scaled {
            Bc3Ycocg(scaled=true)
          } else if ycocg_classic {
            Bc3Ycocg(scaled=false)
          } else {
            Bc3(premultiplied=false)
          },
        )
        tex_ratio = 16
      }
      [b'R', b'X', b'G', b'B'] => {
        block = Some(Bc3(premultiplied=false))
        tex_ratio = 16
        postproc = SwizzleRxgb
        normal_map = false
      }
      [b'A', b'T', b'I', b'1'] | [b'B', b'C', b'4', b'U'] => {
        block = Some(Bc4(signed=false))
        tex_ratio = 8
      }
      [b'B', b'C', b'4', b'S'] => {
        block = Some(Bc4(signed=true))
        tex_ratio = 8
      }
      [b'A', b'T', b'I', b'2'] => {
        block = Some(Bc5(signed=false, swap_rg=true))
        tex_ratio = 16
      }
      [b'B', b'C', b'5', b'U'] => {
        block = Some(Bc5(signed=false, swap_rg=false))
        tex_ratio = 16
      }
      [b'B', b'C', b'5', b'S'] => {
        block = Some(Bc5(signed=true, swap_rg=false))
        tex_ratio = 16
      }
      [b'U', b'Y', b'V', b'Y'] => {
        compressed = false
        pix_fmt = "uyvy422"
      }
      [b'Y', b'U', b'Y', b'2'] => {
        compressed = false
        pix_fmt = "yuyv422"
      }
      [b'P', b'8', b' ', b' '] => {
        compressed = false
        paletted = true
        pix_fmt = "pal8"
      }
      [b'G', b'1', b' ', b' '] => {
        compressed = false
        pix_fmt = "monob"
      }
      [b'D', b'X', b'1', b'0'] => {
        if data.length() < 148 {
          raise DdsFailure("Truncated DDS DX10 header")
        }
        let dxgi = data.unsafe_read_uint32_le(128).reinterpret_as_int()
        data_offset = 148
        if dxgi >= 70 && dxgi <= 84 {
          compressed = true
        } else {
          compressed = false
        }
        match dxgi {
          9..<=14 => pix_fmt = "bgra64le"
          27..<=32 => pix_fmt = "bgra"
          85 => pix_fmt = "rgb565le"
          87 | 90 | 91 => pix_fmt = "rgba"
          88 | 92 | 93 => pix_fmt = "rgba"
          70..<=72 => {
            block = Some(Bc1)
            tex_ratio = 8
          }
          73..<=75 => {
            block = Some(Bc2(premultiplied=false))
            tex_ratio = 16
          }
          76..<=78 => {
            block = Some(Bc3(premultiplied=false))
            tex_ratio = 16
          }
          79 | 80 => {
            block = Some(Bc4(signed=false))
            tex_ratio = 8
          }
          81 => {
            block = Some(Bc4(signed=true))
            tex_ratio = 8
          }
          82 | 83 => {
            block = Some(Bc5(signed=false, swap_rg=false))
            tex_ratio = 16
          }
          84 => {
            block = Some(Bc5(signed=true, swap_rg=false))
            tex_ratio = 16
          }
          _ => raise DdsFailure("Unsupported DDS DXGI format")
        }
      }
      _ => raise DdsFailure("Unsupported DDS FourCC")
    }
    if compressed {
      if block is None {
        raise DdsFailure("Unsupported DDS FourCC")
      }
      pix_fmt = "rgba"
    }
  } else if paletted {
    if bpp != 8 {
      raise DdsFailure("Unsupported DDS palette")
    }
    pix_fmt = "pal8"
  } else if bpp == 4 &&
    data.unsafe_read_uint32_le(92) == 0 &&
    data.unsafe_read_uint32_le(96) == 0 &&
    data.unsafe_read_uint32_le(100) == 0 &&
    data.unsafe_read_uint32_le(104) == 0 {
    pix_fmt = "pal8"
  } else {
    let (fmt, _) = dds_raw_format(data)
    pix_fmt = fmt
  }
  if alpha_exponent {
    postproc = AlphaExp
  } else if normal_map {
    postproc = NormalMap
  } else if ycocg_classic && !compressed {
    postproc = RawYcocg
  } else if !was_compressed && !paletted && pix_fmt == "ya8" &&
    data.unsafe_read_uint32_le(92) == 0xff00 &&
    data.unsafe_read_uint32_le(104) == 0xff {
    postproc = SwapAlpha
  }
  match data[88:92] {
    [b'A', b'2', b'X', b'Y'] => postproc = SwizzleA2xy
    [b'x', b'G', b'B', b'R'] => postproc = SwizzleXgbr
    [b'x', b'R', b'B', b'G'] => postproc = SwizzleXrbg
    [b'R', b'B', b'x', b'G'] => postproc = SwizzleRbxg
    [b'R', b'G', b'x', b'B'] => postproc = SwizzleRgxb
    [b'R', b'x', b'B', b'G'] => postproc = SwizzleRxbg
    [b'x', b'G', b'x', b'R'] => postproc = SwizzleXgxr
    [b'A', b'2', b'D', b'5'] => postproc = NormalMap
    _ => ()
  }
  let mut palette : Bytes = b""
  let mut pixel_bytes : Bytes = b""
  if compressed {
    let fmt = match block {
      Some(v) => v
      None => raise DdsFailure("Unsupported DDS FourCC")
    }
    pixel_bytes = dds_decode_blocks(data[data_offset:], width, height, fmt)
  } else if paletted {
    if data.length() < data_offset + 1024 + width * height {
      raise DdsFailure("Truncated DDS pixels")
    }
    let srcpal = data[data_offset:data_offset + 1024]
    let pal = Array::make(1024, b'\x00')
    for i in 0..<256 {
      let o = i * 4
      pal[o] = srcpal[o + 2]
      pal[o + 1] = srcpal[o + 1]
      pal[o + 2] = srcpal[o]
      pal[o + 3] = srcpal[o + 3]
    }
    palette = Bytes::from_array(pal)
    let start = data_offset + 1024
    pixel_bytes = data[start:start + width * height].to_owned()
  } else if bpp == 4 && pix_fmt == "pal8" {
    if data.length() < data_offset + 64 {
      raise DdsFailure("Truncated DDS palette")
    }
    let srcpal = data[data_offset:data_offset + 64]
    let pal = Array::make(1024, b'\x00')
    for i in 0..<16 {
      let o = i * 4
      pal[o] = srcpal[o + 2]
      pal[o + 1] = srcpal[o + 1]
      pal[o + 2] = srcpal[o]
      pal[o + 3] = srcpal[o + 3]
    }
    palette = Bytes::from_array(pal)
    let row_bytes = (width + 1) / 2
    let start = data_offset + 64
    if data.length() < start + row_bytes * height {
      raise DdsFailure("Truncated DDS pixels")
    }
    let dst = Array::make(width * height, b'\x00')
    for y in 0..<height {
      let src_row = start + y * row_bytes
      let dst_row = y * width
      for x in 0..<row_bytes {
        let v = data[src_row + x].to_int()
        let px = x * 2
        if px < width {
          dst[dst_row + px] = (v & 0xF).to_byte()
        }
        if px + 1 < width {
          dst[dst_row + px + 1] = (v >> 4).to_byte()
        }
      }
    }
    pixel_bytes = Bytes::from_array(dst)
  } else {
    let pixel_size = dds_pixel_size(pix_fmt)
    let row_size = if pix_fmt == "uyvy422" || pix_fmt == "yuyv422" {
      ((width + 1) / 2) * 4
    } else if pix_fmt == "monob" {
      (width + 7) / 8
    } else {
      width * pixel_size
    }
    let size = row_size * height
    if data.length() < data_offset + size {
      raise DdsFailure("Truncated DDS pixels")
    }
    pixel_bytes = data[data_offset:data_offset + size].to_owned()
  }
  let out = dds_run_postproc(pixel_bytes, postproc, tex_ratio == 8)
  { width, height, pix_fmt, data: out, palette }
}
