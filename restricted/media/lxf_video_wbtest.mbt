///|
/// White-box tests for the Leitch/Harris LXF DV and MJPEG video track wiring.
///
/// The synthetic LXF container is built from the same synthetic DV25/DV50
/// NTSC/PAL frames used by `dv_video_wbtest.mbt`; the LXF demuxer and DV
/// decoder are exercised end to end without embedding a 120 KB fixture.

///|
fn lxf_test_le32(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn lxf_test_packet_header(
  out : Array[Byte],
  ver : Int,
  hsize : Int,
  ptype : Int,
  fields : Array[Int],
) -> Unit {
  let start = out.length()
  for ch in "LEITCH".to_array() {
    out.push(ch.to_int().to_byte())
  }
  out.push(b'\x00')
  out.push(b'\x00')
  lxf_test_le32(out, ver)
  lxf_test_le32(out, hsize)
  lxf_test_le32(out, ptype)
  let fields_start = start + 20 + (if ver != 0 { 20 } else { 12 })
  while out.length() < fields_start {
    out.push(b'\x00')
  }
  for f in fields {
    lxf_test_le32(out, f)
  }
  while out.length() < start + hsize {
    out.push(b'\x00')
  }
}

///|
fn lxf_test_build(frames : Array[Bytes], video_tag : Int) -> Bytes {
  let out : Array[Byte] = []
  lxf_test_packet_header(out, 0, 60, 2, [0, 120])
  let hdata : Array[Byte] = Array::make(120, b'\x00')
  let duration = frames.length()
  hdata[32] = (duration & 0xFF).to_byte()
  hdata[33] = ((duration >> 8) & 0xFF).to_byte()
  hdata[34] = ((duration >> 16) & 0xFF).to_byte()
  hdata[35] = ((duration >> 24) & 0xFF).to_byte()
  let video_params = video_tag | (25 << 14)
  hdata[40] = (video_params & 0xFF).to_byte()
  hdata[41] = ((video_params >> 8) & 0xFF).to_byte()
  hdata[42] = ((video_params >> 16) & 0xFF).to_byte()
  hdata[43] = ((video_params >> 24) & 0xFF).to_byte()
  for b in hdata {
    out.push(b)
  }
  for fr in frames {
    lxf_test_packet_header(out, 0, 60, 0, [video_tag, fr.length(), 0, 0, 0, 0])
    for b in fr {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn lxf_test_all_equal(frame : Bytes, value : Int) -> Bool {
  if frame.length() == 0 {
    return false
  }
  for i in 0..<frame.length() {
    if frame[i].to_int() != value {
      return false
    }
  }
  true
}

///|
test "LXF video track: DV video packets decode to planar frames" {
  let ntsc = dv_wire_test_frame(0)
  let lxf = lxf_test_build([ntsc, ntsc], 4)
  let (info, frames) = lxf_decode_frames(lxf)
  guard info is {
    "format": "lxf",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv411p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected LXF video info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 480)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  let fsize = 720 * 480 + 2 * 180 * 480
  assert_eq(frames[0].length(), fsize)
  assert_eq(frames[1].length(), fsize)
  assert_true(lxf_test_all_equal(frames[0], 128))
  assert_true(lxf_test_all_equal(frames[1], 128))
}

///|
test "LXF video track: rejects malformed, unsupported and empty video" {
  let ntsc = dv_wire_test_frame(0)
  let pal = dv_wire_test_frame(1)
  let valid = lxf_test_build([ntsc], 4)
  let unknown_tag = lxf_test_build([ntsc], 15)
  let mpeg2 = lxf_test_build([ntsc], 2)
  let no_video = lxf_test_build([], 4)
  let truncated_packet = lxf_test_build([ntsc], 4)
  let mixed = lxf_test_build([ntsc, pal], 4)
  let zero_frame = Bytes::make(120000, b'\x00')
  let zero_video = lxf_test_build([zero_frame], 4)
  let bad_mjpeg = lxf_test_build([b"notjpeg"], 0)
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("truncated-header", valid[:50].to_owned()),
    ("truncated-frame", valid[:1000].to_owned()),
    (
      "truncated-video-packet",
      truncated_packet[:truncated_packet.length() - 100].to_owned(),
    ),
    ("unknown-video-tag", unknown_tag),
    ("unsupported-mpeg2", mpeg2),
    ("no-video-packets", no_video),
    ("mixed-profiles", mixed),
    ("all-zero-dv", zero_video),
    ("bad-mjpeg", bad_mjpeg),
  ]
  for c in cases {
    let (_label, input) = c
    try lxf_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected LXF video rejection")
    }
  }
}

///|
/// Real FFmpeg-generated 64x48 baseline JPEG frame (quality 3) used as an
/// LXF MJPEG video packet; reference md5 is FFmpeg's yuvj420p output.
let lxf_test_mjpeg_b64 = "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"

///|
test "LXF video track: MJPEG packets decode to planar yuvj420p frames" {
  let jpeg = @base64.decode(lxf_test_mjpeg_b64) catch {
    _ => fail("invalid LXF MJPEG fixture base64")
  }
  let lxf = lxf_test_build([jpeg, jpeg], 0)
  let (info, frames) = lxf_decode_frames(lxf)
  guard info is {
    "format": "lxf",
    "codec": "mjpeg",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuvj420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected LXF MJPEG info shape")
  }
  assert_eq(w.to_int(), 64)
  assert_eq(h.to_int(), 48)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 64 * 48 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "e30559f7ceb81d8161327738aa051437")
  assert_eq(md5_hex(frames[1]), "e30559f7ceb81d8161327738aa051437")
}
///|
test "mjpeg_to_lxf wraps a JPEG stream as an LXF MJPEG video track" {
  let jpeg = @base64.decode(lxf_test_mjpeg_b64) catch {
    _ => fail("invalid LXF MJPEG fixture base64")
  }
  let lxf = mjpeg_to_lxf(jpeg + jpeg)
  assert_true(lxf.has_prefix(b"LEITCH"))
  guard probe_media(lxf) is Some(env) else {
    fail("LXF MJPEG probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"lxf\""))
  assert_true(text.contains("\"codec_name\":\"mjpeg\""))
  assert_true(text.contains("\"width\":64"))
  assert_true(text.contains("\"height\":48"))
  assert_true(text.contains("\"pix_fmt\":\"yuvj420p\""))
  assert_true(text.contains("\"r_frame_rate\":\"25/1\""))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("unexpected LXF MJPEG probe shape")
  }
  assert_true((dur - 0.08).abs() < 0.001)
  let (info, frames) = lxf_decode_frames(lxf)
  guard info is {
    "format": "lxf",
    "codec": "mjpeg",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuvj420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected LXF MJPEG info shape")
  }
  assert_eq(w.to_int(), 64)
  assert_eq(h.to_int(), 48)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 64 * 48 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "e30559f7ceb81d8161327738aa051437")
  assert_eq(md5_hex(frames[1]), "e30559f7ceb81d8161327738aa051437")
  for input in [b"", b"junk"] {
    try
      mjpeg_to_lxf(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mjpeg_to_lxf rejection")
    }
  }
}///|
test "dv_to_lxf wraps raw DV frames as an LXF DV video track" {
  let ntsc = dv_wire_test_frame(0)
  let lxf = dv_to_lxf(ntsc + ntsc)
  assert_true(lxf.has_prefix(b"LEITCH"))
  guard probe_media(lxf) is Some(env) else {
    fail("LXF DV probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"lxf\""))
  assert_true(text.contains("\"codec_name\":\"dvvideo\""))
  assert_true(text.contains("\"width\":720"))
  assert_true(text.contains("\"height\":480"))
  assert_true(text.contains("\"pix_fmt\":\"yuv411p\""))
  assert_true(text.contains("\"r_frame_rate\":\"30000/1001\""))
  guard env is { "probe": { "format": { "duration": Number(dv_dur, ..), .. }, .. }, .. } else {
    fail("unexpected LXF DV probe shape")
  }
  assert_true((dv_dur - 2.0 * 1001.0 / 30000.0).abs() < 0.000001)
  let (info, frames) = lxf_decode_frames(lxf)
  guard info is {
    "format": "lxf",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv411p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected LXF DV info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 480)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  let fsize = 720 * 480 + 2 * 180 * 480
  assert_eq(frames[0].length(), fsize)
  assert_true(lxf_test_all_equal(frames[0], 128))
  assert_true(lxf_test_all_equal(frames[1], 128))
  let pal = dv_wire_test_frame(1)
  let lxf_pal = dv_to_lxf(pal)
  guard probe_media(lxf_pal) is Some(pal_env) else {
    fail("LXF PAL DV probe returned none")
  }
  let pal_text = pal_env.stringify()
  assert_true(pal_text.contains("\"height\":576"))
  assert_true(pal_text.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(pal_text.contains("\"r_frame_rate\":\"25/1\""))
  for bad in [b"", b"junk", ntsc + pal, ntsc[:ntsc.length() - 100].to_owned()] {
    try
      dv_to_lxf(bad)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected dv_to_lxf rejection")
    }
  }
}///|
fn lxf_test_pcm(frames : Int32, channels : Int32, bits : Int32) -> Bytes raise {
  let samples : Array[Int32] = []
  for i in 0..<frames {
    for ch in 0..<channels {
      let base = ((i * 37 + ch * 101) % 50000) - 25000
      samples.push(if bits == 32 {
        base * 256
      } else if bits == 24 {
        base * 16
      } else {
        base
      })
    }
  }
  acw_wav_from_samples(samples, bits, 48000, channels)
}

