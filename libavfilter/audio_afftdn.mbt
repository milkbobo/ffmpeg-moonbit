// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_afftdn.c.
// Copyright (c) 2018 The FFmpeg Project
// MoonBit port by the project contributors, 2026-12-14: FFT denoiser in the
// C operation order. The double path runs the reference's double real DFT
// (`AvTxDouble`), the float path its AVX2 float real DFT (`AvTxFloat`); in
// the float path every value the reference stores in a float frame, window
// or spectrum is narrowed to one, so the planes carry float values only.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR THE PURPOSE.

///|
#derive(Eq, Debug)
pub(all) enum FftDnNoiseType {
  FftDnWhite
  FftDnVinyl
  FftDnShellac
  FftDnCustom
}

///|
#derive(Eq, Debug)
pub(all) enum FftDnOutputMode {
  FftDnIn
  FftDnOut
  FftDnNoise
}

///|
#derive(Eq, Debug)
pub(all) enum FftDnNoiseLink {
  FftDnLinkNone
  FftDnLinkMin
  FftDnLinkMax
  FftDnLinkAverage
}

///|
#derive(Eq, Debug)
pub(all) enum FftDnSampleNoise {
  FftDnSampleNone
  FftDnSampleStart
  FftDnSampleStop
}

///|
pub(all) struct FftDnResult {
  pcm : Array[Array[Double]]
  /// The noise profiles a `stop` sampling step fitted, per channel, and
  /// the lines upstream logs while configuring.
  profiles : Array[Array[Double]]
  log : Array[String]
}

///|
priv struct FftDnChannel {
  band_noise : Array[Double]
  noise_band_auto_var : Array[Double]
  noise_band_norm : Array[Double]
  noise_band_avr : Array[Double]
  noise_band_avi : Array[Double]
  noise_band_var : Array[Double]
  amt : Array[Double]
  band_amt : Array[Double]
  band_excit : Array[Double]
  gain : Array[Double]
  smoothed_gain : Array[Double]
  prior : Array[Double]
  prior_band_excit : Array[Double]
  clean_data : Array[Double]
  noisy_data : Array[Double]
  out_samples : Array[Double]
  spread_function : Array[Double]
  abs_var : Array[Double]
  rel_var : Array[Double]
  min_abs_var : Array[Double]
  fft_in_d : Array[Double]
  fft_out_d : Array[Double]
  fft_in_f : Array[Float]
  fft_out_f : Array[Float]
  fft : @libavutil.AvTxDouble?
  ifft : @libavutil.AvTxDouble?
  fftf : @libavutil.AvTxFloat?
  ifftf : @libavutil.AvTxFloat?
  noise_reduction : Double
  mut last_noise_reduction : Double
  mut noise_floor : Double
  mut last_noise_floor : Double
  residual_floor : Double
  mut last_residual_floor : Double
  mut max_gain : Double
  mut max_var : Double
  mut gain_scale : Double
  mut profile : Array[Double]?
}

///|
priv struct FftDnState {
  single : Bool
  track_noise : Bool
  track_residual : Bool
  output_mode : FftDnOutputMode
  noise_floor_link : FftDnNoiseLink
  ratio : Double
  gain_smooth : Int32
  floor_offset : Double
  mut sample_noise_mode : FftDnSampleNoise
  mut sample_noise : Bool
  mut sample_noise_blocks : Int32
  sample_rate : Float
  sample_advance : Int32
  window_length : Int32
  fft_length : Int32
  fft_length2 : Int32
  bin_count : Int32
  number_of_bands : Int32
  band_centre : Array[Int32]
  bin2band : Array[Int32]
  window : Array[Double]
  band_alpha : Array[Double]
  band_beta : Array[Double]
  floor : Double
  sample_floor : Double
  mut frame_count_out : Int64
  noise_band_edge : Array[Int32]
  mut noise_band_count : Int32
  matrix_a : Array[Double]
  vector_b : Array[Double]
  matrix_b : Array[Double]
  matrix_c : Array[Double]
  winframe : Array[Array[Double]]
  chan : Array[FftDnChannel]
}

///|
let fft_dn_c : Double = 2.302585092994046 * 0.1

///|
fn fft_dn_lrint(x : Double) -> Int32 {
  let magic = 6755399441055744.0
  (x + magic - magic).to_int()
}

///|
fn fft_dn_clipd(x : Double, min : Double, max : Double) -> Double {
  if x < min {
    min
  } else if x > max {
    max
  } else {
    x
  }
}

///|
/// `factor`: the in-place LU factorization of a `size` by `size` matrix.
fn fft_dn_factor(array : Array[Double], size : Int32) -> Unit {
  for i in 0..<(size - 1) {
    for j in (i + 1)..<size {
      let d = array[j + i * size] / array[i + i * size]
      array[j + i * size] = d
      for k in (i + 1)..<size {
        array[j + k * size] -= d * array[i + k * size]
      }
    }
  }
}

///|
/// `solve`: forward and back substitution on the factored matrix.
fn fft_dn_solve(
  matrix : Array[Double],
  vector : Array[Double],
  size : Int32,
) -> Unit {
  for i in 0..<(size - 1) {
    for j in (i + 1)..<size {
      vector[j] -= matrix[j + i * size] * vector[i]
    }
  }
  vector[size - 1] /= matrix[size * size - 1]
  let mut i = size - 2
  while i >= 0 {
    let mut d = vector[i]
    for j in (i + 1)..<size {
      d -= matrix[i + j * size] * vector[j]
    }
    vector[i] = d / matrix[i + i * size]
    i -= 1
  }
}

