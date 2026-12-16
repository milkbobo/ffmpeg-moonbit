///|
test "bandpass rejects DC and supports both center gains" {
  let cycle = [0.0, 0.25, 0.0, -0.25]
  let wave = Array::makei(256, i => cycle[i % 4])
  let dc = Array::make(256, 0.5)
  let unity = @libavfilter.audio_biquad_filter(
    [wave, dc],
    BandPass(constant_skirt_gain=false),
    sample_rate=8000,
    frequency=2000.0,
  ).unwrap()
  let skirt = @libavfilter.audio_biquad_filter(
    [wave],
    BandPass(constant_skirt_gain=true),
    sample_rate=8000,
    frequency=2000.0,
  ).unwrap()
  assert_true((unity[0][253] - 0.25).abs() < 1.0e-12)
  assert_true(unity[1][253].abs() < 1.0e-12)
  assert_true((skirt[0][253] - 0.125).abs() < 1.0e-12)
}

///|
test "allpass keeps tone magnitude and changes phase" {
  let cycle = [0.0, 0.25, 0.0, -0.25]
  let wave = Array::makei(256, i => cycle[i % 4])
  for order in [1, 2] {
    let filtered = @libavfilter.audio_biquad_filter(
      [wave],
      AllPass(order),
      sample_rate=8000,
      frequency=1000.0,
    ).unwrap()
    let a = filtered[0][252]
    let b = filtered[0][253]
    assert_true((a * a + b * b - 0.0625).abs() < 1.0e-12)
    assert_true(a.abs() > 0.01)
  }
}

///|
test "bass and treble adjust opposite ends of the spectrum" {
  let dc = Array::make(256, 0.125)
  let nyquist = Array::makei(256, i => if i % 2 == 0 { 0.125 } else { -0.125 })
  for poles in [1, 2] {
    let boosted = @libavfilter.audio_biquad_filter(
      [dc, nyquist],
      Bass(poles, 6.020599913279624),
      sample_rate=8000,
      frequency=1000.0,
    ).unwrap()
    let cut = @libavfilter.audio_biquad_filter(
      [dc, nyquist],
      Treble(poles, -6.020599913279624),
      sample_rate=8000,
      frequency=1000.0,
    ).unwrap()
    assert_true((boosted[0][255] - 0.25).abs() < 1.0e-12)
    assert_true((boosted[1][255] + 0.125).abs() < 1.0e-12)
    assert_true((cut[0][255] - 0.125).abs() < 1.0e-12)
    assert_true((cut[1][255] + 0.0625).abs() < 1.0e-12)
  }
}

///|
test "peaking scales the center frequency and bandreject removes it" {
  let wave = Array::makei(256, i => [0.0, 0.25, 0.0, -0.25][i % 4])
  let boosted = @libavfilter.audio_biquad_filter(
    [wave],
    Peaking(6.020599913279624),
    sample_rate=8000,
    frequency=2000.0,
  ).unwrap()
  let cut = @libavfilter.audio_biquad_filter(
    [wave],
    Peaking(-6.020599913279624),
    sample_rate=8000,
    frequency=2000.0,
  ).unwrap()
  let rejected = @libavfilter.audio_biquad_filter(
    [wave],
    BandReject,
    sample_rate=8000,
    frequency=2000.0,
  ).unwrap()
  assert_true((boosted[0][253] - 0.5).abs() < 1.0e-12)
  assert_true((cut[0][253] - 0.125).abs() < 1.0e-12)
  assert_true(rejected[0][253].abs() < 1.0e-12)
}

