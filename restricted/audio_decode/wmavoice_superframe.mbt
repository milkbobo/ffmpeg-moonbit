// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// WMA Voice superframe assembly and predictor history updates.

///|
/// `synth_superframe`: three frames of 160 samples. Returns the `n_samples`
/// (at most 480) samples the superframe encodes.
///
/// Copyright (c) 2009 Ronald S. Bultje
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn WmaVoiceDecoder::synth_superframe(
  self : WmaVoiceDecoder,
  gb : BitReader,
) -> Result[Array[Float], String] {
  let lsps = Array::makei(wmavoice_max_frames, _ => {
    Array::make(wmavoice_max_lsps, 0.0)
  })
  let mean_table = if self.lsps == 16 {
    wmavoice_mean_lsf16
  } else {
    wmavoice_mean_lsf10
  }
  let mean_off = if self.lsp_def_mode { self.lsps } else { 0 }
  let excitation = Array::make(
    wmavoice_signal_history + wmavoice_superframe_size + 12,
    (0.0 : Float),
  )
  let synth = Array::make(
    wmavoice_max_lsps + wmavoice_superframe_size,
    (0.0 : Float),
  )
  for i in 0..<self.lsps {
    synth[i] = self.synth_history[i]
  }
  for i in 0..<self.history_nsamples {
    excitation[i] = self.excitation_history[i]
  }
  // First bit is speech/music bit, it differentiates between WMAVoice
  // speech samples (the actual codec) and WMAVoice music samples, which
  // are really WMAPro-in-WMAVoice-superframes. I've never seen those in
  // the wild yet.
  if gb.read1() == 0U {
    return Err("wmavoice: WMAPro-in-WMAVoice is not supported")
  }
  // (optional) nr. of samples in superframe; always <= 480 and >= 0
  let mut n_samples = wmavoice_superframe_size
  if gb.read1() == 1U {
    n_samples = gb.read(12).reinterpret_as_int()
    if n_samples > wmavoice_superframe_size {
      return Err("wmavoice: superframe encodes too many samples")
    }
  }
  // Parse LSPs, if global for the superframe (can also be per-frame).
  if self.has_residual_lsps {
    let previous = Array::make(wmavoice_max_lsps, 0.0)
    let a1 = Array::make(wmavoice_max_lsps * 2, 0.0)
    let a2 = Array::make(wmavoice_max_lsps * 2, 0.0)
    for i in 0..<self.lsps {
      previous[i] = self.prev_lsps[i] - mean_table[mean_off + i]
    }
    if self.lsps == 10 {
      wmavoice_dequant_lsp10r(gb, lsps[2], previous, a1, a2, self.lsp_q_mode)
    } else {
      wmavoice_dequant_lsp16r(gb, lsps[2], previous, a1, a2, self.lsp_q_mode)
    }
    for i in 0..<self.lsps {
      lsps[0][i] = mean_table[mean_off + i] + (a1[i] - a2[i * 2])
      lsps[1][i] = mean_table[mean_off + i] +
        (a1[self.lsps + i] - a2[i * 2 + 1])
      lsps[2][i] = lsps[2][i] + mean_table[mean_off + i]
    }
    for frame in 0..<wmavoice_max_frames {
      wmavoice_stabilize_lsps(lsps[frame], self.lsps)
    }
  }
  let samples = Array::make(wmavoice_superframe_size, (0.0 : Float))
  // Parse frames, optionally preceded by per-frame (independent) LSPs.
  for frame in 0..<wmavoice_max_frames {
    if !self.has_residual_lsps {
      if self.lsps == 10 {
        wmavoice_dequant_lsp10i(gb, lsps[frame])
      } else {
        wmavoice_dequant_lsp16i(gb, lsps[frame])
      }
      for i in 0..<self.lsps {
        lsps[frame][i] = lsps[frame][i] + mean_table[mean_off + i]
      }
      wmavoice_stabilize_lsps(lsps[frame], self.lsps)
    }
    let previous = if frame == 0 { self.prev_lsps } else { lsps[frame - 1] }
    match
      self.wmavoice_synth_frame(
        gb,
        frame,
        samples,
        frame * wmavoice_frame_size,
        lsps[frame],
        previous,
        excitation,
        self.history_nsamples + frame * wmavoice_frame_size,
        synth,
        self.lsps + frame * wmavoice_frame_size,
      ) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  }
  // Statistics? FIXME - we don't check for length, a slight overrun
  // will be caught by internal buffer padding, and anything else
  // will be skipped, not read.
  if gb.read1() == 1U {
    let statistics = gb.read(4).reinterpret_as_int()
    gb.skip(10 * (statistics + 1))
  }
  if gb.bits_left() < 0 {
    self.wmavoice_reset()
    return Err("wmavoice: truncated superframe")
  }
  // Update history
  for i in 0..<self.lsps {
    self.prev_lsps[i] = lsps[2][i]
    self.synth_history[i] = synth[wmavoice_superframe_size + i]
  }
  for i in 0..<self.history_nsamples {
    self.excitation_history[i] = excitation[wmavoice_superframe_size + i]
  }
  if self.do_apf {
    for i in 0..<self.history_nsamples {
      self.zero_exc_pf[i] = self.zero_exc_pf[wmavoice_superframe_size + i]
    }
  }
  if n_samples == wmavoice_superframe_size {
    Ok(samples)
  } else {
    Ok(Array::makei(n_samples, i => samples[i]))
  }
}
