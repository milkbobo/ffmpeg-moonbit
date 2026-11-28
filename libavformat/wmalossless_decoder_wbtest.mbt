///|
/// WMA Lossless public decoder initialization and packet boundaries.

///|
fn wmall_test_extradata(bits : Int32, flags : Int32, mask : UInt32) -> Bytes {
  let data = Array::make(18, b'\x00')
  data[0] = (bits & 0xFF).to_byte()
  data[1] = ((bits >> 8) & 0xFF).to_byte()
  for i in 0..<4 {
    data[2 + i] = ((mask >> (i * 8)) & 0xFFU).to_byte()
  }
  data[14] = (flags & 0xFF).to_byte()
  data[15] = ((flags >> 8) & 0xFF).to_byte()
  Bytes::from_array(data)
}

///|
test "wmalossless: decoder initialization and empty packet boundaries" {
  let extra = wmall_test_extradata(24, 0x1A1, 3U)
  let dec = @libavcodec.wmalossless_decoder_new(extra, 48000, 2, 12288).unwrap()
  let (used, frame) = dec.decode_packet(b"").unwrap()
  assert_eq(used, 0)
  assert_true(frame is None)
  assert_eq(dec.flush().unwrap().length(), 0)

  assert_eq(
    @libavcodec.wmalossless_decoder_new(extra, 48000, 2, 0).unwrap_err(),
    "wmalossless: block_align is not set or invalid",
  )
  assert_eq(
    @libavcodec.wmalossless_decoder_new(b"\x00", 48000, 2, 12288).unwrap_err(),
    "wmalossless: unsupported extradata size",
  )
  assert_eq(
    @libavcodec.wmalossless_decoder_new(extra, 0, 2, 12288).unwrap_err(),
    "wmalossless: invalid sample rate",
  )
  assert_eq(
    @libavcodec.wmalossless_decoder_new(
      wmall_test_extradata(20, 0x21, 3U),
      44100,
      2,
      13375,
    ).unwrap_err(),
    "wmalossless: unknown bit-depth 20",
  )
  assert_eq(
    @libavcodec.wmalossless_decoder_new(
      wmall_test_extradata(16, 0x21, 7U),
      44100,
      3,
      13375,
    ).unwrap_err(),
    "wmalossless: only mono and stereo are supported",
  )
}
