///|
/// ASF remux helper regressions over the FFmpeg 9.0.3 fixtures.

///|
fn asf_remux_tag_get(tags : Array[(String, String)], key : String) -> String? {
  let lower = key.to_lower()
  for pair in tags {
    if pair.0.to_lower() == lower { return Some(pair.1) }
  }
  None
}

///|
fn asf_remux_check_packets(source : AsfDemux, output : AsfDemux) -> Unit raise {
  assert_eq(output.tracks.length(), source.tracks.length())
  assert_eq(output.packets.length(), source.packets.length())
  for i, packet in output.packets {
    assert_eq(packet.stream_index, source.packets[i].stream_index)
    assert_eq(packet.data, source.packets[i].data)
    assert_eq(packet.pts, source.packets[i].pts)
    assert_eq(packet.is_keyframe, source.packets[i].is_keyframe)
  }
}

///|
test "asf remux: content and extended metadata survive a round-trip" {
  let bytes = asf_mux_fixture(asf_mux_short_tags)
  let source = av_asf_open(bytes).unwrap()
  assert_eq(asf_remux_tag_get(source.tags, "title"), Some("Title"))
  assert_eq(asf_remux_tag_get(source.tags, "author"), Some("Artist"))
  assert_eq(asf_remux_tag_get(source.tags, "description"), Some("Comment"))
  assert_eq(asf_remux_tag_get(source.tags, "WM/Genre"), Some("Jazz"))
  let output = av_asf_open(av_asf_remux(bytes).unwrap()).unwrap()
  assert_eq(asf_remux_tag_get(output.tags, "title"), Some("Title"))
  assert_eq(asf_remux_tag_get(output.tags, "author"), Some("Artist"))
  assert_eq(asf_remux_tag_get(output.tags, "description"), Some("Comment"))
  assert_eq(asf_remux_tag_get(output.tags, "WM/Genre"), Some("Jazz"))
}

///|
test "asf remux: audio-only WMA preserves coded packets" {
  let source = av_asf_open(asf_mux_fixture(asf_mux_short_tags)).unwrap()
  let output = av_asf_open(av_asf_remux(asf_mux_fixture(asf_mux_short_tags)).unwrap()).unwrap()
  asf_remux_check_packets(source, output)
  assert_eq(output.tracks[0].codec, source.tracks[0].codec)
  assert_eq(output.tracks[0].extradata, source.tracks[0].extradata)
}

///|
test "asf remux: H.264 video-only preserves coded packets" {
  let bytes = asf_ref_bytes(asf_ref_h264_solo)
  let source = av_asf_open(bytes).unwrap()
  let output = av_asf_open(av_asf_remux(bytes).unwrap()).unwrap()
  assert_eq(output.tracks.length(), 1)
  assert_eq(output.tracks[0].codec, source.tracks[0].codec)
  assert_eq(output.tracks[0].extradata, source.tracks[0].extradata)
  asf_remux_check_packets(source, output)
}

///|
test "asf remux: video+WMA preserves both streams and rejects bad packet size" {
  for reference in [asf_ref_h264_wma, asf_ref_mjpg_wma] {
    let bytes = asf_ref_bytes(reference)
    let source = av_asf_open(bytes).unwrap()
    let output = av_asf_open(av_asf_remux(bytes).unwrap()).unwrap()
    asf_remux_check_packets(source, output)
    assert_eq(output.tracks[0].codec, source.tracks[0].codec)
    assert_eq(output.tracks[1].codec, "wmav2")
    assert_true(av_asf_remux(bytes, packet_size=99) is Err(_))
  }
}
