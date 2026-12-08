///|
fn mpegvideo_check(
  data : Bytes,
  filename : String,
  codec : String,
  want : Array[String],
) -> Unit raise {
  let media = MediaFile::open(data, filename~)
  assert_eq(media.format_name(), "mpegvideo")
  let streams = media.streams()
  assert_eq(streams.length(), 1)
  let video = streams[0]
  assert_eq(video.codec_id, codec)
  let decoder = VideoDecoder::open(video)
  let hashes = []
  let mut packet_count = 0
  let mut have_inter = false
  while media.next_packet() is Some(packet) {
    if packet_count == 0 {
      assert_true(packet.keyframe)
      assert_true(packet.data[:4] == b"\x00\x00\x01\xB3"[:])
    }
    packet_count += 1
    have_inter = have_inter || !packet.keyframe
    assert_eq(packet.pts, av_nopts_value)
    for frame in decoder.decode(packet) {
      assert_eq(frame.width(), video.width)
      assert_eq(frame.height(), video.height)
      hashes.push(m12p_frame_md5(frame))
    }
  }
  for frame in decoder.finish_video() {
    hashes.push(m12p_frame_md5(frame))
  }
  assert_eq(packet_count, want.length())
  assert_eq(have_inter, want.length() > 1)
  assert_eq(hashes, want)
}

///|
test "MPEG-1 elementary video, including a single picture in a .mpg file" {
  let ps = match @libavutil.av_base64_decode(m12p_ps_m1, 4000000) {
    Ok(data) => data
    Err(error) => fail(error)
  }
  let media = MediaFile::open(ps, filename="clip.mpg")
  assert_eq(media.format_name(), "mpeg")
  let es = []
  let mut first_picture = None
  let index = media.streams().filter(s => s.media_type == Video)[0].index
  while media.next_packet() is Some(packet) {
    if packet.stream_index == index {
      if first_picture is None {
        first_picture = Some(packet.data)
      }
      for byte in packet.data {
        es.push(byte)
      }
    }
  }
  mpegvideo_check(
    Bytes::from_array(es),
    "clip.m1v",
    "mpeg1video",
    m12p_ps_m1_md5,
  )
  guard first_picture is Some(picture) else { fail("missing first picture") }
  mpegvideo_check(picture, "clip.mpg", "mpeg1video", [m12p_ps_m1_md5[0]])
}

///|
test "MPEG-2 elementary video with B pictures is detected without a filename" {
  let ts = match @libavutil.av_base64_decode(m12p_ts_m2, 4000000) {
    Ok(data) => data
    Err(error) => fail(error)
  }
  let demux = match av_mpegts_open(ts) {
    Ok(demux) => demux
    Err(error) => fail(error)
  }
  let es = []
  for packet in demux.packets {
    if demux.streams[packet.stream_index].codec == "mpeg2video" {
      for byte in packet.payload {
        es.push(byte)
      }
    }
  }
  let raw = Bytes::from_array(es)
  mpegvideo_check(raw, "", "mpeg2video", m12p_ts_m2_md5)
  mpegvideo_check(raw, "clip.m2v", "mpeg2video", m12p_ts_m2_md5)
}
