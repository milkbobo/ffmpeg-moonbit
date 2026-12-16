// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aspectralstats.c
// and libavfilter/window_func.h.
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2015 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: per-frame spectral
// statistics over a windowed single-precision FFT.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) struct SpectralStats {
  mut mean : Float
  mut variance : Float
  mut centroid : Float
  mut spread : Float
  mut skewness : Float
  mut kurtosis : Float
  mut entropy : Float
  mut flatness : Float
  mut crest : Float
  mut flux : Float
  mut slope : Float
  mut decrease : Float
  mut rolloff : Float
}

///|
fn aspectralstats_absf(x : Float) -> Float {
  if x < Float::from_double(0.0) {
    -x
  } else {
    x
  }
}

///|
fn aspectralstats_sqrf(a : Float) -> Float {
  a * a
}

///|
fn aspectralstats_cbrf(a : Float) -> Float {
  a * a * a
}

///|
fn aspectralstats_sqrtf(x : Float) -> Float {
  Float::from_double(x.to_double().sqrt())
}

///|
fn aspectralstats_hypotf(x : Float, y : Float) -> Float {
  Float::from_double(
    @libavutil.av_hypot(x.to_double(), y.to_double()),
  )
}

///|
fn aspectralstats_snapshot(st : SpectralStats) -> SpectralStats {
  {
    mean: st.mean,
    variance: st.variance,
    centroid: st.centroid,
    spread: st.spread,
    skewness: st.skewness,
    kurtosis: st.kurtosis,
    entropy: st.entropy,
    flatness: st.flatness,
    crest: st.crest,
    flux: st.flux,
    slope: st.slope,
    decrease: st.decrease,
    rolloff: st.rolloff,
  }
}

///|
fn aspectralstats_zero() -> SpectralStats {
  let zero = Float::from_double(0.0)
  {
    mean: zero,
    variance: zero,
    centroid: zero,
    spread: zero,
    skewness: zero,
    kurtosis: zero,
    entropy: zero,
    flatness: zero,
    crest: zero,
    flux: zero,
    slope: zero,
    decrease: zero,
    rolloff: zero,
  }
}

///|
fn spectral_mean(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let mut sum = zero
  for n in 0..<size {
    sum = sum + spectral[n]
  }
  sum / Float::from_int(size)
}

///|
fn spectral_variance(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
  mean : Float,
) -> Float {
  let zero = Float::from_double(0.0)
  let mut sum = zero
  for n in 0..<size {
    sum = sum + aspectralstats_sqrf(spectral[n] - mean)
  }
  sum / Float::from_int(size)
}

///|
fn spectral_centroid(
  spectral : Array[Float],
  size : Int32,
  max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let scale = Float::from_int(max_freq) / Float::from_int(size)
  let mut num = zero
  let mut den = zero
  for n in 0..<size {
    num = num + spectral[n] * Float::from_int(n) * scale
    den = den + spectral[n]
  }
  if den <= eps {
    one
  } else {
    num / den
  }
}

///|
fn spectral_spread(
  spectral : Array[Float],
  size : Int32,
  max_freq : Int32,
  centroid : Float,
) -> Float {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let scale = Float::from_int(max_freq) / Float::from_int(size)
  let mut num = zero
  let mut den = zero
  for n in 0..<size {
    let d = Float::from_int(n) * scale - centroid
    num = num + spectral[n] * aspectralstats_sqrf(d)
    den = den + spectral[n]
  }
  if den <= eps {
    one
  } else {
    aspectralstats_sqrtf(num / den)
  }
}

///|
fn spectral_skewness(
  spectral : Array[Float],
  size : Int32,
  max_freq : Int32,
  centroid : Float,
  spread : Float,
) -> Float {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let scale = Float::from_int(max_freq) / Float::from_int(size)
  let mut num = zero
  let mut den = zero
  for n in 0..<size {
    let d = Float::from_int(n) * scale - centroid
    num = num + spectral[n] * aspectralstats_cbrf(d)
    den = den + spectral[n]
  }
  let den2 = den * aspectralstats_cbrf(spread)
  if den2 <= eps {
    one
  } else {
    num / den2
  }
}

///|
fn spectral_kurtosis(
  spectral : Array[Float],
  size : Int32,
  max_freq : Int32,
  centroid : Float,
  spread : Float,
) -> Float {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let scale = Float::from_int(max_freq) / Float::from_int(size)
  let mut num = zero
  let mut den = zero
  for n in 0..<size {
    let d = Float::from_int(n) * scale - centroid
    let d2 = aspectralstats_sqrf(d)
    num = num + spectral[n] * aspectralstats_sqrf(d2)
    den = den + spectral[n]
  }
  let sp2 = aspectralstats_sqrf(spread)
  let den2 = den * aspectralstats_sqrf(sp2)
  if den2 <= eps {
    one
  } else {
    num / den2
  }
}

