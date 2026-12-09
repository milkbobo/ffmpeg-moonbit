///|
/// HLS VOD packaging regressions.

///|
fn hls_test_file(pkg : HlsPackage, name : String) -> Bytes raise {
  for (candidate, bytes) in pkg.files {
    if candidate == name {
      return bytes
    }
  }
  fail("missing HLS file \{name}")
}

///|
fn hls_test_join(a : Bytes, b : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for part in [a, b] {
    for byte in part {
      out.push(byte)
    }
  }
  Bytes::from_array(out)
}

///|
fn hls_test_payload(data : Bytes, sample : Mp4Sample) -> Bytes {
  let start = sample.offset.to_int()
  data[start:start + sample.size.reinterpret_as_int()].to_owned()
}

///|
fn hls_test_source() -> Bytes raise {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let mux = mp4_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    48000,
    1,
  ).unwrap()
  for i in 0..<4 {
    mux
    .write_video(
      b"\x00\x00\x00\x02\x65\x88",
      duration=3000,
      keyframe=i % 2 == 0,
    )
    .unwrap()
  }
  for _ in 0..<6 {
    mux.write_audio(b"\xAA\xBB", duration=1024).unwrap()
  }
  mux.finish()
}

///|
fn hls_opus_test_source() -> Bytes raise {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let mux = mp4_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    48000,
    1,
    aac_priming=312,
    audio_codec="opus",
  ).unwrap()
  for i in 0..<4 {
    mux
    .write_video(
      b"\x00\x00\x00\x02\x65\x88",
      duration=3000,
      keyframe=i % 2 == 0,
    )
    .unwrap()
  }
  for _ in 0..<6 {
    mux.write_audio(b"\xAA\xBB", duration=960).unwrap()
  }
  mux.finish()
}

///|
fn hls_ac3_test_source(video_codec : String, eac3 : Bool) -> Bytes raise {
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
  for i in 0..<4 {
    mux
    .write_video(
      b"\x00\x00\x00\x02\x65\x88",
      duration=3000,
      keyframe=i % 2 == 0,
    )
    .unwrap()
  }
  for payload in audio {
    mux.write_audio(payload, duration=1536).unwrap()
  }
  mux.finish()
}

///|
test "hls write: TS segments keep all video and audio packets" {
  let source = hls_test_source()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let pkg = av_hls_write_ts(source, segment_time=0.05).unwrap()
  assert_eq(pkg.files.length(), 3)
  let playlist = av_hls_parse(
    utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array()),
  ).unwrap()
  assert_eq(playlist.version, 3)
  assert_eq(playlist.segments.length(), 2)
  assert_true(playlist.endlist)
  let mut video_count = 0
  let mut audio_count = 0
  for i in 0..<2 {
    let ts = av_mpegts_open(hls_test_file(pkg, "segment-\{i}.ts")).unwrap()
    assert_eq(ts.streams.length(), 2)
    assert_eq(ts.streams[0].codec, "h264")
    assert_eq(ts.streams[1].codec, "aac")
    let video = ts.packets.filter(p => p.stream_index == 0)
    let audio = ts.packets.filter(p => p.stream_index == 1)
    video_count += video.length()
    audio_count += audio.length()
  }
  assert_eq(video_count, movie.tracks[vi].samples.length())
  assert_eq(audio_count, movie.tracks[ai].samples.length())
}

///|
test "hls write: TS supports H.264/HEVC + AC-3/E-AC-3" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = hls_ac3_test_source(video_codec, eac3)
      let movie = av_mov_open(source).unwrap()
      let vi = mp4_av_bframes_find(movie, "vide")
      let ai = mp4_av_bframes_find(movie, "soun")
      let pkg = av_hls_write_ts(source, segment_time=0.05).unwrap()
      let playlist = av_hls_parse(
        utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array()),
      ).unwrap()
      assert_eq(playlist.segments.length(), 2)
      let audio_payloads : Array[Bytes] = []
      let mut video_count = 0
      for i in 0..<2 {
        let ts = av_mpegts_open(hls_test_file(pkg, "segment-\{i}.ts")).unwrap()
        assert_eq(ts.streams.length(), 2)
        assert_eq(ts.streams[0].codec, video_codec)
        assert_eq(
          ts.streams[0].stream_type,
          if video_codec == "hevc" {
            0x24
          } else {
            0x1B
          },
        )
        assert_eq(ts.streams[1].codec, if eac3 { "eac3" } else { "ac3" })
        assert_eq(ts.streams[1].stream_type, if eac3 { 0x87 } else { 0x81 })
        video_count += ts.packets.filter(p => p.stream_index == 0).length()
        for packet in ts.packets {
          if packet.stream_index == 1 {
            audio_payloads.push(packet.payload)
          }
        }
      }
      assert_eq(video_count, movie.tracks[vi].samples.length())
      assert_eq(audio_payloads.length(), movie.tracks[ai].samples.length())
      for i, sample in movie.tracks[ai].samples {
        assert_eq(audio_payloads[i], hls_test_payload(source, sample))
      }
    }
  }
}

