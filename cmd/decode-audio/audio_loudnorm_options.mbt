///|
priv struct PcmLoudnormMeasurements {
  integrated : Double
  range : Double
  true_peak : Double
  threshold : Double
}

///|
priv struct PcmLoudnorm {
  target_i : Double
  target_lra : Double
  target_tp : Double
  measured : PcmLoudnormMeasurements?
  linear : Bool
  offset : Double
  dual_mono : Bool
}

///|
fn pcm_parse_loudnorm(options : String) -> PcmEdit raise {
  let mut target_i = -24.0
  let mut target_lra = 7.0
  let mut target_tp = -2.0
  let mut integrated = None
  let mut range = None
  let mut true_peak = None
  let mut threshold = None
  let mut dual_mono = false
  let mut linear = true
  let mut offset = 0.0
  for
    (key, value) in pcm_effect_options("loudnorm", options, [
      "i", "lra", "tp", "measured_i", "measured_lra", "measured_tp", "measured_thresh",
      "offset", "linear", "dual_mono",
    ]) {
    let name = key.to_lower()
    match name {
      "i" => target_i = pcm_filter_number("loudnorm", key, value, -70.0, -5.0)
      "lra" => target_lra = pcm_filter_number("loudnorm", key, value, 1.0, 50.0)
      "tp" => target_tp = pcm_filter_number("loudnorm", key, value, -9.0, 0.0)
      "measured_i" =>
        integrated = Some(pcm_filter_number("loudnorm", key, value, -99.0, 0.0))
      "measured_lra" =>
        range = Some(pcm_filter_number("loudnorm", key, value, 0.0, 99.0))
      "measured_tp" =>
        true_peak = Some(pcm_filter_number("loudnorm", key, value, -99.0, 99.0))
      "measured_thresh" =>
        threshold = Some(pcm_filter_number("loudnorm", key, value, -99.0, 0.0))
      "offset" =>
        offset = pcm_filter_number("loudnorm", key, value, -99.0, 99.0)
      "linear" => linear = pcm_loudnorm_boolean(key, value)
      "dual_mono" => dual_mono = pcm_loudnorm_boolean(key, value)
      _ => fail("decode-audio: unsupported loudnorm option \{key}")
    }
  }
  let measured = match (integrated, range, true_peak, threshold) {
    (None, None, None, None) => None
    (Some(integrated), Some(range), Some(true_peak), Some(threshold)) =>
      Some({ integrated, range, true_peak, threshold, })
    _ if !linear =>
      Some({
        integrated: integrated.unwrap_or(0.0),
        range: range.unwrap_or(0.0),
        true_peak: true_peak.unwrap_or(99.0),
        threshold: threshold.unwrap_or(-70.0),
      })
    _ => fail("decode-audio: loudnorm needs all four measurements or none")
  }
  Loudnorm({
    target_i,
    target_lra,
    target_tp,
    measured,
    linear,
    offset,
    dual_mono,
  })
}

///|
fn pcm_loudnorm_boolean(key : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "yes" | "on" => true
    "0" | "false" | "no" | "off" => false
    _ => fail("decode-audio: loudnorm \{key} expects a boolean")
  }
}

///|
/// Probe the intersample peak at 192 kHz with bounded temporary buffers.
fn pcm_loudness_peak(
  samples : Array[Array[Double]],
  rate : Int32,
) -> Double? raise {
  let mut peak = @avfilter.audio_sample_peak(samples)
  let length = samples[0].length()
  if peak > 0.0 && rate < 192000 {
    let resampler = @swr.SwrResampler::new(
      in_rate=rate,
      out_rate=192000,
      channels=samples.length(),
    )
    for start = 0; start < length; start = start + 4096 {
      let end = (start + 4096).min(length)
      let chunk = samples.map(plane => plane[start:end].to_owned())
      peak = peak.max(@avfilter.audio_sample_peak(resampler.process(chunk)))
    }
    peak = peak.max(@avfilter.audio_sample_peak(resampler.flush()))
  }
  if peak > 0.0 && peak.is_finite() {
    Some(20.0 * @avu.av_log10(peak))
  } else {
    None
  }
}

///|
fn PcmLoudnorm::apply(
  self : PcmLoudnorm,
  audio : @avf.DecodedAudio,
) -> Result[(Array[Array[Double]], Int32), String] raise {
  let rate = audio.sample_rate()
  let samples = audio.samples()
  if self.linear {
    let measured = match self.measured {
      Some(measured) =>
        // These are FFmpeg's sentinel values for incomplete measurements.
        if measured.integrated != 0.0 &&
          measured.true_peak != 99.0 &&
          measured.threshold != -70.0 &&
          measured.range != 0.0 {
          Some(measured)
        } else {
          None
        }
      None =>
        match
          @avfilter.audio_loudness_stats(
            samples,
            rate,
            dual_mono=self.dual_mono,
          ) {
          Ok({ integrated_lufs: Some(integrated), range_lu, threshold_lufs, }) =>
            pcm_loudness_peak(samples, rate).map(true_peak => {
              integrated,
              range: range_lu,
              true_peak,
              threshold: threshold_lufs,
            })
          _ => None
        }
    }
    if measured is Some(measured) {
      match
        @avfilter.audio_loudnorm_linear(
          samples,
          measured_i=measured.integrated,
          measured_tp=measured.true_peak,
          measured_lra=measured.range,
          target_i=self.target_i,
          target_tp=self.target_tp,
          target_lra=self.target_lra,
        ) {
        Ok(samples) => return Ok((samples, rate))
        Err(_) => ()
      }
    }
  }
  guard samples.length() <= 2 else {
    return Err("dynamic loudnorm requires mono or stereo PCM")
  }
  let measured_i = self.measured.map(value => value.integrated).unwrap_or(0.0)
  let measured_threshold = self.measured
    .map(value => value.threshold)
    .unwrap_or(-70.0)
  let input = audio.resample_to(192000)
  @avfilter.audio_loudnorm_dynamic(
    input.samples(),
    target_i=self.target_i,
    target_tp=self.target_tp,
    target_lra=self.target_lra,
    measured_i~,
    measured_threshold~,
    offset=self.offset,
    dual_mono=self.dual_mono,
  ).map(samples => (samples, 192000))
}

///|
fn decode_audio_loudness_summary(
  base : String,
  audio : @avf.DecodedAudio,
) -> String raise {
  let samples = audio.samples()
  let rate = audio.sample_rate()
  let stats = match @avfilter.audio_loudness_stats(samples, rate) {
    Ok(stats) => stats
    Err(error) => fail("decode-audio: \{error}")
  }
  let peak = pcm_loudness_peak(samples, rate)
  guard @json.parse(base) is Object(fields) else {
    fail("decode-audio: invalid audio summary")
  }
  fields["loudness"] = {
    "integrated_lufs": stats.integrated_lufs
    .map(v => Json::number(v))
    .unwrap_or(Json::null()),
    "range_lu": Json::number(stats.range_lu),
    "threshold_lufs": Json::number(stats.threshold_lufs),
    "true_peak_dbtp": peak.map(v => Json::number(v)).unwrap_or(Json::null()),
  }
  Json::object(fields).stringify(indent=2)
}
