// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Float DSP helpers of the WMA Voice decoder: the CELP filters of FFmpeg's
/// `celp_filters.c` / `acelp_filters.c` / `acelp_vectors.c` and the scalar
/// product of `float_scalarproduct.c`, with the C operation order.
/// Copyright (c) 2008 Vladimir Voroshilov

///|
/// `ff_scalarproduct_float_c`.
fn wmavoice_dot(
  a : Array[Float],
  a_off : Int32,
  b : Array[Float],
  b_off : Int32,
  len : Int32,
) -> Float {
  let mut p : Float = 0.0
  for i in 0..<len {
    p = p + a[a_off + i] * b[b_off + i]
  }
  p
}

///|
/// `ff_acelp_interpolatef`.
fn wmavoice_interpolatef(
  out : Array[Float],
  out_off : Int32,
  input : Array[Float],
  input_off : Int32,
  coeffs : Array[Float],
  precision : Int32,
  fraction : Int32,
  filter_length : Int32,
  length : Int32,
) -> Unit {
  for n in 0..<length {
    let mut idx = 0
    let mut value : Float = 0.0
    let mut i = 0
    while i < filter_length {
      value = value + input[input_off + n + i] * coeffs[idx + fraction]
      idx += precision
      i += 1
      value = value + input[input_off + n - i] * coeffs[idx - fraction]
    }
    out[out_off + n] = value
  }
}

///|
/// `ff_weighted_vector_sumf`.
fn wmavoice_weighted_vector_sum(
  out : Array[Float],
  out_off : Int32,
  a : Array[Float],
  a_off : Int32,
  b : Array[Float],
  b_off : Int32,
  wa : Float,
  wb : Float,
  len : Int32,
) -> Unit {
  for i in 0..<len {
    out[out_off + i] = a[a_off + i] * wa + b[b_off + i] * wb
  }
}

///|
/// `ff_celp_lp_synthesis_filterf`.
fn wmavoice_lp_synthesis_filterf(
  out : Array[Float],
  out_off : Int32,
  src : Array[Float],
  src_off : Int32,
  coeffs : Array[Float],
  buffer_length : Int32,
  filter_length : Int32,
) -> Unit {
  let a = coeffs[0]
  let b = coeffs[1] - coeffs[0] * coeffs[0]
  let c = coeffs[2] - coeffs[1] * coeffs[0] - coeffs[0] * b
  let mut old0 = out[out_off - 4]
  let mut old1 = out[out_off - 3]
  let mut old2 = out[out_off - 2]
  let mut old3 = out[out_off - 1]
  let mut n = 0
  while n <= buffer_length - 4 {
    let mut out0 = src[src_off + n]
    let mut out1 = src[src_off + n + 1]
    let mut out2 = src[src_off + n + 2]
    let mut out3 = src[src_off + n + 3]
    out0 = out0 - coeffs[2] * old1
    out1 = out1 - coeffs[2] * old2
    out2 = out2 - coeffs[2] * old3
    out0 = out0 - coeffs[1] * old2
    out1 = out1 - coeffs[1] * old3
    out0 = out0 - coeffs[0] * old3
    let mut val = coeffs[3]
    out0 = out0 - val * old0
    out1 = out1 - val * old1
    out2 = out2 - val * old2
    out3 = out3 - val * old3
    let mut i = 5
    while i < filter_length {
      old3 = out[out_off + n - i]
      val = coeffs[i - 1]
      out0 = out0 - val * old3
      out1 = out1 - val * old0
      out2 = out2 - val * old1
      out3 = out3 - val * old2
      old2 = out[out_off + n - i - 1]
      val = coeffs[i]
      out0 = out0 - val * old2
      out1 = out1 - val * old3
      out2 = out2 - val * old0
      out3 = out3 - val * old1
      let swap = old0
      old0 = old2
      old2 = swap
      old1 = old3
      i += 2
    }
    let tmp0 = out0
    let tmp1 = out1
    let tmp2 = out2
    out3 = out3 - a * tmp2
    out2 = out2 - a * tmp1
    out1 = out1 - a * tmp0
    out3 = out3 - b * tmp1
    out2 = out2 - b * tmp0
    out3 = out3 - c * tmp0
    out[out_off + n] = out0
    out[out_off + n + 1] = out1
    out[out_off + n + 2] = out2
    out[out_off + n + 3] = out3
    old0 = out0
    old1 = out1
    old2 = out2
    old3 = out3
    n += 4
  }
  while n < buffer_length {
    let mut value = src[src_off + n]
    for i in 1..<=filter_length {
      value = value - coeffs[i - 1] * out[out_off + n - i]
    }
    out[out_off + n] = value
    n += 1
  }
}

///|
/// `ff_celp_lp_zero_synthesis_filterf`.
fn wmavoice_lp_zero_synthesis_filterf(
  out : Array[Float],
  out_off : Int32,
  src : Array[Float],
  src_off : Int32,
  coeffs : Array[Float],
  buffer_length : Int32,
  filter_length : Int32,
) -> Unit {
  for n in 0..<buffer_length {
    let mut value = src[src_off + n]
    for i in 1..<=filter_length {
      value = value + coeffs[i - 1] * src[src_off + n - i]
    }
    out[out_off + n] = value
  }
}

///|
/// `ff_tilt_compensation`.
fn wmavoice_tilt_compensation(
  samples : Array[Float],
  off : Int32,
  tilt : Float,
  size : Int32,
) -> Unit {
  let mem : Float = 0.0
  let mut i = size - 1
  while i > 0 {
    samples[off + i] = samples[off + i] - tilt * samples[off + i - 1]
    i -= 1
  }
  samples[off] = samples[off] - tilt * mem
}

///|
/// `ff_acelp_apply_order_2_transfer_function`.
fn wmavoice_apply_order_2(
  out : Array[Float],
  out_off : Int32,
  zeros : FixedArray[Float],
  poles : FixedArray[Float],
  gain : Float,
  mem : Array[Float],
  size : Int32,
) -> Unit {
  for i in 0..<size {
    let tmp = gain * out[out_off + i] - poles[0] * mem[0] - poles[1] * mem[1]
    out[out_off + i] = tmp + zeros[0] * mem[0] + zeros[1] * mem[1]
    mem[1] = mem[0]
    mem[0] = tmp
  }
}