///|
fn fft_dn_get_band_noise(
  band_centre : Array[Int32],
  band : Int32,
  a : Double,
  b : Double,
  c : Double,
) -> Double {
  let centre = band_centre[band].to_double()
  let mut d1 = a / centre
  d1 = 10.0 * @libavutil.av_log(1.0 + d1 * d1) / 2.302585092994046
  let mut d2 = b / centre
  d2 = 10.0 * @libavutil.av_log(1.0 + d2 * d2) / 2.302585092994046
  let mut d3 = centre / c
  d3 = 10.0 * @libavutil.av_log(1.0 + d3 * d3) / 2.302585092994046
  -d1 + d2 - d3
}

///|
fn fft_dn_freq2bark(x : Double) -> Double {
  let d = x / 7500.0
  13.0 * @libavutil.av_atan(7.6e-4 * x) + 3.5 * @libavutil.av_atan(d * d)
}

///|
/// `process_get_band_noise`: the noise of one of the 15 profile bands, or
/// the polynomial extrapolation beyond them.
fn fft_dn_process_get_band_noise(
  state : FftDnState,
  dn : FftDnChannel,
  band : Int32,
) -> Double {
  if band < 15 {
    return dn.band_noise[band]
  }
  let mut i = 0
  for j in 0..<5 {
    let mut sum = 0.0
    for k in 0..<15 {
      sum += state.matrix_b[i] * dn.band_noise[k]
      i += 1
    }
    state.vector_b[j] = sum
  }
  fft_dn_solve(state.matrix_a, state.vector_b, 5)
  let mut f = 0.5 *
    state.sample_rate.to_double() /
    state.band_centre[14].to_double()
  f = 15.0 + @libavutil.av_log(f / 1.5) / @libavutil.av_log(1.5)
  let mut sum = 0.0
  let mut product = 1.0
  for j in 0..<5 {
    sum += product * state.vector_b[j]
    product *= f
  }
  sum
}

///|
fn fft_dn_limit_gain(a : Double, b : Double) -> Double {
  if a > 1.0 {
    return (b * a - 1.0) / (b + a - 2.0)
  }
  if a < 1.0 {
    return (b * a - 2.0 * a + 1.0) / (b - a)
  }
  1.0
}

///|
/// `set_band_parameters`.
fn fft_dn_set_band_parameters(state : FftDnState, dn : FftDnChannel) -> Unit {
  let mut band_noise = fft_dn_process_get_band_noise(state, dn, 0)
  let mut d5 = 0.0
  let mut i = 0
  let mut j = 0
  let mut k = 0
  let mut d2 = 0.0
  for m in j..<state.bin_count {
    if m == j {
      i = j
      d5 = band_noise
      if k >= 15 {
        j = state.bin_count
      } else {
        j = (Float::from_int(state.fft_length * fft_dn_band_centre(state, k)) /
        state.sample_rate).to_int()
      }
      d2 = (j - i).to_double()
      band_noise = fft_dn_process_get_band_noise(state, dn, k)
      k += 1
    }
    let d3 = (j - m).to_double() / d2
    let d4 = (m - i).to_double() / d2
    dn.rel_var[m] = @libavutil.av_exp((d5 * d3 + band_noise * d4) * fft_dn_c)
  }
  for i in 0..<15 {
    dn.noise_band_auto_var[i] = dn.max_var *
      @libavutil.av_exp(
        (fft_dn_process_get_band_noise(state, dn, i) - 2.0) * fft_dn_c,
      )
  }
}

///|
/// `set_parameters`.
fn fft_dn_set_parameters(
  state : FftDnState,
  dn : FftDnChannel,
  force~ : Bool,
  update_auto_var~ : Bool,
) -> Unit {
  let mut update_var = force
  if dn.last_noise_floor != dn.noise_floor {
    dn.last_noise_floor = dn.noise_floor
  }
  if state.track_residual {
    dn.last_noise_floor = if dn.last_noise_floor > dn.residual_floor {
      dn.last_noise_floor
    } else {
      dn.residual_floor
    }
  }
  dn.max_var = state.floor *
    @libavutil.av_exp((100.0 + dn.last_noise_floor) * fft_dn_c)
  if update_auto_var {
    for i in 0..<15 {
      dn.noise_band_auto_var[i] = dn.max_var *
        @libavutil.av_exp(
          (fft_dn_process_get_band_noise(state, dn, i) - 2.0) * fft_dn_c,
        )
    }
  }
  if state.track_residual {
    if update_var || dn.last_residual_floor != dn.residual_floor {
      update_var = true
      dn.last_residual_floor = dn.residual_floor
      let diff = dn.last_noise_floor - dn.last_residual_floor + 100.0
      dn.last_noise_reduction = if diff > 0.0 { diff } else { 0.0 }
      dn.max_gain = @libavutil.av_exp(
        dn.last_noise_reduction * (0.5 * fft_dn_c),
      )
    }
  } else if update_var || dn.noise_reduction != dn.last_noise_reduction {
    update_var = true
    dn.last_noise_reduction = dn.noise_reduction
    dn.last_residual_floor = fft_dn_clipd(
      dn.last_noise_floor - dn.last_noise_reduction,
      -80.0,
      -20.0,
    )
    dn.max_gain = @libavutil.av_exp(dn.last_noise_reduction * (0.5 * fft_dn_c))
  }
  dn.gain_scale = 1.0 / (dn.max_gain * dn.max_gain)
  if update_var {
    fft_dn_set_band_parameters(state, dn)
    for i in 0..<state.bin_count {
      dn.abs_var[i] = if dn.max_var * dn.rel_var[i] > 1.0 {
        dn.max_var * dn.rel_var[i]
      } else {
        1.0
      }
      dn.min_abs_var[i] = dn.gain_scale * dn.abs_var[i]
    }
  }
}

