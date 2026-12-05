///|
/// Generic remux helper regressions.

///|
test "remux: Matroska H.264+AAC preserves coded packets and metadata" {
  let avcc = @libavutil.av_base64_decode(mkv_av_avcc_b64, 1024).unwrap()
  let mux = mkv_av_muxer_new(64, 48, avcc, 48000, channels=1).unwrap()
  mux.write_video(b"v0", 0L, 40, keyframe=true).unwrap()
  mux.write_audio(b"a0", 0L, 23).unwrap()
  mux.write_video(b"v1", 40L, 40).unwrap()
  mux.write_audio(b"a1", 23L, 23).unwrap()
  let bytes = mux.finish()
  let source = av_matroska_open(bytes).unwrap()
  let remuxed = match av_matroska_remux_h264_aac(bytes) {
    Ok(v) => v
    Err(e) => fail("matroska remux: \{e}")
  }
  let output = av_matroska_open(remuxed).unwrap()
  assert_eq(output.tracks.length(), 2)
  assert_eq(output.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(output.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(output.packets.length(), source.packets.length())
  for i, packet in output.packets {
    assert_eq(packet.data, source.packets[i].data)
    assert_eq(packet.is_keyframe, source.packets[i].is_keyframe)
  }
}

///|
test "remux: MPEG-TS H.264+AAC rewrites decodable streams" {
  let bytes = @libavutil.av_base64_decode(ts1_b64, 200000).unwrap()
  let output = av_mpegts_remux_h264_aac(bytes).unwrap()
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "h264")
  assert_eq(demux.streams[1].codec, "aac")
  assert_true(demux.packets.length() > 0)
  assert_true(decode_audio_file(output).samples()[0].length() > 0)
}

///|
test "remux: dispatcher supports ASF and rejects unsupported output" {
  let wmv = asf_ref_bytes(asf_ref_h264_solo)
  assert_true(av_remux_to(wmv, output_format="asf") is Ok(_))
  assert_true(av_remux_to(wmv, output_format="mp4") is Err(_))
}
