// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// WMA Voice averaging projection filter: Kalman smoothing, the Wiener
/// denoiser built on the `av_tx` transforms of `wmavoice_tx*.mbt`, adaptive
/// gain control and the DC filter. Ported from FFmpeg 9.0.3 `wmavoice.c`
/// (LGPL-2.1-or-later).
/// Copyright (c) 2009 Ronald S. Bultje

///|
/// `lrintf`: round to nearest, ties to even.
fn wmavoice_lrint(value : Float) -> Int32 {
  let d = value.to_double()
  let lower = d.floor()
  let fraction = d - lower
  if fraction > 0.5 || (fraction == 0.5 && (lower.to_int() & 1) != 0) {
    (lower + 1.0).to_int()
  } else {
    lower.to_int()
  }
}

///|
/// `av_clip` of a float value between two integer bounds.
fn wmavoice_clipf(value : Float, low : Float, high : Float) -> Float {
  if value > high {
    high
  } else if value < low {
    low
  } else {
    value
  }
}

///|
/// `idx = 255 + av_clip(value, -255, 255)` with the float-to-int
/// truncation of the assignment.
fn wmavoice_phase_index(value : Float) -> Int32 {
  // `255 + av_clip(lpcs[...], -255, 255)`: the C converts the float to an
  // int first (truncation toward zero) and clips as an integer.
  let v = value.to_int()
  if v > 255 {
    255
  } else if v < -255 {
    -255
  } else {
    v
  }
}

///|
/// `tilt_factor`.
fn wmavoice_tilt_factor(lpcs : Array[Float], count : Int32) -> Float {
  let rh0 : Float = 1.0 + wmavoice_dot(lpcs, 0, lpcs, 0, count)
  let rh1 : Float = lpcs[0] + wmavoice_dot(lpcs, 1, lpcs, 0, count - 1)
  rh1 / rh0
}