///|
test "wav_video_to_lxf muxes synchronized audio with MJPEG and DV" {
  let jpeg = @base64.decode(lxf_test_mjpeg_b64) catch {
    _ => fail("invalid LXF MJPEG fixture base64")
  }
  let wav = lxf_test_pcm(3840, 2, 16)
  let lxf = wav_video_to_lxf(wav, jpeg + jpeg)
  assert_true(lxf.has_prefix(b"LEITCH"))
  let (_, frames) = lxf_decode_frames(lxf)
  assert_eq(frames.length(), 2)
  assert_eq(md5_hex(frames[0]), "e30559f7ceb81d8161327738aa051437")
  assert_eq(frames[1], frames[0])
  assert_eq(lxf_audio_to_wav(lxf), wav)
  guard probe_media(lxf) is Some(env) else {
    fail("AV LXF MJPEG probe returned none")
  }
  assert_true(env.stringify().contains("\"codec_name\":\"mjpeg\""))
  guard env is { "probe": { "format": { "duration": Number(mjpeg_dur, ..), .. }, .. }, .. } else {
    fail("unexpected AV LXF MJPEG probe shape")
  }
  assert_true((mjpeg_dur - 0.08).abs() < 0.001)

  let pal = dv_wire_test_frame(1)
  let lxf_pal = wav_video_to_lxf(wav, pal + pal)
  let (_, pal_frames) = lxf_decode_frames(lxf_pal)
  assert_eq(pal_frames.length(), 2)
  assert_true(lxf_test_all_equal(pal_frames[0], 128))
  assert_eq(lxf_audio_to_wav(lxf_pal), wav)
  guard probe_media(lxf_pal) is Some(pal_env) else {
    fail("AV LXF PAL probe returned none")
  }
  assert_true(pal_env.stringify().contains("\"r_frame_rate\":\"25/1\""))
  guard pal_env is {
    "probe": { "format": { "duration": Number(pal_dur, ..), .. }, .. },
    ..
  } else {
    fail("unexpected AV LXF PAL probe shape")
  }
  assert_true((pal_dur - 0.08).abs() < 0.001)

  let ntsc = dv_wire_test_frame(0)
  let ntsc_wav = lxf_test_pcm(8008, 2, 16)
  let lxf_ntsc = wav_video_to_lxf(
    ntsc_wav, ntsc + ntsc + ntsc + ntsc + ntsc,
  )
  let (_, ntsc_frames) = lxf_decode_frames(lxf_ntsc)
  assert_eq(ntsc_frames.length(), 5)
  assert_true(lxf_test_all_equal(ntsc_frames[4], 128))
  assert_eq(lxf_audio_to_wav(lxf_ntsc), ntsc_wav)
  guard probe_media(lxf_ntsc) is Some(ntsc_env) else {
    fail("AV LXF NTSC probe returned none")
  }
  let ntsc_text = ntsc_env.stringify()
  assert_true(ntsc_text.contains("\"r_frame_rate\":\"30000/1001\""))
  guard ntsc_env is {
    "probe": { "format": { "duration": Number(ntsc_dur, ..), .. }, .. },
    ..
  } else {
    fail("unexpected AV LXF NTSC probe shape")
  }
  assert_true((ntsc_dur - 5.0 * 1001.0 / 30000.0).abs() < 0.0001)

  for bad_video in [b"", b"junk"] {
    try
      wav_video_to_lxf(wav, bad_video)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected wav_video_to_lxf bad-video rejection")
    }
  }
  try
    wav_video_to_lxf(b"junk", jpeg + jpeg)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected wav_video_to_lxf bad-wav rejection")
  }
  try
    mjpeg_to_lxf(pal)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected mjpeg_to_lxf DV rejection")
  }
  try
    dv_to_lxf(jpeg)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected dv_to_lxf JPEG rejection")
  }
}
///|
fn lxf_test_mpeg_sequence(
  width : Int,
  height : Int,
  fps_code : Int,
  mpeg2 : Bool,
  chroma : Int,
) -> Array[Byte] {
  let out : Array[Byte] = [
    b'\x00',
    b'\x00',
    b'\x01',
    b'\xB3',
    ((width >> 4) & 0xFF).to_byte(),
    (((width & 0xF) << 4) | ((height >> 8) & 0xF)).to_byte(),
    (height & 0xFF).to_byte(),
    ((2 << 4) | (fps_code & 0xF)).to_byte(),
    b'\xff',
    b'\xff',
    b'\xe0',
    b'\x18',
  ]
  if mpeg2 {
    for b in [
      0, 0, 1, 0xB5, 0x14, 0x80 | 0x08 | ((chroma & 3) << 1), 0, 0, 0, 0, 0, 0,
    ] {
      out.push(b.to_byte())
    }
  }
  out
}

