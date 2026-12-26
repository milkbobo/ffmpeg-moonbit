// Moved to the restricted opusdsp_v128 package on 2026-12-08.
///|
/// SIMD (`@v128`) versions of Opus CELT synthesis DSP kernels
/// (`libavcodec/opus/dsp.c`: `opus_postfilter`, plus the 60-sample CELT
/// `vector_fmul_window` overlap), against `libavcodec/x86/opusdsp.asm`
/// (SSE / FMA3) and `libavutil/x86/float_dsp.asm`.
/// Copyright 2006 Loren Merritt
///
/// The scalar port is `opus_celt_filter_stationary` and `opus_celt_overlap`
/// in `libavcodec/opus_celt_synthesis.mbt`. Both preserve the exact unfused
/// `Float` evaluation order so the outputs are bit-identical to the scalar
/// paths.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn opv_load4(a : Array[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
#cfg(any(target="native", target="wasm"))
fn opv_store4(a : Array[Float], at : Int32, v : V128) -> Unit {
  a[at] = @simd.f32x4_extract_lane(v, 0)
  a[at + 1] = @simd.f32x4_extract_lane(v, 1)
  a[at + 2] = @simd.f32x4_extract_lane(v, 2)
  a[at + 3] = @simd.f32x4_extract_lane(v, 3)
}

///|
/// `opus_postfilter`: 5-tap stationary comb filter on `data[offset..]`.
/// Requires `period >= 6` for 4-wide non-overlapping read/write (CELT's
/// minimum period is 15; smaller periods fall back to the scalar tail).
#cfg(any(target="native", target="wasm"))
pub fn opus_postfilter_v128(
  data : Array[Float],
  offset : Int32,
  period : Int32,
  g0 : Float,
  g1 : Float,
  g2 : Float,
  length : Int32,
) -> Unit {
  let mut i = 0
  if period >= 6 {
    let vg0 = @simd.f32x4_splat(g0)
    let vg1 = @simd.f32x4_splat(g1)
    let vg2 = @simd.f32x4_splat(g2)
    while i + 4 <= length {
      let p = offset + i - period
      let x4 = opv_load4(data, p - 2)
      let x3 = opv_load4(data, p - 1)
      let x2 = opv_load4(data, p)
      let x1 = opv_load4(data, p + 1)
      let x0 = opv_load4(data, p + 2)
      let cur = opv_load4(data, offset + i)
      let t0 = @simd.f32x4_mul(vg0, x2)
      let t1 = @simd.f32x4_mul(vg1, @simd.f32x4_add(x1, x3))
      let t2 = @simd.f32x4_mul(vg2, @simd.f32x4_add(x0, x4))
      let sum = @simd.f32x4_add(@simd.f32x4_add(t0, t1), t2)
      opv_store4(data, offset + i, @simd.f32x4_add(cur, sum))
      i = i + 4
    }
  }
  while i < length {
    let p = offset + i - period
    data[offset + i] += g0 * data[p] +
      g1 * (data[p + 1] + data[p - 1]) +
      g2 * (data[p + 2] + data[p - 2])
    i = i + 1
  }
}

///|
/// `opus_celt_overlap`: 60-pair in-place `vector_fmul_window` on `Float`
/// (`buffer[offset .. offset + 120)` with `win[8 .. 128)`).
#cfg(any(target="native", target="wasm"))
pub fn opus_celt_overlap_v128(
  buffer : Array[Float],
  offset : Int32,
  window_padded : FixedArray[Float],
) -> Unit {
  let mut i = 0
  while i < 60 {
    let j = 59 - i
    let a = opv_load4(buffer, offset + i)
    let b = @simd.f32x4_const(
      buffer[offset + 60 + j],
      buffer[offset + 60 + j - 1],
      buffer[offset + 60 + j - 2],
      buffer[offset + 60 + j - 3],
    )
    let wi = @simd.f32x4_const(
      window_padded[8 + i],
      window_padded[8 + i + 1],
      window_padded[8 + i + 2],
      window_padded[8 + i + 3],
    )
    let wj = @simd.f32x4_const(
      window_padded[68 + j],
      window_padded[68 + j - 1],
      window_padded[68 + j - 2],
      window_padded[68 + j - 3],
    )
    let lo = @simd.f32x4_sub(@simd.f32x4_mul(a, wj), @simd.f32x4_mul(b, wi))
    let hi = @simd.f32x4_add(@simd.f32x4_mul(a, wi), @simd.f32x4_mul(b, wj))
    opv_store4(buffer, offset + i, lo)
    buffer[offset + 60 + j] = @simd.f32x4_extract_lane(hi, 0)
    buffer[offset + 60 + j - 1] = @simd.f32x4_extract_lane(hi, 1)
    buffer[offset + 60 + j - 2] = @simd.f32x4_extract_lane(hi, 2)
    buffer[offset + 60 + j - 3] = @simd.f32x4_extract_lane(hi, 3)
    i = i + 4
  }
}

