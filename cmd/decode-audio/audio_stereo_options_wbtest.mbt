///|
test "stereo filters negotiate stereo and retain their parameters" {
  guard decode_audio_parse_edits("extrastereo=-1:off,stereowiden=10:0.5:0.25:1")[:]
    is [
      Remap(a),
      ExtraStereo(m, clip~),
      Remap(b),
      StereoWiden(delay~, feedback~, crossfeed~, drymix~),
    ] else {
    fail("expected two stereo filters")
  }
  assert_eq(a, @avfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(b, a)
  assert_eq(m, -1.0)
  assert_false(clip)
  assert_eq(delay, 10.0)
  assert_eq(feedback, 0.5)
  assert_eq(crossfeed, 0.25)
  assert_eq(drymix, 1.0)
}

///|
test "stereo filters reject invalid gains and option names" {
  for
    spec in [
      "extrastereo=m=11", "extrastereo=c=2", "stereowiden=delay=0", "stereowiden=feedback=1",
      "stereowiden=width=3",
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
