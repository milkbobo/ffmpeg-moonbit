///|
test "pan supports normalized signed gains and silent rows" {
  let pcm = [[0.5, -0.25], [0.25, 0.25]]
  let output = @libavfilter.audio_pan(
    pcm,
    [[2.0, -2.0], [0.0, 0.0]],
    [true, false],
    domain=Int16,
  ).unwrap()
  assert_eq(output, [[0.125, -0.25], [0.0, 0.0]])
  assert_eq(pcm, [[0.5, -0.25], [0.25, 0.25]])
  assert_true(@libavfilter.audio_pan(pcm, [[1.0]], [false]) is Err(_))
}

///|
test "pan reuses swresample-compatible clipping for 16-bit sums" {
  let pcm = [[0.875, -0.875], [0.875, -0.875]]
  let output = @libavfilter.audio_pan(pcm, [[1.0, 1.0]], [false], domain=Int16).unwrap()
  assert_eq(output, [[32767.0 / 32768.0, -1.0]])
}
