// Ported from FFmpeg libavcodec/pngdsp.c and libavcodec/x86/pngdsp.asm:
// Copyright (c) 2008 Loren Merritt <lorenm@u.washington.edu>
// Copyright (c) 2012 Ronald S. Bultje <rsbultje@gmail.com>
///|
/// SIMD (`@v128`) versions of the PNG row unfilter kernels
/// (`libavcodec/pngdsp.c`: `add_bytes_l2`, `add_paeth_prediction`),
/// against `libavcodec/x86/pngdsp.asm` (SSE2 / SSSE3).
/// FFmpeg n9.0.3 pngdsp.c and pngdsp.asm copyright (c) 2008 Loren Merritt
/// <lorenm@u.washington.edu>. pngdsp.asm also copyright (c) 2012
/// Ronald S. Bultje <rsbultje@gmail.com>.
/// LGPL-2.1-or-later, distributed without warranty, including implied
/// merchantability or fitness for a particular purpose. See LICENSE.md.
/// Moved to the independent MoonBit decoder package on 2026-12-08.
///
/// The scalar port is `png_unfilter_row` in the same package.
///   - Filter 2 (Up): `cur[x] += prev[x]` mod 256, 16 bytes/step in `i8x16`.
///   - Filter 4 (Paeth): processes `bpp` (3, 4, 6 or 8) channels of a pixel
///     in parallel in `i16x8` using `i16x8_abs`, `i16x8_le_s`, and
///     `v128_bitselect`, matching the scalar predictor byte for byte.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn pnv_load16(a : Array[Byte], at : Int32) -> V128 {
  @simd.i8x16_const(
    a[at],
    a[at + 1],
    a[at + 2],
    a[at + 3],
    a[at + 4],
    a[at + 5],
    a[at + 6],
    a[at + 7],
    a[at + 8],
    a[at + 9],
    a[at + 10],
    a[at + 11],
    a[at + 12],
    a[at + 13],
    a[at + 14],
    a[at + 15],
  )
}

///|
/// `add_bytes_l2`: PNG Up unfilter `cur[x] = (cur[x] + prev[x]) & 0xFF`.
#cfg(any(target="native", target="wasm"))
pub fn png_add_bytes_l2_v128(
  cur : Array[Byte],
  prev : Array[Byte],
  rowbytes : Int32,
) -> Unit {
  let mut x = 0
  while x + 16 <= rowbytes {
    let sum = @simd.i8x16_add(pnv_load16(cur, x), pnv_load16(prev, x))
    @shared.pnv_store16(cur, x, sum)
    x = x + 16
  }
  while x < rowbytes {
    cur[x] = ((cur[x].to_int() + prev[x].to_int()) & 0xFF).to_byte()
    x = x + 1
  }
}

///|
/// Load up to 8 unsigned bytes from `a[at..]` into `i16x8` lanes (`count <= 8`).
#cfg(any(target="native", target="wasm"))
fn pnv_load_u8_i16(a : Array[Byte], at : Int32, count : Int32) -> V128 {
  let b0 = a[at].to_uint16()
  let b1 = if count > 1 { a[at + 1].to_uint16() } else { (0 : UInt16) }
  let b2 = if count > 2 { a[at + 2].to_uint16() } else { (0 : UInt16) }
  let b3 = if count > 3 { a[at + 3].to_uint16() } else { (0 : UInt16) }
  let b4 = if count > 4 { a[at + 4].to_uint16() } else { (0 : UInt16) }
  let b5 = if count > 5 { a[at + 5].to_uint16() } else { (0 : UInt16) }
  let b6 = if count > 6 { a[at + 6].to_uint16() } else { (0 : UInt16) }
  let b7 = if count > 7 { a[at + 7].to_uint16() } else { (0 : UInt16) }
  @simd.i16x8_const(b0, b1, b2, b3, b4, b5, b6, b7)
}

///|
/// `png_add_paeth_prediction`: PNG Paeth unfilter across one row.
/// Vectorises all `bpp` channels of a pixel together when `2 <= bpp <= 8`.
#cfg(any(target="native", target="wasm"))
pub fn png_add_paeth_v128(
  cur : Array[Byte],
  prev : Array[Byte],
  bpp : Int32,
  rowbytes : Int32,
) -> Unit {
  if bpp < 2 || bpp > 8 || rowbytes < bpp {
    for x in 0..<rowbytes {
      let a = if x >= bpp { cur[x - bpp].to_int() } else { 0 }
      let b = prev[x].to_int()
      let c = if x >= bpp { prev[x - bpp].to_int() } else { 0 }
      let p = a + b - c
      let pa = (p - a).abs()
      let pb = (p - b).abs()
      let pc = (p - c).abs()
      let pred = if pa <= pb && pa <= pc { a } else if pb <= pc { b } else { c }
      cur[x] = ((cur[x].to_int() + pred) & 0xFF).to_byte()
    }
    return
  }
  // First pixel (x < bpp): a = 0, c = 0 => Paeth predictor equals b = prev[x]
  let maskFF = @simd.i16x8_splat(0x00FFU.to_uint16())
  let mut va = @simd.v128_and_(
    @simd.i16x8_add(pnv_load_u8_i16(cur, 0, bpp), pnv_load_u8_i16(prev, 0, bpp)),
    maskFF,
  )
  let mut vc = pnv_load_u8_i16(prev, 0, bpp)
  for k = 0; k < bpp; k = k + 1 {
    cur[k] = @simd.i16x8_extract_lane_u(va, k).to_byte()
  }
  let mut x = bpp
  while x + bpp <= rowbytes {
    let vb = pnv_load_u8_i16(prev, x, bpp)
    let raw = pnv_load_u8_i16(cur, x, bpp)
    // p = a + b - c; pa = |b - c|, pb = |a - c|, pc = |a + b - 2c|
    let pa = @simd.i16x8_abs(@simd.i16x8_sub(vb, vc))
    let pb = @simd.i16x8_abs(@simd.i16x8_sub(va, vc))
    let pc = @simd.i16x8_abs(
      @simd.i16x8_sub(@simd.i16x8_add(va, vb), @simd.i16x8_add(vc, vc)),
    )
    let use_a = @simd.v128_and_(
      @simd.i16x8_le_s(pa, pb),
      @simd.i16x8_le_s(pa, pc),
    )
    let use_b = @simd.i16x8_le_s(pb, pc)
    let pred = @simd.v128_bitselect(
      va,
      @simd.v128_bitselect(vb, vc, use_b),
      use_a,
    )
    va = @simd.v128_and_(@simd.i16x8_add(raw, pred), maskFF)
    vc = vb
    for k = 0; k < bpp; k = k + 1 {
      cur[x + k] = @simd.i16x8_extract_lane_u(va, k).to_byte()
    }
    x = x + bpp
  }
  while x < rowbytes {
    let a = cur[x - bpp].to_int()
    let b = prev[x].to_int()
    let c = prev[x - bpp].to_int()
    let p = a + b - c
    let pa = (p - a).abs()
    let pb = (p - b).abs()
    let pc = (p - c).abs()
    let pred = if pa <= pb && pa <= pc { a } else if pb <= pc { b } else { c }
    cur[x] = ((cur[x].to_int() + pred) & 0xFF).to_byte()
    x = x + 1
  }
}
