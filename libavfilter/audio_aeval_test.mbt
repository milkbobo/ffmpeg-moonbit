// Unit tests for the port of libavfilter/aeval.c (the `aeval` filter).
// No reference vectors were generated this round; these check the variable
// values, val() clamping, expression padding, layout handling and errors.

///|
test "audio_aeval rejects invalid inputs and expressions" {
  let mono = [[0.0, 0.25, 0.5, 0.75]]
  assert_true(
    @libavfilter.audio_aeval([[0.0], [0.0, 0.0]], exprs="n", sample_rate=8000)
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(mono, exprs="", sample_rate=8000) is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(mono, exprs="||", sample_rate=8000) is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(mono, exprs="nosuchvar", sample_rate=8000)
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(mono, exprs="n", sample_rate=0) is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(
      mono,
      exprs="n",
      channel_layout="bogus",
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(
      mono,
      exprs="n|n|n",
      channel_layout="stereo",
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(
      [[0.0, 1.0], [0.0, 1.0]],
      exprs="val(0)|val(1)|val(0)",
      channel_layout="same",
      sample_rate=8000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_aeval(mono, exprs="1+", sample_rate=8000) is Err(_),
  )
}

///|
test "audio_aeval evaluates variables, expressions and val()" {
  let mono = [[0.0, 0.25, 0.5, 0.75]]
  let (pcm, mask) = @libavfilter.audio_aeval(
    mono,
    exprs="n",
    sample_rate=4,
  ).unwrap()
  assert_eq(pcm, [[0.0, 1.0, 2.0, 3.0]])
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_MONO)
  let (pcm, mask) = @libavfilter.audio_aeval(
    mono,
    exprs="n|val(0)",
    sample_rate=4,
  ).unwrap()
  assert_eq(pcm, [[0.0, 1.0, 2.0, 3.0], [0.0, 0.25, 0.5, 0.75]])
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  let (pcm, _) = @libavfilter.audio_aeval(
    mono,
    exprs="ch|ch+10",
    sample_rate=4,
  ).unwrap()
  assert_eq(pcm, [[0.0, 0.0, 0.0, 0.0], [11.0, 11.0, 11.0, 11.0]])
  let (pcm, _) = @libavfilter.audio_aeval(
    mono,
    exprs="t",
    sample_rate=4,
  ).unwrap()
  assert_eq(pcm, [[0.0, 0.25, 0.5, 0.75]])
  let (pcm, _) = @libavfilter.audio_aeval(
    mono,
    exprs="s",
    sample_rate=4,
  ).unwrap()
  assert_eq(pcm, [[4.0, 4.0, 4.0, 4.0]])
  let (pcm, _) = @libavfilter.audio_aeval(
    mono,
    exprs="nb_in_channels+nb_out_channels",
    sample_rate=4,
  ).unwrap()
  assert_eq(pcm, [[2.0, 2.0, 2.0, 2.0]])
}

///|
test "audio_aeval clamps val, pads expressions and updates layouts" {
  let stereo_in = [[0.0, 0.5, 1.0], [0.25, 0.75, 0.125]]
  let (pcm, mask) = @libavfilter.audio_aeval(
    stereo_in,
    exprs="val(5)|val(-1.5)",
    channel_layout="stereo",
    sample_rate=8000,
  ).unwrap()
  assert_eq(pcm, [stereo_in[1], stereo_in[1]])
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  let (pcm, _) = @libavfilter.audio_aeval(
    stereo_in,
    exprs="val(-0.5)|val(0.9)",
    channel_layout="stereo",
    sample_rate=8000,
  ).unwrap()
  assert_eq(pcm, [stereo_in[0], stereo_in[0]])
  let (pcm, mask) = @libavfilter.audio_aeval(
    stereo_in,
    exprs="val(ch)",
    channel_layout="same",
    input_mask=@libavfilter.AV_CH_LAYOUT_STEREO,
    sample_rate=8000,
  ).unwrap()
  assert_eq(pcm, stereo_in)
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  let (pcm, mask) = @libavfilter.audio_aeval(
    stereo_in,
    exprs="val(0)",
    channel_layout="same",
    input_mask=@libavfilter.AV_CH_LAYOUT_STEREO,
    sample_rate=8000,
  ).unwrap()
  assert_eq(pcm, [stereo_in[0], stereo_in[0]])
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  let (pcm, mask) = @libavfilter.audio_aeval(
    stereo_in,
    exprs="n",
    channel_layout="5.1",
    sample_rate=8000,
  ).unwrap()
  assert_eq(pcm.length(), 6)
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_5POINT1_BACK)
  for channel in 0..<6 {
    assert_eq(pcm[channel], [0.0, 1.0, 2.0])
  }
  assert_eq(stereo_in, [[0.0, 0.5, 1.0], [0.25, 0.75, 0.125]])
}
