///|
/// MP4 to Matroska stream-copy remux tests (2026-12-16).

///|
fn mp4_mkv_test_origin(movie : Mp4Movie) -> Int64 raise {
  let (vi, ai) = mp4_mkv_tracks(movie).unwrap()
  let video = movie.tracks[vi]
  let mut origin = 0L
  let mut have = false
  for sample in mp4_ts_samples(video) {
    let ms = mp4_mkv_ms(sample.pts, video.timescale)
    if !have || ms < origin {
      origin = ms
      have = true
    }
  }
  if ai >= 0 {
    let track = movie.tracks[ai]
    for sample in mp4_ts_samples(track) {
      let ms = mp4_mkv_ms(sample.pts, track.timescale)
      if !have || ms < origin {
        origin = ms
        have = true
      }
    }
  }
  origin
}

///|
fn mp4_mkv_test_close(a : Int64, b : Int64, tolerance : Int64) -> Bool {
  let diff = if a >= b { a - b } else { b - a }
  diff <= tolerance
}

///|
/// Decode every video packet of a file through the playback facade, returning
/// the raw pixel bytes of each displayed frame (including flushed frames).
fn mp4_mkv_test_video_frames(file : Bytes) -> Array[Bytes] raise {
  let mf = MediaFile::open(file)
  let mut video = -1
  for i, info in mf.streams() {
    if video < 0 && info.media_type == MediaType::Video {
      video = i
    }
  }
  assert_true(video >= 0)
  let dec = VideoDecoder::open(mf.streams()[video])
  let frames : Array[Bytes] = []
  while mf.next_packet() is Some(p) {
    if p.stream_index != video {
      continue
    }
    for frame in dec.decode(p) {
      frames.push(frame.pixel_bytes())
    }
  }
  for frame in dec.finish_video() {
    frames.push(frame.pixel_bytes())
  }
  frames
}

///|
fn mp4_mkv_test_check_common(
  source : Bytes,
  output : Bytes,
  expected_video_codec : String,
) -> Unit raise {
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let origin = mp4_mkv_test_origin(movie)
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks.length(), 2)
  assert_eq(
    out.tracks[0].codec_id,
    Some(
      if expected_video_codec == "hevc" {
        "V_MPEGH/ISO/HEVC"
      } else {
        "V_MPEG4/ISO/AVC"
      },
    ),
  )
  assert_eq(out.tracks[0].codec_priv, video.extradata)
  let mf = MediaFile::open(output)
  assert_eq(mf.format_name(), "matroska,webm")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, expected_video_codec)
  assert_eq(streams[0].width, video.width)
  assert_eq(streams[0].height, video.height)
  assert_eq(streams[1].sample_rate, audio.sample_rate.reinterpret_as_int())
  assert_eq(streams[1].channels, audio.channels.reinterpret_as_int())

  let src_video = mp4_ts_samples(video)
  let out_video = out.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="video data \{i}",
    )
    assert_eq(out_video[i].is_keyframe, sample.keyframe, msg="video key \{i}")
    assert_eq(
      out_video[i].pts,
      mp4_mkv_ms(sample.pts, video.timescale) - origin,
      msg="video pts \{i}",
    )
  }
  let src_audio = mp4_ts_samples(audio)
  let out_audio = out.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i, sample in src_audio {
    assert_eq(
      out_audio[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="audio data \{i}",
    )
    assert_true(
      mp4_mkv_test_close(
        out_audio[i].pts,
        mp4_mkv_ms(sample.pts, audio.timescale) - origin,
        1L,
      ),
      msg="audio pts \{i}",
    )
  }
}

///|
test "remux: MP4 H.264+AAC to Matroska keeps packets, tags and decoded PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let output = av_remux_to(source, output_format="mkv").unwrap()
  mp4_mkv_test_check_common(source, output, "h264")
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(out.tracks[1].codec_priv, audio.extradata)
  if audio.skip_samples > 0 {
    assert_true(out.tracks[1].codec_delay > 0UL)
  }
  assert_eq(out.metadata.length(), movie.metadata.length())
  for i, pair in movie.metadata {
    assert_eq(out.metadata[i].0.to_lower(), pair.0.to_lower(), msg="tag \{i}")
    assert_eq(out.metadata[i].1, pair.1, msg="tag value \{i}")
  }

  // The decoded AAC PCM matches the MP4 source sample for sample: priming is
  // carried by CodecDelay and end padding by DiscardPadding.
  let src_pcm = decode_audio_file(source)
  let out_pcm = decode_audio_file(output)
  assert_eq(out_pcm.codec_id(), src_pcm.codec_id())
  assert_eq(out_pcm.sample_rate(), src_pcm.sample_rate())
  assert_eq(out_pcm.channels(), src_pcm.channels())
  assert_eq(out_pcm.samples().length(), src_pcm.samples().length())
  for ch in 0..<src_pcm.samples().length() {
    let a = src_pcm.samples()[ch]
    let b = out_pcm.samples()[ch]
    assert_eq(b.length(), a.length(), msg="samples ch \{ch}")
    for i in 0..<a.length() {
      assert_true(
        (a[i] - b[i]).abs() < 1.0e-12,
        msg="sample ch \{ch} \{i}",
      )
    }
  }

  // The video frames decode identically from both containers.
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(src_frames.length(), out_frames.length())
  assert_true(src_frames.length() > 0)
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
  assert_eq(video.width, 64)
  assert_eq(video.height, 48)
}

