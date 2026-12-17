///|
/// FLV in-place stream-copy remux tests.

///|
test "remux: FLV H.264+AAC to FLV keeps samples, tags and decoded streams" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_flv_remux(source).unwrap()
  assert_eq(av_remux_to(source, output_format="flv").unwrap(), output)
  let out = av_flv_open(output).unwrap()
  let video = file.video.unwrap()
  let audio = file.audio.unwrap()
  let ovideo = out.video.unwrap()
  let oaudio = out.audio.unwrap()
  assert_eq(ovideo.codec, "h264")
  assert_eq(ovideo.width, 160)
  assert_eq(ovideo.height, 120)
  assert_eq(ovideo.extradata, video.extradata)
  assert_eq(oaudio.codec, "aac")
  assert_eq(oaudio.extradata, audio.extradata)
  let src_video = file.packets.filter(p => p.stream == 0)
  let out_video = out.packets.filter(p => p.stream == 0)
  assert_eq(out_video.length(), src_video.length())
  for i in 0..<src_video.length() {
    assert_eq(out_video[i].data, src_video[i].data, msg="video \{i}")
    assert_eq(out_video[i].pts, src_video[i].pts, msg="vpts \{i}")
    assert_eq(out_video[i].dts, src_video[i].dts, msg="vdts \{i}")
    assert_eq(out_video[i].keyframe, src_video[i].keyframe, msg="vkey \{i}")
  }
  let src_audio = file.packets.filter(p => p.stream == 1)
  let out_audio = out.packets.filter(p => p.stream == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i in 0..<src_audio.length() {
    assert_eq(out_audio[i].data, src_audio[i].data, msg="audio \{i}")
    assert_eq(out_audio[i].pts, src_audio[i].pts, msg="apts \{i}")
  }
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="frame \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
}

///|
test "remux: audio-only FLV Opus to FLV keeps OpusHead, packets and PCM" {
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
  let flv = av_remux_to(ogg, output_format="flv").unwrap()
  let output = av_flv_remux(flv).unwrap()
  assert_eq(av_remux_to(flv, output_format="flv").unwrap(), output)
  let src_audio = av_flv_audio_open(flv).unwrap()
  let out_audio = av_flv_audio_open(output).unwrap()
  assert_eq(out_audio.codec, "opus")
  assert_eq(out_audio.channels, 1)
  assert_eq(out_audio.priming, 312)
  assert_eq(out_audio.extradata, src_audio.extradata)
  assert_eq(out_audio.packets.length(), 20)
  assert_eq(out_audio.packets.length(), src_audio.packets.length())
  for i in 0..<src_audio.packets.length() {
    let sp = src_audio.packets[i]
    let op = out_audio.packets[i]
    assert_eq(
      output[op.pos:op.pos + op.size].to_owned(),
      packet,
      msg="opus packet \{i}",
    )
    assert_eq(
      flv[sp.pos:sp.pos + sp.size].to_owned(),
      packet,
      msg="source opus packet \{i}",
    )
    assert_eq(op.pts, sp.pts, msg="opus pts \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(flv), decode_audio_file(output))
}

///|
test "remux: video-only FLV H.264 to FLV keeps frames and metadata" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let video = file.video.unwrap()
  let mux = flv_av_muxer_new(160, 120, video.extradata).unwrap()
  for packet in file.packets.filter(p => p.stream == 0) {
    mux.write_video(
      packet.data,
      packet.dts,
      pts_ms=packet.pts,
      keyframe=packet.keyframe,
    )
      .unwrap()
  }
  let vsource = mux.finish()
  let output = av_flv_remux(vsource).unwrap()
  assert_eq(av_remux_to(vsource, output_format="flv").unwrap(), output)
  let src_file = av_flv_open(vsource).unwrap()
  let out_file = av_flv_open(output).unwrap()
  assert_true(out_file.audio is None)
  let ovideo = out_file.video.unwrap()
  assert_eq(ovideo.codec, "h264")
  assert_eq(ovideo.width, 160)
  assert_eq(ovideo.height, 120)
  assert_eq(ovideo.extradata, video.extradata)
  let src_packets = src_file.packets.filter(p => p.stream == 0)
  let out_packets = out_file.packets.filter(p => p.stream == 0)
  assert_eq(out_packets.length(), src_packets.length())
  for i in 0..<src_packets.length() {
    assert_eq(out_packets[i].data, src_packets[i].data, msg="frame \{i}")
    assert_eq(out_packets[i].pts, src_packets[i].pts, msg="pts \{i}")
    assert_eq(out_packets[i].dts, src_packets[i].dts, msg="dts \{i}")
    assert_eq(out_packets[i].keyframe, src_packets[i].keyframe, msg="key \{i}")
  }
  let src_frames = mp4_mkv_test_video_frames(vsource)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="decoded \{i}")
  }
}
