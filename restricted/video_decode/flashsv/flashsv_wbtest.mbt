///|
fn fsv_is_err(r : Result[FlashSVFrame, String]) -> Bool {
  match r {
    Ok(_) => false
    Err(_) => true
  }
}

///|
/// Error-path tests for the Flash Screen Video decoder.
test "flashsv rejects invalid version and short packets" {
  let bad_ver = FlashSVDecoder::new(ver=3)
  assert_true(fsv_is_err(bad_ver.decode(b"\x30\x30\x30\x20")))
  let dec = FlashSVDecoder::new(ver=1)
  assert_true(fsv_is_err(dec.decode(b"\x30\x30")))
  assert_true(fsv_is_err(dec.decode(b"\x30\x30\x30\x20")))
}

///|
test "flashsv v2 rejects iframe and custom palette flags" {
  let dec = FlashSVDecoder::new(ver=2)
  assert_true(fsv_is_err(dec.decode(b"\x30\x30\x30\x20\x02")))
  assert_true(fsv_is_err(dec.decode(b"\x30\x30\x30\x20\x01")))
  assert_true(fsv_is_err(dec.decode(b"\x30\x30\x30\x20\x00\x00\x01\x18")))
}

///|
test "flashsv v2 rejects diff without keyframe" {
  let dec = FlashSVDecoder::new(ver=2)
  assert_true(
    fsv_is_err(dec.decode(b"\x30\x30\x30\x20\x00\x00\x03\x04\x00\x02")),
  )
}

///|
test "flashsv rejects conflicting frame dimensions" {
  let dec = FlashSVDecoder::new(ver=1)
  // A 48x32 zero-block frame first initializes the decoder dimensions.
  assert_false(fsv_is_err(dec.decode(b"\x30\x30\x30\x20\x00\x00")))
  // 64x32 differs from the initialized width.
  assert_true(fsv_is_err(dec.decode(b"\x30\x40\x30\x20\x00\x00")))
}