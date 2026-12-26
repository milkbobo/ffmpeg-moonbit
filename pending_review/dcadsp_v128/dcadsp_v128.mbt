///|
/// SIMD (`@v128`) kernels for DCA / DTS Core DSP
/// (`libavcodec/dcadsp.c`, `libavcodec/synth_filter.c`), against
/// `libavcodec/x86/dcadsp.asm` and `libavcodec/x86/synth_filter.asm`.
/// Copyright (C) 2016 foo86
/// copyright (c) 2008 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (C) 2016 James Almer
/// Copyright (C) 2012-2014 Christophe Gisquet <christophe.gisquet@gmail.com>
///
/// Covers:
///   - `dca_synth_filter_window_v128`: 32-band QMF synthesis filter windowing
///     (2 subband lanes paired in `i64x2`, bit-exact 64-bit MAC + `norm21` + `clip23`).
///   - `dca_lfe_fir_fixed_v128`: 64-tap fixed-point LFE FIR interpolation (`i64x2`).
///   - `dca_decode_hf_v128`: high-frequency VQ subband scaling + `clip23` (`i32x4`).
///   - `dca_core_dequantize_v128`: subband dequantization (`i64x2` + `clip23`).
///
/// Gated to `native`/`wasm`; other targets run the scalar loops in
/// `libavcodec/dca_synth.mbt`.