///|
/// `calc_input_response`: derive the denoise filter coefficients (real
/// domain) from the LPCs. `coeffs_dst` is the persistent 130-entry
/// coefficient buffer, updated in place.
fn WmaVoiceDecoder::calc_input_response(
  self : WmaVoiceDecoder,
  lpcs_src : Array[Float],
  fcb_type : Int32,
  coeffs_dst : Array[Float],
  remainder : Int32,
) -> Unit {
  let coeffs = Array::make(0x82, (0.0 : Float))
  let lpcs = Array::make(0x82, (0.0 : Float))
  let lpcs_dct = Array::make(0x82, (0.0 : Float))
  for i in 0..<0x82 {
    coeffs[i] = coeffs_dst[i]
  }
  // Create frequency power spectrum of speech input (i.e. RDFT of LPCs)
  wmavoice_tx_rdft_fwd(lpcs_src, 0, lpcs)
  let mut min : Float = 15.0
  let mut max : Float = -15.0
  let last_coeff = wmavoice_log10f(lpcs[64] * lpcs[64])
  if last_coeff > max {
    max = last_coeff
  }
  if last_coeff < min {
    min = last_coeff
  }
  for n in 1..<64 {
    let value = wmavoice_log10f(
      lpcs[n * 2] * lpcs[n * 2] + lpcs[n * 2 + 1] * lpcs[n * 2 + 1],
    )
    lpcs[n] = value
    if value > max {
      max = value
    }
    if value < min {
      min = value
    }
  }
  let value = wmavoice_log10f(lpcs[0] * lpcs[0])
  lpcs[0] = value
  if value > max {
    max = value
  }
  if value < min {
    min = value
  }
  let range = max - min
  lpcs[64] = last_coeff
  // Now, use this spectrum to pick out these frequencies with higher
  // (relative) power/energy (which we then take to be "not noise"), and set
  // up a table (still in lpc[]) of (relative) gains per frequency.
  // These frequencies will be maintained, while others ("noise") will be
  // decreased in the filter output.
  let irange = Float::from_double(64.0 / range.to_double()) // irange*(max-value) is in [0, 63]
  let gain_mul = Float::from_double(
    range.to_double() *
    (if fcb_type == wmavoice_fcb_hardcoded { 5.0 / 13.0 } else { 5.0 / 14.7 }),
  )
  let angle_mul = Float::from_double(
    gain_mul.to_double() * (8.0 * 2.30258509299404568402 / wmavoice_pi),
  )
  for n in 0..<=64 {
    let idx = wmavoice_lrint((max - lpcs[n]) * irange - 1.0).max(0)
    let pwr = wmavoice_denoise_power_table[self.denoise_strength * 64 + idx]
    lpcs[n] = angle_mul * pwr
    // 70.57 =~ 1/log10(1.0331663)
    let scaled = (pwr * gain_mul).to_double() - 0.0295
    let energy_idx = (scaled * 70.570526123)
      .clamp(min=0.0, max=1073741823.0)
      .to_int()
    if energy_idx > 127 {
      // fall back if index falls outside table range
      coeffs[n] = wmavoice_energy_table[127] *
        wmavoice_powf(
          Float::from_double(1.0331663),
          Float::from_int(energy_idx - 127),
        )
    } else {
      coeffs[n] = wmavoice_energy_table[energy_idx.max(0)]
    }
  }
  // calculate the Hilbert transform of the gains, which we do (since this
  // is a sine input) by doing a phase shift (in theory, H(sin())=cos()).
  // Hilbert_Transform(RDFT(x)) = Laplace_Transform(x), which calculates the
  // "moment" of the LPCs in this filter.
  wmavoice_tx_dct_i(lpcs, lpcs_dct)
  wmavoice_tx_dst_i(lpcs_dct, lpcs)
  // Split out the coefficient indexes into phase/magnitude pairs
  let mut idx = 255 + wmavoice_phase_index(lpcs[64])
  coeffs[0] = coeffs[0] * self.cos_table[idx]
  idx = 255 + wmavoice_phase_index(lpcs[64] - 2.0 * lpcs[63])
  let last_coeff = coeffs[64] * self.cos_table[idx]
  let mut n = 63
  while true {
    idx = 255 + wmavoice_phase_index(-lpcs[64] - 2.0 * lpcs[n - 1])
    coeffs[n * 2 + 1] = coeffs[n] * self.sin_table[idx]
    coeffs[n * 2] = coeffs[n] * self.cos_table[idx]
    n -= 1
    if n == 0 {
      break
    }
    idx = 255 + wmavoice_phase_index(lpcs[64] - 2.0 * lpcs[n - 1])
    coeffs[n * 2 + 1] = coeffs[n] * self.sin_table[idx]
    coeffs[n * 2] = coeffs[n] * self.cos_table[idx]
    // the C for-loop's own n-- between the two groups
    n -= 1
  }
  coeffs[64] = last_coeff
  // move into real domain
  wmavoice_tx_rdft_inv(coeffs, coeffs_dst, 0)
  // tilt correction and normalize scale
  for i in remainder..<128 {
    coeffs_dst[i] = 0.0
  }
  if self.denoise_tilt_corr {
    coeffs_dst[remainder - 1] = 0.0
    wmavoice_tilt_compensation(
      coeffs_dst,
      0,
      Float::from_double(
        -1.8 * wmavoice_tilt_factor(coeffs_dst, remainder - 1).to_double(),
      ),
      remainder,
    )
  }
  let energy = wmavoice_dot(coeffs_dst, 0, coeffs_dst, 0, remainder)
  let root : Float = (1.0 : Float) / energy
  let sq = Float::from_double(1.0 / 64.0 * root.sqrt().to_double())
  for n in 0..<remainder {
    coeffs_dst[n] = coeffs_dst[n] * sq
  }
}

