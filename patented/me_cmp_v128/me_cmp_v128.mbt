///|
/// SIMD (`@v128`) versions of the encoder pixel-difference kernels —
/// FFmpeg `libavcodec/me_cmp.c`/`x86/me_cmp.asm` (`ff_sad16_sse2`,
/// `ff_sse16_sse2`) and `libavcodec/pixblockdsp.c`/`x86/pixblockdsp.asm`
/// (`ff_get_pixels_sse2`, `ff_diff_pixels_sse2`).
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
///
/// The scalar port keeps these as per-encoder helpers
/// (`h264_enc_sad4`/`h264_enc_sad8` and the SSD/SAD loops of
/// `h264_encode_p`/`av1_enc_me`); the SIMD kernels here work on the
/// same `Array[Int32]`/`FixedArray[Int32]` pixel planes. Window SAD keeps
/// samples in `i32x4` so 10/12-bit inputs are not truncated; the packed
/// byte helpers remain for kernels that explicitly operate on 8-bit
/// planes.
///
/// Per 16 bytes the byte-wise |a−b| is the classic two-way saturating
/// subtraction `or_(sub_sat_u(a,b), sub_sat_u(b,a))` (one side is
/// always zero — the x86 kernels get it in one `psadbw`, which Wasm
/// SIMD128 lacks); SAD then takes two pairwise-extending horizontal
/// sums and SSE widens the |a−b| lanes and dots them with ones
/// (`pmaddwd` structure). Sums are order-free, so flat-window
/// accumulation is bit-identical to the scalar loops.
///
/// Deviations (documented): `hadamard8_diff`/SATD has no scalar
/// counterpart anywhere in the port (the encoders are SAD/SSD-driven)
/// and is not duplicated. This is a subpackage rather than a libavcodec
/// whitebox file because the parent package's test command line
/// exceeds the Windows limit on long checkouts and its whitebox units
/// cannot use `@v128` on wasm-gc; equality with `h264_enc_sad4`/`sad8`
/// (same window arithmetic as the inline reference here) is therefore
/// asserted through the reference, not by calling the privates.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.
/// Equal outputs are asserted in `me_cmp_v128_wbtest.mbt`.

///|
/// Pack a `w x h` window of an `Array[Int32]` pixel plane (8-bit domain)
/// into flat bytes, row-major, +16B zero pad. */
pub fn mec_pack_window(
  src : Array[Int32],
  off : Int32,
  stride : Int32,
  w : Int32,
  h : Int32,
) -> FixedArray[Byte] {
  let buf : FixedArray[Byte] = FixedArray::make(w * h + 16, b'\x00')
  for row = 0; row < h; row = row + 1 {
    let base = off + row * stride
    for col = 0; col < w; col = col + 1 {
      buf[row * w + col] = src[base + col].to_byte()
    }
  }
  buf
}

///|
/// Pack a flat `FixedArray[Int32]` pixel plane (8-bit domain) to bytes. */
pub fn mec_pack_plane_u8_fx(
  src : FixedArray[Int32],
  len : Int32,
) -> FixedArray[Byte] {
  let buf : FixedArray[Byte] = FixedArray::make(len + 16, b'\x00')
  for i = 0; i < len; i = i + 1 {
    buf[i] = src[i].to_byte()
  }
  buf
}

///|
/// Horizontal sum of the four `i32x4` lanes. */
#cfg(any(target="native", target="wasm"))
fn mec_red4(v : V128) -> Int32 {
  let u = @simd.i32x4_extract_lane(v, 0) +
    @simd.i32x4_extract_lane(v, 1) +
    @simd.i32x4_extract_lane(v, 2) +
    @simd.i32x4_extract_lane(v, 3)
  u.reinterpret_as_int()
}

///|
/// Byte-wise |a−b| of two vectors: one of the two saturating
/// subtractions is zero, so their or is the absolute difference. */
#cfg(any(target="native", target="wasm"))
fn mec_absdiff(a : V128, b : V128) -> V128 {
  @simd.v128_or_(@simd.i8x16_sub_sat_u(a, b), @simd.i8x16_sub_sat_u(b, a))
}

///|
/// SAD over `n` flat bytes (`ff_sad{8,16}` structure). */
#cfg(any(target="native", target="wasm"))
pub fn mec_sad_packed_v128(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  n : Int32,
) -> Int32 {
  let mut acc = @simd.i32x4_splat(0)
  let mut p = 0
  while p + 16 <= n {
    let d = mec_absdiff(@simd.v128_load(a, p), @simd.v128_load(b, p))
    acc = @simd.i32x4_add(
      acc,
      @simd.i32x4_extadd_pairwise_i16x8_u(
        @simd.i16x8_extadd_pairwise_i8x16_u(d),
      ),
    )
    p = p + 16
  }
  let mut sum = mec_red4(acc)
  while p < n {
    let x = a[p].to_int()
    let y = b[p].to_int()
    sum = sum + (if x < y { y - x } else { x - y })
    p = p + 1
  }
  sum
}

