// Moved to patented/audio_decode on 2026-12-08.
// Local CELP/ACELP DSP helpers for AMR-WB (copied from FFmpeg acelp_filters.c / celp_filters.c / acelp_vectors.c, LGPL-2.1-or-later).
// Copyright (c) 2008 Vladimir Voroshilov
///|
/// `ff_scalarproduct_float_c` / `dot_productf` (a and b may alias).
fn amr_dot(
  a : Array[Double],
  a_off : Int32,
  b : Array[Double],
  b_off : Int32,
  len : Int32,
) -> Double {
  let mut sum = 0.0
  for i = 0; i < len; i = i + 1 {
    sum = sum + a[a_off + i] * b[b_off + i]
  }
  sum
}

///|
/// `ff_weighted_vector_sumf`.
fn amr_weighted_vector_sum(
  out : Array[Double],
  out_off : Int32,
  a : Array[Double],
  a_off : Int32,
  b : Array[Double],
  b_off : Int32,
  wa : Double,
  wb : Double,
  len : Int32,
) -> Unit {
  for i = 0; i < len; i = i + 1 {
    out[out_off + i] = wa * a[a_off + i] + wb * b[b_off + i]
  }
}

///|
/// `ff_acelp_interpolatef` with explicit offsets: `src(k) = buf[src_off + k]`.
fn amr_acelp_interpolatef(
  out : Array[Double],
  out_off : Int32,
  buf : Array[Double],
  src_off : Int32,
  coeffs : FixedArray[Double],
  precision : Int32,
  frac_pos : Int32,
  filter_length : Int32,
  length : Int32,
) -> Unit {
  for n = 0; n < length; n = n + 1 {
    let mut idx = 0
    let mut v = 0.0
    let mut i = 0
    while i < filter_length {
      v = v + buf[src_off + n + i] * coeffs[idx + frac_pos]
      idx = idx + precision
      i = i + 1
      v = v + buf[src_off + n - i] * coeffs[idx - frac_pos]
    }
    out[out_off + n] = v
  }
}

///|
/// `ff_celp_circ_addf`.
fn amr_celp_circ_addf(
  out : Array[Double],
  out_off : Int32,
  src : Array[Double],
  src_off : Int32,
  lagged : Array[Double],
  lagged_off : Int32,
  lag : Int32,
  fac : Double,
  n : Int32,
) -> Unit {
  let mut k = 0
  while k < lag {
    out[out_off + k] = src[src_off + k] + fac * lagged[lagged_off + n + k - lag]
    k = k + 1
  }
  while k < n {
    out[out_off + k] = src[src_off + k] + fac * lagged[lagged_off + k - lag]
    k = k + 1
  }
}

///|
/// `ff_celp_lp_synthesis_filterf`: all-pole synthesis.  `out` may alias `buf`
/// at the same offset (tilt factor impulse response); history lives before
/// `out_off` src `buf`.
fn amr_celp_lp_synthesis_filterf(
  out : Array[Double],
  out_off : Int32,
  src : Array[Double],
  src_off : Int32,
  coeffs : Array[Double],
  buffer_length : Int32,
  filter_length : Int32,
) -> Unit {
  for n = 0; n < buffer_length; n = n + 1 {
    let mut v = src[src_off + n]
    for i = 1; i <= filter_length; i = i + 1 {
      v = v - coeffs[i - 1] * out[out_off + n - i]
    }
    out[out_off + n] = v
  }
}

///|
/// `ff_scale_vector_to_given_sum_of_squares`.
fn amr_scale_to_sum_of_squares(
  out : Array[Double],
  out_off : Int32,
  src : Array[Double],
  src_off : Int32,
  sum_of_squares : Double,
  n : Int32,
) -> Unit {
  let sp = amr_dot(src, src_off, src, src_off, n)
  let scale = if sp != 0.0 { (sum_of_squares / sp).sqrt() } else { 0.0 }
  for i = 0; i < n; i = i + 1 {
    out[out_off + i] = src[src_off + i] * scale
  }
}

///|
/// One order table lookup src `ff_amr_bit_reorder` format.
fn amr_unpack_words(
  table : FixedArray[Int32],
  data : Bytes,
) -> FixedArray[Int32] {
  let words = FixedArray::make(57, 0)
  let mut t = 0
  while table[t] != 0 {
    let field_size = table[t]
    let field_offset = table[t + 1]
    t = t + 2
    let mut field = 0
    for _b = 0; _b < field_size; _b = _b + 1 {
      let bit = table[t]
      t = t + 1
      field = field << 1
      field = field | ((data[bit >> 3].to_int() >> (bit & 7)) & 1)
    }
    words[field_offset >> 1] = field
  }
  words
}

///|
/// `ff_amr_set_fixed_gain`, with the C's float result: the expression is
/// evaluated in doubles and rounded to binary32 once, as the C assigns its
/// float result. (`exp2` is double in the C as well.)
fn amr_set_fixed_gain(
  fixed_gain_factor : Double,
  fixed_mean_energy : Double,
  prediction_error : Array[Double],
  energy_mean : Double,
  pred_table : FixedArray[Double],
) -> Double {
  let pred = pred_table[0] * prediction_error[0] +
    pred_table[1] * prediction_error[1] +
    pred_table[2] * prediction_error[2] +
    pred_table[3] * prediction_error[3]
  let denom = if fixed_mean_energy != 0.0 { fixed_mean_energy } else { 1.0 }
  let val = amr_f32(
    fixed_gain_factor *
    @math.pow(
      2.0,
      3.3219280948873623478703194294894 * (0.05 * (pred + energy_mean)),
    ) /
    denom.sqrt(),
  )
  prediction_error[0] = prediction_error[1]
  prediction_error[1] = prediction_error[2]
  prediction_error[2] = prediction_error[3]
  prediction_error[3] = 20.0 * @math.log10(fixed_gain_factor)
  val
}

// ---------------------------------------------------------------------------
// anti-sparseness
// ---------------------------------------------------------------------------

///|
/// `truncf`: round toward zero.
fn amr_trunc(v : Double) -> Double {
  if v >= 0.0 {
    v.floor()
  } else {
    v.ceil()
  }
}

///|
/// Round a double to binary32 precision: the rounding the C's `float`
/// arithmetic applies to the result of one operation (round to nearest,
/// ties to even).
fn amr_f32(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  let sign = bits & 0x8000000000000000UL
  let biased = ((bits >> 52) & 0x7FFUL).to_int()
  let frac = bits & 0x000FFFFFFFFFFFFFUL
  if biased == 0x7FF {
    return x
  }
  let e = biased - 1023
  if e < -126 {
    // below the binary32 range: a signed zero
    return sign.reinterpret_as_double()
  }
  let mant = frac >> 29
  let rem = frac & 0x1FFFFFFFUL
  let half = 0x10000000UL
  let mut m = mant | 0x800000UL
  if rem > half || (rem == half && (m & 1UL) == 1UL) {
    m += 1UL
  }
  let mut e2 = e
  if m == 0x1000000UL {
    m = m >> 1
    e2 += 1
  }
  (sign | ((e2 + 1023).to_uint64() << 52) | ((m & 0x7FFFFFUL) << 29)).reinterpret_as_double()
}
