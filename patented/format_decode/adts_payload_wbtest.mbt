///|
test "ADTS remux strips the CRC and rejects a truncated protected frame" {
  let protected = b"\xff\xf0\x50\x80\x01\x5f\xfc\x12\x34\xab"
  assert_eq(aac_strip_adts(protected), b"\xab")
  assert_eq(remux_ts_aac_units(protected).unwrap(), [b"\xab"])
  let truncated = protected[:8].to_owned()
  assert_eq(aac_strip_adts(truncated), truncated)
  assert_true(remux_ts_aac_units(truncated) is Err(_))
}
