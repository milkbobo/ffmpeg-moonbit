///|
test "alimiter options configure dB ceiling and lookahead switches" {
  guard decode_audio_parse_edits(
      "alimiter=limit=-6dB:attack=3:release=20:asc=on:asc_level=0.25:level=0:latency=yes",
    )[0]
    is Limit(limiter) else {
    fail("expected alimiter")
  }
  assert_true((limiter.limit - 0.5011872336272722).abs() < 1.0e-12)
  assert_eq(limiter.attack, 3.0)
  assert_eq(limiter.release, 20.0)
  assert_eq(limiter.asc_level, 0.25)
  assert_true(limiter.asc)
  assert_true(limiter.latency)
  assert_false(limiter.level)
}
