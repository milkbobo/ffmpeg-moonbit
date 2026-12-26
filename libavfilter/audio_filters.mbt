///|
/// Return the retained half-open range after trimming leading and trailing
/// silence. Every channel must be below the threshold for a sample to count
/// as silence. A completely silent clip returns an empty range if it meets
/// the minimum duration. Interior silence is preserved. All planes must
/// contain the same number of samples.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn audio_trim_range(
  samples : Array[Array[Double]],
  threshold : Double,
  minimum : Int32,
) -> (Int32, Int32) {
  guard samples.get(0) is Some(first) else { return (0, 0) }
  let length = first.length()
  let mut start = 0
  while start < length && samples.all(plane => plane[start].abs() < threshold) {
    start += 1
  }
  if start == length {
    return if length >= minimum { (length, length) } else { (0, length) }
  }
  let mut end = length
  while end > start && samples.all(plane => plane[end - 1].abs() < threshold) {
    end -= 1
  }
  (
    if start >= minimum {
      start
    } else {
      0
    },
    if length - end >= minimum {
      end
    } else {
      length
    },
  )
}

///|
/// Mix two planar PCM inputs at the same sample rate, starting both at zero.
/// Output follows the longer input. Mono is duplicated if either input is
/// stereo. The main input has unit weight and the secondary uses `weight`.
pub fn audio_mix(
  primary : Array[Array[Double]],
  secondary : Array[Array[Double]],
  weight : Double,
) -> Result[Array[Array[Double]], String] {
  guard primary.length() >= 1 &&
    primary.length() <= 2 &&
    secondary.length() >= 1 &&
    secondary.length() <= 2 else {
    return Err("mix supports mono and stereo inputs")
  }
  let channels = primary.length().max(secondary.length())
  let a_length = primary[0].length()
  let b_length = secondary[0].length()
  guard primary.all(plane => plane.length() == a_length) &&
    secondary.all(plane => plane.length() == b_length) else {
    return Err("mix requires equal plane lengths within each input")
  }
  Ok(
    Array::makei(channels, fn(channel) {
      let a = primary[channel.min(primary.length() - 1)]
      let b = secondary[channel.min(secondary.length() - 1)]
      af_mix_plane(a, b, weight)
    }),
  )
}

///|
/// Apply linear fades in place. Each duration is in sample intervals.
/// The endpoint samples reach zero and overlapping fades multiply. All
/// planes must contain the same number of samples.
pub fn audio_fade(
  samples : Array[Array[Double]],
  fade_in : Int32,
  fade_out : Int32,
) -> Unit {
  guard samples.get(0) is Some(first) && !first.is_empty() else { return }
  let end = first.length() - 1
  let head = fade_in.min(end)
  let tail = fade_out.min(end)
  if fade_in > 0 {
    for i in 0..<=head {
      let gain = if head == 0 { 0.0 } else { i.to_double() / head.to_double() }
      for plane in samples {
        plane[i] *= gain
      }
    }
  }
  if fade_out > 0 {
    for i in 0..<=tail {
      let gain = if tail == 0 { 0.0 } else { i.to_double() / tail.to_double() }
      for plane in samples {
        plane[end - i] *= gain
      }
    }
  }
}

///|
/// Return the largest absolute PCM sample across all channels.
pub fn audio_sample_peak(samples : Array[Array[Double]]) -> Double {
  let mut peak = 0.0
  for plane in samples {
    peak = peak.max(af_plane_peak(plane))
  }
  peak
}

///|
/// Apply a constant gain in the 32-bit float domain, like FFmpeg's
/// `volume` filter (which only accepts float samples): every sample and
/// the gain are reduced to `Float` before the single multiplication.
///
/// ```mbt check
/// test {
///   let pcm = [[0.25, -0.5, 1.0]]
///   @libavfilter.audio_volume(pcm, 0.5)
///   assert_eq(pcm, [[0.125, -0.25, 0.5]])
/// }
/// ```
pub fn audio_volume(samples : Array[Array[Double]], gain : Double) -> Unit {
  if gain == 1.0 {
    return
  }
  let multiplier = Float::from_double(gain)
  for plane in samples {
    for i in 0..<plane.length() {
      plane[i] = (Float::from_double(plane[i]) * multiplier).to_double()
    }
  }
}

///|
/// The integer sample formats `volume` supports with `precision=fixed`.
pub(all) enum AudioVolumeFormat {
  UInt8
  Int16
  Int32
}

