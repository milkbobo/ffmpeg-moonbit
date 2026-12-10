///|
/// Encoder filters compared with FFmpeg n9.0.3
/// libavcodec/x86/lossless_videoencdsp.asm.
/// Copyright (c) 2000, 2001 Fabrice Bellard.
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>.
/// LGPL-2.1-or-later, distributed without warranty, including implied
/// merchantability or fitness for a particular purpose. See LICENSE.md.
/// Moved to the independent MoonBit encoder package on 2026-12-08.

///|
#cfg(any(target="native", target="wasm"))
fn pnv_load16_bytes(b : Bytes, at : Int32) -> V128 {
  @simd.i8x16_const(
    b[at],
    b[at + 1],
    b[at + 2],
    b[at + 3],
    b[at + 4],
    b[at + 5],
    b[at + 6],
    b[at + 7],
    b[at + 8],
    b[at + 9],
    b[at + 10],
    b[at + 11],
    b[at + 12],
    b[at + 13],
    b[at + 14],
    b[at + 15],
  )
}

///|
/// Sum of `min(r, 256 - r)` over 16 residual bytes in `diff`.
/// `i8x16_abs` maps signed `-128` to `0x80` (= unsigned 128) and `-127..-1`
/// to `127..1`, matching `residual.min(256 - residual)` for all 256 values.
#cfg(any(target="native", target="wasm"))
fn pnv_sum_abs_residual16(diff : V128) -> Int32 {
  let abs_b = @simd.i8x16_abs(diff)
  let pair16 = @simd.i16x8_extadd_pairwise_i8x16_u(abs_b)
  let pair32 = @simd.i32x4_extadd_pairwise_i16x8_u(pair16)
  @simd.i32x4_extract_lane(pair32, 0).reinterpret_as_int() +
  @simd.i32x4_extract_lane(pair32, 1).reinterpret_as_int() +
  @simd.i32x4_extract_lane(pair32, 2).reinterpret_as_int() +
  @simd.i32x4_extract_lane(pair32, 3).reinterpret_as_int()
}

///|
/// PNG encoder filter residual + absolute-residual score (`lossless_videoencdsp`
/// `diff_bytes` against `libavcodec/x86/lossless_videoencdsp.asm`).
/// Supports `filter` 0 (None), 1 (Sub), 2 (Up) matching `png_enc_filter`.
#cfg(any(target="native", target="wasm"))
pub fn png_enc_filter_row_v128(
  pixels : Bytes,
  row : Int32,
  rowbytes : Int32,
  bpp : Int32,
  y : Int32,
  filter : Int32,
  out : Array[Byte],
) -> Int32 {
  let mut score = 0
  let mut x = 0
  if filter == 0 || (filter == 2 && y == 0) {
    while x + 16 <= rowbytes {
      let cur = pnv_load16_bytes(pixels, row + x)
      @shared.pnv_store16(out, x, cur)
      score += pnv_sum_abs_residual16(cur)
      x = x + 16
    }
    while x < rowbytes {
      let r = pixels[row + x].to_int()
      out[x] = r.to_byte()
      score += r.min(256 - r)
      x = x + 1
    }
  } else if filter == 1 {
    let head = if bpp < rowbytes { bpp } else { rowbytes }
    while x < head {
      let r = pixels[row + x].to_int()
      out[x] = r.to_byte()
      score += r.min(256 - r)
      x = x + 1
    }
    while x + 16 <= rowbytes {
      let cur = pnv_load16_bytes(pixels, row + x)
      let pred = pnv_load16_bytes(pixels, row + x - bpp)
      let diff = @simd.i8x16_sub(cur, pred)
      @shared.pnv_store16(out, x, diff)
      score += pnv_sum_abs_residual16(diff)
      x = x + 16
    }
    while x < rowbytes {
      let r = (pixels[row + x].to_int() - pixels[row + x - bpp].to_int()) & 255
      out[x] = r.to_byte()
      score += r.min(256 - r)
      x = x + 1
    }
  } else {
    // filter == 2 && y > 0 (Up)
    let prev_row = row - rowbytes
    while x + 16 <= rowbytes {
      let cur = pnv_load16_bytes(pixels, row + x)
      let pred = pnv_load16_bytes(pixels, prev_row + x)
      let diff = @simd.i8x16_sub(cur, pred)
      @shared.pnv_store16(out, x, diff)
      score += pnv_sum_abs_residual16(diff)
      x = x + 16
    }
    while x < rowbytes {
      let r = (pixels[row + x].to_int() - pixels[prev_row + x].to_int()) & 255
      out[x] = r.to_byte()
      score += r.min(256 - r)
      x = x + 1
    }
  }
  score
}
