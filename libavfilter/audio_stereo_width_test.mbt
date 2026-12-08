///|
test "extra stereo scales width, clips optionally and keeps the input" {
  let pcm = [[0.75, 0.25], [-0.75, 0.25]]
  assert_eq(@libavfilter.audio_extra_stereo(pcm, multiplier=2.0).unwrap(), [
    [1.0, 0.25],
    [-1.0, 0.25],
  ])
  assert_eq(
    @libavfilter.audio_extra_stereo(pcm, multiplier=2.0, clip=false).unwrap(),
    [[1.5, 0.25], [-1.5, 0.25]],
  )
  assert_eq(@libavfilter.audio_extra_stereo(pcm, multiplier=0.0).unwrap(), [
    [0.0, 0.25],
    [0.0, 0.25],
  ])
  assert_eq(pcm[0], [0.75, 0.25])
  assert_true(@libavfilter.audio_extra_stereo([[0.75]]) is Err(_))
}

///|
test "stereo widening rounds delay to even and does not extend the clip" {
  let impulse = [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
  let width = @libavfilter.audio_stereo_widen(
    impulse,
    sample_rate=1000,
    delay=2.5,
    feedback=0.5,
    crossfeed=0.25,
    drymix=0.75,
  ).unwrap()
  assert_eq(width, [[0.75, 0.0, 0.0, 0.0], [-0.25, 0.0, -0.5, 0.0]])
  assert_true(
    @libavfilter.audio_stereo_widen(impulse, sample_rate=100, delay=1.0)
    is Err(_),
  )
}