///|
test "hls write: fMP4 supports H.264/HEVC + AC-3/E-AC-3" {
  for video_codec in ["h264", "hevc"] {
    for eac3 in [false, true] {
      let source = hls_ac3_test_source(video_codec, eac3)
      let movie = av_mov_open(source).unwrap()
      let sai = mp4_av_bframes_find(movie, "soun")
      let pkg = av_hls_write_fmp4(source, segment_time=0.05).unwrap()
      let playlist = av_hls_parse(
        utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array()),
      ).unwrap()
      assert_eq(playlist.version, 7)
      assert_eq(playlist.segments.length(), 2)
      assert_eq(playlist.maps.length(), 1)
      let init = hls_test_file(pkg, "init.mp4")
      let init_movie = av_mov_open(init).unwrap()
      let init_audio = init_movie.tracks[1]
      assert_eq(init_audio.codec, if eac3 { "ec-3" } else { "ac-3" })
      assert_eq(init_audio.elst.length(), 1)
      assert_eq(init_audio.elst[0].time, 256L)
      let audio_payloads : Array[Bytes] = []
      let audio_durations : Array[UInt32] = []
      for i in 0..<2 {
        let joined = hls_test_join(init, hls_test_file(pkg, "segment-\{i}.m4s"))
        let segment = av_mov_open(joined).unwrap()
        let ai = mp4_av_bframes_find(segment, "soun")
        for sample in segment.tracks[ai].samples {
          audio_payloads.push(hls_test_payload(joined, sample))
          audio_durations.push(sample.duration)
        }
      }
      let sa = movie.tracks[sai]
      assert_eq(audio_payloads.length(), sa.samples.length())
      for i, sample in sa.samples {
        assert_eq(audio_payloads[i], hls_test_payload(source, sample))
        assert_eq(audio_durations[i], sample.duration)
      }
    }
  }
}

///|
test "hls write: AES-128 fMP4 preserves AC-3 init and segments" {
  let source = hls_ac3_test_source("h264", false)
  let movie = av_mov_open(source).unwrap()
  let sai = mp4_av_bframes_find(movie, "soun")
  let key = b"0123456789abcdef"
  let iv = hls_parse_iv("0x000102030405060708090a0b0c0d0e0f").unwrap()
  let pkg = av_hls_write_fmp4(
    source,
    segment_time=0.05,
    key=Some(key),
    iv=Some(iv),
    media_sequence=9,
  ).unwrap()
  assert_eq(hls_test_file(pkg, "key.bin"), key)
  let init = hls_decrypt_aes128(key, iv, hls_test_file(pkg, "init.mp4")).unwrap()
  let init_movie = av_mov_open(init).unwrap()
  assert_eq(init_movie.tracks[1].codec, "ac-3")
  assert_eq(init_movie.tracks[1].elst[0].time, 256L)
  let payloads : Array[Bytes] = []
  for i in 0..<2 {
    let media = hls_decrypt_aes128(
      key,
      iv,
      hls_test_file(pkg, "segment-\{i}.m4s"),
    ).unwrap()
    let joined = hls_test_join(init, media)
    let segment = av_mov_open(joined).unwrap()
    let ai = mp4_av_bframes_find(segment, "soun")
    for sample in segment.tracks[ai].samples {
      payloads.push(hls_test_payload(joined, sample))
    }
  }
  let sa = movie.tracks[sai]
  assert_eq(payloads.length(), sa.samples.length())
  for i, sample in sa.samples {
    assert_eq(payloads[i], hls_test_payload(source, sample))
  }
}