///|
/// SSE (sum of squared differences) over `n` flat bytes
/// (`ff_sse{8,16}` structure: |a−b| widened, `pmaddwd` of the lanes
/// with themselves). */
#cfg(any(target="native", target="wasm"))
pub fn mec_sse_packed_v128(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  n : Int32,
) -> Int32 {
  let mut acc = @simd.i32x4_splat(0)
  let mut p = 0
  while p + 16 <= n {
    let d = mec_absdiff(@simd.v128_load(a, p), @simd.v128_load(b, p))
    let dlo = @simd.i16x8_extend_low_i8x16_u(d)
    let dhi = @simd.i16x8_extend_high_i8x16_u(d)
    acc = @simd.i32x4_add(acc, @simd.i32x4_dot_i16x8_s(dlo, dlo))
    acc = @simd.i32x4_add(acc, @simd.i32x4_dot_i16x8_s(dhi, dhi))
    p = p + 16
  }
  let mut sum = mec_red4(acc)
  while p < n {
    let dd = a[p].to_int() - b[p].to_int()
    sum = sum + dd * dd
    p = p + 1
  }
  sum
}

///|
/// SAD over a `w x h` window of two `Array[Int32]` planes at
/// `(off, stride)` — the `h264_enc_sad4`/`h264_enc_sad8` geometry. */
#cfg(any(target="native", target="wasm"))
pub fn mec_sad_v128(
  src : Array[Int32],
  rec : Array[Int32],
  off : Int32,
  stride : Int32,
  w : Int32,
  h : Int32,
) -> Int32 {
  let mut sum = 0
  for row in 0..<h {
    let base = off + row * stride
    let mut col = 0
    let mut acc = @simd.i32x4_splat(0U)
    while col + 4 <= w {
      let a = @simd.i32x4_const(
        src[base + col].reinterpret_as_uint(),
        src[base + col + 1].reinterpret_as_uint(),
        src[base + col + 2].reinterpret_as_uint(),
        src[base + col + 3].reinterpret_as_uint(),
      )
      let b = @simd.i32x4_const(
        rec[base + col].reinterpret_as_uint(),
        rec[base + col + 1].reinterpret_as_uint(),
        rec[base + col + 2].reinterpret_as_uint(),
        rec[base + col + 3].reinterpret_as_uint(),
      )
      acc = @simd.i32x4_add(acc, @simd.i32x4_abs(@simd.i32x4_sub(a, b)))
      col = col + 4
    }
    sum += mec_red4(acc)
    while col < w {
      let d = src[base + col] - rec[base + col]
      sum += if d < 0 { -d } else { d }
      col = col + 1
    }
  }
  sum
}

///|
/// SSE over the same window geometry. */
#cfg(any(target="native", target="wasm"))
pub fn mec_sse_v128(
  src : Array[Int32],
  rec : Array[Int32],
  off : Int32,
  stride : Int32,
  w : Int32,
  h : Int32,
) -> Int32 {
  mec_sse_packed_v128(
    mec_pack_window(src, off, stride, w, h),
    mec_pack_window(rec, off, stride, w, h),
    w * h,
  )
}

///|
/// Full-precision `Int64` SSE over arbitrary bit-depth `Array[Int32]` planes
/// (`h264_enc_plane_ssd`), 2 samples/step in `i64x2`.
#cfg(any(target="native", target="wasm"))
pub fn mec_sse_i32_v128(
  src : Array[Int32],
  rec : Array[Int32],
  base : Int32,
  stride : Int32,
  width : Int32,
  height : Int32,
) -> Int64 {
  let mut acc = @simd.i64x2_splat(0UL)
  let mut tail = 0L
  for row = 0; row < height; row = row + 1 {
    let rbase = base + row * stride
    let mut col = 0
    while col + 2 <= width {
      let a = @simd.i64x2_const(
        src[rbase + col].to_int64().reinterpret_as_uint64(),
        src[rbase + col + 1].to_int64().reinterpret_as_uint64(),
      )
      let b = @simd.i64x2_const(
        rec[rbase + col].to_int64().reinterpret_as_uint64(),
        rec[rbase + col + 1].to_int64().reinterpret_as_uint64(),
      )
      let d = @simd.i64x2_sub(a, b)
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(d, d))
      col = col + 2
    }
    while col < width {
      let d = src[rbase + col].to_int64() - rec[rbase + col].to_int64()
      tail += d * d
      col = col + 1
    }
  }
  tail +
  @simd.i64x2_extract_lane(acc, 0).reinterpret_as_int64() +
  @simd.i64x2_extract_lane(acc, 1).reinterpret_as_int64()
}

