///|
/// 4-column parallel `i32x4` AV1 wide inverse transforms (DCT16, DCT32, DCT64,
/// ADST8, ADST16 + internal `tx64` DCT4/8 helpers), against dav1d `src/x86/itx.asm`.
/// Copyright © 2018-2019, VideoLAN and dav1d authors
/// Copyright © 2018-2019, Two Orioles, LLC
/// dav1d is BSD-2-Clause; this port keeps the same algorithm with LGPL-2.1-or-later packaging. See LICENSE.md.
/// Bit-exact against `libavcodec/av1_itx.mbt` & `libavcodec/av1_itx64.mbt`.

///|
#cfg(any(target="native", target="wasm"))
fn iw_splat(v : Int32) -> V128 {
  @simd.i32x4_splat(v.reinterpret_as_uint())
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_add(a : V128, b : V128) -> V128 {
  @simd.i32x4_add(a, b)
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_addc(a : V128, k : Int32) -> V128 {
  @simd.i32x4_add(a, @simd.i32x4_splat(k.reinterpret_as_uint()))
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_sub(a : V128, b : V128) -> V128 {
  @simd.i32x4_sub(a, b)
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_mulc(a : V128, k : Int32) -> V128 {
  @simd.i32x4_mul(a, @simd.i32x4_splat(k.reinterpret_as_uint()))
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_shr(a : V128, sh : Int32) -> V128 {
  @simd.i32x4_shr_s(a, sh)
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_neg(a : V128) -> V128 {
  @simd.i32x4_neg(a)
}

///|
#cfg(any(target="native", target="wasm"))
fn iw_clip(v : V128, vmin : V128, vmax : V128) -> V128 {
  @simd.i32x4_min_s(@simd.i32x4_max_s(v, vmin), vmax)
}

///|
#cfg(any(target="native", target="wasm"))
fn av1_inv_dct4_4col_int_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  tx64 : Bool,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  let in0 = av1v_load4(c, base)
  let in1 = av1v_load4(c, base + stride)
  let (t0, t1, t2, t3) = if tx64 {
    let t0 = iw_shr(iw_addc(iw_mulc(in0, 181), 128), 8)
    (
      t0,
      t0,
      iw_shr(iw_addc(iw_mulc(in1, 1567), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in1, 3784), 2048), 12),
    )
  } else {
    let in2 = av1v_load4(c, base + 2 * stride)
    let in3 = av1v_load4(c, base + 3 * stride)
    (
      iw_shr(iw_addc(iw_mulc(iw_add(in0, in2), 181), 128), 8),
      iw_shr(iw_addc(iw_mulc(iw_sub(in0, in2), 181), 128), 8),
      iw_sub(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in1, 1567), iw_mulc(in3, -312)), 2048),
          12,
        ),
        in3,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in1, -312), iw_mulc(in3, 1567)), 2048),
          12,
        ),
        in1,
      ),
    )
  }
  av1v_store4(c, base, iw_clip(iw_add(t0, t3), vmin, vmax))
  av1v_store4(c, base + stride, iw_clip(iw_add(t1, t2), vmin, vmax))
  av1v_store4(c, base + 2 * stride, iw_clip(iw_sub(t1, t2), vmin, vmax))
  av1v_store4(c, base + 3 * stride, iw_clip(iw_sub(t0, t3), vmin, vmax))
}

///|
#cfg(any(target="native", target="wasm"))
fn av1_inv_dct8_4col_int_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  tx64 : Bool,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  av1_inv_dct4_4col_int_v128(c, base, stride << 1, min, max, tx64)
  let in1 = av1v_load4(c, base + stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let (t4a, t5a, t6a, t7a) = if tx64 {
    (
      iw_shr(iw_addc(iw_mulc(in1, 799), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in3, -2276), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in3, 3406), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in1, 4017), 2048), 12),
    )
  } else {
    let in5 = av1v_load4(c, base + 5 * stride)
    let in7 = av1v_load4(c, base + 7 * stride)
    (
      iw_sub(
        iw_shr(iw_addc(iw_sub(iw_mulc(in1, 799), iw_mulc(in7, -79)), 2048), 12),
        in7,
      ),
      iw_shr(iw_addc(iw_sub(iw_mulc(in5, 1703), iw_mulc(in3, 1138)), 1024), 11),
      iw_shr(iw_addc(iw_add(iw_mulc(in5, 1138), iw_mulc(in3, 1703)), 1024), 11),
      iw_add(
        iw_shr(iw_addc(iw_add(iw_mulc(in1, -79), iw_mulc(in7, 799)), 2048), 12),
        in1,
      ),
    )
  }
  let t4 = iw_clip(iw_add(t4a, t5a), vmin, vmax)
  let t5a2 = iw_clip(iw_sub(t4a, t5a), vmin, vmax)
  let t7 = iw_clip(iw_add(t7a, t6a), vmin, vmax)
  let t6a2 = iw_clip(iw_sub(t7a, t6a), vmin, vmax)
  let t5 = iw_shr(iw_addc(iw_mulc(iw_sub(t6a2, t5a2), 181), 128), 8)
  let t6 = iw_shr(iw_addc(iw_mulc(iw_add(t6a2, t5a2), 181), 128), 8)
  let t0 = av1v_load4(c, base)
  let t1 = av1v_load4(c, base + 2 * stride)
  let t2 = av1v_load4(c, base + 4 * stride)
  let t3 = av1v_load4(c, base + 6 * stride)
  av1v_store4(c, base, iw_clip(iw_add(t0, t7), vmin, vmax))
  av1v_store4(c, base + stride, iw_clip(iw_add(t1, t6), vmin, vmax))
  av1v_store4(c, base + 2 * stride, iw_clip(iw_add(t2, t5), vmin, vmax))
  av1v_store4(c, base + 3 * stride, iw_clip(iw_add(t3, t4), vmin, vmax))
  av1v_store4(c, base + 4 * stride, iw_clip(iw_sub(t3, t4), vmin, vmax))
  av1v_store4(c, base + 5 * stride, iw_clip(iw_sub(t2, t5), vmin, vmax))
  av1v_store4(c, base + 6 * stride, iw_clip(iw_sub(t1, t6), vmin, vmax))
  av1v_store4(c, base + 7 * stride, iw_clip(iw_sub(t0, t7), vmin, vmax))
}

///|
#cfg(any(target="native", target="wasm"))
fn av1_inv_dct16_4col_int_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  tx64 : Bool,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  av1_inv_dct8_4col_int_v128(c, base, stride << 1, min, max, tx64)
  let in1 = av1v_load4(c, base + stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let in5 = av1v_load4(c, base + 5 * stride)
  let in7 = av1v_load4(c, base + 7 * stride)
  let (t8a, t9a, t10a, t11a, t12a, t13a, t14a, t15a) = if tx64 {
    (
      iw_shr(iw_addc(iw_mulc(in1, 401), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in7, -2598), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in5, 1931), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in3, -1189), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in3, 3920), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in5, 3612), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in7, 3166), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in1, 4076), 2048), 12),
    )
  } else {
    let in9 = av1v_load4(c, base + 9 * stride)
    let in11 = av1v_load4(c, base + 11 * stride)
    let in13 = av1v_load4(c, base + 13 * stride)
    let in15 = av1v_load4(c, base + 15 * stride)
    (
      iw_sub(
        iw_shr(iw_addc(iw_sub(iw_mulc(in1, 401), iw_mulc(in15, -20)), 2048), 12),
        in15,
      ),
      iw_shr(iw_addc(iw_sub(iw_mulc(in9, 1583), iw_mulc(in7, 1299)), 1024), 11),
      iw_sub(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in5, 1931), iw_mulc(in11, -484)), 2048),
          12,
        ),
        in11,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in13, -176), iw_mulc(in3, 1189)), 2048),
          12,
        ),
        in13,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in13, 1189), iw_mulc(in3, -176)), 2048),
          12,
        ),
        in3,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in5, -484), iw_mulc(in11, 1931)), 2048),
          12,
        ),
        in5,
      ),
      iw_shr(iw_addc(iw_add(iw_mulc(in9, 1299), iw_mulc(in7, 1583)), 1024), 11),
      iw_add(
        iw_shr(iw_addc(iw_add(iw_mulc(in1, -20), iw_mulc(in15, 401)), 2048), 12),
        in1,
      ),
    )
  }
  let t8 = iw_clip(iw_add(t8a, t9a), vmin, vmax)
  let t9 = iw_clip(iw_sub(t8a, t9a), vmin, vmax)
  let t10 = iw_clip(iw_sub(t11a, t10a), vmin, vmax)
  let t11 = iw_clip(iw_add(t11a, t10a), vmin, vmax)
  let t12 = iw_clip(iw_add(t12a, t13a), vmin, vmax)
  let t13 = iw_clip(iw_sub(t12a, t13a), vmin, vmax)
  let t14 = iw_clip(iw_sub(t15a, t14a), vmin, vmax)
  let t15 = iw_clip(iw_add(t15a, t14a), vmin, vmax)
  let t9a2 = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(t14, 1567), iw_mulc(t9, -312)), 2048), 12),
    t9,
  )
  let t14a2 = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t14, -312), iw_mulc(t9, 1567)), 2048), 12),
    t14,
  )
  let t10a2 = iw_sub(
    iw_shr(
      iw_addc(iw_neg(iw_add(iw_mulc(t13, -312), iw_mulc(t10, 1567))), 2048),
      12,
    ),
    t13,
  )
  let t13a2 = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(t13, 1567), iw_mulc(t10, -312)), 2048), 12),
    t10,
  )
  let t8a2 = iw_clip(iw_add(t8, t11), vmin, vmax)
  let t9_2 = iw_clip(iw_add(t9a2, t10a2), vmin, vmax)
  let t10_2 = iw_clip(iw_sub(t9a2, t10a2), vmin, vmax)
  let t11a2 = iw_clip(iw_sub(t8, t11), vmin, vmax)
  let t12a2 = iw_clip(iw_sub(t15, t12), vmin, vmax)
  let t13_2 = iw_clip(iw_sub(t14a2, t13a2), vmin, vmax)
  let t14_2 = iw_clip(iw_add(t14a2, t13a2), vmin, vmax)
  let t15a2 = iw_clip(iw_add(t15, t12), vmin, vmax)
  let t10a3 = iw_shr(iw_addc(iw_mulc(iw_sub(t13_2, t10_2), 181), 128), 8)
  let t13a3 = iw_shr(iw_addc(iw_mulc(iw_add(t13_2, t10_2), 181), 128), 8)
  let t11_2 = iw_shr(iw_addc(iw_mulc(iw_sub(t12a2, t11a2), 181), 128), 8)
  let t12_2 = iw_shr(iw_addc(iw_mulc(iw_add(t12a2, t11a2), 181), 128), 8)
  let t0 = av1v_load4(c, base)
  let t1 = av1v_load4(c, base + 2 * stride)
  let t2 = av1v_load4(c, base + 4 * stride)
  let t3 = av1v_load4(c, base + 6 * stride)
  let t4 = av1v_load4(c, base + 8 * stride)
  let t5 = av1v_load4(c, base + 10 * stride)
  let t6 = av1v_load4(c, base + 12 * stride)
  let t7 = av1v_load4(c, base + 14 * stride)
  av1v_store4(c, base, iw_clip(iw_add(t0, t15a2), vmin, vmax))
  av1v_store4(c, base + stride, iw_clip(iw_add(t1, t14_2), vmin, vmax))
  av1v_store4(c, base + 2 * stride, iw_clip(iw_add(t2, t13a3), vmin, vmax))
  av1v_store4(c, base + 3 * stride, iw_clip(iw_add(t3, t12_2), vmin, vmax))
  av1v_store4(c, base + 4 * stride, iw_clip(iw_add(t4, t11_2), vmin, vmax))
  av1v_store4(c, base + 5 * stride, iw_clip(iw_add(t5, t10a3), vmin, vmax))
  av1v_store4(c, base + 6 * stride, iw_clip(iw_add(t6, t9_2), vmin, vmax))
  av1v_store4(c, base + 7 * stride, iw_clip(iw_add(t7, t8a2), vmin, vmax))
  av1v_store4(c, base + 8 * stride, iw_clip(iw_sub(t7, t8a2), vmin, vmax))
  av1v_store4(c, base + 9 * stride, iw_clip(iw_sub(t6, t9_2), vmin, vmax))
  av1v_store4(c, base + 10 * stride, iw_clip(iw_sub(t5, t10a3), vmin, vmax))
  av1v_store4(c, base + 11 * stride, iw_clip(iw_sub(t4, t11_2), vmin, vmax))
  av1v_store4(c, base + 12 * stride, iw_clip(iw_sub(t3, t12_2), vmin, vmax))
  av1v_store4(c, base + 13 * stride, iw_clip(iw_sub(t2, t13a3), vmin, vmax))
  av1v_store4(c, base + 14 * stride, iw_clip(iw_sub(t1, t14_2), vmin, vmax))
  av1v_store4(c, base + 15 * stride, iw_clip(iw_sub(t0, t15a2), vmin, vmax))
}