///|
test "hls write: TS normalizes mixed-timescale DTS without shifting A/V" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let src_video = movie.tracks[vi]
  let src_audio = movie.tracks[ai]
  let mut video_offset = src_video.samples[0].dts
  for sample in src_video.samples {
    if sample.dts < video_offset {
      video_offset = sample.dts
    }
  }
  assert_true(
    video_offset.to_double() / src_video.timescale.to_double() <
    src_audio.samples[0].dts.to_double() / src_audio.timescale.to_double(),
  )
  let audio_offset = @libavutil.av_rescale(
    video_offset,
    src_audio.timescale.to_int64(),
    src_video.timescale.to_int64(),
  )
  let pkg = av_hls_write_ts(source, segment_time=2.0).unwrap()
  let ts = av_mpegts_open(hls_test_file(pkg, "segment-0.ts")).unwrap()
  let video = ts.packets.filter(p => p.stream_index == 0)
  let audio = ts.packets.filter(p => p.stream_index == 1)
  assert_eq(
    video[0].pts,
    @libavutil.av_rescale(
      src_video.samples[0].pts - video_offset,
      90000L,
      src_video.timescale.to_int64(),
    ),
  )
  assert_eq(
    audio[0].pts,
    @libavutil.av_rescale(
      src_audio.samples[0].pts - audio_offset,
      90000L,
      src_audio.timescale.to_int64(),
    ),
  )
}

///|
test "hls write: fMP4 segments preserve samples, CTS and init map" {
  let source = hls_test_source()
  let movie = av_mov_open(source).unwrap()
  let svi = mp4_av_bframes_find(movie, "vide")
  let sai = mp4_av_bframes_find(movie, "soun")
  let pkg = av_hls_write_fmp4(source, segment_time=0.05).unwrap()
  assert_eq(pkg.files.length(), 4)
  let playlist = av_hls_parse(
    utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array()),
  ).unwrap()
  assert_eq(playlist.version, 7)
  assert_eq(playlist.segments.length(), 2)
  assert_eq(playlist.maps.length(), 1)
  assert_eq(playlist.maps[0].uri, "init.mp4")
  let init = hls_test_file(pkg, "init.mp4")
  let video_payloads : Array[Bytes] = []
  let audio_payloads : Array[Bytes] = []
  let video_cts : Array[Int64] = []
  for i in 0..<2 {
    let joined = hls_test_join(init, hls_test_file(pkg, "segment-\{i}.m4s"))
    let segment = av_mov_open(joined).unwrap()
    let vi = mp4_av_bframes_find(segment, "vide")
    let ai = mp4_av_bframes_find(segment, "soun")
    for sample in segment.tracks[vi].samples {
      video_payloads.push(hls_test_payload(joined, sample))
      video_cts.push(sample.pts - sample.dts)
    }
    for sample in segment.tracks[ai].samples {
      audio_payloads.push(hls_test_payload(joined, sample))
    }
  }
  let sv = movie.tracks[svi]
  let sa = movie.tracks[sai]
  assert_eq(video_payloads.length(), sv.samples.length())
  assert_eq(audio_payloads.length(), sa.samples.length())
  for i, sample in sv.samples {
    assert_eq(video_payloads[i], hls_test_payload(source, sample))
    assert_eq(video_cts[i], sample.pts - sample.dts)
  }
  for i, sample in sa.samples {
    assert_eq(audio_payloads[i], hls_test_payload(source, sample))
  }
}

///|
test "hls write: HEVC hvcC and access units convert to Annex B" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let video = movie.tracks[vi]
  let annexb = hls_hevc_annexb(
    video.extradata.unwrap(),
    hls_test_payload(source, video.samples[0]),
  ).unwrap()
  let packet = @libavcodec.ff_hevc5_packet_split_annexb(annexb).unwrap()
  let types = packet.nals.map(nal => nal.nal_type)
  assert_eq(types.filter(t => t == 32).length(), 1)
  assert_eq(types.filter(t => t == 33).length(), 1)
  assert_eq(types.filter(t => t == 34).length(), 1)
  assert_true(types.any(t => t < 32))
}

///|
test "hls write: HEVC TS uses stream type 0x24 and keeps packets" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let pkg = av_hls_write_ts(source).unwrap()
  let ts = av_mpegts_open(hls_test_file(pkg, "segment-0.ts")).unwrap()
  assert_eq(ts.streams.length(), 2)
  assert_eq(ts.streams[0].codec, "hevc")
  assert_eq(ts.streams[0].stream_type, 0x24)
  assert_eq(ts.streams[1].codec, "aac")
  assert_eq(
    ts.packets.filter(p => p.stream_index == 0).length(),
    movie.tracks[vi].samples.length(),
  )
  assert_eq(
    ts.packets.filter(p => p.stream_index == 1).length(),
    movie.tracks[ai].samples.length(),
  )
}

