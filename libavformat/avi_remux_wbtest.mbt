///|
/// Remux-to-AVI stream-copy tests.

///|
/// Decoded video frames as sorted MD5 hex strings: AVI stores no
/// presentation timestamps, so B-frame streams are compared as a set.
fn avi_remux_test_frame_md5s(file : Bytes) -> Array[String] raise {
  let frames = mp4_mkv_test_video_frames(file)
  let hex = "0123456789abcdef"
  let out : Array[String] = []
  for frame in frames {
    let digest = FixedArray::make(16, b'\x00')
    @libavutil.av_md5_sum(digest, frame, frame.length())
    let text = StringBuilder()
    for byte in digest {
      text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
      text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
    }
    out.push(text.to_string())
  }
  out.sort()
  out
}

///|
test "remux: MP4 H.264+AAC to AVI keeps decoded streams and PCM slice" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let output = av_remux_to(source, output_format="avi").unwrap()
  let mf = MediaFile::open(output)
  assert_eq(mf.format_name(), "avi")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[0].width, movie.tracks[vi].width)
  assert_eq(streams[0].height, movie.tracks[vi].height)
  assert_eq(streams[1].codec_id, "aac")
  assert_eq(streams[1].sample_rate, 44100)
  assert_eq(streams[1].channels, 1)
  let demux = av_avi_open(output).unwrap()
  assert_eq(demux.tracks.length(), 2)
  assert_eq(avi_fourcc_str(demux.tracks[0].codec_tag), "H264")
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let src_audio = mp4_ts_samples(audio_track)
  assert_eq(
    demux.packets.filter(p => p.stream_index == 0).length(),
    src_video.length(),
  )
  assert_eq(
    demux.packets.filter(p => p.stream_index == 1).length(),
    src_audio.length(),
  )
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    audio_track.skip_samples,
    mov_audio_tail_discard(movie, audio_track),
  )
  assert_eq(
    avi_remux_test_frame_md5s(output),
    avi_remux_test_frame_md5s(source),
  )
}

///|
test "remux: Matroska H.264+AAC and H.264+MP3 to AVI keeps decoded streams" {
  let mp4 = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(mp4).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let mkv = av_mp4_to_matroska(mp4).unwrap()
  let output = av_remux_to(mkv, output_format="avi").unwrap()
  let mf = MediaFile::open(output)
  assert_eq(mf.format_name(), "avi")
  assert_eq(mf.streams()[0].codec_id, "h264")
  assert_eq(mf.streams()[1].codec_id, "aac")
  let demux = av_avi_open(output).unwrap()
  let mkv_src = av_matroska_open(mkv).unwrap()
  assert_eq(
    demux.packets.filter(p => p.stream_index == 0).length(),
    mkv_src.packets.filter(p => p.stream_index == 0).length(),
  )
  assert_eq(
    demux.packets.filter(p => p.stream_index == 1).length(),
    mkv_src.packets.filter(p => p.stream_index == 1).length(),
  )
  flv_mux_test_pcm_slice(
    decode_audio_file(mp4),
    decode_audio_file(output),
    audio_track.skip_samples,
    mov_audio_tail_discard(movie, audio_track),
  )
  assert_eq(
    avi_remux_test_frame_md5s(output),
    avi_remux_test_frame_md5s(mp4),
  )

  // Matroska H.264 + MP3 from the synthetic FLV.
  let flv = flv_test_mp3_file()
  let flv_file = av_flv_open(flv).unwrap()
  let flv_audio = flv_file.audio.unwrap()
  let mkv_mp3 = av_flv_to_matroska(flv).unwrap()
  let mp3_avi = av_matroska_to_avi(mkv_mp3).unwrap()
  let mf3 = MediaFile::open(mp3_avi)
  assert_eq(mf3.format_name(), "avi")
  assert_eq(mf3.streams()[0].codec_id, "h264")
  assert_eq(mf3.streams()[1].codec_id, "mp3")
  assert_eq(mf3.streams()[1].sample_rate, flv_audio.sample_rate)
  assert_eq(mf3.streams()[1].channels, flv_audio.channels)
  mkv_mp4_test_pcm_equal(decode_audio_file(mkv_mp3), decode_audio_file(mp3_avi))
  assert_eq(
    avi_remux_test_frame_md5s(mp3_avi),
    avi_remux_test_frame_md5s(mkv_mp3),
  )
}