///|
/// Arbitrary bit-depth SAD between two `FixedArray[Int32]` blocks (`av1_enc_me`),
/// 4 samples/step in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn mec_sad_fx_v128(
  src : FixedArray[Int32],
  src_off : Int32,
  src_stride : Int32,
  pred : FixedArray[Int32],
  pred_off : Int32,
  pred_stride : Int32,
  w : Int32,
  h : Int32,
) -> Int64 {
  let mut total = 0L
  for y = 0; y < h; y = y + 1 {
    let srow = src_off + y * src_stride
    let prow = pred_off + y * pred_stride
    let mut acc = @simd.i32x4_splat(0U)
    let mut x = 0
    while x + 4 <= w {
      let a = @simd.i32x4_const(
        src[srow + x].reinterpret_as_uint(),
        src[srow + x + 1].reinterpret_as_uint(),
        src[srow + x + 2].reinterpret_as_uint(),
        src[srow + x + 3].reinterpret_as_uint(),
      )
      let b = @simd.i32x4_const(
        pred[prow + x].reinterpret_as_uint(),
        pred[prow + x + 1].reinterpret_as_uint(),
        pred[prow + x + 2].reinterpret_as_uint(),
        pred[prow + x + 3].reinterpret_as_uint(),
      )
      acc = @simd.i32x4_add(acc, @simd.i32x4_abs(@simd.i32x4_sub(a, b)))
      x = x + 4
    }
    total += @simd.i32x4_extract_lane(acc, 0).reinterpret_as_int().to_int64() +
      @simd.i32x4_extract_lane(acc, 1).reinterpret_as_int().to_int64() +
      @simd.i32x4_extract_lane(acc, 2).reinterpret_as_int().to_int64() +
      @simd.i32x4_extract_lane(acc, 3).reinterpret_as_int().to_int64()
    while x < w {
      let d = src[srow + x] - pred[prow + x]
      total += (if d < 0 { -d } else { d }).to_int64()
      x = x + 1
    }
  }
  total
}

///|
/// Arbitrary bit-depth SAD between a `FixedArray[Int32]` source and an
/// `Array[Int32]` reference (`hevc_enc_sad_mv`), handling edge clamping cleanly
/// and running `i32x4` on all interior rows.
#cfg(any(target="native", target="wasm"))
pub fn mec_sad_fx_arr_clamped_v128(
  src : FixedArray[Int32],
  src_stride : Int32,
  refp : Array[Int32],
  ref_stride : Int32,
  rh : Int32,
  x0 : Int32,
  y0 : Int32,
  size : Int32,
  dx : Int32,
  dy : Int32,
) -> Int64 {
  let mut total = 0L
  let in_x = x0 + dx >= 0 && x0 + dx + size <= ref_stride
  for j = 0; j < size; j = j + 1 {
    let mut ry = y0 + j + dy
    if ry < 0 {
      ry = 0
    } else if ry >= rh {
      ry = rh - 1
    }
    let srow = (y0 + j) * src_stride + x0
    let rrow = ry * ref_stride
    if in_x {
      let rbase = rrow + x0 + dx
      let mut acc = @simd.i32x4_splat(0U)
      let mut i = 0
      while i + 4 <= size {
        let a = @simd.i32x4_const(
          src[srow + i].reinterpret_as_uint(),
          src[srow + i + 1].reinterpret_as_uint(),
          src[srow + i + 2].reinterpret_as_uint(),
          src[srow + i + 3].reinterpret_as_uint(),
        )
        let b = @simd.i32x4_const(
          refp[rbase + i].reinterpret_as_uint(),
          refp[rbase + i + 1].reinterpret_as_uint(),
          refp[rbase + i + 2].reinterpret_as_uint(),
          refp[rbase + i + 3].reinterpret_as_uint(),
        )
        acc = @simd.i32x4_add(acc, @simd.i32x4_abs(@simd.i32x4_sub(a, b)))
        i = i + 4
      }
      total += @simd.i32x4_extract_lane(acc, 0).reinterpret_as_int().to_int64() +
        @simd.i32x4_extract_lane(acc, 1).reinterpret_as_int().to_int64() +
        @simd.i32x4_extract_lane(acc, 2).reinterpret_as_int().to_int64() +
        @simd.i32x4_extract_lane(acc, 3).reinterpret_as_int().to_int64()
      while i < size {
        let d = src[srow + i] - refp[rbase + i]
        total += (if d < 0 { -d } else { d }).to_int64()
        i = i + 1
      }
    } else {
      for i = 0; i < size; i = i + 1 {
        let mut rx = x0 + i + dx
        if rx < 0 {
          rx = 0
        } else if rx >= ref_stride {
          rx = ref_stride - 1
        }
        let d = src[srow + i] - refp[rrow + rx]
        total += (if d < 0 { -d } else { d }).to_int64()
      }
    }
  }
  total
}