///|
/// The real and imaginary part of bin `i`, widened to double.
fn fft_dn_re(dn : FftDnChannel, i : Int32) -> Double {
  if dn.fft_out_f.length() > 0 {
    dn.fft_out_f[2 * i].to_double()
  } else {
    dn.fft_out_d[2 * i]
  }
}

///|
fn fft_dn_im(dn : FftDnChannel, i : Int32) -> Double {
  if dn.fft_out_f.length() > 0 {
    dn.fft_out_f[2 * i + 1].to_double()
  } else {
    dn.fft_out_d[2 * i + 1]
  }
}

///|
/// `process_frame`: the gain rule over one window of every band.
fn fft_dn_process_frame(
  state : FftDnState,
  dn : FftDnChannel,
  track_noise : Bool,
) -> Unit {
  let ratio = if state.frame_count_out > 0L { state.ratio } else { 1.0 }
  let rratio = 1.0 - ratio
  for i in 0..<state.bin_count {
    let mag = @libavutil.av_hypot(fft_dn_re(dn, i), fft_dn_im(dn, i))
    dn.noisy_data[i] = mag
    let power = mag * mag
    let mag_abs_var = power / dn.abs_var[i]
    let excess = if mag_abs_var - 1.0 > 0.0 { mag_abs_var - 1.0 } else { 0.0 }
    let new_mag_abs_var = ratio * dn.prior[i] + rratio * excess
    let new_gain = new_mag_abs_var / (1.0 + new_mag_abs_var)
    let sqr_new_gain = new_gain * new_gain
    dn.prior[i] = mag_abs_var * sqr_new_gain
    dn.clean_data[i] = power * sqr_new_gain
    dn.gain[i] = new_gain
  }
  if track_noise {
    let (num, den) = fft_dn_spectral_flatness(state, dn.noisy_data)
    let flatness = num / den
    if flatness > 0.8 {
      let offset = state.floor_offset *
        fft_dn_floor_offset(state, dn.noisy_data, den)
      let new_floor = fft_dn_clipd(
        10.0 * @libavutil.av_log10(den) - 100.0 + offset,
        -90.0,
        -20.0,
      )
      dn.noise_floor = 0.1 * new_floor + dn.noise_floor * 0.9
      fft_dn_set_parameters(state, dn, force=true, update_auto_var=true)
    }
  }
  for i in 0..<state.number_of_bands {
    dn.band_excit[i] = 0.0
    dn.band_amt[i] = 0.0
  }
  for i in 0..<state.bin_count {
    let band = state.bin2band[i]
    dn.band_excit[band] += dn.clean_data[i]
  }
  for i in 0..<state.number_of_bands {
    let smoothed = state.band_alpha[i] * dn.band_excit[i] +
      state.band_beta[i] * dn.prior_band_excit[i]
    dn.band_excit[i] = if smoothed > dn.band_excit[i] {
      smoothed
    } else {
      dn.band_excit[i]
    }
    dn.prior_band_excit[i] = dn.band_excit[i]
  }
  let mut i = 0
  for j in 0..<state.number_of_bands {
    for k in 0..<state.number_of_bands {
      dn.band_amt[j] += dn.spread_function[i] * dn.band_excit[k]
      i += 1
    }
  }
  for i in 0..<state.bin_count {
    dn.amt[i] = dn.band_amt[state.bin2band[i]]
  }
  for i in 0..<state.bin_count {
    if dn.amt[i] > dn.abs_var[i] {
      dn.gain[i] = 1.0
    } else if dn.amt[i] > dn.min_abs_var[i] {
      let limit = (dn.abs_var[i] / dn.amt[i]).sqrt()
      dn.gain[i] = fft_dn_limit_gain(dn.gain[i], limit)
    } else {
      dn.gain[i] = fft_dn_limit_gain(dn.gain[i], dn.max_gain)
    }
  }
  for i in 0..<state.bin_count {
    dn.smoothed_gain[i] = dn.gain[i]
  }
  let r = state.gain_smooth
  if r > 0 {
    for i in r..<(state.bin_count - r) {
      let gc = dn.gain[i]
      let mut num = 0.0
      let mut den = 0.0
      for j in -r..<=r {
        let g = dn.gain[i + j]
        let d = 1.0 - (g - gc).abs()
        num += g * d
        den += d
      }
      dn.smoothed_gain[i] = num / den
    }
  }
  if state.single {
    for i in 0..<state.bin_count {
      let new_gain = Float::from_double(dn.smoothed_gain[i])
      dn.fft_out_f[2 * i] = dn.fft_out_f[2 * i] * new_gain
      dn.fft_out_f[2 * i + 1] = dn.fft_out_f[2 * i + 1] * new_gain
    }
  } else {
    for i in 0..<state.bin_count {
      let new_gain = dn.smoothed_gain[i]
      dn.fft_out_d[2 * i] *= new_gain
      dn.fft_out_d[2 * i + 1] *= new_gain
    }
  }
}

