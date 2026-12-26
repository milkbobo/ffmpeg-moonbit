///|
/// SIMD (`@v128`) versions of the H.264 inverse-transform add kernels
/// (`libavcodec/h264idct_template.c`: `ff_h264_idct_add`,
/// `ff_h264_idct_dc_add`, `ff_h264_idct8_dc_add`).
/// Copyright (c) 2004-2011 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (C) 2004-2005 Michael Niedermayer, Loren Merritt
/// Copyright (C) 2003-2008 x264 project
///
/// Port of the vectorised formulation used by FFmpeg's x86 SIMD path
/// (`libavcodec/x86/h264_idct.asm`: `ff_h264_idct_add_8_sse2`,
/// `ff_h264_idct_dc_add_8_mmxext`, `ff_h264_idct8_dc_add_8_mmxext`):
/// the 4x4 transform as two lane-wise butterfly passes with the
/// transpose in between. Where the asm keeps lanes in `i16` with a
/// carefully overflow-free ordering, this port widens to `i32x4`
/// lanes with the scalar port's exact truncation points — the C
/// `SUINT` accumulators wrap exactly like `i32` lanes, and the
/// `int16_t` coefficient stores (`h264_store_coef` at 8-bit) are
/// reproduced as `<< 16 >> 16`, so the arithmetic is bit-identical to
/// the scalar port by construction rather than by overflow analysis.
/// Pass 1 runs over column lanes, pass 2 over row lanes; pixels stay
/// in the port's `Array[Int32]` planes (the asm's `packuswb` epilogue
/// becomes `min/max` lane clamps, equal to `av_clip_pixel`).
///
/// Deviations (documented): `ff_h264_idct8_add` (the full 8x8
/// transform) and the transform-bypass `add_pixels` family keep their
/// scalar ports — the 8x8 lane mesh is a follow-up; the wbtest
/// references are verbatim transcriptions of the scalar kernels
/// because the parent package's privates are not visible from a
/// subpackage.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels.
/// Equal outputs are asserted in `h264_idct_v128_wbtest.mbt`.

///|
/// `i32x4` from four scalars. */
#cfg(any(target="native", target="wasm"))
fn h264v_lane4(a : Int32, b : Int32, c : Int32, d : Int32) -> V128 {
  let v = @simd.i32x4_splat(0)
  let v = @simd.i32x4_replace_lane(v, a.reinterpret_as_uint(), 0)
  let v = @simd.i32x4_replace_lane(v, b.reinterpret_as_uint(), 1)
  let v = @simd.i32x4_replace_lane(v, c.reinterpret_as_uint(), 2)
  @simd.i32x4_replace_lane(v, d.reinterpret_as_uint(), 3)
}

///|
/// Signed lane extract. */
#cfg(any(target="native", target="wasm"))
fn h264v_ext(v : V128, lane : Int32) -> Int32 {
  @simd.i32x4_extract_lane(v, lane).reinterpret_as_int()
}

///|
/// `h264_store_coef`: `int16` wrap at 8-bit, identity above. */
#cfg(any(target="native", target="wasm"))
fn h264v_store(value : Int32, bit_depth : Int32) -> Int32 {
  if bit_depth == 8 {
    value << 16 >> 16
  } else {
    value
  }
}

