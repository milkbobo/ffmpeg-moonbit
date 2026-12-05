///|
/// DASH VOD packaging regressions.

///|
fn dash_test_file(pkg : DashPackage, name : String) -> Bytes raise {
  for (candidate, bytes) in pkg.files {
    if candidate == name {
      return bytes
    }
  }
  fail("missing DASH file \{name}")
}

///|
fn dash_test_join(a : Bytes, b : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for part in [a, b] {
    for byte in part {
      out.push(byte)
    }
  }
  Bytes::from_array(out)
}

///|
test "dash write: H.264+AAC segments and MPD preserve samples" {
  let source = hls_test_source()
  let movie = av_mov_open(source).unwrap()
  let svi = mp4_av_bframes_find(movie, "vide")
  let sai = mp4_av_bframes_find(movie, "soun")
  let pkg = match av_dash_write(source, segment_time=0.05) {
    Ok(v) => v
    Err(e) => fail("dash write failed: \{e}")
  }
  assert_eq(pkg.files.length(), 7)
  let mpd = av_dash_parse(
    utf8_to_string(dash_test_file(pkg, "manifest.mpd").to_array()),
  ).unwrap()
  assert_eq(mpd.type_, "static")
  assert_eq(mpd.periods.length(), 1)
  assert_eq(mpd.periods[0].adaptation_sets.length(), 2)
  let video_rep = mpd.periods[0].adaptation_sets[0].representations[0]
  let audio_rep = mpd.periods[0].adaptation_sets[1].representations[0]
  assert_eq(video_rep.id, "0")
  assert_eq(audio_rep.id, "1")
  assert_eq(video_rep.segments.length(), 2)
  assert_eq(audio_rep.segments.length(), 2)
  assert_eq(video_rep.initialization, "init-stream0.m4s")
  assert_eq(audio_rep.initialization, "init-stream1.m4s")
  let video_payloads : Array[Bytes] = []
  let audio_payloads : Array[Bytes] = []
  let video_cts : Array[Int64] = []
  for i in 0..<2 {
    let vmedia = dash_test_file(pkg, "chunk-stream0-\{i + 1}.m4s")
    let amedia = dash_test_file(pkg, "chunk-stream1-\{i + 1}.m4s")
    assert_eq(vmedia[4:8].to_owned(), b"styp")
    assert_eq(amedia[4:8].to_owned(), b"styp")
    let vjoined = dash_test_join(
      dash_test_file(pkg, "init-stream0.m4s"),
      vmedia,
    )
    let ajoined = dash_test_join(
      dash_test_file(pkg, "init-stream1.m4s"),
      amedia,
    )
    let vseg = av_mov_open(vjoined).unwrap()
    let aseg = av_mov_open(ajoined).unwrap()
    for sample in vseg.tracks[0].samples {
      video_payloads.push(hls_test_payload(vjoined, sample))
      video_cts.push(sample.pts - sample.dts)
    }
    for sample in aseg.tracks[0].samples {
      audio_payloads.push(hls_test_payload(ajoined, sample))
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
test "dash write: HEVC+AAC uses hvc1 init and MPD codec" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 100000).unwrap()
  let pkg = av_dash_write(source, segment_time=10.0).unwrap()
  let mpd = av_dash_parse(
    utf8_to_string(dash_test_file(pkg, "manifest.mpd").to_array()),
  ).unwrap()
  assert_true(mpd.periods[0].adaptation_sets[0].codecs.contains("hvc1"))
  let init = av_mov_open(dash_test_file(pkg, "init-stream0.m4s")).unwrap()
  assert_eq(init.tracks[0].codec, "hvc1")
  assert_true(init.tracks[0].extradata is Some(_))
}

///|
test "dash write: Opus preserves dOps pre-skip, signed DTS and timeline" {
  let source = hls_opus_test_source()
  let movie = av_mov_open(source).unwrap()
  let sai = mp4_av_bframes_find(movie, "soun")
  let pkg = av_dash_write(source, segment_time=0.05).unwrap()
  assert_eq(pkg.files.length(), 7)
  let mpd = av_dash_parse(
    utf8_to_string(dash_test_file(pkg, "manifest.mpd").to_array()),
  ).unwrap()
  let audio_rep = mpd.periods[0].adaptation_sets[1].representations[0]
  assert_eq(audio_rep.codecs, "opus")
  assert_eq(audio_rep.segments.length(), 2)
  assert_eq(audio_rep.segments[0].time, 0L)
  assert_eq(audio_rep.segments[0].duration, 3528L)
  assert_eq(audio_rep.segments[1].time, 3528L)
  assert_eq(audio_rep.segments[1].duration, 1920L)
  let init = dash_test_file(pkg, "init-stream1.m4s")
  let init_movie = av_mov_open(init).unwrap()
  let init_audio = init_movie.tracks[0]
  assert_eq(init_audio.codec, "Opus")
  assert_eq(init_audio.sample_rate, 48000U)
  assert_eq(init_audio.extradata.unwrap().length(), 19)
  assert_eq(init_audio.extradata.unwrap()[10].to_int(), 312 & 0xFF)
  assert_eq(init_audio.extradata.unwrap()[11].to_int(), 312 >> 8)
  let payloads : Array[Bytes] = []
  let durations : Array[UInt32] = []
  let mut first_dts : Int64? = None
  for i in 0..<2 {
    let joined = dash_test_join(
      init,
      dash_test_file(pkg, "chunk-stream1-\{i + 1}.m4s"),
    )
    let segment = av_mov_open(joined).unwrap()
    for sample in segment.tracks[0].samples {
      if first_dts is None {
        first_dts = Some(sample.dts)
      }
      payloads.push(hls_test_payload(joined, sample))
      durations.push(sample.duration)
    }
  }
  let sa = movie.tracks[sai]
  assert_eq(first_dts, Some(-312L))
  assert_eq(payloads.length(), sa.samples.length())
  for i, sample in sa.samples {
    assert_eq(payloads[i], hls_test_payload(source, sample))
    assert_eq(durations[i], sample.duration)
  }
}

///|
test "dash write: rejects non-48 kHz Opus" {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let mux = mp4_av_muxer_new(
    movie.tracks[vi].width,
    movie.tracks[vi].height,
    movie.tracks[vi].extradata.unwrap(),
    44100,
    1,
    audio_codec="opus",
  ).unwrap()
  mux
  .write_video(b"\x00\x00\x00\x02\x65\x88", duration=3000, keyframe=true)
  .unwrap()
  mux.write_audio(b"\xAA\xBB", duration=960).unwrap()
  assert_true(av_dash_write(mux.finish()) is Err(_))
}

///|
fn dash_ac3_source(eac3 : Bool) -> Bytes raise {
  let fixture = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(fixture).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let avcc = movie.tracks[vi].extradata.unwrap()
  let audio = if eac3 {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_eac3_b64, 100000).unwrap())
  } else {
    fmp4_cont_split(@libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap())
  }
  let mux = if eac3 {
    mp4_av_eac3_muxer_new(64, 48, avcc, audio[0]).unwrap()
  } else {
    mp4_av_ac3_muxer_new(64, 48, avcc, audio[0]).unwrap()
  }
  for i in 0..<5 {
    mux
    .write_video(b"\x00\x00\x00\x02\x65\x88", duration=9000, keyframe=i == 0)
    .unwrap()
  }
  for payload in audio {
    mux.write_audio(payload, duration=1536).unwrap()
  }
  mux.finish()
}

