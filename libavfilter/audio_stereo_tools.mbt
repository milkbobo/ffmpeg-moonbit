// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_stereotools.c
// and libavfilter/af_crossfeed.c.
// Copyright (C) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen
// (af_stereotools.c).
// MoonBit port by the project contributors, 2026-12-11: process a complete
// planar stereo PCM buffer in double precision.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// How `stereotools` derives its output from left/right (LR) or
/// mid/side (MS) input.
#derive(Eq, Debug)
pub(all) enum AudioStereoMode {
  LrToLr
  LrToMs
  MsToLr
  LrToLl
  LrToRr
  LrToLPlusR
  LrToRl
  MsToLl
  MsToRr
  MsToRl
  LrToLMinusR
}

///|
/// How a `stereotools` balance of -1..1 scales the two channels.
#derive(Eq, Debug)
pub(all) enum AudioBalanceMode {
  Balance
  Amplitude
  Power
}

///|
pub fn AudioStereoMode::from_name(name : String) -> AudioStereoMode? {
  match name {
    "lr>lr" | "0" => Some(LrToLr)
    "lr>ms" | "1" => Some(LrToMs)
    "ms>lr" | "2" => Some(MsToLr)
    "lr>ll" | "3" => Some(LrToLl)
    "lr>rr" | "4" => Some(LrToRr)
    "lr>l+r" | "5" => Some(LrToLPlusR)
    "lr>rl" | "6" => Some(LrToRl)
    "ms>ll" | "7" => Some(MsToLl)
    "ms>rr" | "8" => Some(MsToRr)
    "ms>rl" | "9" => Some(MsToRl)
    "lr>l-r" | "10" => Some(LrToLMinusR)
    _ => None
  }
}

///|
pub fn AudioBalanceMode::from_name(name : String) -> AudioBalanceMode? {
  match name {
    "balance" | "0" => Some(Balance)
    "amplitude" | "1" => Some(Amplitude)
    "power" | "2" => Some(Power)
    _ => None
  }
}

///|
/// The channel gains of a `stereotools` balance setting.
fn stereo_balance_gains(
  mode : AudioBalanceMode,
  balance : Double,
) -> (Double, Double) {
  let mut left = 1.0 - balance.max(0.0)
  let mut right = 1.0 + balance.min(0.0)
  match mode {
    Balance => ()
    Amplitude => {
      let difference = left - right
      left = 1.0 + difference
      right = 1.0 - difference
    }
    Power =>
      if balance < 0.0 {
        right = right.max(0.5)
        left = 1.0 / right
      } else if balance > 0.0 {
        left = left.max(0.5)
        right = 1.0 / left
      }
  }
  (left, right)
}

///|
/// Mix left/right into mid/side with the `slev`, `sbal`, `mlev` and `mpan`
/// settings of `stereotools`.
fn stereo_mid_side(
  left : Double,
  right : Double,
  slev : Double,
  sbal : Double,
  mlev : Double,
  mpan : Double,
) -> (Double, Double) {
  let mid = (left + right) * 0.5
  let side = (left - right) * 0.5
  (
    mid * mlev * (2.0 - mpan).min(1.0) + side * slev * (2.0 - sbal).min(1.0),
    mid * mlev * mpan.min(1.0) - side * slev * sbal.min(1.0),
  )
}

