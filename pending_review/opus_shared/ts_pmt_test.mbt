///|
test "ts opus pmt descriptor: write and read back" {
  for config in [0, 1, 2, 6, 255] {
    let bytes = @opus_shared.ts_opus_pmt_descriptor(config)
    assert_eq(bytes.length(), 4)
    assert_eq(bytes[0], b'\x7f')
    assert_eq(bytes[1], b'\x02')
    assert_eq(bytes[2], b'\x80')
    assert_eq(bytes[3], config.to_byte())
    // The parser takes the descriptor body after the tag/length pair,
    // exactly like the PMT loop in `patented/format_decode`.
    let raw = Bytes::from_array(bytes[:])
    assert_eq(
      @opus_shared.ts_opus_descriptor_config(raw[2:4], 0, 2),
      Some(config),
    )
  }
  // Inside a PMT loop the offset is absolute: a language descriptor
  // followed by the Opus descriptor.
  let section = Bytes::from_array(
    [b'\x0a', 3, b'e', b'n', b'g', b'\x7f', 2, b'\x80', b'\x06'][:],
  )
  assert_eq(@opus_shared.ts_opus_descriptor_config(section[0:9], 7, 2), Some(6))
  // A short body or a different extension tag yields no configuration.
  assert_eq(@opus_shared.ts_opus_descriptor_config(section[0:9], 7, 1), None)
  let wrong = Bytes::from_array([b'\x81', b'\x03'][:])
  assert_eq(@opus_shared.ts_opus_descriptor_config(wrong[0:2], 0, 2), None)
}
