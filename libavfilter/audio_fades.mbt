// Audio fade curves and crossfade, adapted from FFmpeg libavfilter/af_afade.c.
// Copyright (c) 2013-2015 Paul B Mahol
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
pub(all) enum FadeCurve {
  NoFade
  Linear
  QuarterSine
  ExponentialSine
  HalfSine
  Logarithmic
  InvertedParabola
  Quadratic
  Cubic
  SquareRoot
  CubeRoot
  Parabola
  Exponential
  InvertedQuarterSine
  InvertedHalfSine
  DoubleExponentialSeat
  DoubleExponentialSigmoid
  LogisticSigmoid
  Sinc
  InvertedSinc
  Quartic
  QuarticRoot
  SquaredQuarterSine
  SquaredHalfSine
}

///|
/// Parse an FFmpeg `afade` or `acrossfade` curve name.
pub fn FadeCurve::from_name(name : String) -> FadeCurve? {
  match name {
    "nofade" => Some(NoFade)
    "tri" => Some(Linear)
    "qsin" => Some(QuarterSine)
    "esin" => Some(ExponentialSine)
    "hsin" => Some(HalfSine)
    "log" => Some(Logarithmic)
    "ipar" => Some(InvertedParabola)
    "qua" => Some(Quadratic)
    "cub" => Some(Cubic)
    "squ" => Some(SquareRoot)
    "cbr" => Some(CubeRoot)
    "par" => Some(Parabola)
    "exp" => Some(Exponential)
    "iqsin" => Some(InvertedQuarterSine)
    "ihsin" => Some(InvertedHalfSine)
    "dese" => Some(DoubleExponentialSeat)
    "desi" => Some(DoubleExponentialSigmoid)
    "losi" => Some(LogisticSigmoid)
    "sinc" => Some(Sinc)
    "isinc" => Some(InvertedSinc)
    "quat" => Some(Quartic)
    "quatr" => Some(QuarticRoot)
    "qsin2" => Some(SquaredQuarterSine)
    "hsin2" => Some(SquaredHalfSine)
    _ => None
  }
}

///|
pub(all) enum FadeDirection {
  FadeIn
  FadeOut
}

///|
fn fade_cube(x : Double) -> Double {
  x * x * x
}

///|
fn fade_curve_gain(curve : FadeCurve, progress : Double) -> Double {
  let x = progress.max(0.0).min(1.0)
  let inverse = 1.0 - x
  let pi = @math.PI
  match curve {
    NoFade => 1.0
    Linear => x
    QuarterSine => @libavutil.av_sin(x * pi / 2.0)
    ExponentialSine =>
      1.0 - @libavutil.av_cos(pi / 4.0 * (fade_cube(2.0 * x - 1.0) + 1.0))
    HalfSine => (1.0 - @libavutil.av_cos(x * pi)) / 2.0
    Logarithmic =>
      if x == 0.0 {
        0.0
      } else {
        (1.0 + 0.2 * @libavutil.av_log10(x)).max(0.0).min(1.0)
      }
    InvertedParabola => 1.0 - inverse * inverse
    Quadratic => x * x
    Cubic => fade_cube(x)
    SquareRoot => x.sqrt()
    CubeRoot => @libavutil.av_cbrt(x)
    Parabola => 1.0 - inverse.sqrt()
    Exponential => @libavutil.av_exp(-11.512925464970227 * inverse)
    InvertedQuarterSine => 0.6366197723675814 * @libavutil.av_asin(x)
    InvertedHalfSine => 0.3183098861837907 * @libavutil.av_acos(1.0 - 2.0 * x)
    DoubleExponentialSeat =>
      if x <= 0.5 {
        @libavutil.av_cbrt(2.0 * x) / 2.0
      } else {
        1.0 - @libavutil.av_cbrt(2.0 * inverse) / 2.0
      }
    DoubleExponentialSigmoid =>
      if x <= 0.5 {
        fade_cube(2.0 * x) / 2.0
      } else {
        1.0 - fade_cube(2.0 * inverse) / 2.0
      }
    LogisticSigmoid => {
      let a = 1.0 / (1.0 - 0.787) - 1.0
      let low = 1.0 / (1.0 + @libavutil.av_exp(a))
      let high = 1.0 / (1.0 + @libavutil.av_exp(-a))
      let at = 1.0 / (1.0 + @libavutil.av_exp(-((x - 0.5) * a * 2.0)))
      (at - low) / (high - low)
    }
    Sinc =>
      if x == 1.0 {
        1.0
      } else {
        @libavutil.av_sin(pi * inverse) / (pi * inverse)
      }
    InvertedSinc =>
      if x == 0.0 {
        0.0
      } else {
        1.0 - @libavutil.av_sin(pi * x) / (pi * x)
      }
    Quartic => x * x * x * x
    QuarticRoot => @libavutil.av_pow(x, 0.25)
    SquaredQuarterSine => {
      let sine = @libavutil.av_sin(x * pi / 2.0)
      sine * sine
    }
    SquaredHalfSine => {
      let sine = (1.0 - @libavutil.av_cos(x * pi)) / 2.0
      sine * sine
    }
  }
}

