// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_arls.c and
// arls_template.c.
// Copyright (c) 2023 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: a recursive least
// squares adaptive filter that learns to predict a desired signal from the
// input, in the single precision of the upstream float path or in double
// precision on request. The single precision path runs every operation in
// double and narrows the result to float; the FIR dot product follows the
// x86-64 FMA assembly, as in audio_anlms.mbt.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Adapt `samples` towards `desired`, channel by channel: `order` is the
/// filter length, `lambda` the forgetting factor of the covariance update
/// and `delta` the diagonal the covariance starts from. The state starts
/// from zero. `output` picks the signal returned; `Error` is the filter's
/// estimate, as upstream names it.
pub fn audio_arls(
  samples : Array[Array[Double]],
  desired : Array[Array[Double]],
  order~ : Int = 16,
  lambda~ : Double = 1.0,
  delta~ : Double = 2.0,
  output~ : AudioNLMSOutput = Output,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("arls requires equally sized PCM planes")
  }
  guard samples.length() == desired.length() &&
    samples[0].length() == desired[0].length() else {
    return Err("arls needs as many desired channels and samples as input")
  }
  guard order >= 1 else { return Err("arls order must be positive") }
  let single = !double_precision
  // Narrowing to float after every operation; a no-op in double precision.
  let r : (Double) -> Double = (x : Double) => if single { Float::from_double(x).to_double() } else { x }
  let product = if single {
      (x : Array[Double], y : Array[Double], length : Int) =>
      anlms_product_float(x, y, length, r)
    } else {
      (x : Array[Double], y : Array[Double], length : Int) =>
      anlms_product_double(x, y, length, r)
    }
  let kernel = (order + 15) / 16 * 16
  // The options live as floats upstream in both precisions.
  let flambda = Float::from_double(lambda).to_double()
  let fdelta = Float::from_double(delta).to_double()
  let half = r(0.5)
  let one = r(1.0)
  let zero = r(0.0)
  Ok(
    Array::makei(samples.length(), ch => {
      let input = samples[ch]
      let want = desired[ch]
      let delay = Array::make(kernel * 2, 0.0)
      let coeffs = Array::make(kernel * 2, 0.0)
      let gains = Array::make(order, 0.0)
      let u = Array::make(order, 0.0)
      let tmp = Array::make(order, 0.0)
      // The inverse covariance and its scratch, row `i` at `i * kernel`.
      let p = Array::make(kernel * kernel, 0.0)
      let dp = Array::make(kernel * kernel, 0.0)
      for i in 0..<order {
        p[i * kernel + i] = fdelta
      }
      let t = Array::make(kernel, 0.0)
      // The FIR cursor starts at the end of the kernel block and walks
      // down into the order window, as upstream initializes it.
      let mut offset = kernel - 1
      Array::makei(input.length(), n => {
        let src = r(input[n])
        let target = r(want[n])
        delay[offset + order] = src
        delay[offset] = src
        // The rotated coefficient window; upstream reads before the
        // buffer on the first samples when order < kernel_size, which
        // lands on fresh zero pages, so the entries read as zero here.
        let base = order - offset
        for i in 0..<order {
          let idx = base + i
          t[i] = if idx < 0 { 0.0 } else { coeffs[idx] }
        }
        let out = product(delay, t, kernel)
        let err = r(target - out)
        // The covariance row sums and the recursive gain denominator.
        let mut g = flambda
        for i in 0..<order {
          let row = i * kernel
          u[i] = zero
          for k in 0..<order {
            u[i] = r(u[i] + r(p[row + k] * delay[offset + k]))
          }
          g = r(g + r(u[i] * delay[offset + i]))
        }
        g = r(one / g)
        for i in 0..<order {
          let row = i * kernel
          gains[i] = r(u[i] * g)
          let updated = r(coeffs[i] + r(gains[i] * err))
          coeffs[i] = updated
          coeffs[i + order] = updated
          tmp[i] = zero
          for k in 0..<order {
            tmp[i] = r(tmp[i] + r(p[row + k] * delay[offset + k]))
          }
        }
        for i in 0..<order {
          let row = i * kernel
          for k in 0..<order {
            dp[row + k] = r(gains[i] * tmp[k])
          }
        }
        // Symmetric covariance update against the transposed scratch.
        for i in 0..<order {
          let row = i * kernel
          for k in 0..<order {
            p[row + k] = r(r(p[row + k] -
              r(r(dp[row + k] + dp[k * kernel + i]) * half)) * flambda)
          }
        }
        offset -= 1
        if offset < 0 {
          offset = order - 1
        }
        match output {
          Input => src
          Desired => target
          Output => r(target - out)
          Noise => r(src - out)
          Error => out
        }
      })
    }),
  )
}

///|
test "arls input and desired modes pass their signals through" {
  let input = [Array::make(4, 0.5)]
  let want = [Array::make(4, 0.25)]
  let out = audio_arls(input, want, output=Desired).unwrap()
  assert_eq(out[0], [0.25, 0.25, 0.25, 0.25])
  let thru = audio_arls(input, want, output=Input).unwrap()[0]
  assert_eq(thru, [0.5, 0.5, 0.5, 0.5])
}

///|
test "arls learns to predict a scaled copy of its input" {
  let input = [Array::makei(96, n => (n % 11 - 5).to_double() * 0.09)]
  let want = [input[0].map(v => v * 0.6)]
  let out = audio_arls(input, want, order=8, lambda=0.99).unwrap()[0]
  let mut early = 0.0
  let mut late = 0.0
  for n in 0..<96 {
    if n < 24 {
      early += out[n].abs()
    } else if n >= 48 {
      late += out[n].abs()
    }
  }
  // Per sample, the second half errs far less than the first.
  assert_true(late < early * 0.5)
}

///|
test "arls rejects mismatched planes" {
  let input = [Array::make(4, 0.5)]
  let want = [Array::make(4, 0.25), Array::make(4, 0.25)]
  guard audio_arls(input, want) is Err(_) else { fail("expected an error") }
}
