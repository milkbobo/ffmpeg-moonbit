///|
/// The layout rules of the amerge and join filters, mirroring
/// libavfilter/af_amerge.c and af_join.c of FFmpeg n9.0.3.

///|
test "amerge sorts the channels by their id" {
  // The legacy mode keeps the order of the channel ids, so the mono
  // channel lands after the stereo pair whichever way round it goes.
  let (merged, mask) = @libavfilter.audio_merge(
    [[[0.25, -0.25], [0.5, -0.5]], [[0.75, -0.75]]],
    masks=[@libavfilter.AV_CH_LAYOUT_STEREO, @libavfilter.AV_CH_LAYOUT_MONO],
  ).unwrap()
  assert_eq(mask, 0x7U)
  assert_eq(merged, [[0.25, -0.25], [0.5, -0.5], [0.75, -0.75]])
  let (merged, mask) = @libavfilter.audio_merge(
    [[[0.75, -0.75]], [[0.25, -0.25], [0.5, -0.5]]],
    masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_STEREO],
  ).unwrap()
  assert_eq(mask, 0x7U)
  assert_eq(merged, [[0.25, -0.25], [0.5, -0.5], [0.75, -0.75]])
}

///|
test "amerge falls back to the default layout when the channels overlap" {
  // Two mono channels both hold the front center, so the output takes
  // the default layout of two channels and keeps the input order.
  let (merged, mask) = @libavfilter.audio_merge(
    [[[0.75, -0.75]], [[0.25, -0.25]]],
    masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
  ).unwrap()
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(merged, [[0.75, -0.75], [0.25, -0.25]])
}

///|
test "amerge resets the layout" {
  let (merged, mask) = @libavfilter.audio_merge(
    [[[0.75, -0.75]], [[0.25, -0.25], [0.5, -0.5]]],
    masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_STEREO],
    layout=@libavfilter.AudioMergeLayout::Reset,
  ).unwrap()
  assert_eq(mask, 0U)
  assert_eq(merged, [[0.75, -0.75], [0.25, -0.25], [0.5, -0.5]])
}

///|
test "amerge keeps the normal layout only when the channel ids rise" {
  // Rising ids describe a native layout.
  let (merged, mask) = @libavfilter.audio_merge(
    [[[0.25, -0.25], [0.5, -0.5]], [[0.75, -0.75]]],
    masks=[@libavfilter.AV_CH_LAYOUT_STEREO, @libavfilter.AV_CH_LAYOUT_MONO],
    layout=@libavfilter.AudioMergeLayout::Normal,
  ).unwrap()
  assert_eq(mask, 0x7U)
  assert_eq(merged, [[0.25, -0.25], [0.5, -0.5], [0.75, -0.75]])
  // Falling ids leave the layout custom, and without a mask.
  let (merged, mask) = @libavfilter.audio_merge(
    [[[0.75, -0.75]], [[0.25, -0.25], [0.5, -0.5]]],
    masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_STEREO],
    layout=@libavfilter.AudioMergeLayout::Normal,
  ).unwrap()
  assert_eq(mask, 0U)
  assert_eq(merged, [[0.75, -0.75], [0.25, -0.25], [0.5, -0.5]])
}

///|
test "amerge stops at the shortest input" {
  let (merged, _) = @libavfilter.audio_merge(
    [[[0.25, -0.25, 0.125], [0.5, -0.5, 0.0]], [[0.75, 0.875]]],
    masks=[@libavfilter.AV_CH_LAYOUT_STEREO, @libavfilter.AV_CH_LAYOUT_MONO],
  ).unwrap()
  assert_eq(merged, [[0.25, -0.25], [0.5, -0.5], [0.75, 0.875]])
}

///|
test "amerge leaves the mask unspecified when it cannot hold every output" {
  let (merged, mask) = @libavfilter.audio_merge(
    [Array::make(32, [0.25]), [[0.5]]],
    masks=[0U, @libavfilter.AV_CH_LAYOUT_MONO],
  ).unwrap()
  assert_eq(merged.length(), 33)
  assert_eq(merged[32], [0.5])
  assert_eq(mask, 0U)
}

