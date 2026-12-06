///|
fn silence_reference_pcm() -> Array[Array[Double]] {
  [
    Array::makei(26, i => {
      match i {
        0..<=4 | 7..<=12 | 18..<=25 => 0.0
        5 => 0.125
        _ => 0.5
      }
    }),
    Array::makei(26, i => {
      match i {
        0 | 1 | 3..<=6 | 9..<=15 | 20..<=25 => -0.01
        16 => -0.125
        _ => -0.5
      }
    }),
  ]
}

///|
fn silence_reference_ranges(
  intervals : Array[@libavfilter.SilenceInterval],
) -> Array[(Int32?, Int64, Int64)] {
  intervals.map(interval => {
    (interval.channel, interval.start_sample, interval.end_sample)
  })
}

///|
test "silencedetect: stereo and per-channel ranges match FFmpeg 9.0.3" {
  let samples = silence_reference_pcm()
  let combined = @libavfilter.audio_detect_silence(
    samples,
    minimum_samples=3L,
    noise=0.125,
  ).unwrap()
  assert_eq(silence_reference_ranges(combined), [
    (None, 9L, 13L),
    (None, 20L, 26L),
  ])
  let per_channel = @libavfilter.audio_detect_silence(
    samples,
    minimum_samples=3L,
    noise=0.125,
    per_channel=true,
  ).unwrap()
  assert_eq(silence_reference_ranges(per_channel), [
    (Some(0), 0L, 5L),
    (Some(1), 3L, 7L),
    (Some(0), 7L, 13L),
    (Some(1), 9L, 16L),
    (Some(0), 18L, 26L),
    (Some(1), 20L, 26L),
  ])
}

///|
test "silencedetect: chunk boundaries, empty chunks and EOF" {
  let samples = silence_reference_pcm()
  for per_channel in [false, true] {
    let detector = @libavfilter.SilenceDetector::new(
      channels=2,
      minimum_samples=3L,
      noise=0.125,
      per_channel~,
    ).unwrap()
    let ranges = []
    let mut from = 0
    for end in [1, 4, 4, 8, 13, 19, 25, 26] {
      let chunk = samples.map(plane => plane[from:end].to_owned())
      for event in detector.push(chunk).unwrap() {
        ranges.push(event)
      }
      from = end
    }
    let trailing = detector.finish()
    assert_eq(trailing.length(), if per_channel { 2 } else { 1 })
    for event in trailing {
      ranges.push(event)
    }
    assert_eq(
      ranges,
      @libavfilter.audio_detect_silence(
        samples,
        minimum_samples=3L,
        noise=0.125,
        per_channel~,
      ).unwrap(),
    )
    assert_eq(detector.finish(), [])
    assert_true(detector.push([[], []]) is Err(_))
  }
}

///|
test "silencedetect: combined mode counts consecutive interleaved samples" {
  let result = @libavfilter.audio_detect_silence(
    [[0.5, 0.0, 0.0], [0.0, 0.0, 0.5]],
    minimum_samples=2L,
  ).unwrap()
  assert_eq(silence_reference_ranges(result), [(None, 1L, 2L)])
}

///|
test "silencedetect: strict amplitude threshold and minimum duration" {
  let samples = [[0.0, 0.125, 0.0, -0.125, 0.0]]
  let result = @libavfilter.audio_detect_silence(
    samples,
    minimum_samples=0L,
    noise=0.125,
  ).unwrap()
  assert_eq(silence_reference_ranges(result), [
    (None, 0L, 1L),
    (None, 2L, 3L),
    (None, 4L, 5L),
  ])
  assert_eq(
    @libavfilter.audio_detect_silence(samples, minimum_samples=2L, noise=0.125).unwrap(),
    [],
  )
  assert_eq(
    @libavfilter.audio_detect_silence([[0.0]], minimum_samples=1L, noise=0.0).unwrap(),
    [],
  )
}

///|
test "silencedetect: invalid chunks do not advance the timeline" {
  let detector = @libavfilter.SilenceDetector::new(
    channels=2,
    minimum_samples=2L,
  ).unwrap()
  assert_eq(detector.push([[0.0], [0.0]]).unwrap(), [])
  assert_true(detector.push([[0.0, 1.0], [0.0]]) is Err(_))
  assert_true(detector.push([[0.0]]) is Err(_))
  let events = detector.push([[0.0, 1.0], [0.0, 1.0]]).unwrap()
  assert_eq(silence_reference_ranges(events), [(None, 0L, 2L)])
  assert_true(
    @libavfilter.SilenceDetector::new(channels=0, minimum_samples=2L) is Err(_),
  )
  assert_true(
    @libavfilter.SilenceDetector::new(channels=2, minimum_samples=-1L) is Err(_),
  )
  assert_true(
    @libavfilter.SilenceDetector::new(
      channels=2,
      minimum_samples=2L,
      noise=-0.1,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.SilenceDetector::new(
      channels=2,
      minimum_samples=0x7fffffffffffffffL,
    )
    is Err(_),
  )
}
