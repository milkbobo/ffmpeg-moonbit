///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
#cfg(any(target="native", target="wasm"))
pub fn pnv_store16(a : Array[Byte], at : Int32, v : V128) -> Unit {
  for k = 0; k < 16; k = k + 1 {
    a[at + k] = @simd.i8x16_extract_lane_u(v, k).to_byte()
  }
}
