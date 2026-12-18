///|
/// AEA / ATRAC1 sanity tests.

///|
test "atrac: AEA rejects truncated and malformed streams" {
  try aea_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected an empty AEA to be rejected")
  }
  try aea_to_wav(b"\x08\x00\x00\x00") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated AEA to be rejected")
  }
}