///|
test "amerge rejects broken inputs" {
  assert_true(
    @libavfilter.audio_merge(
      [],
      masks=[],
    ) is Err(_),
  )
  assert_true(
    @libavfilter.audio_merge(
      [[[0.25]]],
      masks=[],
    ) is Err(_),
  )
  assert_true(
    @libavfilter.audio_merge(
      [[]],
      masks=[@libavfilter.AV_CH_LAYOUT_MONO],
    ) is Err(_),
  )
  // The planes of one input must have the same length.
  assert_true(
    @libavfilter.audio_merge(
      [[[0.25, 0.5], [0.75]]],
      masks=[@libavfilter.AV_CH_LAYOUT_STEREO],
    ) is Err(_),
  )
}

///|
test "join maps the channels and fills the rest" {
  // Without a map the output takes the channel of the same name.
  let (joined, mask) = @libavfilter.audio_join(
    [[[0.25, -0.25], [0.5, -0.5]], [[0.75, -0.75]]],
    masks=[@libavfilter.AV_CH_LAYOUT_STEREO, @libavfilter.AV_CH_LAYOUT_MONO],
  ).unwrap()
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(joined, [[0.25, -0.25], [0.5, -0.5]])
  // A map names the input stream, the input channel and the output
  // channel.
  let (joined, mask) = @libavfilter.audio_join(
    [[[0.25, -0.25]], [[0.5, -0.5]]],
    masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
    map=[
      { input: 1, channel: "0", output: "FL" },
      { input: 0, channel: "0", output: "FR" },
    ],
  ).unwrap()
  assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(joined, [[0.5, -0.5], [0.25, -0.25]])
}

///|
test "join takes the first unused channel for an output without a match" {
  // The output wants a front center, which no input holds, so the first
  // unused channel takes its place.
  let (joined, _) = @libavfilter.audio_join(
    [[[0.25, -0.25]], [[0.5, -0.5]]],
    masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
    out_mask=0x4U,
  ).unwrap()
  assert_eq(joined, [[0.25, -0.25]])
}

///|
test "join rejects broken maps" {
  // The output channel is not part of the layout.
  assert_true(
    @libavfilter.audio_join(
      [[[0.25]], [[0.5]]],
      masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
      map=[{ input: 0, channel: "0", output: "FL" }],
      out_mask=@libavfilter.AV_CH_LAYOUT_MONO,
    ) is Err(_),
  )
  // Two maps for one output channel.
  assert_true(
    @libavfilter.audio_join(
      [[[0.25]], [[0.5]]],
      masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
      map=[
        { input: 0, channel: "0", output: "FL" },
        { input: 1, channel: "0", output: "FL" },
      ],
    ) is Err(_),
  )
  // The input stream does not exist.
  assert_true(
    @libavfilter.audio_join(
      [[[0.25]], [[0.5]]],
      masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
      map=[{ input: 7, channel: "0", output: "FL" }],
    ) is Err(_),
  )
  // The input channel is not part of the input layout.
  assert_true(
    @libavfilter.audio_join(
      [[[0.25]], [[0.5]]],
      masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
      map=[{ input: 0, channel: "5", output: "FL" }],
    ) is Err(_),
  )
  // No input channel is left for the third output channel.
  assert_true(
    @libavfilter.audio_join(
      [[[0.25, -0.25], [0.5, -0.5]]],
      masks=[@libavfilter.AV_CH_LAYOUT_STEREO],
      out_mask=0x7U,
    ) is Err(_),
  )
}

///|
test "join reserves named matches before choosing fallback channels" {
  let (joined, _) = @libavfilter.audio_join(
    [[[0.25]], [[0.75]]],
    masks=[0x2U, 0x4U],
  ).unwrap()
  assert_eq(joined, [[0.75], [0.25]])
}

///|
test "join rejects absent planes and overflowing channel indices" {
  for channel in ["FR", "4294967296"] {
    assert_true(
      @libavfilter.audio_join(
        [[[0.25]]],
        masks=[0x3U],
        out_mask=0x4U,
        map=[{ input: 0, channel, output: "FC" }],
      ) is Err(_),
    )
  }
  assert_true(@libavfilter.audio_join([[[0.0]]], masks=[0U], out_mask=0x80000000U) is Err(_))
}
