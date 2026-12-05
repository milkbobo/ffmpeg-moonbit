///|
/// ASF video muxer regressions using the FFmpeg 9.0.3 WMV fixtures.

///|
fn asf_vm_config(track : AsfTrack) -> AsfVideoStreamConfig {
  AsfVideoStreamConfig::new(
    codec_tag=avi_fourcc_str(track.codec_tag),
    codec_name=track.codec,
    width=track.width,
    height=track.height,
    bits_per_sample=24,
    extradata=track.extradata,
  )
}

///|
fn asf_vm_duration(packets : Array[AsfPacket], index : Int32, fallback : Int64) -> Int64 {
  let packet = packets[index]
  let mut i = index + 1
  while i < packets.length() {
    if packets[i].stream_index == packet.stream_index {
      return packets[i].pts - packet.pts
    }
    i += 1
  }
  fallback
}

///|
test "asf video muxer: H.264 video-only remux preserves packets and index" {
  let reference = asf_ref_bytes(asf_ref_h264_solo)
  let source = av_asf_open(reference).unwrap()
  let track = source.tracks[0]
  let mux = AsfMuxer::new_video(video=asf_vm_config(track)).unwrap()
  for i, packet in source.packets {
    mux.write_video_packet(
      packet.data,
      packet.pts,
      asf_vm_duration(source.packets, i, 40L),
      keyframe=packet.is_keyframe,
    ).unwrap()
  }
  let output = mux.finish()
  let reread = av_asf_open(output).unwrap()
  assert_eq(reread.tracks.length(), 1)
  assert_eq(reread.tracks[0].codec, "h264")
  assert_eq(reread.tracks[0].width, 160)
  assert_eq(reread.tracks[0].height, 120)
  assert_eq(reread.tracks[0].extradata, track.extradata)
  assert_eq(reread.packets.length(), source.packets.length())
  for i, packet in reread.packets {
    assert_eq(packet.data, source.packets[i].data)
    assert_eq(packet.pts, source.packets[i].pts)
    assert_eq(packet.is_keyframe, source.packets[i].is_keyframe)
  }
  assert_eq(reread.play_duration, source.play_duration)
}

///|
test "asf video muxer: H.264+WMA and MJPEG+WMA remux preserve both streams" {
  for reference in [asf_ref_h264_wma, asf_ref_mjpg_wma] {
    let source = av_asf_open(asf_ref_bytes(reference)).unwrap()
    let video = source.tracks[0]
    let audio = source.tracks[1]
    let mux = AsfMuxer::new(
      sample_rate=audio.sample_rate,
      channels=audio.channels,
      bit_rate=audio.bit_rate,
      block_align=audio.block_align,
      codec_tag=audio.codec_tag,
      codec_name=audio.codec,
      extradata=audio.extradata,
      video=Some(asf_vm_config(video)),
    ).unwrap()
    for i, packet in source.packets {
      let duration = asf_vm_duration(source.packets, i, if packet.stream_index == 0 { 40L } else { 46L })
      if packet.stream_index == 0 {
        mux.write_video_packet(
          packet.data, packet.pts, duration, keyframe=packet.is_keyframe,
        ).unwrap()
      } else {
        mux.write_packet(packet.data, packet.pts, duration).unwrap()
      }
    }
    let reread = av_asf_open(mux.finish()).unwrap()
    assert_eq(reread.tracks.length(), 2)
    assert_eq(reread.tracks[0].codec, video.codec)
    assert_eq(reread.tracks[0].codec_tag, video.codec_tag)
    assert_eq(reread.tracks[0].extradata, video.extradata)
    assert_eq(reread.tracks[1].codec, audio.codec)
    assert_eq(reread.tracks[1].extradata, audio.extradata)
    assert_eq(reread.packets.length(), source.packets.length())
    for i, packet in reread.packets {
      assert_eq(packet.data, source.packets[i].data)
      assert_eq(packet.pts, source.packets[i].pts)
      if packet.stream_index == 0 {
        assert_eq(packet.is_keyframe, source.packets[i].is_keyframe)
      }
    }
  }
}

///|
test "asf video muxer: rejects missing streams and invalid parameters" {
  let track = av_asf_open(asf_ref_bytes(asf_ref_h264_solo)).unwrap().tracks[0]
  let mux = AsfMuxer::new_video(video=asf_vm_config(track)).unwrap()
  assert_true(mux.write_packet(b"audio", 0L, 40L) is Err(_))
  assert_true(AsfMuxer::new_video(video=AsfVideoStreamConfig::new(
    codec_tag="H264", codec_name="h264", width=0, height=120,
  )) is Err(_))
}
