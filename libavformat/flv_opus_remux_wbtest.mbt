///|
/// Enhanced FLV Opus stream-copy remux tests.

///|
/// FLV output carries the same OpusHead pre-skip, so its decoded PCM matches
/// the source presentation followed by the unrepresented trailing discard.
fn flv_opus_test_check_pcm(
  source : DecodedAudio,
  output : DecodedAudio,
  tail : Int32,
) -> Unit raise {
  assert_eq(output.codec_id(), "opus")
  assert_eq(output.sample_rate(), 48000)
  assert_eq(output.channels(), source.channels())
  assert_eq(output.samples().length(), source.samples().length())
  for ch in 0..<source.samples().length() {
    let a = source.samples()[ch]
    let b = output.samples()[ch]
    assert_eq(b.length(), a.length() + tail, msg="pcm length \{ch}")
    for i in 0..<a.length() {
      assert_true((a[i] - b[i]).abs() < 1.0e-9, msg="pcm \{ch} \{i}")
    }
  }
}

///|
test "remux: Matroska and MP4 H.264+Opus to Enhanced FLV keeps OpusHead and PCM" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mkv = ts_opus_test_mkv(312, 216)
  let mkv_src = av_matroska_open(mkv).unwrap()
  let flv = av_remux_to(mkv, output_format="flv").unwrap()
  let file = av_flv_open(flv).unwrap()
  let video = file.video.unwrap()
  assert_eq(video.codec, "h264")
  assert_eq(video.width, 64)
  assert_eq(video.height, 48)
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "opus")
  assert_eq(audio.sample_rate, 48000)
  assert_eq(audio.channels, 1)
  assert_eq(audio.priming, 312)
  let head = @libavcodec.opus_parse_head(audio.extradata.unwrap()).unwrap()
  assert_eq(head.pre_skip, 312)
  assert_eq(head.channels, 1)
  let out_audio = file.packets.filter(p => p.stream == 1)
  assert_eq(out_audio.length(), 10)
  for i, p in out_audio {
    assert_eq(p.data, opus_packet, msg="mkv flv opus \{i}")
  }
  assert_eq(
    file.packets.filter(p => p.stream == 0).length(),
    mkv_src.packets.filter(p => p.stream_index == 0).length(),
  )
  let mkv_pcm = decode_audio_file(mkv)
  assert_eq(mkv_pcm.samples()[0].length(), 9072)
  flv_opus_test_check_pcm(mkv_pcm, decode_audio_file(flv), 216)

  // MP4 source.
  let mp4 = av_matroska_to_mp4(mkv).unwrap()
  let flv2 = av_remux_to(mp4, output_format="flv").unwrap()
  let file2 = av_flv_open(flv2).unwrap()
  assert_eq(file2.video.unwrap().codec, "h264")
  let audio2 = file2.audio.unwrap()
  assert_eq(audio2.codec, "opus")
  assert_eq(audio2.sample_rate, 48000)
  assert_eq(audio2.channels, 1)
  assert_eq(audio2.priming, 312)
  let out_audio2 = file2.packets.filter(p => p.stream == 1)
  assert_eq(out_audio2.length(), 10)
  for i, p in out_audio2 {
    assert_eq(p.data, opus_packet, msg="mp4 flv opus \{i}")
  }
  let mp4_pcm = decode_audio_file(mp4)
  assert_eq(mp4_pcm.samples()[0].length(), 9072)
  flv_opus_test_check_pcm(mp4_pcm, decode_audio_file(flv2), 216)
}

///|
test "remux: MPEG-TS H.264+Opus to Enhanced FLV keeps packets and PCM" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mkv = ts_opus_test_mkv(312, 216)
  let ts = av_remux_to(mkv, output_format="ts").unwrap()
  let flv = av_remux_to(ts, output_format="flv").unwrap()
  let file = av_flv_open(flv).unwrap()
  let video = file.video.unwrap()
  assert_eq(video.codec, "h264")
  assert_eq(video.width, 64)
  assert_eq(video.height, 48)
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "opus")
  assert_eq(audio.sample_rate, 48000)
  assert_eq(audio.channels, 1)
  assert_eq(audio.priming, 312)
  let head = @libavcodec.opus_parse_head(audio.extradata.unwrap()).unwrap()
  assert_eq(head.pre_skip, 312)
  let out_audio = file.packets.filter(p => p.stream == 1)
  assert_eq(out_audio.length(), 10)
  let mut last_pts = -1L
  for i, p in out_audio {
    assert_eq(p.data, opus_packet, msg="ts flv opus \{i}")
    assert_true(p.pts >= last_pts, msg="ts flv pts \{i}")
    last_pts = p.pts
  }
  let ts_pcm = decode_audio_file(ts)
  assert_eq(ts_pcm.samples()[0].length(), 9072)
  flv_opus_test_check_pcm(ts_pcm, decode_audio_file(flv), 216)
}

///|
test "remux: Enhanced FLV Opus muxer validation and sequence headers" {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(1, 312)
  let mux = flv_av_muxer_new(
    64,
    48,
    avcc,
    sample_rate=48000,
    channels=1,
    audio_codec="opus",
    opus_head=head,
  ).unwrap()
  mux.write_video(b"\x00\x00\x00\x02\x65\x88", 0L, keyframe=true).unwrap()
  mux.write_audio(opus_packet, 0L, duration_ms=20).unwrap()
  let flv = mux.finish()
  let file = av_flv_open(flv).unwrap()
  assert_eq(file.video.unwrap().codec, "h264")
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "opus")
  assert_eq(audio.sample_rate, 48000)
  assert_eq(audio.channels, 1)
  assert_eq(audio.priming, 312)
  assert_eq(audio.extradata.unwrap(), head)
  let audio_packets = file.packets.filter(p => p.stream == 1)
  assert_eq(audio_packets.length(), 1)
  assert_eq(audio_packets[0].data, opus_packet)
  assert_eq(decode_audio_file(flv).samples()[0].length(), 648)
  assert_true(
    flv_av_muxer_new(
      64,
      48,
      avcc,
      sample_rate=48000,
      channels=1,
      audio_codec="opus",
    )
    is Err("EINVAL: invalid FLV parameters"),
  )
  assert_true(
    flv_av_muxer_new(
      64,
      48,
      avcc,
      sample_rate=48000,
      channels=2,
      audio_codec="opus",
      opus_head=head,
    )
    is Err("EINVAL: invalid FLV parameters"),
  )
  assert_true(
    flv_av_muxer_new(
      64,
      48,
      avcc,
      sample_rate=48000,
      channels=1,
      audio_codec="opus",
      opus_head=b"OpusHead\x01\x01\x00\x00",
    )
    is Err("EINVAL: invalid FLV parameters"),
  )
  assert_true(
    flv_av_muxer_new(
      64,
      48,
      avcc,
      sample_rate=48000,
      channels=1,
      audio_codec="flac",
      opus_head=head,
    )
    is Err("EINVAL: invalid FLV parameters"),
  )
}
