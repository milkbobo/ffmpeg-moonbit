///|
/// White-box tests for the restricted MXF OP1a demux probe and error paths.
/// Successful metadata/audio extraction is exercised by the installed-package
/// tests against the FFmpeg-generated MXF fixture.

///|
test "mxf probe and metadata reject malformed input" {
  assert_eq(@format_decode.av_mxf_probe(b"not an mxf file at all"), 0)
  let header = b"\x06\x0e\x2b\x34\x02\x05\x01\x01\x0d\x01\x02\x01\x01\x01\x00\x00\x00\x00"
  assert_eq(
    @format_decode.av_mxf_probe(header),
    @format_shared.probe_score_max,
  )
  try
    mxf_metadata(header)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated MXF header to be rejected")
  }
  try
    mxf_metadata(b"junk")
  catch {
    _ => ()
  } noraise {
    _ => fail("expected non-MXF metadata input to be rejected")
  }
  try
    mxf_to_wav(b"junk")
  catch {
    _ => ()
  } noraise {
    _ => fail("expected non-MXF audio extraction input to be rejected")
  }
}
