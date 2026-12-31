///|
test "transcode_nals splits Annex B access units" {
  let au = b"\x00\x00\x00\x01\x67\x42\x00\x0a\xf8\x0d\x00\x00\x00\x01\x68\xce\x3c\x80\x00\x00\x00\x01\x65\x88\x84\x00\x22\xff"
  let nals = transcode_nals(au)
  inspect(nals.length(), content="3")
  inspect(nals[0][0].to_int() & 0x1F, content="7")
  inspect(nals[1][0].to_int() & 0x1F, content="8")
  inspect(nals[2][0].to_int() & 0x1F, content="5")
  inspect(nals[0].length(), content="6")
  inspect(nals[2].length(), content="6")
}

///|
test "transcode_nals accepts three-byte start codes" {
  let nals = transcode_nals(b"\x00\x00\x01\x41\x11\x00\x00\x01\x41\x22\x33")
  inspect(nals.length(), content="2")
  inspect(nals[0][0].to_int(), content="65")
  inspect(nals[0][1].to_int(), content="17")
  inspect(nals[1].length(), content="3")
}

///|
test "transcode_au_info reports the IDR and the parameter sets" {
  let (key, sps, pps) = transcode_au_info(
    b"\x00\x00\x00\x01\x67\x42\x00\x0a\xf8\x0d\x00\x00\x00\x01\x68\xce\x3c\x80\x00\x00\x00\x01\x65\x88\x84\x00\x22\xff",
  )
  inspect(key, content="true")
  inspect(sps.unwrap().length(), content="6")
  inspect(pps.unwrap().length(), content="4")
  let (key2, sps2, pps2) = transcode_au_info(b"\x00\x00\x00\x01\x41\x9a\x01")
  inspect((key2, sps2 is None, pps2 is None), content="(false, true, true)")
}

///|
test "transcode_avcc writes the parameter sets" {
  let avcc = transcode_avcc(b"\x67\x42\x00\x0a\xf8\x0d", b"\x68\xce\x3c\x80")
  inspect(avcc.length(), content="21")
  inspect(
    [for x in avcc[:17] => x.to_int()],
    content="[1, 66, 0, 10, 255, 225, 0, 6, 103, 66, 0, 10, 248, 13, 1, 0, 4]",
  )
  inspect(avcc[14].to_int(), content="1")
  inspect(avcc[15].to_int(), content="0")
  inspect(avcc[16].to_int(), content="4")
}

///|
test "transcode_avcc_sample replaces start codes with lengths" {
  let sample = transcode_avcc_sample(b"\x00\x00\x00\x01\x67\x42\x00\x00\x01\x68\xce")
  inspect(
    [for x in sample[:] => x.to_int()],
    content="[0, 0, 0, 2, 103, 66, 0, 0, 0, 2, 104, 206]",
  )
}

///|
test "transcode_aac strips the ADTS header" {
  let packet : @avf.MediaPacket = {
    stream_index: 1,
    data: b"\xff\xf1\x50\x80\x01\x7f\xfc\x11\x22",
    pts: 0L,
    keyframe: true,
  }
  inspect(transcode_aac(packet).length(), content="2")
  let crc : @avf.MediaPacket = {
    ..packet,
    data: b"\xff\xf0\x50\x80\x01\x7f\xfc\x00\x11\x22\x33",
  }
  inspect(transcode_aac(crc).length(), content="2")
  let raw : @avf.MediaPacket = {
    ..packet,
    data: b"\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa",
  }
  inspect(transcode_aac(raw).length(), content="10")
}

///|
test "ffmpeg_parse routes -c:v h264 to the encoder" {
  let ok = ffmpeg_parse(["ffmpeg", "-c:v", "libx264", "-i", "a.mp4", "b.mp4"])
  inspect(ok is Ok(_), content="true")
  inspect(ok.unwrap().video_codec, content="h264")
  let plain = ffmpeg_parse(["ffmpeg", "-i", "a.mp4", "b.mp4"])
  inspect(plain.unwrap().video_codec, content="")
  let audio = ffmpeg_parse(["ffmpeg", "-c:a", "h264", "-i", "a.mp4", "b.mp4"])
  inspect(audio is Err(_), content="true")
}

