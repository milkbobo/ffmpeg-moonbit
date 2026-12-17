///|
/// Matroska/WebM to MP4 stream-copy remux tests.

///|
fn mkv_mp4_test_pcm_equal(a : DecodedAudio, b : DecodedAudio) -> Unit raise {
  assert_eq(a.codec_id(), b.codec_id())
  assert_eq(a.sample_rate(), b.sample_rate())
  assert_eq(a.channels(), b.channels())
  assert_eq(a.samples().length(), b.samples().length())
  for ch in 0..<a.samples().length() {
    let x = a.samples()[ch]
    let y = b.samples()[ch]
    assert_eq(y.length(), x.length(), msg="pcm length \{ch}")
    for i in 0..<x.length() {
      assert_true((x[i] - y[i]).abs() < 1.0e-12, msg="pcm \{ch} \{i}")
    }
  }
}

///|
fn mkv_mp4_test_audio_payloads_equal(
  output : Bytes,
  track : Mp4Track,
  mkv_packets : Array[MkvPacket],
) -> Unit raise {
  assert_eq(track.samples.length(), mkv_packets.length())
  for i, sample in track.samples {
    let start = sample.offset.to_int()
    let payload = output[start:start + sample.size.reinterpret_as_int()].to_owned()
    assert_eq(payload, mkv_packets[i].data, msg="audio data \{i}")
  }
}

///|
fn mkv_mp4_test_has_tag(
  tags : Array[(String, String)],
  key : String,
  value : String,
) -> Bool {
  let mut found = false
  for pair in tags {
    if pair.0.to_lower() == key && pair.1 == value {
      found = true
    }
  }
  found
}

///|
test "remux: Matroska H.264+AAC to MP4 keeps samples, tags and decoded PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let mkv = av_mp4_to_matroska(source).unwrap()
  let output = av_remux_to(mkv, output_format="mp4").unwrap()
  let src_movie = av_mov_open(source).unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  let svi = mp4_av_bframes_find(src_movie, "vide")
  let sai = mp4_av_bframes_find(src_movie, "soun")
  assert_eq(movie.tracks[0].codec, src_movie.tracks[svi].codec)
  assert_eq(movie.tracks[0].width, 64)
  assert_eq(movie.tracks[0].height, 48)
  assert_eq(movie.tracks[0].extradata, src_movie.tracks[svi].extradata)
  assert_eq(movie.tracks[1].codec, src_movie.tracks[sai].codec)
  assert_eq(movie.tracks[1].sample_rate, src_movie.tracks[sai].sample_rate)
  assert_eq(movie.tracks[1].channels, src_movie.tracks[sai].channels)
  assert_eq(movie.tracks[1].extradata, src_movie.tracks[sai].extradata)
  let mkv_source = av_matroska_open(mkv).unwrap()
  let mkv_video = mkv_source.packets.filter(p => p.stream_index == 0)
  assert_eq(movie.tracks[0].samples.length(), mkv_video.length())
  for i, sample in movie.tracks[0].samples {
    let start = sample.offset.to_int()
    let payload = output[start:start + sample.size.reinterpret_as_int()].to_owned()
    assert_eq(payload, mkv_video[i].data, msg="video data \{i}")
  }
  let mkv_audio = mkv_source.packets.filter(p => p.stream_index == 1)
  mkv_mp4_test_audio_payloads_equal(output, movie.tracks[1], mkv_audio)
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  assert_true(src_frames.length() > 0)
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: Matroska HEVC+AAC to MP4 keeps packets and decoded PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let mkv = av_mp4_to_matroska(source).unwrap()
  let output = av_remux_to(mkv, output_format="mp4").unwrap()
  let src_movie = av_mov_open(source).unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  let svi = mp4_av_bframes_find(src_movie, "vide")
  assert_eq(movie.tracks[0].codec, "hvc1")
  assert_eq(movie.tracks[0].extradata, src_movie.tracks[svi].extradata)
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: Matroska H.264+Opus to MP4 keeps dOps pre-skip and PCM" {
  let packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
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
  mux.write_video(b"v0", duration=3000, keyframe=true).unwrap()
  mux.write_video(b"v1", duration=3000).unwrap()
  for _ in 0..<5 {
    mux.write_audio(packet, duration=960).unwrap()
  }
  let source = mux.finish()
  let mkv = av_mp4_to_matroska(source).unwrap()
  let output = av_remux_to(mkv, output_format="mp4").unwrap()
  let src_movie = av_mov_open(source).unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  let sai = mp4_av_bframes_find(src_movie, "soun")
  assert_eq(movie.tracks[1].codec, "Opus")
  let src_head = @libavcodec.opus_parse_head(
    src_movie.tracks[sai].extradata.unwrap(),
  ).unwrap()
  let out_head = @libavcodec.opus_parse_head(
    movie.tracks[1].extradata.unwrap(),
  ).unwrap()
  assert_eq(out_head.pre_skip, 312)
  assert_eq(out_head.pre_skip, src_head.pre_skip)
  assert_eq(movie.tracks[1].samples.length(), 5)
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
}