///|
#cfg(any(target="native", target="wasm"))
fn av1_inv_dct32_4col_int_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  tx64 : Bool,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  av1_inv_dct16_4col_int_v128(c, base, stride << 1, min, max, tx64)
  let in1 = av1v_load4(c, base + stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let in5 = av1v_load4(c, base + 5 * stride)
  let in7 = av1v_load4(c, base + 7 * stride)
  let in9 = av1v_load4(c, base + 9 * stride)
  let in11 = av1v_load4(c, base + 11 * stride)
  let in13 = av1v_load4(c, base + 13 * stride)
  let in15 = av1v_load4(c, base + 15 * stride)
  let (
    t16a,
    t17a,
    t18a,
    t19a,
    t20a,
    t21a,
    t22a,
    t23a,
    t24a,
    t25a,
    t26a,
    t27a,
    t28a,
    t29a,
    t30a,
    t31a,
  ) = if tx64 {
    (
      iw_shr(iw_addc(iw_mulc(in1, 201), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in15, -2751), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in9, 1751), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in7, -1380), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in5, 995), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in11, -2106), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in13, 2440), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in3, -601), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in3, 4052), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in13, 3290), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in11, 3513), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in5, 3973), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in7, 3857), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in9, 3703), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in15, 3035), 2048), 12),
      iw_shr(iw_addc(iw_mulc(in1, 4091), 2048), 12),
    )
  } else {
    let in17 = av1v_load4(c, base + 17 * stride)
    let in19 = av1v_load4(c, base + 19 * stride)
    let in21 = av1v_load4(c, base + 21 * stride)
    let in23 = av1v_load4(c, base + 23 * stride)
    let in25 = av1v_load4(c, base + 25 * stride)
    let in27 = av1v_load4(c, base + 27 * stride)
    let in29 = av1v_load4(c, base + 29 * stride)
    let in31 = av1v_load4(c, base + 31 * stride)
    (
      iw_sub(
        iw_shr(iw_addc(iw_sub(iw_mulc(in1, 201), iw_mulc(in31, -5)), 2048), 12),
        in31,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in17, -1061), iw_mulc(in15, 2751)), 2048),
          12,
        ),
        in17,
      ),
      iw_sub(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in9, 1751), iw_mulc(in23, -393)), 2048),
          12,
        ),
        in23,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in25, -239), iw_mulc(in7, 1380)), 2048),
          12,
        ),
        in25,
      ),
      iw_sub(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in5, 995), iw_mulc(in27, -123)), 2048),
          12,
        ),
        in27,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_sub(iw_mulc(in21, -583), iw_mulc(in11, 2106)), 2048),
          12,
        ),
        in21,
      ),
      iw_shr(
        iw_addc(iw_sub(iw_mulc(in13, 1220), iw_mulc(in19, 1645)), 1024),
        11,
      ),
      iw_add(
        iw_shr(iw_addc(iw_sub(iw_mulc(in29, -44), iw_mulc(in3, 601)), 2048), 12),
        in29,
      ),
      iw_add(
        iw_shr(iw_addc(iw_add(iw_mulc(in29, 601), iw_mulc(in3, -44)), 2048), 12),
        in3,
      ),
      iw_shr(
        iw_addc(iw_add(iw_mulc(in13, 1645), iw_mulc(in19, 1220)), 1024),
        11,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in21, 2106), iw_mulc(in11, -583)), 2048),
          12,
        ),
        in11,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in5, -123), iw_mulc(in27, 995)), 2048),
          12,
        ),
        in5,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in25, 1380), iw_mulc(in7, -239)), 2048),
          12,
        ),
        in7,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in9, -393), iw_mulc(in23, 1751)), 2048),
          12,
        ),
        in9,
      ),
      iw_add(
        iw_shr(
          iw_addc(iw_add(iw_mulc(in17, 2751), iw_mulc(in15, -1061)), 2048),
          12,
        ),
        in15,
      ),
      iw_add(
        iw_shr(iw_addc(iw_add(iw_mulc(in1, -5), iw_mulc(in31, 201)), 2048), 12),
        in1,
      ),
    )
  }
  let t16 = iw_clip(iw_add(t16a, t17a), vmin, vmax)
  let t17 = iw_clip(iw_sub(t16a, t17a), vmin, vmax)
  let t18 = iw_clip(iw_sub(t19a, t18a), vmin, vmax)
  let t19 = iw_clip(iw_add(t19a, t18a), vmin, vmax)
  let t20 = iw_clip(iw_add(t20a, t21a), vmin, vmax)
  let t21 = iw_clip(iw_sub(t20a, t21a), vmin, vmax)
  let t22 = iw_clip(iw_sub(t23a, t22a), vmin, vmax)
  let t23 = iw_clip(iw_add(t23a, t22a), vmin, vmax)
  let t24 = iw_clip(iw_add(t24a, t25a), vmin, vmax)
  let t25 = iw_clip(iw_sub(t24a, t25a), vmin, vmax)
  let t26 = iw_clip(iw_sub(t27a, t26a), vmin, vmax)
  let t27 = iw_clip(iw_add(t27a, t26a), vmin, vmax)
  let t28 = iw_clip(iw_add(t28a, t29a), vmin, vmax)
  let t29 = iw_clip(iw_sub(t28a, t29a), vmin, vmax)
  let t30 = iw_clip(iw_sub(t31a, t30a), vmin, vmax)
  let t31 = iw_clip(iw_add(t31a, t30a), vmin, vmax)
  let t17a2 = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(t30, 799), iw_mulc(t17, -79)), 2048), 12),
    t17,
  )
  let t30a2 = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t30, -79), iw_mulc(t17, 799)), 2048), 12),
    t30,
  )
  let t18a2 = iw_sub(
    iw_shr(
      iw_addc(iw_neg(iw_add(iw_mulc(t29, -79), iw_mulc(t18, 799))), 2048),
      12,
    ),
    t29,
  )
  let t29a2 = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(t29, 799), iw_mulc(t18, -79)), 2048), 12),
    t18,
  )
  let t21a2 = iw_shr(
    iw_addc(iw_sub(iw_mulc(t26, 1703), iw_mulc(t21, 1138)), 1024),
    11,
  )
  let t26a2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t26, 1138), iw_mulc(t21, 1703)), 1024),
    11,
  )
  let t22a2 = iw_shr(
    iw_addc(iw_neg(iw_add(iw_mulc(t25, 1138), iw_mulc(t22, 1703))), 1024),
    11,
  )
  let t25a2 = iw_shr(
    iw_addc(iw_sub(iw_mulc(t25, 1703), iw_mulc(t22, 1138)), 1024),
    11,
  )
  let t16a2 = iw_clip(iw_add(t16, t19), vmin, vmax)
  let t17_2 = iw_clip(iw_add(t17a2, t18a2), vmin, vmax)
  let t18_2 = iw_clip(iw_sub(t17a2, t18a2), vmin, vmax)
  let t19a2 = iw_clip(iw_sub(t16, t19), vmin, vmax)
  let t20a2 = iw_clip(iw_sub(t23, t20), vmin, vmax)
  let t21_2 = iw_clip(iw_sub(t22a2, t21a2), vmin, vmax)
  let t22_2 = iw_clip(iw_add(t22a2, t21a2), vmin, vmax)
  let t23a2 = iw_clip(iw_add(t23, t20), vmin, vmax)
  let t24a2 = iw_clip(iw_add(t24, t27), vmin, vmax)
  let t25_2 = iw_clip(iw_add(t25a2, t26a2), vmin, vmax)
  let t26_2 = iw_clip(iw_sub(t25a2, t26a2), vmin, vmax)
  let t27a2 = iw_clip(iw_sub(t24, t27), vmin, vmax)
  let t28a2 = iw_clip(iw_sub(t31, t28), vmin, vmax)
  let t29_2 = iw_clip(iw_sub(t30a2, t29a2), vmin, vmax)
  let t30_2 = iw_clip(iw_add(t30a2, t29a2), vmin, vmax)
  let t31a2 = iw_clip(iw_add(t31, t28), vmin, vmax)
  let t18a3 = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(t29_2, 1567), iw_mulc(t18_2, -312)), 2048),
      12,
    ),
    t18_2,
  )
  let t29a3 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t29_2, -312), iw_mulc(t18_2, 1567)), 2048),
      12,
    ),
    t29_2,
  )
  let t19_2x = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(t28a2, 1567), iw_mulc(t19a2, -312)), 2048),
      12,
    ),
    t19a2,
  )
  let t28_2 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t28a2, -312), iw_mulc(t19a2, 1567)), 2048),
      12,
    ),
    t28a2,
  )
  let t20_2 = iw_sub(
    iw_shr(
      iw_addc(iw_neg(iw_add(iw_mulc(t27a2, -312), iw_mulc(t20a2, 1567))), 2048),
      12,
    ),
    t27a2,
  )
  let t27_2 = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(t27a2, 1567), iw_mulc(t20a2, -312)), 2048),
      12,
    ),
    t20a2,
  )
  let t21a3 = iw_sub(
    iw_shr(
      iw_addc(iw_neg(iw_add(iw_mulc(t26_2, -312), iw_mulc(t21_2, 1567))), 2048),
      12,
    ),
    t26_2,
  )
  let t26a3 = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(t26_2, 1567), iw_mulc(t21_2, -312)), 2048),
      12,
    ),
    t21_2,
  )
  let t16_2 = iw_clip(iw_add(t16a2, t23a2), vmin, vmax)
  let t17a3 = iw_clip(iw_add(t17_2, t22_2), vmin, vmax)
  let t18_3 = iw_clip(iw_add(t18a3, t21a3), vmin, vmax)
  let t19a3 = iw_clip(iw_add(t19_2x, t20_2), vmin, vmax)
  let t20a3 = iw_clip(iw_sub(t19_2x, t20_2), vmin, vmax)
  let t21_3 = iw_clip(iw_sub(t18a3, t21a3), vmin, vmax)
  let t22a3 = iw_clip(iw_sub(t17_2, t22_2), vmin, vmax)
  let t23_2 = iw_clip(iw_sub(t16a2, t23a2), vmin, vmax)
  let t24_2 = iw_clip(iw_sub(t31a2, t24a2), vmin, vmax)
  let t25a3 = iw_clip(iw_sub(t30_2, t25_2), vmin, vmax)
  let t26_3 = iw_clip(iw_sub(t29a3, t26a3), vmin, vmax)
  let t27a3 = iw_clip(iw_sub(t28_2, t27_2), vmin, vmax)
  let t28a3 = iw_clip(iw_add(t28_2, t27_2), vmin, vmax)
  let t29_3 = iw_clip(iw_add(t29a3, t26a3), vmin, vmax)
  let t30a3 = iw_clip(iw_add(t30_2, t25_2), vmin, vmax)
  let t31_2 = iw_clip(iw_add(t31a2, t24a2), vmin, vmax)
  let t20_3 = iw_shr(iw_addc(iw_mulc(iw_sub(t27a3, t20a3), 181), 128), 8)
  let t27_3 = iw_shr(iw_addc(iw_mulc(iw_add(t27a3, t20a3), 181), 128), 8)
  let t21a4 = iw_shr(iw_addc(iw_mulc(iw_sub(t26_3, t21_3), 181), 128), 8)
  let t26a4 = iw_shr(iw_addc(iw_mulc(iw_add(t26_3, t21_3), 181), 128), 8)
  let t22_3 = iw_shr(iw_addc(iw_mulc(iw_sub(t25a3, t22a3), 181), 128), 8)
  let t25_3 = iw_shr(iw_addc(iw_mulc(iw_add(t25a3, t22a3), 181), 128), 8)
  let t23a4 = iw_shr(iw_addc(iw_mulc(iw_sub(t24_2, t23_2), 181), 128), 8)
  let t24a3 = iw_shr(iw_addc(iw_mulc(iw_add(t24_2, t23_2), 181), 128), 8)
  let t0 = av1v_load4(c, base)
  let t1 = av1v_load4(c, base + 2 * stride)
  let t2 = av1v_load4(c, base + 4 * stride)
  let t3 = av1v_load4(c, base + 6 * stride)
  let t4 = av1v_load4(c, base + 8 * stride)
  let t5 = av1v_load4(c, base + 10 * stride)
  let t6 = av1v_load4(c, base + 12 * stride)
  let t7 = av1v_load4(c, base + 14 * stride)
  let t8 = av1v_load4(c, base + 16 * stride)
  let t9 = av1v_load4(c, base + 18 * stride)
  let t10 = av1v_load4(c, base + 20 * stride)
  let t11 = av1v_load4(c, base + 22 * stride)
  let t12 = av1v_load4(c, base + 24 * stride)
  let t13 = av1v_load4(c, base + 26 * stride)
  let t14 = av1v_load4(c, base + 28 * stride)
  let t15 = av1v_load4(c, base + 30 * stride)
  av1v_store4(c, base, iw_clip(iw_add(t0, t31_2), vmin, vmax))
  av1v_store4(c, base + stride, iw_clip(iw_add(t1, t30a3), vmin, vmax))
  av1v_store4(c, base + 2 * stride, iw_clip(iw_add(t2, t29_3), vmin, vmax))
  av1v_store4(c, base + 3 * stride, iw_clip(iw_add(t3, t28a3), vmin, vmax))
  av1v_store4(c, base + 4 * stride, iw_clip(iw_add(t4, t27_3), vmin, vmax))
  av1v_store4(c, base + 5 * stride, iw_clip(iw_add(t5, t26a4), vmin, vmax))
  av1v_store4(c, base + 6 * stride, iw_clip(iw_add(t6, t25_3), vmin, vmax))
  av1v_store4(c, base + 7 * stride, iw_clip(iw_add(t7, t24a3), vmin, vmax))
  av1v_store4(c, base + 8 * stride, iw_clip(iw_add(t8, t23a4), vmin, vmax))
  av1v_store4(c, base + 9 * stride, iw_clip(iw_add(t9, t22_3), vmin, vmax))
  av1v_store4(c, base + 10 * stride, iw_clip(iw_add(t10, t21a4), vmin, vmax))
  av1v_store4(c, base + 11 * stride, iw_clip(iw_add(t11, t20_3), vmin, vmax))
  av1v_store4(c, base + 12 * stride, iw_clip(iw_add(t12, t19a3), vmin, vmax))
  av1v_store4(c, base + 13 * stride, iw_clip(iw_add(t13, t18_3), vmin, vmax))
  av1v_store4(c, base + 14 * stride, iw_clip(iw_add(t14, t17a3), vmin, vmax))
  av1v_store4(c, base + 15 * stride, iw_clip(iw_add(t15, t16_2), vmin, vmax))
  av1v_store4(c, base + 16 * stride, iw_clip(iw_sub(t15, t16_2), vmin, vmax))
  av1v_store4(c, base + 17 * stride, iw_clip(iw_sub(t14, t17a3), vmin, vmax))
  av1v_store4(c, base + 18 * stride, iw_clip(iw_sub(t13, t18_3), vmin, vmax))
  av1v_store4(c, base + 19 * stride, iw_clip(iw_sub(t12, t19a3), vmin, vmax))
  av1v_store4(c, base + 20 * stride, iw_clip(iw_sub(t11, t20_3), vmin, vmax))
  av1v_store4(c, base + 21 * stride, iw_clip(iw_sub(t10, t21a4), vmin, vmax))
  av1v_store4(c, base + 22 * stride, iw_clip(iw_sub(t9, t22_3), vmin, vmax))
  av1v_store4(c, base + 23 * stride, iw_clip(iw_sub(t8, t23a4), vmin, vmax))
  av1v_store4(c, base + 24 * stride, iw_clip(iw_sub(t7, t24a3), vmin, vmax))
  av1v_store4(c, base + 25 * stride, iw_clip(iw_sub(t6, t25_3), vmin, vmax))
  av1v_store4(c, base + 26 * stride, iw_clip(iw_sub(t5, t26a4), vmin, vmax))
  av1v_store4(c, base + 27 * stride, iw_clip(iw_sub(t4, t27_3), vmin, vmax))
  av1v_store4(c, base + 28 * stride, iw_clip(iw_sub(t3, t28a3), vmin, vmax))
  av1v_store4(c, base + 29 * stride, iw_clip(iw_sub(t2, t29_3), vmin, vmax))
  av1v_store4(c, base + 30 * stride, iw_clip(iw_sub(t1, t30a3), vmin, vmax))
  av1v_store4(c, base + 31 * stride, iw_clip(iw_sub(t0, t31_2), vmin, vmax))
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_dct64_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  av1_inv_dct32_4col_int_v128(c, base, stride << 1, min, max, true)
  let in1_1 = av1v_load4(c, base + 1 * stride)
  let in3_1 = av1v_load4(c, base + 3 * stride)
  let in5_1 = av1v_load4(c, base + 5 * stride)
  let in7_1 = av1v_load4(c, base + 7 * stride)
  let in9_1 = av1v_load4(c, base + 9 * stride)
  let in11_1 = av1v_load4(c, base + 11 * stride)
  let in13_1 = av1v_load4(c, base + 13 * stride)
  let in15_1 = av1v_load4(c, base + 15 * stride)
  let in17_1 = av1v_load4(c, base + 17 * stride)
  let in19_1 = av1v_load4(c, base + 19 * stride)
  let in21_1 = av1v_load4(c, base + 21 * stride)
  let in23_1 = av1v_load4(c, base + 23 * stride)
  let in25_1 = av1v_load4(c, base + 25 * stride)
  let in27_1 = av1v_load4(c, base + 27 * stride)
  let in29_1 = av1v_load4(c, base + 29 * stride)
  let in31_1 = av1v_load4(c, base + 31 * stride)
  let t32a_1 = iw_shr(iw_addc(iw_mulc(in1_1, 101), 2048), 12)
  let t33a_1 = iw_shr(iw_addc(iw_mulc(in31_1, -2824), 2048), 12)
  let t34a_1 = iw_shr(iw_addc(iw_mulc(in17_1, 1660), 2048), 12)
  let t35a_1 = iw_shr(iw_addc(iw_mulc(in15_1, -1474), 2048), 12)
  let t36a_1 = iw_shr(iw_addc(iw_mulc(in9_1, 897), 2048), 12)
  let t37a_1 = iw_shr(iw_addc(iw_mulc(in23_1, -2191), 2048), 12)
  let t38a_1 = iw_shr(iw_addc(iw_mulc(in25_1, 2359), 2048), 12)
  let t39a_1 = iw_shr(iw_addc(iw_mulc(in7_1, -700), 2048), 12)
  let t40a_1 = iw_shr(iw_addc(iw_mulc(in5_1, 501), 2048), 12)
  let t41a_1 = iw_shr(iw_addc(iw_mulc(in27_1, -2520), 2048), 12)
  let t42a_1 = iw_shr(iw_addc(iw_mulc(in21_1, 2019), 2048), 12)
  let t43a_1 = iw_shr(iw_addc(iw_mulc(in11_1, -1092), 2048), 12)
  let t44a_1 = iw_shr(iw_addc(iw_mulc(in13_1, 1285), 2048), 12)
  let t45a_1 = iw_shr(iw_addc(iw_mulc(in19_1, -1842), 2048), 12)
  let t46a_1 = iw_shr(iw_addc(iw_mulc(in29_1, 2675), 2048), 12)
  let t47a_1 = iw_shr(iw_addc(iw_mulc(in3_1, -301), 2048), 12)
  let t48a_1 = iw_shr(iw_addc(iw_mulc(in3_1, 4085), 2048), 12)
  let t49a_1 = iw_shr(iw_addc(iw_mulc(in29_1, 3102), 2048), 12)
  let t50a_1 = iw_shr(iw_addc(iw_mulc(in19_1, 3659), 2048), 12)
  let t51a_1 = iw_shr(iw_addc(iw_mulc(in13_1, 3889), 2048), 12)
  let t52a_1 = iw_shr(iw_addc(iw_mulc(in11_1, 3948), 2048), 12)
  let t53a_1 = iw_shr(iw_addc(iw_mulc(in21_1, 3564), 2048), 12)
  let t54a_1 = iw_shr(iw_addc(iw_mulc(in27_1, 3229), 2048), 12)
  let t55a_1 = iw_shr(iw_addc(iw_mulc(in5_1, 4065), 2048), 12)
  let t56a_1 = iw_shr(iw_addc(iw_mulc(in7_1, 4036), 2048), 12)
  let t57a_1 = iw_shr(iw_addc(iw_mulc(in25_1, 3349), 2048), 12)
  let t58a_1 = iw_shr(iw_addc(iw_mulc(in23_1, 3461), 2048), 12)
  let t59a_1 = iw_shr(iw_addc(iw_mulc(in9_1, 3996), 2048), 12)
  let t60a_1 = iw_shr(iw_addc(iw_mulc(in15_1, 3822), 2048), 12)
  let t61a_1 = iw_shr(iw_addc(iw_mulc(in17_1, 3745), 2048), 12)
  let t62a_1 = iw_shr(iw_addc(iw_mulc(in31_1, 2967), 2048), 12)
  let t63a_1 = iw_shr(iw_addc(iw_mulc(in1_1, 4095), 2048), 12)
  let t32_1 = iw_clip(iw_add(t32a_1, t33a_1), vmin, vmax)
  let t33_1 = iw_clip(iw_sub(t32a_1, t33a_1), vmin, vmax)
  let t34_1 = iw_clip(iw_sub(t35a_1, t34a_1), vmin, vmax)
  let t35_1 = iw_clip(iw_add(t35a_1, t34a_1), vmin, vmax)
  let t36_1 = iw_clip(iw_add(t36a_1, t37a_1), vmin, vmax)
  let t37_1 = iw_clip(iw_sub(t36a_1, t37a_1), vmin, vmax)
  let t38_1 = iw_clip(iw_sub(t39a_1, t38a_1), vmin, vmax)
  let t39_1 = iw_clip(iw_add(t39a_1, t38a_1), vmin, vmax)
  let t40_1 = iw_clip(iw_add(t40a_1, t41a_1), vmin, vmax)
  let t41_1 = iw_clip(iw_sub(t40a_1, t41a_1), vmin, vmax)
  let t42_1 = iw_clip(iw_sub(t43a_1, t42a_1), vmin, vmax)
  let t43_1 = iw_clip(iw_add(t43a_1, t42a_1), vmin, vmax)
  let t44_1 = iw_clip(iw_add(t44a_1, t45a_1), vmin, vmax)
  let t45_1 = iw_clip(iw_sub(t44a_1, t45a_1), vmin, vmax)
  let t46_1 = iw_clip(iw_sub(t47a_1, t46a_1), vmin, vmax)
  let t47_1 = iw_clip(iw_add(t47a_1, t46a_1), vmin, vmax)
  let t48_1 = iw_clip(iw_add(t48a_1, t49a_1), vmin, vmax)
  let t49_1 = iw_clip(iw_sub(t48a_1, t49a_1), vmin, vmax)
  let t50_1 = iw_clip(iw_sub(t51a_1, t50a_1), vmin, vmax)
  let t51_1 = iw_clip(iw_add(t51a_1, t50a_1), vmin, vmax)
  let t52_1 = iw_clip(iw_add(t52a_1, t53a_1), vmin, vmax)
  let t53_1 = iw_clip(iw_sub(t52a_1, t53a_1), vmin, vmax)
  let t54_1 = iw_clip(iw_sub(t55a_1, t54a_1), vmin, vmax)
  let t55_1 = iw_clip(iw_add(t55a_1, t54a_1), vmin, vmax)
  let t56_1 = iw_clip(iw_add(t56a_1, t57a_1), vmin, vmax)
  let t57_1 = iw_clip(iw_sub(t56a_1, t57a_1), vmin, vmax)
  let t58_1 = iw_clip(iw_sub(t59a_1, t58a_1), vmin, vmax)
  let t59_1 = iw_clip(iw_add(t59a_1, t58a_1), vmin, vmax)
  let t60_1 = iw_clip(iw_add(t60a_1, t61a_1), vmin, vmax)
  let t61_1 = iw_clip(iw_sub(t60a_1, t61a_1), vmin, vmax)
  let t62_1 = iw_clip(iw_sub(t63a_1, t62a_1), vmin, vmax)
  let t63_1 = iw_clip(iw_add(t63a_1, t62a_1), vmin, vmax)
  let t33a_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t33_1, 20), iw_mulc(t62_1, 401)), 2048), 12),
    t33_1,
  )
  let t34a_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t34_1, -401), iw_mulc(t61_1, 20)), 2048), 12),
    t61_1,
  )
  let t37a_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t37_1, -1299), iw_mulc(t58_1, 1583)), 1024),
    11,
  )
  let t38a_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t38_1, -1583), iw_mulc(t57_1, -1299)), 1024),
    11,
  )
  let t41a_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t41_1, 484), iw_mulc(t54_1, 1931)), 2048), 12),
    t41_1,
  )
  let t42a_2 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t42_1, -1931), iw_mulc(t53_1, 484)), 2048),
      12,
    ),
    t53_1,
  )
  let t45a_2 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t45_1, -1189), iw_mulc(t50_1, -176)), 2048),
      12,
    ),
    t50_1,
  )
  let t46a_2 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t46_1, 176), iw_mulc(t49_1, -1189)), 2048),
      12,
    ),
    t46_1,
  )
  let t49a_2 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t46_1, -1189), iw_mulc(t49_1, -176)), 2048),
      12,
    ),
    t49_1,
  )
  let t50a_2 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t45_1, -176), iw_mulc(t50_1, 1189)), 2048),
      12,
    ),
    t45_1,
  )
  let t53a_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t42_1, 484), iw_mulc(t53_1, 1931)), 2048), 12),
    t42_1,
  )
  let t54a_2 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t41_1, 1931), iw_mulc(t54_1, -484)), 2048),
      12,
    ),
    t54_1,
  )
  let t57a_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t38_1, -1299), iw_mulc(t57_1, 1583)), 1024),
    11,
  )
  let t58a_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t37_1, 1583), iw_mulc(t58_1, 1299)), 1024),
    11,
  )
  let t61a_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t34_1, 20), iw_mulc(t61_1, 401)), 2048), 12),
    t34_1,
  )
  let t62a_2 = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t33_1, 401), iw_mulc(t62_1, -20)), 2048), 12),
    t62_1,
  )
  let t32a_2 = iw_clip(iw_add(t32_1, t35_1), vmin, vmax)
  let t33_2 = iw_clip(iw_add(t33a_2, t34a_2), vmin, vmax)
  let t34_2 = iw_clip(iw_sub(t33a_2, t34a_2), vmin, vmax)
  let t35a_2 = iw_clip(iw_sub(t32_1, t35_1), vmin, vmax)
  let t36a_2 = iw_clip(iw_sub(t39_1, t36_1), vmin, vmax)
  let t37_2 = iw_clip(iw_sub(t38a_2, t37a_2), vmin, vmax)
  let t38_2 = iw_clip(iw_add(t38a_2, t37a_2), vmin, vmax)
  let t39a_2 = iw_clip(iw_add(t39_1, t36_1), vmin, vmax)
  let t40a_2 = iw_clip(iw_add(t40_1, t43_1), vmin, vmax)
  let t41_2 = iw_clip(iw_add(t41a_2, t42a_2), vmin, vmax)
  let t42_2 = iw_clip(iw_sub(t41a_2, t42a_2), vmin, vmax)
  let t43a_2 = iw_clip(iw_sub(t40_1, t43_1), vmin, vmax)
  let t44a_2 = iw_clip(iw_sub(t47_1, t44_1), vmin, vmax)
  let t45_2 = iw_clip(iw_sub(t46a_2, t45a_2), vmin, vmax)
  let t46_2 = iw_clip(iw_add(t46a_2, t45a_2), vmin, vmax)
  let t47a_2 = iw_clip(iw_add(t47_1, t44_1), vmin, vmax)
  let t48a_2 = iw_clip(iw_add(t48_1, t51_1), vmin, vmax)
  let t49_2 = iw_clip(iw_add(t49a_2, t50a_2), vmin, vmax)
  let t50_2 = iw_clip(iw_sub(t49a_2, t50a_2), vmin, vmax)
  let t51a_2 = iw_clip(iw_sub(t48_1, t51_1), vmin, vmax)
  let t52a_2 = iw_clip(iw_sub(t55_1, t52_1), vmin, vmax)
  let t53_2 = iw_clip(iw_sub(t54a_2, t53a_2), vmin, vmax)
  let t54_2 = iw_clip(iw_add(t54a_2, t53a_2), vmin, vmax)
  let t55a_2 = iw_clip(iw_add(t55_1, t52_1), vmin, vmax)
  let t56a_2 = iw_clip(iw_add(t56_1, t59_1), vmin, vmax)
  let t57_2 = iw_clip(iw_add(t57a_2, t58a_2), vmin, vmax)
  let t58_2 = iw_clip(iw_sub(t57a_2, t58a_2), vmin, vmax)
  let t59a_2 = iw_clip(iw_sub(t56_1, t59_1), vmin, vmax)
  let t60a_2 = iw_clip(iw_sub(t63_1, t60_1), vmin, vmax)
  let t61_2 = iw_clip(iw_sub(t62a_2, t61a_2), vmin, vmax)
  let t62_2 = iw_clip(iw_add(t62a_2, t61a_2), vmin, vmax)
  let t63a_2 = iw_clip(iw_add(t63_1, t60_1), vmin, vmax)
  let t34a_3 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t34_2, 79), iw_mulc(t61_2, 799)), 2048), 12),
    t34_2,
  )
  let t35_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t35a_2, 79), iw_mulc(t60a_2, 799)), 2048), 12),
    t35a_2,
  )
  let t36_2 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t36a_2, -799), iw_mulc(t59a_2, 79)), 2048),
      12,
    ),
    t59a_2,
  )
  let t37a_3 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t37_2, -799), iw_mulc(t58_2, 79)), 2048), 12),
    t58_2,
  )
  let t42a_3 = iw_shr(
    iw_addc(iw_add(iw_mulc(t42_2, -1138), iw_mulc(t53_2, 1703)), 1024),
    11,
  )
  let t43_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t43a_2, -1138), iw_mulc(t52a_2, 1703)), 1024),
    11,
  )
  let t44_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t44a_2, -1703), iw_mulc(t51a_2, -1138)), 1024),
    11,
  )
  let t45a_3 = iw_shr(
    iw_addc(iw_add(iw_mulc(t45_2, -1703), iw_mulc(t50_2, -1138)), 1024),
    11,
  )
  let t50a_3 = iw_shr(
    iw_addc(iw_add(iw_mulc(t45_2, -1138), iw_mulc(t50_2, 1703)), 1024),
    11,
  )
  let t51_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t44a_2, -1138), iw_mulc(t51a_2, 1703)), 1024),
    11,
  )
  let t52_2 = iw_shr(
    iw_addc(iw_add(iw_mulc(t43a_2, 1703), iw_mulc(t52a_2, 1138)), 1024),
    11,
  )
  let t53a_3 = iw_shr(
    iw_addc(iw_add(iw_mulc(t42_2, 1703), iw_mulc(t53_2, 1138)), 1024),
    11,
  )
  let t58a_3 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t37_2, 79), iw_mulc(t58_2, 799)), 2048), 12),
    t37_2,
  )
  let t59_2 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t36a_2, 79), iw_mulc(t59a_2, 799)), 2048), 12),
    t36a_2,
  )
  let t60_2 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t35a_2, 799), iw_mulc(t60a_2, -79)), 2048),
      12,
    ),
    t60a_2,
  )
  let t61a_3 = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t34_2, 799), iw_mulc(t61_2, -79)), 2048), 12),
    t61_2,
  )
  let t32_2 = iw_clip(iw_add(t32a_2, t39a_2), vmin, vmax)
  let t33a_3 = iw_clip(iw_add(t33_2, t38_2), vmin, vmax)
  let t34_3 = iw_clip(iw_add(t34a_3, t37a_3), vmin, vmax)
  let t35a_3 = iw_clip(iw_add(t35_2, t36_2), vmin, vmax)
  let t36a_3 = iw_clip(iw_sub(t35_2, t36_2), vmin, vmax)
  let t37_3 = iw_clip(iw_sub(t34a_3, t37a_3), vmin, vmax)
  let t38a_3 = iw_clip(iw_sub(t33_2, t38_2), vmin, vmax)
  let t39_2 = iw_clip(iw_sub(t32a_2, t39a_2), vmin, vmax)
  let t40_2 = iw_clip(iw_sub(t47a_2, t40a_2), vmin, vmax)
  let t41a_3 = iw_clip(iw_sub(t46_2, t41_2), vmin, vmax)
  let t42_3 = iw_clip(iw_sub(t45a_3, t42a_3), vmin, vmax)
  let t43a_3 = iw_clip(iw_sub(t44_2, t43_2), vmin, vmax)
  let t44a_3 = iw_clip(iw_add(t44_2, t43_2), vmin, vmax)
  let t45_3 = iw_clip(iw_add(t45a_3, t42a_3), vmin, vmax)
  let t46a_3 = iw_clip(iw_add(t46_2, t41_2), vmin, vmax)
  let t47_2 = iw_clip(iw_add(t47a_2, t40a_2), vmin, vmax)
  let t48_2 = iw_clip(iw_add(t48a_2, t55a_2), vmin, vmax)
  let t49a_3 = iw_clip(iw_add(t49_2, t54_2), vmin, vmax)
  let t50_3 = iw_clip(iw_add(t50a_3, t53a_3), vmin, vmax)
  let t51a_3 = iw_clip(iw_add(t51_2, t52_2), vmin, vmax)
  let t52a_3 = iw_clip(iw_sub(t51_2, t52_2), vmin, vmax)
  let t53_3 = iw_clip(iw_sub(t50a_3, t53a_3), vmin, vmax)
  let t54a_3 = iw_clip(iw_sub(t49_2, t54_2), vmin, vmax)
  let t55_2 = iw_clip(iw_sub(t48a_2, t55a_2), vmin, vmax)
  let t56_2 = iw_clip(iw_sub(t63a_2, t56a_2), vmin, vmax)
  let t57a_3 = iw_clip(iw_sub(t62_2, t57_2), vmin, vmax)
  let t58_3 = iw_clip(iw_sub(t61a_3, t58a_3), vmin, vmax)
  let t59a_3 = iw_clip(iw_sub(t60_2, t59_2), vmin, vmax)
  let t60a_3 = iw_clip(iw_add(t60_2, t59_2), vmin, vmax)
  let t61_3 = iw_clip(iw_add(t61a_3, t58a_3), vmin, vmax)
  let t62a_3 = iw_clip(iw_add(t62_2, t57_2), vmin, vmax)
  let t63_2 = iw_clip(iw_add(t63a_2, t56a_2), vmin, vmax)
  let t36_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t36a_3, 312), iw_mulc(t59a_3, 1567)), 2048),
      12,
    ),
    t36a_3,
  )
  let t37a_4 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t37_3, 312), iw_mulc(t58_3, 1567)), 2048), 12),
    t37_3,
  )
  let t38_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t38a_3, 312), iw_mulc(t57a_3, 1567)), 2048),
      12,
    ),
    t38a_3,
  )
  let t39a_3 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t39_2, 312), iw_mulc(t56_2, 1567)), 2048), 12),
    t39_2,
  )
  let t40a_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t40_2, -1567), iw_mulc(t55_2, 312)), 2048),
      12,
    ),
    t55_2,
  )
  let t41_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t41a_3, -1567), iw_mulc(t54a_3, 312)), 2048),
      12,
    ),
    t54a_3,
  )
  let t42a_4 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t42_3, -1567), iw_mulc(t53_3, 312)), 2048),
      12,
    ),
    t53_3,
  )
  let t43_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t43a_3, -1567), iw_mulc(t52a_3, 312)), 2048),
      12,
    ),
    t52a_3,
  )
  let t52_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t43a_3, 312), iw_mulc(t52a_3, 1567)), 2048),
      12,
    ),
    t43a_3,
  )
  let t53a_4 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t42_3, 312), iw_mulc(t53_3, 1567)), 2048), 12),
    t42_3,
  )
  let t54_3 = iw_sub(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t41a_3, 312), iw_mulc(t54a_3, 1567)), 2048),
      12,
    ),
    t41a_3,
  )
  let t55a_3 = iw_sub(
    iw_shr(iw_addc(iw_add(iw_mulc(t40_2, 312), iw_mulc(t55_2, 1567)), 2048), 12),
    t40_2,
  )
  let t56a_3 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t39_2, 1567), iw_mulc(t56_2, -312)), 2048),
      12,
    ),
    t56_2,
  )
  let t57_3 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t38a_3, 1567), iw_mulc(t57a_3, -312)), 2048),
      12,
    ),
    t57a_3,
  )
  let t58a_4 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t37_3, 1567), iw_mulc(t58_3, -312)), 2048),
      12,
    ),
    t58_3,
  )
  let t59_3 = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(t36a_3, 1567), iw_mulc(t59a_3, -312)), 2048),
      12,
    ),
    t59a_3,
  )
  let t32a_3 = iw_clip(iw_add(t32_2, t47_2), vmin, vmax)
  let t33_3 = iw_clip(iw_add(t33a_3, t46a_3), vmin, vmax)
  let t34a_4 = iw_clip(iw_add(t34_3, t45_3), vmin, vmax)
  let t35_3 = iw_clip(iw_add(t35a_3, t44a_3), vmin, vmax)
  let t36a_4 = iw_clip(iw_add(t36_3, t43_3), vmin, vmax)
  let t37_4 = iw_clip(iw_add(t37a_4, t42a_4), vmin, vmax)
  let t38a_4 = iw_clip(iw_add(t38_3, t41_3), vmin, vmax)
  let t39_3 = iw_clip(iw_add(t39a_3, t40a_3), vmin, vmax)
  let t40_3 = iw_clip(iw_sub(t39a_3, t40a_3), vmin, vmax)
  let t41a_4 = iw_clip(iw_sub(t38_3, t41_3), vmin, vmax)
  let t42_4 = iw_clip(iw_sub(t37a_4, t42a_4), vmin, vmax)
  let t43a_4 = iw_clip(iw_sub(t36_3, t43_3), vmin, vmax)
  let t44_3 = iw_clip(iw_sub(t35a_3, t44a_3), vmin, vmax)
  let t45a_4 = iw_clip(iw_sub(t34_3, t45_3), vmin, vmax)
  let t46_3 = iw_clip(iw_sub(t33a_3, t46a_3), vmin, vmax)
  let t47a_3 = iw_clip(iw_sub(t32_2, t47_2), vmin, vmax)
  let t48a_3 = iw_clip(iw_sub(t63_2, t48_2), vmin, vmax)
  let t49_3 = iw_clip(iw_sub(t62a_3, t49a_3), vmin, vmax)
  let t50a_4 = iw_clip(iw_sub(t61_3, t50_3), vmin, vmax)
  let t51_3 = iw_clip(iw_sub(t60a_3, t51a_3), vmin, vmax)
  let t52a_4 = iw_clip(iw_sub(t59_3, t52_3), vmin, vmax)
  let t53_4 = iw_clip(iw_sub(t58a_4, t53a_4), vmin, vmax)
  let t54a_4 = iw_clip(iw_sub(t57_3, t54_3), vmin, vmax)
  let t55_3 = iw_clip(iw_sub(t56a_3, t55a_3), vmin, vmax)
  let t56_3 = iw_clip(iw_add(t56a_3, t55a_3), vmin, vmax)
  let t57a_4 = iw_clip(iw_add(t57_3, t54_3), vmin, vmax)
  let t58_4 = iw_clip(iw_add(t58a_4, t53a_4), vmin, vmax)
  let t59a_4 = iw_clip(iw_add(t59_3, t52_3), vmin, vmax)
  let t60_3 = iw_clip(iw_add(t60a_3, t51a_3), vmin, vmax)
  let t61a_4 = iw_clip(iw_add(t61_3, t50_3), vmin, vmax)
  let t62_3 = iw_clip(iw_add(t62a_3, t49a_3), vmin, vmax)
  let t63a_3 = iw_clip(iw_add(t63_2, t48_2), vmin, vmax)
  let t40a_4 = iw_shr(iw_addc(iw_mulc(iw_sub(t55_3, t40_3), 181), 128), 8)
  let t41_4 = iw_shr(iw_addc(iw_mulc(iw_sub(t54a_4, t41a_4), 181), 128), 8)
  let t42a_5 = iw_shr(iw_addc(iw_mulc(iw_sub(t53_4, t42_4), 181), 128), 8)
  let t43_4 = iw_shr(iw_addc(iw_mulc(iw_sub(t52a_4, t43a_4), 181), 128), 8)
  let t44a_4 = iw_shr(iw_addc(iw_mulc(iw_sub(t51_3, t44_3), 181), 128), 8)
  let t45_4 = iw_shr(iw_addc(iw_mulc(iw_sub(t50a_4, t45a_4), 181), 128), 8)
  let t46a_4 = iw_shr(iw_addc(iw_mulc(iw_sub(t49_3, t46_3), 181), 128), 8)
  let t47_3 = iw_shr(iw_addc(iw_mulc(iw_sub(t48a_3, t47a_3), 181), 128), 8)
  let t48_3 = iw_shr(iw_addc(iw_mulc(iw_add(t47a_3, t48a_3), 181), 128), 8)
  let t49a_4 = iw_shr(iw_addc(iw_mulc(iw_add(t46_3, t49_3), 181), 128), 8)
  let t50_4 = iw_shr(iw_addc(iw_mulc(iw_add(t45a_4, t50a_4), 181), 128), 8)
  let t51a_4 = iw_shr(iw_addc(iw_mulc(iw_add(t44_3, t51_3), 181), 128), 8)
  let t52_4 = iw_shr(iw_addc(iw_mulc(iw_add(t43a_4, t52a_4), 181), 128), 8)
  let t53a_5 = iw_shr(iw_addc(iw_mulc(iw_add(t42_4, t53_4), 181), 128), 8)
  let t54_4 = iw_shr(iw_addc(iw_mulc(iw_add(t41a_4, t54a_4), 181), 128), 8)
  let t55a_4 = iw_shr(iw_addc(iw_mulc(iw_add(t40_3, t55_3), 181), 128), 8)
  let t0_1 = av1v_load4(c, base + 0 * stride)
  let t1_1 = av1v_load4(c, base + 2 * stride)
  let t2_1 = av1v_load4(c, base + 4 * stride)
  let t3_1 = av1v_load4(c, base + 6 * stride)
  let t4_1 = av1v_load4(c, base + 8 * stride)
  let t5_1 = av1v_load4(c, base + 10 * stride)
  let t6_1 = av1v_load4(c, base + 12 * stride)
  let t7_1 = av1v_load4(c, base + 14 * stride)
  let t8_1 = av1v_load4(c, base + 16 * stride)
  let t9_1 = av1v_load4(c, base + 18 * stride)
  let t10_1 = av1v_load4(c, base + 20 * stride)
  let t11_1 = av1v_load4(c, base + 22 * stride)
  let t12_1 = av1v_load4(c, base + 24 * stride)
  let t13_1 = av1v_load4(c, base + 26 * stride)
  let t14_1 = av1v_load4(c, base + 28 * stride)
  let t15_1 = av1v_load4(c, base + 30 * stride)
  let t16_1 = av1v_load4(c, base + 32 * stride)
  let t17_1 = av1v_load4(c, base + 34 * stride)
  let t18_1 = av1v_load4(c, base + 36 * stride)
  let t19_1 = av1v_load4(c, base + 38 * stride)
  let t20_1 = av1v_load4(c, base + 40 * stride)
  let t21_1 = av1v_load4(c, base + 42 * stride)
  let t22_1 = av1v_load4(c, base + 44 * stride)
  let t23_1 = av1v_load4(c, base + 46 * stride)
  let t24_1 = av1v_load4(c, base + 48 * stride)
  let t25_1 = av1v_load4(c, base + 50 * stride)
  let t26_1 = av1v_load4(c, base + 52 * stride)
  let t27_1 = av1v_load4(c, base + 54 * stride)
  let t28_1 = av1v_load4(c, base + 56 * stride)
  let t29_1 = av1v_load4(c, base + 58 * stride)
  let t30_1 = av1v_load4(c, base + 60 * stride)
  let t31_1 = av1v_load4(c, base + 62 * stride)
  av1v_store4(c, base + 0 * stride, iw_clip(iw_add(t0_1, t63a_3), vmin, vmax))
  av1v_store4(c, base + 1 * stride, iw_clip(iw_add(t1_1, t62_3), vmin, vmax))
  av1v_store4(c, base + 2 * stride, iw_clip(iw_add(t2_1, t61a_4), vmin, vmax))
  av1v_store4(c, base + 3 * stride, iw_clip(iw_add(t3_1, t60_3), vmin, vmax))
  av1v_store4(c, base + 4 * stride, iw_clip(iw_add(t4_1, t59a_4), vmin, vmax))
  av1v_store4(c, base + 5 * stride, iw_clip(iw_add(t5_1, t58_4), vmin, vmax))
  av1v_store4(c, base + 6 * stride, iw_clip(iw_add(t6_1, t57a_4), vmin, vmax))
  av1v_store4(c, base + 7 * stride, iw_clip(iw_add(t7_1, t56_3), vmin, vmax))
  av1v_store4(c, base + 8 * stride, iw_clip(iw_add(t8_1, t55a_4), vmin, vmax))
  av1v_store4(c, base + 9 * stride, iw_clip(iw_add(t9_1, t54_4), vmin, vmax))
  av1v_store4(c, base + 10 * stride, iw_clip(iw_add(t10_1, t53a_5), vmin, vmax))
  av1v_store4(c, base + 11 * stride, iw_clip(iw_add(t11_1, t52_4), vmin, vmax))
  av1v_store4(c, base + 12 * stride, iw_clip(iw_add(t12_1, t51a_4), vmin, vmax))
  av1v_store4(c, base + 13 * stride, iw_clip(iw_add(t13_1, t50_4), vmin, vmax))
  av1v_store4(c, base + 14 * stride, iw_clip(iw_add(t14_1, t49a_4), vmin, vmax))
  av1v_store4(c, base + 15 * stride, iw_clip(iw_add(t15_1, t48_3), vmin, vmax))
  av1v_store4(c, base + 16 * stride, iw_clip(iw_add(t16_1, t47_3), vmin, vmax))
  av1v_store4(c, base + 17 * stride, iw_clip(iw_add(t17_1, t46a_4), vmin, vmax))
  av1v_store4(c, base + 18 * stride, iw_clip(iw_add(t18_1, t45_4), vmin, vmax))
  av1v_store4(c, base + 19 * stride, iw_clip(iw_add(t19_1, t44a_4), vmin, vmax))
  av1v_store4(c, base + 20 * stride, iw_clip(iw_add(t20_1, t43_4), vmin, vmax))
  av1v_store4(c, base + 21 * stride, iw_clip(iw_add(t21_1, t42a_5), vmin, vmax))
  av1v_store4(c, base + 22 * stride, iw_clip(iw_add(t22_1, t41_4), vmin, vmax))
  av1v_store4(c, base + 23 * stride, iw_clip(iw_add(t23_1, t40a_4), vmin, vmax))
  av1v_store4(c, base + 24 * stride, iw_clip(iw_add(t24_1, t39_3), vmin, vmax))
  av1v_store4(c, base + 25 * stride, iw_clip(iw_add(t25_1, t38a_4), vmin, vmax))
  av1v_store4(c, base + 26 * stride, iw_clip(iw_add(t26_1, t37_4), vmin, vmax))
  av1v_store4(c, base + 27 * stride, iw_clip(iw_add(t27_1, t36a_4), vmin, vmax))
  av1v_store4(c, base + 28 * stride, iw_clip(iw_add(t28_1, t35_3), vmin, vmax))
  av1v_store4(c, base + 29 * stride, iw_clip(iw_add(t29_1, t34a_4), vmin, vmax))
  av1v_store4(c, base + 30 * stride, iw_clip(iw_add(t30_1, t33_3), vmin, vmax))
  av1v_store4(c, base + 31 * stride, iw_clip(iw_add(t31_1, t32a_3), vmin, vmax))
  av1v_store4(c, base + 32 * stride, iw_clip(iw_sub(t31_1, t32a_3), vmin, vmax))
  av1v_store4(c, base + 33 * stride, iw_clip(iw_sub(t30_1, t33_3), vmin, vmax))
  av1v_store4(c, base + 34 * stride, iw_clip(iw_sub(t29_1, t34a_4), vmin, vmax))
  av1v_store4(c, base + 35 * stride, iw_clip(iw_sub(t28_1, t35_3), vmin, vmax))
  av1v_store4(c, base + 36 * stride, iw_clip(iw_sub(t27_1, t36a_4), vmin, vmax))
  av1v_store4(c, base + 37 * stride, iw_clip(iw_sub(t26_1, t37_4), vmin, vmax))
  av1v_store4(c, base + 38 * stride, iw_clip(iw_sub(t25_1, t38a_4), vmin, vmax))
  av1v_store4(c, base + 39 * stride, iw_clip(iw_sub(t24_1, t39_3), vmin, vmax))
  av1v_store4(c, base + 40 * stride, iw_clip(iw_sub(t23_1, t40a_4), vmin, vmax))
  av1v_store4(c, base + 41 * stride, iw_clip(iw_sub(t22_1, t41_4), vmin, vmax))
  av1v_store4(c, base + 42 * stride, iw_clip(iw_sub(t21_1, t42a_5), vmin, vmax))
  av1v_store4(c, base + 43 * stride, iw_clip(iw_sub(t20_1, t43_4), vmin, vmax))
  av1v_store4(c, base + 44 * stride, iw_clip(iw_sub(t19_1, t44a_4), vmin, vmax))
  av1v_store4(c, base + 45 * stride, iw_clip(iw_sub(t18_1, t45_4), vmin, vmax))
  av1v_store4(c, base + 46 * stride, iw_clip(iw_sub(t17_1, t46a_4), vmin, vmax))
  av1v_store4(c, base + 47 * stride, iw_clip(iw_sub(t16_1, t47_3), vmin, vmax))
  av1v_store4(c, base + 48 * stride, iw_clip(iw_sub(t15_1, t48_3), vmin, vmax))
  av1v_store4(c, base + 49 * stride, iw_clip(iw_sub(t14_1, t49a_4), vmin, vmax))
  av1v_store4(c, base + 50 * stride, iw_clip(iw_sub(t13_1, t50_4), vmin, vmax))
  av1v_store4(c, base + 51 * stride, iw_clip(iw_sub(t12_1, t51a_4), vmin, vmax))
  av1v_store4(c, base + 52 * stride, iw_clip(iw_sub(t11_1, t52_4), vmin, vmax))
  av1v_store4(c, base + 53 * stride, iw_clip(iw_sub(t10_1, t53a_5), vmin, vmax))
  av1v_store4(c, base + 54 * stride, iw_clip(iw_sub(t9_1, t54_4), vmin, vmax))
  av1v_store4(c, base + 55 * stride, iw_clip(iw_sub(t8_1, t55a_4), vmin, vmax))
  av1v_store4(c, base + 56 * stride, iw_clip(iw_sub(t7_1, t56_3), vmin, vmax))
  av1v_store4(c, base + 57 * stride, iw_clip(iw_sub(t6_1, t57a_4), vmin, vmax))
  av1v_store4(c, base + 58 * stride, iw_clip(iw_sub(t5_1, t58_4), vmin, vmax))
  av1v_store4(c, base + 59 * stride, iw_clip(iw_sub(t4_1, t59a_4), vmin, vmax))
  av1v_store4(c, base + 60 * stride, iw_clip(iw_sub(t3_1, t60_3), vmin, vmax))
  av1v_store4(c, base + 61 * stride, iw_clip(iw_sub(t2_1, t61a_4), vmin, vmax))
  av1v_store4(c, base + 62 * stride, iw_clip(iw_sub(t1_1, t62_3), vmin, vmax))
  av1v_store4(c, base + 63 * stride, iw_clip(iw_sub(t0_1, t63a_3), vmin, vmax))
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_adst8_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  flip : Bool,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  let in0 = av1v_load4(c, base)
  let in1 = av1v_load4(c, base + stride)
  let in2 = av1v_load4(c, base + 2 * stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let in4 = av1v_load4(c, base + 4 * stride)
  let in5 = av1v_load4(c, base + 5 * stride)
  let in6 = av1v_load4(c, base + 6 * stride)
  let in7 = av1v_load4(c, base + 7 * stride)
  let t0a = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(in7, -20), iw_mulc(in0, 401)), 2048), 12),
    in7,
  )
  let t1a = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(in7, 401), iw_mulc(in0, -20)), 2048), 12),
    in0,
  )
  let t2a = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(in5, -484), iw_mulc(in2, 1931)), 2048), 12),
    in5,
  )
  let t3a = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(in5, 1931), iw_mulc(in2, -484)), 2048), 12),
    in2,
  )
  let mut t4a = iw_shr(
    iw_addc(iw_add(iw_mulc(in3, 1299), iw_mulc(in4, 1583)), 1024),
    11,
  )
  let mut t5a = iw_shr(
    iw_addc(iw_sub(iw_mulc(in3, 1583), iw_mulc(in4, 1299)), 1024),
    11,
  )
  let mut t6a = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(in1, 1189), iw_mulc(in6, -176)), 2048), 12),
    in6,
  )
  let mut t7a = iw_add(
    iw_shr(iw_addc(iw_sub(iw_mulc(in1, -176), iw_mulc(in6, 1189)), 2048), 12),
    in1,
  )
  let t0 = iw_clip(iw_add(t0a, t4a), vmin, vmax)
  let t1 = iw_clip(iw_add(t1a, t5a), vmin, vmax)
  let mut t2 = iw_clip(iw_add(t2a, t6a), vmin, vmax)
  let mut t3 = iw_clip(iw_add(t3a, t7a), vmin, vmax)
  let t4 = iw_clip(iw_sub(t0a, t4a), vmin, vmax)
  let t5 = iw_clip(iw_sub(t1a, t5a), vmin, vmax)
  let mut t6 = iw_clip(iw_sub(t2a, t6a), vmin, vmax)
  let mut t7 = iw_clip(iw_sub(t3a, t7a), vmin, vmax)
  t4a = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t4, -312), iw_mulc(t5, 1567)), 2048), 12),
    t4,
  )
  t5a = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(t4, 1567), iw_mulc(t5, -312)), 2048), 12),
    t5,
  )
  t6a = iw_add(
    iw_shr(iw_addc(iw_sub(iw_mulc(t7, -312), iw_mulc(t6, 1567)), 2048), 12),
    t7,
  )
  t7a = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t7, 1567), iw_mulc(t6, -312)), 2048), 12),
    t6,
  )
  let o0 = iw_clip(iw_add(t0, t2), vmin, vmax)
  let o7 = iw_neg(iw_clip(iw_add(t1, t3), vmin, vmax))
  t2 = iw_clip(iw_sub(t0, t2), vmin, vmax)
  t3 = iw_clip(iw_sub(t1, t3), vmin, vmax)
  let o1 = iw_neg(iw_clip(iw_add(t4a, t6a), vmin, vmax))
  let o6 = iw_clip(iw_add(t5a, t7a), vmin, vmax)
  t6 = iw_clip(iw_sub(t4a, t6a), vmin, vmax)
  t7 = iw_clip(iw_sub(t5a, t7a), vmin, vmax)
  let o3 = iw_neg(iw_shr(iw_addc(iw_mulc(iw_add(t2, t3), 181), 128), 8))
  let o4 = iw_shr(iw_addc(iw_mulc(iw_sub(t2, t3), 181), 128), 8)
  let o2 = iw_shr(iw_addc(iw_mulc(iw_add(t6, t7), 181), 128), 8)
  let o5 = iw_neg(iw_shr(iw_addc(iw_mulc(iw_sub(t6, t7), 181), 128), 8))
  if flip {
    av1v_store4(c, base + 7 * stride, o0)
    av1v_store4(c, base + 6 * stride, o1)
    av1v_store4(c, base + 5 * stride, o2)
    av1v_store4(c, base + 4 * stride, o3)
    av1v_store4(c, base + 3 * stride, o4)
    av1v_store4(c, base + 2 * stride, o5)
    av1v_store4(c, base + stride, o6)
    av1v_store4(c, base, o7)
  } else {
    av1v_store4(c, base, o0)
    av1v_store4(c, base + stride, o1)
    av1v_store4(c, base + 2 * stride, o2)
    av1v_store4(c, base + 3 * stride, o3)
    av1v_store4(c, base + 4 * stride, o4)
    av1v_store4(c, base + 5 * stride, o5)
    av1v_store4(c, base + 6 * stride, o6)
    av1v_store4(c, base + 7 * stride, o7)
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_adst16_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  flip : Bool,
) -> Unit {
  let vmin = iw_splat(min)
  let vmax = iw_splat(max)
  let inp = FixedArray::make(16, iw_splat(0))
  for i in 0..<16 {
    inp[i] = av1v_load4(c, base + i * stride)
  }
  let t = FixedArray::make(16, iw_splat(0))
  t[0] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[15], -5), iw_mulc(inp[0], 201)), 2048),
      12,
    ),
    inp[15],
  )
  t[1] = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[15], 201), iw_mulc(inp[0], -5)), 2048),
      12,
    ),
    inp[0],
  )
  t[2] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[13], -123), iw_mulc(inp[2], 995)), 2048),
      12,
    ),
    inp[13],
  )
  t[3] = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[13], 995), iw_mulc(inp[2], -123)), 2048),
      12,
    ),
    inp[2],
  )
  t[4] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[11], -393), iw_mulc(inp[4], 1751)), 2048),
      12,
    ),
    inp[11],
  )
  t[5] = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[11], 1751), iw_mulc(inp[4], -393)), 2048),
      12,
    ),
    inp[4],
  )
  t[6] = iw_shr(
    iw_addc(iw_add(iw_mulc(inp[9], 1645), iw_mulc(inp[6], 1220)), 1024),
    11,
  )
  t[7] = iw_shr(
    iw_addc(iw_sub(iw_mulc(inp[9], 1220), iw_mulc(inp[6], 1645)), 1024),
    11,
  )
  t[8] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[7], 2751), iw_mulc(inp[8], -1061)), 2048),
      12,
    ),
    inp[8],
  )
  t[9] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[7], -1061), iw_mulc(inp[8], 2751)), 2048),
      12,
    ),
    inp[7],
  )
  t[10] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[5], 2106), iw_mulc(inp[10], -583)), 2048),
      12,
    ),
    inp[10],
  )
  t[11] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[5], -583), iw_mulc(inp[10], 2106)), 2048),
      12,
    ),
    inp[5],
  )
  t[12] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[3], 1380), iw_mulc(inp[12], -239)), 2048),
      12,
    ),
    inp[12],
  )
  t[13] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[3], -239), iw_mulc(inp[12], 1380)), 2048),
      12,
    ),
    inp[3],
  )
  t[14] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(inp[1], 601), iw_mulc(inp[14], -44)), 2048),
      12,
    ),
    inp[14],
  )
  t[15] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(inp[1], -44), iw_mulc(inp[14], 601)), 2048),
      12,
    ),
    inp[1],
  )
  let ta = FixedArray::make(16, iw_splat(0))
  ta[0] = iw_clip(iw_add(t[0], t[8]), vmin, vmax)
  ta[1] = iw_clip(iw_add(t[1], t[9]), vmin, vmax)
  ta[2] = iw_clip(iw_add(t[2], t[10]), vmin, vmax)
  ta[3] = iw_clip(iw_add(t[3], t[11]), vmin, vmax)
  ta[4] = iw_clip(iw_add(t[4], t[12]), vmin, vmax)
  ta[5] = iw_clip(iw_add(t[5], t[13]), vmin, vmax)
  ta[6] = iw_clip(iw_add(t[6], t[14]), vmin, vmax)
  ta[7] = iw_clip(iw_add(t[7], t[15]), vmin, vmax)
  ta[8] = iw_clip(iw_sub(t[0], t[8]), vmin, vmax)
  ta[9] = iw_clip(iw_sub(t[1], t[9]), vmin, vmax)
  ta[10] = iw_clip(iw_sub(t[2], t[10]), vmin, vmax)
  ta[11] = iw_clip(iw_sub(t[3], t[11]), vmin, vmax)
  ta[12] = iw_clip(iw_sub(t[4], t[12]), vmin, vmax)
  ta[13] = iw_clip(iw_sub(t[5], t[13]), vmin, vmax)
  ta[14] = iw_clip(iw_sub(t[6], t[14]), vmin, vmax)
  ta[15] = iw_clip(iw_sub(t[7], t[15]), vmin, vmax)
  t[8] = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(ta[8], -79), iw_mulc(ta[9], 799)), 2048), 12),
    ta[8],
  )
  t[9] = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(ta[8], 799), iw_mulc(ta[9], -79)), 2048), 12),
    ta[9],
  )
  t[10] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(ta[10], 2276), iw_mulc(ta[11], -690)), 2048),
      12,
    ),
    ta[11],
  )
  t[11] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(ta[10], -690), iw_mulc(ta[11], 2276)), 2048),
      12,
    ),
    ta[10],
  )
  t[12] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(ta[13], -79), iw_mulc(ta[12], 799)), 2048),
      12,
    ),
    ta[13],
  )
  t[13] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(ta[13], 799), iw_mulc(ta[12], -79)), 2048),
      12,
    ),
    ta[12],
  )
  t[14] = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(ta[15], 2276), iw_mulc(ta[14], -690)), 2048),
      12,
    ),
    ta[14],
  )
  t[15] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(ta[15], -690), iw_mulc(ta[14], 2276)), 2048),
      12,
    ),
    ta[15],
  )
  t[0] = iw_clip(iw_add(ta[0], ta[4]), vmin, vmax)
  t[1] = iw_clip(iw_add(ta[1], ta[5]), vmin, vmax)
  t[2] = iw_clip(iw_add(ta[2], ta[6]), vmin, vmax)
  t[3] = iw_clip(iw_add(ta[3], ta[7]), vmin, vmax)
  t[4] = iw_clip(iw_sub(ta[0], ta[4]), vmin, vmax)
  t[5] = iw_clip(iw_sub(ta[1], ta[5]), vmin, vmax)
  t[6] = iw_clip(iw_sub(ta[2], ta[6]), vmin, vmax)
  t[7] = iw_clip(iw_sub(ta[3], ta[7]), vmin, vmax)
  ta[8] = iw_clip(iw_add(t[8], t[12]), vmin, vmax)
  ta[9] = iw_clip(iw_add(t[9], t[13]), vmin, vmax)
  ta[10] = iw_clip(iw_add(t[10], t[14]), vmin, vmax)
  ta[11] = iw_clip(iw_add(t[11], t[15]), vmin, vmax)
  ta[12] = iw_clip(iw_sub(t[8], t[12]), vmin, vmax)
  ta[13] = iw_clip(iw_sub(t[9], t[13]), vmin, vmax)
  ta[14] = iw_clip(iw_sub(t[10], t[14]), vmin, vmax)
  ta[15] = iw_clip(iw_sub(t[11], t[15]), vmin, vmax)
  let t4r = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t[4], -312), iw_mulc(t[5], 1567)), 2048), 12),
    t[4],
  )
  let t5r = iw_sub(
    iw_shr(iw_addc(iw_sub(iw_mulc(t[4], 1567), iw_mulc(t[5], -312)), 2048), 12),
    t[5],
  )
  let t6r = iw_add(
    iw_shr(iw_addc(iw_sub(iw_mulc(t[7], -312), iw_mulc(t[6], 1567)), 2048), 12),
    t[7],
  )
  let t7r = iw_add(
    iw_shr(iw_addc(iw_add(iw_mulc(t[7], 1567), iw_mulc(t[6], -312)), 2048), 12),
    t[6],
  )
  t[4] = t4r
  t[5] = t5r
  t[6] = t6r
  t[7] = t7r
  t[12] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(ta[12], -312), iw_mulc(ta[13], 1567)), 2048),
      12,
    ),
    ta[12],
  )
  t[13] = iw_sub(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(ta[12], 1567), iw_mulc(ta[13], -312)), 2048),
      12,
    ),
    ta[13],
  )
  t[14] = iw_add(
    iw_shr(
      iw_addc(iw_sub(iw_mulc(ta[15], -312), iw_mulc(ta[14], 1567)), 2048),
      12,
    ),
    ta[15],
  )
  t[15] = iw_add(
    iw_shr(
      iw_addc(iw_add(iw_mulc(ta[15], 1567), iw_mulc(ta[14], -312)), 2048),
      12,
    ),
    ta[14],
  )
  let o = FixedArray::make(16, iw_splat(0))
  o[0] = iw_clip(iw_add(t[0], t[2]), vmin, vmax)
  o[15] = iw_neg(iw_clip(iw_add(t[1], t[3]), vmin, vmax))
  let t2a = iw_clip(iw_sub(t[0], t[2]), vmin, vmax)
  let t3a = iw_clip(iw_sub(t[1], t[3]), vmin, vmax)
  o[3] = iw_neg(iw_clip(iw_add(t[4], t[6]), vmin, vmax))
  o[12] = iw_clip(iw_add(t[5], t[7]), vmin, vmax)
  let t6 = iw_clip(iw_sub(t[4], t[6]), vmin, vmax)
  let t7 = iw_clip(iw_sub(t[5], t[7]), vmin, vmax)
  o[1] = iw_neg(iw_clip(iw_add(ta[8], ta[10]), vmin, vmax))
  o[14] = iw_clip(iw_add(ta[9], ta[11]), vmin, vmax)
  let t10 = iw_clip(iw_sub(ta[8], ta[10]), vmin, vmax)
  let t11 = iw_clip(iw_sub(ta[9], ta[11]), vmin, vmax)
  o[2] = iw_clip(iw_add(t[12], t[14]), vmin, vmax)
  o[13] = iw_neg(iw_clip(iw_add(t[13], t[15]), vmin, vmax))
  let t14a = iw_clip(iw_sub(t[12], t[14]), vmin, vmax)
  let t15a = iw_clip(iw_sub(t[13], t[15]), vmin, vmax)
  o[7] = iw_neg(iw_shr(iw_addc(iw_mulc(iw_add(t2a, t3a), 181), 128), 8))
  o[8] = iw_shr(iw_addc(iw_mulc(iw_sub(t2a, t3a), 181), 128), 8)
  o[4] = iw_shr(iw_addc(iw_mulc(iw_add(t6, t7), 181), 128), 8)
  o[11] = iw_neg(iw_shr(iw_addc(iw_mulc(iw_sub(t6, t7), 181), 128), 8))
  o[6] = iw_shr(iw_addc(iw_mulc(iw_add(t10, t11), 181), 128), 8)
  o[9] = iw_neg(iw_shr(iw_addc(iw_mulc(iw_sub(t10, t11), 181), 128), 8))
  o[5] = iw_neg(iw_shr(iw_addc(iw_mulc(iw_add(t14a, t15a), 181), 128), 8))
  o[10] = iw_shr(iw_addc(iw_mulc(iw_sub(t14a, t15a), 181), 128), 8)
  for i in 0..<16 {
    let idx = if flip { 15 - i } else { i }
    av1v_store4(c, base + idx * stride, o[i])
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_dct16_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
) -> Unit {
  av1_inv_dct16_4col_int_v128(c, base, stride, min, max, false)
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_dct32_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
) -> Unit {
  av1_inv_dct32_4col_int_v128(c, base, stride, min, max, false)
}
