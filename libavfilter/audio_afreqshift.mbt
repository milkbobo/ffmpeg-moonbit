// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_afreqshift.c,
// which also registers aphaseshift.
// MoonBit port by the project contributors, 2026-12-12: shift the spectrum
// through a Hilbert pair of all-pass cascades, in the single precision of
// the upstream float path or in double precision on request. The all-pass
// states start from zero, as they do for the first frame upstream.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Apply the filter: `order` sets the length of the two all-pass cascades
/// and `level` the output gain. `afreqshift` moves every frequency by
/// `shift` hertz, turning the I/Q pair by an angle that advances `shift`
/// times per second; with `phase_only` it is `aphaseshift`, which turns
/// the pair by the fixed angle `shift * pi`.
pub fn audio_afreqshift(
  samples : Array[Array[Double]],
  shift~ : Double = 0.0,
  level~ : Double = 1.0,
  order~ : Int = 8,
  phase_only~ : Bool = false,
  sample_rate~ : Int32,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("afreqshift requires equally sized PCM planes")
  }
  guard order >= 1 && order <= 16 else {
    return Err("afreqshift order must be between 1 and 16")
  }
  // The sections of each cascade; the coefficient table covers both.
  let count = order * 2
  let transition = 2.0 * 20.0 / sample_rate.to_double()
  let tan_k = @libavutil.av_tan((1.0 - transition * 2.0) * @math.PI / 4.0)
  let k = tan_k * tan_k
  let kksqrt = @libavutil.av_pow(1.0 - k * k, 0.25)
  let e = 0.5 * (1.0 - kksqrt) / (1.0 + kksqrt)
  let e2 = e * e
  let e4 = e2 * e2
  let q = e * (1.0 + e4 * (2.0 + e4 * (15.0 + 150.0 * e4)))
  let design_order = count * 2 + 1
  let coeffs : Array[Double] = Array::make(count, 0.0)
  for n in 0..<count {
    let idx = n / 2 + (n % 2) * count / 2
    coeffs[idx] = freqshift_coef(n, k, q, design_order)
  }
  let rate = sample_rate.to_double()
  if double_precision {
    Ok(
      samples.map(plane => {
        let state : Array[Double] = Array::make(count * 4, 0.0)
        Array::makei(plane.length(), n => {
          let (i, quad) = freqshift_pass_double(plane[n], coeffs, state, order)
          let theta = if phase_only {
            shift * @math.PI
          } else {
            2.0 * @math.PI * (shift * n.to_double() / rate % 1.0)
          }
          (i * @libavutil.av_cos(theta) - quad * @libavutil.av_sin(theta)) * level
        })
      }),
    )
  } else {
    let fcoeffs = coeffs.map(c => Float::from_double(c))
    let flevel = Float::from_double(level)
    let fts = Float::from_double(1.0 / rate)
    let fshift = Float::from_double(shift)
    // The fixed angle takes the float angle through the double cosine
    // and sine, narrowed back, as the upstream macro does.
    let static_theta = Float::from_double(shift * @math.PI)
    let static_cos = Float::from_double(@libavutil.av_cos(static_theta.to_double()))
    let static_sin = Float::from_double(@libavutil.av_sin(static_theta.to_double()))
    Ok(
      samples.map(plane => {
        let state : Array[Float] = Array::make(count * 4, 0.0)
        Array::makei(plane.length(), n => {
          let (i, quad) = freqshift_pass_float(Float::from_double(plane[n]), fcoeffs, state, order)
          let theta = if phase_only {
            static_theta
          } else {
            // The turn count is multiplied in float, then scaled in
            // double and narrowed, as the mixed-type expression upstream.
            Float::from_double(
              2.0 *
              @math.PI *
              (fshift * Float::from_double(n.to_double()) * fts % 1.0).to_double(),
            )
          }
          let (cos_theta, sin_theta) = if phase_only {
            (static_cos, static_sin)
          } else {
            (
              Float::from_double(@libavutil.av_cos(theta.to_double())),
              Float::from_double(@libavutil.av_sin(theta.to_double())),
            )
          }
          ((i * cos_theta - quad * sin_theta) * flevel).to_double()
        })
      }),
    )
  }
}