///|
/// `wiener_denoise`: apply a Wiener filter on the (noisy) speech signal.
/// `synth_pf` is `synth[synth_off..]`, updated in place; the IRDFT output
/// beyond the frame is applied to the next frame by overlap-add.
fn WmaVoiceDecoder::wiener_denoise(
  self : WmaVoiceDecoder,
  fcb_type : Int32,
  synth : Array[Float],
  synth_off : Int32,
  size : Int32,
  lpcs : Array[Float],
) -> Unit {
  let mut remainder = 0
  if fcb_type != wmavoice_fcb_silence {
    let coeffs_f = Array::make(0x82, (0.0 : Float))
    let synth_f = Array::make(0x82, (0.0 : Float))
    let tilted_lpcs = self.tilted_lpcs_pf
    let coeffs = self.denoise_coeffs_pf
    tilted_lpcs[0] = 1.0
    for i in 0..<self.lsps {
      tilted_lpcs[1 + i] = lpcs[i]
    }
    for i in (self.lsps + 1)..<128 {
      tilted_lpcs[i] = 0.0
    }
    wmavoice_tilt_compensation(
      tilted_lpcs,
      0,
      Float::from_double(
        0.7 * wmavoice_tilt_factor(lpcs, self.lsps).to_double(),
      ),
      self.lsps + 2,
    )
    // The IRDFT output (127 samples for 7-bit filter) beyond the frame
    // size is applied to the next frame. All input beyond this is zero,
    // and thus all output beyond this will go towards zero, hence we can
    // limit to min(size-1, 127-size) as a performance consideration.
    remainder = (127 - size).min(size - 1)
    self.calc_input_response(tilted_lpcs, fcb_type, coeffs, remainder)
    // apply coefficients (in frequency spectrum domain), i.e. complex
    // number multiplication
    for i in size..<128 {
      synth[synth_off + i] = 0.0
    }
    wmavoice_tx_rdft_fwd(synth, synth_off, synth_f)
    wmavoice_tx_rdft_fwd(coeffs, 0, coeffs_f)
    synth_f[0] = synth_f[0] * coeffs_f[0]
    synth_f[1] = synth_f[1] * coeffs_f[1]
    for n in 1..<=64 {
      let v1 = synth_f[n * 2]
      let v2 = synth_f[n * 2 + 1]
      synth_f[n * 2] = v1 * coeffs_f[n * 2] - v2 * coeffs_f[n * 2 + 1]
      synth_f[n * 2 + 1] = v2 * coeffs_f[n * 2] + v1 * coeffs_f[n * 2 + 1]
    }
    wmavoice_tx_rdft_inv(synth_f, synth, synth_off)
  }
  // merge filter output with the history of previous runs
  if self.denoise_filter_cache_size != 0 {
    let lim = self.denoise_filter_cache_size.min(size)
    for n in 0..<lim {
      synth[synth_off + n] = synth[synth_off + n] + self.denoise_filter_cache[n]
    }
    self.denoise_filter_cache_size -= lim
    for n in 0..<self.denoise_filter_cache_size {
      self.denoise_filter_cache[n] = self.denoise_filter_cache[size + n]
    }
  }
  // move remainder of filter output into a cache for future runs
  if fcb_type != wmavoice_fcb_silence {
    let lim = remainder.min(self.denoise_filter_cache_size)
    for n in 0..<lim {
      self.denoise_filter_cache[n] = self.denoise_filter_cache[n] +
        synth[synth_off + size + n]
    }
    if lim < remainder {
      for n in lim..<remainder {
        self.denoise_filter_cache[n] = synth[synth_off + size + lim + (n - lim)]
      }
      self.denoise_filter_cache_size = remainder
    }
  }
}