///|
test "remux: MP4 HEVC+AAC to Matroska keeps packets and decoded PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let output = av_remux_to(source, output_format="matroska").unwrap()
  mp4_mkv_test_check_common(source, output, "hevc")
  let movie = av_mov_open(source).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio = movie.tracks[ai]
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(out.tracks[1].codec_priv, audio.extradata)
  let src_pcm = decode_audio_file(source)
  let out_pcm = decode_audio_file(output)
  assert_eq(out_pcm.samples()[0].length(), src_pcm.samples()[0].length())
}

///|
test "remux: MP4 Opus and MP3 to Matroska preserve codec private and priming" {
  for codec in ["opus", "mp3"] {
    let sample_rate = if codec == "opus" { 48000 } else { 44100 }
    let priming = if codec == "opus" { 312 } else { 0 }
    let step = if codec == "opus" { 960 } else { 1152 }
    let source = remux_mp4_audio_source(codec, sample_rate, priming, step)
    let output = av_remux_to(source, output_format="mkv").unwrap()
    let movie = av_mov_open(source).unwrap()
    let vi = mp4_av_bframes_find(movie, "vide")
    let ai = mp4_av_bframes_find(movie, "soun")
    let audio = movie.tracks[ai]
    let out = av_matroska_open(output).unwrap()
    assert_eq(out.tracks.length(), 2)
    assert_eq(out.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
    assert_eq(
      out.tracks[1].codec_id,
      Some(if codec == "opus" { "A_OPUS" } else { "A_MPEG/L3" }),
    )
    if codec == "opus" {
      assert_eq(out.tracks[1].codec_priv, audio.extradata)
      assert_eq(out.tracks[1].seek_preroll, 80000000UL)
      assert_true(out.tracks[1].codec_delay > 0UL)
    } else {
      assert_eq(out.tracks[1].codec_priv.unwrap_or(b"").length(), 0)
      assert_eq(out.tracks[1].codec_delay, 0UL)
    }
    let origin = mp4_mkv_test_origin(movie)
    let src_video = mp4_ts_samples(movie.tracks[vi])
    let out_video = out.packets.filter(p => p.stream_index == 0)
    assert_eq(out_video.length(), src_video.length())
    for i, sample in src_video {
      assert_eq(
        out_video[i].data,
        mp4_remux_sample(source, sample).unwrap(),
      )
      assert_eq(
        out_video[i].pts,
        mp4_mkv_ms(sample.pts, movie.tracks[vi].timescale) - origin,
      )
    }
    let src_audio = mp4_ts_samples(audio)
    let out_audio = out.packets.filter(p => p.stream_index == 1)
    assert_eq(out_audio.length(), src_audio.length())
    for i, sample in src_audio {
      assert_eq(
        out_audio[i].data,
        mp4_remux_sample(source, sample).unwrap(),
      )
      assert_true(
        mp4_mkv_test_close(
          out_audio[i].pts,
          mp4_mkv_ms(sample.pts, audio.timescale) - origin,
          1L,
        ),
      )
    }
  }
}

///|
test "remux: MP4 AC-3/E-AC-3 to Matroska preserves frames, priming and PCM" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = remux_mp4_ac3_source(eac3, video_codec)
      let output = av_remux_to(source, output_format="mkv").unwrap()
      let movie = av_mov_open(source).unwrap()
      let vi = mp4_av_bframes_find(movie, "vide")
      let ai = mp4_av_bframes_find(movie, "soun")
      let out = av_matroska_open(output).unwrap()
      assert_eq(out.tracks.length(), 2)
      assert_eq(
        out.tracks[0].codec_id,
        Some(
          if video_codec == "hevc" {
            "V_MPEGH/ISO/HEVC"
          } else {
            "V_MPEG4/ISO/AVC"
          },
        ),
      )
      assert_eq(
        out.tracks[1].codec_id,
        Some(if eac3 { "A_EAC3" } else { "A_AC3" }),
      )
      assert_true(out.tracks[1].codec_delay > 0UL)
      let src_audio = mp4_ts_samples(movie.tracks[ai])
      let out_audio = out.packets.filter(p => p.stream_index == 1)
      assert_eq(out_audio.length(), src_audio.length())
      for i, sample in src_audio {
        assert_eq(
          out_audio[i].data,
          mp4_remux_sample(source, sample).unwrap(),
          msg="ac3 audio data \{i}",
        )
      }
      let src_video = mp4_ts_samples(movie.tracks[vi])
      let out_video = out.packets.filter(p => p.stream_index == 0)
      assert_eq(out_video.length(), src_video.length())
      assert_eq(decode_audio_file(output).samples()[0].length(), decode_audio_file(source).samples()[0].length())
    }
  }
}

