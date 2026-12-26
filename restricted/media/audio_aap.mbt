// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aap.c and
// aap_template.c.
// Copyright (c) 2023 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: an affine
// projection adaptive filter that learns to predict a desired signal from
// the input, in the single precision of the upstream float path or in
// double precision on request. The single precision path runs every
// operation in double and narrows the result to float; the FIR dot product
// follows the x86-64 FMA assembly, as in audio_anlms.mbt.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS, IN A PARTICULAR PURPOSE.

///|
/// Adapt `samples` towards `desired`, channel by channel: `order` is the
/// filter length, `projection` the number of past errors each update
/// projects out, `mu` the step size and `delta` the regularizer added to
/// the diagonal of the input correlation matrix. The state starts from
/// zero. `output` picks the signal returned; `Error` is the filter's
/// estimate, as upstream names it.
pub fn audio_aap(
  samples : Array[Array[Double]],
  desired : Array[Array[Double]],
  order~ : Int = 16,
  projection~ : Int = 2,
  mu~ : Double = 0.0001,
  delta~ : Double = 0.001,
  output~ : AudioNLMSOutput = Output,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("aap requires equally sized PCM planes")
  }
  guard samples.length() == desired.length() &&
    samples[0].length() == desired[0].length() else {
    return Err("aap needs as many desired channels and samples as input")
  }
  guard order >= 1 else { return Err("aap order must be positive") }
  guard projection >= 1 else { return Err("aap projection must be positive") }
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
  let length = projection + order
  // The options and the tolerance are stored as floats upstream, in both
  // precisions.
  let fmu = Float::from_double(mu).to_double()
  let fdelta = Float::from_double(delta).to_double()
  let ftol = Float::from_double(0.00001).to_double()
  let size = projection * projection
  Ok(
    Array::makei(samples.length(), ch => {
      let input = samples[ch]
      let want = desired[ch]
      let delay = Array::make(kernel * 2, 0.0)
      let coeffs = Array::make(kernel * 2, 0.0)
      let dcoeffs = Array::make(order, 0.0)
      let e = Array::make(projection * 2, 0.0)
      // The LU pivot order; `perm[projection]` counts the swaps. The
      // decomposition resets this at every sample. The physical row order
      // is NOT reset: upstream swaps row pointers in the channel-persistent
      // `tmpmp` array and never restores them.
      let perm = Array::make(projection + 1, 0)
      // The correlation matrix and its inverse, row `i` at `i * projection`.
      let tmpm = Array::make(size, 0.0)
      let itmpm = Array::make(size, 0.0)
      // The physical row of the correlation matrix for each logical row.
      // Persists across samples, as upstream's `tmpmp` does.
      let rows = Array::makei(projection, i => i)
      let x = Array::make(length * 2, 0.0)
      let w = Array::make(projection, 0.0)
      let tmp = Array::make(kernel, 0.0)
      // Cursor 0 walks the FIR delay line, 1 the errors, 2 the input.
      let mut offset0 = 0
      let mut offset1 = 0
      let mut offset2 = 0
      Array::makei(input.length(), n => {
        let src = r(input[n])
        let target = r(want[n])
        x[offset2 + length] = src
        x[offset2] = src
        delay[offset0 + order] = src
        delay[offset0] = src
        for i in 0..<order {
          tmp[i] = coeffs[order - offset0 + i]
        }
        let out = product(delay, tmp, kernel)
        offset0 -= 1
        if offset0 < 0 {
          offset0 = order - 1
        }
        let err = r(target - out)
        e[offset1] = err
        e[offset1 + projection] = err
        // The regularized correlation matrix of the last `order` samples.
        for i in 0..<projection {
          for j in i..<projection {
            let mut sum = 0.0
            for k in 0..<order {
              sum = r(sum + r(x[offset2 + i + k] * x[offset2 + j + k]))
            }
            tmpm[i * projection + j] = sum
            if i != j {
              tmpm[j * projection + i] = sum
            }
          }
          tmpm[i * projection + i] = r(tmpm[i * projection + i] + fdelta)
        }
        // LU decomposition with partial pivoting, in place. The pivot
        // order restarts from identity here, as upstream's lup_decompose
        // re-initializes `P` per sample; the physical row order persists.
        for i in 0..=projection {
          perm[i] = i
        }
        for i in 0..<projection {
          let mut max_a = 0.0
          let mut imax = i
          for k in i..<projection {
            let abs_a = tmpm[rows[k] * projection + i].abs()
            if abs_a > max_a {
              max_a = abs_a
              imax = k
            }
          }
          // Upstream ignores a singular matrix and still inverts it.
          if max_a < ftol {
            break
          }
          if imax != i {
            let swap = perm[i]
            perm[i] = perm[imax]
            perm[imax] = swap
            let swap_row = rows[i]
            rows[i] = rows[imax]
            rows[imax] = swap_row
            perm[projection] += 1
          }
          for j in (i + 1)..<projection {
            let row = rows[j] * projection
            tmpm[row + i] = r(tmpm[row + i] / tmpm[rows[i] * projection + i])
            for k in (i + 1)..<projection {
              tmpm[row + k] = r(tmpm[row + k] -
                r(tmpm[row + i] * tmpm[rows[i] * projection + k]))
            }
          }
        }
        {
          // The inverse, column by column, from the LU factors.
          for j in 0..<projection {
            for i in 0..<projection {
              let mut value = if perm[i] == j { 1.0 } else { 0.0 }
              for k in 0..<i {
                value = r(value -
                  r(tmpm[rows[i] * projection + k] * itmpm[k * projection + j]))
              }
              itmpm[i * projection + j] = value
            }
            let mut i = projection - 1
            while i >= 0 {
              let mut value = itmpm[i * projection + j]
              for k in (i + 1)..<projection {
                value = r(value -
                  r(tmpm[rows[i] * projection + k] * itmpm[k * projection + j]))
              }
              itmpm[i * projection + j] = r(value / tmpm[rows[i] * projection + i])
              i -= 1
            }
          }
          // The weights on the last `projection` errors, then on the taps.
          for i in 0..<projection {
            let mut sum = 0.0
            for j in 0..<projection {
              sum = r(sum + r(itmpm[i * projection + j] * e[j + offset1]))
            }
            w[i] = sum
          }
          for i in 0..<order {
            let mut sum = 0.0
            for j in 0..<projection {
              sum = r(sum + r(x[offset2 + i + j] * w[j]))
            }
            dcoeffs[i] = sum
          }
          for i in 0..<order {
            let updated = r(coeffs[i] + r(fmu * dcoeffs[i]))
            coeffs[i] = updated
            coeffs[i + order] = updated
          }
        }
        offset1 -= 1
        if offset1 < 0 {
          offset1 = projection - 1
        }
        offset2 -= 1
        if offset2 < 0 {
          offset2 = length - 1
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
test "aap with zero mu learns nothing and echoes the error" {
  let input = [Array::make(4, 0.5)]
  let want = [Array::make(4, 0.25)]
  let out = audio_aap(input, want, mu=0.0).unwrap()
  assert_eq(out[0], [0.25, 0.25, 0.25, 0.25])
  let noise = audio_aap(input, want, mu=0.0, output=Noise).unwrap()[0]
  assert_eq(noise, [0.5, 0.5, 0.5, 0.5])
}

///|
test "aap learns to predict a scaled copy of its input" {
  let input = [Array::makei(96, n => (n % 11 - 5).to_double() * 0.09)]
  let want = [input[0].map(v => v * 0.6)]
  let out = audio_aap(input, want, order=8, projection=2, mu=0.5).unwrap()[0]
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
test "aap rejects mismatched planes" {
  let input = [Array::make(4, 0.5)]
  let want = [Array::make(4, 0.25), Array::make(4, 0.25)]
  guard audio_aap(input, want) is Err(_) else { fail("expected an error") }
}
