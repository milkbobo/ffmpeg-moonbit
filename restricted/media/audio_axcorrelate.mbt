// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_axcorrelate.c.
// Copyright (c) 2019 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: cross-correlates
// two streams with a sliding Pearson window. Three algorithms: `slow`
// recomputes the centered sums per window from sliding window sums,
// `fast` keeps square sums without centering and clamps the result,
// `best` keeps both and clamps. Past the end of the inputs both streams
// read as silence, which is what the upstream filter pads at end of
// stream. The float path rounds every operation to float, the double
// path runs as-is.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The `algo` option.
pub(all) enum AudioXCorrelateAlgo {
  Slow
  Fast
  Best
}

///|
/// Cross-correlate two equally sized planes with windows of `size`
/// samples; output sample `n` correlates the window starting at `n`.
pub fn audio_axcorrelate(
  x_planes : Array[Array[Double]],
  y_planes : Array[Array[Double]],
  size~ : Int = 256,
  algo~ : AudioXCorrelateAlgo = Best,
  single_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard size >= 2 && size <= 131072 else {
    return Err("axcorrelate size must be from 2 to 131072")
  }
  guard x_planes.length() == y_planes.length() else {
    return Err("axcorrelate needs the same channel count on both inputs")
  }
  guard audio_plane_length(x_planes) is Some(_) else {
    return Err("axcorrelate needs equally sized PCM planes")
  }
  let single = single_precision
  // Every operation rounds to float on the float path; a no-op otherwise.
  let r : (Double) -> Double = (x : Double) => if single {
    Float::from_double(x).to_double()
  } else {
    x
  }
  let rsqrt : (Double) -> Double = (x : Double) => if single {
    Float::from_double(x.sqrt()).to_double()
  } else {
    x.sqrt()
  }
  let size_d = size.to_double()
  // The float path reads float samples; its threshold is a float there.
  let small = if single {
    Float::from_double(0.000001).to_double()
  } else {
    1.0 / 1000000000.0
  }
  Ok(
    Array::makei(x_planes.length(), ch => {
      let x = x_planes[ch]
      let y = y_planes[ch]
      let length = x.length()
      // Past the end both streams are silence.
      let at = fn(plane : Array[Double], i : Int) -> Double {
        if i < length {
          r(plane[i])
        } else {
          0.0
        }
      }
      let clip = fn(value : Double) -> Double {
        let bounded = if value < -1.0 {
          -1.0
        } else if value > 1.0 {
          1.0
        } else {
          value
        }
        r(bounded)
      }
      let out = Array::make(length, 0.0)
      if algo is Slow {
        let mut sumx = 0.0
        let mut sumy = 0.0
        for i in 0..<size {
          sumx = r(sumx + at(x, i))
          sumy = r(sumy + at(y, i))
        }
        for n in 0..<length {
          let xm = r(sumx / size_d)
          let ym = r(sumy / size_d)
          let mut num = 0.0
          let mut den0 = 0.0
          let mut den1 = 0.0
          for i in 0..<size {
            let xd = r(at(x, n + i) - xm)
            let yd = r(at(y, n + i) - ym)
            num = r(num + r(xd * yd))
            den0 = r(den0 + r(xd * xd))
            den1 = r(den1 + r(yd * yd))
          }
          num = r(num / size_d)
          let den = rsqrt(r(r(den0 * den1) / size_d / size_d))
          out[n] = if den <= small { 0.0 } else { r(num / den) }
          sumx = r(sumx - at(x, n))
          sumx = r(sumx + at(x, n + size))
          sumy = r(sumy - at(y, n))
          sumy = r(sumy + at(y, n + size))
        }
      } else if algo is Fast {
        let mut num_sum = 0.0
        let mut den_sumx = 0.0
        let mut den_sumy = 0.0
        for i in 0..<size {
          num_sum = r(num_sum + r(at(x, i) * at(y, i)))
          den_sumx = r(den_sumx + r(at(x, i) * at(x, i)))
          den_sumy = r(den_sumy + r(at(y, i) * at(y, i)))
        }
        for n in 0..<length {
          let num = r(num_sum / size_d)
          let den = rsqrt(r(r(den_sumx * den_sumy) / size_d / size_d))
          out[n] = if den <= small { 0.0 } else { clip(r(num / den)) }
          num_sum = r(num_sum - r(at(x, n) * at(y, n)))
          num_sum = r(num_sum + r(at(x, n + size) * at(y, n + size)))
          den_sumx = r(den_sumx - r(at(x, n) * at(x, n)))
          den_sumx = r(den_sumx + r(at(x, n + size) * at(x, n + size)))
          den_sumx = if den_sumx > 0.0 { den_sumx } else { 0.0 }
          den_sumy = r(den_sumy - r(at(y, n) * at(y, n)))
          den_sumy = r(den_sumy + r(at(y, n + size) * at(y, n + size)))
          den_sumy = if den_sumy > 0.0 { den_sumy } else { 0.0 }
        }
      } else {
        let mut mean_sumx = 0.0
        let mut mean_sumy = 0.0
        let mut num_sum = 0.0
        let mut den_sumx = 0.0
        let mut den_sumy = 0.0
        for i in 0..<size {
          mean_sumx = r(mean_sumx + at(x, i))
          mean_sumy = r(mean_sumy + at(y, i))
          num_sum = r(num_sum + r(at(x, i) * at(y, i)))
          den_sumx = r(den_sumx + r(at(x, i) * at(x, i)))
          den_sumy = r(den_sumy + r(at(y, i) * at(y, i)))
        }
        for n in 0..<length {
          let xm = r(mean_sumx / size_d)
          let ym = r(mean_sumy / size_d)
          let num = r(num_sum - r(size_d * r(xm * ym)))
          let den = r(
            rsqrt(if den_sumx - r(size_d * r(xm * xm)) > 0.0 {
              r(den_sumx - r(size_d * r(xm * xm)))
            } else {
              0.0
            }) *
            rsqrt(if den_sumy - r(size_d * r(ym * ym)) > 0.0 {
              r(den_sumy - r(size_d * r(ym * ym)))
            } else {
              0.0
            }),
          )
          out[n] = if den <= small { 0.0 } else { clip(r(num / den)) }
          mean_sumx = r(mean_sumx - at(x, n))
          mean_sumx = r(mean_sumx + at(x, n + size))
          mean_sumy = r(mean_sumy - at(y, n))
          mean_sumy = r(mean_sumy + at(y, n + size))
          num_sum = r(num_sum - r(at(x, n) * at(y, n)))
          num_sum = r(num_sum + r(at(x, n + size) * at(y, n + size)))
          den_sumx = r(den_sumx - r(at(x, n) * at(x, n)))
          den_sumx = r(den_sumx + r(at(x, n + size) * at(x, n + size)))
          den_sumx = if den_sumx > 0.0 { den_sumx } else { 0.0 }
          den_sumy = r(den_sumy - r(at(y, n) * at(y, n)))
          den_sumy = r(den_sumy + r(at(y, n + size) * at(y, n + size)))
          den_sumy = if den_sumy > 0.0 { den_sumy } else { 0.0 }
        }
      }
      out
    }),
  )
}

