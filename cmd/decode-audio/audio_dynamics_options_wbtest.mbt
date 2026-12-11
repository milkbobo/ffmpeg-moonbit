///|
test "dynamics filters accept dB thresholds and FFmpeg positional options" {
  guard decode_audio_parse_edits(
      "acompressor=threshold=-20dB:link=maximum:detection=peak,agate=1:downward:0.25:0.125",
    )[:]
    is [Dynamics(comp), Dynamics(gate)] else {
    fail("expected dynamics filters")
  }
  assert_true(comp.kind is Compressor)
  assert_true((comp.threshold - 0.1).abs() < 1.0e-12)
  assert_true(comp.maximum)
  assert_false(comp.rms)
  assert_true(gate.kind is Gate)
  assert_eq(gate.range, 0.25)
  assert_eq(gate.threshold, 0.125)
}

///|
test "dynamics reject options from the other filter and invalid modes" {
  for
    spec in [
      "acompressor=range=0.5", "agate=mix=0.5", "agate=mode=left", "acompressor=threshold=invalid",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=spec)
  }
}

///|
test "sidechain dynamics parses detector gain and default gate options" {
  guard decode_audio_parse_edits(
      "sidechaincompress=level_sc=6dB:mix=0.75,sidechaingate",
    )[:]
    is [SidechainDynamics(compressor, gain), SidechainDynamics(gate, default)] else {
    fail("expected two external sidechain filters")
  }
  assert_true(compressor.kind is Compressor)
  assert_true((gain - 1.9952623149688795).abs() < 1.0e-12)
  assert_eq(compressor.mix, 0.75)
  assert_true(gate.kind is Gate)
  assert_eq(default, 1.0)
}

///|
test "sidechain detector follows the filter rate and stops output at detector EOF" {
  let main_wav = @avf.wav_muxer_new(16000, 2, 16).unwrap()
  let main_samples = Array::makei(192, i => {
    if i % 2 == 0 {
      16384
    } else {
      -8192
    }
  })
  main_wav.write_samples(main_samples[:])
  let detector_wav = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  let detector_samples : Array[Int32] = Array::make(32, 16384)
  detector_wav.write_samples(detector_samples[:])
  let main_audio = @avf.decode_audio_file(main_wav.finish())
  let track = @avf.decode_audio_file(detector_wav.finish())
  let detector = track.with_pcm_samples(
    track.samples(),
    read_error="truncated input",
  )
  let edits = decode_audio_parse_edits(
    "atrim=end_sample=80,sidechaincompress=detection=peak:attack=0.01:threshold=0.25:knee=1:level_sc=2,volume=0.5",
  )
  let result = decode_audio_apply_edits(
    main_audio,
    edits,
    integer_output=true,
    sidechain=Some(detector),
  )
  assert_eq(result.sample_rate(), 16000)
  assert_eq(result.channels(), 2)
  assert_eq(result.samples()[0].length(), 64)
  assert_true((result.samples()[0][32] - 0.125).abs() < 0.0001)
  assert_true((result.samples()[1][32] + 0.0625).abs() < 0.0001)
  assert_eq(result.read_error(), "sidechain: truncated input")
}