///|
#cfg(any(target="native", target="wasm"))
fn dcv_clip23(a : Int32) -> Int32 {
  if a < -8388608 {
    -8388608
  } else if a > 8388607 {
    8388607
  } else {
    a
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn dcv_norm(a : Int64, bits : Int32) -> Int32 {
  if bits > 0 {
    ((a + (1L << (bits - 1))) >> bits).to_int()
  } else {
    a.to_int()
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn dcv_norm21_v(v : V128) -> (Int32, Int32) {
  let rnd = @simd.i64x2_splat((1L << 20).reinterpret_as_uint64())
  let r = @simd.i64x2_shr_s(@simd.i64x2_add(v, rnd), 21)
  (
    @simd.i64x2_extract_lane(r, 0).reinterpret_as_int64().to_int(),
    @simd.i64x2_extract_lane(r, 1).reinterpret_as_int64().to_int(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn dcv_load2_i64(a : FixedArray[Int32], i0 : Int32, i1 : Int32) -> V128 {
  @simd.i64x2_const(
    a[i0].to_int64().reinterpret_as_uint64(),
    a[i1].to_int64().reinterpret_as_uint64(),
  )
}

///|
/// `synth_filter_fixed` windowing pass (`libavcodec/x86/synth_filter.asm`).
/// Runs the 16 iterations in 8 pairs (`i`, `i + 1`) using `i64x2` for all 4
/// accumulators `(a, b, c, d)`.
#cfg(any(target="native", target="wasm"))
pub fn dca_synth_filter_window_v128(
  hist1 : FixedArray[Int32],
  offset : Int32,
  hist2 : FixedArray[Int32],
  window : FixedArray[Int32],
  out : FixedArray[Int32],
  out_off : Int32,
) -> Unit {
  let synth_base = offset
  let limit = 512 - offset
  let mut i = 0
  while i < 16 {
    let mut va = @simd.i64x2_const(
      (hist2[i].to_int64() * (1L << 21)).reinterpret_as_uint64(),
      (hist2[i + 1].to_int64() * (1L << 21)).reinterpret_as_uint64(),
    )
    let mut vb = @simd.i64x2_const(
      (hist2[i + 16].to_int64() * (1L << 21)).reinterpret_as_uint64(),
      (hist2[i + 17].to_int64() * (1L << 21)).reinterpret_as_uint64(),
    )
    let mut vc = @simd.i64x2_splat(0UL)
    let mut vd = @simd.i64x2_splat(0UL)
    let mut j = 0
    while j < limit {
      let wa = dcv_load2_i64(window, i + j, i + 1 + j)
      let ha = dcv_load2_i64(hist1, synth_base + i + j, synth_base + i + 1 + j)
      va = @simd.i64x2_add(va, @simd.i64x2_mul(wa, ha))

      let wb = dcv_load2_i64(window, i + j + 16, i + 1 + j + 16)
      let hb = dcv_load2_i64(hist1, synth_base + 15 - i + j, synth_base + 14 - i + j)
      vb = @simd.i64x2_add(vb, @simd.i64x2_mul(wb, hb))

      let wc = dcv_load2_i64(window, i + j + 32, i + 1 + j + 32)
      let hc = dcv_load2_i64(hist1, synth_base + 16 + i + j, synth_base + 17 + i + j)
      vc = @simd.i64x2_add(vc, @simd.i64x2_mul(wc, hc))

      let wd = dcv_load2_i64(window, i + j + 48, i + 1 + j + 48)
      let hd = dcv_load2_i64(hist1, synth_base + 31 - i + j, synth_base + 30 - i + j)
      vd = @simd.i64x2_add(vd, @simd.i64x2_mul(wd, hd))
      j += 64
    }
    while j < 512 {
      let base2 = synth_base + j - 512
      let wa = dcv_load2_i64(window, i + j, i + 1 + j)
      let ha = dcv_load2_i64(hist1, base2 + i, base2 + i + 1)
      va = @simd.i64x2_add(va, @simd.i64x2_mul(wa, ha))

      let wb = dcv_load2_i64(window, i + j + 16, i + 1 + j + 16)
      let hb = dcv_load2_i64(hist1, base2 + 15 - i, base2 + 14 - i)
      vb = @simd.i64x2_add(vb, @simd.i64x2_mul(wb, hb))

      let wc = dcv_load2_i64(window, i + j + 32, i + 1 + j + 32)
      let hc = dcv_load2_i64(hist1, base2 + 16 + i, base2 + 17 + i)
      vc = @simd.i64x2_add(vc, @simd.i64x2_mul(wc, hc))

      let wd = dcv_load2_i64(window, i + j + 48, i + 1 + j + 48)
      let hd = dcv_load2_i64(hist1, base2 + 31 - i, base2 + 30 - i)
      vd = @simd.i64x2_add(vd, @simd.i64x2_mul(wd, hd))
      j += 64
    }
    let (a0, a1) = dcv_norm21_v(va)
    let (b0, b1) = dcv_norm21_v(vb)
    let (c0, c1) = dcv_norm21_v(vc)
    let (d0, d1) = dcv_norm21_v(vd)
    out[out_off + i] = dcv_clip23(a0)
    out[out_off + i + 1] = dcv_clip23(a1)
    out[out_off + i + 16] = dcv_clip23(b0)
    out[out_off + i + 17] = dcv_clip23(b1)
    hist2[i] = c0
    hist2[i + 1] = c1
    hist2[i + 16] = d0
    hist2[i + 17] = d1
    i += 2
  }
}

///|
/// `lfe_fir_fixed_c` (`libavcodec/x86/dcadsp.asm`): 64-tap LFE FIR
/// interpolation with `a` and `b` paired in `i64x2`.
#cfg(any(target="native", target="wasm"))
pub fn dca_lfe_fir_fixed_v128(
  pcm : FixedArray[Int32],
  pcm_off : Int32,
  lfe_samples : FixedArray[Int32],
  lfe_off : Int32,
  coeff : FixedArray[Int32],
  npcmblocks : Int32,
) -> Unit {
  let nlfesamples = npcmblocks >> 1
  let rnd23 = @simd.i64x2_splat((1L << 22).reinterpret_as_uint64())
  for i = 0; i < nlfesamples; i = i + 1 {
    let s0 = @simd.i64x2_splat(lfe_samples[lfe_off + i].to_int64().reinterpret_as_uint64())
    let s1 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 1].to_int64().reinterpret_as_uint64())
    let s2 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 2].to_int64().reinterpret_as_uint64())
    let s3 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 3].to_int64().reinterpret_as_uint64())
    let s4 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 4].to_int64().reinterpret_as_uint64())
    let s5 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 5].to_int64().reinterpret_as_uint64())
    let s6 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 6].to_int64().reinterpret_as_uint64())
    let s7 = @simd.i64x2_splat(lfe_samples[lfe_off + i - 7].to_int64().reinterpret_as_uint64())
    let base_out = pcm_off + i * 64
    for j = 0; j < 32; j = j + 1 {
      let c0 = j * 8
      let c1 = 255 - c0
      let mut acc = @simd.i64x2_mul(dcv_load2_i64(coeff, c0, c1), s0)
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 1, c1 - 1), s1))
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 2, c1 - 2), s2))
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 3, c1 - 3), s3))
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 4, c1 - 4), s4))
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 5, c1 - 5), s5))
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 6, c1 - 6), s6))
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(dcv_load2_i64(coeff, c0 + 7, c1 - 7), s7))
      let res = @simd.i64x2_shr_s(@simd.i64x2_add(acc, rnd23), 23)
      pcm[base_out + j] = dcv_clip23(
        @simd.i64x2_extract_lane(res, 0).reinterpret_as_int64().to_int(),
      )
      pcm[base_out + 32 + j] = dcv_clip23(
        @simd.i64x2_extract_lane(res, 1).reinterpret_as_int64().to_int(),
      )
    }
  }
}