///|
test "remux: video-only MP4 to Matroska writes a single video track" {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let mux = mp4_h264_muxer_new(64, 48, avcc).unwrap()
  mux.write_packet(b"\x00\x00\x00\x02\x65\x88", duration=3000, keyframe=true).unwrap()
  mux.write_packet(b"\x00\x00\x00\x02\x41\x9a", duration=3000).unwrap()
  let source = mux.finish()
  let output = av_remux_to(source, output_format="matroska").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks.length(), 1)
  assert_eq(out.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(out.tracks[0].codec_priv, Some(avcc))
  assert_eq(out.packets.length(), 2)
  assert_eq(out.packets[0].data, b"\x00\x00\x00\x02\x65\x88")
  assert_true(out.packets[0].is_keyframe)
  assert_eq(out.packets[0].pts, 0L)
  assert_eq(out.packets[1].pts, mp4_mkv_ms(3000L, 90000U))
  let mf = MediaFile::open(output)
  assert_eq(mf.streams().length(), 1)
  assert_true(mf.streams()[0].media_type is MediaType::Video)
  assert_eq(mf.streams()[0].codec_id, "h264")
  assert_eq(mf.streams()[0].width, 64)
  assert_eq(mf.streams()[0].height, 48)

  // The video-only muxer rejects audio packets and invalid parameters.
  assert_true(
    mkv_video_muxer_new(64, 48, avcc, video_codec="mjpeg") is Err(_),
  )
  assert_true(mkv_video_muxer_new(64, 48, b"") is Err(_))
  let vmux = mkv_video_muxer_new(64, 48, avcc).unwrap()
  assert_true(vmux.write_audio(b"a", 0L, 20) is Err(_))
  vmux.write_video(b"\x00\x00\x00\x02\x65\x88", 0L, 33, keyframe=true).unwrap()
  let single = av_matroska_open(vmux.finish()).unwrap()
  assert_eq(single.tracks.length(), 1)
  assert_eq(single.packets.length(), 1)
}

///|
test "remux: MP4 to Matroska rejects unsupported video codecs" {
  let mux = mp4_av_muxer_new(64, 48, b"", 48000, 1, video_codec="mjpeg").unwrap()
  mux.write_video(b"v", duration=100).unwrap()
  mux.write_audio(b"a", duration=1024).unwrap()
  assert_true(av_mp4_to_matroska(mux.finish()) is Err(_))
  assert_true(av_remux_to(mux.finish(), output_format="mkv") is Err(_))
}
///|
test "remux: long MP4 and Matroska timelines span multiple Clusters" {
  // A 33.3 s H.264-only MP4 (1000 frames of 1/30 s).
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let mux = mp4_h264_muxer_new(64, 48, avcc).unwrap()
  for i in 0..<1000 {
    mux
    .write_packet(
      b"\x00\x00\x00\x02\x65\x88",
      duration=3000,
      keyframe=i % 30 == 0,
    )
    .unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="matroska").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks.length(), 1)
  assert_eq(out.packets.length(), 1000)
  assert_eq(out.packets[999].pts, 33300L)
  let cues = av_matroska_parse_cues(output).unwrap()
  assert_eq(cues.cues.length(), 34)
  let key_pts : Array[Int64] = []
  for p in out.packets {
    if p.is_keyframe {
      key_pts.push(p.pts)
    }
  }
  assert_eq(key_pts.length(), 34)
  let clusters = mkv_index_clusters_rel(output, cues.segment_data_start)
  assert_true(clusters.length() >= 2, msg="expected multiple Clusters")
  for i, cue in cues.cues {
    assert_eq(cue.time, key_pts[i], msg="cue time \{i}")
  }
  assert_true(cues.cues[33].time > 32000L)
  assert_true(clusters.contains(cues.cues[33].cluster_position))
  assert_true(cues.cues[33].cluster_position > cues.cues[0].cluster_position)

  // The same long timeline as Matroska H.264+AAC remuxed to Matroska.
  let mkv_mux = mkv_av_muxer_new(64, 48, avcc, 48000, channels=2).unwrap()
  for i in 0..<900 {
    mkv_mux
    .write_video(b"V", i.to_int64() * 40L, 40, keyframe=i % 30 == 0)
    .unwrap()
  }
  for i in 0..<360 {
    mkv_mux.write_audio(b"A", i.to_int64() * 100L, 100).unwrap()
  }
  let long_mkv = mkv_mux.finish()
  let remuxed = av_remux_to(long_mkv, output_format="mkv").unwrap()
  let mkv_out = av_matroska_open(remuxed).unwrap()
  assert_eq(mkv_out.packets.length(), 1260)
  let video : Array[MkvPacket] = mkv_out.packets.filter(p => p.stream_index == 0)
  assert_eq(video.length(), 900)
  assert_eq(video[899].pts, 35960L)
  let long_cues = av_matroska_parse_cues(remuxed).unwrap()
  assert_eq(long_cues.cues.length(), 30)
  let long_clusters = mkv_index_clusters_rel(
    remuxed,
    long_cues.segment_data_start,
  )
  assert_true(long_clusters.length() >= 2)
}