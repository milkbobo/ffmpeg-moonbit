///|
test "atrim: half-open bounds, empty ranges and unequal planes" {
  let pcm = [[0.25, 0.5, 0.75], [-0.25, -0.5, -0.75]]
  assert_eq(@libavfilter.audio_trim(pcm, start=1L, end=2L).unwrap(), [
    [0.5],
    [-0.5],
  ])
  assert_eq(@libavfilter.audio_trim(pcm, start=1L).unwrap(), [
    [0.5, 0.75],
    [-0.5, -0.75],
  ])
  assert_eq(@libavfilter.audio_trim(pcm, end=0x7fffffffffffffffL).unwrap(), pcm)
  assert_eq(@libavfilter.audio_trim(pcm, start=55L).unwrap(), [[], []])
  assert_eq(@libavfilter.audio_trim(pcm, start=2L, end=1L).unwrap(), [[], []])
  assert_true(@libavfilter.audio_trim(pcm, end=-1L) is Err(_))
  assert_true(@libavfilter.audio_trim([[0.5], []]) is Err(_))
}

///|
test "adelay: per-channel delay, implicit zero and repeat last" {
  let pcm = [[0.25, 0.5], [-0.25, -0.5], [0.75, 0.125]]
  let delayed = @libavfilter.audio_delay(pcm, [2L, 1L]).unwrap()
  assert_eq(delayed, [
    [0.0, 0.0, 0.25, 0.5],
    [0.0, -0.25, -0.5, 0.0],
    [0.75, 0.125, 0.0, 0.0],
  ])
  let repeated = @libavfilter.audio_delay(pcm, [1L], repeat_last=true).unwrap()
  assert_eq(repeated, [[0.0, 0.25, 0.5], [0.0, -0.25, -0.5], [0.0, 0.75, 0.125]])
  assert_eq(@libavfilter.audio_delay(pcm, [0L, 0L, 0L, 200L]).unwrap(), pcm)
  assert_eq(@libavfilter.audio_delay([[], []], [1L, 2L]).unwrap(), [
    [0.0, 0.0],
    [0.0, 0.0],
  ])
  assert_true(@libavfilter.audio_delay(pcm, [-1L]) is Err(_))
  assert_true(@libavfilter.audio_delay(pcm, [0x7fffffffffffffffL]) is Err(_))
}

///|
test "apad: append silence or reach a minimum length" {
  let pcm = [[0.25, 0.5], [-0.25, -0.5]]
  assert_eq(@libavfilter.audio_pad(pcm, AddSamples(2L)).unwrap(), [
    [0.25, 0.5, 0.0, 0.0],
    [-0.25, -0.5, 0.0, 0.0],
  ])
  assert_eq(@libavfilter.audio_pad(pcm, MinimumSamples(3L)).unwrap(), [
    [0.25, 0.5, 0.0],
    [-0.25, -0.5, 0.0],
  ])
  assert_eq(@libavfilter.audio_pad(pcm, MinimumSamples(1L)).unwrap(), pcm)
  assert_eq(@libavfilter.audio_pad(pcm, AddSamples(0L)).unwrap(), pcm)
  assert_eq(@libavfilter.audio_pad([[]], MinimumSamples(2L)).unwrap(), [
    [0.0, 0.0],
  ])
  assert_true(@libavfilter.audio_pad(pcm, AddSamples(-1L)) is Err(_))
  assert_true(
    @libavfilter.audio_pad(pcm, MinimumSamples(0x7fffffffffffffffL)) is Err(_),
  )
  assert_true(@libavfilter.audio_pad([[0.0], []], AddSamples(2L)) is Err(_))
}

///|
test "areverse reverses each plane and preserves the source" {
  let pcm = [[0.25, 0.5, 0.75], [-0.125, -0.25, -0.5]]
  assert_eq(@libavfilter.audio_reverse(pcm).unwrap(), [
    [0.75, 0.5, 0.25],
    [-0.5, -0.25, -0.125],
  ])
  assert_eq(pcm[0], [0.25, 0.5, 0.75])
  assert_eq(@libavfilter.audio_reverse([[], []]).unwrap(), [[], []])
  assert_true(@libavfilter.audio_reverse([[0.25], []]) is Err(_))
}

///|
test "aloop keeps the prefix and tail and clamps the loop at EOF" {
  let pcm = [[0.125, 0.25, 0.5, 0.75], [-0.5, -0.75, -0.25, -0.125]]
  assert_eq(
    @libavfilter.audio_loop(pcm, count=2L, size=2L, start=1L).unwrap(),
    [
      [0.125, 0.25, 0.5, 0.25, 0.5, 0.25, 0.5, 0.75],
      [-0.5, -0.75, -0.25, -0.75, -0.25, -0.75, -0.25, -0.125],
    ],
  )
  assert_eq(
    @libavfilter.audio_loop(pcm, count=1L, size=9L, start=3L).unwrap(),
    [[0.125, 0.25, 0.5, 0.75, 0.75], [-0.5, -0.75, -0.25, -0.125, -0.125]],
  )
  assert_eq(
    @libavfilter.audio_loop(pcm, count=1L, size=3L, start=4L).unwrap(),
    pcm,
  )
  assert_eq(@libavfilter.audio_loop(pcm, count=0L, size=3L).unwrap(), pcm)
  assert_true(
    @libavfilter.audio_loop(pcm, count=0x7fffffffffffffffL, size=2L) is Err(_),
  )
}
