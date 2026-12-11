///|
test "compressor shares the maximum channel envelope and honors dry mix" {
  let pcm = [[0.5], [0.25]]
  let compressor = @libavfilter.AudioDynamics::new(Compressor)
  compressor.rms = false
  compressor.maximum = true
  compressor.attack = 0.01
  compressor.knee = 1.0
  compressor.mix = 0.5
  let output = compressor.apply(pcm, sample_rate=8000).unwrap()
  assert_true((output[0][0] - 0.375).abs() < 1.0e-12)
  assert_true((output[1][0] - 0.1875).abs() < 1.0e-12)
  assert_eq(pcm, [[0.5], [0.25]])
}

///|
test "gate limits the attenuation and leaves loud samples alone" {
  let gate = @libavfilter.AudioDynamics::new(Gate)
  gate.rms = false
  gate.threshold = 0.25
  gate.range = 0.25
  gate.attack = 0.01
  gate.release = 0.01
  gate.knee = 1.0
  let output = gate.apply([[0.5, 0.03125]], sample_rate=8000).unwrap()
  assert_eq(output, [[0.5, 0.0078125]])
  gate.attack = 0.0
  assert_true(gate.apply([[0.5]], sample_rate=8000) is Err(_))
}

///|
test "sidechain compressor links main channels to an independent detector" {
  let effect = @libavfilter.AudioDynamics::new(Compressor)
  effect.threshold = 0.25
  effect.attack = 0.01
  effect.knee = 1.0
  effect.rms = false
  let main = [[0.5, 0.5, 0.5], [-0.25, -0.25, -0.25]]
  let detector = [[0.0, 0.5]]
  let output = effect
    .apply_sidechain(main, detector, sample_rate=8000, detector_gain=2.0)
    .unwrap()
  assert_eq(output, [[0.5, 0.25], [-0.25, -0.125]])
  assert_eq(main[0], [0.5, 0.5, 0.5])
  assert_true(
    effect.apply_sidechain(main, [[0.5], []], sample_rate=8000) is Err(_),
  )
}

///|
test "sidechain gate uses detector channel linking and the minimum gain" {
  let effect = @libavfilter.AudioDynamics::new(Gate)
  effect.threshold = 0.25
  effect.attack = 0.01
  effect.release = 0.01
  effect.knee = 1.0
  effect.rms = false
  effect.range = 0.75
  let main = [[0.5, 0.5]]
  let detector = [[0.375, 0.125, 0.125], [0.0, 0.125, 0.125]]
  assert_eq(effect.apply_sidechain(main, detector, sample_rate=8000).unwrap(), [
    [0.375, 0.375],
  ])
  effect.maximum = true
  assert_eq(effect.apply_sidechain(main, detector, sample_rate=8000).unwrap(), [
    [0.5, 0.375],
  ])
}
