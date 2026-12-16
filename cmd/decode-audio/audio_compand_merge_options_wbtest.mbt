///|
/// The option parsing of the compand, amerge and join filters, mirroring
/// libavfilter/af_compand.c, af_amerge.c and af_join.c of FFmpeg n9.0.3.

///|
test "compand parses its options" {
  match decode_audio_parse_edits("compand")[:] {
    [Compand(attacks, decays, points, soft_knee~, gain~, volume~, delay~)] => {
      assert_eq(attacks, [0.0])
      assert_eq(decays, [0.8])
      assert_eq(points, [(-70.0, -70.0), (-60.0, -20.0), (1.0, 0.0)])
      assert_eq([soft_knee, gain, volume, delay], [0.01, 0.0, 0.0, 0.0])
    }
    _ => fail("expected a compand")
  }
  match decode_audio_parse_edits(
    "compand=attacks=0.05:decays=0.2:points=-80/-80|-15.1/-15.1|0/-3.3:soft-knee=6:gain=-3.1:volume=-30:delay=0.005",
  )[:] {
    [Compand(attacks, decays, points, soft_knee~, gain~, volume~, delay~)] => {
      assert_eq(attacks, [0.05])
      assert_eq(decays, [0.2])
      assert_eq(points, [(-80.0, -80.0), (-15.1, -15.1), (0.0, -3.3)])
      assert_eq([soft_knee, gain, volume, delay], [6.0, -3.1, -30.0, 0.005])
    }
    _ => fail("expected a compand")
  }
  // One attack and one decay per channel.
  match decode_audio_parse_edits("compand=attacks=0.1|0.2:decays=0.3|0.4")[:] {
    [Compand(attacks, decays, points, ..)] => {
      assert_eq(attacks, [0.1, 0.2])
      assert_eq(decays, [0.3, 0.4])
      assert_eq(points.length(), 3)
    }
    _ => fail("expected a compand")
  }
  // FFmpeg's tokenizer also accepts spaces between the points.
  match decode_audio_parse_edits("compand=points=-70/-70 -60/-20 1/0")[:] {
    [Compand(_, _, points, ..)] => {
      assert_eq(points, [(-70.0, -70.0), (-60.0, -20.0), (1.0, 0.0)])
    }
    _ => fail("expected a compand")
  }
  // The outer points may be infinite.
  match decode_audio_parse_edits("compand=points=-inf/-inf|-70/-60|-10/-10|0/0:soft-knee=2")[:] {
    [Compand(_, _, points, soft_knee~, ..)] => {
      assert_eq(points.length(), 4)
      assert_true(points[0].0 < -1.0e300)
      assert_eq(points[1], (-70.0, -60.0))
      assert_eq(points[2], (-10.0, -10.0))
      assert_eq(points[3], (0.0, 0.0))
      assert_eq(soft_knee, 2.0)
    }
    _ => fail("expected a compand")
  }
}

