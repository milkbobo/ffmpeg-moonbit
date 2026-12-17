///|
/// FLV to MPEG-TS stream-copy remux tests.

///|
test "remux: FLV H.264+AAC to MPEG-TS keeps samples, PTS and decoded streams" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_remux_to(source, output_format="ts").unwrap()
  assert_eq(av_remux_to(source, output_format="mpegts").unwrap(), output)
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "h264")
  assert_eq(demux.streams[0].stream_type, 0x1B)
  assert_eq(demux.streams[1].codec, "aac")
  assert_eq(demux.streams[1].stream_type, 0x0F)
  let src_video = file.packets.filter(p => p.stream == 0)
  let src_audio = file.packets.filter(p => p.stream == 1)
  let out_video = demux.packets.filter(p => p.stream_index == 0)
  let out_audio = demux.packets.filter(p => p.stream_index == 1)
  assert_eq(out_video.length(), src_video.length())
  assert_eq(out_audio.length(), src_audio.length())
  let offset = 126000L
  for i, packet in src_video {
    assert_eq(
      out_video[i].pts,
      packet.pts * 90L + offset,
      msg="video pts \{i}",
    )
    assert_eq(
      out_video[i].dts,
      packet.dts * 90L + offset,
      msg="video dts \{i}",
    )
  }
  for i, packet in src_audio {
    assert_eq(
      out_audio[i].pts,
      packet.pts * 90L + offset,
      msg="audio pts \{i}",
    )
  }
  // Annex B start code and ADTS sync word.
  let first_video = out_video[0].payload
  assert_true(
    first_video.length() >= 3 &&
    first_video[0].to_int() == 0 &&
    first_video[1].to_int() == 0 &&
    first_video[2].to_int() == 1,
  )
  let first_audio = out_audio[0].payload
  assert_true(
    first_audio.length() >= 2 &&
    first_audio[0].to_int() == 0xFF &&
    (first_audio[1].to_int() & 0xF0) == 0xF0,
  )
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
test "remux: FLV H.264 B-frames + stereo AAC to MPEG-TS keeps PTS/DTS and PCM" {
  let source = flv_ref_bytes(flv_ref_h264_b_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_flv_to_mpegts(source).unwrap()
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 2)
  let src_video = file.packets.filter(p => p.stream == 0)
  let out_video = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  let mut earliest = src_video[0].dts * 90L
  let audio_packets = file.packets.filter(p => p.stream == 1)
  let astart = audio_packets[0].pts * 90L
  if astart < earliest {
    earliest = astart
  }
  let offset = 126000L - earliest
  let mut reordered = false
  for i, packet in src_video {
    assert_eq(
      out_video[i].pts,
      packet.pts * 90L + offset,
      msg="video pts \{i}",
    )
    assert_eq(
      out_video[i].dts,
      packet.dts * 90L + offset,
      msg="video dts \{i}",
    )
    if packet.pts != packet.dts {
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
test "remux: FLV HEVC+AAC to MPEG-TS keeps Annex B samples and decoded streams" {
  let source = flv_ref_bytes(flv_ref_hevc_b_aac)
  let file = av_flv_open(source).unwrap()
  let output = av_remux_to(source, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "hevc")
  assert_eq(demux.streams[0].stream_type, 0x24)
  assert_eq(demux.streams[1].codec, "aac")
  let src_video = file.packets.filter(p => p.stream == 0)
  let out_video = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  let first = out_video[0].payload
  assert_true(
    first.length() >= 3 &&
    first[0].to_int() == 0 &&
    first[1].to_int() == 0 &&
    first[2].to_int() == 1,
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
test "remux: video-only and MP3 FLV to MPEG-TS and invalid input" {
  let source = flv_ref_bytes(flv_ref_h264_aac)
  let file = av_flv_open(source).unwrap()
  let video = file.video.unwrap()
  let mux = flv_av_muxer_new(160, 120, video.extradata).unwrap()
  let packet = file.packets.filter(p => p.stream == 0)[0]
  mux
  .write_video(packet.data, packet.dts, pts_ms=packet.pts, keyframe=true)
  .unwrap()
  let video_only = mux.finish()
  let out_only = av_flv_to_mpegts(video_only).unwrap()
  let demux = av_mpegts_open(out_only).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "h264")
  assert_eq(demux.packets.length(), 1)
  assert_eq(demux.packets[0].pts, 126000L)
  assert_eq(mp4_mkv_test_video_frames(out_only).length(), 1)

  let flv = flv_test_mp3_file()
  let mp3_file = av_flv_open(flv).unwrap()
  let mp3_output = av_remux_to(flv, output_format="ts").unwrap()
  let mp3_demux = av_mpegts_open(mp3_output).unwrap()
  assert_eq(mp3_demux.streams.length(), 2)
  assert_eq(mp3_demux.streams[0].codec, "h264")
  assert_eq(mp3_demux.streams[1].codec, "mp3")
  assert_eq(mp3_demux.streams[1].stream_type, 0x03)
  let src_audio = mp3_file.packets.filter(p => p.stream == 1)
  let out_audio = mp3_demux.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i, p in src_audio {
    assert_eq(out_audio[i].payload, p.data, msg="mp3 frame \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(flv), decode_audio_file(mp3_output))
  assert_eq(av_flv_to_mpegts(b"not an flv"), Err("flv: invalid header"))
}
