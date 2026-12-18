///|
/// xWMA decoding sanity tests.

///|
test "xwma: rejects truncated and unsupported containers" {
  try xwma_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected an empty xWMA to be rejected")
  }
  try xwma_to_wav(b"RIFF\x00\x00\x00\x00XWMA") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated xWMA to be rejected")
  }
}
