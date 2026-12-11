// ATRAC family shared pieces ported on 2026-12-10 from FFmpeg n9.0.3
// libavcodec/atrac.c.
// Copyright (c) 2006-2013 Maxim Poliakovski and (c) 2006-2008 Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Everything here runs in float32 with independent mul/add rounding — the
/// C has no SIMD path for these helpers, so a straight scalar transcription
/// is bit-stable.

///|
/// `pow(2.0, e)` in double, rounded once to float32.
fn atrac_pow2_f32(e : Double) -> Float {
  Float::from_double(@math.pow(2.0, e))
}

///|
/// `ff_atrac_sf_table[64]`: `pow(2.0, (i - 15) / 3.0)` stored as float.
let atrac_sf_table : Array[Float] = Array::makei(64, fn(i : Int32) -> Float {
  atrac_pow2_f32((i - 15).to_double() / 3.0)
})

///|
let atrac_gain_levels : Array[Float] = Array::makei(16, i => {
  atrac_pow2_f32((4 - i).to_double())
})

///|
let atrac_gain_steps : Array[Float] = Array::makei(31, i => {
  atrac_pow2_f32((15 - i).to_double() / 8.0)
})

///|
/// ATRAC3's 256-sample overlap and eight-sample gain transitions.
fn atrac_gain_overlap(
  input : Array[Float],
  overlap : Array[Float],
  offset : Int32,
  current : Array[(Int32, Int32)],
  next : Array[(Int32, Int32)],
  output : Array[Float],
) -> Unit {
  let scale = match next.get(0) {
    Some((_, level)) => atrac_gain_levels[level]
    None => 1.0
  }
  let mut i = 0
  for p in 0..<current.length() {
    let (location, level) = current[p]
    let end = location * 8
    let mut gain = atrac_gain_levels[level]
    let next_level = match current.get(p + 1) {
      Some((_, code)) => code
      None => 4
    }
    let step = atrac_gain_steps[next_level - level + 15]
    while i < end {
      output[offset + i] = (input[i] * scale + overlap[offset + i]) * gain
      i += 1
    }
    while i < end + 8 {
      output[offset + i] = (input[i] * scale + overlap[offset + i]) * gain
      gain *= step
      i += 1
    }
  }
  while i < 256 {
    output[offset + i] = input[i] * scale + overlap[offset + i]
    i += 1
  }
  for j in 0..<256 {
    overlap[offset + j] = input[256 + j]
  }
}

///|
/// `qmf_48tap_half[24]` (atrac.c).
let atrac_qmf_48tap_half : Array[Float] = [
  -0.00001461907, -0.00009205479, -0.000056157569, 0.00030117269, 0.0002422519, -0.00085293897,
  -0.0005205574, 0.0020340169, 0.00078333891, -0.0042153862, -0.00075614988, 0.0078402944,
  -0.000061169922, -0.01344162, 0.0024626821, 0.021736089, -0.007801671, -0.034090221,
  0.01880949, 0.054326009, -0.043596379, -0.099384367, 0.13207909, 0.46424159,
]

///|
/// `qmf_window[48]`: the half filter doubled and mirrored.
let atrac_qmf_window : Array[Float] = Array::makei(48, fn(i : Int32) -> Float {
  let half = atrac_qmf_48tap_half[if i < 24 { i } else { 47 - i }]
  // C: `float s = qmf_48tap_half[i % 24] * 2.0f` — float32 multiply
  Float::from_double(half.to_double() * 2.0)
})

///|
/// `ff_atrac_iqmf` (atrac.c): quadrature mirror synthesis filter. All
/// arithmetic is float32 with the C's accumulation order (`s1`/`s2` walk
/// the 48-tap window in even/odd pairs); `temp` must hold `46 + 2*nIn`
/// floats.
fn atrac_iqmf(
  inlo : Array[Float],
  inhi : Array[Float],
  lo_off : Int32,
  hi_off : Int32,
  nIn : Int32,
  pOut : Array[Float],
  out_off : Int32,
  delayBuf : Array[Float],
  delay_off : Int32,
  temp : Array[Float],
) -> Unit {
  for i in 0..<46 {
    temp[i] = delayBuf[delay_off + i]
  }
  let p3 = 46
  // loop1: interleave sum/difference pairs
  let mut i = 0
  while i < nIn {
    temp[p3 + 2 * i] = inlo[lo_off + i] + inhi[hi_off + i]
    temp[p3 + 2 * i + 1] = inlo[lo_off + i] - inhi[hi_off + i]
    temp[p3 + 2 * i + 2] = inlo[lo_off + i + 1] + inhi[hi_off + i + 1]
    temp[p3 + 2 * i + 3] = inlo[lo_off + i + 1] - inhi[hi_off + i + 1]
    i += 2
  }
  // loop2: 48-tap convolution, two interleaved accumulators
  let mut p1 = 0
  let mut out = out_off
  for _ in 0..<nIn {
    let mut s1 : Float = 0.0
    let mut s2 : Float = 0.0
    let mut k = 0
    while k < 48 {
      s1 = s1 + temp[p1 + k] * atrac_qmf_window[k]
      s2 = s2 + temp[p1 + k + 1] * atrac_qmf_window[k + 1]
      k += 2
    }
    pOut[out] = s2
    pOut[out + 1] = s1
    p1 += 2
    out += 2
  }
  // Update the delay buffer.
  for i in 0..<46 {
    delayBuf[delay_off + i] = temp[nIn * 2 + i]
  }
}
