///|
/// Matroska/WebM to MPEG-TS stream-copy remux tests.

///|
test "remux: Matroska H.264+AAC to MPEG-TS keeps PTS/DTS and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let mkv = av_mp4_to_matroska(source).unwrap()
  let src = av_matroska_open(mkv).unwrap()
  let output = av_remux_to(mkv, output_format="ts").unwrap()
  assert_eq(av_remux_to(mkv, output_format="mpegts").unwrap(), output)
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "h264")
  assert_eq(demux.streams[0].stream_type, 0x1B)
  assert_eq(demux.streams[1].codec, "aac")
  assert_eq(demux.streams[1].stream_type, 0x0F)
  let src_video = src.packets.filter(p => p.stream_index == 0)
  let out_video = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  for i in 0..<src_video.length() {
    let p = out_video[i].payload
    assert_true(
      p.length() >= 3 &&
      p[0].to_int() == 0 &&
      p[1].to_int() == 0 &&
      p[2].to_int() == 1,
      msg="annexb \{i}",
    )
  }
  let src_audio = src.packets.filter(p => p.stream_index == 1)
  let first_audio_pts = if src_audio.length() > 0 && src_audio[0].pts >= 0L {
    mkv_mp4_90k(src_audio[0].pts, src.time_scale)
  } else {
    0L
  }
  let offset = 126000L - first_audio_pts.min(0L)
  let durations = mkv_mp4_video_pts_durations(
    src_video,
    src.time_scale,
    3000L,
  )
  let mut dts = offset
  let mut reordered = false
  for i, packet in src_video {
    assert_eq(
      out_video[i].pts,
      mkv_mp4_90k(packet.pts, src.time_scale) + offset,
      msg="video pts \{i}",
    )
    assert_eq(out_video[i].dts, dts, msg="video dts \{i}")
    if out_video[i].pts != out_video[i].dts {
      reordered = true
    }
    let d = match durations.get(packet.pts) {
      Some(v) => v
      None => 3000L
    }
    dts += if d > 0L { d } else { 3000L }
  }
  assert_true(reordered)
  let out_audio = demux.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i in 0..<src_audio.length() {
    let p = out_audio[i].payload
    assert_true(
      p.length() > 7 && p[0].to_int() == 0xFF && (p[1].to_int() & 0xF6) == 0xF0,
      msg="adts \{i}",
    )
  }
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    audio_track.skip_samples,
    mov_audio_tail_discard(movie, audio_track),
  )
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: Matroska HEVC+AAC and video-only H.264 to MPEG-TS" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let mkv = av_mp4_to_matroska(source).unwrap()
  let output = av_remux_to(mkv, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "hevc")
  assert_eq(demux.streams[0].stream_type, 0x24)
  let out_video = demux.packets.filter(p => p.stream_index == 0)
  assert_true(out_video.length() > 0)
  let first = out_video[0].payload
  assert_true(
    first.length() >= 3 &&
    first[0].to_int() == 0 &&
    first[1].to_int() == 0 &&
    first[2].to_int() == 1,
  )
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    audio_track.skip_samples,
    mov_audio_tail_discard(movie, audio_track),
  )
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="hevc frame \{i}")
  }
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let mux = mp4_h264_muxer_new(64, 48, avcc).unwrap()
  mux
  .write_packet(b"\x00\x00\x00\x02\x65\x88", duration=3000, keyframe=true)
  .unwrap()
  mux.write_packet(b"\x00\x00\x00\x02\x41\x9a", duration=3000).unwrap()
  let vmkv = av_mp4_to_matroska(mux.finish()).unwrap()
  let vts = av_remux_to(vmkv, output_format="ts").unwrap()
  let vdemux = av_mpegts_open(vts).unwrap()
  assert_eq(vdemux.streams.length(), 1)
  assert_eq(vdemux.streams[0].codec, "h264")
  assert_eq(vdemux.packets.length(), 2)
}

