///|
// MXF muxer tests against FFmpeg 9.0.3. The reference files come from
// mxf_mux_realdata_wbtest.mbt.

///|
fn mxf_mux_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 400000).unwrap()
}

///|
/// Feed the packets of a reference file through the muxer in file order and
/// require the same bytes.
fn mxf_mux_check(
  data : Bytes,
  width : Int32,
  height : Int32,
  audio~ : (Int32, Int32)?,
  partitions~ : Int32,
) -> Unit raise {
  let demux = av_mxf_open(data).unwrap()
  let video : MxfVideoConfig = {
    width,
    height,
    time_base_num: 1,
    time_base_den: 25,
    limited_range: true,
  }
  let muxer = match audio {
    None => MxfMuxer::new(video).unwrap()
    Some((channels, bits)) =>
      MxfMuxer::new(video, audio=Some({ channels, bits, })).unwrap()
  }
  for packet in demux.packets {
    let payload = demux.packet_data(data, packet).unwrap()
    muxer.write_packet(packet.stream_index, payload).unwrap()
  }
  let out = muxer.finish().unwrap()
  let first = mp3_mux_first_diff(out, data)
  if first >= 0 {
    fail(
      "first difference at \{first}: \{out[first].to_int()} vs \{data[first].to_int()} (sizes \{out.length()} / \{data.length()})",
    )
  }
  assert_eq(out.length(), data.length())
  assert_eq(muxer.writer.partition_count(), partitions)
  let video_packets = demux.packets.filter(p => p.stream_index == 0).length()
  assert_eq(muxer.writer.duration(), video_packets.to_int64())
}

///|
test "mxf muxer: H.264 baseline + pcm_s16le is byte-identical to FFmpeg -bitexact" {
  mxf_mux_check(
    mxf_mux_ref_bytes(mxf_mux_ref_h264be),
    160,
    120,
    audio=Some((2, 16)),
    partitions=1,
  )
}

///|
test "mxf muxer: H.264 with B-frames keeps FFmpeg's index flags" {
  mxf_mux_check(
    mxf_mux_ref_bytes(mxf_mux_ref_h264beb),
    320,
    240,
    audio=Some((2, 16)),
    partitions=1,
  )
}

///|
test "mxf muxer: pcm_s24le audio" {
  mxf_mux_check(
    mxf_mux_ref_bytes(mxf_mux_ref_h24be),
    160,
    120,
    audio=Some((2, 24)),
    partitions=1,
  )
}

///|
test "mxf muxer: video only" {
  mxf_mux_check(
    mxf_mux_ref_bytes(mxf_mux_ref_h264be_v),
    160,
    120,
    audio=None,
    partitions=1,
  )
}

///|
test "mxf muxer: a second body partition opens at frame 275" {
  mxf_mux_check(
    mxf_mux_ref_bytes(mxf_mux_ref_h264be_long),
    64,
    64,
    audio=None,
    partitions=2,
  )
}

///|
test "mxf muxer: the file plays back and invalid setups are rejected" {
  let data = mxf_mux_ref_bytes(mxf_mux_ref_h264be)
  let demux = av_mxf_open(data).unwrap()
  let muxer = MxfMuxer::new(
    {
      width: 160,
      height: 120,
      time_base_num: 1,
      time_base_den: 25,
      limited_range: true,
    },
    audio=Some({ channels: 2, bits: 16, }),
  ).unwrap()
  for packet in demux.packets {
    muxer
    .write_packet(packet.stream_index, demux.packet_data(data, packet).unwrap())
    .unwrap()
  }
  let out = muxer.finish().unwrap()
  assert_true(MediaFile::open(out).duration_seconds() == Some(0.4))
  let audio = decode_audio_file(out)
  // FFmpeg reads the audio of the video's edit units only (0.4 s).
  assert_eq(audio.samples[0].length(), 19200)
  // 1001/24000 is a content package rate; 7 fps is not.
  assert_true(
    MxfMuxer::new({
      width: 160,
      height: 120,
      time_base_num: 1,
      time_base_den: 7,
      limited_range: true,
    })
    is Err("mxf: unsupported frame rate"),
  )
  assert_true(
    MxfMuxer::new(
      {
        width: 160,
        height: 120,
        time_base_num: 1001,
        time_base_den: 24000,
        limited_range: true,
      },
      audio=Some({ channels: 2, bits: 8, }),
    )
    is Err("mxf: 16 or 24 bit audio"),
  )
  let empty = MxfMuxer::new({
    width: 160,
    height: 120,
    time_base_num: 1,
    time_base_den: 25,
    limited_range: true,
  }).unwrap()
  assert_true(empty.finish() is Err("mxf: no video frame written"))
  // Audio for a video-only file.
  let mut count = 0
  for packet in demux.packets {
    if packet.stream_index == 1 {
      assert_true(
        empty.write_packet(1, demux.packet_data(data, packet).unwrap())
        is Err("mxf: no audio stream"),
      )
      count += 1
    }
  }
  assert_eq(count, 10)
}
