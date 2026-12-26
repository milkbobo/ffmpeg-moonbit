// Moved to the restricted mpegaudiodsp_v128 package on 2026-12-08.
///|
/// SIMD (`@v128`) kernels for MPEG Audio Layer I/II/III DSP
/// (`libavcodec/mpegaudiodsp_template.c`, `dct32_template.c`),
/// against `libavcodec/x86/mpegaudiodsp.c`, `imdct36.asm`, `dct32.asm`.
/// Copyright (c) 2010 Vitor Sessak
/// Copyright (c) 2001, 2002 Fabrice Bellard
/// Copyright (c) 2011 Vitor Sessak
///
/// Covers the three hot synthesis kernels shared by MP1/MP2/MP3 decoding:
///   - `mpa_apply_window_v128`: 32-sample polyphase synthesis filter windowing
///     (64-bit MAC pairs in `i64x2`, sharing `synth_buf` loads across `sum`/`sum2`).
///   - `mpa_imdct36_v128`: 36-point IMDCT (`j=0, 1` lanes paired in `i64x2`,
///     plus paired windowing/overlap-add).
///   - `mpa_dct32_v128`: 32-point DCT butterflies paired in `i64x2`.
///
/// Every kernel is bit-exact against the fixed-point scalar port in
/// `libavcodec/mp3_dsp.mbt`. Gated to `native`/`wasm`.

///|
#cfg(any(target="native", target="wasm"))
let mpa_out_shift : Int32 = 24 // WFRAC_BITS(16) + FRAC_BITS(23) - 15

///|
#cfg(any(target="native", target="wasm"))
let mpa_sblimit : Int32 = 32

///|
#cfg(any(target="native", target="wasm"))
let mpa_mdct_half : Int32 = 18

///|
#cfg(any(target="native", target="wasm"))
let mpa_frac_bits : Int32 = 23