///|
/// Apply stereo matrix, level, balance, mute, phase, stereo base, delay and
/// soft-clip operations in the order of FFmpeg's `stereotools` filter. The
/// input is planar stereo and keeps its length; `delay` is in milliseconds,
/// positive delaying the right channel.
///
/// ```mbt check
/// test {
///   let pcm = [[0.25, 0.5], [0.75, -0.5]]
///   let out = @libavfilter.audio_stereotools(
///     pcm,
///     sample_rate=8000,
///     mode=LrToRl,
///   ).unwrap()
///   assert_eq(out, [[0.75, -0.5], [0.25, 0.5]])
///   assert_eq(
///     @libavfilter.audio_stereotools(pcm, sample_rate=8000, mode=LrToMs)
///       .unwrap(),
///     [[0.5, 0.0], [-0.25, 0.5]],
///   )
/// }
/// ```
pub fn audio_stereotools(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  mode~ : AudioStereoMode = LrToLr,
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  balance_in~ : Double = 0.0,
  balance_out~ : Double = 0.0,
  balance_mode_in~ : AudioBalanceMode = Balance,
  balance_mode_out~ : AudioBalanceMode = Balance,
  softclip~ : Bool = false,
  mute_left~ : Bool = false,
  mute_right~ : Bool = false,
  phase_left~ : Bool = false,
  phase_right~ : Bool = false,
  slev~ : Double = 1.0,
  sbal~ : Double = 0.0,
  mlev~ : Double = 1.0,
  mpan~ : Double = 0.0,
  base~ : Double = 0.0,
  delay~ : Double = 0.0,
  sclevel~ : Double = 1.0,
  phase~ : Double = 0.0,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 && audio_plane_length(samples) is Some(length) else {
    return Err("Stereo tools requires equally sized left and right PCM planes")
  }
  guard sample_rate > 0 &&
    (level_in >= 0.015625 && level_in <= 64.0) &&
    (level_out >= 0.015625 && level_out <= 64.0) &&
    balance_in >= -1.0 &&
    balance_in <= 1.0 &&
    balance_out >= -1.0 &&
    balance_out <= 1.0 &&
    (slev >= 0.015625 && slev <= 64.0) &&
    (mlev >= 0.015625 && mlev <= 64.0) &&
    sbal >= -1.0 &&
    sbal <= 1.0 &&
    mpan >= -1.0 &&
    mpan <= 1.0 &&
    base >= -1.0 &&
    base <= 1.0 &&
    delay >= -20.0 &&
    delay <= 20.0 &&
    sclevel >= 1.0 &&
    sclevel <= 100.0 &&
    phase >= 0.0 &&
    phase <= 360.0 else {
    return Err("Stereo tools option out of range")
  }
  let sb = if base < 0.0 { base * 0.5 } else { base }
  let sbal = 1.0 + sbal
  let mpan = 1.0 + mpan
  let inv_atan_shape = 1.0 / @libavutil.av_atan(sclevel)
  let phase_cos = @libavutil.av_cos(phase / 180.0 * @math.PI)
  let phase_sin = @libavutil.av_sin(phase / 180.0 * @math.PI)
  let left_sign = if phase_left { -1.0 } else { 1.0 }
  let right_sign = if phase_right { -1.0 } else { 1.0 }
  let left_level = (if mute_left { 0.0 } else { 1.0 }) * left_sign
  let right_level = (if mute_right { 0.0 } else { 1.0 }) * right_sign
  // A ring of (sample_rate + 9) / 10 samples, rounded up to an even size.
  let ring = ((sample_rate + 9) / 10 + 1) / 2 * 2
  let buffer = Array::make(ring.to_int(), 0.0)
  let mut tapped = (sample_rate.to_double() * delay.abs() / 1000.0).to_int()
  tapped = tapped - tapped % 2
  let mut pos = 0
  let left = Array::make(length, 0.0)
  let right = Array::make(length, 0.0)
  for n in 0..<length {
    let (gain_left, gain_right) = stereo_balance_gains(balance_mode_in, balance_in)
    let mut l = samples[0][n] * level_in * gain_left
    let mut r = samples[1][n] * level_in * gain_right
    if softclip {
      r = inv_atan_shape * @libavutil.av_atan(r * sclevel)
      l = inv_atan_shape * @libavutil.av_atan(l * sclevel)
    }
    match mode {
      LrToLr => {
        let (out_left, out_right) = stereo_mid_side(l, r, slev, sbal, mlev, mpan)
        l = out_left
        r = out_right
      }
      LrToMs => {
        let left = l * (2.0 - sbal).min(1.0)
        let right = r * sbal.min(1.0)
        l = 0.5 * (left + right) * mlev
        r = 0.5 * (left - right) * slev
      }
      MsToLr => {
        let left = l * mlev * (2.0 - mpan).min(1.0) +
          r * slev * (2.0 - sbal).min(1.0)
        let right = l * mlev * mpan.min(1.0) - r * slev * sbal.min(1.0)
        l = left
        r = right
      }
      LrToLl => r = l
      LrToRr => l = r
      LrToLPlusR => {
        l = (l + r) * 0.5
        r = l
      }
      LrToRl => {
        let (out_left, out_right) = stereo_mid_side(r, l, slev, sbal, mlev, mpan)
        l = out_left
        r = out_right
      }
      MsToLl => {
        l = l * mlev * (2.0 - mpan).min(1.0) + r * slev * (2.0 - sbal).min(1.0)
        r = l
      }
      MsToRr => {
        r = l * mlev * mpan.min(1.0) - r * slev * sbal.min(1.0)
        l = r
      }
      MsToRl => {
        let out_left = l * mlev * (2.0 - mpan).min(1.0) +
          r * slev * (2.0 - sbal).min(1.0)
        let out_right = l * mlev * mpan.min(1.0) - r * slev * sbal.min(1.0)
        l = out_right
        r = out_left
      }
      LrToLMinusR => {
        l = (l - r) * 0.5
        r = l
      }
    }
    l = l * left_level
    r = r * right_level
    buffer[pos] = l
    buffer[pos + 1] = r
    if delay > 0.0 {
      r = buffer[(pos - tapped + 1 + ring) % ring]
    } else if delay < 0.0 {
      l = buffer[(pos - tapped + ring) % ring]
    }
    let l2 = l + sb * l - sb * r
    let r2 = r + sb * r - sb * l
    l = l2 * phase_cos - r2 * phase_sin
    r = l2 * phase_sin + r2 * phase_cos
    pos = (pos + 2) % ring
    let (gain_left, gain_right) = stereo_balance_gains(balance_mode_out, balance_out)
    left[n] = l * gain_left * level_out
    right[n] = r * gain_right * level_out
  }
  Ok([left, right])
}