///|
test "hls write: HEVC fMP4 preserves hvc1 samples and CTS" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let svi = mp4_av_bframes_find(movie, "vide")
  let sai = mp4_av_bframes_find(movie, "soun")
  let pkg = av_hls_write_fmp4(source).unwrap()
  assert_eq(pkg.files.length(), 3)
  let init = hls_test_file(pkg, "init.mp4")
  let init_movie = av_mov_open(init).unwrap()
  assert_eq(init_movie.tracks[0].codec, "hvc1")
  let joined = hls_test_join(init, hls_test_file(pkg, "segment-0.m4s"))
  let segment = av_mov_open(joined).unwrap()
  let vi = mp4_av_bframes_find(segment, "vide")
  let ai = mp4_av_bframes_find(segment, "soun")
  let sv = movie.tracks[svi]
  let sa = movie.tracks[sai]
  assert_eq(segment.tracks[vi].samples.length(), sv.samples.length())
  assert_eq(segment.tracks[ai].samples.length(), sa.samples.length())
  for i, sample in sv.samples {
    let out = segment.tracks[vi].samples[i]
    assert_eq(hls_test_payload(joined, out), hls_test_payload(source, sample))
    assert_eq(out.pts - out.dts, sample.pts - sample.dts)
  }
  for i, sample in sa.samples {
    let out = segment.tracks[ai].samples[i]
    assert_eq(hls_test_payload(joined, out), hls_test_payload(source, sample))
  }
}

///|
test "hls write: Opus fMP4 preserves dOps pre-skip, samples and durations" {
  let source = hls_opus_test_source()
  let movie = av_mov_open(source).unwrap()
  let svi = mp4_av_bframes_find(movie, "vide")
  let sai = mp4_av_bframes_find(movie, "soun")
  let pkg = av_hls_write_fmp4(source, segment_time=0.05).unwrap()
  assert_eq(pkg.files.length(), 4)
  let playlist = av_hls_parse(
    utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array()),
  ).unwrap()
  assert_eq(playlist.version, 7)
  assert_eq(playlist.segments.length(), 2)
  assert_eq(playlist.maps.length(), 1)
  let init = hls_test_file(pkg, "init.mp4")
  let init_movie = av_mov_open(init).unwrap()
  let init_audio = init_movie.tracks[1]
  assert_eq(init_audio.codec, "Opus")
  assert_eq(init_audio.sample_rate, 48000U)
  assert_eq(init_audio.extradata.unwrap().length(), 19)
  assert_eq(init_audio.extradata.unwrap()[10].to_int(), 312 & 0xFF)
  assert_eq(init_audio.extradata.unwrap()[11].to_int(), 312 >> 8)
  let video_payloads : Array[Bytes] = []
  let audio_payloads : Array[Bytes] = []
  let audio_durations : Array[UInt32] = []
  for i in 0..<2 {
    let joined = hls_test_join(init, hls_test_file(pkg, "segment-\{i}.m4s"))
    let segment = av_mov_open(joined).unwrap()
    let vi = mp4_av_bframes_find(segment, "vide")
    let ai = mp4_av_bframes_find(segment, "soun")
    for sample in segment.tracks[vi].samples {
      video_payloads.push(hls_test_payload(joined, sample))
    }
    for sample in segment.tracks[ai].samples {
      audio_payloads.push(hls_test_payload(joined, sample))
      audio_durations.push(sample.duration)
    }
  }
  let sv = movie.tracks[svi]
  let sa = movie.tracks[sai]
  assert_eq(video_payloads.length(), sv.samples.length())
  assert_eq(audio_payloads.length(), sa.samples.length())
  for i, sample in sv.samples {
    assert_eq(video_payloads[i], hls_test_payload(source, sample))
  }
  for i, sample in sa.samples {
    assert_eq(audio_payloads[i], hls_test_payload(source, sample))
    assert_eq(audio_durations[i], sample.duration)
  }
}

///|
test "hls write: Opus is rejected for MPEG-TS segments" {
  let source = hls_opus_test_source()
  assert_true(av_hls_write_ts(source) is Err(_))
}