///|
/// One sample through both all-pass cascades: `span` sections each, the
/// second starting at coefficient `span`. I comes from the end of the
/// first cascade, Q from the output before the last input of the second.
/// The state holds the four upstream lines i1, o1, i2, o2, each `2 *
/// span` long.
fn freqshift_pass_double(
  src : Double,
  c : Array[Double],
  state : Array[Double],
  span : Int,
) -> (Double, Double) {
  let i1 = 0
  let o1 = span * 2
  let i2 = span * 4
  let o2 = span * 6
  let mut xn1 = src
  let mut xn2 = src
  for j in 0..<span {
    let v = c[j] * (xn1 + state[o2 + j]) - state[i2 + j]
    state[i2 + j] = state[i1 + j]
    state[i1 + j] = xn1
    state[o2 + j] = state[o1 + j]
    state[o1 + j] = v
    xn1 = v
  }
  for j in span..<(span * 2) {
    let v = c[j] * (xn2 + state[o2 + j]) - state[i2 + j]
    state[i2 + j] = state[i1 + j]
    state[i1 + j] = xn2
    state[o2 + j] = state[o1 + j]
    state[o1 + j] = v
    xn2 = v
  }
  ignore(xn2)
  (xn1, state[o2 + span * 2 - 1])
}

///|
/// The single precision twin of `freqshift_pass_double`.
fn freqshift_pass_float(
  src : Float,
  c : Array[Float],
  state : Array[Float],
  span : Int,
) -> (Float, Float) {
  let i1 = 0
  let o1 = span * 2
  let i2 = span * 4
  let o2 = span * 6
  let mut xn1 = src
  let mut xn2 = src
  for j in 0..<span {
    let v = c[j] * (xn1 + state[o2 + j]) - state[i2 + j]
    state[i2 + j] = state[i1 + j]
    state[i1 + j] = xn1
    state[o2 + j] = state[o1 + j]
    state[o1 + j] = v
    xn1 = v
  }
  for j in span..<(span * 2) {
    let v = c[j] * (xn2 + state[o2 + j]) - state[i2 + j]
    state[i2 + j] = state[i1 + j]
    state[i1 + j] = xn2
    state[o2 + j] = state[o1 + j]
    state[o1 + j] = v
    xn2 = v
  }
  (xn1, state[o2 + span * 2 - 1])
}

///|
fn freqshift_coef(n : Int, k : Double, q : Double, order : Int) -> Double {
  let c = (n + 1).to_double()
  let num = freqshift_acc_num(q, order, c) * @libavutil.av_pow(q, 0.25)
  let den = freqshift_acc_den(q, order, c) + 0.5
  let ww = num / den
  let wwsq = ww * ww
  let x = ((1.0 - wwsq * k) * (1.0 - wwsq / k)).sqrt() / (1.0 + wwsq)
  (1.0 - x) / (1.0 + x)
}

///|
/// Upstream's `ipowp`: `x` to the `n`-th power by squaring.
fn freqshift_ipowp(x : Double, n : Int64) -> Double {
  let mut z = 1.0
  let mut n = n
  let mut x = x
  while n != 0L {
    if (n & 1L) == 1L {
      z *= x
    }
    n = n >> 1
    x *= x
  }
  z
}

///|
/// The alternating numerator series, summed until a term underflows the
/// upstream's 0.00000000000000000000000000000000001 stop.
fn freqshift_acc_num(q : Double, order : Int, c : Double) -> Double {
  let mut i = 0L
  let mut j = 1.0
  let mut acc = 0.0
  while true {
    let mut term = freqshift_ipowp(q, i * (i + 1L))
    term *= @libavutil.av_sin((i * 2L + 1L).to_double() * c * @math.PI / order.to_double()) *
      j
    acc += term
    j = -j
    i += 1L
    if term.abs() <= 0.00000000000000000000000000000000001 {
      break
    }
  }
  acc
}

///|
fn freqshift_acc_den(q : Double, order : Int, c : Double) -> Double {
  let mut i = 1L
  let mut j = -1.0
  let mut acc = 0.0
  while true {
    let mut term = freqshift_ipowp(q, i * i)
    term *= @libavutil.av_cos(i.to_double() * 2.0 * c * @math.PI / order.to_double()) * j
    acc += term
    j = -j
    i += 1L
    if term.abs() <= 0.00000000000000000000000000000000001 {
      break
    }
  }
  acc
}

///|
test "afreqshift with zero level silences the input" {
  let input = [Array::make(8, 0.5), Array::make(8, -0.5)]
  let out = audio_afreqshift(input, sample_rate=8000, level=0.0).unwrap()
  assert_eq(out[0], Array::make(8, 0.0))
  let double = audio_afreqshift(input, sample_rate=8000, level=0.0, double_precision=true).unwrap()
  assert_eq(double[1], Array::make(8, 0.0))
}

///|
test "afreqshift rejects an out of range order" {
  let input = [Array::make(2, 0.0)]
  guard audio_afreqshift(input, sample_rate=8000, order=0) is Err(_) else {
    fail("expected the order range error")
  }
}