///|
fn audio_plane_length(samples : Array[Array[Double]]) -> Int32? {
  guard samples.get(0) is Some(first) else { return None }
  let length = first.length()
  if samples.all(plane => plane.length() == length) {
    Some(length)
  } else {
    None
  }
}

///|
/// Apply an FFmpeg fade to a complete planar PCM buffer in place. Start and
/// duration are sample indices and intervals on the buffer's zero-based
/// timeline. FFmpeg's curve is clamped outside the fade interval.
pub fn audio_fade_curve(
  samples : Array[Array[Double]],
  direction : FadeDirection,
  start~ : Int32,
  duration~ : Int32,
  curve~ : FadeCurve = Linear,
  silence~ : Double = 0.0,
  unity~ : Double = 1.0,
) -> Result[Unit, String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Fade requires equally sized PCM planes")
  }
  guard start >= 0 &&
    duration > 0 &&
    silence >= 0.0 &&
    silence <= 1.0 &&
    unity >= 0.0 &&
    unity <= 1.0 else {
    return Err("Invalid fade start, duration or gain")
  }
  let fade_in = direction is FadeIn
  if length < start {
    let gain = if fade_in { silence } else { unity }
    if gain != 1.0 {
      for plane in samples {
        af_plane_gain(plane, gain)
      }
    }
    return Ok(())
  }
  let span = duration.to_double()
  let low = silence + (unity - silence) * fade_curve_gain(curve, 0.0)
  let high = silence + (unity - silence) * fade_curve_gain(curve, 1.0)
  let before = if fade_in { low } else { high }
  let after = if fade_in { high } else { low }
  for i in 0..<length {
    let elapsed = i - start
    let gain = if elapsed <= 0 {
      before
    } else if elapsed >= duration {
      after
    } else {
      let offset = if fade_in { elapsed } else { duration - elapsed }
      silence +
      (unity - silence) * fade_curve_gain(curve, offset.to_double() / span)
    }
    if gain != 1.0 {
      for plane in samples {
        plane[i] *= gain
      }
    }
  }
  Ok(())
}

///|
/// Join two planar PCM buffers of the same sample rate and channel order.
/// Overlap shortens the result by the available overlap. With overlap off,
/// fade each edge separately and concatenate. The inputs remain reusable.
///
/// ```mbt check
/// test {
///   let pcm = @libavfilter.audio_crossfade([[1.0, 1.0]], [[0.5, 0.5]], duration=1).unwrap()
///   assert_eq(pcm[0], [1.0, 0.0, 0.5])
/// }
/// ```
pub fn audio_crossfade(
  first : Array[Array[Double]],
  second : Array[Array[Double]],
  duration~ : Int32,
  out_curve~ : FadeCurve = Linear,
  in_curve~ : FadeCurve = Linear,
  overlap~ : Bool = true,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(first) is Some(first_length) &&
    audio_plane_length(second) is Some(second_length) &&
    first.length() == second.length() else {
    return Err(
      "Crossfade requires matching channel counts and equally sized PCM planes",
    )
  }
  guard duration > 0 else { return Err("Crossfade duration must be positive") }
  let shared = if overlap {
    duration.min(first_length).min(second_length)
  } else {
    0
  }
  let out_length = if overlap { shared } else { duration.min(first_length) }
  let in_length = if overlap { shared } else { duration.min(second_length) }
  let output_length = first_length.to_int64() +
    second_length.to_int64() -
    shared.to_int64()
  guard output_length <= 0x7fffffffL else {
    return Err("Crossfade output is too long")
  }
  let out_gain = Array::makei(out_length, i => {
    fade_curve_gain(
      out_curve,
      (out_length - 1 - i).to_double() / out_length.to_double(),
    )
  })
  let in_gain = Array::makei(in_length, i => {
    fade_curve_gain(in_curve, i.to_double() / in_length.to_double())
  })
  let fade_start = first_length - out_length
  let second_start = first_length - shared
  Ok(
    Array::makei(first.length(), channel => {
      let a = first[channel]
      let b = second[channel]
      Array::makei(output_length.to_int(), i => {
        if i < fade_start {
          a[i]
        } else if i < first_length {
          let tail = a[i] * out_gain[i - fade_start]
          if overlap {
            tail + b[i - second_start] * in_gain[i - second_start]
          } else {
            tail
          }
        } else {
          let j = i - second_start
          if j < in_length {
            b[j] * in_gain[j]
          } else {
            b[j]
          }
        }
      })
    }),
  )
}

