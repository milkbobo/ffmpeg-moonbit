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
fn remux_mkv_ac3_source(video_codec : String, eac3 : Bool) -> Bytes raise {
  let fixture = if video_codec == "hevc" {
    @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  } else {
    @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  }
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let audio = if eac3 {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_eac3_b64, 100000).unwrap())
  } else {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap())
  }
  let hdr = @libavcodec.ac3_parse_header(audio[0]).unwrap()
  let mux = mkv_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    hdr.sample_rate,
    channels=hdr.channels,
    audio_codec=if eac3 { "A_EAC3" } else { "A_AC3" },
    audio_discard_padding=512,
    video_codec~,
  ).unwrap()
  mux.write_video(b"v0", 0L, 40, keyframe=true).unwrap()
  mux.write_video(b"v1", 40L, 40).unwrap()
  for i, payload in audio {
    mux.write_audio(payload, (i * 32).to_int64(), 32).unwrap()
  }
  mux.set_tags([("title", "TS/MKV remux"), ("artist", "MoonBit")])
  mux.set_chapters([mkv_chapter_new(0L, Some(40000000L), "One")])
  mux.finish()
}

///|
fn remux_ts_ac3_source(video_codec : String, eac3 : Bool) -> Bytes raise {
  let audio = if eac3 {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_eac3_b64, 100000).unwrap())
  } else {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap())
  }
  let mux = ts_muxer_new(
    video_stream_type=if video_codec == "hevc" { 0x24 } else { 0x1B },
    audio_stream_type=if eac3 { 0x87 } else { 0x81 },
  )
  mux.write_video(0L, b"\x00\x00\x00\x01\x65\x88\x80", dts=0L)
  mux.write_video(9000L, b"\x00\x00\x00\x01\x65\x88\x80", dts=9000L)
  for i, payload in audio {
    mux.write_audio((i * 2880).to_int64(), payload)
  }
  mux.finish()
}

///|
test "remux: Matroska H.264/HEVC + AC-3/E-AC-3 preserves tracks and packets" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = remux_mkv_ac3_source(video_codec, eac3)
      let output = av_matroska_remux(source).unwrap()
      let src = av_matroska_open(source).unwrap()
      let out = av_matroska_open(output).unwrap()
      assert_eq(out.tracks.length(), 2)
      assert_eq(
        out.tracks[0].codec_id,
        if video_codec == "hevc" {
          Some("V_MPEGH/ISO/HEVC")
        } else {
          Some("V_MPEG4/ISO/AVC")
        },
      )
      assert_eq(
        out.tracks[1].codec_id,
        if eac3 {
          Some("A_EAC3")
        } else {
          Some("A_AC3")
        },
      )
      assert_eq(out.tracks[1].codec_priv.unwrap_or(b"").length(), 0)
      assert_eq(out.metadata, src.metadata)
      assert_eq(out.chapters.length(), 1)
      assert_eq(out.packets.length(), src.packets.length())
      for i, packet in out.packets {
        assert_eq(packet.data, src.packets[i].data)
        assert_eq(packet.pts, src.packets[i].pts)
        assert_eq(packet.is_keyframe, src.packets[i].is_keyframe)
        assert_eq(packet.discard_padding, src.packets[i].discard_padding)
      }
      assert_true(av_matroska_remux_h264_aac(source) is Err(_))
      assert_true(av_matroska_remux_hevc_aac(source) is Err(_))
    }
  }
}

