///|
/// Tests for the Ut Video decoder package. Fixtures are real AVI payloads
/// produced by FFmpeg's utvideo encoder (testsrc 32x24, 3 frames); expected
/// MD5s come from decoding the same AVI with FFmpeg rawvideo output.

///|
fn ut_test_md5(data : Bytes) -> String {
  let ctx = @shared.av_md5_alloc()
  @shared.av_md5_init(ctx)
  @shared.av_md5_update(ctx, data, data.length())
  let digest = FixedArray::make(16, b'\x00')
  @shared.av_md5_final(ctx, digest)
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for i in 0..<16 {
    let b = digest[i].to_int() & 0xFF
    match hex.get_char((b >> 4) & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
    match hex.get_char(b & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
  }
  sb.to_string()
}

///|
fn ut_test_le16(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn ut_test_le32(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
/// Split a fixture bundle into (extradata, frame payloads).
fn ut_test_bundle(bundle : Bytes) -> (Bytes, Array[Bytes]) {
  let b64 = String::from_array(bundle.to_array().map(b => b.to_char()))
  let data : Bytes = @base64.decode(b64) catch { _ => Bytes::make(0, b'\x00') }
  let elen = ut_test_le16(data, 0)
  let extra = data[2:2 + elen].to_owned()
  let p0 = 2 + elen
  let nf = ut_test_le16(data, p0)
  let frames : Array[Bytes] = []
  let mut p = p0 + 2
  for _i in 0..<nf {
    let len = ut_test_le32(data, p)
    p += 4
    frames.push(data[p:p + len].to_owned())
    p += len
  }
  (extra, frames)
}

///|
fn ut_test_check_fixture(
  bundle : Bytes,
  tag : String,
  expected_pix_fmt : String,
  expect_chroma : Bool,
  expected_log2_w : Int32,
  expected_log2_h : Int32,
  expected_hashes : Array[String],
) -> Unit raise {
  let (extra, frames) = ut_test_bundle(bundle)
  // 1) FourCC-driven setup (AVI path).
  let dec = UtVideoDecoder::new(32, 24, codec_tag=tag, extradata=extra)
  assert_eq(dec.error_count(), 0)
  assert_eq(dec.pix_fmt(), expected_pix_fmt)
  assert_eq(frames.length(), expected_hashes.length())
  for i in 0..<frames.length() {
    let out = dec.decode(frames[i])
    assert_eq(out.length(), 1)
    let f = out[0]
    assert_eq(f.width, 32)
    assert_eq(f.height, 24)
    assert_eq(f.pix_fmt, expected_pix_fmt)
    assert_eq(f.bit_depth, 8)
    assert_eq(f.log2_chroma_w, expected_log2_w)
    assert_eq(f.log2_chroma_h, expected_log2_h)
    assert_eq(f.has_chroma, expect_chroma)
    assert_eq(ut_test_md5(f.data), expected_hashes[i])
  }
  assert_eq(dec.error_count(), 0)
  // 2) Extradata-driven setup (no FourCC, as used by containerless callers).
  let dec2 = UtVideoDecoder::new(32, 24, extradata=extra)
  assert_eq(dec2.error_count(), 0)
  let out = dec2.decode(frames[0])
  assert_eq(out.length(), 1)
  assert_eq(ut_test_md5(out[0].data), expected_hashes[0])
  assert_eq(dec2.error_count(), 0)
}

///|
test "utvideo fixture ULY0 left" {
  ut_test_check_fixture(uly0_left_b64, "ULY0", "yuv420p", true, 1, 1, [
    "2ae23f68e364c5d096210d78aa51889e", "6d0f5980543f8af632498adbfc872451", "5f86ab6bf8cd35a0ca0cc7ca77ec87a0",
  ])
}

///|
test "utvideo fixture ULY0 median" {
  ut_test_check_fixture(uly0_median_b64, "ULY0", "yuv420p", true, 1, 1, [
    "2ae23f68e364c5d096210d78aa51889e", "6d0f5980543f8af632498adbfc872451", "5f86ab6bf8cd35a0ca0cc7ca77ec87a0",
  ])
}

///|
test "utvideo fixture ULY2 median" {
  ut_test_check_fixture(uly2_median_b64, "ULY2", "yuv422p", true, 1, 0, [
    "f72aaaf837370e3ef4f0730406da405d", "f2676846e842a21e76797c37a1d1af02", "2a1b18ea8b97b6976798c44a32e6433a",
  ])
}

///|
test "utvideo fixture ULRG median" {
  ut_test_check_fixture(ulrg_median_b64, "ULRG", "gbrp", false, 0, 0, [
    "eef32c299ff651ed0ef7251ac58c3972", "b8b2514b5d967168f842680ca67b3253", "0ca5a3c42f3e8b39ffe13a17cd8b812f",
  ])
}

///|
test "utvideo fixture ULRA none" {
  ut_test_check_fixture(ulra_none_b64, "ULRA", "gbrap", false, 0, 0, [
    "69ee801e410a63db929e4567519976b8", "64e84aa033b24f8e2d453713d94da1f5", "bf3e6efbbb4ac9adb6d48585be7c1c74",
  ])
}

///|
test "utvideo invalid setup is rejected without raising" {
  // Missing extradata with a known FourCC.
  let no_extra = UtVideoDecoder::new(32, 24, codec_tag="ULY0")
  assert_eq(no_extra.error_count(), 1)
  assert_eq(no_extra.decode(Bytes::make(64, b'\x00')).length(), 0)
  // Odd width for a 4:2:2 format.
  let (extra, _frames) = ut_test_bundle(uly2_median_b64)
  let odd = UtVideoDecoder::new(31, 24, codec_tag="ULY2", extradata=extra)
  assert_eq(odd.error_count(), 1)
  // Unknown FourCC.
  let bad_tag = UtVideoDecoder::new(32, 24, codec_tag="XXXX", extradata=extra)
  assert_eq(bad_tag.error_count(), 1)
  // Classic tags require at least 16 bytes of extradata.
  let short = UtVideoDecoder::new(
    32,
    24,
    codec_tag="ULY2",
    extradata=extra[:8].to_owned(),
  )
  assert_eq(short.error_count(), 1)
  // No tag and no extradata.
  let empty = UtVideoDecoder::new(32, 24)
  assert_eq(empty.error_count(), 1)
  assert_eq(empty.pix_fmt(), "")
}

///|
test "utvideo malformed packet increments error_count" {
  let (extra, frames) = ut_test_bundle(uly0_left_b64)
  let dec = UtVideoDecoder::new(32, 24, codec_tag="ULY0", extradata=extra)
  // Truncated first frame: plane offsets point past the end.
  let truncated = frames[0][:100].to_owned()
  let out = dec.decode(truncated)
  assert_eq(out.length(), 0)
  assert_eq(dec.error_count(), 1)
  // Zero-length packet.
  let out2 = dec.decode(Bytes::make(0, b'\x00'))
  assert_eq(out2.length(), 0)
  assert_eq(dec.error_count(), 2)
  // A valid frame still decodes after errors and resets nothing else.
  let ok = dec.decode(frames[0])
  assert_eq(ok.length(), 1)
  assert_eq(ut_test_md5(ok[0].data), "2ae23f68e364c5d096210d78aa51889e")
}
