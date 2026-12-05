///|
// MXF tests against FFmpeg 9.0.3. The reference files and tables come from
// mxf_realdata_wbtest.mbt.

///|
fn mxf_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 300000).unwrap()
}

///|
/// Demux and play a reference file: the stream table matches `ffprobe`, every
/// packet matches its ffprobe row (stream, pts, size, key frame), the video
/// frames match FFmpeg's MD5s (as a set when `ordered` is false) and the
/// audio decodes to the trimmed sample count.
fn mxf_check_playback(
  data : Bytes,
  expected : Array[(Int32, Int64, Int32, Bool)],
  frame_md5 : Array[String],
  audio_samples~ : Int32,
  ordered~ : Bool,
  duration~ : Double,
) -> Unit raise {
  let demux = av_mxf_open(data).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "h264")
  assert_true(demux.streams[0].media_type == Video)
  assert_eq(demux.streams[0].width, 160)
  // StoredHeight, padded to 16; the pictures themselves are 120 (SPS).
  assert_eq(demux.streams[0].height, 128)
  assert_eq(demux.streams[0].time_base_num, 1)
  assert_eq(demux.streams[0].time_base_den, 25)
  assert_eq(demux.streams[1].codec, "pcm_s16le")
  assert_eq(demux.streams[1].sample_rate, 48000)
  assert_eq(demux.streams[1].channels, 2)
  assert_eq(demux.streams[1].bits_per_sample, 16)
  assert_eq(demux.duration_seconds(), duration)
  let mf = MediaFile::open(data)
  assert_eq(mf.format_name(), "mxf")
  assert_eq(mf.streams[0].codec_id, "h264")
  assert_eq(mf.streams[0].width, 160)
  assert_eq(mf.streams[0].height, 128)
  assert_eq(mf.streams[1].codec_id, "pcm_s16le")
  let mut count = 0
  while mf.next_packet() is Some(packet) {
    let row = expected[count]
    assert_eq(packet.stream_index, row.0, msg="packet \{count}")
    assert_eq(packet.pts, row.1, msg="pts \{count}")
    assert_eq(packet.data.length(), row.2, msg="size \{count}")
    assert_eq(packet.keyframe, row.3, msg="flags \{count}")
    assert_eq(packet.data, demux.packet_data(data, demux.packets[count]).unwrap())
    count += 1
  }
  assert_eq(count, expected.length())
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
  if ordered {
    for i, value in frame_md5 {
      assert_eq(md5[i], value)
    }
  } else {
    md5.sort()
    let sorted = frame_md5.copy()
    sorted.sort()
    assert_eq(md5, sorted)
  }
  let audio = decode_audio_file(data)
  assert_eq(audio.samples[0].length(), audio_samples)
}

///|
test "mxf: H.264 + PCM OP1a demuxes and plays with FFmpeg's packets" {
  mxf_check_playback(
    mxf_ref_bytes(mxf_ref_h264_pcm),
    mxf_ref_h264_pcm_packets,
    mxf_ref_h264_pcm_frame_md5,
    audio_samples=mxf_ref_h264_pcm_audio_samples,
    duration=0.2,
    ordered=true,
  )
}

///|
test "mxf: H.264 B-frames + PCM OP1a demuxes and plays" {
  mxf_check_playback(
    mxf_ref_bytes(mxf_ref_h264b_pcm),
    mxf_ref_h264b_pcm_packets,
    mxf_ref_h264b_pcm_frame_md5,
    audio_samples=mxf_ref_h264b_pcm_audio_samples,
    duration=0.4,
    ordered=false,
  )
}

///|
test "mxf: truncated and foreign files are rejected" {
  let data = mxf_ref_bytes(mxf_ref_h264_pcm)
  // Only the header partition: no metadata yet.
  assert_true(
    av_mxf_open(data[:512].to_owned()) is Err("mxf: no content storage found"),
  )
  // Not a KLV file.
  assert_eq(av_mxf_probe(b"not an mxf file at all"), 0)
  assert_eq(av_mxf_probe(data), probe_score_max)
  assert_true(
    av_mxf_open(b"\x06\x0e\x2b\x34\x02\x05")
    is Err("mxf: no content storage found"),
  )
}