///|
test "two-pole pass filters have the expected impulse response" {
  let pcm = [[1.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
  let low = @libavfilter.audio_pass_filter(
    pcm,
    LowPass,
    sample_rate=8000,
    frequency=2000.0,
    width=0.5,
  ).unwrap()
  let high = @libavfilter.audio_pass_filter(
    pcm,
    HighPass,
    sample_rate=8000,
    frequency=2000.0,
    width=0.5,
  ).unwrap()
  assert_eq(low[1], [0.0, 0.0, 0.0])
  assert_eq(high[1], [0.0, 0.0, 0.0])
  assert_eq(pcm[0], [1.0, 0.0, 0.0])
  assert_true((low[0][0] - 0.25).abs() < 1.0e-12)
  assert_true((low[0][1] - 0.5).abs() < 1.0e-12)
  assert_true((high[0][1] + 0.5).abs() < 1.0e-12)
}

///|
test "pass filters honor wet mix and FFmpeg bypass conditions" {
  let pcm = [[1.0, 0.0]]
  let wet = @libavfilter.audio_pass_filter(
    pcm,
    LowPass,
    sample_rate=8000,
    frequency=2000.0,
    poles=1,
  ).unwrap()
  let mix = @libavfilter.audio_pass_filter(
    pcm,
    LowPass,
    sample_rate=8000,
    frequency=2000.0,
    poles=1,
    mix=0.5,
  ).unwrap()
  assert_eq(mix[0], [0.5 + wet[0][0] * 0.5, wet[0][1] * 0.5])
  assert_eq(
    @libavfilter.audio_pass_filter(
      pcm,
      HighPass,
      sample_rate=8000,
      frequency=5000.0,
    ).unwrap(),
    pcm,
  )
  assert_eq(
    @libavfilter.audio_pass_filter(
      pcm,
      HighPass,
      sample_rate=8000,
      frequency=1000.0,
      width=0.0,
    ).unwrap(),
    pcm,
  )
  assert_true(
    @libavfilter.audio_pass_filter(
      pcm,
      HighPass,
      sample_rate=8000,
      frequency=1000.0,
      poles=3,
    )
    is Err(_),
  )
}

///|
test "tiltshelf tilts the low and high ends symmetrically" {
  let gain = 6.020599913279624
  let dc = Array::make(2048, 0.125)
  let nyquist = Array::makei(2048, i => if i % 2 == 0 { 0.125 } else { -0.125 })
  for poles in [1, 2] {
    let tilted = @libavfilter.audio_biquad_filter(
      [dc, nyquist],
      TiltShelf(poles, gain),
      sample_rate=8000,
      frequency=1000.0,
    ).unwrap()
    assert_true((tilted[0][2047] - 0.25).abs() < 1.0e-7)
    assert_true((tilted[1][2047] + 0.0625).abs() < 1.0e-7)
  }
  let transforms : Array[@libavfilter.AudioBiquadTransform] = [
    DirectFormI, DirectFormII, TransposedDirectFormI,
    TransposedDirectFormII, Lattice, StateVariable, ZeroDelay,
  ]
  for transform in transforms {
    let tilted = @libavfilter.audio_biquad_filter(
      [dc, nyquist],
      TiltShelf(2, gain),
      sample_rate=8000,
      frequency=1000.0,
      transform~,
    ).unwrap()
    assert_true((tilted[0][2047] - 0.25).abs() < 1.0e-5)
    assert_true((tilted[1][2047] + 0.0625).abs() < 1.0e-5)
  }
  assert_eq(
    @libavfilter.audio_biquad_filter(
      [dc],
      TiltShelf(2, 0.0),
      sample_rate=8000,
      frequency=1000.0,
    ).unwrap(),
    [dc],
  )
}

///|
test "raw biquad uses given coefficients, a0, mix, normalize and transforms" {
  let pcm = [[1.0, 2.0, 3.0, 4.0]]
  let identity = @libavfilter.audio_biquad_filter(
    pcm,
    Biquad(a0=1.0, a1=0.0, a2=0.0, b0=1.0, b1=0.0, b2=0.0),
    sample_rate=8000,
    frequency=0.0,
  ).unwrap()
  assert_eq(identity, pcm)
  let scaled = @libavfilter.audio_biquad_filter(
    pcm,
    Biquad(a0=2.0, a1=0.0, a2=0.0, b0=1.0, b1=0.0, b2=0.0),
    sample_rate=8000,
    frequency=0.0,
  ).unwrap()
  assert_eq(scaled, [[0.5, 1.0, 1.5, 2.0]])
  let delayed = @libavfilter.audio_biquad_filter(
    pcm,
    Biquad(a0=1.0, a1=0.0, a2=0.0, b0=1.0, b1=1.0, b2=0.0),
    sample_rate=8000,
    frequency=0.0,
  ).unwrap()
  assert_eq(delayed, [[1.0, 3.0, 5.0, 7.0]])
  let mixed = @libavfilter.audio_biquad_filter(
    pcm,
    Biquad(a0=1.0, a1=0.0, a2=0.0, b0=2.0, b1=0.0, b2=0.0),
    sample_rate=8000,
    frequency=0.0,
    mix=0.5,
  ).unwrap()
  assert_eq(mixed, [[1.5, 3.0, 4.5, 6.0]])
  let normalized = @libavfilter.audio_biquad_filter(
    pcm,
    Biquad(a0=1.0, a1=0.0, a2=0.0, b0=2.0, b1=0.0, b2=0.0),
    sample_rate=8000,
    frequency=0.0,
    normalize=true,
  ).unwrap()
  assert_eq(normalized, pcm)
  let transforms : Array[@libavfilter.AudioBiquadTransform] = [
    DirectFormI, DirectFormII, TransposedDirectFormI,
    TransposedDirectFormII, Lattice, StateVariable, ZeroDelay,
  ]
  for transform in transforms {
    let out = @libavfilter.audio_biquad_filter(
      pcm,
      Biquad(a0=1.0, a1=0.0, a2=0.0, b0=1.0, b1=0.0, b2=0.0),
      sample_rate=8000,
      frequency=0.0,
      transform~,
    ).unwrap()
    assert_eq(out, pcm)
  }
}
