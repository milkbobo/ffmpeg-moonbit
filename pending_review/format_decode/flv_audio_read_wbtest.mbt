///|
/// FLV audio tag reads moved to the pending-review direction on 2026-12-09.

///|
test "flv nellymoser: fixed rates and block durations" {
  // Sound format 4 is 16 kHz, format 5 is 8 kHz, one 256-sample block per
  // 64-byte block.
  assert_eq(flv_nellymoser_parameters(4, 0, 128).unwrap(), (16000, 512))
  assert_eq(flv_nellymoser_parameters(5, 0, 64).unwrap(), (8000, 256))
  // Format 6 takes the rate from the two flag bits: 5512/11025/22050/44100.
  assert_eq(flv_nellymoser_parameters(6, 0, 64).unwrap(), (5512, 256))
  assert_eq(flv_nellymoser_parameters(6, 1 << 2, 64).unwrap(), (11025, 256))
  assert_eq(flv_nellymoser_parameters(6, 2 << 2, 64).unwrap(), (22050, 256))
  assert_eq(flv_nellymoser_parameters(6, 3 << 2, 64).unwrap(), (44100, 256))
}

///|
test "flv nellymoser: a partial block is a truncated tag" {
  match flv_nellymoser_parameters(4, 0, 63) {
    Ok(_) => fail("expected an incomplete block error")
    Err(e) => assert_true(e.contains("Nellymoser"))
  }
  match flv_nellymoser_parameters(4, 0, 0) {
    Ok(_) => fail("expected an incomplete block error")
    Err(e) => assert_true(e.contains("Nellymoser"))
  }
}

///|
test "flv dolby: a tag that is not an AC-3 frame is rejected" {
  match flv_dolby_parameters("ac3", b"\x00\x00\x00\x00") {
    Ok(_) => fail("expected a Dolby header error")
    Err(_) => ()
  }
  match flv_dolby_parameters("eac3", b"") {
    Ok(_) => fail("expected a Dolby header error")
    Err(_) => ()
  }
}