///|
fn audio_volume_clip(value : Int64, low : Int64, high : Int64) -> Int64 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// `(int)(volume * 256 + 0.5)` from `af_volume.c`'s `set_volume`, C cast
/// truncating toward zero.
fn audio_volume_fixed_gain(gain : Double) -> Int64 {
  let scaled = gain * 256.0 + 0.5
  let truncated = if scaled >= 0.0 {
    scaled.floor()
  } else {
    -((-scaled).floor())
  }
  if truncated >= 2147483647.0 {
    2147483647L
  } else if truncated <= -2147483648.0 {
    -2147483648L
  } else {
    truncated.to_int64()
  }
}

///|
/// Apply a constant double-precision gain, like `volume` with
/// `precision=double`: one double multiplication per sample.
pub fn audio_volume_double(
  samples : Array[Array[Double]],
  gain : Double,
) -> Unit {
  if gain == 1.0 {
    return
  }
  for plane in samples {
    for i in 0..<plane.length() {
      plane[i] *= gain
    }
  }
}

///|
/// Apply a constant gain in 8-bit fixed point, like `volume` with
/// `precision=fixed` (`af_volume.c`'s `scale_samples_*`). `format` is the
/// integer format of the link: the samples hold values already converted
/// to that format.
pub fn audio_volume_fixed(
  samples : Array[Array[Double]],
  gain : Double,
  format : AudioVolumeFormat,
) -> Unit {
  let volume_i = audio_volume_fixed_gain(gain)
  // `volume_i == 256` is unity (the filter skips it); a non-positive
  // `volume_i` is not scaled in place upstream and yields silence.
  if volume_i == 256L {
    return
  }
  if volume_i <= 0L {
    for plane in samples {
      for i in 0..<plane.length() {
        plane[i] = 0.0
      }
    }
    return
  }
  for plane in samples {
    for i in 0..<plane.length() {
      let sample = plane[i]
      plane[i] = match format {
        UInt8 => {
          let raw = audio_volume_clip(
            astats_llrint(sample * 128.0) + 128L,
            0L,
            255L,
          )
          let scaled = ((raw - 128L) * volume_i + 128L) >> 8
          let out = audio_volume_clip(scaled + 128L, 0L, 255L)
          (out.to_double() - 128.0) / 128.0
        }
        Int16 => {
          let raw = audio_volume_clip(
            astats_llrint(sample * 32768.0),
            -32768L,
            32767L,
          )
          let scaled = (raw * volume_i + 128L) >> 8
          let out = audio_volume_clip(scaled, -32768L, 32767L)
          out.to_double() / 32768.0
        }
        Int32 => {
          let raw = audio_volume_clip(
            astats_llrint(sample * 2147483648.0),
            -2147483648L,
            2147483647L,
          )
          let scaled = (raw * volume_i + 128L) >> 8
          let out = audio_volume_clip(scaled, -2147483648L, 2147483647L)
          out.to_double() / 2147483648.0
        }
      }
    }
  }
}

///|
/// Apply a constant gain in place, reducing the gain when the requested
/// gain would exceed the linear sample-peak ceiling. Return the actual gain.
pub fn audio_apply_gain(
  samples : Array[Array[Double]],
  gain : Double,
  ceiling : Double,
) -> Double {
  let peak = audio_sample_peak(samples)
  let applied = if peak > 0.0 { gain.min(ceiling / peak) } else { gain }
  if applied != 1.0 {
    for plane in samples {
      af_plane_gain(plane, applied)
    }
  }
  applied
}

///|
#cfg(any(target="native", target="wasm"))
fn af_mix_plane(a : Array[Double], b : Array[Double], weight : Double) -> Array[Double] {
  af_mix_plane_v128(a, b, weight)
}

///|
#cfg(not(any(target="native", target="wasm")))
fn af_mix_plane(a : Array[Double], b : Array[Double], weight : Double) -> Array[Double] {
  let a_length = a.length()
  let b_length = b.length()
  let length = a_length.max(b_length)
  Array::makei(length, fn(index) {
    let dry = if index < a_length { a[index] } else { 0.0 }
    let wet = if index < b_length { b[index] } else { 0.0 }
    dry + wet * weight
  })
}

///|
#cfg(any(target="native", target="wasm"))
fn af_plane_peak(plane : Array[Double]) -> Double {
  af_sample_peak_v128(plane)
}

///|
#cfg(not(any(target="native", target="wasm")))
fn af_plane_peak(plane : Array[Double]) -> Double {
  let mut peak = 0.0
  for sample in plane {
    peak = peak.max(sample.abs())
  }
  peak
}

///|
#cfg(any(target="native", target="wasm"))
fn af_plane_gain(plane : Array[Double], gain : Double) -> Unit {
  af_apply_gain_v128(plane, gain)
}

///|
#cfg(not(any(target="native", target="wasm")))
fn af_plane_gain(plane : Array[Double], gain : Double) -> Unit {
  for i in 0..<plane.length() {
    plane[i] *= gain
  }
}