///|
test "remux: MPEG-TS H.264/HEVC + AC-3/E-AC-3 preserves stream types and packets" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = remux_ts_ac3_source(video_codec, eac3)
      let output = av_mpegts_remux(source).unwrap()
      let src = av_mpegts_open(source).unwrap()
      let out = av_mpegts_open(output).unwrap()
      assert_eq(out.streams.length(), 2)
      assert_eq(out.streams[0].codec, video_codec)
      assert_eq(
        out.streams[0].stream_type,
        if video_codec == "hevc" {
          0x24
        } else {
          0x1B
        },
      )
      assert_eq(out.streams[1].codec, if eac3 { "eac3" } else { "ac3" })
      assert_eq(out.streams[1].stream_type, if eac3 { 0x87 } else { 0x81 })
      assert_eq(out.packets.length(), src.packets.length())
      for stream_index in [0, 1] {
        let src_packets = src.packets.filter(p => p.stream_index == stream_index)
        let out_packets = out.packets.filter(p => p.stream_index == stream_index)
        assert_eq(out_packets.length(), src_packets.length())
        for i, packet in out_packets {
          assert_eq(packet.payload, src_packets[i].payload)
          assert_eq(packet.pts, src_packets[i].pts)
          assert_eq(packet.dts, src_packets[i].dts)
        }
      }
      assert_true(av_mpegts_remux_h264_aac(source) is Err(_))
      assert_true(av_mpegts_remux_hevc_aac(source) is Err(_))
    }
  }
}

///|
fn remux_mp4_payload(data : Bytes, sample : Mp4Sample) -> Bytes {
  let start = sample.offset.to_int()
  data[start:start + sample.size.reinterpret_as_int()].to_owned()
}

///|
fn remux_mp4_check(
  source : Bytes,
  output : Bytes,
  video_codec : String,
) -> Unit raise {
  let src = av_mov_open(source).unwrap()
  let out = av_mov_open(output).unwrap()
  let svi = mp4_av_bframes_find(src, "vide")
  let sai = mp4_av_bframes_find(src, "soun")
  let ovi = mp4_av_bframes_find(out, "vide")
  let oai = mp4_av_bframes_find(out, "soun")
  let sv = src.tracks[svi]
  let sa = src.tracks[sai]
  let ov = out.tracks[ovi]
  let oa = out.tracks[oai]
  assert_eq(mp4_remux_video_codec(ov), video_codec)
  let brand = if video_codec == "h264" { "avc1" } else { "hvc1" }
  assert_true(out.compatible_brands.contains(brand))
  assert_eq(ov.extradata, sv.extradata)
  assert_eq(oa.extradata, sa.extradata)
  assert_eq(oa.skip_samples, sa.skip_samples)
  assert_eq(out.metadata, src.metadata)
  assert_eq(ov.samples.length(), sv.samples.length())
  assert_eq(oa.samples.length(), sa.samples.length())
  let src_base = sv.samples[0].dts
  let out_base = ov.samples[0].dts
  for i, a in sv.samples {
    let b = ov.samples[i]
    assert_eq(remux_mp4_payload(output, b), remux_mp4_payload(source, a))
    assert_eq(b.keyframe, a.keyframe, msg="key \{i}")
    assert_eq(
      b.pts - b.dts,
      @libavutil.av_rescale(a.pts - a.dts, 90000L, sv.timescale.to_int64()),
      msg="cts \{i}",
    )
    assert_eq(
      b.dts - out_base,
      @libavutil.av_rescale(a.dts - src_base, 90000L, sv.timescale.to_int64()),
      msg="dts \{i}",
    )
    assert_eq(
      b.duration.to_int64(),
      @libavutil.av_rescale(
        a.duration.to_int64(),
        90000L,
        sv.timescale.to_int64(),
      ),
      msg="video duration \{i}",
    )
  }
  for i, a in sa.samples {
    let b = oa.samples[i]
    assert_eq(remux_mp4_payload(output, b), remux_mp4_payload(source, a))
    assert_eq(b.duration, a.duration, msg="audio duration \{i}")
  }
}

///|
fn remux_mp4_audio_source(
  audio_codec : String,
  sample_rate : Int32,
  priming : Int32,
  audio_duration : Int32,
) -> Bytes raise {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let mux = mp4_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    sample_rate,
    1,
    aac_priming=priming,
    audio_codec~,
  ).unwrap()
  mux.write_video(b"v0", duration=3000, keyframe=true).unwrap()
  mux.write_video(b"v1", duration=3000).unwrap()
  mux.write_audio(b"a0", duration=audio_duration).unwrap()
  mux.write_audio(b"a1", duration=audio_duration).unwrap()
  mux.finish()
}

