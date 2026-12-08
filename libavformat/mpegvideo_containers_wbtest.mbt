///|
/// Start a sequence header across a packet boundary and put two pictures
/// in the same packet. Keep the remaining packets intact.
fn mpegvideo_mixed_chunks() -> Array[Bytes] raise {
  let ts = @libavutil.av_base64_decode(m12p_ts_m2, 4000000).unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  let pictures = demux.packets
    .filter(packet => demux.streams[packet.stream_index].codec == "mpeg2video")
    .map(packet => packet.payload)
  let combined = pictures[0] + pictures[1] + pictures[2]
  let chunks = [combined[:2].to_owned(), combined[2:].to_owned()]
  for i in 3..<pictures.length() {
    chunks.push(pictures[i])
  }
  chunks
}

///|
fn mpegvideo_check_reframed(
  media : MediaFile,
  first_pts : Int64,
  second_pts : Int64,
  third_pts : Int64,
) -> Unit raise {
  let stream = media.streams()[0]
  assert_eq(stream.codec_id, "mpeg2video")
  assert_eq((stream.width, stream.height), (160, 120))
  let decoder = VideoDecoder::open(stream)
  let hashes = []
  let timestamps = []
  while media.next_packet() is Some(packet) {
    if packet.stream_index != stream.index {
      continue
    }
    if timestamps.is_empty() {
      assert_true(packet.keyframe)
    }
    timestamps.push(packet.pts)
    for frame in decoder.decode(packet) {
      hashes.push(m12p_frame_md5(frame))
    }
  }
  for frame in decoder.finish_video() {
    hashes.push(m12p_frame_md5(frame))
  }
  assert_eq(timestamps.length(), m12p_ts_m2_md5.length())
  assert_eq(timestamps[:4].to_owned(), [
    first_pts, second_pts, av_nopts_value, third_pts,
  ])
  assert_eq(hashes, m12p_ts_m2_md5)
}

///|
test "MPEG-2 AVI: AVI chunk boundaries can fall inside pictures" {
  let audio = AviAudioStreamConfig::new("pcm_s16le", 48000, 1)
  let video = AviVideoStreamConfig::new(avi_mux_tag("mpg2"), 160, 120)
  let mux = AviMuxer::new([audio], video=Some(video)).unwrap()
  for chunk in mpegvideo_mixed_chunks() {
    mux.write_packet(0, chunk).unwrap()
  }
  mux.write_packet(1, b"\x00\x00").unwrap()
  let media = MediaFile::open(mux.finish())
  assert_eq(media.format_name(), "avi")
  mpegvideo_check_reframed(media, 0L, 1L, 2L)
}

///|
test "MPEG-2 TS: PES packets can split or contain multiple pictures" {
  let mux = ts_muxer_new(video_stream_type=0x02, audio=false)
  for i, chunk in mpegvideo_mixed_chunks() {
    mux.write_video(90000L + i.to_int64() * 3600L, chunk)
  }
  let ts = mux.finish()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.packets[0].payload.length(), 2)
  let media = MediaFile::open(ts)
  assert_eq(media.format_name(), "mpegts")
  mpegvideo_check_reframed(media, 90000L, 93600L, 97200L)
  assert_true(media.seek(1.0))
  guard media.next_packet() is Some(first) else { fail("missing seek packet") }
  assert_true(first.keyframe)
  assert_eq(first.pts, 90000L)
}

///|
// FFmpeg n9.0.3: -f lavfi -i color=blue:s=32x32:r=30000/1001 -frames:v 4
// -c:v mpeg2video -bf 2 -fflags +bitexact -flags:v +bitexact -f mxf
let mpegvideo_mxf_fixture : Bytes = b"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"

///|
test "MPEG-2 MXF: MPEG2VideoDescriptor resolves frame-wrapped OP1a essence" {
  let compressed = @libavutil.av_base64_decode(mpegvideo_mxf_fixture, 4096).unwrap()
  let mxf = @libavcodec.inflate_zlib(compressed, 10809).unwrap()
  let media = MediaFile::open(mxf)
  assert_eq(media.format_name(), "mxf")
  let stream = media.streams()[0]
  assert_eq(stream.codec_id, "mpeg2video")
  assert_eq((stream.width, stream.height), (32, 32))
  assert_eq(media.stream_timebase(0), Some((30000.0 / 1001.0, 0.0)))
  let dec = VideoDecoder::open(stream)
  let packets = []
  let hashes = []
  while media.next_packet() is Some(packet) {
    packets.push((packet.pts, packet.data.length(), packet.keyframe))
    for frame in dec.decode(packet) {
      hashes.push(m12p_frame_md5(frame))
    }
  }
  for frame in dec.finish_video() {
    hashes.push(m12p_frame_md5(frame))
  }
  assert_eq(packets, [
    (0L, 79, true),
    (3L, 32, false),
    (1L, 32, false),
    (2L, 32, false),
  ])
  assert_eq(hashes, Array::make(4, "527cc2423ea82fea1b80e7724e8cc0c7"))
}
