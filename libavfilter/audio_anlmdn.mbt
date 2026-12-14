// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_anlmdn.c and
// the SSE distance kernel of libavfilter/x86/af_anlmdn.asm.
// Copyright (c) 2019 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-14: non-local means
// denoiser in single precision. Every operation runs in float; the patch
// distance follows the SSE kernel's four-lane accumulation and reduction
// order, the sliding cache the C loop. The window and cache start as the
// zeroed buffers the reference's frame pool hands out.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
#derive(Eq, Debug)
pub(all) enum AnlmdnOutput {
  Input
  Output
  Noise
}

///|
const ANLMDN_LUT_BITS : Int = 20

///|
const ANLMDN_LUT_SIZE : Int = 1 << ANLMDN_LUT_BITS

///|
/// Reduce broadband noise with non-local means. `patch` and `research`
/// are the patch and research durations in microseconds; `strength` and
/// `smooth` are the upstream floats. The whole PCM is processed in frames
/// of one patch diameter, as the reference's `activate` consumes them.
pub fn audio_anlmdn(
  samples : Array[Array[Double]],
  strength~ : Double = 0.00001,
  patch~ : Int64 = 2000L,
  research~ : Int64 = 6000L,
  smooth~ : Double = 11.0,
  output~ : AnlmdnOutput = Output,
  sample_rate~ : Int,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("anlmdn requires equally sized PCM planes")
  }
  guard sample_rate > 0 else { return Err("anlmdn needs a positive sample rate") }
  let k = @libavutil.av_rescale(patch, sample_rate.to_int64(), 1000000L).to_int()
  let s = @libavutil.av_rescale(research, sample_rate.to_int64(), 1000000L).to_int()
  guard k >= 1 && s >= 1 else { return Err("anlmdn durations are too short") }
  let zero : Float = Float::from_double(0.0)
  let one : Float = Float::from_double(1.0)
  let a = Float::from_double(strength)
  let m = Float::from_double(smooth)
  let lut_size = Float::from_double(ANLMDN_LUT_SIZE.to_double())
  let scale = Float::from_double(1.0 / smooth) * lut_size
  let weight_lut = Array::makei(
    ANLMDN_LUT_SIZE,
    i => @libavutil.av_expf(Float::from_double(-i.to_double()) / scale),
  )
  // sqrtf is exact in double, so the narrowing cannot round twice.
  let sw = Float::from_double(65536.0 / (4 * k + 2).to_double()) /
    Float::from_double(a.to_double().sqrt())
  let limit = if m < lut_size / scale { m } else { lut_size / scale }
  let h = 2 * k + 1
  let n = h + 2 * (k + s)
  let offset = n - h
  Ok(
    Array::makei(samples.length(), ch => {
      let input = samples[ch]
      let total = input.length()
      let src = Array::make(n, zero)
      let cache = Array::make(2 * s, zero)
      let dst = Array::make(total, zero)
      let f = (idx : Int) => src[idx + k]
      let mut at = 0
      while at < total {
        let count = if h < total - at { h } else { total - at }
        for i in 0..<offset {
          src[i] = src[i + h]
        }
        for i in 0..<count {
          src[offset + i] = Float::from_double(input[at + i])
        }
        for i in count..<h {
          src[offset + i] = zero
        }
        for i in s..<(count + s) {
          let mut p = zero
          let mut q = zero
          if i == s {
            let mut v = 0
            for j in (i - s)..=(i + s) {
              if j != i {
                cache[v] = anlmdn_distance(f, i, j, k)
                v += 1
              }
            }
          } else {
            anlmdn_cache(cache, 0, f, i - s, s, k, i)
            anlmdn_cache(cache, s, f, i + 1, s, k, i)
          }
          for j in 0..<(2 * s) {
            let mut distance = cache[j]
            if distance < zero {
              cache[j] = zero
              distance = zero
            }
            let mut w = distance * sw
            if w >= limit {
              continue
            }
            // The unsigned conversion of the reference truncates.
            w = weight_lut[(w * scale).to_int()]
            p = p + w * f(i - s + j + (if j >= s { 1 } else { 0 }))
            q = q + w
          }
          p = p + f(i)
          q = q + one
          dst[at + i - s] = match output {
            Input => f(i)
            Output => p / q
            Noise => f(i) - (p / q)
          }
        }
        at += count
      }
      Array::makei(total, i => dst[i].to_double())
    }),
  )
}

///|
/// `ff_compute_distance_ssd_sse`: the squared differences of the
/// `2 * k + 1` samples around `i` and `j` accumulate in four lanes by
/// index modulo four, the lanes reduce as `(l1 + l3) + (l0 + l2)`, and
/// the samples beyond the last full group of four follow one by one.
fn anlmdn_distance(f : (Int) -> Float, i : Int, j : Int, k : Int) -> Float {
  let total = 2 * k + 1
  let rest = total - (total & 3)
  let mut l0 : Float = Float::from_double(0.0)
  let mut l1 : Float = Float::from_double(0.0)
  let mut l2 : Float = Float::from_double(0.0)
  let mut l3 : Float = Float::from_double(0.0)
  let mut g = 0
  while g < rest {
    let mut d = f(i + g - k) - f(j + g - k)
    l0 = l0 + d * d
    d = f(i + g + 1 - k) - f(j + g + 1 - k)
    l1 = l1 + d * d
    d = f(i + g + 2 - k) - f(j + g + 2 - k)
    l2 = l2 + d * d
    d = f(i + g + 3 - k) - f(j + g + 3 - k)
    l3 = l3 + d * d
    g += 4
  }
  let mut acc = (l1 + l3) + (l0 + l2)
  for t in rest..<total {
    let d = f(i + t - k) - f(j + t - k)
    acc = acc + d * d
  }
  acc
}

///|
/// `compute_cache_c`: slide the patch at `i` by one sample for the
/// `s` research patches whose distances sit at `base`, dropping the
/// sample that left and adding the one that entered.
fn anlmdn_cache(
  cache : Array[Float],
  base : Int,
  f : (Int) -> Float,
  jj : Int,
  s : Int,
  k : Int,
  i : Int,
) -> Unit {
  let left = f(i - k - 1)
  let right = f(i + k)
  for v in 0..<s {
    let j = jj + v
    let out = f(j - k - 1)
    let inn = f(j + k)
    let d0 = left - out
    let d1 = right - inn
    cache[base + v] = cache[base + v] + (-(d0 * d0) + d1 * d1)
  }
}