///|
/// Deterministic `lrintf` matching `opus_enc_rintf`: double-precision magic
/// addition round-to-nearest-even.
#cfg(any(target="native", target="wasm"))
fn opv_rintf(x : Float) -> Int32 {
  let d = x.to_double()
  let r = d + 6755399441055744.0 - 6755399441055744.0
  r.to_int()
}

///|
/// `ppp_pvq_search_c` (`libavcodec/x86/celt_pvq_search.asm`):
/// Opus CELT encoder PVQ pulse search, bit-exact against `opus_enc_pvq_search2`
/// in `libavcodec/opus_enc_bands.mbt`.
///
/// Vectorises:
///   - initial `|x|` sum & scaled quantization (`f32x4_abs`, `f32x4_mul`,
///     `f64x2` round-to-nearest-even), preserving exact scalar float summation
///     order for `res` and `xy_norm`;
///   - inner greedy search (`f32x4` candidate evaluation + `i32x4_bitmask`
///     early skip over 4-element blocks where no lane improves the ratio).
#cfg(any(target="native", target="wasm"))
pub fn opus_celt_pvq_search_v128(
  x : Array[Float],
  x_off : Int32,
  y : Array[Int32],
  k0 : Int32,
  n : Int32,
) -> Float {
  let mut k = k0
  let mut res : Float = 0.0
  let mut i = 0
  while i + 4 <= n {
    let ax = @simd.f32x4_abs(opv_load4(x, x_off + i))
    res += @simd.f32x4_extract_lane(ax, 0)
    res += @simd.f32x4_extract_lane(ax, 1)
    res += @simd.f32x4_extract_lane(ax, 2)
    res += @simd.f32x4_extract_lane(ax, 3)
    i = i + 4
  }
  while i < n {
    res += x[x_off + i].abs()
    i = i + 1
  }
  let scale : Float = Float::from_int(k) / (res + 1.1920928955078125e-7)
  let vscale = @simd.f32x4_splat(scale)
  let vmagic = @simd.f64x2_splat(6755399441055744.0)
  let mut y_norm : Int32 = 0
  let mut xy_norm : Float = 0.0
  i = 0
  while i + 4 <= n {
    let vx = opv_load4(x, x_off + i)
    let vs = @simd.f32x4_mul(vscale, vx)
    let d01 = @simd.f64x2_const(
      @simd.f32x4_extract_lane(vs, 0).to_double(),
      @simd.f32x4_extract_lane(vs, 1).to_double(),
    )
    let d23 = @simd.f64x2_const(
      @simd.f32x4_extract_lane(vs, 2).to_double(),
      @simd.f32x4_extract_lane(vs, 3).to_double(),
    )
    let r01 = @simd.f64x2_sub(@simd.f64x2_add(d01, vmagic), vmagic)
    let r23 = @simd.f64x2_sub(@simd.f64x2_add(d23, vmagic), vmagic)
    let y0 = @simd.f64x2_extract_lane(r01, 0).to_int()
    let y1 = @simd.f64x2_extract_lane(r01, 1).to_int()
    let y2 = @simd.f64x2_extract_lane(r23, 0).to_int()
    let y3 = @simd.f64x2_extract_lane(r23, 1).to_int()
    y[i] = y0
    y[i + 1] = y1
    y[i + 2] = y2
    y[i + 3] = y3
    let vy = @simd.i32x4_const(
      y0.reinterpret_as_uint(),
      y1.reinterpret_as_uint(),
      y2.reinterpret_as_uint(),
      y3.reinterpret_as_uint(),
    )
    let vy2 = @simd.i32x4_mul(vy, vy)
    let vya = @simd.i32x4_abs(vy)
    let vxy = @simd.f32x4_mul(@simd.f32x4_convert_i32x4_s(vy), vx)
    y_norm += @simd.i32x4_extract_lane(vy2, 0).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vy2, 1).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vy2, 2).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vy2, 3).reinterpret_as_int()
    k -= @simd.i32x4_extract_lane(vya, 0).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vya, 1).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vya, 2).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vya, 3).reinterpret_as_int()
    xy_norm += @simd.f32x4_extract_lane(vxy, 0)
    xy_norm += @simd.f32x4_extract_lane(vxy, 1)
    xy_norm += @simd.f32x4_extract_lane(vxy, 2)
    xy_norm += @simd.f32x4_extract_lane(vxy, 3)
    i = i + 4
  }
  while i < n {
    let yi = opv_rintf(scale * x[x_off + i])
    y[i] = yi
    y_norm += yi * yi
    xy_norm += Float::from_int(yi) * x[x_off + i]
    k -= yi.abs()
    i = i + 1
  }
  let vzero = @simd.i32x4_splat(0U)
  while k != 0 {
    let mut max_idx = 0
    let phase = if k > 0 { 1 } else { -1 }
    let mut max_num : Float = 0.0
    let mut max_den : Float = 1.0
    y_norm += 1
    let v_ynorm = @simd.i32x4_splat(y_norm.reinterpret_as_uint())
    let v_2phase = @simd.i32x4_splat((2 * phase).reinterpret_as_uint())
    let v_xynorm = @simd.f32x4_splat(xy_norm)
    let v_fphase = @simd.f32x4_splat(Float::from_int(phase))
    let mut v_max_num = @simd.f32x4_splat(max_num)
    let mut v_max_den = @simd.f32x4_splat(max_den)
    let neg_phase = phase < 0
    i = 0
    while i + 4 <= n {
      let vy = @simd.i32x4_const(
        y[i].reinterpret_as_uint(),
        y[i + 1].reinterpret_as_uint(),
        y[i + 2].reinterpret_as_uint(),
        y[i + 3].reinterpret_as_uint(),
      )
      let y_new_i = @simd.i32x4_add(
        v_ynorm,
        @simd.i32x4_mul(v_2phase, @simd.i32x4_abs(vy)),
      )
      let y_new_f = @simd.f32x4_convert_i32x4_s(y_new_i)
      let ax = @simd.f32x4_abs(opv_load4(x, x_off + i))
      let xy_new0 = @simd.f32x4_add(v_xynorm, @simd.f32x4_mul(v_fphase, ax))
      let xy_new = @simd.f32x4_mul(xy_new0, xy_new0)
      let mut better = @simd.f32x4_gt(
        @simd.f32x4_mul(v_max_den, xy_new),
        @simd.f32x4_mul(y_new_f, v_max_num),
      )
      if neg_phase {
        better = @simd.v128_and_(better, @simd.i32x4_ne(vy, vzero))
      }
      if @simd.i32x4_bitmask(better) != 0 {
        for l = 0; l < 4; l = l + 1 {
          let yl = y[i + l]
          if !neg_phase || yl != 0 {
            let yn_f = @simd.f32x4_extract_lane(y_new_f, l)
            let xn = @simd.f32x4_extract_lane(xy_new, l)
            if max_den * xn > yn_f * max_num {
              max_den = yn_f
              max_num = xn
              max_idx = i + l
              v_max_num = @simd.f32x4_splat(max_num)
              v_max_den = @simd.f32x4_splat(max_den)
            }
          }
        }
      }
      i = i + 4
    }
    while i < n {
      let ca = !neg_phase || y[i] != 0
      let y_new = y_norm + 2 * phase * y[i].abs()
      let mut xy_new : Float = xy_norm + Float::from_int(phase) * x[x_off + i].abs()
      xy_new = xy_new * xy_new
      if ca && max_den * xy_new > Float::from_int(y_new) * max_num {
        max_den = Float::from_int(y_new)
        max_num = xy_new
        max_idx = i
      }
      i = i + 1
    }
    k -= phase
    let sign = if x[x_off + max_idx] > 0.0 {
      1
    } else if x[x_off + max_idx] < 0.0 {
      -1
    } else {
      0
    }
    let effective = phase * sign
    xy_norm += Float::from_int(effective) * x[x_off + max_idx]
    y_norm += 2 * effective * y[max_idx]
    y[max_idx] += effective
  }
  Float::from_int(y_norm)
}