///|
test "amerge and join parse their options" {
  match decode_audio_parse_edits("amerge")[:] {
    [Merge(inputs, mode)] => {
      assert_eq(inputs, 2)
      assert_true(mode is @avfilter.AudioMergeLayout::Legacy)
    }
    _ => fail("expected an amerge")
  }
  match decode_audio_parse_edits("amerge=inputs=3:layout_mode=normal")[:] {
    [Merge(inputs, mode)] => {
      assert_eq(inputs, 3)
      assert_true(mode is @avfilter.AudioMergeLayout::Normal)
    }
    _ => fail("expected an amerge")
  }
  // The layout modes also take the numbers FFmpeg uses.
  match decode_audio_parse_edits("amerge=layout_mode=1")[:] {
    [Merge(_, mode)] => assert_true(mode is @avfilter.AudioMergeLayout::Reset)
    _ => fail("expected an amerge")
  }
  match decode_audio_parse_edits("amerge=layout_mode=0")[:] {
    [Merge(_, mode)] => assert_true(mode is @avfilter.AudioMergeLayout::Legacy)
    _ => fail("expected an amerge")
  }
  match decode_audio_parse_edits("join")[:] {
    [Join(inputs, mask, map)] => {
      assert_eq(inputs, 2)
      assert_eq(mask, @avfilter.AV_CH_LAYOUT_STEREO)
      assert_eq(map.length(), 0)
    }
    _ => fail("expected a join")
  }
  // FFmpeg's bare `5.1` is the back layout; the side one is `5.1(side)`.
  match decode_audio_parse_edits("join=inputs=3:channel_layout=5.1")[:] {
    [Join(inputs, mask, map)] => {
      assert_eq(inputs, 3)
      assert_eq(mask, @avfilter.AV_CH_LAYOUT_5POINT1_BACK)
      assert_eq(map.length(), 0)
    }
    _ => fail("expected a join")
  }
  match decode_audio_parse_edits("join=channel_layout=5.1(side)")[:] {
    [Join(_, mask, _)] => assert_eq(mask, @avfilter.AV_CH_LAYOUT_5POINT1)
    _ => fail("expected a join")
  }
  // A layout may also be spelled out channel by channel.
  match decode_audio_parse_edits("join=channel_layout=FL+FR+FC")[:] {
    [Join(_, mask, _)] => assert_eq(mask, 0x7U)
    _ => fail("expected a join")
  }
  // The maps name the input stream, the input channel and the output
  // channel.
  match decode_audio_parse_edits("join=map=1.0-FL|0.0-FR")[:] {
    [Join(_, _, map)] => {
      assert_eq(map.length(), 2)
      assert_eq(map[0].input, 1)
      assert_eq(map[0].channel, "0")
      assert_eq(map[0].output, "FL")
      assert_eq(map[1].input, 0)
      assert_eq(map[1].channel, "0")
      assert_eq(map[1].output, "FR")
    }
    _ => fail("expected a join")
  }
  match decode_audio_parse_edits("join=map=1.BR-FL|1.BL-FR")[:] {
    [Join(_, _, map)] => {
      assert_eq(map.length(), 2)
      assert_eq(map[0].channel, "BR")
      assert_eq(map[0].output, "FL")
      assert_eq(map[1].channel, "BL")
      assert_eq(map[1].output, "FR")
    }
    _ => fail("expected a join")
  }
  // A repeated option keeps the last value, as FFmpeg's string option does.
  match decode_audio_parse_edits("join=map=0.0-FL:map=1.0-FR")[:] {
    [Join(_, _, map)] => {
      assert_eq(map.length(), 1)
      assert_eq(map[0].input, 1)
      assert_eq(map[0].output, "FR")
    }
    _ => fail("expected a join")
  }
}

///|
test "compand, amerge and join reject invalid parameters" {
  for
    spec in [
      "compand=points=0",
      "compand=points=1/2/3",
      "compand=soft-knee=0",
      "compand=soft-knee=901",
      "compand=gain=901",
      "compand=volume=1",
      "compand=volume=-901",
      "compand=delay=21",
      "compand=delay=-1",
      "compand=soft-knee=abc",
      "compand=unknown=1",
      "amerge=layout_mode=bogus",
      "amerge=inputs=0",
      "amerge=inputs=65",
      "amerge=inputs=abc",
      "amerge=unknown=1",
      "join=channel_layout=bogus",
      "join=channel_layout=XX+FR",
      "join=map=1.0",
      "join=map=x.0-FL",
      "join=unknown=1",
      "join=layout_mode=reset",
      "amerge=map=0.0-FL",
      "join=map=4294967296.0-FL",
      "channelmap",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=spec)
  }
}

///|
test "channelmap parses in a filter chain" {
  match decode_audio_parse_edits("channelmap=1|0:stereo,volume=0.5")[:] {
    [ChannelMap(map, mask), Volume(_, _)] => {
      assert_eq(map, "1|0")
      assert_eq(mask, @avfilter.AV_CH_LAYOUT_STEREO)
    }
    _ => fail("expected channelmap and volume")
  }
  match decode_audio_parse_edits("channelmap=channel_layout=FC")[:] {
    [ChannelMap("", mask)] => assert_eq(mask, @avfilter.AV_CH_LAYOUT_MONO)
    _ => fail("expected front-center layout")
  }
}

///|
test "join and amerge use their own option order" {
  match decode_audio_parse_edits("join=2:stereo:0.0-FL|1.0-FR")[:] {
    [Join(2, 3U, map)] => assert_eq(map.length(), 2)
    _ => fail("expected positional join options")
  }
}
