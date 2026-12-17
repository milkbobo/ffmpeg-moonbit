///|
/// Audio-only Matroska to MP4 stream-copy remux tests.

///|
test "remux: audio-only AAC and MP3 Matroska to MP4 keeps ASC, frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mkv_aac = source.to_mkv_aac()
  let mh = av_matroska_open(mkv_aac).unwrap()
  assert_eq(mh.tracks.length(), 1)
  let mp4_aac = av_remux_to(mkv_aac, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4_aac).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(movie.tracks[0].codec_id, "aac")
  assert_eq(movie.tracks[0].sample_rate, 44100U)
  assert_eq(movie.tracks[0].channels, 1U)
  assert_eq(movie.tracks[0].skip_samples, 1024)
  let asc = mh.tracks[0].codec_priv.unwrap()
  assert_eq(movie.tracks[0].extradata.unwrap(), asc)
  assert_eq(movie.tracks[0].samples.length(), mh.packets.length())
  ogg_mkv_test_audio_equal(decode_audio_file(mkv_aac), decode_audio_file(mp4_aac))

  let wav2 = wav_muxer_new(44100, 2, 16).unwrap()
  wav2.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let mp3 = decode_audio_file(wav2.finish()).to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let kmux = mkv_mp3_muxer_new(
    parsed.sample_rate,
    parsed.channels,
    language="und",
  ).unwrap()
  let mut samples_seen = 0L
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    let data = mp3[start:start + frame.size].to_owned()
    let pts_ms = @libavutil.av_rescale(
      samples_seen,
      1000L,
      parsed.sample_rate.to_int64(),
    )
    let duration = @libavutil.av_rescale(
      frame.duration.to_int64(),
      1000L,
      parsed.sample_rate.to_int64(),
    )
    let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
    kmux.write_packet(data, pts_ms, duration_ms).unwrap()
    samples_seen += frame.duration.to_int64()
  }
  let mkv_mp3 = kmux.finish()
  let mh3 = av_matroska_open(mkv_mp3).unwrap()
  assert_eq(mh3.tracks.length(), 1)
  let mp4_mp3 = av_remux_to(mkv_mp3, output_format="mp4").unwrap()
  let movie3 = av_mov_open(mp4_mp3).unwrap()
  assert_eq(movie3.tracks.length(), 1)
  assert_eq(movie3.tracks[0].codec_id, "mp3")
  assert_eq(movie3.tracks[0].samples.length(), mh3.packets.length())
  ogg_mkv_test_audio_equal(decode_audio_file(mkv_mp3), decode_audio_file(mp4_mp3))
}

///|
test "remux: audio-only Opus Matroska to MP4 keeps trims and PCM" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ogg_mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=44100,
    serial=0x1357,
  ).unwrap()
  for _ in 0..<20 {
    ogg_mux.write_packet(packet).unwrap()
  }
  let ogg = ogg_mux.finish_trimmed(18000L).unwrap()
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 18000)
  let mkv = av_remux_to(ogg, output_format="matroska").unwrap()
  let mp4 = av_remux_to(mkv, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(movie.tracks[0].codec, "Opus")
  assert_eq(movie.tracks[0].skip_samples, 312)
  assert_eq(movie.tracks[0].samples.length(), 20)
  let head = @libavcodec.opus_parse_head(
    movie.tracks[0].extradata.unwrap(),
  ).unwrap()
  assert_eq(head.pre_skip, 312)
  assert_eq(head.channels, 1)
  assert_eq(head.input_sample_rate, 44100U)
  ogg_mkv_test_audio_equal(source, decode_audio_file(mp4))
}

///|
test "remux: audio-only AC-3 and E-AC-3 Matroska to MP4 keeps frames and PCM" {
  let ac3 = @libavutil.av_base64_decode(ac3_cont_b64, 100000).unwrap()
  let eac3 = @libavutil.av_base64_decode(eac3_cont_b64, 100000).unwrap()
  let ac3_frames = ac3_cont_split(ac3)
  let eac3_frames = ac3_cont_split(eac3)
  let ac3_mux = mkv_ac3_muxer_new(48000, 1, language="und").unwrap()
  for i, f in ac3_frames {
    ac3_mux.write_packet(f, (i * 32).to_int64(), 32).unwrap()
  }
  let ac3_mkv = ac3_mux.finish()
  let eac3_mux = mkv_eac3_muxer_new(48000, 2, language="und").unwrap()
  for i, f in eac3_frames {
    eac3_mux.write_packet(f, (i * 32).to_int64(), 32).unwrap()
  }
  let eac3_mkv = eac3_mux.finish()
  for (label, mkv, frames) in [
    ("ac3", ac3_mkv, ac3_frames),
    ("eac3", eac3_mkv, eac3_frames),
  ] {
    let mp4 = av_remux_to(mkv, output_format="mp4").unwrap()
    let movie = av_mov_open(mp4).unwrap()
    assert_eq(movie.tracks.length(), 1, msg=label)
    assert_eq(mp4_remux_audio_codec(movie.tracks[0]), label, msg=label)
    assert_eq(movie.tracks[0].samples.length(), frames.length(), msg=label)
    ogg_mkv_test_audio_equal(decode_audio_file(mkv), decode_audio_file(mp4))
  }
}
