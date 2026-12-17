///|
/// FLV to Matroska stream-copy remux tests.

///|
test "remux: FLV H.264+AAC to Matroska keeps samples, tags and decoded PCM" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_remux_to(source, output_format="mkv").unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 2)
  let video = file.video.unwrap()
  let audio = file.audio.unwrap()
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mkv.tracks[0].codec_priv, Some(video.extradata))
  assert_eq(mkv.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(mkv.tracks[1].codec_priv, audio.extradata)
  let mf = MediaFile::open(output)
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[0].width, 160)
  assert_eq(streams[0].height, 120)
  assert_eq(streams[1].sample_rate, audio.sample_rate)
  assert_eq(streams[1].channels, audio.channels)
  let src_video = file.packets.filter(p => p.stream == 0)
  let src_audio = file.packets.filter(p => p.stream == 1)
  let out_video = mkv.packets.filter(p => p.stream_index == 0)
  let out_audio = mkv.packets.filter(p => p.stream_index == 1)
  assert_eq(out_video.length(), src_video.length())
  assert_eq(out_audio.length(), src_audio.length())
  for i, packet in src_video {
    assert_eq(out_video[i].data, packet.data, msg="video data \{i}")
    assert_eq(out_video[i].is_keyframe, packet.keyframe, msg="video key \{i}")
    assert_eq(out_video[i].pts, packet.pts, msg="video pts \{i}")
  }
  for i, packet in src_audio {
    assert_eq(out_audio[i].data, packet.data, msg="audio data \{i}")
    assert_eq(out_audio[i].pts, packet.pts, msg="audio pts \{i}")
  }
  assert_eq(mkv.metadata.length(), file.metadata.length())
  for i, pair in file.metadata {
    assert_eq(mkv.metadata[i].0.to_lower(), pair.0.to_lower(), msg="tag \{i}")
    assert_eq(mkv.metadata[i].1, pair.1, msg="tag value \{i}")
  }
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
test "remux: FLV H.264 B-frames + stereo AAC to Matroska keeps PTS and PCM" {
  let source = flv_ref_bytes(flv_ref_h264_b_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_flv_to_matroska(source).unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 2)
  let src_video = file.packets.filter(p => p.stream == 0)
  let out_video = mkv.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  let mut reordered = false
  for i, packet in src_video {
    assert_eq(out_video[i].data, packet.data, msg="video data \{i}")
    assert_eq(out_video[i].pts, packet.pts, msg="video pts \{i}")
    assert_eq(out_video[i].is_keyframe, packet.keyframe, msg="video key \{i}")
    if i > 0 && packet.pts < src_video[i - 1].pts {
      reordered = true
    }
  }
  assert_true(reordered)
  let audio = file.audio.unwrap()
  assert_eq(audio.channels, 2)
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: FLV HEVC+AAC to Matroska keeps packets and decoded PCM" {
  let source = flv_ref_bytes(flv_ref_hevc_b_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_remux_to(source, output_format="matroska").unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEGH/ISO/HEVC"))
  assert_eq(mkv.tracks[0].codec_priv, Some(file.video.unwrap().extradata))
  let src_video = file.packets.filter(p => p.stream == 0)
  let out_video = mkv.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, packet in src_video {
    assert_eq(out_video[i].data, packet.data, msg="video data \{i}")
    assert_eq(out_video[i].pts, packet.pts, msg="video pts \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: video-only FLV to Matroska and invalid input" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let video = file.video.unwrap()
  let mux = flv_av_muxer_new(160, 120, video.extradata).unwrap()
  let packet = file.packets.filter(p => p.stream == 0)[0]
  mux
  .write_video(packet.data, packet.dts, pts_ms=packet.pts, keyframe=true)
  .unwrap()
  let video_only = mux.finish()
  let output = av_flv_to_matroska(video_only).unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 1)
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mkv.packets.length(), 1)
  assert_eq(mkv.packets[0].data, packet.data)
  assert_eq(mkv.packets[0].pts, packet.pts)
  let mf = MediaFile::open(output)
  assert_eq(mf.streams().length(), 1)
  assert_eq(mf.streams()[0].codec_id, "h264")
  assert_eq(mf.streams()[0].width, 160)
  assert_eq(mf.streams()[0].height, 120)
  assert_eq(av_flv_to_matroska(b"not an flv"), Err("flv: invalid header"))
}

///|
fn flv_test_tag(
  out : Array[Byte],
  tag : Int32,
  timestamp : Int32,
  body : Array[Byte],
) -> Unit {
  out.push(tag.to_byte())
  out.push(((body.length() >> 16) & 0xFF).to_byte())
  out.push(((body.length() >> 8) & 0xFF).to_byte())
  out.push((body.length() & 0xFF).to_byte())
  out.push(((timestamp >> 16) & 0xFF).to_byte())
  out.push(((timestamp >> 8) & 0xFF).to_byte())
  out.push((timestamp & 0xFF).to_byte())
  out.push(((timestamp >> 24) & 0xFF).to_byte())
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x00')
  for b in body {
    out.push(b)
  }
  let size = body.length() + 11
  out.push(((size >> 24) & 0xFF).to_byte())
  out.push(((size >> 16) & 0xFF).to_byte())
  out.push(((size >> 8) & 0xFF).to_byte())
  out.push((size & 0xFF).to_byte())
}

///|
/// Minimal FLV with one H.264 keyframe (from the baseline reference sample)
/// and four MP3 frames, without an onMetaData script tag.
fn flv_test_mp3_file() -> Bytes {
  let real = av_flv_open(flv_ref_bytes(flv_ref_h264_aac)).unwrap()
  let avcc = real.video.unwrap().extradata
  let h264 = real.packets.filter(p => p.stream == 0)[0]
  let frames : Array[Bytes] = []
  for b in ts_mp3_frame_b64 {
    frames.push(@libavutil.av_base64_decode(b, 512).unwrap())
  }
  let out : Array[Byte] = [
    b'F', b'L', b'V', b'\x01', b'\x05', b'\x00', b'\x00', b'\x00', b'\x09',
    b'\x00', b'\x00', b'\x00', b'\x00',
  ]
  let seq : Array[Byte] = [b'\x17', b'\x00', b'\x00', b'\x00', b'\x00']
  for b in avcc {
    seq.push(b)
  }
  flv_test_tag(out, 9, 0, seq)
  let video_body : Array[Byte] = [b'\x17', b'\x01', b'\x00', b'\x00', b'\x00']
  for b in h264.data {
    video_body.push(b)
  }
  flv_test_tag(out, 9, 0, video_body)
  let mut ts = 0
  for frame in frames {
    let body : Array[Byte] = [b'\x2f']
    for b in frame {
      body.push(b)
    }
    flv_test_tag(out, 8, ts, body)
    ts += 26
  }
  Bytes::from_array(out)
}

///|
test "remux: FLV H.264+MP3 to Matroska keeps MP3 frames and PCM" {
  let flv = flv_test_mp3_file()
  let file = av_flv_open(flv).unwrap()
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "mp3")
  let output = av_flv_to_matroska(flv).unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mkv.tracks[1].codec_id, Some("A_MPEG/L3"))
  assert_eq(mkv.tracks[1].codec_priv.unwrap_or(b"").length(), 0)
  let src_audio = file.packets.filter(p => p.stream == 1)
  let out_audio = mkv.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i, packet in src_audio {
    assert_eq(out_audio[i].data, packet.data, msg="audio data \{i}")
    assert_eq(out_audio[i].pts, packet.pts, msg="audio pts \{i}")
  }
  let mf = MediaFile::open(output)
  let streams = mf.streams()
  assert_eq(streams[1].codec_id, "mp3")
  assert_eq(streams[1].sample_rate, audio.sample_rate)
  assert_eq(streams[1].channels, audio.channels)
  mkv_mp4_test_pcm_equal(decode_audio_file(flv), decode_audio_file(output))
}
