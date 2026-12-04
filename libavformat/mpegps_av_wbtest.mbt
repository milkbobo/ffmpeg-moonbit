///|
// MPEG-PS video tests against FFmpeg 9.0.3. The reference files and tables
// come from mpegps_av_realdata_wbtest.mbt.
//
// The demuxer hands out whole PES packets, while ffprobe runs the H.264
// parser, which splits the SEI NAL units of a picture into packets of their
// own. The video side is therefore compared on the concatenated elementary
// stream, the audio packets row by row.

///|
fn mpegps_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 200000).unwrap()
}

///|
fn mps_concat(parts : Array[Bytes]) -> Bytes {
  let out : Array[Byte] = []
  for p in parts {
    for b in p {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
/// Play a reference file: the audio packets match the ffprobe sizes, the
/// video access units are the leading bytes of FFmpeg's stream copy and one
/// per picture, the decoded frames match FFmpeg's MD5s and sizes (unless
/// `check_md5`, which leaves the picture count) and the audio decodes to the
/// trimmed sample count.
///
/// The PES packets cut the video at pack boundaries, so this is where whole
/// pictures are confirmed. The HEVC case only counts pictures: the project's
/// HEVC decoder returns this x265 stream uncropped (160x128) with different
/// pixels, the same difference §691 saw through FLV.
fn mps_check_playback(
  data : Bytes,
  expected : Array[(Int32, Result[Int64, Unit], Int32, Bool)],
  frame_md5 : Array[String],
  video : Bytes,
  codec~ : String,
  audio_samples~ : Int32,
  check_md5~ : Bool,
) -> Unit raise {
  let mf = MediaFile::open(data)
  let info = mf.streams[0]
  assert_eq(info.codec_id, codec)
  assert_true(info.extradata is Some(_))
  let audio_rows = expected.filter(row => row.0 == 1)
  let video_parts : Array[Bytes] = []
  let mut ai = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      video_parts.push(packet.data)
    } else {
      assert_eq(packet.stream_index, 1)
      assert_eq(packet.data.length(), audio_rows[ai].2, msg="audio packet " +
        "\{ai}")
      ai += 1
    }
  }
  assert_eq(ai, audio_rows.length())
  assert_eq(video_parts.length(), frame_md5.length())
  let stream = mps_concat(video_parts)
  assert_true(stream.length() > 0 && stream.length() <= video.length())
  assert_eq(video[:stream.length()], stream)
  let mf = MediaFile::open(data)
  let dec = VideoDecoder::open(mf.streams[0])
  let md5 : Array[String] = []
  let note = fn(frames : Array[VideoFrame]) -> Unit raise {
    for frame in frames {
      if check_md5 {
        assert_eq(frame.width(), 160)
        assert_eq(frame.height(), 120)
        md5.push(avi_frame_md5(frame))
      } else {
        md5.push("")
      }
    }
  }
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      note(dec.decode(packet))
    }
  }
  note(dec.finish_video())
  assert_eq(md5.length(), frame_md5.length())
  if check_md5 {
    md5.sort()
    let sorted = frame_md5.copy()
    sorted.sort()
    assert_eq(md5, sorted)
  }
  let audio = decode_audio_file(data)
  assert_eq(audio.samples[0].length(), audio_samples)
}

///|
test "mpegps video: H.264 + MP2 plays through MediaFile with FFmpeg's frames" {
  mps_check_playback(
    mpegps_ref_bytes(mpegps_ref_h264_mp2),
    mpegps_ref_h264_mp2_packets,
    mpegps_ref_h264_mp2_frame_md5,
    mpegps_ref_bytes(mpegps_ref_h264_mp2_video),
    codec="h264",
    audio_samples=mpegps_ref_h264_mp2_audio_samples,
    check_md5=true,
  )
}

///|
test "mpegps video: H.264 B-frames + AC-3 VOB plays through MediaFile" {
  mps_check_playback(
    mpegps_ref_bytes(mpegps_ref_h264b_ac3),
    mpegps_ref_h264b_ac3_packets,
    mpegps_ref_h264b_ac3_frame_md5,
    mpegps_ref_bytes(mpegps_ref_h264b_ac3_video),
    codec="h264",
    audio_samples=mpegps_ref_h264b_ac3_audio_samples,
    check_md5=true,
  )
}

///|
test "mpegps video: HEVC + MP2 plays through MediaFile" {
  mps_check_playback(
    mpegps_ref_bytes(mpegps_ref_hevc_mp2),
    mpegps_ref_hevc_mp2_packets,
    mpegps_ref_hevc_mp2_frame_md5,
    mpegps_ref_bytes(mpegps_ref_hevc_mp2_video),
    codec="hevc",
    audio_samples=mpegps_ref_hevc_mp2_audio_samples,
    check_md5=false,
  )
}

