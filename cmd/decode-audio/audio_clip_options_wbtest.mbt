///|
test "dcshift and asoftclip parse full options in order" {
  guard decode_audio_parse_edits(
      "dcshift=-0.125:0.05,asoftclip=type=quintic:threshold=0.7:output=0.9:param=2:oversample=4",
    )[:]
    is [
      DcShift(shift~, limiter_gain~),
      SoftClip(curve, threshold~, output~, param~, oversample~),
    ] else {
    fail("expected both clip filters")
  }
  assert_eq(shift, -0.125)
  assert_eq(limiter_gain, 0.05)
  assert_true(curve is Quintic)
  assert_eq(threshold, 0.7)
  assert_eq(output, 0.9)
  assert_eq(param, 2.0)
  assert_eq(oversample, 4)
}

///|
test "dcshift and asoftclip reject invalid options" {
  for
    spec in [
      "dcshift=shift=2", "dcshift=limitergain=-0.1", "asoftclip=type=bad", "asoftclip=threshold=0",
      "asoftclip=oversample=65",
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
