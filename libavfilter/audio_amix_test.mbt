///|
test "amix duration, repeated weight and polarity options" {
  let inputs = [
    [[0.5, 0.5]],
    [[0.25, 0.25, 0.25]],
    [[-0.25, -0.25, -0.25, -0.25]],
  ]
  let mix = @libavfilter.AudioMixOptions::new()
  mix.dropout_transition = 0.0
  let longest = mix.apply(inputs, sample_rate=8).unwrap()[0]
  assert_eq(longest.length(), 4)
  assert_true((longest[0] - 1.0 / 6.0).abs() < 0.0000001)
  assert_eq(longest[1], longest[0])
  assert_eq(longest[2], 0.0)
  assert_eq(longest[3], -0.25)
  mix.weights = [-1.0, 0.5]
  mix.duration = Shortest
  assert_eq(mix.apply(inputs, sample_rate=8).unwrap(), [[-0.25, -0.25]])
  mix.duration = First
  mix.normalize = false
  assert_eq(mix.apply(inputs, sample_rate=8).unwrap(), [[0.5, 0.5]])
  let longer_first = [[[0.5, 0.5, 0.5]], [[0.25]]]
  mix.weights = [1.0]
  assert_eq(mix.apply(longer_first, sample_rate=8).unwrap(), [[0.75, 0.5, 0.5]])
  mix.duration = Shortest
  assert_eq(mix.apply(longer_first, sample_rate=8).unwrap(), [[0.75]])
}

///|
test "amix dropout ramps the normalization after an input ends" {
  let mix = @libavfilter.AudioMixOptions::new()
  mix.dropout_transition = 1.0
  let pcm = mix
    .apply([[[0.5, 0.5, 0.5, 0.5, 0.5, 0.5]], [[0.0, 0.0]]], sample_rate=4)
    .unwrap()
  assert_eq(pcm[0][:2].to_owned(), [0.25, 0.25])
  for i, divisor in [1.75, 1.5, 1.25, 1.0] {
    assert_true((pcm[0][i + 2] - 0.5 / divisor).abs() <= 0.0000001)
  }
}

///|
test "amix rejects invalid planes and weights and keeps silent inputs in the duration" {
  let mix = @libavfilter.AudioMixOptions::new()
  assert_true(mix.apply([[[0.0]], [[0.0], [0.0]]], sample_rate=8) is Err(_))
  assert_true(mix.apply([[[0.0], []]], sample_rate=8) is Err(_))
  mix.weights = [0.0, 0.0]
  assert_eq(mix.apply([[[0.5]], [[0.5, 0.5]]], sample_rate=8).unwrap(), [
    [0.0, 0.0],
  ])
  mix.weights = [1.0 / 0.0]
  assert_true(mix.apply([[[0.0]]], sample_rate=8) is Err(_))
}
