///|
test "ATRAC3AL scans across padding between sound units" {
  let decoder = @audio_decode.Atrac3Decoder::new(
    2,
    4096,
    b"",
    advanced_lossless=true,
  ).unwrap()
  let unit = b"\xa0\x00\x00\x00"
  assert_true(decoder.decode_frame(unit) is Err(_))
  let rows = decoder.decode_frame(unit + b"\x00" + unit).unwrap()
  assert_eq(rows.length(), 2)
  for row in rows {
    assert_eq(row.length(), 1024)
    assert_true(row.iter().all(sample => sample == 0.0))
  }
}

///|
test "ATRAC3 rejects odd joint-stereo channel count and bad RealMedia parameters" {
  let wave = b"\x01\x00\x00\x04\x00\x00\x01\x00\x01\x00\x01\x00\x00\x00"
  let real = b"\x00\x00\x00\x04\x08\x00\x08\x8f\x00\x02"
  assert_true(@audio_decode.Atrac3Decoder::new(1, 96, wave) is Err(_))
  assert_true(@audio_decode.Atrac3Decoder::new(2, 192, real) is Err(_))
}

///|
test "ATRAC3 RealMedia accepts bounded spectral lookahead and can retry a rejected packet" {
  let config = b"\x00\x00\x00\x04\x04\x00\x08\x8e\x00\x02"
  let decoder = @audio_decode.Atrac3Decoder::new(1, 4, config).unwrap()
  let fresh = @audio_decode.Atrac3Decoder::new(1, 4, config).unwrap()
  // After XOR descrambling these are four-byte sound units with one coded
  // subband. The first VLC book needs more than eight padding bits for
  // the eight zero mantissas. The second uses one bit per mantissa.
  let too_short = b"\xf3\x7f\x63\x83"
  let padded = b"\xf3\x7f\x60\x03"
  assert_true(decoder.decode_frame(too_short) is Err(_))
  let decoded = decoder.decode_frame(padded).unwrap()
  assert_eq(decoded, fresh.decode_frame(padded).unwrap())
  assert_eq(decoded.length(), 1)
  assert_eq(decoded[0].length(), 1024)
}
