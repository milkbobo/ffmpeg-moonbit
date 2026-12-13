// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_compand.c.
// Copyright (c) 2007-2010 Rob Sykes <aqueous-software@blueyonder.co.uk>,
// 2012-2013 Andrew Kelly <hello@axkibe.com>.
// MoonBit port by the project contributors, 2026-12-11: process a complete
// planar PCM buffer in double precision, with the optional look-ahead delay.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct CompandSegment {
  mut x : Double
  mut y : Double
  mut a : Double
  mut b : Double
}

///|
priv struct CompandChannel {
  attack : Double
  decay : Double
  mut volume : Double
}

///|
const COMPAND_LN10 = 2.30258509299404568401799145468436421

///|
fn CompandChannel::update_volume(self : CompandChannel, input : Double) -> Unit {
  let delta = input - self.volume
  if delta > 0.0 {
    self.volume = self.volume + delta * self.attack
  } else {
    self.volume = self.volume + delta * self.decay
  }
}

///|
fn compand_get_volume(
  segments : Array[CompandSegment],
  in_min_lin~ : Double,
  out_min_lin~ : Double,
  in_lin : Double,
) -> Double {
  if in_lin < in_min_lin {
    return out_min_lin
  }
  let mut in_log = @libavutil.av_log(in_lin)
  let mut i = 1
  while i < segments.length() {
    if in_log <= segments[i].x {
      break
    }
    i += 1
  }
  let segment = segments[i - 1]
  in_log = in_log - segment.x
  @libavutil.av_exp(segment.y + in_log * (segment.a * in_log + segment.b))
}

///|
/// Build the transfer-function segments: the parsed points, the endpoints
/// FFmpeg adds, the soft knees and the gain and unit conversions.
fn compand_segments(
  points : ArrayView[(Double, Double)],
  soft_knee~ : Double,
  gain~ : Double,
) -> Result[Array[CompandSegment], String] {
  guard !points.is_empty() else { return Err("Compand needs points") }
  let count = (points.length() + 4) * 2
  let segments = Array::makei(count, _ => { x: 0.0, y: 0.0, a: 0.0, b: 0.0 })
  let point = fn(i : Int) -> CompandSegment { segments[2 * (i + 1)] }
  let mut num = 0
  for i, parsed in points {
    let (x, y) = parsed
    if i > 0 && point(i - 1).x > x {
      return Err("Compand transfer function input values must be increasing")
    }
    point(i).x = x
    point(i).y = y - x
    num += 1
  }
  // A final point not at 0 dB is followed by an implicit 0/0 point.
  if point(num - 1).x != 0.0 {
    num += 1
  }
  let low = fn(i : Int) -> CompandSegment { segments[2 * i] }
  low(0).x = low(1).x - 2.0 * soft_knee
  low(0).y = low(1).y
  num += 1
  // Collinear points are dropped.
  let mut i = 2
  while i < num {
    let g1 = (low(i - 1).y - low(i - 2).y) * (low(i).x - low(i - 1).x)
    let g2 = (low(i).y - low(i - 1).y) * (low(i - 1).x - low(i - 2).x)
    if (g1 - g2).abs() != 0.0 {
      i += 1
      continue
    }
    num -= 1
    i -= 1
    for j in i..<num {
      segments[2 * j] = { ..segments[2 * (j + 1)] }
    }
    i += 1
  }
  let unit = COMPAND_LN10 / 20.0
  for i in 0..<count {
    segments[i].y = (segments[i].y + gain) * unit
    segments[i].x = segments[i].x * unit
  }
  let radius = soft_knee * COMPAND_LN10 / 20.0
  i = 4
  while i < count {
    let l4 = segments[i - 4]
    let l2 = segments[i - 2]
    let l0 = segments[i]
    let l3 = segments[i - 3]
    l4.a = 0.0
    l4.b = (l2.y - l4.y) / (l2.x - l4.x)
    l2.a = 0.0
    l2.b = (l0.y - l2.y) / (l0.x - l2.x)
    let mut theta = @libavutil.av_atan2(l2.y - l4.y, l2.x - l4.x)
    let mut len = @libavutil.av_hypot(l2.x - l4.x, l2.y - l4.y)
    let mut r = if radius > len { len } else { radius }
    l3.x = l2.x - r * @libavutil.av_cos(theta)
    l3.y = l2.y - r * @libavutil.av_sin(theta)
    theta = @libavutil.av_atan2(l0.y - l2.y, l0.x - l2.x)
    len = @libavutil.av_hypot(l0.x - l2.x, l0.y - l2.y)
    r = if radius > len / 2.0 { len / 2.0 } else { radius }
    let x = l2.x + r * @libavutil.av_cos(theta)
    let y = l2.y + r * @libavutil.av_sin(theta)
    let cx = (l3.x + l2.x + x) / 3.0
    let cy = (l3.y + l2.y + y) / 3.0
    l2.x = x
    l2.y = y
    let in1 = cx - l3.x
    let out1 = cy - l3.y
    let in2 = l2.x - l3.x
    let out2 = l2.y - l3.y
    l3.a = (out2 / in2 - out1 / in1) / (in2 - in1)
    l3.b = out1 / in1 - l3.a * in1
    i += 2
  }
  segments[count - 5].x = 0.0
  segments[count - 5].y = segments[count - 4].y
  Ok(segments)
}

