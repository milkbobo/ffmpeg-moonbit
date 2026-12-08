///|
test "pan parses signed gains, scientific notation and channel names" {
  guard decode_audio_parse_edits("pan=stereo | FL < 2e-1*LFE-FL | FR=FR")[0]
    is Pan(pan) else {
    fail("expected pan")
  }
  assert_eq(pan.out_mask, @avfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(pan.normalize, [true, false])
  assert_true(pan.named)
  assert_eq(pan.terms, [[(3, 0.2), (0, -1.0)], [(1, 1.0)]])
  let stereo = @avfilter.AV_CH_LAYOUT_STEREO
  assert_eq(pan.apply([[0.5], [0.25]], stereo, Float).unwrap(), [[-0.5], [0.25]])
}

///|
test "pan rejects malformed assignments, duplicates and mixed inputs" {
  for
    spec in [
      "pan=", "pan=stereo|FC=FL", "pan=stereo|FL=FR|FL=FL", "pan=mono|FC=FL+c0",
      "pan=mono|FC=FL+FL", "pan=mono|FC=0.5*", "pan=mono|FC",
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
