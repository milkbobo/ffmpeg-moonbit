///|
/// Audio-only MP4 to MP4 stream-copy remux tests.

///|
test "remux: audio-only AAC and MP3 MP4 to MP4 keeps ASC, frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4_aac = source.to_mp4_aac()
  let movie = av_mov_open(mp4_aac).unwrap()
  let track = movie.tracks[0]
  let out = av_remux_to(mp4_aac, output_format="mp4").unwrap()
  let oh = av_mov_open(out).unwrap()
  assert_eq(oh.tracks.length(), 1)
  assert_eq(oh.tracks[0].codec_id, "aac")
  assert_eq(oh.tracks[0].sample_rate, 44100U)
  assert_eq(oh.tracks[0].channels, 1U)
  assert_eq(oh.tracks[0].skip_samples, 1024)
  assert_eq(oh.tracks[0].extradata, track.extradata)
  assert_eq(oh.tracks[0].samples.length(), track.samples.length())
  for i in 0..<track.samples.length() {
    assert_eq(
      mp4_remux_sample(out, oh.tracks[0].samples[i]).unwrap(),
      mp4_remux_sample(mp4_aac, track.samples[i]).unwrap(),
      msg="aac mp4 \{i}",
    )
  }
  ogg_mkv_test_audio_equal(decode_audio_file(mp4_aac), decode_audio_file(out))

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
  let out3 = av_remux_to(mp4_mp3, output_format="mp4").unwrap()
  let oh3 = av_mov_open(out3).unwrap()
  assert_eq(oh3.tracks.length(), 1)
  assert_eq(oh3.tracks[0].codec_id, "mp3")
  assert_eq(oh3.tracks[0].samples.length(), movie3.tracks[0].samples.length())
  for i in 0..<movie3.tracks[0].samples.length() {
    assert_eq(
      mp4_remux_sample(out3, oh3.tracks[0].samples[i]).unwrap(),
      mp4_remux_sample(mp4_mp3, movie3.tracks[0].samples[i]).unwrap(),
      msg="mp3 mp4 \{i}",
    )
  }
  ogg_mkv_test_audio_equal(decode_audio_file(mp4_mp3), decode_audio_file(out3))
}

///|
test "remux: audio-only Opus MP4 to MP4 keeps trims and PCM" {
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
  let out = av_remux_to(mp4, output_format="mp4").unwrap()
  let oh = av_mov_open(out).unwrap()
  assert_eq(oh.tracks.length(), 1)
  assert_eq(oh.tracks[0].codec, "Opus")
  assert_eq(oh.tracks[0].skip_samples, 312)
  assert_eq(oh.tracks[0].samples.length(), 20)
  let head = @libavcodec.opus_parse_head(oh.tracks[0].extradata.unwrap()).unwrap()
  assert_eq(head.pre_skip, 312)
  assert_eq(head.channels, 1)
  assert_eq(head.input_sample_rate, 44100U)
  for i, sample in oh.tracks[0].samples {
    assert_eq(
      mp4_remux_sample(out, sample).unwrap(),
      packet,
      msg="opus mp4 \{i}",
    )
  }
  let decoded = decode_audio_file(out)
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)
}

///|
test "remux: audio-only AC-3 and E-AC-3 MP4 to MP4 keeps frames and PCM" {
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
  for (label, mp4, frames) in [
    ("ac3", ac3_mp4, ac3_frames),
    ("eac3", eac3_mp4, eac3_frames),
  ] {
    let out = av_remux_to(mp4, output_format="mp4").unwrap()
    let oh = av_mov_open(out).unwrap()
    assert_eq(oh.tracks.length(), 1, msg=label)
    assert_eq(mp4_remux_audio_codec(oh.tracks[0]), label, msg=label)
    assert_eq(oh.tracks[0].samples.length(), frames.length(), msg=label)
    for i, sample in oh.tracks[0].samples {
      assert_eq(
        mp4_remux_sample(out, sample).unwrap(),
        frames[i],
        msg="\{label} mp4 \{i}",
      )
    }
    ogg_mkv_test_audio_equal(decode_audio_file(mp4), decode_audio_file(out))
  }
}