///|
test "axcorrelate finds a perfect correlation" {
  let ramp : Array[Array[Double]] = [Array::makei(16, n => (n % 7 - 3).to_double() * 0.1)]
  let twice : Array[Array[Double]] = [ramp[0].map(v => v * 2.0)]
  let out = audio_axcorrelate(ramp, twice, size=8, single_precision=true).unwrap()[0]
  for n in 0..<8 {
    // The float sums round, so the ratio lands a step away from one.
    assert_true(Float::from_double(out[n]) > 0.999)
    assert_true(Float::from_double(out[n]) <= 1.0)
  }
}

///|
test "axcorrelate wants a size from 2 to 131072" {
  let x : Array[Array[Double]] = [[0.0]]
  guard audio_axcorrelate(x, x, size=1) is Err(_) else { fail("size 1") }
  guard audio_axcorrelate(x, x, size=131073) is Err(_) else { fail("size too big") }
}

///|
test "axcorrelate treats past-the-end inputs as silence" {
  let x : Array[Array[Double]] = [Array::makei(8, n => if n < 4 { 1.0 } else { 0.0 })]
  let y : Array[Array[Double]] = [Array::makei(8, n => if n < 4 { 0.0 } else { 1.0 })]
  // The window at 4 overlaps only zeros, so the fast correlation is 0.
  let out = audio_axcorrelate(x, y, size=4, algo=Fast, single_precision=true).unwrap()[0]
  assert_eq(Float::from_double(out[4]), 0.0)
}
