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
