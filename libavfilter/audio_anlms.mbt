// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_anlms.c and
// anlms_template.c. af_anlms.c also registers anlmf.
// Copyright (c) 2019 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: a normalized
// least-mean-squares (or least-mean-fourth) adaptive filter that learns
// to predict a desired signal from the input, in the single precision of
// the upstream float path or in double precision on request. The single
// precision path runs every operation in double and narrows the result
// to float. The dot products and the coefficient update follow the AVX and
// FMA assembly upstream picks on x86-64: fused multiply-adds, and lanes
// accumulated separately before one final reduction. There is no fused
// multiply-add in WebAssembly, so it is computed in software.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// What the filter outputs.
pub(all) enum AudioNLMSOutput {
  Input
  Desired
  Output
  Noise
  Error
}

///|
/// Adapt `samples` towards `desired`, channel by channel: `order` is the
/// filter length, `mu` the step size, `eps` the normalizer floor and
/// `leakage` the coefficient leak. With `fourth` the weight update uses
/// the error cubed (`anlmf`) instead of the error (`anlms`). The delay
/// line and coefficients start from zero.
pub fn audio_anlms(
  samples : Array[Array[Double]],
  desired : Array[Array[Double]],
  order~ : Int = 256,
  mu~ : Double = 0.75,
  eps~ : Double = 1.0,
  leakage~ : Double = 0.0,
  output~ : AudioNLMSOutput = Output,
  fourth~ : Bool = false,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("anlms requires equally sized PCM planes")
  }
  guard samples.length() == desired.length() &&
    samples[0].length() == desired[0].length() else {
    return Err("anlms needs as many desired channels and samples as input")
  }
  guard order >= 1 else { return Err("anlms order must be positive") }
  let single = !double_precision
  // Narrowing to float after every operation; a no-op in double precision.
  let r : (Double) -> Double = (x : Double) => if single { Float::from_double(x).to_double() } else { x }
  let kernel = (order + 15) / 16 * 16
  let fmu = r(mu)
  let feps = r(eps)
  // The options are stored as floats upstream, in both precisions.
  let a = r(1.0 - r(leakage))
  Ok(
    Array::makei(samples.length(), ch => {
      let input = samples[ch]
      let want = desired[ch]
      let delay = Array::make(kernel * 2, 0.0)
      let coeffs = Array::make(kernel * 2, 0.0)
      let tmp = Array::make(kernel, 0.0)
      let product = if single {
          (x : Array[Double], y : Array[Double], length : Int) =>
          anlms_product_float(x, y, length, r)
        } else {
          (x : Array[Double], y : Array[Double], length : Int) =>
          anlms_product_double(x, y, length, r)
        }
      let update = if single {
          (c : Double, t : Double, b : Double) => anlms_fma_float(t, b, r(c), r)
        } else {
          (c : Double, t : Double, b : Double) => anlms_fma(t, b, c)
        }
      let mut offset = 0
      Array::makei(input.length(), n => {
        let src = r(input[n])
        let target = r(want[n])
        delay[offset + order] = src
        // The FIR over the reordered half of the coefficients.
        delay[offset] = src
        for i in 0..<order {
          tmp[i] = coeffs[order - offset + i]
        }
        let out = product(delay, tmp, kernel)
        let e = r(target - out)
        let sum = product(delay, delay, kernel)
        let norm = r(feps + sum)
        let mut b = r(r(fmu * e) / norm)
        if fourth {
          b = r(b * r(e * e))
        }
        for i in 0..<order {
          tmp[i] = delay[offset + i]
        }
        for i in 0..<kernel {
          coeffs[i] = update(coeffs[i] * a, tmp[i], b)
        }
        for i in 0..<order {
          coeffs[order + i] = coeffs[i]
        }
        // The cursor moves after the update, so the sample at `offset` and
        // the weights updated from it stay paired.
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
/// Fused multiply-add `a * b + c` with one rounding, on doubles: the
/// product is split into a high part and the exact error of its rounding.
fn anlms_fma(a : Double, b : Double, c : Double) -> Double {
  let p = a * b
  let split = 134217729.0
  let ah0 = split * a
  let ah = ah0 - (ah0 - a)
  let al = a - ah
  let bh0 = split * b
  let bh = bh0 - (bh0 - b)
  let bl = b - bh
  let err = ((ah * bh - p) + ah * bl + al * bh) + al * bl
  p + (err + c)
}

///|
/// Fused multiply-add on float values: the product of two floats is exact
/// in a double, so only the single rounding to float has to be emulated.
/// `s` holds the exact sum as `high + err`; when `high` landed exactly on
/// a float midpoint, `err` decides the side.
fn anlms_fma_float(
  a : Double,
  b : Double,
  c : Double,
  r : (Double) -> Double,
) -> Double {
  let p = a * b
  let high = p + c
  let y = high - p
  let err = (p - (high - y)) + (c - y)
  let mut t = high
  if err != 0.0 && (high.reinterpret_as_uint64() & 0xFFFFFFFFFUL) == 0x100000000UL {
    let side = if (err < 0.0) == (high < 0.0) { 1.0 } else { -1.0 }
    let nudge = (if high < 0.0 { -high } else { high }) * 5.551115123125783e-17
    t = high + side * nudge
    // Below half the double spacing the step is rounded away.
    if t == high {
      t = high + side * (nudge * 2.0)
    }
  }
  r(t)
}

///|
/// Upstream's AVX `scalarproduct_double`: blocks of 16 doubles feed four
/// accumulators of four lanes, each product rounded before it is added.
/// The length is a multiple of 16.
fn anlms_product_double(
  x : Array[Double],
  y : Array[Double],
  length : Int,
  r : (Double) -> Double,
) -> Double {
  let lanes = Array::make(16, 0.0)
  let mut i = 0
  while i < length {
    for j in 0..<16 {
      lanes[j] = r(lanes[j] + r(x[i + j] * y[i + j]))
    }
    i += 16
  }
  let low = Array::makei(4, j => r(r(lanes[j] + lanes[j + 4]) +
    r(lanes[j + 8] + lanes[j + 12])))
  r(r(low[0] + low[2]) + r(low[1] + low[3]))
}

///|
/// Upstream's FMA3 `scalarproduct_float`: blocks of eight floats feed four
/// accumulators (plus one more pair for a trailing 64-byte chunk), all
/// with fused multiply-add, then `(acc0 + acc2) + (acc1 + acc3)` per lane,
/// lower and upper halves, lane pairs (0, 2) and (1, 3). The length is a
/// multiple of 16.
fn anlms_product_float(
  x : Array[Double],
  y : Array[Double],
  length : Int,
  r : (Double) -> Double,
) -> Double {
  let acc = Array::makei(4, _ => Array::make(8, 0.0))
  let mut i = 0
  while i + 32 <= length {
    for k in 0..<4 {
      for j in 0..<8 {
        let n = i + k * 8 + j
        acc[k][j] = anlms_fma_float(x[n], y[n], acc[k][j], r)
      }
    }
    i += 32
  }
  let a = Array::makei(8, j => r(acc[0][j] + acc[2][j]))
  let b = Array::makei(8, j => r(acc[1][j] + acc[3][j]))
  // A trailing 64-byte chunk is two half-blocks, added to `a` and `b`.
  while i < length {
    let dst = if (i & 8) == 0 { a } else { b }
    for j in 0..<8 {
      dst[j] = anlms_fma_float(x[i + j], y[i + j], dst[j], r)
    }
    i += 8
  }
  let low = Array::makei(4, j => r(r(a[j] + b[j]) + r(a[j + 4] + b[j + 4])))
  r(r(low[0] + low[2]) + r(low[1] + low[3]))
}

///|
test "anlms with zero mu learns nothing and outputs the desired signal" {
  let input = [Array::make(4, 0.5)]
  let out = audio_anlms(input, input, order=4, mu=0.0, double_precision=true).unwrap()
  assert_eq(out[0], [0.5, 0.5, 0.5, 0.5])
}

///|
test "anlms with zero input estimates nothing in every output mode" {
  let input = [Array::make(4, 0.0)]
  let want = [Array::make(4, 0.25)]
  let zeros = [0.0, 0.0, 0.0, 0.0]
  assert_eq(audio_anlms(input, want, order=4, output=Error).unwrap()[0], zeros)
  assert_eq(audio_anlms(input, want, order=4, output=Output).unwrap()[0], want[0])
  assert_eq(audio_anlms(input, want, order=4, output=Noise).unwrap()[0], zeros)
}

///|
test "anlms learns to predict a scaled copy of its input" {
  let input = [Array::makei(64, n => (n % 7 - 3).to_double() * 0.1)]
  let want = [input[0].map(v => v * 2.0)]
  let out = audio_anlms(input, want, order=8, double_precision=true).unwrap()[0]
  let mut early = 0.0
  let mut late = 0.0
  for n in 0..<64 {
    if n < 16 {
      early += out[n].abs()
    } else {
      late += out[n].abs()
    }
  }
  // Per sample, the last 48 err less than the first 16.
  assert_true(late < early * 3.0)
}
