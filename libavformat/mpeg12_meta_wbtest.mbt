///|
/// The playback facade must hand out the codec frame metadata on
/// `RawVideoFrame`, not only the packed pixels. The streams are the MPEG-1/2
/// container vectors already checked against FFmpeg golden MD5s in
/// `mpeg12_playback_vectors_wbtest.mbt`.

///|
fn m12m_raw_frames(encoded : Bytes) -> Array[RawVideoFrame] raise {
  let data = match @libavutil.av_base64_decode(encoded, 4000000) {
    Ok(b) => b
    Err(e) => fail("base64: " + e)
  }
  let mf = MediaFile::open(data)
  let video = mf.streams().filter(s => s.media_type == MediaType::Video)[0]
  let dec = VideoDecoder::open(video)
  let out : Array[RawVideoFrame] = []
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == video.index {
      for f in dec.decode(packet) {
        match f.data {
          Raw(r) => out.push(r)
          _ => fail("MPEG-1/2 playback must yield RawVideoFrame")
        }
      }
    }
  }
  for f in dec.finish_video() {
    match f.data {
      Raw(r) => out.push(r)
      _ => fail("MPEG-1/2 playback must yield RawVideoFrame")
    }
  }
  out
}

///|
test "mpeg12 playback RawVideoFrame carries MPEG-2 picture metadata" {
  let frames = m12m_raw_frames(m12p_ps_field)
  assert_true(frames.length() > 0)
  let types = [false, false, false, false]
  let mut interlaced = 0
  for r in frames {
    assert_true(r.pict_type >= 1 && r.pict_type <= 3)
    types[r.pict_type] = true
    if r.interlaced_frame {
      interlaced += 1
    }
    assert_true(r.temporal_reference >= 0)
    assert_true(r.frame_rate_num > 0)
    assert_true(r.frame_rate_den > 0)
    assert_true(r.aspect_ratio_info >= 0)
    assert_true(r.gop_timecode >= 0)
    assert_true(r.profile >= 0)
    assert_true(r.level >= 0)
    assert_true(r.color_primaries > 0)
    assert_true(r.color_transfer > 0)
    assert_true(r.color_matrix > 0)
    assert_true(r.video_format >= -1)
    assert_eq(r.data.length().to_int(), (r.width * r.height).to_int() * 3 / 2)
  }
  // Field pictures are interlaced.
  assert_true(interlaced > 0)
  assert_true(types[1] && types[2])
}

///|
test "mpeg12 playback RawVideoFrame carries MPEG-1 frame metadata" {
  let frames = m12m_raw_frames(m12p_ps_m1)
  assert_true(frames.length() > 0)
  for r in frames {
    assert_true(r.pict_type >= 1 && r.pict_type <= 3)
    assert_true(r.temporal_reference >= 0)
    assert_true(r.frame_rate_num > 0)
    assert_true(r.frame_rate_den > 0)
    assert_true(r.gop_timecode >= 0)
    assert_false(r.composite_display_flag)
    assert_eq(r.v_axis, false)
    assert_eq(r.field_sequence, 0)
    assert_eq(r.sub_carrier, false)
    assert_eq(r.burst_amplitude, 0)
    assert_eq(r.sub_carrier_phase, 0)
  }
}

///|
test "mpeg12 playback RawVideoFrame carries repeat_pict" {
  let frames = m12m_raw_frames(m12p_ps_repeat)
  assert_true(frames.length() > 0)
  let mut repeated = 0
  for r in frames {
    assert_true(r.repeat_pict >= 0)
    if r.repeat_pict > 0 {
      repeated += 1
    }
  }
  assert_true(repeated > 0)
}
