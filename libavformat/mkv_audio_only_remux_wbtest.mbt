///|
/// Audio-only Matroska/WebM to Matroska stream-copy remux tests.

///|
test "remux: audio-only AAC and MP3 Matroska to Matroska keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mkv_aac = source.to_mkv_aac()
  let mh = av_matroska_open(mkv_aac).unwrap()
  let packets = mh.packets.filter(p => p.stream_index == 0)
  let out = av_remux_to(mkv_aac, output_format="matroska").unwrap()
  let oh = av_matroska_open(out).unwrap()
  assert_eq(oh.is_webm, false)
  assert_eq(oh.tracks.length(), 1)
  assert_eq(oh.tracks[0].codec_id, Some("A_AAC"))
  assert_eq(oh.tracks[0].codec_priv, mh.tracks[0].codec_priv)
  assert_eq(oh.tracks[0].codec_delay, mh.tracks[0].codec_delay)
  let out_packets = oh.packets.filter(p => p.stream_index == 0)
  assert_eq(out_packets.length(), packets.length())
  for i, p in out_packets {
    assert_eq(p.data, packets[i].data, msg="aac mkv \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(mkv_aac), decode_audio_file(out))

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
  let out3 = av_remux_to(mkv_mp3, output_format="matroska").unwrap()
  let oh3 = av_matroska_open(out3).unwrap()
  assert_eq(oh3.tracks.length(), 1)
  assert_eq(oh3.tracks[0].codec_id, Some("A_MPEG/L3"))
  let out3_packets = oh3.packets.filter(p => p.stream_index == 0)
  assert_eq(out3_packets.length(), mh3.packets.length())
  for i, p in out3_packets {
    assert_eq(p.data, mh3.packets[i].data, msg="mp3 mkv \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(mkv_mp3), decode_audio_file(out3))
}

///|
test "remux: audio-only Opus and Vorbis Matroska to Matroska keeps headers and PCM" {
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
  let out = av_remux_to(mkv, output_format="matroska").unwrap()
  let oh = av_matroska_open(out).unwrap()
  assert_eq(oh.tracks.length(), 1)
  assert_eq(oh.tracks[0].codec_id, Some("A_OPUS"))
  let head = @libavcodec.opus_parse_head(oh.tracks[0].codec_priv.unwrap()).unwrap()
  assert_eq(head.pre_skip, 312)
  assert_eq(head.channels, 1)
  assert_eq(head.input_sample_rate, 44100U)
  assert_eq(
    oh.tracks[0].codec_delay.reinterpret_as_int64(),
    @libavutil.av_rescale(312L, 1000000000L, 48000L),
  )
  assert_eq(oh.packets.length(), 20)
  for p in oh.packets {
    assert_eq(p.data, packet)
  }
  let last = oh.packets[oh.packets.length() - 1]
  assert_eq(
    last.discard_padding,
    @libavutil.av_rescale(888L, 1000000000L, 48000L),
  )
  let decoded = decode_audio_file(out)
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)

  let vorbis_ogg = ogg_mkv_test_vorbis_file()
  let demux = av_ogg_vorbis_open(vorbis_ogg).unwrap()
  let xiph = playback_ogg_vorbis_extradata(demux)
  let vmux = mkv_vorbis_muxer_new(
    xiph,
    language="und",
    doctype="matroska",
  ).unwrap()
  for p in demux.packets {
    let start = if p.pts >= 0L { p.pts } else { 0L }
    let pts_ms = @libavutil.av_rescale(
      start,
      1000L,
      demux.sample_rate.to_int64(),
    )
    let end_ms = @libavutil.av_rescale(
      start + p.duration.to_int64(),
      1000L,
      demux.sample_rate.to_int64(),
    )
    let duration_ms = (end_ms - pts_ms).max(0L).min(0x7fffffffL).to_int()
    vmux.write_packet(p.data, pts_ms, duration_ms).unwrap()
  }
  let mkv_vorbis = vmux.finish()
  let vh = av_matroska_open(mkv_vorbis).unwrap()
  let vout = av_remux_to(mkv_vorbis, output_format="matroska").unwrap()
  let voh = av_matroska_open(vout).unwrap()
  assert_eq(voh.tracks.length(), 1)
  assert_eq(voh.tracks[0].codec_id, Some("A_VORBIS"))
  assert_eq(voh.tracks[0].codec_priv, Some(xiph))
  assert_eq(voh.packets.length(), vh.packets.length())
  for i, p in voh.packets {
    assert_eq(p.data, vh.packets[i].data, msg="vorbis mkv \{i}")
  }
  ogg_mkv_test_audio_equal(
    decode_audio_file(mkv_vorbis),
    decode_audio_file(vout),
  )
}

///|
test "remux: audio-only AC-3, E-AC-3 and FLAC Matroska to Matroska keeps frames and PCM" {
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
  for (label, codec_id, mkv, frames) in [
    ("ac3", "A_AC3", ac3_mkv, ac3_frames),
    ("eac3", "A_EAC3", eac3_mkv, eac3_frames),
  ] {
    let out = av_remux_to(mkv, output_format="matroska").unwrap()
    let oh = av_matroska_open(out).unwrap()
    assert_eq(oh.tracks.length(), 1, msg=label)
    assert_eq(oh.tracks[0].codec_id, Some(codec_id), msg=label)
    assert_eq(oh.packets.length(), frames.length(), msg=label)
    for i, p in oh.packets {
      assert_eq(p.data, frames[i], msg="\{label} \{i}")
    }
    ogg_mkv_test_audio_equal(decode_audio_file(mkv), decode_audio_file(out))
  }

  let wav = wav_muxer_new(48000, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let flac_mkv = decode_audio_file(wav.finish()).to_mkv_flac()
  let fh = av_matroska_open(flac_mkv).unwrap()
  let fout = av_remux_to(flac_mkv, output_format="matroska").unwrap()
  let foh = av_matroska_open(fout).unwrap()
  assert_eq(foh.tracks.length(), 1)
  assert_eq(foh.tracks[0].codec_id, Some("A_FLAC"))
  assert_eq(foh.packets.length(), fh.packets.length())
  for i, p in foh.packets {
    assert_eq(p.data, fh.packets[i].data, msg="flac mkv \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(flac_mkv), decode_audio_file(fout))
}
