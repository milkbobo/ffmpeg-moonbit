///|
test "delay-line filters parse defaults and explicit parameters" {
  match decode_audio_parse_edits("chorus=0.7:0.9:50|60:0.4|0.3:0.25|0.4:2|3")[:] {
    [Chorus(taps, in_gain~, out_gain~)] => {
      assert_eq([in_gain, out_gain], [0.7, 0.9])
      assert_eq(taps.length(), 2)
      assert_eq([taps[0].delay, taps[0].decay, taps[0].speed, taps[0].depth], [
        50.0, 0.4, 0.25, 2.0,
      ])
      assert_eq([taps[1].delay, taps[1].decay, taps[1].speed, taps[1].depth], [
        60.0, 0.3, 0.4, 3.0,
      ])
    }
    _ => fail("expected a chorus")
  }
  match decode_audio_parse_edits(
    "flanger=shape=t:interp=quadratic:delay=5:depth=5:regen=-50:speed=2:phase=50",
  )[:] {
    [Flanger(delay~, depth~, regen~, width~, speed~, shape~, channel_phase=phase, interpolation=interp)] => {
      assert_eq([delay, depth, regen, width, speed, phase], [
        5.0, 5.0, -50.0, 71.0, 2.0, 50.0,
      ])
      assert_true(shape is @avfilter.AudioWaveShape::Triangular)
      assert_true(interp is @avfilter.AudioDelayInterp::Quadratic)
    }
    _ => fail("expected a flanger")
  }
  match decode_audio_parse_edits("flanger")[:] {
    [Flanger(delay~, depth~, regen~, width~, speed~, channel_phase=phase, interpolation=interp, ..)] => {
      assert_eq([delay, depth, regen, width, speed, phase], [
        0.0, 2.0, 0.0, 71.0, 0.5, 25.0,
      ])
      assert_true(interp is @avfilter.AudioDelayInterp::Linear)
    }
    _ => fail("expected a flanger")
  }
  match decode_audio_parse_edits("aphaser=type=s:in_gain=0.9:delay=0.1:decay=0.9:speed=1.5")[:] {
    [Phaser(in_gain~, out_gain~, delay~, decay~, speed~, shape~)] => {
      assert_eq([in_gain, out_gain, delay, decay, speed], [
        0.9, 0.74, 0.1, 0.9, 1.5,
      ])
      assert_true(shape is @avfilter.AudioWaveShape::Sinusoidal)
    }
    _ => fail("expected an aphaser")
  }
  // The stereo filters are preceded by a conversion to the stereo layout.
  match decode_audio_parse_edits(
    "haas=middle_source=side:middle_phase=1:level_in=0.8:side_gain=0.6:left_delay=0:left_gain=2:left_phase=1:right_balance=-0.5",
  )[:] {
    [Remap(mask), Haas(source, left, right, level_in~, level_out~, side_gain~, middle_phase~)] => {
      assert_eq(mask, @avfilter.AV_CH_LAYOUT_STEREO)
      assert_true(source is @avfilter.AudioHaasSource::Side)
      assert_eq([left.delay, left.balance, left.gain], [0.0, -1.0, 2.0])
      assert_true(left.inverted)
      assert_eq([right.delay, right.balance, right.gain], [2.12, -0.5, 1.0])
      assert_true(right.inverted)
      assert_eq([level_in, level_out, side_gain], [0.8, 1.0, 0.6])
      assert_true(middle_phase)
    }
    _ => fail("expected a conversion and a haas")
  }
}

///|
test "delay-line filters reject invalid parameters" {
  for
    spec in [
      "chorus",
      "chorus=delays=50:decays=0.5:speeds=1",
      "chorus=delays=50|60:decays=0.5:speeds=1:depths=2",
      "chorus=delays=50:decays=0.5:speeds=0:depths=2",
      "chorus=in_gain=1.5:delays=50:decays=0.5:speeds=1:depths=2",
      "chorus=delay=50:decays=0.5:speeds=1:depths=2",
      "flanger=delay=31",
      "flanger=interp=cubic",
      "flanger=shape=square",
      "flanger=speed=0",
      "aphaser=decay=1",
      "aphaser=type=tri",
      "haas=left_delay=41",
      "haas=middle_source=center",
      "haas=middle_phase=2",
      "haas=level_in=0",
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