///|
/// Remux the PES packets of a reference file with `MpegPsMuxer` and read the
/// file back: every payload, PTS and DTS of the source survives.
fn mps_check_remux(
  source : Bytes,
  codec : String,
  audio : MpegPsStreamConfig,
) -> Unit raise {
  let src = av_mpegps_open(source).unwrap()
  assert_eq(src.streams.length(), 2)
  let mux = MpegPsMuxer::new(
    [audio],
    video=Some(MpegPsVideoConfig::new(codec, bit_rate=100000)),
  ).unwrap()
  for pkt in src.packets {
    let payload = src.packet_data(source, pkt).unwrap()
    let pts = if pkt.pts == av_nopts_value { -1L } else { pkt.pts }
    let dts = if pkt.dts == av_nopts_value { -1L } else { pkt.dts }
    mux.write_packet(pkt.stream_index, payload, pts~, dts~).unwrap()
  }
  let out = mux.finish()
  // The first pack is followed by the system header: one video stream (bound
  // scale 1, 230 KB) and one audio stream (bound scale 0, 4 KB). FFmpeg's
  // mpegenc gives H.264 the stream id 0x1E2; the muxer keeps it.
  let vid = if codec == "h264" { 0x1E2 } else { 0x1E0 }
  assert_eq(src.streams[0].id, vid)
  assert_eq(out[14:18], b"\x00\x00\x01\xbb")
  assert_eq(out[18].to_int() * 256 + out[19].to_int(), 12)
  assert_eq(out[23].to_int() >> 2, 1)
  assert_eq(out[24].to_int() & 0x1F, 1)
  assert_eq(out[25], b'\xff')
  assert_eq(out[26:29], Bytes::from_array([vid.to_byte(), 0xE0, 0xE6]))
  // 0xC0 for MPEG audio, 0xBD with the sub-stream header for AC-3.
  let aid = if audio.codec == "ac3" { 0xBD } else { 0xC0 }
  assert_eq(out[29:32], Bytes::from_array([aid.to_byte(), 0xC0, 0x20]))
  let demux = av_mpegps_open(out).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, codec)
  assert_eq(demux.streams[1].codec, audio.codec)
  assert_eq(demux.packets.length(), src.packets.length())
  for i, packet in demux.packets {
    let want = src.packets[i]
    assert_eq(packet.stream_index, want.stream_index)
    assert_eq(packet.pts, want.pts, msg="pts \{i}")
    assert_eq(packet.dts, want.dts, msg="dts \{i}")
    assert_eq(
      demux.packet_data(out, packet).unwrap(),
      src.packet_data(source, want).unwrap(),
      msg="packet \{i}"
    )
  }
  // The remuxed file decodes to the same number of pictures.
  let mf = MediaFile::open(out)
  let dec = VideoDecoder::open(mf.streams[0])
  let mut frames = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      frames += dec.decode(packet).length()
    }
  }
  frames += dec.finish_video().length()
  let mf = MediaFile::open(source)
  let ref_dec = VideoDecoder::open(mf.streams[0])
  let mut want = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      want += ref_dec.decode(packet).length()
    }
  }
  want += ref_dec.finish_video().length()
  assert_eq(frames, want)
}

///|
test "mpegps video: H.264 + MP2 remux round-trips" {
  mps_check_remux(
    mpegps_ref_bytes(mpegps_ref_h264_mp2),
    "h264",
    MpegPsStreamConfig::new("mp2", 44100, 2),
  )
}

///|
test "mpegps video: H.264 B-frames + AC-3 VOB remux round-trips" {
  mps_check_remux(
    mpegps_ref_bytes(mpegps_ref_h264b_ac3),
    "h264",
    MpegPsStreamConfig::new("ac3", 44100, 2),
  )
}

///|
test "mpegps video: HEVC + MP2 remux round-trips" {
  mps_check_remux(
    mpegps_ref_bytes(mpegps_ref_hevc_mp2),
    "hevc",
    MpegPsStreamConfig::new("mp2", 44100, 2),
  )
}

///|
test "mpegps video: the muxer rejects unsupported video codecs" {
  let cfg = MpegPsStreamConfig::new("mp2", 44100, 2)
  let bad = MpegPsVideoConfig::new("mjpeg")
  assert_true(
    MpegPsMuxer::new([cfg], video=Some(bad))
    is Err("mpegps mux: unsupported video codec 'mjpeg'"),
  )
  assert_true(
    MpegPsMuxer::new([]) is Err("mpegps mux: expected 1..32 audio streams"),
  )
  // A video-only file is allowed.
  let ok = MpegPsVideoConfig::new("mpeg2video")
  assert_true(MpegPsMuxer::new([], video=Some(ok)) is Ok(_))
}