///|
#cfg(any(target="native", target="wasm"))
fn mpa_fixhr(x : Double) -> Int32 {
  (x * 4294967296.0 + 0.5).to_int64().to_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_fixr(x : Double) -> Int32 {
  (x * 8388608.0 + 0.5).to_int64().to_int()
}

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c1 : Int32 = mpa_fixhr(0.98480775301220805936 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c2 : Int32 = mpa_fixhr(0.93969262078590838405 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c3 : Int32 = mpa_fixhr(0.86602540378443864676 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c4 : Int32 = mpa_fixhr(0.76604444311897803520 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c5 : Int32 = mpa_fixhr(0.64278760968653932632 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c7 : Int32 = mpa_fixhr(0.34202014332566873304 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_cos_c8 : Int32 = mpa_fixhr(0.17364817766693034885 / 2.0)

///|
#cfg(any(target="native", target="wasm"))
let mpa_icos36 : Array[Int32] = [
  mpa_fixr(0.50190991877167369479),
  mpa_fixr(0.51763809020504152469),
  mpa_fixr(0.55168895948124587824),
  mpa_fixr(0.61038729438072803416),
  mpa_fixr(0.70710678118654752439),
  mpa_fixr(0.87172339781054900991),
  mpa_fixr(1.18310079157624925896),
  mpa_fixr(1.93185165257813657349),
  mpa_fixr(5.73685662283492756461),
]

///|
#cfg(any(target="native", target="wasm"))
let mpa_icos36h : Array[Int32] = [
  mpa_fixhr(0.50190991877167369479 / 2.0),
  mpa_fixhr(0.51763809020504152469 / 2.0),
  mpa_fixhr(0.55168895948124587824 / 2.0),
  mpa_fixhr(0.61038729438072803416 / 2.0),
  mpa_fixhr(0.70710678118654752439 / 2.0),
  mpa_fixhr(0.87172339781054900991 / 2.0),
  mpa_fixhr(1.18310079157624925896 / 4.0),
  mpa_fixhr(1.93185165257813657349 / 4.0),
  0,
]

///|
#cfg(any(target="native", target="wasm"))
let mpa_dct32_consts : Array[Int32] = [
  mpa_fixhr(0.50060299823519630134 / 2.0),
  mpa_fixhr(0.50547095989754365998 / 2.0),
  mpa_fixhr(0.51544730992262454697 / 2.0),
  mpa_fixhr(0.53104259108978417447 / 2.0),
  mpa_fixhr(0.55310389603444452782 / 2.0),
  mpa_fixhr(0.58293496820613387367 / 2.0),
  mpa_fixhr(0.62250412303566481615 / 2.0),
  mpa_fixhr(0.67480834145500574602 / 2.0),
  mpa_fixhr(0.74453627100229844977 / 2.0),
  mpa_fixhr(0.83934964541552703873 / 2.0),
  mpa_fixhr(0.97256823786196069369 / 2.0),
  mpa_fixhr(1.16943993343288495515 / 4.0),
  mpa_fixhr(1.48416461631416627724 / 4.0),
  mpa_fixhr(2.05778100995341155085 / 8.0),
  mpa_fixhr(3.40760841846871878570 / 8.0),
  mpa_fixhr(10.19000812354805681150 / 32.0),
  mpa_fixhr(0.50241928618815570551 / 2.0),
  mpa_fixhr(0.52249861493968888062 / 2.0),
  mpa_fixhr(0.56694403481635770368 / 2.0),
  mpa_fixhr(0.64682178335999012954 / 2.0),
  mpa_fixhr(0.78815462345125022473 / 2.0),
  mpa_fixhr(1.06067768599034747134 / 4.0),
  mpa_fixhr(1.72244709823833392782 / 4.0),
  mpa_fixhr(5.10114861868916385802 / 16.0),
  mpa_fixhr(0.50979557910415916894 / 2.0),
  mpa_fixhr(0.60134488693504528054 / 2.0),
  mpa_fixhr(0.89997622313641570463 / 2.0),
  mpa_fixhr(2.56291544774150617881 / 8.0),
  mpa_fixhr(0.54119610014619698439 / 2.0),
  mpa_fixhr(1.30656296487637652785 / 4.0),
  mpa_fixhr(0.70710678118654752439 / 2.0),
]

///|
#cfg(any(target="native", target="wasm"))
fn mpa_clip_int16(v : Int32) -> Int32 {
  if v < -32768 {
    -32768
  } else if v > 32767 {
    32767
  } else {
    v
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_round_sample(sum : Int64) -> (Int32, Int64) {
  let v = (sum >> mpa_out_shift).to_int()
  (mpa_clip_int16(v), sum & ((1L << mpa_out_shift) - 1L))
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_sum8_v128(
  window : Array[Int32],
  w : Int32,
  synth : Array[Int32],
  p : Int32,
) -> Int64 {
  let mut acc = @simd.i64x2_splat(0UL)
  for k = 0; k < 8; k = k + 2 {
    let vw = @simd.i64x2_const(
      window[w + k * 64].to_int64().reinterpret_as_uint64(),
      window[w + (k + 1) * 64].to_int64().reinterpret_as_uint64(),
    )
    let vs = @simd.i64x2_const(
      synth[p + k * 64].to_int64().reinterpret_as_uint64(),
      synth[p + (k + 1) * 64].to_int64().reinterpret_as_uint64(),
    )
    acc = @simd.i64x2_add(acc, @simd.i64x2_mul(vw, vs))
  }
  @simd.i64x2_extract_lane(acc, 0).reinterpret_as_int64() +
  @simd.i64x2_extract_lane(acc, 1).reinterpret_as_int64()
}

///|
/// Simultaneous 8-tap dot products for `w` and `w2` sharing `synth` loads.
#cfg(any(target="native", target="wasm"))
fn mpa_sum8_pair_v128(
  window : Array[Int32],
  w : Int32,
  w2 : Int32,
  synth : Array[Int32],
  p : Int32,
) -> (Int64, Int64) {
  let mut acc1 = @simd.i64x2_splat(0UL)
  let mut acc2 = @simd.i64x2_splat(0UL)
  for k = 0; k < 8; k = k + 2 {
    let vs = @simd.i64x2_const(
      synth[p + k * 64].to_int64().reinterpret_as_uint64(),
      synth[p + (k + 1) * 64].to_int64().reinterpret_as_uint64(),
    )
    let vw1 = @simd.i64x2_const(
      window[w + k * 64].to_int64().reinterpret_as_uint64(),
      window[w + (k + 1) * 64].to_int64().reinterpret_as_uint64(),
    )
    let vw2 = @simd.i64x2_const(
      window[w2 + k * 64].to_int64().reinterpret_as_uint64(),
      window[w2 + (k + 1) * 64].to_int64().reinterpret_as_uint64(),
    )
    acc1 = @simd.i64x2_add(acc1, @simd.i64x2_mul(vw1, vs))
    acc2 = @simd.i64x2_add(acc2, @simd.i64x2_mul(vw2, vs))
  }
  let s1 = @simd.i64x2_extract_lane(acc1, 0).reinterpret_as_int64() +
    @simd.i64x2_extract_lane(acc1, 1).reinterpret_as_int64()
  let s2 = @simd.i64x2_extract_lane(acc2, 0).reinterpret_as_int64() +
    @simd.i64x2_extract_lane(acc2, 1).reinterpret_as_int64()
  (s1, s2)
}

///|
/// `ff_mpadsp_apply_window_fixed` (32 output samples at `incr` stride),
/// bit-exact against `libavcodec/mp3_dsp.mbt:apply_window`.
#cfg(any(target="native", target="wasm"))
pub fn mpa_apply_window_v128(
  synth_buf : Array[Int32],
  offset : Int32,
  window : Array[Int32],
  dither : Int32,
  samples : Array[Int32],
  sample_base : Int32,
  incr : Int32,
) -> Int32 {
  for i = 0; i < 32; i = i + 4 {
    let v = @simd.i32x4_const(
      synth_buf[offset + i].reinterpret_as_uint(),
      synth_buf[offset + i + 1].reinterpret_as_uint(),
      synth_buf[offset + i + 2].reinterpret_as_uint(),
      synth_buf[offset + i + 3].reinterpret_as_uint(),
    )
    for k = 0; k < 4; k = k + 1 {
      synth_buf[offset + 512 + i + k] = @simd.i32x4_extract_lane(v, k).reinterpret_as_int()
    }
  }
  let mut sum : Int64 = dither.to_int64()
  let mut samples2 = sample_base + 31 * incr
  let mut w = 0
  let mut w2 = 31
  sum = sum + mpa_sum8_v128(window, w, synth_buf, offset + 16)
  sum = sum - mpa_sum8_v128(window, w + 32, synth_buf, offset + 48)
  let (s0, r0) = mpa_round_sample(sum)
  samples[sample_base] = s0
  sum = r0
  let mut sample_pos = sample_base + incr
  w = w + 1
  for j = 1; j < 16; j = j + 1 {
    let (a1, a2) = mpa_sum8_pair_v128(window, w, w2, synth_buf, offset + 16 + j)
    let (b1, b2) = mpa_sum8_pair_v128(
      window,
      w + 32,
      w2 + 32,
      synth_buf,
      offset + 48 - j,
    )
    sum = sum + a1 - b1
    let sum2 = -a2 - b2
    let (a, ra) = mpa_round_sample(sum)
    samples[sample_pos] = a
    sample_pos = sample_pos + incr
    sum = ra + sum2
    let (b, rb) = mpa_round_sample(sum)
    samples[samples2] = b
    sum = rb
    samples2 = samples2 - incr
    w = w + 1
    w2 = w2 - 1
  }
  sum = sum - mpa_sum8_v128(window, w + 32, synth_buf, offset + 32)
  let (last, remainder) = mpa_round_sample(sum)
  samples[sample_pos] = last
  remainder.to_int()
}

///|
/// Two-lane `mulh3(x, y, s) = ((s * x) * y) >> 32` in `i64x2` (with 32-bit
/// wrapping semantics for `s * x` matching C `int`).
#cfg(any(target="native", target="wasm"))
fn mpa_mulh3_pair_v128(x : V128, y : Int32, s : Int32) -> V128 {
  let x0 = (s * @simd.i64x2_extract_lane(x, 0).reinterpret_as_int64().to_int()).to_int64()
  let x1 = (s * @simd.i64x2_extract_lane(x, 1).reinterpret_as_int64().to_int()).to_int64()
  let vx = @simd.i64x2_const(x0.reinterpret_as_uint64(), x1.reinterpret_as_uint64())
  let vy = @simd.i64x2_splat(y.to_int64().reinterpret_as_uint64())
  @simd.i64x2_shr_s(@simd.i64x2_mul(vx, vy), 32)
}

///|
/// Two-lane `mulh(a, b) = (a * b) >> 32` in `i64x2`.
#cfg(any(target="native", target="wasm"))
fn mpa_mulh_2(a0 : Int32, a1 : Int32, b0 : Int32, b1 : Int32) -> (Int32, Int32) {
  let va = @simd.i64x2_const(
    a0.to_int64().reinterpret_as_uint64(),
    a1.to_int64().reinterpret_as_uint64(),
  )
  let vb = @simd.i64x2_const(
    b0.to_int64().reinterpret_as_uint64(),
    b1.to_int64().reinterpret_as_uint64(),
  )
  let p = @simd.i64x2_shr_s(@simd.i64x2_mul(va, vb), 32)
  (
    @simd.i64x2_extract_lane(p, 0).reinterpret_as_int64().to_int(),
    @simd.i64x2_extract_lane(p, 1).reinterpret_as_int64().to_int(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_load_pair(a : Array[Int32], off : Int32) -> V128 {
  @simd.i64x2_const(
    a[off].to_int64().reinterpret_as_uint64(),
    a[off + 1].to_int64().reinterpret_as_uint64(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_store_pair(dst : Array[Int32], off : Int32, v : V128) -> Unit {
  dst[off] = @simd.i64x2_extract_lane(v, 0).reinterpret_as_int64().to_int()
  dst[off + 1] = @simd.i64x2_extract_lane(v, 1).reinterpret_as_int64().to_int()
}

///|
/// Truncate `i64x2` lanes to 32-bit signed (C `int` wrap) and sign-extend back
/// to `i64x2` so arithmetic matches 32-bit wrapping `Int32`.
#cfg(any(target="native", target="wasm"))
fn mpa_i32_wrap2(v : V128) -> V128 {
  let l0 = @simd.i64x2_extract_lane(v, 0).reinterpret_as_int64().to_int().to_int64()
  let l1 = @simd.i64x2_extract_lane(v, 1).reinterpret_as_int64().to_int().to_int64()
  @simd.i64x2_const(l0.reinterpret_as_uint64(), l1.reinterpret_as_uint64())
}

///|
/// `imdct36` (fixed-point, against `libavcodec/x86/imdct36.asm`).
/// Runs the `j = 0, 1` butterflies paired in `i64x2` and pairs the 18-sample
/// windowing/overlap-add multiplications in `i64x2`, bit-exact against
/// `libavcodec/mp3_dsp.mbt:imdct36`.
#cfg(any(target="native", target="wasm"))
pub fn mpa_imdct36_v128(
  out : Array[Int32],
  out_off : Int32,
  buf : Array[Int32],
  buf_off : Int32,
  src : Array[Int32],
  in_off : Int32,
  win : Array[Int32],
) -> Unit {
  let mut i = 17
  while i >= 1 {
    src[in_off + i] = src[in_off + i] + src[in_off + i - 1]
    i = i - 1
  }
  i = 17
  while i >= 3 {
    src[in_off + i] = src[in_off + i] + src[in_off + i - 2]
    i = i - 2
  }
  let tmp = Array::make(18, 0)
  // Pair j = 0 (lane 0) and j = 1 (lane 1) in i64x2
  let s0 = mpa_load_pair(src, in_off + 0)
  let s1 = mpa_load_pair(src, in_off + 2)
  let s2 = mpa_load_pair(src, in_off + 4)
  let s3 = mpa_load_pair(src, in_off + 6)
  let s4 = mpa_load_pair(src, in_off + 8)
  let s5 = mpa_load_pair(src, in_off + 10)
  let s6 = mpa_load_pair(src, in_off + 12)
  let s7 = mpa_load_pair(src, in_off + 14)
  let s8 = mpa_load_pair(src, in_off + 16)

  let t2 = mpa_i32_wrap2(@simd.i64x2_sub(@simd.i64x2_add(s4, s8), s2))
  let t3 = mpa_i32_wrap2(@simd.i64x2_add(s0, @simd.i64x2_shr_s(s6, 1)))
  let t1 = mpa_i32_wrap2(@simd.i64x2_sub(s0, s6))
  mpa_store_pair(tmp, 6, @simd.i64x2_sub(t1, @simd.i64x2_shr_s(t2, 1)))
  mpa_store_pair(tmp, 16, @simd.i64x2_add(t1, t2))

  let t0 = mpa_mulh3_pair_v128(mpa_i32_wrap2(@simd.i64x2_add(s2, s4)), mpa_cos_c2, 2)
  let t1b = mpa_mulh3_pair_v128(mpa_i32_wrap2(@simd.i64x2_sub(s4, s8)), -2 * mpa_cos_c8, 1)
  let t2b = mpa_mulh3_pair_v128(mpa_i32_wrap2(@simd.i64x2_add(s2, s8)), -mpa_cos_c4, 2)
  mpa_store_pair(tmp, 10, @simd.i64x2_sub(@simd.i64x2_sub(t3, t0), t2b))
  mpa_store_pair(tmp, 2, @simd.i64x2_add(@simd.i64x2_add(t3, t0), t1b))
  mpa_store_pair(tmp, 14, @simd.i64x2_sub(@simd.i64x2_add(t3, t2b), t1b))

  mpa_store_pair(
    tmp,
    4,
    mpa_mulh3_pair_v128(
      mpa_i32_wrap2(@simd.i64x2_sub(@simd.i64x2_add(s5, s7), s1)),
      -mpa_cos_c3,
      2,
    ),
  )
  let t2c = mpa_mulh3_pair_v128(mpa_i32_wrap2(@simd.i64x2_add(s1, s5)), mpa_cos_c1, 2)
  let t3c = mpa_mulh3_pair_v128(mpa_i32_wrap2(@simd.i64x2_sub(s5, s7)), -2 * mpa_cos_c7, 1)
  let t0c = mpa_mulh3_pair_v128(s3, mpa_cos_c3, 2)
  let t1c = mpa_mulh3_pair_v128(mpa_i32_wrap2(@simd.i64x2_add(s1, s7)), -mpa_cos_c5, 2)
  mpa_store_pair(tmp, 0, @simd.i64x2_add(@simd.i64x2_add(t2c, t3c), t0c))
  mpa_store_pair(tmp, 12, @simd.i64x2_sub(@simd.i64x2_add(t2c, t1c), t0c))
  mpa_store_pair(tmp, 8, @simd.i64x2_sub(@simd.i64x2_sub(t3c, t1c), t0c))

  let mut idx = 0
  for j = 0; j < 4; j = j + 1 {
    let u0 = tmp[idx]
    let u1 = tmp[idx + 2]
    let su0 = u1 + u0
    let su2 = u1 - u0
    let u2 = tmp[idx + 1]
    let u3 = tmp[idx + 3]
    let su1 = (((2 * (u3 + u2)).to_int64() * mpa_icos36h[j].to_int64()) >> 32).to_int()
    let su3 = (((u3 - u2).to_int64() * mpa_icos36[8 - j].to_int64()) >> mpa_frac_bits).to_int()
    let t0a = su0 + su1
    let t1a = su0 - su1
    let (oa0, oa1) = mpa_mulh_2(t1a, t1a, win[9 + j], win[8 - j])
    let (ba0, ba1) = mpa_mulh_2(
      t0a,
      t0a,
      win[mpa_mdct_half + 9 + j],
      win[mpa_mdct_half + 8 - j],
    )
    out[out_off + (9 + j) * mpa_sblimit] = oa0 + buf[buf_off + 4 * (9 + j)]
    out[out_off + (8 - j) * mpa_sblimit] = oa1 + buf[buf_off + 4 * (8 - j)]
    buf[buf_off + 4 * (9 + j)] = ba0
    buf[buf_off + 4 * (8 - j)] = ba1
    let t0b = su2 + su3
    let t1b = su2 - su3
    let (ob0, ob1) = mpa_mulh_2(t1b, t1b, win[17 - j], win[j])
    let (bb0, bb1) = mpa_mulh_2(
      t0b,
      t0b,
      win[mpa_mdct_half + 17 - j],
      win[mpa_mdct_half + j],
    )
    out[out_off + (17 - j) * mpa_sblimit] = ob0 + buf[buf_off + 4 * (17 - j)]
    out[out_off + j * mpa_sblimit] = ob1 + buf[buf_off + 4 * j]
    buf[buf_off + 4 * (17 - j)] = bb0
    buf[buf_off + 4 * j] = bb1
    idx = idx + 4
  }
  let se0 = tmp[16]
  let se1 = (((2 * tmp[17]).to_int64() * mpa_icos36h[4].to_int64()) >> 32).to_int()
  let te0 = se0 + se1
  let te1 = se0 - se1
  let (oe0, oe1) = mpa_mulh_2(te1, te1, win[13], win[4])
  let (be0, be1) = mpa_mulh_2(
    te0,
    te0,
    win[mpa_mdct_half + 13],
    win[mpa_mdct_half + 4],
  )
  out[out_off + 13 * mpa_sblimit] = oe0 + buf[buf_off + 4 * 13]
  out[out_off + 4 * mpa_sblimit] = oe1 + buf[buf_off + 4 * 4]
  buf[buf_off + 4 * 13] = be0
  buf[buf_off + 4 * 4] = be1
}

///|
/// Paired DCT32 butterfly (`BF0`) over two independent `(a, b)` pairs in `i64x2`.
#cfg(any(target="native", target="wasm"))
fn mpa_bf0_pair(
  v : Array[Int32],
  tab : Array[Int32],
  a0 : Int32,
  b0 : Int32,
  c0 : Int32,
  s0 : Int32,
  a1 : Int32,
  b1 : Int32,
  c1 : Int32,
  s1 : Int32,
) -> Unit {
  let t0a = tab[a0] + tab[b0]
  let t1a = (tab[a0] - tab[b0]) << s0
  let t0b = tab[a1] + tab[b1]
  let t1b = (tab[a1] - tab[b1]) << s1
  let (m0, m1) = mpa_mulh_2(t1a, t1b, c0, c1)
  v[a0] = t0a
  v[b0] = m0
  v[a1] = t0b
  v[b1] = m1
}

///|
/// Paired DCT32 in-place butterfly (`BF`) over two independent `(a, b)` pairs.
#cfg(any(target="native", target="wasm"))
fn mpa_bf_pair(
  v : Array[Int32],
  a0 : Int32,
  b0 : Int32,
  c0 : Int32,
  s0 : Int32,
  a1 : Int32,
  b1 : Int32,
  c1 : Int32,
  s1 : Int32,
) -> Unit {
  let t0a = v[a0] + v[b0]
  let t1a = (v[a0] - v[b0]) << s0
  let t0b = v[a1] + v[b1]
  let t1b = (v[a1] - v[b1]) << s1
  let (m0, m1) = mpa_mulh_2(t1a, t1b, c0, c1)
  v[a0] = t0a
  v[b0] = m0
  v[a1] = t0b
  v[b1] = m1
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_bf1_v128(v : Array[Int32], a : Int32, b : Int32, c : Int32, d : Int32) -> Unit {
  mpa_bf_pair(v, a, b, 0x5A82799A, 1, c, d, -0x5A82799A, 1)
  v[c] = v[c] + v[d]
}

///|
#cfg(any(target="native", target="wasm"))
fn mpa_bf2_v128(v : Array[Int32], a : Int32, b : Int32, c : Int32, d : Int32) -> Unit {
  mpa_bf_pair(v, a, b, 0x5A82799A, 1, c, d, -0x5A82799A, 1)
  v[c] = v[c] + v[d]
  v[a] = v[a] + v[c]
  v[c] = v[c] + v[b]
  v[b] = v[b] + v[d]
}

///|
/// `ff_dct32_fixed` (`libavcodec/x86/dct32.asm`), bit-exact against
/// `libavcodec/mp3_dsp.mbt:dct32`.
#cfg(any(target="native", target="wasm"))
pub fn mpa_dct32_v128(
  out : Array[Int32],
  out_off : Int32,
  tab : Array[Int32],
  tab_off : Int32,
) -> Unit {
  let v = Array::make(32, 0)
  let t = Array::make(32, 0)
  for i = 0; i < 32; i = i + 4 {
    let x = @simd.i32x4_const(
      tab[tab_off + i].reinterpret_as_uint(),
      tab[tab_off + i + 1].reinterpret_as_uint(),
      tab[tab_off + i + 2].reinterpret_as_uint(),
      tab[tab_off + i + 3].reinterpret_as_uint(),
    )
    for k = 0; k < 4; k = k + 1 {
      t[i + k] = @simd.i32x4_extract_lane(x, k).reinterpret_as_int()
    }
  }
  let c = mpa_dct32_consts
  mpa_bf0_pair(v, t, 0, 31, c[0], 1, 15, 16, c[15], 5)
  mpa_bf_pair(v, 0, 15, c[16], 1, 16, 31, -c[16], 1)
  mpa_bf0_pair(v, t, 7, 24, c[7], 1, 8, 23, c[8], 1)
  mpa_bf_pair(v, 7, 8, c[23], 4, 23, 24, -c[23], 4)
  mpa_bf_pair(v, 0, 7, c[24], 1, 8, 15, -c[24], 1)
  mpa_bf_pair(v, 16, 23, c[24], 1, 24, 31, -c[24], 1)

  mpa_bf0_pair(v, t, 3, 28, c[3], 1, 12, 19, c[12], 2)
  mpa_bf_pair(v, 3, 12, c[19], 1, 19, 28, -c[19], 1)
  mpa_bf0_pair(v, t, 4, 27, c[4], 1, 11, 20, c[11], 2)
  mpa_bf_pair(v, 4, 11, c[20], 1, 20, 27, -c[20], 1)
  mpa_bf_pair(v, 3, 4, c[27], 3, 11, 12, -c[27], 3)
  mpa_bf_pair(v, 19, 20, c[27], 3, 27, 28, -c[27], 3)
  mpa_bf_pair(v, 0, 3, c[28], 1, 4, 7, -c[28], 1)
  mpa_bf_pair(v, 8, 11, c[28], 1, 12, 15, -c[28], 1)
  mpa_bf_pair(v, 16, 19, c[28], 1, 20, 23, -c[28], 1)
  mpa_bf_pair(v, 24, 27, c[28], 1, 28, 31, -c[28], 1)

  mpa_bf0_pair(v, t, 1, 30, c[1], 1, 14, 17, c[14], 3)
  mpa_bf_pair(v, 1, 14, c[17], 1, 17, 30, -c[17], 1)
  mpa_bf0_pair(v, t, 6, 25, c[6], 1, 9, 22, c[9], 1)
  mpa_bf_pair(v, 6, 9, c[22], 2, 22, 25, -c[22], 2)
  mpa_bf_pair(v, 1, 6, c[25], 1, 9, 14, -c[25], 1)
  mpa_bf_pair(v, 17, 22, c[25], 1, 25, 30, -c[25], 1)

  mpa_bf0_pair(v, t, 2, 29, c[2], 1, 13, 18, c[13], 3)
  mpa_bf_pair(v, 2, 13, c[18], 1, 18, 29, -c[18], 1)
  mpa_bf0_pair(v, t, 5, 26, c[5], 1, 10, 21, c[10], 1)
  mpa_bf_pair(v, 5, 10, c[21], 2, 21, 26, -c[21], 2)
  mpa_bf_pair(v, 2, 5, c[26], 1, 10, 13, -c[26], 1)
  mpa_bf_pair(v, 18, 21, c[26], 1, 26, 29, -c[26], 1)

  mpa_bf_pair(v, 1, 2, c[29], 2, 5, 6, -c[29], 2)
  mpa_bf_pair(v, 9, 10, c[29], 2, 13, 14, -c[29], 2)
  mpa_bf_pair(v, 17, 18, c[29], 2, 21, 22, -c[29], 2)
  mpa_bf_pair(v, 25, 26, c[29], 2, 29, 30, -c[29], 2)

  mpa_bf1_v128(v, 0, 1, 2, 3)
  mpa_bf2_v128(v, 4, 5, 6, 7)
  mpa_bf1_v128(v, 8, 9, 10, 11)
  mpa_bf2_v128(v, 12, 13, 14, 15)
  mpa_bf1_v128(v, 16, 17, 18, 19)
  mpa_bf2_v128(v, 20, 21, 22, 23)
  mpa_bf1_v128(v, 24, 25, 26, 27)
  mpa_bf2_v128(v, 28, 29, 30, 31)

  v[8] = v[8] + v[12]
  v[12] = v[12] + v[10]
  v[10] = v[10] + v[14]
  v[14] = v[14] + v[9]
  v[9] = v[9] + v[13]
  v[13] = v[13] + v[11]
  v[11] = v[11] + v[15]
  out[out_off + 0] = v[0]
  out[out_off + 16] = v[1]
  out[out_off + 8] = v[2]
  out[out_off + 24] = v[3]
  out[out_off + 4] = v[4]
  out[out_off + 20] = v[5]
  out[out_off + 12] = v[6]
  out[out_off + 28] = v[7]
  out[out_off + 2] = v[8]
  out[out_off + 18] = v[9]
  out[out_off + 10] = v[10]
  out[out_off + 26] = v[11]
  out[out_off + 6] = v[12]
  out[out_off + 22] = v[13]
  out[out_off + 14] = v[14]
  out[out_off + 30] = v[15]

  v[24] = v[24] + v[28]
  v[28] = v[28] + v[26]
  v[26] = v[26] + v[30]
  v[30] = v[30] + v[25]
  v[25] = v[25] + v[29]
  v[29] = v[29] + v[27]
  v[27] = v[27] + v[31]
  // Final odd outputs: vectorised additions (v[16..23] + v[24..31])
  let s_lo = @simd.i32x4_add(
    @simd.i32x4_const(
      v[16].reinterpret_as_uint(),
      v[17].reinterpret_as_uint(),
      v[18].reinterpret_as_uint(),
      v[19].reinterpret_as_uint(),
    ),
    @simd.i32x4_const(
      v[24].reinterpret_as_uint(),
      v[25].reinterpret_as_uint(),
      v[26].reinterpret_as_uint(),
      v[27].reinterpret_as_uint(),
    ),
  )
  let s_hi = @simd.i32x4_add(
    @simd.i32x4_const(
      v[20].reinterpret_as_uint(),
      v[21].reinterpret_as_uint(),
      v[22].reinterpret_as_uint(),
      v[23].reinterpret_as_uint(),
    ),
    @simd.i32x4_const(
      v[28].reinterpret_as_uint(),
      v[29].reinterpret_as_uint(),
      v[30].reinterpret_as_uint(),
      v[31].reinterpret_as_uint(),
    ),
  )
  out[out_off + 1] = @simd.i32x4_extract_lane(s_lo, 0).reinterpret_as_int()
  out[out_off + 17] = @simd.i32x4_extract_lane(s_lo, 1).reinterpret_as_int()
  out[out_off + 9] = @simd.i32x4_extract_lane(s_lo, 2).reinterpret_as_int()
  out[out_off + 25] = @simd.i32x4_extract_lane(s_lo, 3).reinterpret_as_int()
  out[out_off + 5] = @simd.i32x4_extract_lane(s_hi, 0).reinterpret_as_int()
  out[out_off + 21] = @simd.i32x4_extract_lane(s_hi, 1).reinterpret_as_int()
  out[out_off + 13] = @simd.i32x4_extract_lane(s_hi, 2).reinterpret_as_int()
  out[out_off + 29] = @simd.i32x4_extract_lane(s_hi, 3).reinterpret_as_int()

  let t_lo = @simd.i32x4_add(
    @simd.i32x4_const(
      v[24].reinterpret_as_uint(),
      v[25].reinterpret_as_uint(),
      v[26].reinterpret_as_uint(),
      v[27].reinterpret_as_uint(),
    ),
    @simd.i32x4_const(
      v[20].reinterpret_as_uint(),
      v[21].reinterpret_as_uint(),
      v[22].reinterpret_as_uint(),
      v[23].reinterpret_as_uint(),
    ),
  )
  out[out_off + 3] = @simd.i32x4_extract_lane(t_lo, 0).reinterpret_as_int()
  out[out_off + 19] = @simd.i32x4_extract_lane(t_lo, 1).reinterpret_as_int()
  out[out_off + 11] = @simd.i32x4_extract_lane(t_lo, 2).reinterpret_as_int()
  out[out_off + 27] = @simd.i32x4_extract_lane(t_lo, 3).reinterpret_as_int()
  out[out_off + 7] = v[28] + v[18]
  out[out_off + 23] = v[29] + v[19]
  out[out_off + 15] = v[30] + v[17]
  out[out_off + 31] = v[31]
}

///|
/// MP3 encoder 512-tap polyphase analysis window + 32x64 filter matrix
/// (`mp3_enc_subband.mbt:window_filter_subband`) in `i64x2`, bit-exact against
/// the shine fixed-point `mul(a, b) = (a * b) >> 32`.
#cfg(any(target="native", target="wasm"))
pub fn mp3enc_subband_window_filter_v128(
  x : Array[Int32],
  off : Int32,
  enwindow : Array[Int32],
  y : Array[Int32],
  fl : Array[Int32],
  out : Array[Int32],
  out_off : Int32,
) -> Unit {
  for i in 0..<64 {
    let o = (off + i) & 511
    let mut acc = 0
    for k = 0; k < 8; k = k + 2 {
      let vx = @simd.i64x2_const(
        x[(o + k * 64) & 511].to_int64().reinterpret_as_uint64(),
        x[(o + (k + 1) * 64) & 511].to_int64().reinterpret_as_uint64(),
      )
      let vw = @simd.i64x2_const(
        enwindow[i + k * 64].to_int64().reinterpret_as_uint64(),
        enwindow[i + (k + 1) * 64].to_int64().reinterpret_as_uint64(),
      )
      let p = @simd.i64x2_shr_s(@simd.i64x2_mul(vx, vw), 32)
      acc += @simd.i64x2_extract_lane(p, 0).reinterpret_as_int64().to_int()
      acc += @simd.i64x2_extract_lane(p, 1).reinterpret_as_int64().to_int()
    }
    y[i] = acc
  }
  for i in 0..<32 {
    let base = i * 64
    let mut acc = 0
    for j = 0; j < 64; j = j + 2 {
      let vf = @simd.i64x2_const(
        fl[base + j].to_int64().reinterpret_as_uint64(),
        fl[base + j + 1].to_int64().reinterpret_as_uint64(),
      )
      let vy = @simd.i64x2_const(
        y[j].to_int64().reinterpret_as_uint64(),
        y[j + 1].to_int64().reinterpret_as_uint64(),
      )
      let p = @simd.i64x2_shr_s(@simd.i64x2_mul(vf, vy), 32)
      acc += @simd.i64x2_extract_lane(p, 0).reinterpret_as_int64().to_int()
      acc += @simd.i64x2_extract_lane(p, 1).reinterpret_as_int64().to_int()
    }
    out[out_off + i] = acc
  }
}