///|
/// `decode_hf_c` (`libavcodec/x86/dcadsp.asm`): 4 samples/step in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn dca_decode_hf_v128(
  dst : Array[FixedArray[Int32]],
  vq_table : FixedArray[Int32],
  vq_index : FixedArray[Int32],
  scale_factors : FixedArray[Int32],
  sf_off : Int32,
  sb_start : Int32,
  sb_end : Int32,
  adpcm_off : Int32,
  ofs : Int32,
  len : Int32,
) -> Unit {
  let rnd = @simd.i32x4_splat(8U)
  let lo = @simd.i32x4_splat((-8388608).reinterpret_as_uint())
  let hi = @simd.i32x4_splat(8388607U)
  for i = sb_start; i < sb_end; i = i + 1 {
    let vq_base = vq_index[i] * 32
    let scale = scale_factors[sf_off + i * 2]
    let vscale = @simd.i32x4_splat(scale.reinterpret_as_uint())
    let drow = dst[i]
    let base = adpcm_off + ofs
    let mut j = 0
    while j + 4 <= len {
      let vq = @simd.i32x4_const(
        vq_table[vq_base + j].reinterpret_as_uint(),
        vq_table[vq_base + j + 1].reinterpret_as_uint(),
        vq_table[vq_base + j + 2].reinterpret_as_uint(),
        vq_table[vq_base + j + 3].reinterpret_as_uint(),
      )
      let p = @simd.i32x4_shr_s(
        @simd.i32x4_add(@simd.i32x4_mul(vq, vscale), rnd),
        4,
      )
      let cl = @simd.i32x4_min_s(@simd.i32x4_max_s(p, lo), hi)
      for k = 0; k < 4; k = k + 1 {
        drow[base + j + k] = @simd.i32x4_extract_lane(cl, k).reinterpret_as_int()
      }
      j += 4
    }
    while j < len {
      drow[base + j] = dcv_clip23((vq_table[vq_base + j] * scale + 8) >> 4)
      j += 1
    }
  }
}

///|
/// `dca_core_dequantize`: 2 samples/step in `i64x2`.
#cfg(any(target="native", target="wasm"))
pub fn dca_core_dequantize_v128(
  output : FixedArray[Int32],
  out_off : Int32,
  input : FixedArray[Int32],
  step_scale : Int64,
  norm_bits : Int32,
  residual : Bool,
  len : Int32,
) -> Unit {
  let vss = @simd.i64x2_splat(step_scale.reinterpret_as_uint64())
  let vrnd = if norm_bits > 0 {
    @simd.i64x2_splat((1L << (norm_bits - 1)).reinterpret_as_uint64())
  } else {
    @simd.i64x2_splat(0UL)
  }
  let mut n = 0
  while n + 2 <= len {
    let vin = dcv_load2_i64(input, n, n + 1)
    let prod = @simd.i64x2_mul(vin, vss)
    let scaled = if norm_bits > 0 {
      @simd.i64x2_shr_s(@simd.i64x2_add(prod, vrnd), norm_bits)
    } else {
      prod
    }
    let q0 = @simd.i64x2_extract_lane(scaled, 0).reinterpret_as_int64().to_int()
    let q1 = @simd.i64x2_extract_lane(scaled, 1).reinterpret_as_int64().to_int()
    if residual {
      output[out_off + n] = dcv_clip23(output[out_off + n] + q0)
      output[out_off + n + 1] = dcv_clip23(output[out_off + n + 1] + q1)
    } else {
      output[out_off + n] = dcv_clip23(q0)
      output[out_off + n + 1] = dcv_clip23(q1)
    }
    n += 2
  }
  while n < len {
    let q = dcv_norm(input[n].to_int64() * step_scale, norm_bits)
    output[out_off + n] = if residual {
      dcv_clip23(output[out_off + n] + q)
    } else {
      dcv_clip23(q)
    }
    n += 1
  }
}
