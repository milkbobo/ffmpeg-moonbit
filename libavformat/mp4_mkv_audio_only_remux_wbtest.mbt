///|
/// Audio-only MP4 to Matroska stream-copy remux tests.

///|
test "remux: audio-only AAC and MP3 MP4 to Matroska keeps ASC, frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4_aac = source.to_mp4_aac()
  let movie = av_mov_open(mp4_aac).unwrap()
  let track = movie.tracks[0]
  assert_eq(track.codec_id, "aac")
  assert_eq(track.skip_samples, 1024)
  let mkv_aac = av_remux_to(mp4_aac, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv_aac).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_AAC"))
  assert_eq(mh.tracks[0].codec_priv, Some(track.extradata.unwrap()))
  assert_eq(
    mh.tracks[0].codec_delay.reinterpret_as_int64(),
    @libavutil.av_rescale(1024L, 1000000000L, 44100L),
  )
  assert_eq(mh.packets.length(), track.samples.length())
  ogg_mkv_test_audio_equal(decode_audio_file(mp4_aac), decode_audio_file(mkv_aac))

  let wav2 = wav_muxer_new(44100, 2, 16).unwrap()
  wav2.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let mp3 = decode_audio_file(wav2.finish()).to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let pmux = mp4_mp3_muxer_new(
    parsed.sample_rate,
    channels=parsed.channels,
    language="und",
  ).unwrap()
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    pmux.write_packet(
      mp3[start:start + frame.size].to_owned(),
      duration=frame.duration,
    ).unwrap()
  }
  let mp4_mp3 = pmux.finish()
  let movie3 = av_mov_open(mp4_mp3).unwrap()
  assert_eq(movie3.tracks[0].codec_id, "mp3")
  let mkv_mp3 = av_remux_to(mp4_mp3, output_format="matroska").unwrap()
  let mh3 = av_matroska_open(mkv_mp3).unwrap()
  assert_eq(mh3.tracks.length(), 1)
  assert_eq(mh3.tracks[0].codec_id, Some("A_MPEG/L3"))
  assert_eq(mh3.packets.length(), movie3.tracks[0].samples.length())
  ogg_mkv_test_audio_equal(decode_audio_file(mp4_mp3), decode_audio_file(mkv_mp3))
}

///|
test "remux: audio-only AC-3 and E-AC-3 MP4 to Matroska keeps frames and PCM" {
  let ac3 = @libavutil.av_base64_decode(ac3_cont_b64, 100000).unwrap()
  let eac3 = @libavutil.av_base64_decode(eac3_cont_b64, 100000).unwrap()
  let ac3_frames = ac3_cont_split(ac3)
  let eac3_frames = ac3_cont_split(eac3)
  let ac3_mux = mp4_ac3_muxer_new(ac3_frames[0]).unwrap()
  for f in ac3_frames {
    ac3_mux.write_packet(f, duration=1536).unwrap()
  }
  let ac3_mp4 = ac3_mux.finish()
  let eac3_mux = mp4_eac3_muxer_new(eac3_frames[0]).unwrap()
  for f in eac3_frames {
    eac3_mux.write_packet(f, duration=1536).unwrap()
  }
  let eac3_mp4 = eac3_mux.finish()
  for (label, codec_id, mp4, frames) in [
    ("ac3", "A_AC3", ac3_mp4, ac3_frames),
    ("eac3", "A_EAC3", eac3_mp4, eac3_frames),
  ] {
    let mkv = av_remux_to(mp4, output_format="matroska").unwrap()
    let mh = av_matroska_open(mkv).unwrap()
    assert_eq(mh.tracks.length(), 1, msg=label)
    assert_eq(mh.tracks[0].codec_id, Some(codec_id), msg=label)
    assert_eq(mh.packets.length(), frames.length(), msg=label)
    for i, p in mh.packets {
      assert_eq(p.data, frames[i], msg="\{label} \{i}")
    }
    ogg_mkv_test_audio_equal(decode_audio_file(mp4), decode_audio_file(mkv))
  }
}

///|
test "remux: audio-only Opus MP4 to Matroska keeps trims and PCM" {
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
  let mp4 = av_remux_to(ogg, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks[0].codec, "Opus")
  assert_eq(movie.tracks[0].skip_samples, 312)
  let mkv = av_remux_to(mp4, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_OPUS"))
  let head = @libavcodec.opus_parse_head(mh.tracks[0].codec_priv.unwrap()).unwrap()
  assert_eq(head.pre_skip, 312)
  assert_eq(head.channels, 1)
  assert_eq(head.input_sample_rate, 44100U)
  assert_eq(
    mh.tracks[0].codec_delay.reinterpret_as_int64(),
    @libavutil.av_rescale(312L, 1000000000L, 48000L),
  )
  assert_eq(mh.packets.length(), 20)
  for p in mh.packets {
    assert_eq(p.data, packet)
  }
  let last = mh.packets[mh.packets.length() - 1]
  assert_eq(
    last.discard_padding,
    @libavutil.av_rescale(888L, 1000000000L, 48000L),
  )
  let decoded = decode_audio_file(mkv)
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)
}