///|
test "remux: MPEG-TS H.264+AAC/MP3 to AVI and rejections" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="avi").unwrap()
  let mf = MediaFile::open(output)
  assert_eq(mf.format_name(), "avi")
  assert_eq(mf.streams()[0].codec_id, "h264")
  assert_eq(mf.streams()[1].codec_id, "aac")
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    audio_track.skip_samples,
    mov_audio_tail_discard(movie, audio_track),
  )
  assert_eq(
    avi_remux_test_frame_md5s(output),
    avi_remux_test_frame_md5s(source),
  )

  // Hand-built MPEG-TS with MP3 audio.
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let h264_au = hls_h264_annexb(avcc, b"\x00\x00\x00\x02\x65\x88").unwrap()
  let mp3_frames : Array[Bytes] = []
  for b in ts_mp3_frame_b64 {
    mp3_frames.push(@libavutil.av_base64_decode(b, 512).unwrap())
  }
  let mux = ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x03)
  mux.write_video(0L, h264_au, dts=0L)
  for i, frame in mp3_frames {
    mux.write_audio(i.to_int64() * 2351L, frame)
  }
  let ts_mp3 = mux.finish()
  let avi_mp3 = av_mpegts_to_avi(ts_mp3).unwrap()
  let mf3 = MediaFile::open(avi_mp3)
  assert_eq(mf3.format_name(), "avi")
  assert_eq(mf3.streams()[0].codec_id, "h264")
  assert_eq(mf3.streams()[1].codec_id, "mp3")
  mkv_mp4_test_pcm_equal(decode_audio_file(ts_mp3), decode_audio_file(avi_mp3))
  let demux = av_avi_open(avi_mp3).unwrap()
  assert_eq(
    demux.packets.filter(p => p.stream_index == 1).length(),
    mp3_frames.length(),
  )

  // Rejections.
  let ac3 = fmp4_cont_split(
    @libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap(),
  )[0]
  let mux = ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x81)
  mux.write_video(0L, h264_au, dts=0L)
  mux.write_audio(0L, ac3)
  assert_eq(
    av_mpegts_to_avi(mux.finish()),
    Err("remux: AVI supports only AAC and MP3 audio, found ac3"),
  )
  let ogg_packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ots = av_ts_mux_opus([ogg_packet], 1, 0, 960L).unwrap()
  assert_eq(
    av_mpegts_to_avi(ots),
    Err("remux: AVI supports only AAC and MP3 audio, found opus"),
  )
  let vmux = ts_muxer_new(video_stream_type=0x1B, audio=false)
  vmux.write_video(0L, h264_au, dts=0L)
  let vavi = av_mpegts_to_avi(vmux.finish()).unwrap()
  let vmf = MediaFile::open(vavi)
  assert_eq(vmf.format_name(), "avi")
  assert_eq(vmf.streams().length(), 1)
  assert_eq(vmf.streams()[0].codec_id, "h264")
  assert_true(av_mpegts_to_avi(b"not ts") is Err(_))
  let hevc = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 200000).unwrap()
  assert_eq(
    av_mp4_to_avi(hevc),
    Err("remux: AVI supports only H.264 video, found hevc"),
  )
  let wav = wav_muxer_new(8000, 1, 16).unwrap()
  wav.write_samples(Array::makei(80, i => i * 100)[:])
  assert_eq(
    av_remux_to(wav.finish(), output_format="avi"),
    Err(
      "remux: AVI output supports only MP4, Matroska, MPEG-TS, FLV or AVI input",
    ),
  )
}