///|
test "remux: Matroska H.264+MP3 to MP4 keeps frames and PCM" {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let mux = mp4_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    44100,
    1,
    audio_codec="mp3",
  ).unwrap()
  mux.write_video(b"v0", duration=3000, keyframe=true).unwrap()
  mux.write_video(b"v1", duration=3000).unwrap()
  for frame_b64 in ts_mp3_frame_b64 {
    let frame = @libavutil.av_base64_decode(frame_b64, 4096).unwrap()
    mux.write_audio(frame, duration=1152).unwrap()
  }
  let source = mux.finish()
  let mkv = av_mp4_to_matroska(source).unwrap()
  let output = av_remux_to(mkv, output_format="mp4").unwrap()
  let src_movie = av_mov_open(source).unwrap()
  let out_movie = av_mov_open(output).unwrap()
  assert_eq(out_movie.tracks.length(), 2)
  let sai = mp4_av_bframes_find(src_movie, "soun")
  assert_eq(out_movie.tracks[1].codec, src_movie.tracks[sai].codec)
  assert_eq(out_movie.tracks[1].sample_rate, 44100U)
  assert_eq(out_movie.tracks[1].channels, 1U)
  assert_eq(out_movie.tracks[1].samples.length(), 4)
  for i, sample in out_movie.tracks[1].samples {
    assert_eq(sample.duration, 1152U, msg="mp3 duration \{i}")
  }
  let mkv_source = av_matroska_open(mkv).unwrap()
  mkv_mp4_test_audio_payloads_equal(
    output,
    out_movie.tracks[1],
    mkv_source.packets.filter(p => p.stream_index == 1),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
}

///|
test "remux: Matroska H.264/HEVC + AC-3/E-AC-3 to MP4 preserves trim, tags and PCM" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = remux_mp4_ac3_source(eac3, video_codec)
      let mkv = av_mp4_to_matroska(source).unwrap()
      let output = av_remux_to(mkv, output_format="mp4").unwrap()
      let src_movie = av_mov_open(source).unwrap()
      let movie = av_mov_open(output).unwrap()
      assert_eq(movie.tracks.length(), 2)
      assert_eq(movie.tracks[1].codec, if eac3 { "ec-3" } else { "ac-3" })
      assert_eq(movie.tracks[1].skip_samples, 256)
      assert_true(mkv_mp4_test_has_tag(movie.metadata, "title", "AC-3 remux"))
      assert_true(mkv_mp4_test_has_tag(movie.metadata, "artist", "MoonBit"))
      assert_eq(movie.chapters.length(), 2)
      assert_eq(movie.chapters[1].title, "Two")
      assert_eq(movie.chapters[1].start_100ns, 5000000L)
      mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
    }
  }
}

///|
test "remux: Matroska to MP4 rejects unsupported codecs and layouts" {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let vmux = mkv_video_muxer_new(64, 48, avcc).unwrap()
  vmux.write_video(b"\x00\x00\x00\x02\x65\x88", 0L, 40, keyframe=true).unwrap()
  let vout = av_matroska_to_mp4(vmux.finish()).unwrap()
  let vmovie = av_mov_open(vout).unwrap()
  assert_eq(vmovie.tracks.length(), 1)
  assert_eq(mp4_remux_video_codec(vmovie.tracks[0]), "h264")
  assert_eq(vmovie.tracks[0].samples.length(), 1)
  let ogg = ogg_mkv_test_vorbis_file()
  let vorbis = av_ogg_vorbis_open(ogg).unwrap()
  let xiph = playback_ogg_vorbis_extradata(vorbis)
  let vp9_mux = mkv_av_muxer_new(
    64,
    48,
    b"",
    vorbis.sample_rate,
    channels=vorbis.channels,
    audio_codec="A_VORBIS",
    audio_private=xiph,
    video_codec="vp9",
  ).unwrap()
  vp9_mux.write_video(b"v", 0L, 40, keyframe=true).unwrap()
  vp9_mux.write_audio(vorbis.packets[0].data, 0L, 20).unwrap()
  assert_eq(
    av_matroska_to_mp4(vp9_mux.finish()),
    Err(
      "remux: MP4 supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio, found A_VORBIS",
    ),
  )
  let vorbis_mux = mkv_av_muxer_new(
    64,
    48,
    avcc,
    vorbis.sample_rate,
    channels=vorbis.channels,
    audio_codec="A_VORBIS",
    audio_private=xiph,
  ).unwrap()
  vorbis_mux.write_video(b"\x00\x00\x00\x02\x65\x88", 0L, 40, keyframe=true).unwrap()
  vorbis_mux.write_audio(vorbis.packets[0].data, 0L, 20).unwrap()
  assert_eq(
    av_matroska_to_mp4(vorbis_mux.finish()),
    Err(
      "remux: MP4 supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio, found A_VORBIS",
    ),
  )
}