///|
test "ffmpeg_parse takes -c:a, -vn and -an" {
  let audio = ffmpeg_parse(["ffmpeg", "-vn", "-c:a", "flac", "-i", "a.mp4", "b.flac"])
  inspect(audio is Ok(_), content="true")
  let a = audio.unwrap()
  inspect((a.audio_codec, a.no_video, a.no_audio, a.video_codec), content="(flac, true, false, )")
  let an = ffmpeg_parse(["ffmpeg", "-c:v", "h264", "-an", "-i", "a.mp4", "b.mp4"])
  inspect((an.unwrap().no_audio, an.unwrap().video_codec), content="(true, h264)")
  inspect(
    ffmpeg_parse(["ffmpeg", "-c:a", "aac", "-i", "a.mp4", "b.m4a"]) is Err(_),
    content="true",
  )
  inspect(ffmpeg_output_format("x.MKA") + " " + ffmpeg_output_format("x.mp3"), content="matroska mp3")
}

///|
test "the audio output formats pick their encoders" {
  inspect(ffmpeg_audio_only("mp3"), content="true")
  inspect(ffmpeg_audio_only("matroska"), content="false")
  inspect(ffmpeg_audio_only("mp4"), content="false")
  inspect(ffmpeg_audio_encoder("vorbis"), content="true")
  inspect(ffmpeg_audio_encoder("aac"), content="false")
}

///|
test "explicit audio copy overrides an earlier audio encoder" {
  let opts = ffmpeg_parse([
    "ffmpeg", "-i", "a.mp4", "-c:v", "h264", "-c:a", "flac",
    "-c:a", "copy", "b.mp4",
  ]).unwrap()
  inspect(opts.copy_audio, content="true")
  inspect(opts.audio_codec, content="")
  inspect(opts.video_codec, content="h264")
}

///|
test "ffmpeg accepts -af and its audio filter alias" {
  for flag in ["-af", "-filter:a"] {
    let opts = ffmpeg_parse([
      "ffmpeg", "-i", "a.wav", flag, "volume=0", "b.wav",
    ]).unwrap()
    assert_eq(opts.audio_filter, Some("volume=0"))
  }
}

///|
test "transcode_durations follows the source timestamps" {
  // 24 pictures per second counted in a 1/12288 tick, one picture without a
  // timestamp, then the last one
  let stamps = [0L, 512L, 1024L, -1L, 2048L]
  inspect(transcode_durations(stamps, 12288.0), content="[3750, 3750, 3750, 3750, 3750]")
  // no usable timestamps: 30 pictures per second
  inspect(transcode_durations([-1L, -1L], 0.0), content="[3000, 3000]")
  inspect(transcode_durations([0L, 900L], 90000.0), content="[900, 900]")
}

///|
fn ffmpeg_test_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
/// Decode every picture of a video-only file: the stream's codec id, the
/// picture size of the first frame and each frame's MD5.
fn ffmpeg_test_decode(
  data : Bytes,
) -> (String, Int32, Int32, Array[String]) raise {
  let mf = @avf.MediaFile::open(data)
  let streams = mf.streams()
  let video = streams.filter(s => s.media_type == @avf.MediaType::Video)
  assert_eq(video.length(), 1)
  let dec = @avf.VideoDecoder::open(video[0])
  let md5 : Array[String] = []
  let mut width = 0
  let mut height = 0
  let show = fn(frames : Array[@avf.VideoFrame]) -> Unit {
    for frame in frames {
      if width == 0 {
        width = frame.width()
        height = frame.height()
      }
      md5.push(ffmpeg_test_md5(frame.yuv_bytes()))
    }
  }
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == video[0].index {
      show(dec.decode(packet))
    }
  }
  show(dec.finish_video())
  (video[0].codec_id, width, height, md5)
}

///|
/// A planar 8-bit 4:2:0 picture with a smooth position- and frame-dependent
/// pattern (the same generator as the MPEG-2 encoder tests).
fn ffmpeg_test_planes(w : Int, h : Int, f : Int) -> (Bytes, Bytes, Bytes) {
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let y : Array[Byte] = []
  for yy in 0..<h {
    for xx in 0..<w {
      let v = (16 + (xx * 7 + yy * 5 + f * 29 + ((xx * yy) >> 3)) % 220) & 0xFF
      y.push(v.to_byte())
    }
  }
  let u : Array[Byte] = []
  for yy in 0..<ch {
    for xx in 0..<cw {
      let v = (64 + (xx * 9 + yy * 3 + f * 11) % 120) & 0xFF
      u.push(v.to_byte())
    }
  }
  let vplane : Array[Byte] = []
  for yy in 0..<ch {
    for xx in 0..<cw {
      let v = (96 + (xx * 5 + yy * 7 + f * 13) % 120) & 0xFF
      vplane.push(v.to_byte())
    }
  }
  (Bytes::from_array(y), Bytes::from_array(u), Bytes::from_array(vplane))
}