///|
/// `ff_h264_idct_add`: 4x4 inverse transform, add to the pixel plane,
/// clear the coefficients. */
#cfg(any(target="native", target="wasm"))
pub fn h264_idct_add_v128(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth~ : Int32 = 8,
) -> Unit {
  // DC rounding, then pass 1 with the four columns as lanes.
  let r0 = h264v_lane4(
    h264v_store(block[bo] + 32, bit_depth),
    block[bo + 1],
    block[bo + 2],
    block[bo + 3],
  )
  let r1 = h264v_lane4(
    block[bo + 4],
    block[bo + 5],
    block[bo + 6],
    block[bo + 7],
  )
  let r2 = h264v_lane4(
    block[bo + 8],
    block[bo + 9],
    block[bo + 10],
    block[bo + 11],
  )
  let r3 = h264v_lane4(
    block[bo + 12],
    block[bo + 13],
    block[bo + 14],
    block[bo + 15],
  )
  let z0 = @simd.i32x4_add(r0, r2)
  let z1 = @simd.i32x4_sub(r0, r2)
  let z2 = @simd.i32x4_sub(@simd.i32x4_shr_s(r1, 1), r3)
  let z3 = @simd.i32x4_add(r1, @simd.i32x4_shr_s(r3, 1))
  // the int16 stores of the column pass
  let s0 = h264v_store_lane(@simd.i32x4_add(z0, z3), bit_depth)
  let s1 = h264v_store_lane(@simd.i32x4_add(z1, z2), bit_depth)
  let s2 = h264v_store_lane(@simd.i32x4_sub(z1, z2), bit_depth)
  let s3 = h264v_store_lane(@simd.i32x4_sub(z0, z3), bit_depth)
  // pass 2: lane-transpose the column-pass vectors (E_j lane i = new
  // block[row i][col j]) so the scalar row butterflies run lane-wise
  // over the four rows; outputs go down dst column i, +stride steps,
  // exactly like the scalar loop nesting
  let e0 = h264v_lane4(
    h264v_ext(s0, 0),
    h264v_ext(s1, 0),
    h264v_ext(s2, 0),
    h264v_ext(s3, 0),
  )
  let e1 = h264v_lane4(
    h264v_ext(s0, 1),
    h264v_ext(s1, 1),
    h264v_ext(s2, 1),
    h264v_ext(s3, 1),
  )
  let e2 = h264v_lane4(
    h264v_ext(s0, 2),
    h264v_ext(s1, 2),
    h264v_ext(s2, 2),
    h264v_ext(s3, 2),
  )
  let e3 = h264v_lane4(
    h264v_ext(s0, 3),
    h264v_ext(s1, 3),
    h264v_ext(s2, 3),
    h264v_ext(s3, 3),
  )
  let q0 = @simd.i32x4_add(e0, e2)
  let q1 = @simd.i32x4_sub(e0, e2)
  let q2 = @simd.i32x4_sub(@simd.i32x4_shr_s(e1, 1), e3)
  let q3 = @simd.i32x4_add(e1, @simd.i32x4_shr_s(e3, 1))
  let o0 = @simd.i32x4_shr_s(@simd.i32x4_add(q0, q3), 6)
  let o1 = @simd.i32x4_shr_s(@simd.i32x4_add(q1, q2), 6)
  let o2 = @simd.i32x4_shr_s(@simd.i32x4_sub(q1, q2), 6)
  let o3 = @simd.i32x4_shr_s(@simd.i32x4_sub(q0, q3), 6)
  let mx = (1 << bit_depth) - 1
  for r = 0; r < 4; r = r + 1 {
    let o = if r == 0 {
      o0
    } else if r == 1 {
      o1
    } else if r == 2 {
      o2
    } else {
      o3
    }
    let p = dst_off + r * stride
    dst[p] = h264v_clip(dst[p] + h264v_ext(o, 0), mx)
    dst[p + 1] = h264v_clip(dst[p + 1] + h264v_ext(o, 1), mx)
    dst[p + 2] = h264v_clip(dst[p + 2] + h264v_ext(o, 2), mx)
    dst[p + 3] = h264v_clip(dst[p + 3] + h264v_ext(o, 3), mx)
  }
  for i = 0; i < 16; i = i + 1 {
    block[bo + i] = 0
  }
}

///|
/// `h264_store_coef` applied lane-wise (the column-pass stores). */
#cfg(any(target="native", target="wasm"))
fn h264v_store_lane(v : V128, bit_depth : Int32) -> V128 {
  if bit_depth == 8 {
    @simd.i32x4_shr_s(@simd.i32x4_shl(v, 16), 16)
  } else {
    v
  }
}

///|
/// `av_clip_pixel` for the plane stores. */
#cfg(any(target="native", target="wasm"))
fn h264v_clip(x : Int32, mx : Int32) -> Int32 {
  if x < 0 {
    0
  } else if x > mx {
    mx
  } else {
    x
  }
}

