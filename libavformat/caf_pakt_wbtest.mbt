///|
/// 9.0.3: valid_frames + priming + remainder must stay within Int64.
/// The fixtures are minimal AAC CAFs whose pakt carries valid_frames =
/// Int64::max_value; with priming = remainder = 1 the sum overflows and the
/// file must be rejected, with both fields zero it stays in range.
test "CAF: pakt frame counts that overflow Int64 are rejected" {
  let bad = @libavutil.av_base64_decode(
    b"Y2FmZgABAABkZXNjAAAAAAAAACBA5YiAAAAAAGFhYyAAAAAAAAAAAAAAAAAAAAACAAAAEGt1a2kAAAAAAAAAHAAAAAADFgAAAAQRQBUAAAAAAAAAAAAAAAUCEhBwYWt0AAAAAAAAABsAAAAAAAAAAX//////////AAAAAQAAAAECiABkYXRh//////////8AAAAAAAA=",
    4096,
  ).unwrap()
  assert_true(av_caf_open(bad) is Err(_))
  let good = @libavutil.av_base64_decode(
    b"Y2FmZgABAABkZXNjAAAAAAAAACBA5YiAAAAAAGFhYyAAAAAAAAAAAAAAAAAAAAACAAAAEGt1a2kAAAAAAAAAHAAAAAADFgAAAAQRQBUAAAAAAAAAAAAAAAUCEhBwYWt0AAAAAAAAABsAAAAAAAAAAX//////////AAAAAAAAAAACiABkYXRh//////////8AAAAAAAA=",
    4096,
  ).unwrap()
  assert_true(av_caf_open(good) is Ok(_))
}