///|
/// An MPEG-1 Video elementary stream of `frames` I pictures (all-intra GOP).
fn ffmpeg_test_mpeg1_es(w : Int, h : Int, frames : Int) -> Bytes raise {
  let enc = @mpeg12_encode.Mpeg1Encoder::new(w, h)
  enc.set_quantiser_scale_code(4)
  let out : Array[Byte] = []
  for b in enc.sequence_header() {
    out.push(b)
  }
  for f in 0..<frames {
    enc.set_temporal_reference(f)
    let (y, u, v) = ffmpeg_test_planes(w, h, f)
    for b in enc.encode_frame(y, u, v) {
      out.push(b)
    }
  }
  for b in @mpeg12_encode.mpeg1_sequence_end() {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "ffmpeg_parse routes -c:v mpeg2video and -c:v mpeg1video" {
  for codec in ["mpeg2video", "mpeg1video"] {
    let opts = ffmpeg_parse(["ffmpeg", "-c:v", codec, "-i", "a.m1v", "b.mp4"]).unwrap()
    inspect(opts.video_codec, content=codec)
  }
  // `-c copy` after an encoder selects the stream copy again
  let opts = ffmpeg_parse([
    "ffmpeg", "-c:v", "mpeg2video", "-c", "copy", "-i", "a.mp4", "b.mp4",
  ]).unwrap()
  inspect(opts.video_codec, content="")
  inspect(ffmpeg_output_format("x.m2v"), content="mpegvideo")
  inspect(ffmpeg_output_format("x.M1V"), content="mpegvideo")
  inspect(ffmpeg_output_format("x.mpv"), content="mpegvideo")
}

///|
test "transcode_mpeg_rate_code maps timings to sequence frame rates" {
  inspect(transcode_mpeg_rate_code(3600), content="3") // 25 fps
  inspect(transcode_mpeg_rate_code(3000), content="5") // 30 fps
  inspect(transcode_mpeg_rate_code(3754), content="1") // 23.976 fps
  inspect(transcode_mpeg_rate_code(1800), content="6") // 50 fps
  inspect(transcode_mpeg_rate_code(1500), content="8") // 60 fps
  inspect(transcode_mpeg_rate_code(0), content="0")
  inspect(transcode_mpeg_rate_code(4321), content="0")
}

///|
test "transcode_to_mpegvideo writes decodable MPEG-2 and MPEG-1 streams" {
  let es = ffmpeg_test_mpeg1_es(48, 32, 4)
  let m2 = transcode_to_mpegvideo(es, drop_audio=true, video_codec="mpeg2video").unwrap()
  let (codec2, w2, h2, frames2) = ffmpeg_test_decode(m2)
  inspect((codec2, w2, h2, frames2.length()), content="(mpeg2video, 48, 32, 4)")
  let m1 = transcode_to_mpegvideo(es, drop_audio=true, video_codec="mpeg1video").unwrap()
  let (codec1, w1, h1, frames1) = ffmpeg_test_decode(m1)
  inspect((codec1, w1, h1, frames1.length()), content="(mpeg1video, 48, 32, 4)")
}

///|
test "transcode_to_mp4 writes MPEG-2 and MPEG-1 tracks in mp4v/esds" {
  let es = ffmpeg_test_mpeg1_es(48, 32, 4)
  let mp4 = transcode_to_mp4(es, drop_audio=true, video_codec="mpeg2video").unwrap()
  let (codec, w, h, frames) = ffmpeg_test_decode(mp4)
  inspect((codec, w, h, frames.length()), content="(mpeg2video, 48, 32, 4)")
  let mp1 = transcode_to_mp4(es, drop_audio=true, video_codec="mpeg1video").unwrap()
  let (codec1, w1, h1, frames1) = ffmpeg_test_decode(mp1)
  inspect((codec1, w1, h1, frames1.length()), content="(mpeg1video, 48, 32, 4)")
}