///|
fn remux_mp4_ac3_source(eac3 : Bool, video_codec : String) -> Bytes raise {
  let fixture = if video_codec == "hevc" {
    @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  } else {
    @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  }
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let audio = if eac3 {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_eac3_b64, 100000).unwrap())
  } else {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap())
  }
  let hdr = @libavcodec.ac3_parse_header(audio[0]).unwrap()
  let entry = if eac3 { mp4_eac3_entry(hdr) } else { mp4_ac3_entry(hdr) }
  let mux = mp4_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    hdr.sample_rate,
    hdr.channels,
    aac_priming=256,
    audio_entry=Some(entry),
    audio_codec=if eac3 { "eac3" } else { "ac3" },
    video_codec~,
  ).unwrap()
  mux.write_video(b"v0", duration=3000, keyframe=true).unwrap()
  mux.write_video(b"v1", duration=3000).unwrap()
  for payload in audio {
    mux.write_audio(payload, duration=1536).unwrap()
  }
  mux.set_tags([("title", "AC-3 remux"), ("artist", "MoonBit")])
  mux.set_chapters([
    mp4_chapter_new(0L, "One"),
    mp4_chapter_new(5000000L, "Two"),
  ])
  mux.finish()
}

///|
test "remux: MP4 H.264/HEVC + AC-3/E-AC-3 preserves priming and samples" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = remux_mp4_ac3_source(eac3, video_codec)
      let output = av_mp4_remux(source).unwrap()
      remux_mp4_check(source, output, video_codec)
      let movie = av_mov_open(output).unwrap()
      let ai = mp4_av_bframes_find(movie, "soun")
      assert_eq(movie.tracks[ai].codec, if eac3 { "ec-3" } else { "ac-3" })
      assert_eq(movie.tracks[ai].skip_samples, 256)
      assert_eq(movie.tracks[ai].sample_rate, 48000U)
      assert_eq(movie.chapters.length(), 2)
      assert_eq(movie.chapters[1].title, "Two")
      assert_eq(movie.chapters[1].start_100ns, 5000000L)
      assert_true(av_mp4_remux_h264_aac(source) is Err(_))
      assert_true(av_mp4_remux_hevc_aac(source) is Err(_))
    }
  }
}

///|
test "remux: MP4 H.264+Opus preserves dOps, pre-skip and samples" {
  let source = remux_mp4_audio_source("opus", 48000, 312, 960)
  let output = av_mp4_remux(source).unwrap()
  remux_mp4_check(source, output, "h264")
  let movie = av_mov_open(output).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  assert_eq(movie.tracks[ai].codec, "Opus")
  assert_eq(movie.tracks[ai].skip_samples, 312)
  assert_true(av_mp4_remux_h264_aac(source) is Err(_))
}

///|
test "remux: MP4 H.264+MP3 preserves samples and durations" {
  let source = remux_mp4_audio_source("mp3", 44100, 0, 1152)
  let output = av_mp4_remux(source).unwrap()
  remux_mp4_check(source, output, "h264")
  let movie = av_mov_open(output).unwrap()
  let ai = mp4_av_bframes_find(movie, "soun")
  assert_eq(movie.tracks[ai].codec_id, "mp3")
  assert_true(av_mp4_remux_h264_aac(source) is Err(_))
}

///|
test "remux: MP4 H.264+AAC preserves samples, B-frames and priming" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let output = av_mp4_remux_h264_aac(source).unwrap()
  remux_mp4_check(source, output, "h264")
}

///|
test "remux: MP4 HEVC+AAC preserves samples, B-frames and priming" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let output = av_mp4_remux_hevc_aac(source).unwrap()
  remux_mp4_check(source, output, "hevc")
}