///|
fn lxf_test_mpeg_picture(tag : Int) -> Array[Byte] {
  [
    b'\x00',
    b'\x00',
    b'\x01',
    b'\x00',
    b'\x00',
    b'\x0F',
    b'\xFF',
    b'\xF8',
    b'\x00',
    b'\x00',
    b'\x01',
    b'\x01',
    tag.to_byte(),
    2,
    3,
    4,
  ]
}

///|
fn lxf_test_mpeg_es(
  width : Int,
  height : Int,
  fps_code : Int,
  mpeg2 : Bool,
  chroma : Int,
  pictures : Int,
) -> Bytes {
  let out = lxf_test_mpeg_sequence(width, height, fps_code, mpeg2, chroma)
  for b in [0, 0, 1, 0xB8, 0, 8, 0, 64] {
    out.push(b.to_byte())
  }
  for i in 0..<pictures {
    for b in lxf_test_mpeg_picture(i + 1) {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
test "mpeg_to_lxf wraps MPEG-1/2 streams and probe reads the sequence" {
  let es1 = lxf_test_mpeg_es(64, 48, 3, false, 1, 2)
  let lxf1 = mpeg_to_lxf(es1)
  assert_true(lxf1.has_prefix(b"LEITCH"))
  let d1 = require(@format_decode.av_lxf_open(lxf1))
  assert_eq(d1.video_codec, "mpeg1video")
  assert_eq(d1.packets.length(), 2)
  assert_true(d1.packets[0].data.has_prefix(b"\x00\x00\x01\xB3"))
  assert_true(d1.packets[1].data.has_prefix(b"\x00\x00\x01\x00"))
  guard probe_media(lxf1) is Some(env1) else {
    fail("MPEG-1 LXF probe returned none")
  }
  let text1 = env1.stringify()
  assert_true(text1.contains("\"codec_name\":\"mpeg1video\""))
  assert_true(text1.contains("\"width\":64"))
  assert_true(text1.contains("\"height\":48"))
  assert_true(text1.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(text1.contains("\"r_frame_rate\":\"25/1\""))

  let es2 = lxf_test_mpeg_es(320, 240, 4, true, 2, 5)
  let lxf2 = mpeg_to_lxf(es2)
  let d2 = require(@format_decode.av_lxf_open(lxf2))
  assert_eq(d2.video_codec, "mpeg2video")
  assert_eq(d2.packets.length(), 5)
  guard probe_media(lxf2) is Some(env2) else {
    fail("MPEG-2 LXF probe returned none")
  }
  let text2 = env2.stringify()
  assert_true(text2.contains("\"codec_name\":\"mpeg2video\""))
  assert_true(text2.contains("\"width\":320"))
  assert_true(text2.contains("\"pix_fmt\":\"yuv422p\""))

  // MPEG-1 and NTSC MPEG-2 (30000/1001) in synchronized A/V files.
  let wav = lxf_test_pcm(3840, 2, 16)
  let av = wav_video_to_lxf(wav, es1)
  assert_eq(lxf_audio_to_wav(av), wav)
  guard probe_media(av) is Some(av_env) else {
    fail("AV LXF MPEG probe returned none")
  }
  assert_true(av_env.stringify().contains("\"codec_name\":\"mpeg1video\""))
  let ntsc_wav = lxf_test_pcm(8008, 2, 16)
  let av_ntsc = wav_video_to_lxf(ntsc_wav, es2)
  assert_eq(lxf_audio_to_wav(av_ntsc), ntsc_wav)
  guard probe_media(av_ntsc) is Some(ntsc_env) else {
    fail("AV LXF NTSC MPEG probe returned none")
  }
  assert_true(ntsc_env.stringify().contains("\"r_frame_rate\":\"30000/1001\""))

  // 24 fps and 4:4:4 MPEG-2 are outside the LXF PAL/NTSC layouts.
  for bad in [
    lxf_test_mpeg_es(64, 48, 2, false, 1, 2),
    lxf_test_mpeg_es(64, 48, 3, true, 3, 2),
    lxf_test_mpeg_es(64, 48, 3, false, 1, 0),
    b"junk",
  ] {
    try
      mpeg_to_lxf(bad)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mpeg_to_lxf rejection")
    }
  }
}

///|
fn lxf_test_mpeg_picture_typed(
  temporal : Int,
  picture_type : Int,
  tag : Int,
) -> Array[Byte] {
  let b0 = (temporal >> 2) & 0xFF
  let b1 = ((temporal & 3) << 6) | ((picture_type & 7) << 3) | 7
  [
    b'\x00',
    b'\x00',
    b'\x01',
    b'\x00',
    b0.to_byte(),
    b1.to_byte(),
    b'\xFF',
    b'\xF8',
    b'\x00',
    b'\x00',
    b'\x01',
    b'\x01',
    tag.to_byte(),
    2,
    3,
    4,
  ]
}

///|
fn lxf_test_mpeg_typed_es(
  fps_code : Int,
  mpeg2 : Bool,
  chroma : Int,
) -> Bytes {
  let out = lxf_test_mpeg_sequence(64, 48, fps_code, mpeg2, chroma)
  for b in [0, 0, 1, 0xB8, 0, 8, 0, 64] {
    out.push(b.to_byte())
  }
  // Decode order I0 P3 B1 B2 (temporal references are display order).
  for (tref, ptype, tag) in [(0, 1, 1), (3, 2, 2), (1, 3, 3), (2, 3, 4)] {
    for b in lxf_test_mpeg_picture_typed(tref, ptype, tag) {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
test "mpeg_to_mkv wraps MPEG-1/2 streams with track metadata and probe" {
  let es1 = lxf_test_mpeg_typed_es(3, false, 1)
  let mkv1 = mpeg_to_mkv(es1)
  assert_true(mkv1.has_prefix(b"\x1A\x45\xDF\xA3"))
  let info1 = mkv_video_track_info(mkv1) catch {
    _ => fail("cannot read MPEG-1 Matroska track")
  }
  assert_eq(info1.codec_id, "V_MPEG1")
  assert_eq(info1.width, 64)
  assert_eq(info1.height, 48)
  assert_eq(info1.default_duration_ns, 40000000L)
  let frames1 = mkv_video_collect_packets(mkv1, info1.track_number, 10) catch {
    _ => fail("cannot collect MPEG-1 Matroska packets")
  }
  assert_eq(frames1.length(), 4)
  assert_true(frames1[0].has_prefix(b"\x00\x00\x01\xB3"))
  guard probe_media(mkv1) is Some(env1) else {
    fail("MPEG-1 Matroska probe returned none")
  }
  let text1 = env1.stringify()
  assert_true(text1.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text1.contains("\"codec_name\":\"mpeg1video\""))
  assert_true(text1.contains("\"width\":64"))
  assert_true(text1.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(text1.contains("\"r_frame_rate\":\"25/1\""))

  let es2 = lxf_test_mpeg_typed_es(4, true, 2)
  let mkv2 = mpeg_to_mkv(es2)
  let info2 = mkv_video_track_info(mkv2) catch {
    _ => fail("cannot read MPEG-2 Matroska track")
  }
  assert_eq(info2.codec_id, "V_MPEG2")
  guard probe_media(mkv2) is Some(env2) else {
    fail("MPEG-2 Matroska probe returned none")
  }
  let text2 = env2.stringify()
  assert_true(text2.contains("\"codec_name\":\"mpeg2video\""))
  assert_true(text2.contains("\"pix_fmt\":\"yuv422p\""))
  assert_true(text2.contains("\"r_frame_rate\":\"30000/1001\""))

  for bad in [
    lxf_test_mpeg_es(64, 48, 2, false, 1, 2),
    lxf_test_mpeg_es(64, 48, 3, true, 3, 2),
    lxf_test_mpeg_es(64, 48, 3, false, 1, 0),
    b"junk",
  ] {
    try
      mpeg_to_mkv(bad)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mpeg_to_mkv rejection")
    }
  }
}
///|
test "LXF ARGB tag 7 preserves complete frames and their alpha bytes" {
  let raw = Bytes::makei(48, i => (i * 13).to_byte())
  let lxf = argb_to_lxf(raw, 3, 2)
  let demux = require(@format_decode.av_lxf_open(lxf))
  assert_eq(demux.video_tag, 7U)
  assert_eq(demux.duration, 2L)
  assert_eq(demux.packets.length(), 2)
  assert_eq(demux.packets[1].pts, 1L)
  let (info, frames) = lxf_decode_argb_frames(lxf, 3, 2)
  assert_eq(info, {
    "format": "lxf",
    "codec": "rawvideo",
    "width": 3,
    "height": 2,
    "pixel_format": "argb",
    "frame_count": 2,
    "frame_rate_num": 25,
    "frame_rate_den": 1,
  })
  assert_eq(frames, [raw[:24].to_owned(), raw[24:].to_owned()])
}

///|
test "LXF ARGB rejects partial input, wrong dimensions and tag 8" {
  let raw = Bytes::make(24, 0)
  assert_true((try Ok(argb_to_lxf(raw[:23].to_owned(), 3, 2)) catch { e => Err(e) }) is Err(_))
  assert_true((try Ok(argb_to_lxf(raw, 0x7fffffff, 0x7fffffff)) catch { e => Err(e) }) is Err(_))
  let lxf = argb_to_lxf(raw, 3, 2)
  assert_true((try Ok(lxf_decode_argb_frames(lxf, 3, 3)) catch { e => Err(e) }) is Err(_))
  let truncated = lxf[:lxf.length() - 1].to_owned()
  assert_true((try Ok(lxf_decode_argb_frames(truncated, 3, 2)) catch { e => Err(e) }) is Err(_))
  let other = lxf.to_array()
  other[100] = 8
  assert_true((try Ok(lxf_decode_argb_frames(Bytes::from_array(other), 3, 2)) catch { e => Err(e) }) is Err(_))
}

///|
test "LXF ARGB interleaves 48 kHz PCM without modifying either payload" {
  let raw = Bytes::makei(48, i => (i * 13).to_byte())
  let pcm = Bytes::make(3840 * 4, 0)
  let wav = require(@wav_encoder.pcm_wav_write({
    channels: 2,
    sample_rate: 48000,
    bits_per_sample: 16,
    samples: pcm[:],
  }))
  let lxf = argb_to_lxf(raw, 3, 2, wav~)
  let demux = require(@format_decode.av_lxf_open(lxf))
  assert_eq(demux.packets.map(packet => packet.stream_index), [0, 1, 0, 1])
  let (_, frames) = lxf_decode_argb_frames(lxf, 3, 2)
  assert_eq(frames, [raw[:24].to_owned(), raw[24:].to_owned()])
  assert_eq(lxf_audio_to_wav(lxf), wav)
}