///|
/// `ff_h264_idct_dc_add`: DC-only 4x4 residual add. */
#cfg(any(target="native", target="wasm"))
pub fn h264_idct_dc_add_v128(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth~ : Int32 = 8,
) -> Unit {
  let dc = (block[bo] + 32) >> 6
  block[bo] = 0
  let dcv = @simd.i32x4_splat(dc.reinterpret_as_uint())
  let lim = @simd.i32x4_splat(((1 << bit_depth) - 1).reinterpret_as_uint())
  let zero = @simd.i32x4_splat(0)
  for row = 0; row < 4; row = row + 1 {
    let p = dst_off + row * stride
    let cur = h264v_lane4(dst[p], dst[p + 1], dst[p + 2], dst[p + 3])
    let v = @simd.i32x4_min_s(
      @simd.i32x4_max_s(@simd.i32x4_add(cur, dcv), zero),
      lim,
    )
    dst[p] = h264v_ext(v, 0)
    dst[p + 1] = h264v_ext(v, 1)
    dst[p + 2] = h264v_ext(v, 2)
    dst[p + 3] = h264v_ext(v, 3)
  }
}

///|
/// `ff_h264_idct8_dc_add`: DC-only 8x8 residual add. */
#cfg(any(target="native", target="wasm"))
pub fn h264_idct8_dc_add_v128(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth~ : Int32 = 8,
) -> Unit {
  let dc = (block[bo] + 32) >> 6
  block[bo] = 0
  let dcv = @simd.i32x4_splat(dc.reinterpret_as_uint())
  let lim = @simd.i32x4_splat(((1 << bit_depth) - 1).reinterpret_as_uint())
  let zero = @simd.i32x4_splat(0)
  for row = 0; row < 8; row = row + 1 {
    for half = 0; half < 2; half = half + 1 {
      let p = dst_off + row * stride + 4 * half
      let cur = h264v_lane4(dst[p], dst[p + 1], dst[p + 2], dst[p + 3])
      let v = @simd.i32x4_min_s(
        @simd.i32x4_max_s(@simd.i32x4_add(cur, dcv), zero),
        lim,
      )
      dst[p] = h264v_ext(v, 0)
      dst[p + 1] = h264v_ext(v, 1)
      dst[p + 2] = h264v_ext(v, 2)
      dst[p + 3] = h264v_ext(v, 3)
    }
  }
}