///|
/// `spectral_flatness`: the geometric and the arithmetic mean of the bins
/// above the floor.
fn fft_dn_spectral_flatness(
  state : FftDnState,
  spectral : Array[Double],
) -> (Double, Double) {
  let mut num = 0.0
  let mut den = 0.0
  let mut size = 0
  for n in 0..<state.bin_count {
    let v = spectral[n]
    if v > state.floor {
      num += @libavutil.av_log(v)
      den += v
      size += 1
    }
  }
  if size < 1 {
    size = 1
  }
  let size = size.to_double()
  num /= size
  den /= size
  (@libavutil.av_exp(num), den)
}

///|
/// `floor_offset`: the largest distance from the mean, relative to it.
fn fft_dn_floor_offset(
  state : FftDnState,
  s : Array[Double],
  mean : Double,
) -> Double {
  let mut offset = 0.0
  for n in 0..<state.bin_count {
    let p = (s[n] - mean).abs()
    if p > offset {
      offset = p
    }
  }
  offset / mean
}

///|
/// `read_custom_noise`: up to 15 float numbers separated by `|` or spaces;
/// it stops at the first that does not parse and logs that.
fn fft_dn_read_custom_noise(
  text : String,
  log : Array[String],
) -> Array[Double] {
  let band_noise = Array::make(15, 0.0)
  let mut i = 0
  for part in text.split("|") {
    for arg in part.split(" ") {
      if arg == "" {
        continue
      }
      if i >= 15 {
        break
      }
      let value = @string.parse_double(arg) catch {
        _ => {
          log.push("Custom band noise must be float.")
          return band_noise
        }
      }
      band_noise[i] = fft_dn_clipd(
        Float::from_double(value).to_double(),
        -24.0,
        24.0,
      )
      i += 1
    }
  }
  band_noise
}

///|
fn fft_dn_reduce_mean(band_noise : Array[Double]) -> Unit {
  let mut mean = 0.0
  for i in 0..<15 {
    mean += band_noise[i]
  }
  mean /= 15.0
  for i in 0..<15 {
    band_noise[i] -= mean
  }
}

///|
fn fft_dn_band_centre(state : FftDnState, band : Int32) -> Int32 {
  state.band_centre[band]
}

///|
fn fft_dn_band_edge(state : FftDnState, band : Int32) -> Int32 {
  let i = if band == 15 {
    fft_dn_lrint(state.band_centre[14].to_double() * 1.224745)
  } else {
    fft_dn_lrint(state.band_centre[band].to_double() / 1.224745)
  }
  if i < (state.sample_rate / 2.0).to_int() {
    i
  } else {
    (state.sample_rate / 2.0).to_int()
  }
}

