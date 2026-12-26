///|
/// SIMD (`@v128`) polyphase FIR dot products for `SwrResampler`
/// (`libswresample/resample_template.c`), against
/// `libswresample/x86/resample.asm` (SSE `mulps`).
/// Copyright (c) 2004-2012 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2012 Michael Niedermayer
/// Copyright (c) 2014 James Almer <jamrial <at> gmail.com>
/// Copyright (c) 2014 Ronald S. Bultje <rsbultje@gmail.com>
///
/// The scalar port is `SwrResampler::swr_resample_drain` in
/// `libswresample/swresample_resample.mbt`. The linear kernel reproduces
/// the x86 `ff_resample_linear_float_fma3` path that the docker reference
/// build takes on x86-64: eight lane accumulators advanced with fused
/// multiply-adds (emulated in Double, one rounding), then the `vextractf128`
/// / `movhlps` / `shufps` horizontal reduction of the asm. This is what
/// makes the s16 output byte-exact against FFmpeg; plain mul+add flips
/// sparse samples by one LSB.

// Double-domain single rounding of `a * b + c` on Float operands: the
// float32 product needs at most 48 significand bits and fits exactly in a
// double, so rounding once at the end reproduces a hardware FMA (the
// `fmaddps` of FFmpeg's x86 `resample_linear_float_fma3`).
fn swr_fma32(a : Float, b : Float, c : Float) -> Float {
  Float::from_double(a.to_double() * b.to_double() + c.to_double())
}

///|
/// One fused multiply-add over four `Float` lanes.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_fma(a : V128, b : V128, c : V128) -> V128 {
  @simd.f32x4_const(
    swr_fma32(
      @simd.f32x4_extract_lane(a, 0),
      @simd.f32x4_extract_lane(b, 0),
      @simd.f32x4_extract_lane(c, 0),
    ),
    swr_fma32(
      @simd.f32x4_extract_lane(a, 1),
      @simd.f32x4_extract_lane(b, 1),
      @simd.f32x4_extract_lane(c, 1),
    ),
    swr_fma32(
      @simd.f32x4_extract_lane(a, 2),
      @simd.f32x4_extract_lane(b, 2),
      @simd.f32x4_extract_lane(c, 2),
    ),
    swr_fma32(
      @simd.f32x4_extract_lane(a, 3),
      @simd.f32x4_extract_lane(b, 3),
      @simd.f32x4_extract_lane(c, 3),
    ),
  )
}

