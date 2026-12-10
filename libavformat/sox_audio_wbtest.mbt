///|
test "native SoX matches FFmpeg for both byte orders with full 32-bit precision" {
  let wav = wav_muxer_new(32000, 2, 32).unwrap()
  let pcm = Array::makei(5203 * 2, i => {
    (i.to_int64() * 985493619L % 4294967296L - 2147483648L).to_int()
  })
  wav.write_samples(pcm[:])
  let audio = decode_audio_file(wav.finish())
  for
    (big_endian, hash) in [
      (false, "a811f53117ca48d9f4165b9e844788e6"),
      (true, "88d7d99f350fafb1d6088afe134d3aaa"),
    ] {
    let data = audio.to_sox(big_endian~)
    assert_eq(telephony_md5(data), hash)
    let track = sox_open(data).unwrap()
    assert_eq(track.total_samples, 5203L)
    assert_eq(track.frames[1].pts, 2048L)
    let decoded = decode_audio_file(data)
    assert_eq(decoded.samples(), audio.samples())
    assert_eq(decoded.to_sox(big_endian~), data)
    assert_true(
      sox_open(data[:data.length() - 1].to_owned())
      is Err("sox: incomplete PCM frame"),
    )
  }
}

///|
test "restricted PCM container writers package complete frames without a facade" {
  let payload = b"\x01\x02\x03\x04"
  let ircam = @format_encode.ircam_write_pcm(payload[:], 8000, 2).unwrap()
  let sphere = @format_encode.sphere_write_pcm(
    payload[:],
    8000,
    2,
    codec="pcm_s16be",
  ).unwrap()
  let sox = @format_encode.sox_write_pcm(payload[:], 8000, 1, big_endian=true).unwrap()
  assert_eq(ircam_open(ircam).unwrap().total_samples, 1L)
  assert_eq(sphere_open(sphere).unwrap().codec, "pcm_s16be")
  assert_eq(sox_open(sox).unwrap().codec, "pcm_s32be")
  assert_eq(ircam[1024:], payload[:])
  assert_eq(sphere[1024:], payload[:])
  assert_eq(sox[32:], payload[:])
  assert_true(@format_encode.ircam_write_pcm(payload[:3], 8000, 2) is Err(_))
  assert_true(@format_encode.sphere_write_pcm(payload[:3], 8000, 2) is Err(_))
  assert_true(@format_encode.sox_write_pcm(payload[:3], 8000, 1) is Err(_))
}