///|
/// `config_input`: the fixed tables, the window and every channel's state.
fn fft_dn_new_state(
  samples : Array[Array[Double]],
  single~ : Bool,
  noise_reduction~ : Double,
  noise_floor~ : Double,
  noise_type~ : FftDnNoiseType,
  band_noise~ : Array[Double],
  residual_floor~ : Double,
  track_noise~ : Bool,
  track_residual~ : Bool,
  output_mode~ : FftDnOutputMode,
  ratio~ : Double,
  gain_smooth~ : Int32,
  band_multiplier~ : Double,
  floor_offset~ : Double,
  noise_floor_link~ : FftDnNoiseLink,
  sample_noise_mode~ : FftDnSampleNoise,
  sample_rate~ : Int32,
) -> FftDnState {
  let nb_channels = samples.length()
  let sample_rate_f = Float::from_int(sample_rate)
  let sample_advance = sample_rate / 80
  let window_length = 3 * sample_advance
  let mut fft_length2 = 1
  while fft_length2 < window_length {
    fft_length2 = fft_length2 * 2
  }
  let fft_length = fft_length2
  let bin_count = fft_length2 / 2 + 1
  let band_centre : Array[Int32] = Array::make(15, 0)
  band_centre[0] = 80
  for i in 1..<15 {
    let mut centre = fft_dn_lrint(1.5 * band_centre[i - 1].to_double() + 5.0)
    if centre < 1000 {
      centre = 10 * (centre / 10)
    } else if centre < 5000 {
      centre = 50 * ((centre + 20) / 50)
    } else if centre < 15000 {
      centre = 100 * ((centre + 45) / 100)
    } else {
      centre = 1000 * ((centre + 495) / 1000)
    }
    band_centre[i] = centre
  }
  let matrix_a = Array::make(25, 0.0)
  for j in 0..<5 {
    for k in 0..<5 {
      let mut sum = 0.0
      for m in 0..<15 {
        sum += @libavutil.av_pow(m.to_double(), (j + k).to_double())
      }
      matrix_a[j + k * 5] = sum
    }
  }
  fft_dn_factor(matrix_a, 5)
  let matrix_b = Array::makei(75, i => {
    @libavutil.av_pow((i % 15).to_double(), (i / 15).to_double())
  })
  let matrix_c = Array::makei(75, i => {
    @libavutil.av_pow((i / 5).to_double(), (i % 5).to_double())
  })
  let sdiv = band_multiplier
  let bin2band = Array::makei(bin_count, i => {
    fft_dn_lrint(
      sdiv *
      fft_dn_freq2bark(
        0.5 *
        i.to_double() *
        sample_rate_f.to_double() /
        fft_length2.to_double(),
      ),
    )
  })
  let number_of_bands = bin2band[bin_count - 1] + 1
  let p1 = @libavutil.av_pow(0.1, 2.5 / sdiv)
  let p2 = @libavutil.av_pow(0.1, 1.0 / sdiv)
  let min_gain = @libavutil.av_pow(0.1, 2.5)
  let max_gain = @libavutil.av_pow(0.1, 1.0)
  let chan = Array::makei(nb_channels, _ => {
    let noise : Array[Double] = (
      match noise_type {
        FftDnWhite => Array::make(15, 0.0)
        FftDnVinyl =>
          Array::makei(15, i => {
            fft_dn_get_band_noise(band_centre, i, 50.0, 500.5, 2125.0)
          })
        FftDnShellac =>
          Array::makei(15, i => {
            fft_dn_get_band_noise(band_centre, i, 1.0, 500.0, 1.0e10)
          })
        // Every channel owns its copy: the profile step rewrites it.
        FftDnCustom => Array::makei(15, i => band_noise[i])
      } : Array[Double])
    fft_dn_reduce_mean(noise)
    (
      {
        band_noise: noise,
        noise_band_auto_var: Array::make(15, 0.0),
        noise_band_norm: Array::make(15, 0.0),
        noise_band_avr: Array::make(15, 0.0),
        noise_band_avi: Array::make(15, 0.0),
        noise_band_var: Array::make(15, 0.0),
        amt: Array::make(bin_count, 0.0),
        band_amt: Array::make(number_of_bands, 0.0),
        band_excit: Array::make(number_of_bands, 0.0),
        gain: Array::make(bin_count, 0.0),
        smoothed_gain: Array::make(bin_count, 0.0),
        prior: Array::make(bin_count, 0.0),
        prior_band_excit: Array::make(number_of_bands, 0.0),
        clean_data: Array::make(bin_count, 0.0),
        noisy_data: Array::make(bin_count, 0.0),
        out_samples: Array::make(fft_length * 2, 0.0),
        abs_var: Array::make(bin_count, 0.0),
        rel_var: Array::make(bin_count, 0.0),
        min_abs_var: Array::make(bin_count, 0.0),
        spread_function: Array::makei(number_of_bands * number_of_bands, i => {
          let m = i / number_of_bands
          let n = i % number_of_bands
          if n < m {
            @libavutil.av_pow(p2, (m - n).to_double())
          } else if n > m {
            @libavutil.av_pow(p1, (n - m).to_double())
          } else {
            1.0
          }
        }),
        fft_in_d: if single {
          []
        } else {
          Array::make(fft_length2, 0.0)
        },
        fft_out_d: if single {
          []
        } else {
          Array::make(2 * (fft_length2 + 1), 0.0)
        },
        fft_in_f: if single {
          Array::make(fft_length2, Float::from_double(0.0))
        } else {
          []
        },
        fft_out_f: if single {
          Array::make(2 * (fft_length2 + 1), Float::from_double(0.0))
        } else {
          []
        },
        fft: if single {
          None
        } else {
          Some(
            @libavutil.AvTxDouble::init(
              kind=AvTxDoubleRDFT,
              inv=false,
              len=fft_length2,
            ).unwrap(),
          )
        },
        ifft: if single {
          None
        } else {
          Some(
            @libavutil.AvTxDouble::init(
              kind=AvTxDoubleRDFT,
              inv=true,
              len=fft_length2,
            ).unwrap(),
          )
        },
        fftf: if single {
          Some(
            @libavutil.AvTxFloat::init(
              kind=AvTxRDFT,
              inv=false,
              len=fft_length2,
            ).unwrap(),
          )
        } else {
          None
        },
        ifftf: if single {
          Some(
            @libavutil.AvTxFloat::init(kind=AvTxRDFT, inv=true, len=fft_length2).unwrap(),
          )
        } else {
          None
        },
        noise_reduction,
        last_noise_reduction: 0.0,
        noise_floor,
        last_noise_floor: 0.0,
        residual_floor,
        last_residual_floor: 0.0,
        max_gain: 0.0,
        max_var: 0.0,
        gain_scale: 0.0,
        profile: None,
      } : FftDnChannel)
  })
  let band_alpha = Array::make(number_of_bands, 0.0)
  let band_beta = Array::make(number_of_bands, 0.0)
  let wscale = (8.0 / (9.0 * fft_length.to_double())).sqrt()
  let window = Array::make(window_length, 0.0)
  let mut sum = 0.0
  for i in 0..<window_length {
    let mut d10 = @libavutil.av_sin(
      i.to_double() * 3.141592653589793 / window_length.to_double(),
    )
    d10 *= wscale * d10
    window[i] = d10
    sum += d10 * d10
  }
  let window_weight = 0.5 * sum
  let floor = 281474976710656.0 *
    @libavutil.av_exp(-23.025558369790467) *
    window_weight
  let sample_floor = floor * @libavutil.av_exp(4.144600506562284)
  let noise_band_edge = Array::make(17, 0)
  let state : FftDnState = {
    single,
    track_noise,
    track_residual,
    output_mode,
    noise_floor_link,
    ratio,
    gain_smooth,
    floor_offset,
    sample_noise_mode,
    sample_noise: false,
    sample_noise_blocks: 0,
    sample_rate: sample_rate_f,
    sample_advance,
    window_length,
    fft_length,
    fft_length2,
    bin_count,
    number_of_bands,
    band_centre,
    bin2band,
    window,
    band_alpha,
    band_beta,
    floor,
    sample_floor,
    frame_count_out: 0L,
    noise_band_edge,
    noise_band_count: 0,
    matrix_a,
    vector_b: Array::make(5, 0.0),
    matrix_b,
    matrix_c,
    winframe: Array::makei(nb_channels, _ => Array::make(window_length, 0.0)),
    chan,
  }
  for dn in state.chan {
    let prior_band_excit = dn.prior_band_excit
    let band_excit = Array::make(number_of_bands, 0.0)
    for m in 0..<bin_count {
      band_excit[bin2band[m]] += 1.0
    }
    let mut j = 0
    for m in 0..<number_of_bands {
      let mut sum = 0.0
      for n in 0..<number_of_bands {
        sum += dn.spread_function[j] * band_excit[n]
        j += 1
      }
      prior_band_excit[m] = sum
    }
    for i in 0..<number_of_bands {
      let value = if i < fft_dn_lrint(12.0 * sdiv) {
        @libavutil.av_pow(0.1, 1.45 + 0.1 * i.to_double() / sdiv)
      } else {
        @libavutil.av_pow(0.1, 2.5 - 0.2 * (i.to_double() / sdiv - 14.0))
      }
      band_excit[i] = fft_dn_clipd(value, min_gain, max_gain)
    }
    j = 0
    for i in 0..<number_of_bands {
      for _ in 0..<number_of_bands {
        dn.spread_function[j] *= band_excit[i] / prior_band_excit[i]
        j += 1
      }
    }
  }
  let sar = (Float::from_int(sample_advance) / sample_rate_f).to_double()
  let mut j = 0
  for i in 0..<bin_count {
    if i == fft_length2 || bin2band[i] > j {
      let d6 = (i - 1).to_double() *
        sample_rate_f.to_double() /
        fft_length.to_double()
      let mut d7 = 0.008 + 2.2 / d6
      if d7 > 0.03 {
        d7 = 0.03
      }
      let alpha = @libavutil.av_exp(-sar / d7)
      band_alpha[j] = alpha
      band_beta[j] = 1.0 - alpha
      j = bin2band[i]
    }
  }
  for dn in state.chan {
    fft_dn_set_parameters(state, dn, force=true, update_auto_var=true)
  }
  noise_band_edge[0] = (Float::from_int(fft_length * fft_dn_band_edge(state, 0)) /
  sample_rate_f).to_int()
  if noise_band_edge[0] > fft_length2 {
    noise_band_edge[0] = fft_length2
  }
  let mut count = 0
  for j in 1..<16 {
    let mut edge = (Float::from_int(fft_length * fft_dn_band_edge(state, j)) /
    sample_rate_f).to_int()
    if edge > fft_length2 {
      edge = fft_length2
    }
    noise_band_edge[j] = edge
    if edge > fft_dn_lrint(1.1 * noise_band_edge[j - 1].to_double()) {
      count += 1
    }
    noise_band_edge[16] = count
  }
  state.noise_band_count = count.to_int()
  state
}