///|
/// Multi-input `acrossfade` over complete PCM buffers. `inputs` holds one
/// plane array per input; all inputs must have the same channel count and
/// equally sized planes. `duration` is the crossfade length in samples
/// (`nb_samples` upstream). Returns the combined planes; the inputs remain
/// reusable.
pub fn audio_acrossfade(
  inputs : Array[Array[Array[Double]]],
  duration~ : Int32,
  overlap~ : Bool = true,
  out_curve~ : FadeCurve = Linear,
  in_curve~ : FadeCurve = Linear,
) -> Result[Array[Array[Double]], String] {
  guard inputs.length() >= 1 else {
    return Err("Crossfade requires at least one input")
  }
  let first = inputs[0]
  guard audio_plane_length(first) is Some(_) else {
    return Err("Crossfade requires equally sized PCM planes")
  }
  let channels = first.length()
  for input in inputs {
    guard input.length() == channels else {
      return Err(
        "Crossfade requires matching channel counts and equally sized PCM planes",
      )
    }
    guard audio_plane_length(input) is Some(_) else {
      return Err(
        "Crossfade requires matching channel counts and equally sized PCM planes",
      )
    }
  }
  guard duration > 0 else {
    return Err("Crossfade duration must be positive")
  }
  let whole = duration
  let outputs : Array[Array[Double]] = Array::makei(channels, _ => [])
  let append_plain = fn(
    input_index : Int,
    start : Int,
    count : Int,
  ) -> Unit {
    if count <= 0 {
      return
    }
    for channel in 0..<channels {
      let source = inputs[input_index][channel]
      let target = outputs[channel]
      for i in 0..<count {
        target.push(source[start + i])
      }
    }
  }
  let append_fade_out = fn(
    input_index : Int,
    start : Int,
    count : Int,
    curve : FadeCurve,
  ) -> Unit {
    if count <= 0 {
      return
    }
    for channel in 0..<channels {
      let source = inputs[input_index][channel]
      let target = outputs[channel]
      for i in 0..<count {
        let gain = fade_curve_gain(
          curve,
          (count - 1 - i).to_double() / count.to_double(),
        )
        target.push(source[start + i] * gain)
      }
    }
  }
  let append_fade_in = fn(
    input_index : Int,
    start : Int,
    count : Int,
    curve : FadeCurve,
  ) -> Unit {
    if count <= 0 {
      return
    }
    for channel in 0..<channels {
      let source = inputs[input_index][channel]
      let target = outputs[channel]
      for i in 0..<count {
        let gain = fade_curve_gain(curve, i.to_double() / count.to_double())
        target.push(source[start + i] * gain)
      }
    }
  }
  let append_crossfade = fn(
    first_index : Int,
    first_start : Int,
    second_index : Int,
    second_start : Int,
    count : Int,
  ) -> Unit {
    if count <= 0 {
      return
    }
    for channel in 0..<channels {
      let a = inputs[first_index][channel]
      let b = inputs[second_index][channel]
      let target = outputs[channel]
      for i in 0..<count {
        let gain0 = fade_curve_gain(
          out_curve,
          (count - 1 - i).to_double() / count.to_double(),
        )
        let gain1 = fade_curve_gain(in_curve, i.to_double() / count.to_double())
        target.push(a[first_start + i] * gain0 + b[second_start + i] * gain1)
      }
    }
  }
  let lengths : Array[Int] = inputs.map(input => input[0].length())
  let positions : Array[Int] = Array::make(inputs.length(), 0)
  let count_inputs = inputs.length()
  for index0 in 0..<(count_inputs - 1) {
    let remaining0 = lengths[index0] - positions[index0]
    let leading = if remaining0 > whole {
      remaining0 - whole
    } else {
      0
    }
    if leading > 0 {
      append_plain(index0, positions[index0], leading)
      positions[index0] += leading
    }
    let tail = remaining0 - leading
    let index1 = index0 + 1
    let remaining1 = lengths[index1] - positions[index1]
    let needed = if index1 < count_inputs - 1 { whole * 2 } else { whole }
    let queued1 = if remaining1 >= needed {
      if remaining1 < whole { remaining1 } else { whole }
    } else {
      let reserved = if index1 < count_inputs - 1 {
        remaining1 / 2
      } else {
        remaining1
      }
      if reserved < whole { reserved } else { whole }
    }
    if overlap {
      let shared = if tail < queued1 { tail } else { queued1 }
      if shared < whole && tail > shared {
        append_plain(index0, positions[index0], tail - shared)
        positions[index0] += tail - shared
      }
      if shared > 0 {
        append_crossfade(
          index0,
          positions[index0],
          index1,
          positions[index1],
          shared,
        )
        positions[index0] += shared
        positions[index1] += shared
      }
    } else {
      if tail > 0 {
        append_fade_out(index0, positions[index0], tail, out_curve)
        positions[index0] += tail
      }
      if queued1 > 0 {
        append_fade_in(index1, positions[index1], queued1, in_curve)
        positions[index1] += queued1
      }
    }
  }
  let last = count_inputs - 1
  let remaining = lengths[last] - positions[last]
  if remaining > 0 {
    append_plain(last, positions[last], remaining)
    positions[last] += remaining
  }
  Ok(outputs)
}
