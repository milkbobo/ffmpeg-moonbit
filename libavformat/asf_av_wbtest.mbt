///|
// ASF/WMV video tests against FFmpeg 9.0.3. The reference files and tables
// come from asf_av_realdata_wbtest.mbt.

///|
fn asf_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 200000).unwrap()
}

///|
/// Demux and play a reference file: the stream table matches `ffprobe`,
/// every packet matches its ffprobe row (stream, dts, size, key frame), the
/// decoded video frames match FFmpeg's MD5s as a set (the decoder emits
/// display order) and the audio decodes.  `frame_md5` is `None` for a codec
/// without a ported decoder.
fn asf_check_playback(
  data : Bytes,
  video_codec : String,
  video_tag : String,
  streams : Int32,
  expected : Array[(Int32, Int64, Int32, Bool)],
  frame_md5 : Array[String]?,
  duration : Double,
) -> Unit raise {
  let demux = av_asf_open(data).unwrap()
  assert_eq(demux.tracks.length(), streams)
  let video = demux.tracks[0]
  assert_false(video.is_audio)
  assert_eq(video.codec, video_codec)
  assert_eq(video.width, 160)
  assert_eq(video.height, 120)
  assert_eq(avi_fourcc_str(video.codec_tag), video_tag)
  assert_eq(demux.play_duration, (duration * 1000.0).to_int64())
  let mf = MediaFile::open(data)
  assert_eq(MediaFile::open(data).duration_seconds(), Some(duration))
  assert_eq(mf.streams.length(), streams)
  assert_true(mf.streams[0].media_type == Video)
  assert_eq(mf.streams[0].codec_id, video_codec)
  assert_eq(mf.streams[0].width, 160)
  assert_eq(mf.streams[0].height, 120)
  let got : Array[(Int32, Int64, Int32, Bool)] = []
  while mf.next_packet() is Some(packet) {
    got.push(
      (packet.stream_index, packet.pts, packet.data.length(), packet.keyframe),
    )
  }
  // ffprobe lists video packets after its parser's one-frame delay: compare
  // by stream, then time.
  let sort_rows : (Array[(Int32, Int64, Int32, Bool)]) -> Unit = rows => {
    rows.sort_by(fn(a, b) {
      if a.0 != b.0 {
        a.0.compare(b.0)
      } else {
        a.1.compare(b.1)
      }
    })
  }
  sort_rows(got)
  sort_rows(expected)
  for i, row in expected {
    assert_eq(got[i], row, msg="packet \{i}")
  }
  if frame_md5 is Some(frame_md5) {
    let mf = MediaFile::open(data)
    let dec = VideoDecoder::open(mf.streams[0])
    let md5 : Array[String] = []
    while mf.next_packet() is Some(packet) {
      if packet.stream_index == 0 {
        for frame in dec.decode(packet) {
          assert_eq(frame.width(), 160)
          assert_eq(frame.height(), 120)
          md5.push(avi_frame_md5(frame))
        }
      }
    }
    for frame in dec.finish_video() {
      md5.push(avi_frame_md5(frame))
    }
    assert_eq(md5.length(), frame_md5.length())
    md5.sort()
    let sorted = frame_md5.copy()
    sorted.sort()
    assert_eq(md5, sorted)
  }
  if streams == 2 {
    assert_true(demux.tracks[1].is_audio)
    assert_eq(demux.tracks[1].codec, "wmav2")
    let audio = decode_audio_file(data)
    assert_eq(audio.sample_rate, 44100)
    assert_eq(audio.channels(), 1)
    assert_true(audio.samples[0].length() > 20000)
  }
}

///|
test "asf: H.264 + WMA v2 WMV demuxes and plays with FFmpeg's packets" {
  asf_check_playback(
    asf_ref_bytes(asf_ref_h264_wma),
    "h264",
    "H264",
    2,
    asf_ref_h264_wma_packets,
    Some(asf_ref_h264_wma_frame_md5),
    0.51,
  )
}

///|
test "asf: H.264 with B-frames keeps the packet order of FFmpeg" {
  asf_check_playback(
    asf_ref_bytes(asf_ref_h264b_wma),
    "h264",
    "H264",
    2,
    asf_ref_h264b_wma_packets,
    Some(asf_ref_h264b_wma_frame_md5),
    0.544,
  )
}

///|
test "asf: WMV2 video stream is demuxed (decoder not ported)" {
  asf_check_playback(
    asf_ref_bytes(asf_ref_wmv2_wma),
    "wmv2",
    "WMV2",
    2,
    asf_ref_wmv2_wma_packets,
    None,
    0.51,
  )
}

///|
test "asf: MJPEG + WMA v2 WMV demuxes and plays" {
  asf_check_playback(
    asf_ref_bytes(asf_ref_mjpg_wma),
    "mjpeg",
    "MJPG",
    2,
    asf_ref_mjpg_wma_packets,
    Some(asf_ref_mjpg_wma_frame_md5),
    0.51,
  )
}

///|
test "asf: video-only WMV plays" {
  asf_check_playback(
    asf_ref_bytes(asf_ref_h264_solo),
    "h264",
    "H264",
    1,
    asf_ref_h264_solo_packets,
    Some(asf_ref_h264_solo_frame_md5),
    0.4,
  )
}

///|
test "asf: a file whose Data Object is not recognised is rejected" {
  let data = asf_ref_bytes(asf_ref_h264_solo)
  // Bytes are immutable: rebuild the file with the first byte of the Data
  // Object GUID replaced.
  let guid_pos : Ref[Int32] = { val: -1, }
  let mut off = data.length() - 16
  while off >= 0 {
    if asf_guid_is(data, off, asf_guid_data_header) {
      guid_pos.val = off
    }
    off = off - 1
  }
  assert_true(guid_pos.val >= 0)
  let out : Array[Byte] = []
  for i, b in data {
    if i == guid_pos.val {
      out.push(b'\x00')
    } else {
      out.push(b)
    }
  }
  assert_true(
    av_asf_open(Bytes::from_array(out))
    is Err("asf: missing data object or packet size"),
  )
}
