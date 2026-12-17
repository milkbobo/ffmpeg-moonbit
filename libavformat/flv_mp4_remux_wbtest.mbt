///|
/// FLV to MP4 stream-copy remux tests.

///|
fn flv_mp4_test_packets_equal(
  output : Bytes,
  track : Mp4Track,
  packets : Array[FlvPacket],
) -> Unit raise {
  assert_eq(track.samples.length(), packets.length())
  for i, sample in track.samples {
    let start = sample.offset.to_int()
    let payload = output[start:start + sample.size.reinterpret_as_int()].to_owned()
    assert_eq(payload, packets[i].data, msg="payload \{i}")
  }
}

///|
test "remux: FLV H.264+AAC to MP4 keeps samples, tags and decoded PCM" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_remux_to(source, output_format="mp4").unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  let video = file.video.unwrap()
  let audio = file.audio.unwrap()
  assert_eq(movie.tracks[0].codec, "avc1")
  assert_eq(movie.tracks[0].width, 160)
  assert_eq(movie.tracks[0].height, 120)
  assert_eq(movie.tracks[0].extradata.unwrap(), video.extradata)
  assert_eq(movie.tracks[1].codec, "mp4a")
  assert_eq(movie.tracks[1].sample_rate, 44100U)
  assert_eq(movie.tracks[1].channels, 1U)
  assert_eq(movie.tracks[1].extradata.unwrap(), audio.extradata.unwrap())
  let video_packets = file.packets.filter(p => p.stream == 0)
  let audio_packets = file.packets.filter(p => p.stream == 1)
  flv_mp4_test_packets_equal(output, movie.tracks[0], video_packets)
  flv_mp4_test_packets_equal(output, movie.tracks[1], audio_packets)
  assert_true(mkv_mp4_test_has_tag(movie.metadata, "encoder", "Lavf63.1.102"))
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
test "remux: FLV H.264 B-frames + stereo AAC to MP4 keeps CTS and PCM" {
  let source = flv_ref_bytes(flv_ref_h264_b_aac)
  let output = av_flv_to_mp4(source).unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  assert_eq(movie.tracks[0].codec, "avc1")
  assert_eq(movie.tracks[1].codec, "mp4a")
  assert_eq(movie.tracks[1].channels, 2U)
  let mut reordered = false
  for sample in movie.tracks[0].samples {
    if sample.pts != sample.dts {
      reordered = true
    }
  }
  assert_true(reordered)
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: FLV HEVC+AAC to MP4 keeps packets and PCM" {
  let source = flv_ref_bytes(flv_ref_hevc_b_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_remux_to(source, output_format="m4v").unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  assert_eq(movie.tracks[0].codec, "hvc1")
  assert_eq(movie.tracks[0].extradata.unwrap(), file.video.unwrap().extradata)
  assert_eq(movie.tracks[1].codec, "mp4a")
  assert_eq(movie.tracks[1].channels, 2U)
  flv_mp4_test_packets_equal(
    output,
    movie.tracks[0],
    file.packets.filter(p => p.stream == 0),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: FLV without audio writes a video-only MP4" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let video = file.video.unwrap()
  let mux = flv_av_muxer_new(160, 120, video.extradata).unwrap()
  let packet = file.packets.filter(p => p.stream == 0)[0]
  mux.write_video(packet.data, packet.dts, pts_ms=packet.pts, keyframe=true)
    .unwrap()
  let video_only = mux.finish()
  let output = av_flv_to_mp4(video_only).unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(mp4_remux_video_codec(movie.tracks[0]), "h264")
  assert_eq(movie.tracks[0].width, 160)
  assert_eq(movie.tracks[0].height, 120)
  assert_eq(movie.tracks[0].extradata.unwrap(), video.extradata)
  assert_eq(movie.tracks[0].samples.length(), 1)
  assert_eq(
    mp4_remux_sample(output, movie.tracks[0].samples[0]).unwrap(),
    packet.data,
  )
  assert_eq(
    av_flv_to_mp4(b"not an flv"),
    Err("flv: invalid header"),
  )
}
