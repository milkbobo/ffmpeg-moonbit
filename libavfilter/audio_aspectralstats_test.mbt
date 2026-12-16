// Unit tests for the port of libavfilter/af_aspectralstats.c.
// The impulse with a rectangular window has unit magnitude in every bin, so
// the expected statistics are known analytically.

///|
fn astats_near(value : Float, expected : Double, tolerance : Double) -> Bool {
  let d = value.to_double() - expected
  let abs_d = if d < 0.0 { -d } else { d }
  abs_d <= tolerance
}

///|
test "audio_aspectralstats rejects invalid inputs and options" {
  assert_true(
    @libavfilter.audio_aspectralstats([[0.0], [0.0, 0.0]], sample_rate=8000) is
    Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats([[0.0]], sample_rate=0) is Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats(
      [[0.0]],
      win_size=16,
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats(
      [[0.0]],
      win_size=48,
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats(
      [[0.0]],
      win_size=65537,
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats(
      [[0.0]],
      win_size=32,
      overlap=Float::from_double(-0.1),
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats(
      [[0.0]],
      win_size=32,
      overlap=Float::from_double(1.1),
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aspectralstats(
      [[0.0]],
      win_size=32,
      overlap=Float::from_double(0.9999),
      sample_rate=8000,
    )
    is Err(_),
  )
}

///|
test "aspectralstats impulse statistics match their analytic values" {
  let plane = Array::make(32, 0.0)
  plane[0] = 1.0
  let frames = @libavfilter.audio_aspectralstats(
    [plane],
    win_size=32,
    win_func=@libavfilter.WFUNC_RECT,
    overlap=Float::from_double(0.0),
    sample_rate=32,
  ).unwrap()
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 1)
  let st = frames[0][0]
  assert_true(astats_near(st.mean, 0.03125, 0.00001))
  assert_true(astats_near(st.variance, 0.0, 0.00001))
  assert_true(astats_near(st.centroid, 7.5, 0.00001))
  assert_true(astats_near(st.spread, (21.25).sqrt(), 0.0001))
  assert_true(astats_near(st.skewness, 0.0, 0.00001))
  assert_true(astats_near(st.kurtosis, 808.5625 / (21.25 * 21.25), 0.0001))
  assert_true(astats_near(st.entropy, 0.625, 0.00001))
  assert_true(astats_near(st.flatness, 1.0, 0.00001))
  assert_true(astats_near(st.crest, 1.0, 0.00001))
  assert_true(astats_near(st.flux, 0.125, 0.00001))
  assert_true(astats_near(st.slope, 0.0, 0.00001))
  assert_true(astats_near(st.decrease, 0.0, 0.00001))
  assert_true(astats_near(st.rolloff, 13.0, 0.00001))
}

///|
test "aspectralstats keeps flux state and partial tail frames" {
  let plane = Array::make(64, 0.0)
  plane[0] = 1.0
  plane[32] = 2.0
  let frames = @libavfilter.audio_aspectralstats(
    [plane],
    win_size=32,
    win_func=@libavfilter.WFUNC_RECT,
    overlap=Float::from_double(0.0),
    sample_rate=32,
  ).unwrap()
  assert_eq(frames.length(), 2)
  assert_true(astats_near(frames[0][0].mean, 0.03125, 0.00001))
  assert_true(astats_near(frames[0][0].flux, 0.125, 0.00001))
  assert_true(astats_near(frames[1][0].mean, 0.0625, 0.00001))
  assert_true(astats_near(frames[1][0].flux, 0.125, 0.00001))
  let tail = Array::make(40, 0.0)
  tail[0] = 1.0
  let tail_frames = @libavfilter.audio_aspectralstats(
    [tail],
    win_size=32,
    win_func=@libavfilter.WFUNC_RECT,
    overlap=Float::from_double(0.0),
    sample_rate=32,
  ).unwrap()
  assert_eq(tail_frames.length(), 2)
}

///|
test "aspectralstats measure bits and overlap=1 default" {
  let plane = Array::make(64, 0.0)
  plane[0] = 1.0
  let frames = @libavfilter.audio_aspectralstats(
    [plane],
    win_size=32,
    win_func=@libavfilter.WFUNC_RECT,
    overlap=Float::from_double(0.0),
    measure=(1UL << 0) | (1UL << 8),
    sample_rate=32,
  ).unwrap()
  assert_eq(frames.length(), 2)
  let st = frames[0][0]
  assert_true(astats_near(st.mean, 0.03125, 0.00001))
  assert_true(astats_near(st.crest, 1.0, 0.00001))
  assert_true(astats_near(st.centroid, 0.0, 0.0))
  assert_true(astats_near(st.flux, 0.0, 0.0))
  let many = @libavfilter.audio_aspectralstats(
    [plane],
    win_size=32,
    win_func=@libavfilter.WFUNC_HANNING,
    overlap=Float::from_double(1.0),
    sample_rate=32,
  ).unwrap()
  assert_eq(many.length(), 4)
  let none = @libavfilter.audio_aspectralstats(
    [plane],
    win_size=32,
    win_func=@libavfilter.WFUNC_RECT,
    overlap=Float::from_double(0.0),
    measure=0UL,
    sample_rate=32,
  ).unwrap()
  assert_eq(none.length(), 2)
  assert_true(astats_near(none[0][0].mean, 0.0, 0.0))
  assert_true(astats_near(none[0][0].centroid, 0.0, 0.0))
}

///|
test "aspectralstats keeps channels independent" {
  let left = Array::make(32, 0.0)
  let right = Array::make(32, 0.0)
  left[0] = 1.0
  right[0] = 2.0
  let frames = @libavfilter.audio_aspectralstats(
    [left, right],
    win_size=32,
    win_func=@libavfilter.WFUNC_RECT,
    overlap=Float::from_double(0.0),
    sample_rate=32,
  ).unwrap()
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 2)
  assert_true(astats_near(frames[0][0].mean, 0.03125, 0.00001))
  assert_true(astats_near(frames[0][1].mean, 0.0625, 0.00001))
  assert_true(astats_near(frames[0][0].rolloff, 13.0, 0.00001))
  assert_true(astats_near(frames[0][1].rolloff, 13.0, 0.00001))
}
