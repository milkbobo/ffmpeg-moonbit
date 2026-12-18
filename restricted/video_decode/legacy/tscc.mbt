///|
/// MoonBit port of the TechSmith Screen Capture (TSCC/Camtasia) decoder of
/// FFmpeg 9.0.3 (`libavcodec/tscc.c` and `libavcodec/msrledec.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2004 Konstantin Shishkov.
/// Copyright (C) 2008 Konstantin Shishkov.
/// Copyright (C) 2003 The FFmpeg project.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// A TSCC packet is a zlib stream inflating to an MS RLE delta image.
/// FFmpeg supports 8/16/24/32 bpp (PAL8/RGB555/BGR24/0RGB32); this port
/// inflates into a bounded buffer, decodes the shared RLE engine into its
/// persistent packed-RGB24 canvas, and expands palette/RGB555/BGR data as
/// it draws.

///|
pub struct TsccDecoder {
  priv width : Int
  priv height : Int
  priv bpp : Int
  priv palette : Array[Byte]
  priv canvas : Array[Byte]
  priv mut errors : Int
}

///|
pub fn TsccDecoder::new(
  width : Int32,
  height : Int32,
  bits_per_pixel~ : Int = 8,
  palette~ : Bytes? = None,
) -> TsccDecoder {
  let w = width
  let h = height
  {
    width: w,
    height: h,
    bpp: bits_per_pixel,
    palette: legacy_palette(palette),
    canvas: legacy_rgb24_canvas(w, h),
    errors: 0,
  }
}

///|
pub fn TsccDecoder::error_count(self : TsccDecoder) -> Int {
  self.errors
}

///|
pub fn TsccDecoder::flush(self : TsccDecoder) -> Array[LegacyFrame] {
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
  []
}

///|
pub fn TsccDecoder::reset(self : TsccDecoder) -> Unit {
  self.errors = 0
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
}

///|
pub fn TsccDecoder::decode(
  self : TsccDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  if self.width <= 0 || self.height <= 0 ||
    (self.bpp != 8 && self.bpp != 16 && self.bpp != 24 &&
    self.bpp != 32) {
    self.errors += 1
    return out
  }
  let decomp_size = (((self.width * self.bpp + 7) / 8) + 3 * self.width +
    2) * self.height + 2
  if decomp_size <= 0 {
    self.errors += 1
    return out
  }
  let inflated = match inflate_zlib(data, decomp_size) {
    Ok(v) => v
    Err(_) => {
      self.errors += 1
      return out
    }
  }
  if !legacy_msrle_decode(
    self.canvas,
    self.width,
    self.height,
    self.bpp,
    self.palette,
    inflated,
  ) {
    self.errors += 1
    return out
  }
  out.push(
    legacy_copy_frame(self.width, self.height, self.canvas, None),
  )
  out
}