///|
test "remux: MPEG-TS HEVC+AAC preserves video packets and timestamps" {
  let source = @libavutil.av_base64_decode(hevc_ts_b64, 100000).unwrap()
  let output = av_mpegts_remux_hevc_aac(source).unwrap()
  let src = av_mpegts_open(source).unwrap()
  let out = av_mpegts_open(output).unwrap()
  assert_eq(out.streams.length(), 2)
  assert_eq(out.streams[0].codec, "hevc")
  assert_eq(out.streams[0].stream_type, 0x24)
  assert_eq(out.streams[1].codec, "aac")
  let src_video = src.packets.filter(p => p.stream_index == 0)
  let out_video = out.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, a in src_video {
    let b = out_video[i]
    assert_eq(b.payload, a.payload)
    assert_eq(b.pts, a.pts, msg="pts \{i}")
    assert_eq(b.dts, a.dts, msg="dts \{i}")
    assert_eq(b.is_keyframe, a.is_keyframe, msg="key \{i}")
  }
  assert_true(decode_audio_file(output).samples()[0].length() > 0)
}

///|
test "remux: Matroska HEVC+AAC preserves coded packets and metadata" {
  let source = @libavutil.av_base64_decode(mkv_av_b64, 1000000).unwrap()
  let output = av_matroska_remux_hevc_aac(source).unwrap()
  let src = av_matroska_open(source).unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_MPEGH/ISO/HEVC"))
  assert_eq(out.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(out.tracks[0].codec_priv, src.tracks[0].codec_priv)
  assert_eq(out.tracks[1].codec_priv, src.tracks[1].codec_priv)
  assert_eq(out.metadata, src.metadata)
  assert_eq(out.chapters.length(), src.chapters.length())
  for i, a in src.chapters {
    let b = out.chapters[i]
    assert_eq(b.start_ns, a.start_ns)
    assert_eq(b.end_ns, a.end_ns)
    assert_eq(b.title, a.title)
  }
  let src_video = src.packets.filter(p => p.stream_index == 0)
  let out_video = out.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, a in src_video {
    let b = out_video[i]
    assert_eq(b.data, a.data)
    assert_eq(b.pts, a.pts, msg="pts \{i}")
    assert_eq(b.is_keyframe, a.is_keyframe, msg="key \{i}")
  }
  assert_true(decode_audio_file(output).samples()[0].length() > 0)
}

///|
test "remux: MP4 rejects unsupported video codecs" {
  let mux = mp4_av_muxer_new(64, 48, b"", 48000, 1, video_codec="mjpeg").unwrap()
  mux.write_video(b"v", duration=100).unwrap()
  mux.write_audio(b"a", duration=1024).unwrap()
  assert_true(av_mp4_remux(mux.finish()) is Err(_))
}

///|
test "remux: dispatcher supports MP4 to MPEG-TS and rejects unsupported pairs" {
  let wmv = asf_ref_bytes(asf_ref_h264_solo)
  assert_true(av_remux_to(wmv, output_format="asf") is Ok(_))
  assert_true(av_remux_to(wmv, output_format="mp4") is Err(_))
  let mp4 = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  assert_true(av_remux_to(mp4, output_format="mp4") is Ok(_))
  assert_true(av_remux_to(mp4, output_format="ts") is Ok(_))
  assert_true(av_remux_to(mp4, output_format="mkv") is Ok(_))
  let hevc_ts = @libavutil.av_base64_decode(hevc_ts_b64, 100000).unwrap()
  assert_true(av_remux_to(hevc_ts, output_format="mpegts") is Ok(_))
  let hevc_mkv = @libavutil.av_base64_decode(mkv_av_b64, 1000000).unwrap()
  assert_true(av_remux_to(hevc_mkv, output_format="matroska") is Ok(_))
  assert_eq(
    av_remux_to(hevc_mkv, output_format="webm"),
    Err("remux: WebM supports only VP9 and AV1 video, found V_MPEGH/ISO/HEVC"),
  )
  assert_true(av_remux_to(mp4, output_format="unknown") is Err(_))
}

///|
fn remux_mkv_extra_audio_source(codec : String) -> Bytes raise {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let mut sample_rate = 48000
  let channels = 1
  let mut audio_codec = ""
  let mut private = b""
  let mut priming = 0
  let mut bit_depth = 0
  let payloads : Array[Bytes] = []
  let mux = if codec == "mp3" {
    sample_rate = 44100
    audio_codec = "A_MPEG/L3"
    let frame = @libavutil.av_base64_decode(ts_mp3_frame_b64[0], 512).unwrap()
    for _ in 0..<3 {
      payloads.push(frame)
    }
    mkv_av_muxer_new(
      movie.tracks[vi].width,
      movie.tracks[vi].height,
      movie.tracks[vi].extradata.unwrap(),
      sample_rate,
      channels~,
      audio_codec~,
    ).unwrap()
  } else if codec == "opus" {
    audio_codec = "A_OPUS"
    private = ts_opus_head(1).unwrap()
    priming = 312
    for _ in 0..<3 {
      payloads.push(b"\xf8")
    }
    mkv_av_muxer_new(
      movie.tracks[vi].width,
      movie.tracks[vi].height,
      movie.tracks[vi].extradata.unwrap(),
      sample_rate,
      channels~,
      audio_codec~,
      audio_private=private,
      audio_priming=priming,
    ).unwrap()
  } else {
    let encoded = @libavcodec.flac_encode(Array::make(4096, 0), 1, 48000, 16).unwrap()
    sample_rate = 48000
    audio_codec = "A_FLAC"
    private = encoded.streaminfo
    bit_depth = 16
    for _ in 0..<3 {
      payloads.push(encoded.frames[0])
    }
    mkv_av_muxer_new(
      movie.tracks[vi].width,
      movie.tracks[vi].height,
      movie.tracks[vi].extradata.unwrap(),
      sample_rate,
      channels~,
      audio_codec~,
      audio_private=private,
      audio_bit_depth=bit_depth,
    ).unwrap()
  }
  mux.write_video(b"v0", 0L, 40, keyframe=true).unwrap()
  mux.write_video(b"v1", 40L, 40).unwrap()
  let start = if codec == "opus" { -7L } else { 0L }
  let step = if codec == "mp3" {
    26L
  } else if codec == "opus" {
    20L
  } else {
    21L
  }
  for i, payload in payloads {
    mux.write_audio(payload, start + i.to_int64() * step, step.to_int()).unwrap()
  }
  mux.set_tags([("title", "extra audio remux"), ("artist", "MoonBit")])
  mux.set_chapters([mkv_chapter_new(0L, Some(40000000L), "One")])
  mux.finish()
}

///|
test "remux: Matroska H.264 + MP3/Opus/FLAC preserves codec parameters and packets" {
  for codec in ["mp3", "opus", "flac"] {
    let source = remux_mkv_extra_audio_source(codec)
    let output = av_matroska_remux(source).unwrap()
    let src = av_matroska_open(source).unwrap()
    let out = av_matroska_open(output).unwrap()
    let expected_codec = if codec == "mp3" {
      "A_MPEG/L3"
    } else if codec == "opus" {
      "A_OPUS"
    } else {
      "A_FLAC"
    }
    assert_eq(out.tracks.length(), 2)
    assert_eq(out.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
    assert_eq(out.tracks[1].codec_id, Some(expected_codec))
    assert_eq(out.tracks[1].codec_priv, src.tracks[1].codec_priv)
    assert_eq(out.tracks[1].codec_delay, src.tracks[1].codec_delay)
    assert_eq(out.tracks[1].audio.bitdepth, src.tracks[1].audio.bitdepth)
    assert_eq(out.metadata, src.metadata)
    assert_eq(out.chapters.length(), 1)
    if codec == "opus" {
      assert_eq(out.tracks[1].seek_preroll, 80000000UL)
    }
    for stream_index in [0, 1] {
      let src_packets = src.packets.filter(p => p.stream_index == stream_index)
      let out_packets = out.packets.filter(p => p.stream_index == stream_index)
      assert_eq(out_packets.length(), src_packets.length())
      for i, packet in out_packets {
        assert_eq(packet.data, src_packets[i].data)
        assert_eq(packet.pts, src_packets[i].pts)
        assert_eq(packet.duration, src_packets[i].duration)
        assert_eq(packet.is_keyframe, src_packets[i].is_keyframe)
      }
    }
  }
}

///|
fn remux_ts_extra_audio_source(codec : String) -> Bytes raise {
  let audio : Array[Bytes] = if codec == "mp3" {
    ts_mp3_frame_b64.map(frame =>
      @libavutil.av_base64_decode(frame, 512).unwrap()
    )
  } else {
    [ts_opus_access_unit(b"\xf8", 0, 0), ts_opus_access_unit(b"\xf8", 0, 0)]
  }
  let mux = if codec == "mp3" {
    ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x03)
  } else {
    {
      ..ts_muxer_new(
        video_stream_type=0x1B,
        audio_stream_type=0x06,
        audio_registration=b"Opus",
      ),
      audio_opus_config: Some(1),
    }
  }
  mux.write_video(0L, b"\x00\x00\x00\x01\x65\x88\x80", dts=0L)
  mux.write_video(9000L, b"\x00\x00\x00\x01\x65\x88\x80", dts=9000L)
  let pts = if codec == "mp3" {
    [0L, 2351L, 4702L, 7053L]
  } else {
    [0L, 1920L]
  }
  for i, payload in audio {
    mux.write_audio(pts[i], payload)
  }
  mux.finish()
}

///|
test "remux: MPEG-TS H.264 + MP3/Opus preserves stream types and packets" {
  for codec in ["mp3", "opus"] {
    let source = remux_ts_extra_audio_source(codec)
    let output = av_mpegts_remux(source).unwrap()
    let src = av_mpegts_open(source).unwrap()
    let out = av_mpegts_open(output).unwrap()
    assert_eq(out.streams.length(), 2)
    assert_eq(out.streams[0].codec, "h264")
    assert_eq(out.streams[1].codec, codec)
    if codec == "mp3" {
      assert_eq(out.streams[1].stream_type, 0x03)
    } else {
      assert_eq(out.streams[1].stream_type, 0x06)
      assert_eq(out.streams[1].registration, "Opus")
      assert_eq(out.streams[1].opus_channel_config, Some(1))
    }
    for stream_index in [0, 1] {
      let src_packets = src.packets.filter(p => p.stream_index == stream_index)
      let out_packets = out.packets.filter(p => p.stream_index == stream_index)
      assert_eq(out_packets.length(), src_packets.length())
      for i, packet in out_packets {
        assert_eq(packet.payload, src_packets[i].payload)
        assert_eq(packet.pts, src_packets[i].pts)
        assert_eq(packet.dts, src_packets[i].dts)
      }
    }
  }
}

///|
test "remux: MPEG-TS keeps MPEG-2 Layer III stream type for low sample rates" {
  let header = b"\xff\xf3\x80\x00"
  let frame = Bytes::makei(208, i => if i < 4 { header[i] } else { b'\x00' })
  let mux = ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x04)
  mux.write_video(0L, b"\x00\x00\x00\x01\x65\x88\x80", dts=0L)
  mux.write_audio(0L, frame)
  let output = av_mpegts_remux(mux.finish()).unwrap()
  let out = av_mpegts_open(output).unwrap()
  assert_eq(out.streams[1].codec, "mp3")
  assert_eq(out.streams[1].stream_type, 0x04)
}

///|
test "remux: MPEG-TS rejects Opus without DVB channel configuration" {
  let mux = ts_muxer_new(
    video_stream_type=0x1B,
    audio_stream_type=0x06,
    audio_registration=b"Opus",
  )
  mux.write_video(0L, b"\x00\x00\x00\x01\x65\x88\x80", dts=0L)
  mux.write_audio(0L, ts_opus_access_unit(b"\xf8", 0, 0))
  assert_true(av_mpegts_remux(mux.finish()) is Err(_))
}