///|
/// `ff_h264_idct8_add`: 8x8 integer IDCT + residual add (against
/// `libavcodec/x86/h264_idct.asm` & `h264_idct_10bit.asm`).
/// Processes 4 columns per step in pass 1 and 4 rows per step in pass 2 using
/// `i32x4`, matching `libavcodec/h264_idct.mbt:h264_idct8_add` bit for bit.
#cfg(any(target="native", target="wasm"))
pub fn h264_idct8_add_v128(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth~ : Int32 = 8,
) -> Unit {
  block[bo] = h264v_store(block[bo] + 32, bit_depth)
  // Pass 1: 8 columns in 2 groups of 4 (`i = 0..3`, `4..7`)
  for half = 0; half < 2; half = half + 1 {
    let base = bo + half * 4
    let r0 = h264v_lane4(
      block[base],
      block[base + 1],
      block[base + 2],
      block[base + 3],
    )
    let r1 = h264v_lane4(
      block[base + 8],
      block[base + 9],
      block[base + 10],
      block[base + 11],
    )
    let r2 = h264v_lane4(
      block[base + 16],
      block[base + 17],
      block[base + 18],
      block[base + 19],
    )
    let r3 = h264v_lane4(
      block[base + 24],
      block[base + 25],
      block[base + 26],
      block[base + 27],
    )
    let r4 = h264v_lane4(
      block[base + 32],
      block[base + 33],
      block[base + 34],
      block[base + 35],
    )
    let r5 = h264v_lane4(
      block[base + 40],
      block[base + 41],
      block[base + 42],
      block[base + 43],
    )
    let r6 = h264v_lane4(
      block[base + 48],
      block[base + 49],
      block[base + 50],
      block[base + 51],
    )
    let r7 = h264v_lane4(
      block[base + 56],
      block[base + 57],
      block[base + 58],
      block[base + 59],
    )

    let a0 = @simd.i32x4_add(r0, r4)
    let a2 = @simd.i32x4_sub(r0, r4)
    let a4 = @simd.i32x4_sub(@simd.i32x4_shr_s(r2, 1), r6)
    let a6 = @simd.i32x4_add(@simd.i32x4_shr_s(r6, 1), r2)
    let b0 = @simd.i32x4_add(a0, a6)
    let b2 = @simd.i32x4_add(a2, a4)
    let b4 = @simd.i32x4_sub(a2, a4)
    let b6 = @simd.i32x4_sub(a0, a6)

    let z = @simd.i32x4_splat(0U)
    let a1 = @simd.i32x4_sub(
      @simd.i32x4_sub(@simd.i32x4_add(@simd.i32x4_sub(z, r3), r5), r7),
      @simd.i32x4_shr_s(r7, 1),
    )
    let a3 = @simd.i32x4_sub(
      @simd.i32x4_sub(@simd.i32x4_add(r1, r7), r3),
      @simd.i32x4_shr_s(r3, 1),
    )
    let a5 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(@simd.i32x4_sub(z, r1), r7), r5),
      @simd.i32x4_shr_s(r5, 1),
    )
    let a7 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(r3, r5), r1),
      @simd.i32x4_shr_s(r1, 1),
    )
    let b1 = @simd.i32x4_add(@simd.i32x4_shr_s(a7, 2), a1)
    let b3 = @simd.i32x4_add(a3, @simd.i32x4_shr_s(a5, 2))
    let b5 = @simd.i32x4_sub(@simd.i32x4_shr_s(a3, 2), a5)
    let b7 = @simd.i32x4_sub(a7, @simd.i32x4_shr_s(a1, 2))

    let o0 = h264v_store_lane(@simd.i32x4_add(b0, b7), bit_depth)
    let o7 = h264v_store_lane(@simd.i32x4_sub(b0, b7), bit_depth)
    let o1 = h264v_store_lane(@simd.i32x4_add(b2, b5), bit_depth)
    let o6 = h264v_store_lane(@simd.i32x4_sub(b2, b5), bit_depth)
    let o2 = h264v_store_lane(@simd.i32x4_add(b4, b3), bit_depth)
    let o5 = h264v_store_lane(@simd.i32x4_sub(b4, b3), bit_depth)
    let o3 = h264v_store_lane(@simd.i32x4_add(b6, b1), bit_depth)
    let o4 = h264v_store_lane(@simd.i32x4_sub(b6, b1), bit_depth)

    for k = 0; k < 4; k = k + 1 {
      let c = base + k
      block[c] = h264v_ext(o0, k)
      block[c + 8] = h264v_ext(o1, k)
      block[c + 16] = h264v_ext(o2, k)
      block[c + 24] = h264v_ext(o3, k)
      block[c + 32] = h264v_ext(o4, k)
      block[c + 40] = h264v_ext(o5, k)
      block[c + 48] = h264v_ext(o6, k)
      block[c + 56] = h264v_ext(o7, k)
    }
  }
  // Pass 2: 8 rows in 2 groups of 4 (`i = 0..3`, `4..7`), transposed to `dst`
  let zero = @simd.i32x4_splat(0U)
  let lim = @simd.i32x4_splat(((1 << bit_depth) - 1).reinterpret_as_uint())
  for half = 0; half < 2; half = half + 1 {
    let i0 = half * 4
    let r0 = h264v_lane4(
      block[bo + i0 * 8],
      block[bo + (i0 + 1) * 8],
      block[bo + (i0 + 2) * 8],
      block[bo + (i0 + 3) * 8],
    )
    let r1 = h264v_lane4(
      block[bo + i0 * 8 + 1],
      block[bo + (i0 + 1) * 8 + 1],
      block[bo + (i0 + 2) * 8 + 1],
      block[bo + (i0 + 3) * 8 + 1],
    )
    let r2 = h264v_lane4(
      block[bo + i0 * 8 + 2],
      block[bo + (i0 + 1) * 8 + 2],
      block[bo + (i0 + 2) * 8 + 2],
      block[bo + (i0 + 3) * 8 + 2],
    )
    let r3 = h264v_lane4(
      block[bo + i0 * 8 + 3],
      block[bo + (i0 + 1) * 8 + 3],
      block[bo + (i0 + 2) * 8 + 3],
      block[bo + (i0 + 3) * 8 + 3],
    )
    let r4 = h264v_lane4(
      block[bo + i0 * 8 + 4],
      block[bo + (i0 + 1) * 8 + 4],
      block[bo + (i0 + 2) * 8 + 4],
      block[bo + (i0 + 3) * 8 + 4],
    )
    let r5 = h264v_lane4(
      block[bo + i0 * 8 + 5],
      block[bo + (i0 + 1) * 8 + 5],
      block[bo + (i0 + 2) * 8 + 5],
      block[bo + (i0 + 3) * 8 + 5],
    )
    let r6 = h264v_lane4(
      block[bo + i0 * 8 + 6],
      block[bo + (i0 + 1) * 8 + 6],
      block[bo + (i0 + 2) * 8 + 6],
      block[bo + (i0 + 3) * 8 + 6],
    )
    let r7 = h264v_lane4(
      block[bo + i0 * 8 + 7],
      block[bo + (i0 + 1) * 8 + 7],
      block[bo + (i0 + 2) * 8 + 7],
      block[bo + (i0 + 3) * 8 + 7],
    )

    let a0 = @simd.i32x4_add(r0, r4)
    let a2 = @simd.i32x4_sub(r0, r4)
    let a4 = @simd.i32x4_sub(@simd.i32x4_shr_s(r2, 1), r6)
    let a6 = @simd.i32x4_add(@simd.i32x4_shr_s(r6, 1), r2)
    let b0 = @simd.i32x4_add(a0, a6)
    let b2 = @simd.i32x4_add(a2, a4)
    let b4 = @simd.i32x4_sub(a2, a4)
    let b6 = @simd.i32x4_sub(a0, a6)

    let a1 = @simd.i32x4_sub(
      @simd.i32x4_sub(@simd.i32x4_add(@simd.i32x4_sub(zero, r3), r5), r7),
      @simd.i32x4_shr_s(r7, 1),
    )
    let a3 = @simd.i32x4_sub(
      @simd.i32x4_sub(@simd.i32x4_add(r1, r7), r3),
      @simd.i32x4_shr_s(r3, 1),
    )
    let a5 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(@simd.i32x4_sub(zero, r1), r7), r5),
      @simd.i32x4_shr_s(r5, 1),
    )
    let a7 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(r3, r5), r1),
      @simd.i32x4_shr_s(r1, 1),
    )
    let b1 = @simd.i32x4_add(@simd.i32x4_shr_s(a7, 2), a1)
    let b3 = @simd.i32x4_add(a3, @simd.i32x4_shr_s(a5, 2))
    let b5 = @simd.i32x4_sub(@simd.i32x4_shr_s(a3, 2), a5)
    let b7 = @simd.i32x4_sub(a7, @simd.i32x4_shr_s(a1, 2))

    let res = [
      @simd.i32x4_shr_s(@simd.i32x4_add(b0, b7), 6),
      @simd.i32x4_shr_s(@simd.i32x4_add(b2, b5), 6),
      @simd.i32x4_shr_s(@simd.i32x4_add(b4, b3), 6),
      @simd.i32x4_shr_s(@simd.i32x4_add(b6, b1), 6),
      @simd.i32x4_shr_s(@simd.i32x4_sub(b6, b1), 6),
      @simd.i32x4_shr_s(@simd.i32x4_sub(b4, b3), 6),
      @simd.i32x4_shr_s(@simd.i32x4_sub(b2, b5), 6),
      @simd.i32x4_shr_s(@simd.i32x4_sub(b0, b7), 6),
    ]
    for row = 0; row < 8; row = row + 1 {
      let p = dst_off + row * stride + i0
      let cur = h264v_lane4(dst[p], dst[p + 1], dst[p + 2], dst[p + 3])
      let v = @simd.i32x4_min_s(
        @simd.i32x4_max_s(@simd.i32x4_add(cur, res[row]), zero),
        lim,
      )
      dst[p] = h264v_ext(v, 0)
      dst[p + 1] = h264v_ext(v, 1)
      dst[p + 2] = h264v_ext(v, 2)
      dst[p + 3] = h264v_ext(v, 3)
    }
  }
  for i = 0; i < 64; i = i + 1 {
    block[bo + i] = 0
  }
}

