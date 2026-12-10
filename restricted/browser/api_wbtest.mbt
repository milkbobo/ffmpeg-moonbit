///|
test "restricted browser WAV path preserves the wire format" {
  let payload = b"\x80\xff\x34\x12"
  let input = @wav_encode.pcm_wav_write({
    channels: 1,
    sample_rate: 8000,
    bits_per_sample: 16,
    samples: payload[:],
  }).unwrap()
  let data = media_string(input)
  assert_true(ff_probe(data).contains("pcm_s16le"))
  let output = ff_decode_audio(data, 0)
  assert_true(output.contains(media_string(payload)))
  assert_true(ff_decode_audio(data, 48000).contains("UNSUPPORTED_OPERATION"))
}

///|
test "restricted browser PCM quantization rounds to nearest even" {
  assert_eq(wav_sample_s16(b"\x00"[:], 0, 1), -32768)
  assert_eq(wav_sample_s16(b"\x80\x00\x00"[:], 0, 3), 0)
  assert_eq(wav_sample_s16(b"\x80\x01\x00"[:], 0, 3), 2)
  assert_eq(wav_sample_s16(b"\x01\x80\x00\x00"[:], 0, 4), 1)
  assert_eq(wav_sample_s16(b"\xff\xff\x7f"[:], 0, 3), 32767)
}

///|
test "restricted browser probes and decodes QOI" {
  let payload = b"\x0c\x22\x38"
  let response = ff_encode_image(media_string(payload), "qoi", "rgb24", 1, 1)
  guard @json.parse(response) is Object(fields) &&
    fields.get("data") is Some(String(image)) else {
    fail("missing encoded QOI")
  }
  assert_true(ff_probe(image).contains("\"codec_name\":\"qoi\""))
  assert_true(ff_decode(image).contains(media_string(payload)))
}
