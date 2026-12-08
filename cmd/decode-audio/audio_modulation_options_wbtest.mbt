///|
test "modulation parses defaults and explicit parameters" {
  match decode_audio_parse_edits("tremolo,vibrato=7.5:d=0.25")[:] {
    [Tremolo(f, d), Vibrato(g, e)] =>
      assert_eq([f, d, g, e], [5.0, 0.5, 7.5, 0.25])
    _ => fail("expected tremolo and vibrato")
  }
}

///|
test "modulation rejects invalid parameters" {
  for
    spec in ["tremolo=f=0", "vibrato=d=1.5", "vibrato=1:0:2", "tremolo=depth=1"] {
    let invalid = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=spec)
  }
}
