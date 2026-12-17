///|
/// Video-only MP4 in-place stream-copy remux tests.

///|
fn mp4_video_only_check(
  source : Bytes,
  output : Bytes,
  video_codec : String,
  brand : String,
) -> Unit raise {
  let src = av_mov_open(source).unwrap()
  let out = av_mov_open(output).unwrap()
  assert_eq(src.tracks.length(), 1)
  assert_eq(out.tracks.length(), 1)
  let sv = src.tracks[0]
  let ov = out.tracks[0]
  assert_eq(mp4_remux_video_codec(ov), video_codec)
  assert_true(out.compatible_brands.contains(brand))
  assert_eq(ov.extradata, sv.extradata)
  assert_eq(ov.width, sv.width)
  assert_eq(ov.height, sv.height)
  assert_eq(ov.language, sv.language)
  assert_eq(ov.samples.length(), sv.samples.length())
  let src_base = sv.samples[0].dts
  let out_base = ov.samples[0].dts
  for i in 0..<sv.samples.length() {
    let a = sv.samples[i]
    let b = ov.samples[i]
    let start_a = a.offset.to_int()
    let start_b = b.offset.to_int()
    assert_eq(
      output[start_b:start_b + b.size.reinterpret_as_int()].to_owned(),
      source[start_a:start_a + a.size.reinterpret_as_int()].to_owned(),
      msg="frame \{i}",
    )
    assert_eq(b.keyframe, a.keyframe, msg="key \{i}")
    assert_eq(b.duration, a.duration, msg="duration \{i}")
    assert_eq(b.pts - b.dts, a.pts - a.dts, msg="cts \{i}")
    assert_eq(b.dts - out_base, a.dts - src_base, msg="dts \{i}")
  }
}

///|
test "remux: video-only MP4 H.264/HEVC/VP9/AV1 in-place rewrite keeps samples" {
  let avcc = @libavutil.av_base64_decode(mkv_av_avcc_b64, 1024).unwrap()
  let h264_mux = mp4_h264_muxer_new(64, 48, avcc, language="eng").unwrap()
  h264_mux.write_packet(b"v0", duration=3000, keyframe=true).unwrap()
  h264_mux.write_packet(b"v1", duration=3000, keyframe=false).unwrap()
  let h264 = h264_mux.finish()
  let h264_out = av_mp4_remux(h264).unwrap()
  assert_eq(av_remux_to(h264, output_format="mp4").unwrap(), h264_out)
  mp4_video_only_check(h264, h264_out, "h264", "avc1")

  let hevc_fixture = @libavutil.av_base64_decode(
    mp4_av_hevc_src_b64,
    100000,
  ).unwrap()
  let hevc_movie = av_mov_open(hevc_fixture).unwrap()
  let hevc_vi = mp4_av_bframes_find(hevc_movie, "vide")
  let hvcc = hevc_movie.tracks[hevc_vi].extradata.unwrap()
  let hevc_mux = mp4_hevc_muxer_new(64, 48, hvcc, language="jpn").unwrap()
  hevc_mux.write_packet(b"v0", duration=3000, keyframe=true).unwrap()
  hevc_mux.write_packet(b"v1", duration=3000, keyframe=false).unwrap()
  let hevc = hevc_mux.finish()
  let hevc_out = av_mp4_remux(hevc).unwrap()
  assert_eq(av_remux_to(hevc, output_format="mp4").unwrap(), hevc_out)
  mp4_video_only_check(hevc, hevc_out, "hevc", "hvc1")

  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let vp9_mux = mp4_vp9_muxer_new(64, 48, vpcc).unwrap()
  vp9_mux.write_packet(b"v0", duration=3000, keyframe=true).unwrap()
  vp9_mux.write_packet(b"v1", duration=3000, keyframe=false).unwrap()
  let vp9 = vp9_mux.finish()
  let vp9_out = av_mp4_remux(vp9).unwrap()
  assert_eq(av_remux_to(vp9, output_format="mp4").unwrap(), vp9_out)
  mp4_video_only_check(vp9, vp9_out, "vp9", "vp09")

  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_mux = mp4_av1_muxer_new(64, 48, av1c).unwrap()
  av1_mux.write_packet(b"v0", duration=3000, keyframe=true).unwrap()
  av1_mux.write_packet(b"v1", duration=3000, keyframe=false).unwrap()
  let av1 = av1_mux.finish()
  let av1_out = av_mp4_remux(av1).unwrap()
  assert_eq(av_remux_to(av1, output_format="mp4").unwrap(), av1_out)
  mp4_video_only_check(av1, av1_out, "av1", "av01")
}