///|
/// `sample_noise_block`: accumulate the spectrum of the window frame.
fn fft_dn_sample_noise_block(
  state : FftDnState,
  dn : FftDnChannel,
  ch : Int32,
) -> Unit {
  fft_dn_forward(state, dn, state.winframe[ch])
  let mut variance = 0.0
  let mut avr = 0.0
  let mut avi = 0.0
  let edge = state.noise_band_edge[0]
  let mut edge = edge
  let mut j = edge
  let mut k = 0
  let mut n = j
  let edgemax = if state.noise_band_edge[15] < state.fft_length2 {
    state.noise_band_edge[15]
  } else {
    state.fft_length2
  }
  for i in j..<=edgemax {
    if i == j && i < edgemax {
      if j > edge {
        dn.noise_band_norm[k - 1] += (j - edge).to_double()
        dn.noise_band_avr[k - 1] += avr
        dn.noise_band_avi[k - 1] += avi
        dn.noise_band_var[k - 1] += variance
      }
      k += 1
      edge = j
      j = state.noise_band_edge[k]
      if k == 15 {
        j += 1
      }
      variance = 0.0
      avr = 0.0
      avi = 0.0
    }
    let re = fft_dn_re(dn, n)
    let im = fft_dn_im(dn, n)
    avr += re
    avi += im
    let mut mag2 = re * re + im * im
    if mag2 < state.sample_floor {
      mag2 = state.sample_floor
    }
    variance += mag2
    n += 1
  }
  if k >= 1 {
    dn.noise_band_norm[k - 1] += (j - edge).to_double()
    dn.noise_band_avr[k - 1] += avr
    dn.noise_band_avi[k - 1] += avi
    dn.noise_band_var[k - 1] += variance
  }
}

