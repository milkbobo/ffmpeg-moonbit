///|
/// Audio-only Matroska/WebM to MPEG-TS stream-copy remux tests.

///|
test "remux: audio-only AAC and MP3 Matroska to MPEG-TS keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mkv_aac = source.to_mkv_aac()
  let mh = av_matroska_open(mkv_aac).unwrap()
  let mkv_packets = mh.packets.filter(p => p.stream_index == 0)
  let ts = av_remux_to(mkv_aac, output_format="ts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "aac")
  assert_eq(demux.streams[0].stream_type, 0x0F)
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), mkv_packets.length())
  let mkv_base = mkv_mp4_90k(mkv_packets[0].pts, mh.time_scale)
  for i, p in packets {
    let units = remux_ts_aac_units(p.payload).unwrap()
    assert_eq(units.length(), 1, msg="aac ts units \{i}")
    assert_eq(units[0], mkv_packets[i].data, msg="aac ts unit \{i}")
    assert_eq(
      p.pts,
      mkv_mp4_90k(mkv_packets[i].pts, mh.time_scale) - mkv_base,
      msg="aac ts pts \{i}",
    )
  }
  let decoded = decode_audio_file(ts)
  assert_eq(decoded.codec_id(), "aac")
  assert_eq(decoded.sample_rate(), 44100)
  assert_eq(decoded.channels(), 1)
  assert_eq(decoded.samples()[0].length(), mkv_packets.length() * 1024)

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
  let ts3 = av_remux_to(mkv_mp3, output_format="mpegts").unwrap()
  let demux3 = av_mpegts_open(ts3).unwrap()
  assert_eq(demux3.streams.length(), 1)
  assert_eq(demux3.streams[0].codec, "mp3")
  assert_eq(demux3.streams[0].stream_type, 0x03)
  let packets3 = demux3.packets.filter(p => p.stream_index == 0)
  assert_eq(packets3.length(), mh3.packets.length())
  for i, p in packets3 {
    assert_eq(p.payload, mh3.packets[i].data, msg="mp3 ts frame \{i}")
  }
  let decoded3 = decode_audio_file(ts3)
  assert_eq(decoded3.codec_id(), "mp3")
  assert_eq(decoded3.sample_rate(), 44100)
  assert_eq(decoded3.channels(), 2)
  ogg_mkv_test_audio_equal(decode_audio_file(mkv_mp3), decoded3)
}

///|
test "remux: audio-only Opus Matroska to MPEG-TS keeps trims and PCM" {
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
  let ts = av_remux_to(mkv, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "opus")
  assert_eq(demux.streams[0].stream_type, 0x06)
  assert_eq(demux.streams[0].registration, "Opus")
  assert_eq(demux.streams[0].opus_channel_config, Some(1))
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), 20)
  assert_eq(packets[0].pts, 0L)
  assert_eq(packets[1].pts, 1800L)
  let first = ts_opus_control(packets[0].payload[:]).unwrap()
  assert_eq(first.trim_start, 312)
  assert_eq(first.trim_end, 0)
  let last = ts_opus_control(packets[19].payload[:]).unwrap()
  assert_eq(last.trim_start, 0)
  assert_eq(last.trim_end, 888)
  for i, p in packets {
    let control = ts_opus_control(p.payload[:]).unwrap()
    assert_eq(
      p.payload[control.payload_start:control.payload_end].to_owned(),
      packet,
      msg="mkv ts opus \{i}",
    )
  }
  let decoded = decode_audio_file(ts)
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)
}

///|
test "remux: audio-only AC-3 and E-AC-3 Matroska to MPEG-TS keeps frames and PCM" {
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
  for (label, mkv, frames, stream_type) in [
    ("ac3", ac3_mkv, ac3_frames, 0x81),
    ("eac3", eac3_mkv, eac3_frames, 0x87),
  ] {
    let ts = av_remux_to(mkv, output_format="mpegts").unwrap()
    let demux = av_mpegts_open(ts).unwrap()
    assert_eq(demux.streams.length(), 1, msg=label)
    assert_eq(demux.streams[0].codec, label, msg=label)
    assert_eq(demux.streams[0].stream_type, stream_type, msg=label)
    let packets = demux.packets.filter(p => p.stream_index == 0)
    assert_eq(packets.length(), frames.length(), msg=label)
    for i, p in packets {
      assert_eq(p.payload, frames[i], msg="\{label} ts frame \{i}")
    }
    let decoded = decode_audio_file(ts)
    assert_eq(decoded.codec_id(), label, msg=label)
    ogg_mkv_test_audio_equal(decode_audio_file(mkv), decoded)
  }
}
