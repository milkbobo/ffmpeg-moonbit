///|
/// Enhanced FLV to WebM stream-copy remux tests.

///|
fn flv_webm_push_double(out : Array[Byte], value : Double) -> Unit {
  let bits = value.reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    out.push(((bits >> (8 * (7 - i))) & 0xFFUL).to_byte())
  }
}

///|
fn flv_webm_test_meta_body(width : Int32, height : Int32) -> Array[Byte] {
  let body : Array[Byte] = [b'\x02', b'\x00', b'\x0a']
  for b in b"onMetaData" {
    body.push(b)
  }
  body.push(b'\x08')
  for _ in 0..<4 {
    body.push(b'\x00')
  }
  body[body.length() - 1] = b'\x02' // two entries
  body.push(b'\x00')
  body.push(b'\x05')
  for b in b"width" {
    body.push(b)
  }
  body.push(b'\x00')
  flv_webm_push_double(body, width.to_double())
  body.push(b'\x00')
  body.push(b'\x06')
  for b in b"height" {
    body.push(b)
  }
  body.push(b'\x00')
  flv_webm_push_double(body, height.to_double())
  body.push(b'\x00')
  body.push(b'\x00')
  body.push(b'\x09')
  body
}

///|
fn flv_webm_test_new_file() -> Array[Byte] {
  [
    b'F', b'L', b'V', b'\x01', b'\x05', b'\x00', b'\x00', b'\x00', b'\x09',
    b'\x00', b'\x00', b'\x00', b'\x00',
  ]
}

///|
fn flv_webm_video_body(
  flags : Int32,
  fourcc : Bytes,
  payload : Bytes,
) -> Array[Byte] {
  let body : Array[Byte] = [flags.to_byte()]
  for b in fourcc {
    body.push(b)
  }
  for b in payload {
    body.push(b)
  }
  body
}

///|
fn flv_webm_enhanced_audio_body(
  kind : Int32,
  fourcc : Bytes,
  payload : Bytes,
) -> Array[Byte] {
  let body : Array[Byte] = [(0x90 | kind).to_byte()]
  for b in fourcc {
    body.push(b)
  }
  for b in payload {
    body.push(b)
  }
  body
}

///|
test "remux: Enhanced FLV AV1+Opus to WebM keeps av1C, pre-skip and decoded streams" {
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(1, 312)
  let out = flv_webm_test_new_file()
  flv_test_tag(out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(out, 9, 0, flv_webm_video_body(0x90, b"av01", av1c))
  for i, frame in frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(out, 9, i * 100, flv_webm_video_body(flags, b"av01", frame))
  }
  flv_test_tag(out, 8, 0, flv_webm_enhanced_audio_body(0, b"Opus", head))
  for i in 0..<5 {
    flv_test_tag(
      out,
      8,
      i * 20,
      flv_webm_enhanced_audio_body(1, b"Opus", opus_packet),
    )
  }
  let flv = Bytes::from_array(out)
  let parsed = av_flv_open(flv).unwrap()
  let video_in = parsed.video.unwrap()
  assert_eq(video_in.codec, "av1")
  assert_eq(video_in.width, 64)
  assert_eq(video_in.height, 48)
  assert_eq(video_in.extradata, av1c)
  let audio_in = parsed.audio.unwrap()
  assert_eq(audio_in.codec, "opus")
  assert_eq(audio_in.channels, 1)
  assert_eq(audio_in.priming, 312)
  let webm = av_remux_to(flv, output_format="webm").unwrap()
  let mkv = av_matroska_open(webm).unwrap()
  assert_true(mkv.is_webm)
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(mkv.tracks[0].codec_priv, Some(av1c))
  assert_eq(mkv.tracks[1].codec_id, Some("A_OPUS"))
  let head_out = opus_head_parse(mkv.tracks[1].codec_priv.unwrap()).unwrap()
  assert_eq(head_out.0, 1)
  assert_eq(head_out.1, 312)
  assert_eq(mkv.tracks[1].seek_preroll, 80000000UL)
  assert_true(mkv.tracks[1].codec_delay > 0UL)
  let video = mkv.packets.filter(p => p.stream_index == 0)
  let audio = mkv.packets.filter(p => p.stream_index == 1)
  assert_eq(video.length(), frames.length())
  assert_eq(audio.length(), 5)
  for i, frame in frames {
    assert_eq(video[i].data, frame, msg="av1 data \{i}")
    assert_eq(video[i].pts, i.to_int64() * 100L, msg="av1 pts \{i}")
    assert_eq(video[i].is_keyframe, i == 0, msg="av1 key \{i}")
  }
  for i, p in audio {
    assert_eq(p.data, opus_packet, msg="opus data \{i}")
    assert_eq(p.pts, i.to_int64() * 20L, msg="opus pts \{i}")
  }
  let src_frames = mp4_mkv_test_video_frames(flv)
  let out_frames = mp4_mkv_test_video_frames(webm)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="av1 frame \{i}")
  }
  let src_pcm = decode_audio_file(flv)
  let out_pcm = decode_audio_file(webm)
  assert_eq(out_pcm.samples()[0].length(), 5 * 960 - 312)
  ogg_mkv_test_audio_equal(src_pcm, out_pcm)
}

