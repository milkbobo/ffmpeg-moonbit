///|
fn nut_mux_test_md5_hex(data : Bytes) -> String {
  let dst : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(dst, data, data.length())
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for i in 0..<16 {
    let b = dst[i].to_int()
    sb.write_char(hex[(b >> 4) & 0x0F].to_int().unsafe_to_char())
    sb.write_char(hex[b & 0x0F].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn nut_mux_test_wav_pcm(wav : Bytes) -> Bytes {
  let mut pos = 12
  while pos + 8 <= wav.length() {
    let sz = wav[pos + 4].to_int() |
      (wav[pos + 5].to_int() << 8) |
      (wav[pos + 6].to_int() << 16) |
      (wav[pos + 7].to_int() << 24)
    if wav[pos] == b'd' &&
      wav[pos + 1] == b'a' &&
      wav[pos + 2] == b't' &&
      wav[pos + 3] == b'a' {
      return wav[pos + 8:pos + 8 + sz].to_owned()
    }
    pos = pos + 8 + sz + (sz & 1)
  }
  b""
}

///|
fn nut_mux_test_make_wav_audio(
  sr : Int32,
  ch : Int32,
  n : Int32,
) -> @libavformat.DecodedAudio raise @libavformat.MediaError {
  let w = @libavformat.wav_muxer_new(sr, ch, 16).unwrap()
  let interleaved : Array[Int32] = []
  for i in 0..<n {
    interleaved.push((i * 97 + 13) % 2001 - 1000)
    if ch == 2 {
      interleaved.push((i * 53 + 7) % 2001 - 1000)
    }
  }
  w.write_samples(interleaved)
  @libavformat.decode_audio_file(w.finish())
}

///|
test "nut mux PCM S16LE and S24LE roundtrip with metadata and multi-syncpoint" {
  // 10000 stereo samples = 40000 bytes (> 32768 max_distance -> multiple syncpoints)
  let audio = nut_mux_test_make_wav_audio(48000, 2, 10000)
  let nut_s16 = audio.to_nut_pcm(
    bits=16,
    tags=[("title", "NUT PCM Test"), ("artist", "MoonBit")],
  )
  assert_true(@libavformat.av_nut_probe(nut_s16))
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(nut_s16),
  )
  assert_true(fmt is Some(Nut))
  assert_eq(score, @libavformat.probe_score_max)

  let demux = @libavformat.av_nut_open(nut_s16).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "pcm_s16le")
  assert_eq(demux.streams[0].sample_rate, 48000)
  assert_eq(demux.streams[0].channels, 2)
  assert_true(demux.duration_us > 0L)
  let mut saw_title = false
  let mut saw_artist = false
  for kv in demux.tags {
    if kv.0 == "title" && kv.1 == "NUT PCM Test" {
      saw_title = true
    }
    if kv.0 == "artist" && kv.1 == "MoonBit" {
      saw_artist = true
    }
  }
  assert_true(saw_title)
  assert_true(saw_artist)

  let dec16 = @libavformat.decode_audio_file(nut_s16)
  assert_eq(dec16.format_name, "nut")
  assert_eq(dec16.sample_rate, 48000)
  assert_eq(dec16.channels, 2)
  assert_eq(dec16.samples[0].length(), 10000)
  assert_eq(
    nut_mux_test_md5_hex(nut_mux_test_wav_pcm(dec16.to_wav_s16())),
    nut_mux_test_md5_hex(nut_mux_test_wav_pcm(audio.to_wav_s16())),
  )

  // S24LE roundtrip
  let small = nut_mux_test_make_wav_audio(44100, 2, 1500)
  let nut_s24 = small.to_nut_pcm(bits=24)
  let dec24 = @libavformat.decode_audio_file(nut_s24)
  assert_eq(dec24.sample_rate, 44100)
  assert_eq(dec24.channels, 2)
  assert_eq(dec24.samples[0].length(), 1500)
  assert_eq(
    nut_mux_test_md5_hex(nut_mux_test_wav_pcm(dec24.to_wav_s16())),
    nut_mux_test_md5_hex(nut_mux_test_wav_pcm(small.to_wav_s16())),
  )
}

///|
test "nut mux multi-stream FLAC + AC-3 roundtrip and error handling" {
  // Remux FFmpeg 9.0.3 FLAC NUT packets alongside a newly encoded AC-3 stream
  let flac_nut = nut_vec_flac()
  let flac_orig = @libavformat.av_nut_open(flac_nut).unwrap()
  let flac_st = flac_orig.streams[0]
  let flac_cfg = @libavformat.NutAudioStreamConfig::new(
    "flac",
    flac_st.sample_rate,
    flac_st.channels,
    extradata=flac_st.extradata,
    tags=[("title", "Lossless Track")],
  )

  let rate = 48000
  let total_n = 3 * 1536
  let plane : FixedArray[Int32] = FixedArray::makei(total_n, i => {
    let t = i.to_double() / rate.to_double()
    (16000.0 * @math.sin(2.0 * 3.141592653589793 * 440.0 * t)).to_int()
  })
  let raw_ac3 = @libavcodec.ff_ac3_fixed_encode_stream([plane], rate, 96000, 4).unwrap()
  let ac3_track = @libavformat.av_ac3_open(raw_ac3).unwrap()
  let ac3_cfg = @libavformat.NutAudioStreamConfig::new("ac3", rate, 1)

  let muxer = @libavformat.NutMuxer::new(
    [flac_cfg, ac3_cfg],
    tags=[("title", "Dual Track NUT")],
  ).unwrap()
  for p in flac_orig.packets {
    if p.size > 0 {
      let pkt = flac_orig.packet_data(flac_nut, p).unwrap()
      muxer.write_packet(0, pkt, p.pts).unwrap()
    }
  }
  let mut a_pts = 0L
  for f in ac3_track.frames {
    let s = f.pos.to_int()
    let pkt = raw_ac3[s:s + f.size].to_owned()
    muxer.write_packet(1, pkt, a_pts).unwrap()
    a_pts = a_pts + 1536L
  }
  let nut = muxer.finish()

  let demux = @libavformat.av_nut_open(nut).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "flac")
  assert_eq(demux.streams[0].sample_rate, flac_st.sample_rate)
  assert_eq(demux.streams[1].codec, "ac3")
  assert_eq(demux.streams[1].sample_rate, rate)

  // Decode default audio stream (FLAC) bit-exact against FFmpeg 9.0.3 reference
  let dec_ref = @libavformat.decode_audio_file(flac_nut)
  let dec_flac = @libavformat.decode_audio_file(nut)
  assert_eq(dec_flac.codec_id, "flac")
  assert_eq(dec_flac.samples[0].length(), dec_ref.samples[0].length())
  assert_eq(
    nut_mux_test_md5_hex(nut_mux_test_wav_pcm(dec_flac.to_wav_s16())),
    nut_mux_test_md5_hex(nut_mux_test_wav_pcm(dec_ref.to_wav_s16())),
  )

  // Decode second stream (AC-3) via MediaFile + AudioDecoder
  let mf = @libavformat.MediaFile::open(nut)
  let ac3_dec = @libavformat.AudioDecoder::open(mf.streams()[1])
  let mut ac3_samples = 0
  while true {
    match mf.next_packet() {
      None => break
      Some(pkt) =>
        if pkt.stream_index == 1 {
          for fr in ac3_dec.decode(pkt) {
            ac3_samples = ac3_samples + fr.samples[0].length()
          }
        }
    }
  }
  assert_eq(ac3_samples, total_n)

  // Error checks
  assert_true(@libavformat.NutMuxer::new([]) is Err(_))
  assert_true(
    @libavformat.NutMuxer::new(
      [@libavformat.NutAudioStreamConfig::new("unknown_xyz", 48000, 2)],
    )
    is Err(_),
  )
}
