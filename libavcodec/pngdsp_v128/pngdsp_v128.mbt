///|
/// SIMD (`@v128`) versions of the PNG row unfilter kernels
/// (`libavcodec/pngdsp.c`: `add_bytes_l2`, `add_paeth_prediction`),
/// against `libavcodec/x86/pngdsp.asm` (SSE2 / SSSE3).
///
/// The scalar port is `png_unfilter_row` in `libavcodec/png.mbt`.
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
    a[at], a[at + 1], a[at + 2], a[at + 3],
    a[at + 4], a[at + 5], a[at + 6], a[at + 7],
    a[at + 8], a[at + 9], a[at + 10], a[at + 11],
    a[at + 12], a[at + 13], a[at + 14], a[at + 15],
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn pnv_store16(a : Array[Byte], at : Int32, v : V128) -> Unit {
  for k = 0; k < 16; k = k + 1 {
    a[at + k] = @simd.i8x16_extract_lane_u(v, k).to_byte()
  }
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
    pnv_store16(cur, x, sum)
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
    let pred = @simd.v128_bitselect(va, @simd.v128_bitselect(vb, vc, use_b), use_a)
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

///|
#cfg(any(target="native", target="wasm"))
fn pnv_load16_bytes(b : Bytes, at : Int32) -> V128 {
  @simd.i8x16_const(
    b[at], b[at + 1], b[at + 2], b[at + 3],
    b[at + 4], b[at + 5], b[at + 6], b[at + 7],
    b[at + 8], b[at + 9], b[at + 10], b[at + 11],
    b[at + 12], b[at + 13], b[at + 14], b[at + 15],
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
      pnv_store16(out, x, cur)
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
      pnv_store16(out, x, diff)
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
      pnv_store16(out, x, diff)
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
