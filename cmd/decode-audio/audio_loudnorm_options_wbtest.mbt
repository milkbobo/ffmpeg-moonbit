///|
test "loudnorm accepts FFmpeg's measured linear options" {
  let edits = decode_audio_parse_edits(
    "loudnorm=I=-20:TP=-1:LRA=20:measured_I=-18.92:measured_LRA=7.6:measured_TP=-12.4:measured_thresh=-29.99:offset=1:linear=true",
  )
  guard edits[0] is Loudnorm(options) && options.measured is Some(measured) else {
    fail("expected explicit loudnorm measurements")
  }
  assert_eq(options.target_i, -20.0)
  assert_eq(options.target_tp, -1.0)
  assert_eq(options.target_lra, 20.0)
  assert_eq(measured.integrated, -18.92)
  assert_eq(measured.range, 7.6)
  assert_eq(measured.true_peak, -12.4)
  for invalid in ["linear=maybe", "I=0", "measured_I=-20", "TP=3"] {
    let valid = try {
      ignore(pcm_parse_loudnorm(invalid))
      true
    } catch {
      _ => false
    }
    assert_false(valid)
  }
}

///|
test "automatic loudnorm reaches the target and the report composes with silence detection" {
  let mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  let signal = Array::makei(8000, i => {
    let phase = 2.0 * @math.PI * 440.0 * i.to_double() / 8000.0
    (@math.sin(phase) * 8192.0).to_int()
  })
  mux.write_samples(signal[:])
  let audio = @avf.decode_audio_file(mux.finish())
  let result = decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits("loudnorm=I=-20"),
    integer_output=true,
  )
  assert_eq(result.sample_rate(), 8000)
  assert_eq(result.samples()[0].length(), 8000)
  let summary = decode_audio_silence_summary(result, Some((0.1, 0.001)), false)
  let report = decode_audio_loudness_summary(summary, result)
  guard @json.parse(report) is Object(fields) &&
    fields.get("loudness") is Some(Object(metrics)) &&
    metrics.get("integrated_lufs") is Some(Number(level, ..)) &&
    metrics.get("true_peak_dbtp") is Some(Number(peak, ..)) else {
    fail("expected integrated loudness and true peak")
  }
  assert_true(fields.get("silence_intervals") is Some(Array(_)))
  assert_true((level + 20.0).abs() <= 0.1)
  assert_true(peak < -2.0)
}

///|
test "dynamic loudnorm supports explicit mode and fallback followed by a rate filter" {
  let mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  let signal = Array::makei(4000, i => {
    let phase = 2.0 * @math.PI * 440.0 * i.to_double() / 8000.0
    (@math.sin(phase) * 8192.0).to_int()
  })
  mux.write_samples(signal[:])
  let source = @avf.decode_audio_file(mux.finish())
  let explicit = decode_audio_apply_edits(
    source,
    decode_audio_parse_edits(
      "loudnorm=I=-5:TP=-6:linear=false:measured_thresh=-30",
    ),
    integer_output=true,
  )
  assert_eq(explicit.sample_rate(), 192000)
  assert_eq(explicit.samples()[0].length(), 96000)
  assert_true(
    @avfilter.audio_sample_peak(explicit.samples()) <=
    @math.pow(10.0, -6.0 / 20.0),
  )
  let fallback = decode_audio_apply_edits(
    source,
    decode_audio_parse_edits("loudnorm=I=-5:TP=-6,aresample=16000"),
    integer_output=true,
  )
  assert_eq(fallback.sample_rate(), 16000)
  assert_eq(fallback.samples()[0].length(), 8000)
}