///|
/// `kalman_smoothen`: look back `pitch +/- 3` samples into the history for
/// the best fitting curve and smoothen with it. Returns `false` when no
/// smoothening took place.
fn WmaVoiceDecoder::kalman_smoothen(
  self : WmaVoiceDecoder,
  pitch : Int32,
  input : Array[Float],
  input_off : Int32,
  output : Array[Float],
  size : Int32,
) -> Bool {
  let mut ptr = input_off - self.min_pitch_val.max(pitch - 3)
  let end = input_off - self.max_pitch_val.min(pitch + 3)
  let mut optimal : Float = 0.0
  let mut best = -1
  while true {
    let dot = wmavoice_dot(input, input_off, input, ptr, size)
    if dot > optimal {
      optimal = dot
      best = ptr
    }
    if ptr == end {
      break
    }
    ptr -= 1
  }
  if optimal <= 0.0 || best < 0 {
    return false
  }
  let mut dot = wmavoice_dot(input, best, input, best, size)
  if dot <= 0.0 { // would be 1.0
    return false
  }
  if optimal <= dot {
    dot = Float::from_double(
      dot.to_double() / (dot.to_double() + 0.6 * optimal.to_double()),
    ) // 0.625-1.000
  } else {
    dot = 0.625
  }
  // actual smoothing
  for n in 0..<size {
    output[n] = input[best + n] + dot * (input[input_off + n] - input[best + n])
  }
  true
}

///|
/// `postfilter`: the averaging projection filter of one half frame.
fn WmaVoiceDecoder::wmavoice_postfilter(
  self : WmaVoiceDecoder,
  synth : Array[Float],
  synth_off : Int32,
  samples : Array[Float],
  samples_off : Int32,
  size : Int32,
  lpcs : Array[Float],
  zero_off : Int32,
  fcb_type : Int32,
  pitch : Int32,
) -> Unit {
  let synth_filter_in_buf = Array::make(wmavoice_frame_size / 2, (0.0 : Float))
  let synth_pf = 16
  // generate excitation from input signal
  wmavoice_lp_zero_synthesis_filterf(
    self.zero_exc_pf,
    zero_off,
    synth,
    synth_off,
    lpcs,
    size,
    self.lsps,
  )
  let use_smoothed = fcb_type >= wmavoice_fcb_aw_pulses &&
    self.kalman_smoothen(
      pitch,
      self.zero_exc_pf,
      zero_off,
      synth_filter_in_buf,
      size,
    )
  // re-synthesize speech after smoothening, and keep history
  wmavoice_lp_synthesis_filterf(
    self.synth_filter_out_buf,
    synth_pf,
    if use_smoothed {
      synth_filter_in_buf
    } else {
      self.zero_exc_pf
    },
    if use_smoothed {
      0
    } else {
      zero_off
    },
    lpcs,
    size,
    self.lsps,
  )
  for i in 0..<self.lsps {
    // memcpy(&synth_pf[-lsps], &synth_pf[size - lsps], lsps * sizeof(float))
    self.synth_filter_out_buf[synth_pf - self.lsps + i] = self.synth_filter_out_buf[synth_pf +
      size -
      self.lsps +
      i]
  }
  self.wiener_denoise(fcb_type, self.synth_filter_out_buf, synth_pf, size, lpcs)
  // adaptive_gain_control(samples, synth_pf, synth, size, 0.99, &agc)
  let alpha : Float = 0.99
  let mut speech_energy : Float = 0.0
  let mut filtered_energy : Float = 0.0
  for i in 0..<size {
    speech_energy = speech_energy + synth[synth_off + i].abs()
    filtered_energy = filtered_energy +
      self.synth_filter_out_buf[synth_pf + i].abs()
  }
  let gain_scale : Float = if filtered_energy == 0.0 {
    0.0
  } else {
    Float::from_double(
      (1.0 - alpha.to_double()) *
      speech_energy.to_double() /
      filtered_energy.to_double(),
    )
  }
  for i in 0..<size {
    self.postfilter_agc = alpha * self.postfilter_agc + gain_scale
    samples[samples_off + i] = self.synth_filter_out_buf[synth_pf + i] *
      self.postfilter_agc
  }
  if self.dc_level > 8 {
    // remove ultra-low frequency DC noise / highpass filter;
    // coefficients are identical to those used in SIPR decoding,
    // and very closely resemble those used in AMR-NB decoding.
    let zeros : FixedArray[Float] = [-1.99997, 1.0]
    let poles : FixedArray[Float] = [-1.9330735188, 0.93589198496]
    wmavoice_apply_order_2(
      samples,
      samples_off,
      zeros,
      poles,
      0.93980580475,
      self.dcf_mem,
      size,
    )
  }
}
