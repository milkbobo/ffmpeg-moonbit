///|
test "aecho applies independent taps to each plane and flushes the tail" {
  let pcm = [[0.5, 0.0], [-0.25, 0.0]]
  let echoed = @libavfilter.audio_echo(
    pcm,
    [(1.0, 0.5), (2.0, 0.25)],
    sample_rate=1000,
    in_gain=0.5,
    out_gain=1.0,
  ).unwrap()
  assert_eq(echoed, [[0.25, 0.25, 0.125, 0.0], [-0.125, -0.125, -0.0625, 0.0]])
  assert_eq(pcm, [[0.5, 0.0], [-0.25, 0.0]])
}

///|
test "aecho clips output and guards invalid delays" {
  let pcm = [[-1.0, -1.0]]
  assert_eq(
    @libavfilter.audio_echo(
      pcm,
      [(1.9, 1.0)],
      sample_rate=1000,
      in_gain=1.0,
      out_gain=1.0,
    ).unwrap(),
    [[-1.0, -1.0, -1.0]],
  )
  assert_true(
    @libavfilter.audio_echo(pcm, [(0.5, 1.0)], sample_rate=1000) is Err(_),
  )
  assert_true(
    @libavfilter.audio_echo(pcm, [(1.0, 0.0)], sample_rate=1000) is Err(_),
  )
  assert_true(
    @libavfilter.audio_echo(pcm, [(90000.0, 1.0)], sample_rate=0x7fffffff)
    is Err(_),
  )
}
