///|
/// Microsoft Siren FATE fixture through the WAV demuxer and codec core.

///|
test "msnsiren: FATE WAV matches reference PCM within 1 LSB" {
  let (encoded, reference_b64, expected_samples) = siren_fixture
  let data = @libavutil.av_base64_decode(encoded, 65536).unwrap()
  let reference = @libavutil.av_base64_decode(reference_b64, 262144).unwrap()
  let demux = match av_wav_open(data) {
    Ok(value) => value
    Err(error) => fail(error)
  }
  assert_eq(demux.format.codec, "msnsiren")
  assert_eq(demux.format.sample_rate, 16000)
  assert_eq(demux.format.channels, 1)
  assert_eq(demux.format.block_align, 40)
  assert_eq(
    demux.packets[0].duration,
    demux.packets[0].size / demux.format.block_align * 320,
  )
  assert_eq(demux.packets[1].pts, demux.packets[0].duration.to_int64())
  let decoder = @libavcodec.SirenDecoder::new(true, 16000).unwrap()
  let samples : Array[Int32] = []
  let mut frames = 0
  for packet in demux.packets {
    let payload = demux.packet_data(data, packet).unwrap()
    let mut pos = 0
    while pos < payload.length() {
      let (used, frame) = decoder
        .decode_packet(payload[pos:].to_owned())
        .unwrap()
      assert_eq(used, 40)
      for sample in frame.unwrap() {
        samples.push(@swr.swr_flt_to_s16(sample))
      }
      frames += 1
      pos += used
    }
  }
  assert_eq(frames, 204)
  assert_eq(samples.length(), expected_samples)
  assert_eq(reference.length(), expected_samples * 2)
  let mut max_diff = 0
  for i in 0..<expected_samples {
    let expected = reference[i * 2].to_int() |
      (reference[i * 2 + 1].to_int() << 8)
    let expected = if expected >= 32768 { expected - 65536 } else { expected }
    max_diff = max_diff.max((samples[i] - expected).abs())
  }
  assert_true(max_diff <= 1, msg="max s16 difference \{max_diff}")
}

///|
test "msnsiren: unified playback matches the FATE reference" {
  let (encoded, reference_b64, expected_samples) = siren_fixture
  let data = @libavutil.av_base64_decode(encoded, 65536).unwrap()
  let reference = @libavutil.av_base64_decode(reference_b64, 262144).unwrap()
  let audio = decode_audio_file(data)
  assert_eq(audio.codec_id(), "msnsiren")
  assert_eq(audio.sample_rate(), 16000)
  assert_eq(audio.channels(), 1)
  assert_eq(audio.read_error(), "")
  let samples = audio.samples()[0]
  assert_eq(samples.length(), expected_samples)
  let mut max_diff = 0
  for i in 0..<expected_samples {
    let expected = reference[i * 2].to_int() |
      (reference[i * 2 + 1].to_int() << 8)
    let expected = if expected >= 32768 { expected - 65536 } else { expected }
    let decoded = @swr.swr_flt_to_s16(samples[i])
    max_diff = max_diff.max((decoded - expected).abs())
  }
  assert_true(max_diff <= 1, msg="max s16 difference \{max_diff}")
}

///|
test "msnsiren: decoder boundaries" {
  assert_eq(
    @libavcodec.SirenDecoder::new(true, 0).unwrap_err(),
    "siren: invalid sample rate",
  )
  let decoder = @libavcodec.SirenDecoder::new(true, 16000).unwrap()
  assert_eq(decoder.frame_bytes(), 40)
  let wide_rate = @libavcodec.SirenDecoder::new(true, 22050).unwrap()
  assert_eq(wide_rate.frame_bytes(), 55)
  assert_eq(
    decoder.decode_packet(b"\x00").unwrap_err(),
    "siren: input packet too small",
  )
  decoder.flush()
}

///|
test "msnsiren: frame timestamps and incomplete packet tails" {
  let (encoded, _, _) = siren_fixture
  let data = @libavutil.av_base64_decode(encoded, 65536).unwrap()
  let demux = av_wav_open(data).unwrap()
  let payload = demux.packet_data(data, demux.packets[0]).unwrap()
  let decoder = @libavcodec.SirenDecoder::new(true, 16000).unwrap()
  let frames = playback_siren_frames(
    decoder,
    payload[:80].to_owned(),
    16000,
    1000L,
  )
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].pts, Some(1000L))
  assert_eq(frames[1].pts, Some(1320L))

  let decoder = @libavcodec.SirenDecoder::new(true, 16000).unwrap()
  let frames = playback_siren_frames(
    decoder,
    payload[:41].to_owned(),
    16000,
    2000L,
  )
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pts, Some(2000L))
}
