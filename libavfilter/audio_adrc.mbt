// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_adrc.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: spectral dynamic
// range controller over the float RDFT, with the transfer expression.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
const ADRC_LOG2_10 : Double = 3.32192809488736234787

///|
const ADRC_VAR_CH : Int = 0

///|
const ADRC_VAR_SN : Int = 1

///|
const ADRC_VAR_NB_CHANNELS : Int = 2

///|
const ADRC_VAR_T : Int = 3

///|
const ADRC_VAR_SR : Int = 4

///|
const ADRC_VAR_P : Int = 5

///|
const ADRC_VAR_F : Int = 6

///|
priv struct AdrcChannel {
  fft : @libavutil.AvTxFloat
  ifft : @libavutil.AvTxFloat
  in_frame : Array[Float]
  out_dist : Array[Float]
  envelope : Array[Float]
  windowed : Array[Float]
  spectrum : Array[Float]
  drc : Array[Float]
  energy : Array[Float]
  target : Array[Float]
  factors : Array[Float]
}

///|
fn adrc_isnormal(x : Float) -> Bool {
  let bits = x.reinterpret_as_uint()
  let exponent = (bits >> 23) & 0xFFU
  exponent != 0U && exponent != 0xFFU
}

///|
fn adrc_channel_bit(layout : UInt32, index : Int) -> UInt32 {
  let mut seen = 0
  for bit in 0..<32 {
    if ((layout >> bit) & 1U) == 1U {
      if seen == index {
        return 1U << bit
      }
      seen += 1
    }
  }
  0U
}

///|
fn adrc_exp10f(x : Float) -> Float {
  let arg = Float::from_double(ADRC_LOG2_10 * x.to_double())
  @libavutil.av_exp2f(arg)
}