///|
test "remux: Matroska MP3, Opus and AC-3/E-AC-3 to MPEG-TS" {
  let orig = flv_test_mp3_file()
  let mp4 = av_flv_to_mp4(orig).unwrap()
  let mkv = av_mp4_to_matroska(mp4).unwrap()
  let mts = av_remux_to(mkv, output_format="ts").unwrap()
  let demux = av_mpegts_open(mts).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[1].codec, "mp3")
  assert_eq(demux.streams[1].stream_type, 0x03)
  let src_mkv = av_matroska_open(mkv).unwrap()
  let src_audio = src_mkv.packets.filter(p => p.stream_index == 1)
  let out_audio = demux.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i, p in src_audio {
    assert_eq(out_audio[i].payload, p.data, msg="mp3 frame \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(orig), decode_audio_file(mts))

  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let mux = mp4_av_muxer_new(
    64,
    48,
    avcc,
    48000,
    1,
    aac_priming=312,
    audio_codec="opus",
  ).unwrap()
  mux
  .write_video(b"\x00\x00\x00\x02\x65\x88", duration=3000, keyframe=true)
  .unwrap()
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  for _ in 0..<10 {
    mux.write_audio(opus_packet, duration=960).unwrap()
  }
  let omkv = av_mp4_to_matroska(mux.finish()).unwrap()
  let ots = av_remux_to(omkv, output_format="ts").unwrap()
  let odemux = av_mpegts_open(ots).unwrap()
  assert_eq(odemux.streams.length(), 2)
  assert_eq(odemux.streams[1].codec, "opus")
  assert_eq(odemux.streams[1].stream_type, 0x06)
  assert_eq(odemux.streams[1].registration, "Opus")
  assert_eq(odemux.streams[1].opus_channel_config, Some(1))
  let oaudio = odemux.packets.filter(p => p.stream_index == 1)
  assert_eq(oaudio.length(), 10)
  let first = ts_opus_control(oaudio[0].payload[:]).unwrap()
  assert_eq(first.trim_start, 312)
  assert_eq(first.trim_end, 0)
  for i in 1..<10 {
    let control = ts_opus_control(oaudio[i].payload[:]).unwrap()
    assert_eq(control.trim_start, 0, msg="opus start \{i}")
    assert_eq(control.trim_end, 0, msg="opus end \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(omkv), decode_audio_file(ots))

  for eac3 in [false, true] {
    let frames : Array[Bytes] = if eac3 {
      fmp4_cont_split(@libavutil.av_base64_decode(fmp4_eac3_b64, 100000).unwrap())
    } else {
      fmp4_cont_split(@libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap())
    }
    let hdr = @libavcodec.ac3_parse_header(frames[0]).unwrap()
    let amux = mkv_av_muxer_new(
      64,
      48,
      avcc,
      hdr.sample_rate,
      channels=hdr.channels,
      audio_codec=if eac3 { "A_EAC3" } else { "A_AC3" },
    ).unwrap()
    amux
    .write_video(b"\x00\x00\x00\x02\x65\x88", 0L, 40, keyframe=true)
    .unwrap()
    for i, frame in frames {
      amux.write_audio(frame, i.to_int64() * 32L, 32).unwrap()
    }
    let amkv = amux.finish()
    let ats = av_remux_to(amkv, output_format="ts").unwrap()
    let ademux = av_mpegts_open(ats).unwrap()
    assert_eq(ademux.streams.length(), 2)
    assert_eq(ademux.streams[1].codec, if eac3 { "eac3" } else { "ac3" })
    assert_eq(ademux.streams[1].stream_type, if eac3 { 0x87 } else { 0x81 })
    let aaudio = ademux.packets.filter(p => p.stream_index == 1)
    assert_eq(aaudio.length(), frames.length())
    for i, frame in frames {
      assert_eq(aaudio[i].payload, frame, msg="ac3 frame \{i}")
    }
  }
  let vorbis_ogg = ogg_mkv_test_vorbis_file()
  let vorbis_mkv = av_ogg_to_matroska(vorbis_ogg).unwrap()
  assert_true(av_matroska_to_mpegts(vorbis_mkv) is Err(_))
  let vp9_mkv = mkv_codec_test_mkv_with_opus("vp9")
  assert_true(av_matroska_to_mpegts(vp9_mkv) is Err(_))
  assert_true(av_matroska_to_mpegts(b"not mkv") is Err(_))
}
