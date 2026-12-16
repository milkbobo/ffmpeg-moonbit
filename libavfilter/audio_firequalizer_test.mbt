// Analytic unit tests for the port of libavfilter/af_firequalizer.c.
// With a flat gain the kernel is a delayed impulse at the filter center, so
// the output is the delayed and scaled input followed by zero flush samples.

///|
fn fireq_near(value : Double, expected : Double, tolerance : Double) -> Bool {
  let d = value - expected
  let abs_d = if d < 0.0 { -d } else { d }
  abs_d <= tolerance
}

///|
fn fireq_assert_delayed(
  out : Array[Double],
  input : Array[Double],
  center : Int,
  scale : Double,
  tail : Int,
) -> Unit raise {
  assert_eq(out.length(), input.length() + tail)
  for i in 0..<out.length() {
    let expected = if i >= center && i < center + input.length() {
      input[i - center] * scale
    } else {
      0.0
    }
    if !fireq_near(out[i], expected, 0.0001) {
      fail(
        "sample \{i}: got \{out[i]}, expected \{expected}",
      )
    }
  }
}

///|
test "audio_firequalizer rejects invalid inputs and options" {
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0], [0.0, 0.0]],
      sample_rate=8000,
      accuracy=1000.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0]],
      sample_rate=0,
      accuracy=1000.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0]],
      sample_rate=8000,
      delay=-0.001,
      accuracy=1000.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0]],
      sample_rate=8000,
      delay=1000000.0,
      accuracy=1000.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0]],
      sample_rate=8000,
      accuracy=0.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0]],
      sample_rate=8000,
      gain="not-an-expr",
      accuracy=1000.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_firequalizer(
      [[0.0]],
      sample_rate=8000,
      gain_entry="entry(1000,0);entry(100,1)",
      accuracy=1000.0,
    )
    is Err(_),
  )
}

///|
test "firequalizer flat gain is a delayed copy" {
  let input : Array[Double] = [0.25, -0.5, 0.75, 0.125]
  let out = @libavfilter.audio_firequalizer(
    [input],
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  assert_eq(out.length(), 1)
  fireq_assert_delayed(out[0], input, 8, 1.0, 16)
  let out0 = @libavfilter.audio_firequalizer(
    [input],
    sample_rate=8000,
    delay=0.0,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(out0[0], input, 1, 1.0, 2)
}

///|
test "firequalizer linear gain, entry interpolation and scale" {
  let input : Array[Double] = [0.25, -0.5, 0.75, 0.125]
  let linear = @libavfilter.audio_firequalizer(
    [input],
    gain="2",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(linear[0], input, 8, 2.0, 16)
  let entry = @libavfilter.audio_firequalizer(
    [input],
    gain_entry="entry(0,2);entry(4000,2)",
    gain="cubic_interpolate(f)",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(entry[0], input, 8, 2.0, 16)
  let single = @libavfilter.audio_firequalizer(
    [input],
    gain_entry="entry(500,3)",
    gain="gain_interpolate(f)",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(single[0], input, 8, 3.0, 16)
  let log_gain = 1.9952623149688795
  let db = @libavfilter.audio_firequalizer(
    [input],
    gain="6",
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(db[0], input, 8, log_gain, 16)
}

///|
test "firequalizer minimum phase has no delay" {
  let input : Array[Double] = [0.25, -0.5, 0.75, 0.125]
  let out = @libavfilter.audio_firequalizer(
    [input],
    gain="2",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    min_phase=true,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(out[0], input, 0, 2.0, 16)
}

///|
test "firequalizer multi channel gains and fft2 stereo path" {
  let input : Array[Double] = [0.25, -0.5, 0.75, 0.125]
  let multi = @libavfilter.audio_firequalizer(
    [input, input],
    gain="ch+1",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    multi=true,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  assert_eq(multi.length(), 2)
  fireq_assert_delayed(multi[0], input, 8, 1.0, 16)
  fireq_assert_delayed(multi[1], input, 8, 2.0, 16)
  let normal = @libavfilter.audio_firequalizer(
    [input, input],
    gain="2",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  let pair = @libavfilter.audio_firequalizer(
    [input, input],
    gain="2",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    fft2=true,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  assert_eq(pair.length(), 2)
  for ch in 0..<2 {
    for i in 0..<normal[ch].length() {
      if !fireq_near(pair[ch][i], normal[ch][i], 0.0001) {
        fail("fft2 channel \{ch} sample \{i} differs")
      }
    }
  }
  fireq_assert_delayed(pair[0], input, 8, 2.0, 16)
  fireq_assert_delayed(pair[1], input, 8, 2.0, 16)
}

///|
test "firequalizer channel id and layout expression variables" {
  let input : Array[Double] = [0.25, -0.5, 0.75, 0.125]
  let out = @libavfilter.audio_firequalizer(
    [input, input],
    gain="if(eq(chid,0),1,2)",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    multi=true,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(out[0], input, 8, 1.0, 16)
  fireq_assert_delayed(out[1], input, 8, 2.0, 16)
  let layout = @libavfilter.audio_firequalizer(
    [input, input],
    gain="if(eq(chlayout,3),2,1)",
    scale=@libavfilter.FQ_SCALE_LINLIN,
    multi=true,
    sample_rate=8000,
    delay=0.001,
    accuracy=1000.0,
  ).unwrap()
  fireq_assert_delayed(layout[0], input, 8, 2.0, 16)
  fireq_assert_delayed(layout[1], input, 8, 2.0, 16)
}