///|
/// Compress or expand the dynamic range. `points` are the transfer function
/// in dB, with increasing input levels; `attacks` and `decays` are seconds
/// per channel. Extra values are ignored, and the last pair covers the
/// remaining channels. `volume` is the initial detector level in dB and
/// `delay` a look-ahead in seconds.
///
/// ```mbt check
/// test {
///   // A zero attack tracks the input at once, and a 1:1 curve leaves the
///   // signal unchanged.
///   let shaped = @libavfilter.audio_compand(
///     [[1.0, 0.5, 0.03125]],
///     [(-60.0, -60.0), (0.0, 0.0)],
///     sample_rate=1000,
///     volume=-100.0,
///   ).unwrap()
///   assert_eq(shaped[0][:3], [1.0, 0.5, 0.03125])
/// }
/// ```
pub fn audio_compand(
  samples : Array[Array[Double]],
  points : ArrayView[(Double, Double)],
  sample_rate~ : Int32,
  attacks~ : ArrayView[Double] = [0.0],
  decays~ : ArrayView[Double] = [0.8],
  soft_knee~ : Double = 0.01,
  gain~ : Double = 0.0,
  volume~ : Double = 0.0,
  delay~ : Double = 0.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Compand requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    soft_knee >= 0.01 &&
    soft_knee <= 900.0 &&
    gain >= -900.0 &&
    gain <= 900.0 &&
    volume >= -900.0 &&
    volume <= 0.0 &&
    delay >= 0.0 &&
    delay <= 20.0 else {
    return Err("Compand option out of range")
  }
  let attack_count = attacks.length().min(samples.length())
  let decay_count = decays.length().min(samples.length())
  guard attack_count > 0 &&
    attack_count == decay_count &&
    attacks[:attack_count].all(value => value >= 0.0) &&
    decays[:decay_count].all(value => value >= 0.0) else {
    return Err(
      "Compand needs as many non-negative attacks as decays for the input channels",
    )
  }
  let segments = match compand_segments(points, soft_knee~, gain~) {
    Ok(segments) => segments
    Err(error) => return Err(error)
  }
  let in_min_lin = @libavutil.av_exp(segments[1].x)
  let out_min_lin = @libavutil.av_exp(segments[1].y)
  let initial = @libavutil.av_pow(10.0, volume / 20.0)
  let delay_samples = (delay * sample_rate.to_double()).to_int()
  let frame = 1.0 / sample_rate.to_double()
  Ok(
    samples.mapi((channel, plane) => {
    let index = channel.min(attack_count - 1)
    let seconds = if attacks[index] > frame {
      1.0 - @libavutil.av_exp(-1.0 / (sample_rate.to_double() * attacks[index]))
    } else {
      1.0
    }
    let release = if decays[index] > frame {
      1.0 - @libavutil.av_exp(-1.0 / (sample_rate.to_double() * decays[index]))
    } else {
      1.0
    }
    let detector = { attack: seconds, decay: release, volume: initial }
    if delay_samples <= 0 {
      Array::makei(length, i => {
        detector.update_volume(plane[i].abs())
        plane[i] *
        compand_get_volume(segments, in_min_lin~, out_min_lin~, detector.volume)
      })
    } else {
      let buffer = Array::make(delay_samples, 0.0)
      let mut write = 0
      let mut count = 0
      let output = []
      for i in 0..<length {
        let input = plane[i]
        detector.update_volume(input.abs())
        if count >= delay_samples {
          output.push(
            buffer[write] *
            compand_get_volume(segments, in_min_lin~, out_min_lin~, detector.volume),
          )
        } else {
          count += 1
        }
        buffer[write] = input
        write = if write + 1 >= delay_samples { 0 } else { write + 1 }
      }
      // At the end of the stream the delayed samples drain with the
      // volume the detector has reached.
      for _ in 0..<count {
        output.push(
          buffer[write] *
          compand_get_volume(segments, in_min_lin~, out_min_lin~, detector.volume),
        )
        write = if write + 1 >= delay_samples { 0 } else { write + 1 }
      }
      output
    }
    }),
  )
}
