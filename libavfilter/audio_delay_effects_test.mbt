///|
test "chorus validates its taps and keeps the input" {
  let pcm = [[0.5, -0.25], [0.125, 0.0]]
  let taps : Array[@libavfilter.AudioChorusTap] = [
    { delay: 50.0, decay: 0.5, speed: 1.0, depth: 2.0 },
  ]
  let wet = @libavfilter.audio_chorus(pcm, taps, sample_rate=1000).unwrap()
  // 52 samples of sweep and tail follow the two input samples.
  assert_eq(wet[0].length(), 54)
  // The sweep reads 0 to 2 samples back, so the second sample hears the
  // first. The arithmetic is single precision.
  let gain = Float::from_double(0.4)
  assert_eq(wet[0][0], (Float::from_double(0.5) * gain * gain).to_double())
  assert_eq(
    wet[0][1],
    ((Float::from_double(-0.25) * gain + Float::from_double(0.25)) * gain).to_double(),
  )
  assert_eq(pcm[0], [0.5, -0.25])
  assert_true(@libavfilter.audio_chorus(pcm, [], sample_rate=1000) is Err(_))
  assert_true(
    @libavfilter.audio_chorus(
      pcm,
      [{ delay: 50.0, decay: 0.5, speed: 0.0, depth: 2.0 }],
      sample_rate=1000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_chorus(
      pcm,
      [{ delay: 50.0, decay: 0.5, speed: 2000.0, depth: 2.0 }],
      sample_rate=1000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_chorus(
      pcm,
      [{ delay: 50.0, decay: 0.5, speed: 1.0, depth: 2.0 }],
      sample_rate=1000,
      in_gain=2.0,
    )
    is Err(_),
  )
  assert_true(@libavfilter.audio_chorus([[0.5], [0.5, 0.5]], taps, sample_rate=1000) is Err(_))
}

///|
test "flanger and phaser reject options outside FFmpeg's ranges" {
  let pcm = [[0.5]]
  for
    bad in [
      @libavfilter.audio_flanger(pcm, sample_rate=1000, delay=31.0),
      @libavfilter.audio_flanger(pcm, sample_rate=1000, depth=11.0),
      @libavfilter.audio_flanger(pcm, sample_rate=1000, regen=96.0),
      @libavfilter.audio_flanger(pcm, sample_rate=1000, width=101.0),
      @libavfilter.audio_flanger(pcm, sample_rate=1000, speed=0.09),
      @libavfilter.audio_flanger(pcm, sample_rate=1000, channel_phase=101.0),
      @libavfilter.audio_flanger(pcm, sample_rate=0),
      @libavfilter.audio_phaser(pcm, sample_rate=1000, delay=0.01),
      @libavfilter.audio_phaser(pcm, sample_rate=1000, decay=0.991),
      @libavfilter.audio_phaser(pcm, sample_rate=1000, speed=2.1),
      @libavfilter.audio_phaser(pcm, sample_rate=1000, out_gain=-1.0),
    ] {
    assert_true(bad is Err(_))
  }
  // A delay of 0.5 ms at 1 kHz rounds to exactly one sample.
  assert_true(@libavfilter.audio_phaser(pcm, sample_rate=1000, delay=0.5) is Ok(_))
}

///|
test "phaser keeps float output single precision and wraps integer output" {
  // in_gain 1 and decay 0.5 feed each sample back once at half amplitude.
  let wet = @libavfilter.audio_phaser(
    [[0.5, 0.25, -0.125]],
    sample_rate=1000,
    in_gain=1.0,
    out_gain=2.0,
    decay=0.5,
    delay=1.0,
    speed=1.0,
  ).unwrap()
  // The single-sample delay reads back the previous value before it is
  // overwritten: 0.5 * 2, (0.25 + 0.25) * 2, (-0.125 + 0.25) * 2.
  assert_eq(wet, [[1.0, 1.0, 0.25]])
  let wrapped = @libavfilter.audio_phaser(
    [[1.0, 1.0, 1.0]],
    sample_rate=1000,
    in_gain=1.0,
    out_gain=4.0,
    decay=0.9,
    delay=1.0,
    speed=1.0,
    integer_scale=32768.0,
  ).unwrap()
  // 4.0 * 32768 = 131072 wraps to 0 in s16.
  assert_eq(wrapped[0][0], 0.0)
}

///|
test "haas reads the middle from each source and validates the sides" {
  let pcm = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]]
  let left = @libavfilter.audio_haas(pcm, sample_rate=1000, middle_source=@libavfilter.AudioHaasSource::Left)
    .unwrap()
  let right = @libavfilter.audio_haas(pcm, sample_rate=1000, middle_source=@libavfilter.AudioHaasSource::Right)
    .unwrap()
  let side = @libavfilter.audio_haas(pcm, sample_rate=1000, middle_source=@libavfilter.AudioHaasSource::Side)
    .unwrap()
  assert_eq(left[0][:2], [1.0, 0.0])
  assert_eq(right[1][:2], [0.0, 1.0])
  assert_eq(side[0][:2], [0.5, -0.5])
  // Inverting the middle negates the direct signal only.
  let inverted = @libavfilter.audio_haas(
    pcm,
    sample_rate=1000,
    middle_source=@libavfilter.AudioHaasSource::Left,
    middle_phase=true,
  )
    .unwrap()
  assert_eq(inverted[0][:2], [-1.0, 0.0])
  assert_true(@libavfilter.audio_haas([[0.5]], sample_rate=1000) is Err(_))
  assert_true(@libavfilter.audio_haas(pcm, sample_rate=1000, level_in=0.01) is Err(_))
  assert_true(
    @libavfilter.audio_haas(pcm, sample_rate=1000, left={ delay: 41.0, balance: -1.0, gain: 1.0, inverted: false })
      is Err(_),
  )
}