///|
/// `ff_h264_luma_dc_dequant_idct`: 4x4 Hadamard transform + dequantisation
/// across all 4 columns in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn h264_luma_dc_dequant_idct_v128(
  out : Array[Int32],
  out_off : Int32,
  input : Array[Int32],
  in_off : Int32,
  qmul : Int32,
  bit_depth~ : Int32 = 8,
) -> Unit {
  // Pass 1: 4 rows in parallel (`c0..c3` are the 4 columns)
  let c0 = h264v_lane4(
    input[in_off],
    input[in_off + 4],
    input[in_off + 8],
    input[in_off + 12],
  )
  let c1 = h264v_lane4(
    input[in_off + 1],
    input[in_off + 5],
    input[in_off + 9],
    input[in_off + 13],
  )
  let c2 = h264v_lane4(
    input[in_off + 2],
    input[in_off + 6],
    input[in_off + 10],
    input[in_off + 14],
  )
  let c3 = h264v_lane4(
    input[in_off + 3],
    input[in_off + 7],
    input[in_off + 11],
    input[in_off + 15],
  )
  let z0 = @simd.i32x4_add(c0, c1)
  let z1 = @simd.i32x4_sub(c0, c1)
  let z2 = @simd.i32x4_sub(c2, c3)
  let z3 = @simd.i32x4_add(c2, c3)
  let t0 = @simd.i32x4_add(z0, z3)
  let t1 = @simd.i32x4_sub(z0, z3)
  let t2 = @simd.i32x4_sub(z1, z2)
  let t3 = @simd.i32x4_add(z1, z2)
  // Transpose into 4 rows `r0..r3` (`r[row]` holds `temp[row*4 + 0..3]`)
  let r0 = h264v_lane4(
    h264v_ext(t0, 0),
    h264v_ext(t1, 0),
    h264v_ext(t2, 0),
    h264v_ext(t3, 0),
  )
  let r1 = h264v_lane4(
    h264v_ext(t0, 1),
    h264v_ext(t1, 1),
    h264v_ext(t2, 1),
    h264v_ext(t3, 1),
  )
  let r2 = h264v_lane4(
    h264v_ext(t0, 2),
    h264v_ext(t1, 2),
    h264v_ext(t2, 2),
    h264v_ext(t3, 2),
  )
  let r3 = h264v_lane4(
    h264v_ext(t0, 3),
    h264v_ext(t1, 3),
    h264v_ext(t2, 3),
    h264v_ext(t3, 3),
  )
  // Pass 2: vertical Hadamard + dequant over all 4 columns in parallel
  let v0 = @simd.i32x4_add(r0, r2)
  let v1 = @simd.i32x4_sub(r0, r2)
  let v2 = @simd.i32x4_sub(r1, r3)
  let v3 = @simd.i32x4_add(r1, r3)
  let vq = @simd.i32x4_splat(qmul.reinterpret_as_uint())
  let rnd = @simd.i32x4_splat(128U)
  let d0 = h264v_store_lane(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_add(v0, v3), vq), rnd),
      8,
    ),
    bit_depth,
  )
  let d1 = h264v_store_lane(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_add(v1, v2), vq), rnd),
      8,
    ),
    bit_depth,
  )
  let d2 = h264v_store_lane(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_sub(v1, v2), vq), rnd),
      8,
    ),
    bit_depth,
  )
  let d3 = h264v_store_lane(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_sub(v0, v3), vq), rnd),
      8,
    ),
    bit_depth,
  )
  let x_offset : Array[Int32] = [0, 32, 128, 160]
  for i = 0; i < 4; i = i + 1 {
    let off = out_off + x_offset[i]
    out[off] = h264v_ext(d0, i)
    out[off + 16] = h264v_ext(d1, i)
    out[off + 64] = h264v_ext(d2, i)
    out[off + 80] = h264v_ext(d3, i)
  }
}