///|
test "dash write: AC-3 and E-AC-3 preserve init, samples and MPD codecs" {
  for eac3 in [false, true] {
    let source = dash_ac3_source(eac3)
    let movie = av_mov_open(source).unwrap()
    let sai = mp4_av_bframes_find(movie, "soun")
    let pkg = av_dash_write(source, segment_time=10.0).unwrap()
    assert_eq(pkg.files.length(), 5)
    let mpd = av_dash_parse(
      utf8_to_string(dash_test_file(pkg, "manifest.mpd").to_array()),
    ).unwrap()
    let audio_rep = mpd.periods[0].adaptation_sets[1].representations[0]
    assert_eq(audio_rep.codecs, if eac3 { "ec-3" } else { "ac-3" })
    assert_eq(audio_rep.segments.length(), 1)
    let init = dash_test_file(pkg, "init-stream1.m4s")
    let init_movie = av_mov_open(init).unwrap()
    assert_eq(init_movie.tracks[0].codec, if eac3 { "ec-3" } else { "ac-3" })
    assert_eq(init_movie.tracks[0].sample_rate, 48000U)
    let joined = dash_test_join(
      init,
      dash_test_file(pkg, "chunk-stream1-1.m4s"),
    )
    let segment = av_mov_open(joined).unwrap()
    let sa = movie.tracks[sai]
    assert_eq(segment.tracks[0].samples.length(), sa.samples.length())
    for i, sample in sa.samples {
      let out = segment.tracks[0].samples[i]
      assert_eq(hls_test_payload(joined, out), hls_test_payload(source, sample))
      assert_eq(out.duration, sample.duration)
      assert_eq(out.dts, sample.dts)
    }
  }
}