///|
/// Blend the opposite channel into each channel so headphones sound more
/// like speakers, as FFmpeg's `crossfeed` filter does. The side signal passes
/// a high shelf that cuts `strength * 30` dB above `2100 * (1 - range)` Hz;
/// `slope` is the shelf edge. The input is planar stereo of the same length.
///
/// ```mbt check
/// test {
///   let pcm = [[0.5, 0.5], [-0.5, -0.5]]
///   let out = @libavfilter.audio_crossfeed(pcm, sample_rate=44100).unwrap()
///   assert_true(out[0][0] > 0.0 && out[0][0] < 0.5)
///   assert_eq(out[0], out[1].map(value => -value))
/// }
/// ```
pub fn audio_crossfeed(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  strength~ : Double = 0.2,
  range~ : Double = 0.5,
  slope~ : Double = 0.5,
  level_in~ : Double = 0.9,
  level_out~ : Double = 1.0,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 && audio_plane_length(samples) is Some(length) else {
    return Err("Crossfeed requires equally sized left and right PCM planes")
  }
  guard sample_rate > 0 &&
    strength >= 0.0 &&
    strength <= 1.0 &&
    range >= 0.0 &&
    range <= 1.0 &&
    slope >= 0.01 &&
    slope <= 1.0 &&
    level_in >= 0.0 &&
    level_in <= 1.0 &&
    level_out >= 0.0 &&
    level_out <= 1.0 else {
    return Err("Crossfeed option out of range")
  }
  let gain = @libavutil.av_pow(10.0, strength * -30.0 / 40.0)
  let w = 2.0 * @math.PI * (1.0 - range) * 2100.0 / sample_rate.to_double()
  let alpha = @libavutil.av_sin(w) / 2.0 *
    ((gain + 1.0 / gain) * (1.0 / slope - 1.0) + 2.0).sqrt()
  let cosine = @libavutil.av_cos(w)
  let damping = 2.0 * gain.sqrt() * alpha
  let a0 = (gain + 1.0) + (gain - 1.0) * cosine + damping
  let a1 = -2.0 * ((gain - 1.0) + (gain + 1.0) * cosine) / a0
  let a2 = ((gain + 1.0) + (gain - 1.0) * cosine - damping) / a0
  let b0 = gain * ((gain + 1.0) - (gain - 1.0) * cosine + damping) / a0
  let b1 = 2.0 * gain * ((gain - 1.0) - (gain + 1.0) * cosine) / a0
  let b2 = gain * ((gain + 1.0) - (gain - 1.0) * cosine - damping) / a0
  let na1 = -a1
  let na2 = -a2
  let left = Array::make(length, 0.0)
  let right = Array::make(length, 0.0)
  let mut w1 = 0.0
  let mut w2 = 0.0
  for n in 0..<length {
    let mid = (samples[0][n] + samples[1][n]) * level_in * 0.5
    let side = (samples[0][n] - samples[1][n]) * level_in * 0.5
    let oside = side * b0 + w1
    w1 = b1 * side + w2 + na1 * oside
    w2 = b2 * side + na2 * oside
    left[n] = (mid + oside) * level_out
    right[n] = (mid - oside) * level_out
  }
  Ok([left, right])
}