///|
fn spectral_entropy(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let mut num = zero
  for n in 0..<size {
    num = num + spectral[n] * @libavutil.av_logf(spectral[n] + eps)
  }
  let den = @libavutil.av_logf(Float::from_int(size))
  if den <= eps {
    one
  } else {
    -num / den
  }
}

///|
fn spectral_flatness(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let mut num = zero
  let mut den = zero
  for n in 0..<size {
    let v = eps + spectral[n]
    num = num + @libavutil.av_logf(v)
    den = den + v
  }
  num = num / Float::from_int(size)
  den = den / Float::from_int(size)
  num = @libavutil.av_expf(num)
  if den <= eps {
    zero
  } else {
    num / den
  }
}

///|
fn spectral_crest(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let mut max = zero
  let mut mean = zero
  for n in 0..<size {
    if spectral[n] > max {
      max = spectral[n]
    }
    mean = mean + spectral[n]
  }
  mean = mean / Float::from_int(size)
  if mean <= eps {
    zero
  } else {
    max / mean
  }
}

///|
fn spectral_flux(
  spectral : Array[Float],
  prev_spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let mut sum = zero
  for n in 0..<size {
    sum = sum + aspectralstats_sqrf(spectral[n] - prev_spectral[n])
  }
  aspectralstats_sqrtf(sum)
}

///|
fn spectral_slope(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let mean_freq = Float::from_int(size) * Float::from_double(0.5)
  let mut mean_spectral = zero
  let mut num = zero
  let mut den = zero
  for n in 0..<size {
    mean_spectral = mean_spectral + spectral[n]
  }
  mean_spectral = mean_spectral / Float::from_int(size)
  for n in 0..<size {
    let q = (Float::from_int(n) - mean_freq) / mean_freq
    num = num + q * (spectral[n] - mean_spectral)
    den = den + aspectralstats_sqrf(q)
  }
  if aspectralstats_absf(den) <= eps {
    zero
  } else {
    num / den
  }
}

///|
fn spectral_decrease(
  spectral : Array[Float],
  size : Int32,
  _max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let eps = Float::from_double(1.1920928955078125e-7)
  let mut num = zero
  let mut den = zero
  for n in 1..<size {
    num = num + (spectral[n] - spectral[0]) / Float::from_int(n)
    den = den + spectral[n]
  }
  if den <= eps {
    zero
  } else {
    num / den
  }
}

///|
fn spectral_rolloff(
  spectral : Array[Float],
  size : Int32,
  max_freq : Int32,
) -> Float {
  let zero = Float::from_double(0.0)
  let scale = Float::from_int(max_freq) / Float::from_int(size)
  let mut norm = zero
  let mut sum = zero
  let mut idx : Int32 = 0
  for n in 0..<size {
    norm = norm + spectral[n]
  }
  norm = norm * Float::from_double(0.85)
  for n in 0..<size {
    sum = sum + spectral[n]
    if sum >= norm {
      idx = n
      break
    }
  }
  Float::from_int(idx) * scale
}

///|
priv struct AspectralStatsChannel {
  fft : @libavutil.AvTxFloat
  fft_in : Array[Float]
  fft_out : Array[Float]
  window : Array[Float]
  magnitude : Array[Float]
  prev_magnitude : Array[Float]
  mut stats : SpectralStats
}

