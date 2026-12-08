///|
test "silenceremove trims the start and optionally restarts after a pause" {
  let pcm = [[0.0, 0.0, 0.5, 0.5, 0.0, 0.0, 0.0, 0.75, 0.0, 0.0]]
  let remove = @libavfilter.SilenceRemoval::new()
  remove.start_periods = 1
  remove.stop_periods = -1
  remove.stop_duration = 1
  assert_eq(remove.apply(pcm).unwrap(), [[0.5, 0.5, 0.0, 0.75, 0.0]])
  remove.stop_periods = 1
  assert_eq(remove.apply(pcm).unwrap(), [[0.5, 0.5, 0.0]])
  assert_eq(remove.apply([[0.0, 0.0]]).unwrap(), [[]])
}

///|
test "silenceremove peak hold honors all-channel start and expires old peaks" {
  let pcm = [[0.5, 0.0, 0.0, 0.5, 0.0, 0.0], [0.0, 0.5, 0.0, 0.5, 0.0, 0.0]]
  let remove = @libavfilter.SilenceRemoval::new(window=2)
  remove.start_periods = 1
  remove.start_all = true
  remove.stop_periods = 1
  remove.start_threshold = 0.4
  remove.stop_threshold = 0.4
  remove.detection = Peak
  assert_eq(remove.apply(pcm).unwrap(), [
    [0.0, 0.0, 0.5, 0.0],
    [0.5, 0.0, 0.5, 0.0],
  ])
}
