///|
/// Shared helpers for the legacy QuickTime/AVI video decoder ports.
///
/// This MoonBit port follows the FFmpeg 9.0.3 decoders in
/// `libavcodec/cinepak.c`, `libavcodec/qtrle.c`, `libavcodec/rpza.c`,
/// `libavcodec/smc.c`, `libavcodec/msrle.c`, `libavcodec/msrledec.c`,
/// `libavcodec/msvideo1.c`, `libavcodec/tscc.c` and `libavcodec/8bps.c`.
/// The original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project,
/// Copyright (C) 2004 The FFmpeg project, Copyright (C) 2008 Konstantin Shishkov,
/// Copyright (c) 2004 Konstantin Shishkov and Copyright (C) 2003 Roberto Togni.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// The decoders in this package expose their pictures as packed 24-bit RGB
/// so the unified playback facade can render them directly. The original
/// decoder's PAL8 / RGB555 / ARGB storage is an internal detail here; palette
/// indices and 5-bit RGB components are expanded with the same formulas as
/// FFmpeg's pixel conversion paths.

///|
/// One decoded picture: packed RGB24, row-major, with no padding.
pub struct LegacyFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
}

///|
fn legacy_rd8(data : Bytes, pos : Int) -> Int {
  if pos < 0 || pos >= data.length() {
    return 0
  }
  data[pos].to_int()
}

///|
fn legacy_be16(data : Bytes, pos : Int) -> Int {
  (legacy_rd8(data, pos) << 8) | legacy_rd8(data, pos + 1)
}

///|
fn legacy_be24(data : Bytes, pos : Int) -> Int {
  (legacy_rd8(data, pos) << 16) |
  (legacy_rd8(data, pos + 1) << 8) |
  legacy_rd8(data, pos + 2)
}

///|
fn legacy_be32u(data : Bytes, pos : Int) -> UInt64 {
  (legacy_rd8(data, pos).to_uint64() << 24) |
  (legacy_rd8(data, pos + 1).to_uint64() << 16) |
  (legacy_rd8(data, pos + 2).to_uint64() << 8) |
  legacy_rd8(data, pos + 3).to_uint64()
}

///|
fn legacy_s8(value : Int) -> Int {
  if value >= 128 {
    value - 256
  } else {
    value
  }
}

///|
fn legacy_clip_u8(value : Int) -> Byte {
  if value < 0 {
    b'\x00'
  } else if value > 255 {
    b'\xff'
  } else {
    value.to_byte()
  }
}

///|
/// A 256-entry RGB palette: 768 bytes, three bytes per colour. The default
/// is the identity greyscale ramp, matching the fallback used when a
/// container supplies no palette for an indexed codec.
fn legacy_palette(palette : Bytes?) -> Array[Byte] {
  let out = Array::make(768, b'\x00')
  match palette {
    Some(p) if p.length() >= 768 =>
      for i in 0..<768 {
        out[i] = p[i]
      }
    _ =>
      for i in 0..<256 {
        let v = i.to_byte()
        out[i * 3] = v
        out[i * 3 + 1] = v
        out[i * 3 + 2] = v
      }
  }
  out
}

///|
fn legacy_rgb24_canvas(width : Int, height : Int) -> Array[Byte] {
  if width <= 0 || height <= 0 {
    return []
  }
  Array::make(width * height * 3, b'\x00')
}

///|
/// Expand an RGB555 word (`0RRRRRGGGGGBBBBB`) to three RGB24 bytes.
fn legacy_put_rgb555(out : Array[Byte], off : Int, color : Int) -> Unit {
  let r = (color >> 10) & 0x1F
  let g = (color >> 5) & 0x1F
  let b = color & 0x1F
  out[off] = ((r << 3) | (r >> 2)).to_byte()
  out[off + 1] = ((g << 3) | (g >> 2)).to_byte()
  out[off + 2] = ((b << 3) | (b >> 2)).to_byte()
}

///|
fn legacy_put_palette_pixel(
  out : Array[Byte],
  off : Int,
  palette : Array[Byte],
  index : Int,
) -> Unit {
  let i = (index & 0xFF) * 3
  out[off] = palette[i]
  out[off + 1] = palette[i + 1]
  out[off + 2] = palette[i + 2]
}

///|
fn legacy_copy_frame(
  width : Int,
  height : Int,
  canvas : Array[Byte],
  palette : Array[Byte]?,
) -> LegacyFrame {
  let data = if palette is Some(pal) {
    let out = Array::make(canvas.length() * 3, b'\x00')
    for i in 0..<canvas.length() {
      legacy_put_palette_pixel(out, i * 3, pal, canvas[i].to_int())
    }
    Bytes::from_array(out)
  } else {
    Bytes::from_array(canvas.copy())
  }
  { width: width, height: height, pix_fmt: "rgb24", data }
}