///|
test "mxf: the index table gives edit-unit offsets, picture flags and seek targets" {
  let data = mxf_mux_ref_bytes(mxf_mux_ref_h264beb)
  let demux = av_mxf_open(data).unwrap()
  assert_eq(demux.index_rate_num, 25)
  assert_eq(demux.index_rate_den, 1)
  assert_eq(demux.index.length(), 10)
  // I P B B P B I P B B (GOP 6, 2 B-frames), as FFmpeg indexed it.
  for i, expected in [0xC4, 0x26, 0x33, 0x33, 0x26, 0x33, 0xC4, 0x26, 0x33, 0x33] {
    assert_eq(demux.index[i].edit_unit, i.to_int64())
    assert_eq(demux.index[i].flags, expected, msg="flags \{i}")
    if i > 0 {
      assert_true(demux.index[i].stream_offset > demux.index[i - 1].stream_offset)
    }
  }
  // An entry's offset is the system item of its edit unit; the picture
  // element follows inside the unit.
  let mut unit = 0
  for p in demux.packets {
    if p.stream_index == 0 {
      let entry = demux.index[unit]
      assert_true(p.pos > entry.stream_offset)
      if unit + 1 < demux.index.length() {
        assert_true(p.pos < demux.index[unit + 1].stream_offset)
      }
      assert_eq(p.pts, entry.edit_unit)
      unit += 1
    }
  }
  assert_eq(unit, 10)
  // Seek: the last I frame at or before the target.
  assert_eq(demux.seek_offset(0, 0), demux.index[0].stream_offset)
  assert_eq(demux.seek_offset(0, 5), demux.index[0].stream_offset)
  assert_eq(demux.seek_offset(0, 9), demux.index[6].stream_offset)
  // The audio stream is not indexed.
  assert_eq(demux.seek_offset(1, 9), -1L)
}

///|
test "mxf: index segments concatenate across body partitions" {
  let demux = av_mxf_open(mxf_mux_ref_bytes(mxf_mux_ref_h264be_long)).unwrap()
  assert_eq(demux.index.length(), 276)
  assert_eq(demux.index[250].flags, 0xC4)
  assert_eq(demux.index[275].flags, 0xC4)
  assert_eq(demux.seek_offset(0, 274), demux.index[250].stream_offset)
  assert_eq(demux.seek_offset(0, 1000000), demux.index[275].stream_offset)
}

///|
test "mxf: temporal offsets reorder presentation times; a bad segment drops the index" {
  // The example of `mxf_compute_ptses_fake_index`.
  let entries : Array[(Int32, Int32, Int64)] = [
    (0, 0, 0L),
    (1, 0x33, 1L),
    (1, 0x33, 2L),
    (-2, 0x33, 3L),
    (1, 0x33, 4L),
    (1, 0x33, 5L),
    (-2, 0x33, 6L),
  ]
  let good : Array[MxfIndexSegment] = [
    { start: 0L, duration: 7L, rate_num: 25, rate_den: 1, entries },
  ]
  let index : Array[MxfIndexEntry] = []
  let (num, den, ptses) = mxf_compute_index(good, index)
  assert_eq((num, den), (25, 1))
  assert_eq(ptses, [0L, 3L, 1L, 2L, 6L, 4L, 5L])
  assert_eq(index.length(), 7)
  // Entry count and duration disagree: FFmpeg ignores the IndexSID.
  let bad : Array[MxfIndexSegment] = [
    { start: 0L, duration: 5L, rate_num: 25, rate_den: 1, entries: [(0, 0, 0L)] },
  ]
  assert_eq(mxf_compute_index(bad, []).2.length(), 0)
}