///|
test "remux: Enhanced FLV VP9+Opus and video-only AV1 to WebM" {
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(2, 312)
  let out = flv_webm_test_new_file()
  flv_test_tag(out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(out, 9, 0, flv_webm_video_body(0x90, b"vp09", vpcc))
  for i, frame in frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(out, 9, i * 100, flv_webm_video_body(flags, b"vp09", frame))
  }
  flv_test_tag(out, 8, 0, flv_webm_enhanced_audio_body(0, b"Opus", head))
  for i in 0..<5 {
    flv_test_tag(
      out,
      8,
      i * 20,
      flv_webm_enhanced_audio_body(1, b"Opus", opus_packet),
    )
  }
  let flv = Bytes::from_array(out)
  let webm = av_flv_to_webm(flv).unwrap()
  let mkv = av_matroska_open(webm).unwrap()
  assert_true(mkv.is_webm)
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(mkv.tracks[0].codec_priv.unwrap_or(b"").length(), 0)
  assert_eq(mkv.tracks[1].codec_id, Some("A_OPUS"))
  let head_out = opus_head_parse(mkv.tracks[1].codec_priv.unwrap()).unwrap()
  assert_eq(head_out.0, 2)
  assert_eq(head_out.1, 312)
  let video = mkv.packets.filter(p => p.stream_index == 0)
  assert_eq(video.length(), frames.length())
  for i, frame in frames {
    assert_eq(video[i].data, frame, msg="vp9 data \{i}")
    assert_eq(video[i].pts, i.to_int64() * 100L, msg="vp9 pts \{i}")
  }
  let src_frames = mp4_mkv_test_video_frames(flv)
  let out_frames = mp4_mkv_test_video_frames(webm)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="vp9 frame \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(flv), decode_audio_file(webm))

  // Video-only AV1 Enhanced FLV uses the video-only muxer.
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    av1_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let vout = flv_webm_test_new_file()
  flv_test_tag(vout, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(vout, 9, 0, flv_webm_video_body(0x90, b"av01", av1c))
  for i, frame in av1_frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(vout, 9, i * 100, flv_webm_video_body(flags, b"av01", frame))
  }
  let vflv = Bytes::from_array(vout)
  let vwebm = av_flv_to_webm(vflv).unwrap()
  let vmkv = av_matroska_open(vwebm).unwrap()
  assert_true(vmkv.is_webm)
  assert_eq(vmkv.tracks.length(), 1)
  assert_eq(vmkv.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(vmkv.tracks[0].codec_priv, Some(av1c))
  assert_eq(vmkv.packets.length(), av1_frames.length())
  for i, frame in av1_frames {
    assert_eq(vmkv.packets[i].data, frame, msg="av1 plain data \{i}")
    assert_eq(vmkv.packets[i].pts, i.to_int64() * 100L)
  }
  let vsrc = mp4_mkv_test_video_frames(vflv)
  let vout_frames = mp4_mkv_test_video_frames(vwebm)
  assert_eq(vout_frames.length(), vsrc.length())
  for i, frame in vsrc {
    assert_eq(vout_frames[i], frame, msg="av1 plain frame \{i}")
  }
}

///|
test "remux: FLV to WebM rejects unsupported codecs and non-FLV input" {
  assert_eq(
    av_flv_to_webm(flv_ref_bytes(flv_ref_h264_aac)),
    Err("remux: WebM supports only VP9 and AV1 video, found h264"),
  )
  // Enhanced FLV AV1 + AAC audio is rejected on the audio codec.
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let frame = @libavutil.av_base64_decode(
    mp4_av1_real_frames_b64[0],
    4096,
  ).unwrap()
  let out = flv_webm_test_new_file()
  flv_test_tag(out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(out, 9, 0, flv_webm_video_body(0x90, b"av01", av1c))
  flv_test_tag(out, 9, 0, flv_webm_video_body(0x91, b"av01", frame))
  flv_test_tag(out, 8, 0, flv_webm_enhanced_audio_body(0, b"mp4a", b"\x12\x08"))
  flv_test_tag(out, 8, 0, flv_webm_enhanced_audio_body(1, b"mp4a", b"\x21"))
  assert_eq(
    av_flv_to_webm(Bytes::from_array(out)),
    Err("remux: WebM supports only Opus audio, found aac"),
  )
  assert_eq(av_flv_to_webm(b"not an flv"), Err("flv: invalid header"))
}