///|
/// The forward transform of the window frame, scaled by 2^23.
fn fft_dn_forward(
  state : FftDnState,
  dn : FftDnChannel,
  src : Array[Double],
) -> Unit {
  if state.single {
    for m in 0..<state.window_length {
      dn.fft_in_f[m] = Float::from_double(state.window[m] * src[m] * 8388608.0)
    }
    for m in state.window_length..<state.fft_length2 {
      dn.fft_in_f[m] = Float::from_double(0.0)
    }
    dn.fftf.unwrap().run(dn.fft_out_f, dn.fft_in_f)
  } else {
    for m in 0..<state.window_length {
      dn.fft_in_d[m] = state.window[m] * src[m] * 8388608.0
    }
    for m in state.window_length..<state.fft_length2 {
      dn.fft_in_d[m] = 0.0
    }
    dn.fft.unwrap().run(dn.fft_out_d, dn.fft_in_d)
  }
}

///|
fn fft_dn_finish_sample_noise(
  state : FftDnState,
  dn : FftDnChannel,
  sample_noise : Array[Double],
) -> Unit {
  for i in 0..<state.noise_band_count {
    dn.noise_band_avr[i] /= dn.noise_band_norm[i]
    dn.noise_band_avi[i] /= dn.noise_band_norm[i]
    dn.noise_band_var[i] /= dn.noise_band_norm[i]
    dn.noise_band_var[i] -= dn.noise_band_avr[i] * dn.noise_band_avr[i] +
      dn.noise_band_avi[i] * dn.noise_band_avi[i]
    dn.noise_band_auto_var[i] = dn.noise_band_var[i]
    sample_noise[i] = 10.0 *
      @libavutil.av_log10(dn.noise_band_var[i] / state.floor) -
      100.0
  }
  if state.noise_band_count < 15 {
    for i in state.noise_band_count..<15 {
      sample_noise[i] = sample_noise[i - 1]
    }
  }
}

///|
/// `set_noise_profile`: fit the sampled spectrum into the band profile.
fn fft_dn_set_noise_profile(
  state : FftDnState,
  dn : FftDnChannel,
  sample_noise : Array[Double],
) -> Unit {
  let temp = Array::makei(15, m => sample_noise[m])
  let mut i = 0
  for m in 0..<5 {
    let mut sum = 0.0
    for n in 0..<15 {
      sum += state.matrix_b[i] * temp[n]
      i += 1
    }
    state.vector_b[m] = sum
  }
  fft_dn_solve(state.matrix_a, state.vector_b, 5)
  i = 0
  for m in 0..<15 {
    let mut sum = 0.0
    for n in 0..<5 {
      sum += state.matrix_c[i] * state.vector_b[n]
      i += 1
    }
    temp[m] = sum
  }
  fft_dn_reduce_mean(temp)
  for m in 0..<15 {
    dn.band_noise[m] = fft_dn_clipd(temp[m], -24.0, 24.0)
  }
  dn.profile = Some(Array::makei(15, m => dn.band_noise[m]))
}

///|
/// `filter_channel` for one channel: transform, attenuate, transform back
/// and overlap-add.
fn fft_dn_filter_channel(state : FftDnState, ch : Int32) -> Unit {
  let dn = state.chan[ch]
  fft_dn_forward(state, dn, state.winframe[ch])
  fft_dn_process_frame(state, dn, state.track_noise)
  if state.single {
    dn.ifftf.unwrap().run(dn.fft_in_f, dn.fft_out_f)
    for m in 0..<state.window_length {
      dn.out_samples[m] += state.window[m] *
        dn.fft_in_f[m].to_double() /
        8388608.0
    }
  } else {
    dn.ifft.unwrap().run(dn.fft_in_d, dn.fft_out_d)
    for m in 0..<state.window_length {
      dn.out_samples[m] += state.window[m] * dn.fft_in_d[m] / 8388608.0
    }
  }
}

///|
/// `output_frame`: one block of at most `sample_advance` samples.
fn fft_dn_output_frame(
  state : FftDnState,
  samples : Array[Array[Double]],
  start : Int32,
  nb_samples : Int32,
  out : Array[Array[Double]],
) -> Unit {
  let offset = state.window_length - state.sample_advance
  let nb_channels = samples.length()
  for ch in 0..<nb_channels {
    let src = state.winframe[ch]
    for i in 0..<offset {
      src[i] = src[i + state.sample_advance]
    }
    for i in 0..<nb_samples {
      let value = samples[ch][start + i]
      src[offset + i] = if state.single {
        Float::from_double(value).to_double()
      } else {
        value
      }
    }
    for i in nb_samples..<state.sample_advance {
      src[offset + i] = 0.0
    }
  }
  if state.track_noise {
    let mut average = 0.0
    let mut min = 1.7976931348623157e308
    let mut max = -1.7976931348623157e308
    for dn in state.chan {
      average += dn.noise_floor
      if dn.noise_floor > max {
        max = dn.noise_floor
      }
      if dn.noise_floor < min {
        min = dn.noise_floor
      }
    }
    average /= nb_channels.to_double()
    for dn in state.chan {
      match state.noise_floor_link {
        FftDnLinkMin => dn.noise_floor = min
        FftDnLinkMax => dn.noise_floor = max
        FftDnLinkAverage => dn.noise_floor = average
        FftDnLinkNone => ()
      }
      if dn.noise_floor != dn.last_noise_floor {
        fft_dn_set_parameters(state, dn, force=true, update_auto_var=false)
      }
    }
  }
  if state.sample_noise_mode is FftDnSampleStart {
    for dn in state.chan {
      for i in 0..<15 {
        dn.noise_band_norm[i] = 0.0
        dn.noise_band_avr[i] = 0.0
        dn.noise_band_avi[i] = 0.0
        dn.noise_band_var[i] = 0.0
      }
    }
    state.sample_noise_mode = FftDnSampleNone
    state.sample_noise = true
    state.sample_noise_blocks = 0
  }
  if state.sample_noise {
    for ch in 0..<nb_channels {
      fft_dn_sample_noise_block(state, state.chan[ch], ch)
    }
    state.sample_noise_blocks += 1
  }
  if state.sample_noise_mode is FftDnSampleStop {
    for dn in state.chan {
      if state.sample_noise_blocks <= 0 {
        break
      }
      let sample_noise = Array::make(15, 0.0)
      fft_dn_finish_sample_noise(state, dn, sample_noise)
      fft_dn_set_noise_profile(state, dn, sample_noise)
      fft_dn_set_parameters(state, dn, force=true, update_auto_var=true)
    }
    state.sample_noise = false
    state.sample_noise_blocks = 0
    state.sample_noise_mode = FftDnSampleNone
  }
  for ch in 0..<nb_channels {
    fft_dn_filter_channel(state, ch)
  }
  for ch in 0..<nb_channels {
    let src = state.chan[ch].out_samples
    let orig = state.winframe[ch]
    let dst = out[ch]
    for m in 0..<nb_samples {
      dst.push(
        match state.output_mode {
          FftDnIn => orig[m]
          FftDnOut =>
            if state.single {
              Float::from_double(src[m]).to_double()
            } else {
              src[m]
            }
          FftDnNoise =>
            if state.single {
              Float::from_double(orig[m] - src[m]).to_double()
            } else {
              orig[m] - src[m]
            }
        },
      )
    }
  }
  for src in state.chan {
    let keep = state.window_length - state.sample_advance
    for i in 0..<keep {
      src.out_samples[i] = src.out_samples[i + state.sample_advance]
    }
    for i in keep..<state.window_length {
      src.out_samples[i] = 0.0
    }
  }
}

