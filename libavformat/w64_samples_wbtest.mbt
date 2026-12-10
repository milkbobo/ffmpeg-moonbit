///|
test "Wave64 float64 and G.711 exports match FFmpeg without decoding alignment padding" {
  let wav = wav_muxer_new(8000, 1, 16).unwrap()
  let samples = Array::makei(5203, i => ((19 * i + 37) % 256 - 128) * 256)
  wav.write_samples(samples[:])
  let input = decode_audio_file(wav.finish())
  for
    (codec, hash, width) in [
      ("pcm_f64le", "fcc0b1f155af060326ce2444277be65c", 8),
      ("pcm_alaw", "9a94f2a9aa80ca8795e412a169f40af8", 1),
      ("pcm_mulaw", "7bc17ff32f18eaba3143f97bcd0f7258", 1),
    ] {
    let data = input.to_w64_samples(codec)
    assert_eq(caf_md5(data), hash, msg=codec)
    let info = av_w64_open(data).unwrap()
    assert_eq(info.data_size, (5203 * width).to_int64())
    let restricted = @format_decode.w64_pcm_open(data).unwrap()
    assert_eq(restricted.codec, codec)
    assert_eq(restricted.total_samples, 5203L)
    assert_eq(restricted.frames[0].pos, info.data_offset)
    let audio = decode_audio_file(data)
    assert_eq(audio.codec_id(), codec)
    assert_eq(audio.samples()[0].length(), 5203)
  }
}

///|
test "restricted Wave64 PCM indexes a complete integer payload" {
  let mux = w64_muxer_new(8000, 2, 16).unwrap()
  mux.write_samples([1, -1, 2, -2][:])
  let data = mux.finish()
  let track = @format_decode.w64_pcm_open(data).unwrap()
  assert_eq(track.codec, "pcm_s16le")
  assert_eq(track.channels, 2)
  assert_eq(track.total_samples, 2L)
  let start = track.frames[0].pos.to_int()
  assert_eq(data[start:start + 8], b"\x01\x00\xff\xff\x02\x00\xfe\xff"[:])
  assert_true(@format_decode.w64_pcm_open(data[:start].to_owned()) is Err(_))
}

///|
test "restricted Wave64 PCM accepts the extensible PCM GUID" {
  let mux = w64_muxer_new(8000, 2, 16).unwrap()
  mux.write_samples([1, -1, 2, -2][:])
  let base = mux.finish()
  let out : Array[Byte] = []
  for byte in base[:16] {
    out.push(byte)
  }
  @format_encode.w64_le64(out, base.length().to_int64() + 24L)
  for byte in base[24:56] {
    out.push(byte)
  }
  @format_encode.w64_le64(out, 64L)
  for byte in b"\xfe\xff" {
    out.push(byte)
  }
  for byte in base[66:80] {
    out.push(byte)
  }
  for
    byte in b"\x16\x00\x10\x00\x03\x00\x00\x00\x01\x00\x00\x00\x00\x00\x10\x00\x80\x00\x00\xaa\x00\x38\x9b\x71" {
    out.push(byte)
  }
  for byte in base[80:] {
    out.push(byte)
  }
  let track = @format_decode.w64_pcm_open(Bytes::from_array(out[:])).unwrap()
  assert_eq(track.codec, "pcm_s16le")
  assert_eq(track.total_samples, 2L)
}

///|
test "Wave64 float64 preserves precision and float32 drops a final alignment word" {
  let f64 = w64_muxer_new(48000, 1, 64, float=true).unwrap()
  let samples = [0.123456789123, -1.125, 0.49999999999]
  f64.write_float64_samples(samples[:])
  assert_eq(decode_audio_file(f64.finish()).samples(), [samples])

  let f32 = w64_muxer_new(48000, 1, 32, float=true).unwrap()
  f32.write_samples([0x3f000000, 0, -1090519040][:])
  assert_eq(decode_audio_file(f32.finish()).samples(), [[0.5, 0.0, -0.5]])
}
