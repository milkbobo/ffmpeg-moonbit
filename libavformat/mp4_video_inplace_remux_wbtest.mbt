///|
/// MP4 VP9/AV1 in-place stream-copy remux tests.

///|
fn mp4_video_inplace_source(
  video_codec : String,
  config : Bytes,
  audio_codec : String,
  sample_rate : Int32,
  priming : Int32,
  audio_duration : Int32,
) -> Bytes raise {
  let mux = mp4_av_muxer_new(
    64,
    48,
    config,
    sample_rate,
    1,
    aac_priming=priming,
    audio_codec~,
    video_codec~,
  ).unwrap()
  mux.write_video(b"v0", duration=3000, keyframe=true).unwrap()
  mux.write_video(b"v1", duration=3000, keyframe=false).unwrap()
  mux.write_audio(b"a0", duration=audio_duration).unwrap()
  mux.write_audio(b"a1", duration=audio_duration).unwrap()
  mux.set_tags([("title", "Video remux"), ("artist", "MoonBit")])
  mux.set_chapters([mp4_chapter_new(0L, "One")])
  mux.finish()
}

///|
fn mp4_video_inplace_payload(data : Bytes, sample : Mp4Sample) -> Bytes {
  let start = sample.offset.to_int()
  data[start:start + sample.size.reinterpret_as_int()].to_owned()
}

///|
fn mp4_video_inplace_check(
  source : Bytes,
  output : Bytes,
  video_codec : String,
  brand : String,
  audio_codec : String,
  priming : Int32,
) -> Unit raise {
  let src = av_mov_open(source).unwrap()
  let out = av_mov_open(output).unwrap()
  assert_eq(out.tracks.length(), 2)
  let sv = mp4_av_bframes_find(src, "vide")
  let sa = mp4_av_bframes_find(src, "soun")
  let ov = mp4_av_bframes_find(out, "vide")
  let oa = mp4_av_bframes_find(out, "soun")
  assert_eq(mp4_remux_video_codec(out.tracks[ov]), video_codec)
  assert_eq(mp4_remux_audio_codec(out.tracks[oa]), audio_codec)
  assert_true(out.compatible_brands.contains(brand))
  assert_eq(out.tracks[ov].extradata, src.tracks[sv].extradata)
  assert_eq(out.tracks[oa].skip_samples, priming)
  assert_eq(out.metadata, src.metadata)
  assert_eq(out.chapters.length(), 1)
  assert_eq(out.chapters[0].title, "One")
  let src_video = src.tracks[sv].samples
  let out_video = out.tracks[ov].samples
  assert_eq(out_video.length(), src_video.length())
  for i in 0..<src_video.length() {
    let a = src_video[i]
    let b = out_video[i]
    assert_eq(
      mp4_video_inplace_payload(output, b),
      mp4_video_inplace_payload(source, a),
      msg="video \{i}",
    )
    assert_eq(b.keyframe, a.keyframe, msg="key \{i}")
    assert_eq(b.duration, a.duration, msg="video duration \{i}")
  }
  let src_audio = src.tracks[sa].samples
  let out_audio = out.tracks[oa].samples
  assert_eq(out_audio.length(), src_audio.length())
  for i in 0..<src_audio.length() {
    let a = src_audio[i]
    let b = out_audio[i]
    assert_eq(
      mp4_video_inplace_payload(output, b),
      mp4_video_inplace_payload(source, a),
      msg="audio \{i}",
    )
    assert_eq(b.duration, a.duration, msg="audio duration \{i}")
  }
}

///|
test "remux: MP4 VP9+AAC in-place rewrite keeps samples and metadata" {
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let source = mp4_video_inplace_source("vp9", vpcc, "aac", 44100, 256, 1024)
  let output = av_mp4_remux(source).unwrap()
  assert_eq(av_remux_to(source, output_format="mp4").unwrap(), output)
  mp4_video_inplace_check(source, output, "vp9", "vp09", "aac", 256)
}

///|
test "remux: MP4 AV1+Opus in-place rewrite keeps samples and metadata" {
  let av1c : Bytes = b"\x81\x04\x0c\x00"
  let source = mp4_video_inplace_source("av1", av1c, "opus", 48000, 312, 960)
  let output = av_mp4_remux(source).unwrap()
  assert_eq(av_remux_to(source, output_format="mp4").unwrap(), output)
  mp4_video_inplace_check(source, output, "av1", "av01", "opus", 312)
}