///|
/// Denoise planar PCM with the FFT (`afftdn`). `single_precision` selects
/// the float planes of the reference, else it runs on double planes. The
/// `*_float` options are upstream's float options; the result carries the
/// output PCM and, per channel, the noise profile a `stop` sampling fitted.
pub fn audio_afftdn(
  samples : Array[Array[Double]],
  single_precision~ : Bool = false,
  noise_reduction~ : Double = 12.0,
  noise_floor~ : Double = -50.0,
  noise_type~ : FftDnNoiseType = FftDnWhite,
  band_noise~ : String = "",
  residual_floor~ : Double = -38.0,
  track_noise~ : Bool = false,
  track_residual~ : Bool = false,
  output_mode~ : FftDnOutputMode = FftDnOut,
  ratio~ : Double = 0.5,
  gain_smooth~ : Int32 = 0,
  band_multiplier~ : Double = 1.25,
  floor_offset~ : Double = 1.0,
  noise_floor_link~ : FftDnNoiseLink = FftDnLinkMin,
  sample_noise_mode~ : FftDnSampleNoise = FftDnSampleNone,
  sample_rate~ : Int32,
) -> Result[FftDnResult, String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("afftdn requires equally sized PCM planes")
  }
  // The float options are checked as parsed, before they narrow.
  let f = Float::from_double
  guard sample_rate >= 80 &&
    noise_reduction >= f(0.01).to_double() &&
    noise_reduction <= f(97.0).to_double() &&
    noise_floor >= f(-80.0).to_double() &&
    noise_floor <= f(-20.0).to_double() &&
    residual_floor >= f(-80.0).to_double() &&
    residual_floor <= f(-20.0).to_double() &&
    ratio >= 0.0 &&
    ratio <= 1.0 &&
    gain_smooth >= 0 &&
    gain_smooth <= 50 &&
    band_multiplier >= f(0.2).to_double() &&
    band_multiplier <= 5.0 &&
    floor_offset >= f(-2.0).to_double() &&
    floor_offset <= 2.0 else {
    return Err("afftdn options are outside the supported ranges")
  }
  let log : Array[String] = []
  let custom = if noise_type is FftDnCustom {
    fft_dn_read_custom_noise(band_noise, log)
  } else {
    Array::make(15, 0.0)
  }
  // `config_input` reads the profile once per channel and logs each time.
  for _ in 1..<samples.length() {
    if log.length() > 0 {
      log.push(log[0])
    }
  }
  let single = single_precision
  let state = fft_dn_new_state(
    samples,
    single~,
    noise_reduction~,
    noise_floor~,
    noise_type~,
    band_noise=custom,
    residual_floor~,
    track_noise~,
    track_residual~,
    output_mode~,
    ratio~,
    gain_smooth~,
    band_multiplier~,
    floor_offset~,
    noise_floor_link~,
    sample_noise_mode~,
    sample_rate~,
  )
  let out = Array::makei(samples.length(), _ => [])
  // `activate`: one frame of `sample_advance` samples at a time; the end
  // of the stream hands over a shorter frame.
  let mut start = 0
  while start < length {
    let nb_samples = if length - start < state.sample_advance {
      length - start
    } else {
      state.sample_advance
    }
    fft_dn_output_frame(state, samples, start, nb_samples, out)
    state.frame_count_out += 1L
    start += state.sample_advance
  }
  let profiles = Array::makei(state.chan.length(), ch => {
    state.chan[ch].profile.unwrap_or([])
  })
  Ok({ pcm: out, profiles, log, })
}