///|
fn dash_test_contains(data : Bytes, tag : String) -> Bool {
  let needle = @utf8.encode(tag)
  if needle.length() == 0 || data.length() < needle.length() {
    return false
  }
  for i in 0..<=(data.length() - needle.length()) {
    let mut found = true
    for j in 0..<needle.length() {
      if data[i + j] != needle[j] {
        found = false
      }
    }
    if found {
      return true
    }
  }
  false
}

///|
test "dash write: CENC encrypts samples and emits protection metadata" {
  let key = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f"
  let kid = b"\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f"
  for
    source in [
      hls_test_source(),
      hls_opus_test_source(),
      dash_ac3_source(false),
      dash_ac3_source(true),
    ] {
    let movie = av_mov_open(source).unwrap()
    let svi = mp4_av_bframes_find(movie, "vide")
    let sai = mp4_av_bframes_find(movie, "soun")
    let pkg = av_dash_write(
      source,
      segment_time=10.0,
      key=Some(key),
      kid=Some(kid),
    ).unwrap()
    assert_eq(pkg.files.length(), 5)
    let mpd = utf8_to_string(dash_test_file(pkg, "manifest.mpd").to_array())
    assert_eq(mpd.find("ContentProtection") is Some(_), true)
    assert_eq(mpd.find("value=\"cenc\"") is Some(_), true)
    for stream in [0, 1] {
      let init = dash_test_file(pkg, "init-stream\{stream}.m4s")
      assert_true(dash_test_contains(init, "pssh"))
      assert_true(
        dash_test_contains(init, if stream == 0 { "encv" } else { "enca" }),
      )
      let init_movie = av_mov_open(init).unwrap()
      assert_eq(init_movie.tracks[0].cenc_scheme, 0x63656E63)
      assert_eq(init_movie.tracks[0].cenc_per_sample_iv_size, 16)
      let media = dash_test_file(pkg, "chunk-stream\{stream}-1.m4s")
      assert_true(dash_test_contains(media, "senc"))
      let joined = dash_test_join(init, media)
      let segment = av_mov_open(joined).unwrap()
      let source_track = movie.tracks[if stream == 0 { svi } else { sai }]
      assert_eq(
        segment.tracks[0].samples.length(),
        source_track.samples.length(),
      )
      for i, sample in source_track.samples {
        let out = segment.tracks[0].samples[i]
        let ciphertext = hls_test_payload(joined, out)
        let plaintext = mov_decrypt_sample(
          segment.tracks[0],
          i,
          key,
          ciphertext,
        ).unwrap()
        assert_eq(plaintext, hls_test_payload(source, sample))
      }
    }
  }
}

///|
test "dash write: CENC rejects mismatched or invalid key material" {
  let source = hls_test_source()
  let key = b"0123456789abcdef"
  let kid = b"0123456789abcdef"
  assert_true(av_dash_write(source, key=Some(key)) is Err(_))
  assert_true(av_dash_write(source, kid=Some(kid)) is Err(_))
  assert_true(
    av_dash_write(source, key=Some(b"short"), kid=Some(kid)) is Err(_),
  )
  assert_true(
    av_dash_write(source, key=Some(key), kid=Some(b"short")) is Err(_),
  )
}

///|
test "dash write: rejects invalid input and segment time" {
  assert_true(av_dash_write(b"not an mp4") is Err(_))
  let source = hls_test_source()
  assert_true(av_dash_write(source, segment_time=0.0) is Err(_))
}
