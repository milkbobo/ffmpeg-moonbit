///|
test "dcshift clips to signed 32-bit bounds without modifying input" {
  let pcm = [[0.25, 0.875], [-0.25, -0.875]]
  let positive = @libavfilter.audio_dcshift(pcm, shift=0.25).unwrap()
  let negative = @libavfilter.audio_dcshift(pcm, shift=-0.25).unwrap()
  assert_eq(positive, [[0.5, 2147483647.0 / 2147483648.0], [0.0, -0.625]])
  assert_eq(negative, [[0.0, 0.625], [-0.5, -1.0]])
  assert_eq(pcm[0], [0.25, 0.875])
  let limited = @libavfilter.audio_dcshift(pcm, shift=0.25, limiter_gain=0.125).unwrap()
  assert_true(limited[0][1] < positive[0][1])
}

///|
test "soft clipping applies a symmetric erf curve" {
  let clip = @libavfilter.audio_softclip(
    [[0.5, -0.5, 0.0]],
    Erf,
    sample_rate=8000,
  ).unwrap()
  assert_true((clip[0][0] - 0.5204998778130465).abs() < 1.0e-14)
  assert_eq(clip[0][1], -clip[0][0])
  assert_eq(clip[0][2], 0.0)
}

///|
test "soft clipping oversampling preserves duration and channel isolation" {
  let pcm = [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
  let clip = @libavfilter.audio_softclip(
    pcm,
    Hard,
    sample_rate=8000,
    oversample=4,
  ).unwrap()
  assert_eq(clip[0].length(), 4)
  assert_true(clip[0][1] > clip[0][0])
  assert_eq(clip[1], pcm[1])
  assert_true(
    @libavfilter.audio_softclip(pcm, Hard, sample_rate=8000, oversample=65)
    is Err(_),
  )
}
