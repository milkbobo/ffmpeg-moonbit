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
test "transcode_durations follows the source timestamps" {
  // 24 pictures per second counted in a 1/12288 tick, one picture without a
  // timestamp, then the last one
  let stamps = [0L, 512L, 1024L, -1L, 2048L]
  inspect(transcode_durations(stamps, 12288.0), content="[3750, 3750, 3750, 3750, 3750]")
  // no usable timestamps: 30 pictures per second
  inspect(transcode_durations([-1L, -1L], 0.0), content="[3000, 3000]")
  inspect(transcode_durations([0L, 900L], 90000.0), content="[900, 900]")
}
