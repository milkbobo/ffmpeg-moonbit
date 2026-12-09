///|
test "CENC subsample lengths are checked as unsigned widths before decryption" {
  let invalid : Array[MovSubSample] = [
    { bytes_of_clear: 1, bytes_of_protected: -1, },
    { bytes_of_clear: 1, bytes_of_protected: 0x7fffffff, },
  ]
  for sub in invalid {
    assert_eq(
      cenc_decrypt_sample(
        schm_cenc,
        0U,
        0U,
        FixedArray::make(16, b'\x00'),
        [sub],
        b"0123456789abcdef",
        b"0123456789abcdef",
      ),
      Err("subsample exceeds packet"),
    )
  }
  assert_eq(
    cenc_validate_subsamples(
      [{ bytes_of_clear: 3, bytes_of_protected: 13, }],
      16,
    ),
    Ok(()),
  )
}