///|
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_load4_fx(a : FixedArray[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_load4(a : Array[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
/// Non-linear polyphase dot (`resample_common_float_fma3`): one
/// eight-lane accumulator advanced with fused multiply-adds, then the
/// asm horizontal reduction.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
pub fn swr_resample_dot_v128(
  h : Array[Float],
  h_off : Int32,
  bank : FixedArray[Float],
  b_off : Int32,
  fl : Int32,
) -> Float {
  let zero = @simd.f32x4_splat(0.0)
  let mut a0 = zero
  let mut a1 = zero
  let mut i = 0
  // The asm loop steps by one YMM (8 floats) from -filter_length*4 until
  // the counter turns non-negative, so it covers ceil(fl/8)*8 positions;
  // the extra ones pair the zero padding of the filter row
  // (`filter_alloc` is a multiple of 8) with the matching `h` samples.
  while i + 8 <= fl {
    let h0 = swr_v128_load4(h, h_off + i)
    let h1 = swr_v128_load4(h, h_off + i + 4)
    a0 = swr_v128_fma(h0, swr_v128_load4_fx(bank, b_off + i), a0)
    a1 = swr_v128_fma(h1, swr_v128_load4_fx(bank, b_off + i + 4), a1)
    i = i + 8
  }
  // The asm steps by whole YMMs, so the taps past the last full one land
  // in lane (i mod 8) of the accumulator (the filter padding beyond
  // `fl` is zero and contributes nothing).
  while i < fl {
    let acc = if (i & 4) == 0 { a0 } else { a1 }
    let next = swr_v128_fma_lane(
      acc,
      h[h_off + i],
      bank[b_off + i],
      i & 3,
    )
    if (i & 4) == 0 {
      a0 = next
    } else {
      a1 = next
    }
    i = i + 1
  }
  swr_v128_reduce_fma3(a0, a1)
}

///|
/// Linear-interpolation dual-phase polyphase dot: returns `(val, v2)`.
/// Eight lane accumulators (two `f32x4` per phase) are advanced with fused
/// multiply-adds exactly like the YMM loop of `resample_linear_float_fma3`,
/// then reduced with the asm's lane order.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
pub fn swr_resample_dot_linear_v128(
  h : Array[Float],
  h_off : Int32,
  bank : FixedArray[Float],
  b_off : Int32,
  alloc : Int32,
  fl : Int32,
) -> (Float, Float) {
  let zero = @simd.f32x4_splat(0.0)
  // val lanes 0-3 / 4-7, v2 lanes 0-3 / 4-7
  let mut a0 = zero
  let mut a1 = zero
  let mut b0 = zero
  let mut b1 = zero
  let mut i = 0
  while i + 8 <= fl {
    let h0 = swr_v128_load4(h, h_off + i)
    let h1 = swr_v128_load4(h, h_off + i + 4)
    let f0 = swr_v128_load4_fx(bank, b_off + i)
    let f1 = swr_v128_load4_fx(bank, b_off + i + 4)
    let g0 = swr_v128_load4_fx(bank, b_off + alloc + i)
    let g1 = swr_v128_load4_fx(bank, b_off + alloc + i + 4)
    b0 = swr_v128_fma(h0, g0, b0)
    b1 = swr_v128_fma(h1, g1, b1)
    a0 = swr_v128_fma(h0, f0, a0)
    a1 = swr_v128_fma(h1, f1, a1)
    i = i + 8
  }
  while i < fl {
    let hv = h[h_off + i]
    let half = (i & 4) == 0
    let an = swr_v128_fma_lane(if half { a0 } else { a1 }, hv, bank[b_off + i], i & 3)
    let bn = swr_v128_fma_lane(
      if half { b0 } else { b1 },
      hv,
      bank[b_off + alloc + i],
      i & 3,
    )
    if half {
      a0 = an
      b0 = bn
    } else {
      a1 = an
      b1 = bn
    }
    i = i + 1
  }
  (swr_v128_reduce_fma3(a0, a1), swr_v128_reduce_fma3(b0, b1))
}

///|
/// Fused multiply-add of a scalar pair into lane `lane` of `acc`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_fma_lane(acc : V128, a : Float, b : Float, lane : Int) -> V128 {
  let f = match lane {
    0 => swr_fma32(a, b, @simd.f32x4_extract_lane(acc, 0))
    1 => swr_fma32(a, b, @simd.f32x4_extract_lane(acc, 1))
    2 => swr_fma32(a, b, @simd.f32x4_extract_lane(acc, 2))
    _ => swr_fma32(a, b, @simd.f32x4_extract_lane(acc, 3))
  }
  @simd.f32x4_const(
    if lane == 0 { f } else { @simd.f32x4_extract_lane(acc, 0) },
    if lane == 1 { f } else { @simd.f32x4_extract_lane(acc, 1) },
    if lane == 2 { f } else { @simd.f32x4_extract_lane(acc, 2) },
    if lane == 3 { f } else { @simd.f32x4_extract_lane(acc, 3) },
  )
}

///|
/// The horizontal reduction of `resample.asm` for `mmsize == 32`:
/// `vextractf128` high, `addps` low+high, then `movhlps`+`addps`, then
/// `shufps q0001`+`addps`; the result is lane 0.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_reduce_fma3(lo : V128, hi : V128) -> Float {
  let r = @simd.f32x4_add(lo, hi)
  let r0 = @simd.f32x4_extract_lane(r, 0)
  let r1 = @simd.f32x4_extract_lane(r, 1)
  let r2 = @simd.f32x4_extract_lane(r, 2)
  let r3 = @simd.f32x4_extract_lane(r, 3)
  // movhlps xm1, xm0 -> [r2, r3, r2, r3]; addps -> lane0 = r0+r2, lane1 = r1+r3
  let s0 = r0 + r2
  let s1 = r1 + r3
  // shufps xm1, xm0, xm0, q0001 -> [lane1, lane0, lane0, lane1]; addps -> lane0 = s0+s1
  s0 + s1
}