///|
/// Apply `adrc` to planar PCM. `transfer` maps each bin's input power in dB
/// (`p`) to a target gain in dB; `channels` is a channel layout mask (0 means
/// all input channels) and `channel_mask` the layout of the input planes.
/// The result has the same length as the input; frames shorter than the
/// hop at the end are zero-padded in the analysis window.
pub fn audio_adrc(
  samples : Array[Array[Double]],
  transfer~ : String = "p",
  attack~ : Double = 50.0,
  release~ : Double = 100.0,
  channels~ : UInt32 = 0U,
  channel_mask~ : UInt32 = 0xFFFFFFFFU,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("adrc requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("adrc requires a positive sample rate")
  }
  guard attack >= 1.0 && attack <= 1000.0 &&
    release >= 5.0 && release <= 2000.0 else {
    return Err("adrc attack or release is outside the supported range")
  }
  let var_names : Array[String] = [
    "ch", "sn", "nb_channels", "t", "sr", "p", "f",
  ]
  let expr = match @libavutil.av_expr_parse(transfer, const_names=var_names) {
    Ok(expr) => expr
    Err(message) => return Err(message)
  }
  let nb_channels = samples.length()
  let fft_size : Int32 = if sample_rate > 100000 {
    1024
  } else if sample_rate > 50000 {
    512
  } else {
    256
  }
  let overlap = fft_size / 4
  let nb_coeffs = fft_size / 2 + 1
  let fx = Float::from_int(sample_rate) * Float::from_double(0.5) /
    Float::from_int(nb_coeffs)
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let window = Array::makei(fft_size, i => {
    let arg = Float::from_double(
      2.0 * 3.14159265358979323846 * i.to_double() /
      fft_size.to_double(),
    )
    Float::from_double(0.5) * (one - @libavutil.av_cosf(arg))
  })
  let forward_scale = Float::from_double(1.0) / Float::from_int(fft_size)
  let states : Array[AdrcChannel] = Array::makei(nb_channels, _ => {
    {
      fft: @libavutil.AvTxFloat::init(
        kind=AvTxRDFT,
        inv=false,
        len=fft_size,
        scale=forward_scale,
      ).unwrap(),
      ifft: @libavutil.AvTxFloat::init(
        kind=AvTxRDFT,
        inv=true,
        len=fft_size,
        scale=Float::from_double(1.0),
      ).unwrap(),
      in_frame: Array::make(fft_size, zero),
      out_dist: Array::make(fft_size, zero),
      envelope: Array::make(nb_coeffs, zero),
      windowed: Array::make(fft_size, zero),
      spectrum: Array::make(fft_size + 2, zero),
      drc: Array::make(fft_size, zero),
      energy: Array::make(nb_coeffs, zero),
      target: Array::make(nb_coeffs, zero),
      factors: Array::make(nb_coeffs, zero),
    }
  })
  // `activate` recomputes these before every frame.
  let attack_factor = @libavutil.av_expf(
    Float::from_double(-1.0 / (attack * sample_rate.to_double() / 1000.0)),
  )
  let release_factor = @libavutil.av_expf(
    Float::from_double(-1.0 / (release * sample_rate.to_double() / 1000.0)),
  )
  let input_layout = if channel_mask == 0U || channel_mask == 0xFFFFFFFFU {
    (1U << nb_channels) - 1U
  } else {
    channel_mask
  }
  let bypass : Array[Bool] = Array::makei(nb_channels, ch => {
    channels != 0U &&
    (adrc_channel_bit(input_layout, ch) & channels) == 0U
  })
  let values : Array[Double] = Array::make(7, 0.0)
  values[ADRC_VAR_NB_CHANNELS] = nb_channels.to_double()
  values[ADRC_VAR_SR] = sample_rate.to_double()
  let outputs = Array::makei(nb_channels, _ => {
    let plane : Array[Double] = []
    plane
  })
  let mut start = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < overlap { remaining } else { overlap }
    let sn = start.to_double()
    values[ADRC_VAR_SN] = sn
    values[ADRC_VAR_T] = sn * 1.0 / sample_rate.to_double()
    for ch in 0..<nb_channels {
      let state = states[ch]
      values[ADRC_VAR_CH] = ch.to_double()
      // Shift the analysis window and append this hop, zero-padding a short
      // tail as the reference's zeroed frame buffers do.
      let keep = fft_size - overlap
      for i in 0..<keep {
        state.in_frame[i] = state.in_frame[i + overlap]
      }
      for i in 0..<overlap {
        let value = if i < nb_samples {
          Float::from_double(samples[ch][start + i])
        } else {
          zero
        }
        state.in_frame[keep + i] = value
      }
      for i in 0..<keep {
        state.out_dist[i] = state.out_dist[i + overlap]
      }
      for i in keep..<fft_size {
        state.out_dist[i] = zero
      }
      for i in 0..<fft_size {
        state.windowed[i] = state.in_frame[i] * window[i]
      }
      state.fft.run(state.spectrum, state.windowed)
      // `get_energy`.
      let ten = Float::from_double(10.0)
      for n in 0..<nb_coeffs {
        let re = state.spectrum[2 * n]
        let im = state.spectrum[2 * n + 1]
        let value = ten * @libavutil.av_log10f(re * re + im * im)
        state.energy[n] = if adrc_isnormal(value) {
          value
        } else {
          Float::from_double(-351.0)
        }
      }
      // `get_target_gain`.
      if bypass[ch] {
        for n in 0..<nb_coeffs {
          state.target[n] = state.energy[n]
        }
      } else {
        for n in 0..<nb_coeffs {
          let xg = state.energy[n]
          values[ADRC_VAR_P] = xg.to_double()
          values[ADRC_VAR_F] = (Float::from_int(n) * fx).to_double()
          state.target[n] = Float::from_double(expr.eval(values))
        }
      }
      // `get_envelope`.
      for n in 0..<nb_coeffs {
        let bg = state.target[n] - state.energy[n]
        let vg = state.envelope[n]
        if bg > vg {
          state.envelope[n] = attack_factor * vg +
          (one - attack_factor) * bg
        } else if bg <= vg {
          state.envelope[n] = release_factor * vg +
          (one - release_factor) * bg
        } else {
          state.envelope[n] = zero
        }
      }
      // `get_factors`.
      for n in 0..<nb_coeffs {
        let e10 = adrc_exp10f(state.envelope[n] / ten)
        state.factors[n] = Float::from_double(e10.to_double().sqrt())
      }
      // `apply_factors`.
      for n in 0..<nb_coeffs {
        state.spectrum[2 * n] = state.spectrum[2 * n] * state.factors[n]
        state.spectrum[2 * n + 1] = state.spectrum[2 * n + 1] *
        state.factors[n]
      }
      state.ifft.run(state.drc, state.spectrum)
      // `apply_window(..., 1)`.
      for i in 0..<fft_size {
        state.out_dist[i] = state.out_dist[i] + state.drc[i] * window[i]
      }
      let inv_1_5 = Float::from_double(1.5)
      for i in 0..<nb_samples {
        outputs[ch].push((state.out_dist[i] / inv_1_5).to_double())
      }
    }
    start += nb_samples
  }
  Ok(outputs)
}
