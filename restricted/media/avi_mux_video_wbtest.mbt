///|
fn avmv_test_contains(data : Bytes, needle : Bytes) -> Bool {
  if needle.length() == 0 {
    return true
  }
  let mut i = 0
  while i + needle.length() <= data.length() {
    let mut j = 0
    while j < needle.length() && data[i + j] == needle[j] {
      j += 1
    }
    if j == needle.length() {
      return true
    }
    i += 1
  }
  false
}

///|
test "video AVI muxing writes MJPEG, MPEG-4, DV and WAV+video files" {
  let jpeg = @base64.decode(lxf_test_mjpeg_b64) catch {
    _ => fail("invalid MJPEG fixture base64")
  }
  let mjpeg = mjpeg_to_avi(jpeg + jpeg, 40)
  assert_true(mjpeg.has_prefix(b"RIFF"))
  assert_true(mjpeg[8:12] == b"AVI ")
  assert_true(avmv_test_contains(mjpeg, b"MJPG"))
  assert_true(avmv_test_contains(mjpeg, b"00dc"))
  assert_true(avmv_test_contains(mjpeg, b"idx1"))
  assert_true(avmv_test_contains(mjpeg_to_avi(jpeg + jpeg, 33), b"MJPG"))
  guard probe_media(mjpeg) is Some(mjpeg_env) else {
    fail("MJPEG AVI probe returned none")
  }
  let mjpeg_text = mjpeg_env.stringify()
  assert_true(mjpeg_text.contains("\"format_name\":\"avi\""))
  assert_true(mjpeg_text.contains("\"codec_name\":\"mjpeg\""))
  assert_true(mjpeg_text.contains("\"width\":64"))
  assert_true(mjpeg_text.contains("\"height\":48"))
  assert_true(mjpeg_text.contains("\"r_frame_rate\":\"25/1\""))
  let (mjpeg_info, mjpeg_frames) = avi_decode_frames(mjpeg)
  assert_true(mjpeg_info is { "codec": "mjpeg", .. })
  assert_eq(mjpeg_frames.length(), 2)
  assert_eq(md5_hex(mjpeg_frames[0]), "e30559f7ceb81d8161327738aa051437")

  let m4v = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let avi_m4v = mpeg4_to_avi(m4v)
  assert_true(avmv_test_contains(avi_m4v, b"FMP4"))
  guard probe_media(avi_m4v) is Some(m4v_env) else {
    fail("MPEG-4 AVI probe returned none")
  }
  let m4v_text = m4v_env.stringify()
  assert_true(m4v_text.contains("\"format_name\":\"avi\""))
  assert_true(m4v_text.contains("\"codec_name\":\"mpeg4\""))
  assert_true(m4v_text.contains("\"width\":32"))
  assert_true(m4v_text.contains("\"height\":32"))
  let (m4v_info, m4v_frames) = avi_decode_frames(avi_m4v)
  assert_true(m4v_info is { "codec": "mpeg4", .. })
  assert_eq(m4v_frames.length(), 2)
  assert_eq(md5_hex(m4v_frames[0]), "144c479d50885e3e993b6ae4ad25d0d3")
  assert_eq(md5_hex(m4v_frames[1]), "4e2b0aad376916742b003e6921bbcd97")

  let ntsc = dv_wire_test_frame(0)
  let avi_dv = dv_to_avi(ntsc + ntsc)
  assert_true(avmv_test_contains(avi_dv, b"dvsd"))
  let (dv_info, dv_frames) = avi_decode_frames(avi_dv)
  assert_true(dv_info is { "codec": "dvvideo", .. })
  assert_eq(dv_frames.length(), 2)
  assert_eq(dv_frames[0].length(), 720 * 480 * 3 / 2)
  assert_true(dv_cont_all_equal(dv_frames[0], 128))
  let pal = dv_wire_test_frame(1)
  let avi_pal = dv_to_avi(pal)
  let (pal_info, pal_frames) = avi_decode_frames(avi_pal)
  assert_true(pal_info is { "codec": "dvvideo", .. })
  assert_eq(pal_frames.length(), 1)
  assert_eq(pal_frames[0].length(), 720 * 576 * 3 / 2)

  let samples = Array::makei(960, i => ((i * 37) % 2000 - 1000))
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let audio_video = wav_video_to_avi(wav, jpeg + jpeg)
  assert_true(avmv_test_contains(audio_video, b"00dc"))
  assert_true(avmv_test_contains(audio_video, b"01wb"))
  assert_true(avmv_test_contains(audio_video, b"MJPG"))
  let tagged = wav_video_to_avi_tagged(
    wav,
    jpeg + jpeg,
    [("title", "AVI Video"), ("artist", "MoonBit")],
  )
  assert_true(tagged.length() > audio_video.length())
  assert_true(avmv_test_contains(tagged, b"INAM"))
  assert_true(avmv_test_contains(tagged, b"AVI Video"))
  assert_true(avmv_test_contains(tagged, b"IART"))
  assert_true(avmv_test_contains(tagged, b"MoonBit"))
  let (av_info, av_frames) = avi_decode_frames(audio_video)
  assert_true(av_info is { "codec": "mjpeg", .. })
  assert_eq(av_frames.length(), 2)
  let float_payload = Bytes::makei(16, i => if i % 4 == 3 { 63 } else { 0 })
  let wavf = acw_float_wav_from_bits(float_payload, false, 44100, 1)
  assert_true(wav_video_to_avi(wavf, jpeg).has_prefix(b"RIFF"))

  let mpeg1_es = lxf_test_mpeg_typed_es(3, false, 1)
  let avi_mpeg1 = mpeg_to_avi(mpeg1_es)
  assert_true(avi_mpeg1.has_prefix(b"RIFF"))
  assert_true(avmv_test_contains(avi_mpeg1, b"mpg1"))
  guard probe_media(avi_mpeg1) is Some(mp1_env) else {
    fail("MPEG-1 AVI probe returned none")
  }
  let mp1_text = mp1_env.stringify()
  assert_true(mp1_text.contains("\"format_name\":\"avi\""))
  assert_true(mp1_text.contains("\"codec_name\":\"mpeg1video\""))
  assert_true(mp1_text.contains("\"width\":64"))
  assert_true(mp1_text.contains("\"height\":48"))
  assert_true(mp1_text.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(mp1_text.contains("\"r_frame_rate\":\"25/1\""))
  let mpeg2_es = lxf_test_mpeg_typed_es(4, true, 2)
  let avi_mpeg2 = mpeg_to_avi(mpeg2_es)
  assert_true(avmv_test_contains(avi_mpeg2, b"mpg2"))
  guard probe_media(avi_mpeg2) is Some(mp2_env) else {
    fail("MPEG-2 AVI probe returned none")
  }
  let mp2_text = mp2_env.stringify()
  assert_true(mp2_text.contains("\"format_name\":\"avi\""))
  assert_true(mp2_text.contains("\"codec_name\":\"mpeg2video\""))
  assert_true(mp2_text.contains("\"width\":64"))
  assert_true(mp2_text.contains("\"height\":48"))
  assert_true(mp2_text.contains("\"pix_fmt\":\"yuv422p\""))
  assert_true(mp2_text.contains("\"r_frame_rate\":\"30000/1001\""))
  let avi_mpeg1_wav = wav_video_to_avi(wav, mpeg1_es)
  assert_true(avmv_test_contains(avi_mpeg1_wav, b"mpg1"))
  assert_true(avmv_test_contains(avi_mpeg1_wav, b"00dc"))
  assert_true(avmv_test_contains(avi_mpeg1_wav, b"01wb"))

  try mjpeg_to_avi(b"junk", 40) catch {
    _ => ()
  } noraise {
    _ => fail("mjpeg_to_avi accepted junk")
  }
  try mjpeg_to_avi(jpeg, 0) catch {
    _ => ()
  } noraise {
    _ => fail("mjpeg_to_avi accepted zero frame duration")
  }
  try mpeg4_to_avi(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("mpeg4_to_avi accepted junk")
  }
  try mpeg_to_avi(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("mpeg_to_avi accepted junk")
  }
  try dv_to_avi(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("dv_to_avi accepted junk")
  }
  try wav_video_to_avi(wav, b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("wav_video_to_avi accepted junk video")
  }
  try wav_video_to_avi(b"junk", jpeg) catch {
    _ => ()
  } noraise {
    _ => fail("wav_video_to_avi accepted junk wav")
  }
}
