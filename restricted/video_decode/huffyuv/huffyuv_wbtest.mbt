///|
/// Synthetic coverage for malformed inputs and decoder configuration checks.
/// Valid classic version 0/1 streams and modern version 2/3 streams are
/// covered by the fixture tests in `huffyuv_samples_wbtest.mbt`.

///|
test "invalid configuration is rejected" {
  // No extradata and unsupported classic bitstream bpp (8).
  let bad_bpp = HuffyuvDecoder::new(32, 24, bits_per_coded_sample=8)
  assert_eq(bad_bpp.error_count(), 1)
  assert_false(bad_bpp.init_ok)
  assert_eq(bad_bpp.decode(Bytes::make(100, b'\x00')).length(), 0)
  assert_eq(bad_bpp.error_count(), 2)

  let (extra, _frames) = hy_test_bundle(hy_fix_yuv422_left)
  // Odd width is illegal for 4:2:2.
  let odd = HuffyuvDecoder::new(
    31,
    24,
    bits_per_coded_sample=16,
    extradata=extra,
  )
  assert_eq(odd.error_count(), 1)
  assert_false(odd.init_ok)
  assert_eq(odd.decode(Bytes::make(100, b'\x00')).length(), 0)

  // Version 3 header without the required Huffman tables.
  let missing_tables = HuffyuvDecoder::new(
    32,
    24,
    bits_per_coded_sample=24,
    extradata=b"\x00\x0c\x20\x01",
  )
  assert_eq(missing_tables.error_count(), 1)
  assert_false(missing_tables.init_ok)

  // Median predictor on 4:2:2 requires a width multiple of 4.
  let (med_extra, _med_frames) = hy_test_bundle(hy_fix_yuv422_median)
  let med_bad = HuffyuvDecoder::new(
    30,
    24,
    bits_per_coded_sample=16,
    extradata=med_extra,
  )
  assert_eq(med_bad.error_count(), 1)
  assert_false(med_bad.init_ok)
}

///|
test "truncated packet and corrupt context tables are rejected" {
  let (extra, _frames) = hy_test_bundle(hy_fix_yuv422_left)
  let dec = HuffyuvDecoder::new(
    32,
    24,
    bits_per_coded_sample=16,
    extradata=extra,
  )
  // Minimum packet size is ceil(width * height / 8) = 96 bytes.
  let out = dec.decode(Bytes::make(10, b'\x00'))
  assert_eq(out.length(), 0)
  assert_eq(dec.error_count(), 1)

  let (ctx_extra, _ctx_frames) = hy_test_bundle(hy_fix_ffvh_gbrp_ctx)
  let ctx_dec = HuffyuvDecoder::new(
    32,
    24,
    bits_per_coded_sample=24,
    extradata=ctx_extra,
  )
  assert_eq(ctx_dec.error_count(), 0)
  // Per-frame tables cannot be parsed from all-zero data.
  let out2 = ctx_dec.decode(Bytes::make(768, b'\x00'))
  assert_eq(out2.length(), 0)
  assert_true(ctx_dec.error_count() >= 1)
}

///|
test "huffman table reader rejects malformed RLE" {
  // Leading zero repeat count is invalid.
  let (tables, _used) = match
    hy_read_tables(b"\x01\x00\x00\x01\x00\x00\x00\x00", 0, 1, 16) {
    Some(v) => v
    None => ([], 0)
  }
  assert_eq(tables.length(), 0)
  // Table that runs past the supplied buffer.
  let (tables2, _used2) = match
    hy_read_tables(b"\x1f\xff\xff\xff\xff", 0, 1, 16) {
    Some(v) => v
    None => ([], 0)
  }
  assert_eq(tables2.length(), 0)
}