///|
/// The frame metadata of `aspectralstats`: one entry per consumed frame and
/// channel, with the 13 spectral statistics. Audio samples pass through
/// unchanged; up to 13 bits of `measure` select which statistics update.
/// Vanilla FFT lengths that are not powers of two are rejected, like the
/// other `AvTxFloat` filters in this project.
pub fn audio_aspectralstats(
  samples : Array[Array[Double]],
  win_size~ : Int32 = 2048,
  win_func~ : WindowFunc = WFUNC_HANNING,
  overlap~ : Float = Float::from_double(0.5),
  measure~ : UInt64 = 0xffffffffffffffffUL,
  sample_rate~ : Int32,
) -> Result[Array[Array[SpectralStats]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("aspectralstats requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("aspectralstats requires a positive sample rate")
  }
  guard win_size >= 32 && win_size <= 65536 else {
    return Err("aspectralstats window size must be between 32 and 65536")
  }
  guard (win_size & (win_size - 1)) == 0 else {
    return Err("aspectralstats window size must be a power of two")
  }
  guard overlap >= Float::from_double(0.0) &&
    overlap <= Float::from_double(1.0) else {
    return Err("aspectralstats overlap must be between 0 and 1")
  }
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let (window_lut, default_overlap) = generate_window_func(
    win_size.to_int(),
    win_func,
  )
  let mut actual_overlap = overlap
  if actual_overlap == one {
    actual_overlap = default_overlap
  }
  let hop_size = (Float::from_int(win_size) * (one - actual_overlap)).to_int()
  guard hop_size > 0 else {
    return Err("aspectralstats overlap leaves no samples per hop")
  }
  let channels = samples.length()
  let states = Array::makei(channels, _ => {
    {
      fft: @libavutil.AvTxFloat::init(
        kind=AvTxFFT,
        inv=false,
        len=win_size,
      ).unwrap(),
      fft_in: Array::make(2 * win_size, zero),
      fft_out: Array::make(2 * win_size, zero),
      window: Array::make(win_size, zero),
      magnitude: Array::make(win_size, zero),
      prev_magnitude: Array::make(win_size, zero),
      stats: aspectralstats_zero(),
    }
  })
  let offset = win_size - hop_size
  let size = win_size / 2
  let scale = one / Float::from_int(win_size)
  let max_freq = sample_rate / 2
  let frames : Array[Array[SpectralStats]] = []
  let mut start = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < hop_size { remaining } else { hop_size }
    for ch in 0..<channels {
      let state = states[ch]
      let window = state.window
      for i in 0..<offset {
        window[i] = window[i + hop_size]
      }
      for i in 0..<nb_samples {
        window[offset + i] = Float::from_double(samples[ch][start + i])
      }
      for i in nb_samples..<hop_size {
        window[offset + i] = zero
      }
      let fin = state.fft_in
      for n in 0..<win_size {
        fin[2 * n] = window[n] * window_lut[n]
        fin[2 * n + 1] = zero
      }
      state.fft.run(state.fft_out, fin)
      let fout = state.fft_out
      for n in 0..<(win_size / 2) {
        fout[2 * n] = fout[2 * n] * scale
        fout[2 * n + 1] = fout[2 * n + 1] * scale
      }
      let magnitude = state.magnitude
      for n in 0..<(win_size / 2) {
        magnitude[n] = aspectralstats_hypotf(fout[2 * n], fout[2 * n + 1])
      }
      let st = state.stats
      if (measure & (1UL << 0)) != 0UL || (measure & (1UL << 1)) != 0UL {
        st.mean = spectral_mean(magnitude, size, max_freq)
      }
      if (measure & (1UL << 1)) != 0UL {
        st.variance = spectral_variance(magnitude, size, max_freq, st.mean)
      }
      if (measure & (1UL << 2)) != 0UL ||
        (measure & (1UL << 3)) != 0UL ||
        (measure & (1UL << 4)) != 0UL ||
        (measure & (1UL << 5)) != 0UL {
        st.centroid = spectral_centroid(magnitude, size, max_freq)
      }
      if (measure & (1UL << 3)) != 0UL ||
        (measure & (1UL << 4)) != 0UL ||
        (measure & (1UL << 5)) != 0UL {
        st.spread = spectral_spread(magnitude, size, max_freq, st.centroid)
      }
      if (measure & (1UL << 4)) != 0UL {
        st.skewness = spectral_skewness(
          magnitude,
          size,
          max_freq,
          st.centroid,
          st.spread,
        )
      }
      if (measure & (1UL << 5)) != 0UL {
        st.kurtosis = spectral_kurtosis(
          magnitude,
          size,
          max_freq,
          st.centroid,
          st.spread,
        )
      }
      if (measure & (1UL << 6)) != 0UL {
        st.entropy = spectral_entropy(magnitude, size, max_freq)
      }
      if (measure & (1UL << 7)) != 0UL {
        st.flatness = spectral_flatness(magnitude, size, max_freq)
      }
      if (measure & (1UL << 8)) != 0UL {
        st.crest = spectral_crest(magnitude, size, max_freq)
      }
      if (measure & (1UL << 9)) != 0UL {
        st.flux = spectral_flux(magnitude, state.prev_magnitude, size, max_freq)
      }
      if (measure & (1UL << 10)) != 0UL {
        st.slope = spectral_slope(magnitude, size, max_freq)
      }
      if (measure & (1UL << 11)) != 0UL {
        st.decrease = spectral_decrease(magnitude, size, max_freq)
      }
      if (measure & (1UL << 12)) != 0UL {
        st.rolloff = spectral_rolloff(magnitude, size, max_freq)
      }
      for n in 0..<win_size {
        state.prev_magnitude[n] = magnitude[n]
      }
      state.stats = st
    }
    let frame_stats : Array[SpectralStats] = []
    for ch in 0..<channels {
      frame_stats.push(aspectralstats_snapshot(states[ch].stats))
    }
    frames.push(frame_stats)
    start += nb_samples
  }
  Ok(frames)
}
