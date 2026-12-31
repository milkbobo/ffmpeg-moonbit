// Ported from FFmpeg libavcodec/dpx.c and libavcodec/dpxenc.c:
// Copyright (c) 2009 Jimmy Christensen
// Copyright (c) 2011 Peter Ross <pross@xvid.org>
///|
/// Common Digital Picture Exchange pieces of the MoonBit port.
/// FFmpeg libavcodec `dpx.c` copyright (c) 2009 Jimmy Christensen and
/// `dpxenc.c` copyright (c) 2011 Peter Ross, licensed under
/// LGPL-2.1-or-later; this port keeps the same license, distributed
/// without warranty. See LICENSE.md.
/// Moved to the restricted common package on 2026-12-08.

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
pub fn dpx_u16(data : BytesView, offset : Int32, big_endian : Bool) -> Int32 {
  if big_endian {
    data.unsafe_read_uint16_be(offset).to_int()
  } else {
    data.unsafe_read_uint16_le(offset).to_int()
  }
}

///|
/// The channel count and FFmpeg pixel-format name of an image element.
pub fn dpx_pixels(
  descriptor : Int32,
  depth : Int32,
  big_endian : Bool,
) -> Result[(Int32, String), String] {
  let order = if big_endian { "be" } else { "le" }
  match (descriptor, depth) {
    (1 | 2 | 3 | 4 | 6, 8) => Ok((1, "gray"))
    (6, 10) => Ok((1, "gray10le"))
    (6, 12) => Ok((1, "gray12le"))
    (6, 16) => Ok((1, "gray16" + order))
    (50, 8) => Ok((3, "rgb24"))
    (50, 10) => Ok((3, "gbrp10le"))
    (50, 12) => Ok((3, "gbrp12le"))
    (50, 16) => Ok((3, "rgb48" + order))
    (51, 8) => Ok((4, "rgba"))
    (51, 10) => Ok((4, "gbrap10le"))
    (51, 12) => Ok((4, "gbrap12le"))
    (51, 16) => Ok((4, "rgba64" + order))
    (52, 8) => Ok((4, "abgr"))
    _ => Err("Unsupported DPX descriptor or bit depth")
  }
}
