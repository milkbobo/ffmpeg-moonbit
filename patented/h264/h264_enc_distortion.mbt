// Moved to patented/h264 on 2026-12-08.
///|
/// Sum squared sample errors without truncating high-depth macroblock costs.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
#cfg(any(target="native", target="wasm"))
fn h264_enc_plane_ssd(
  src : Array[Int32],
  rec : Array[Int32],
  base : Int32,
  stride : Int32,
  width : Int32,
  height : Int32,
) -> Int64 {
  @me_cmp_v128.mec_sse_i32_v128(src, rec, base, stride, width, height)
}

///|
#cfg(not(any(target="native", target="wasm")))
fn h264_enc_plane_ssd(
  src : Array[Int32],
  rec : Array[Int32],
  base : Int32,
  stride : Int32,
  width : Int32,
  height : Int32,
) -> Int64 {
  let mut sum = 0L
  for row in 0..<height {
    for col in 0..<width {
      let i = base + row * stride + col
      let d = src[i].to_int64() - rec[i].to_int64()
      sum += d * d
    }
  }
  sum
}
