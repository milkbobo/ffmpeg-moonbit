///|
test "silenceremove parses time, dB thresholds and channel mode" {
  guard decode_audio_parse_edits(
      "silenceremove=start_periods=1:start_threshold=-20dB:start_mode=all:stop_periods=-1:window=0:stop_duration=2ms:detection=peak",
    )[0]
    is RemoveSilence(edit) else {
    fail("expected silence removal")
  }
  assert_true((edit.config.start_threshold - 0.1).abs() < 1.0e-12)
  assert_true(edit.config.start_all)
  assert_eq(edit.config.stop_periods, -1)
  assert_eq(edit.stop_duration.samples(8000), 16L)
  assert_eq(edit.window.samples(8000), 0L)
  assert_true(edit.config.detection is Peak)
}
