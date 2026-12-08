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
