///|
test "limiter reduces both channels ahead of peaks and flushes the compensated tail" {
  let pcm = [[0.25, 1.0, 0.25], [0.125, -0.25, 0.125]]
  let limiter = @libavfilter.AudioLimiter::new()
  limiter.limit = 0.5
  limiter.level = false
  limiter.attack = 3.0
  limiter.release = 10.0
  limiter.latency = true
  let limited = limiter.apply(pcm, sample_rate=1000).unwrap()
  assert_true((limited[0][0] - 1.0 / 6.0).abs() < 1.0e-12)
  assert_true((limited[0][1] - 0.5).abs() < 1.0e-12)
  assert_true((limited[0][2] - 0.1375).abs() < 1.0e-12)
  assert_true((limited[1][1] + 0.125).abs() < 1.0e-12)
  assert_eq(pcm[0], [0.25, 1.0, 0.25])
  limiter.latency = false
  let delayed = limiter.apply(pcm, sample_rate=1000).unwrap()
  assert_eq(delayed[0][:2].to_owned(), [0.0, 0.0])
  assert_eq(delayed[0][2], limited[0][0])
}

///|
test "limiter handles shorter clips and rejects sub-sample lookahead" {
  let limiter = @libavfilter.AudioLimiter::new()
  limiter.latency = true
  assert_eq(limiter.apply([[0.75]], sample_rate=1000).unwrap(), [[0.75]])
  assert_eq(limiter.apply([[], []], sample_rate=1000).unwrap(), [[], []])
  limiter.attack = 0.1
  assert_true(limiter.apply([[0.75]], sample_rate=1000) is Err(_))
}
