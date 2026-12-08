///|
test "tremolo repeats the gain table and starts at unity" {
  let pcm = [[0.5, 0.5, 0.5, 0.5, 0.5], [-0.5, -0.5, -0.5, -0.5, -0.5]]
  let output = @libavfilter.audio_tremolo(
    pcm,
    sample_rate=8,
    frequency=2.0,
    depth=1.0,
  ).unwrap()
  let expected = [0.5, 0.25, 0.0, 0.25, 0.5]
  for i in 0..<expected.length() {
    assert_true((output[0][i] - expected[i]).abs() < 1.0e-15)
    assert_eq(output[1][i], -output[0][i])
  }
  assert_eq(
    @libavfilter.audio_tremolo(pcm, sample_rate=8, depth=0.0).unwrap(),
    pcm,
  )
  assert_true(
    @libavfilter.audio_tremolo(pcm, sample_rate=8, frequency=0.0) is Err(_),
  )
}

///|
test "vibrato interpolates delayed samples with channel isolation" {
  let pcm = [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
  let output = @libavfilter.audio_vibrato(pcm, sample_rate=400, frequency=100.0).unwrap()
  assert_eq(output, [[0.0, 0.25, 0.5, 0.0], [0.0, 0.0, 0.0, 0.0]])
  assert_eq(pcm[0], [1.0, 0.0, 0.0, 0.0])
  assert_eq(@libavfilter.audio_vibrato([[], []], sample_rate=8000).unwrap(), [
    [],
    [],
  ])
}