///|
test "hls write: AES-128 TS uses per-segment sequence IVs" {
  let source = hls_test_source()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let key = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f"
  let pkg = av_hls_write_ts(
    source,
    segment_time=0.05,
    key=Some(key),
    media_sequence=7,
  ).unwrap()
  assert_eq(pkg.files.length(), 4)
  assert_eq(hls_test_file(pkg, "key.bin"), key)
  let playlist = av_hls_parse(
    utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array()),
  ).unwrap()
  assert_eq(playlist.media_sequence, 7L)
  assert_eq(playlist.keys.length(), 2)
  assert_eq(playlist.segments.length(), 2)
  let mut video_count = 0
  let mut audio_count = 0
  for i in 0..<2 {
    let key_index = playlist.segments[i].key_index
    let iv = hls_parse_iv(playlist.keys[key_index].iv).unwrap()
    assert_eq(iv, hls_iv_from_sequence(7L + i.to_int64()))
    let encrypted = hls_test_file(pkg, "segment-\{i}.ts")
    assert_true(encrypted.length() % 16 == 0)
    let plain = hls_decrypt_aes128(key, iv, encrypted).unwrap()
    let ts = av_mpegts_open(plain).unwrap()
    video_count += ts.packets.filter(p => p.stream_index == 0).length()
    audio_count += ts.packets.filter(p => p.stream_index == 1).length()
  }
  assert_eq(video_count, movie.tracks[vi].samples.length())
  assert_eq(audio_count, movie.tracks[ai].samples.length())
}

///|
test "hls write: AES-128 fMP4 encrypts init and media with one explicit IV" {
  let source = hls_test_source()
  let movie = av_mov_open(source).unwrap()
  let svi = mp4_av_bframes_find(movie, "vide")
  let sai = mp4_av_bframes_find(movie, "soun")
  let key = b"0123456789abcdef"
  let iv = hls_parse_iv("0x000102030405060708090a0b0c0d0e0f").unwrap()
  let pkg = av_hls_write_fmp4(
    source,
    segment_time=0.05,
    key=Some(key),
    iv=Some(iv),
    media_sequence=42,
  ).unwrap()
  assert_eq(pkg.files.length(), 5)
  let text = utf8_to_string(hls_test_file(pkg, "index.m3u8").to_array())
  assert_true(text.find("#EXT-X-KEY:") < text.find("#EXT-X-MAP:"))
  let playlist = av_hls_parse(text).unwrap()
  assert_eq(playlist.media_sequence, 42L)
  assert_eq(playlist.keys.length(), 1)
  assert_eq(playlist.maps.length(), 1)
  assert_eq(playlist.keys[0].iv, "0x000102030405060708090A0B0C0D0E0F")
  let init = hls_decrypt_aes128(key, iv, hls_test_file(pkg, "init.mp4")).unwrap()
  let mut video_count = 0
  let mut audio_count = 0
  for i in 0..<2 {
    let media = hls_decrypt_aes128(
      key,
      iv,
      hls_test_file(pkg, "segment-\{i}.m4s"),
    ).unwrap()
    let segment = av_mov_open(hls_test_join(init, media)).unwrap()
    let vi = mp4_av_bframes_find(segment, "vide")
    let ai = mp4_av_bframes_find(segment, "soun")
    video_count += segment.tracks[vi].samples.length()
    audio_count += segment.tracks[ai].samples.length()
  }
  assert_eq(video_count, movie.tracks[svi].samples.length())
  assert_eq(audio_count, movie.tracks[sai].samples.length())
}

///|
test "hls write: rejects invalid AES-128 parameters" {
  let source = hls_test_source()
  let key = b"0123456789abcdef"
  assert_true(av_hls_write_ts(source, key=Some(b"short")) is Err(_))
  assert_true(
    av_hls_write_ts(source, key=Some(key), iv=Some(b"short")) is Err(_),
  )
  assert_true(
    av_hls_write_ts(source, key=Some(key), key_uri="../key.bin") is Err(_),
  )
  assert_true(
    av_hls_write_ts(source, key=Some(key), media_sequence=-1L) is Err(_),
  )
}

///|
test "hls write: rejects invalid input and segment time" {
  assert_true(av_hls_write_ts(b"not an mp4") is Err(_))
  let h264 = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  assert_true(av_hls_write_ts(h264, segment_time=0.0) is Err(_))
  assert_true(av_hls_write(h264, format="unknown") is Err(_))
}
