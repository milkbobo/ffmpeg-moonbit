///|
fn wv_test_bcat(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}

///|
fn wv_test_md5_hex(data : Bytes) -> String {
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
fn wv_test_wav_pcm(wav : Bytes) -> Bytes {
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
fn wv_test_decoded_s32le(audio : @libavformat.DecodedAudio) -> Bytes {
  let n = audio.samples[0].length()
  let ch = audio.channels
  let out : Array[Byte] = []
  for i in 0..<n {
    for c in 0..<ch {
      let scaled = audio.samples[c][i] * 2147483648.0
      let v = if scaled >= 0.0 {
        (scaled + 0.5).to_int64()
      } else {
        (scaled - 0.5).to_int64()
      }
      let clamped = if v < -2147483648L {
        -2147483648L
      } else if v > 2147483647L {
        2147483647L
      } else {
        v
      }
      let u = clamped.to_int().reinterpret_as_uint()
      out.push((u & 0xFFU).to_byte())
      out.push(((u >> 8) & 0xFFU).to_byte())
      out.push(((u >> 16) & 0xFFU).to_byte())
      out.push(((u >> 24) & 0xFFU).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn wv_test_find_tag(tags : Array[(String, String)], key : String) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
test "wv demux matches FFmpeg 9.0.3 ffprobe metadata and packets" {
  // 1. Stereo 16-bit with APEv2 tags
  let s16 = wv_vec_stereo16()
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(s16),
  )
  assert_true(fmt is Some(Wv))
  assert_eq(score, @libavformat.probe_score_max)
  let d16 = @libavformat.av_wv_open(s16).unwrap()
  assert_eq(d16.sample_rate, 44100)
  assert_eq(d16.channels, 2)
  assert_eq(d16.bits_per_sample, 16)
  assert_eq(d16.total_samples, 5292L)
  assert_eq(wv_test_find_tag(d16.tags, "title"), Some("WV Stereo"))
  assert_eq(wv_test_find_tag(d16.tags, "artist"), Some("FFmpeg903"))
  assert_eq(wv_test_find_tag(d16.tags, "comment"), Some("APEv2Test"))
  assert_eq(wv_test_find_tag(d16.tags, "encoder"), Some("Lavf63.1.102"))
  assert_eq(d16.packets.length(), 3)
  let exp16 = [
    (0L, 2112, 0L, 2048),
    (2112L, 2052, 2048L, 2048),
    (4164L, 1220, 4096L, 1196),
  ]
  for i in 0..<3 {
    assert_eq(d16.packets[i].pos, exp16[i].0)
    assert_eq(d16.packets[i].size, exp16[i].1)
    assert_eq(d16.packets[i].pts, exp16[i].2)
    assert_eq(d16.packets[i].duration, exp16[i].3)
  }

  // 2. Mono 24-bit
  let m24 = wv_vec_mono24()
  let d24 = @libavformat.av_wv_open(m24).unwrap()
  assert_eq(d24.sample_rate, 48000)
  assert_eq(d24.channels, 1)
  assert_eq(d24.bits_per_sample, 24)
  assert_eq(d24.total_samples, 3840L)
  assert_eq(d24.packets.length(), 3)
  let exp24 = [
    (0L, 794, 0L, 1536),
    (794L, 788, 1536L, 1536),
    (1582L, 440, 3072L, 768),
  ]
  for i in 0..<3 {
    assert_eq(d24.packets[i].pos, exp24[i].0)
    assert_eq(d24.packets[i].size, exp24[i].1)
    assert_eq(d24.packets[i].pts, exp24[i].2)
    assert_eq(d24.packets[i].duration, exp24[i].3)
  }

  // 3. 5.1 multichannel packet stitching (subblock 0x0D)
  let mc = wv_vec_51()
  let dmc = @libavformat.av_wv_open(mc).unwrap()
  assert_eq(dmc.sample_rate, 48000)
  assert_eq(dmc.channels, 6)
  assert_eq(dmc.bits_per_sample, 16)
  assert_eq(dmc.total_samples, 2400L)
  assert_eq(dmc.packets.length(), 3)
  let expmc = [
    (0L, 1372, 0L, 1024),
    (1372L, 1052, 1024L, 1024),
    (2424L, 562, 2048L, 352),
  ]
  for i in 0..<3 {
    assert_eq(dmc.packets[i].pos, expmc[i].0)
    assert_eq(dmc.packets[i].size, expmc[i].1)
    assert_eq(dmc.packets[i].pts, expmc[i].2)
    assert_eq(dmc.packets[i].duration, expmc[i].3)
    assert_true(dmc.packets[i].block_count > 1)
  }

  // 4. Custom non-standard sample rate (20000 Hz, subblock 0x27)
  let cr = wv_vec_custom_rate()
  let dcr = @libavformat.av_wv_open(cr).unwrap()
  assert_eq(dcr.sample_rate, 20000)
  assert_eq(dcr.channels, 1)
  assert_eq(dcr.total_samples, 1600L)
  assert_eq(dcr.packets.length(), 2)
  assert_eq(dcr.packets[0].pos, 0L)
  assert_eq(dcr.packets[0].size, 504)
  assert_eq(dcr.packets[1].pos, 504L)
  assert_eq(dcr.packets[1].size, 500)
}

///|
test "wv playback pipeline decodes bit-exact against FFmpeg 9.0.3" {
  // 16-bit stereo
  let a16 = @libavformat.decode_audio_file(wv_vec_stereo16())
  assert_eq(a16.format_name, "wv")
  assert_eq(a16.codec_id, "wavpack")
  assert_eq(a16.sample_rate, 44100)
  assert_eq(a16.channels, 2)
  let pcm16 = wv_test_wav_pcm(a16.to_wav_s16())
  assert_eq(pcm16.length(), 21168)
  assert_eq(wv_test_md5_hex(pcm16), "5b3ee889efc32f77ee853bedc81140b8")

  // 24-bit mono
  let a24 = @libavformat.decode_audio_file(wv_vec_mono24())
  assert_eq(a24.sample_rate, 48000)
  assert_eq(a24.channels, 1)
  let pcm24 = wv_test_decoded_s32le(a24)
  assert_eq(pcm24.length(), 15360)
  assert_eq(wv_test_md5_hex(pcm24), "f3cbb2ef85ce9327231cc630a55f7064")

  // Custom 20 kHz mono
  let acr = @libavformat.decode_audio_file(wv_vec_custom_rate())
  assert_eq(acr.sample_rate, 20000)
  assert_eq(acr.channels, 1)
  let pcm_cr = wv_test_wav_pcm(acr.to_wav_s16())
  assert_eq(pcm_cr.length(), 3200)
  assert_eq(wv_test_md5_hex(pcm_cr), "7d54f7704e00ead8c262cb64389e092a")
}

///|
test "wv mux remuxes FFmpeg 9.0.3 bit-exact and roundtrips DecodedAudio" {
  // Exact byte-for-byte remux of FFmpeg 9.0.3's wv_stereo16.wv (including APEv2)
  let orig = wv_vec_stereo16()
  let demux = @libavformat.av_wv_open(orig).unwrap()
  let pkts : Array[Bytes] = []
  for p in demux.packets {
    pkts.push(demux.packet_data(orig, p).unwrap())
  }
  let remuxed = @libavformat.av_wv_mux(pkts, tags=demux.tags).unwrap()
  assert_eq(remuxed.length(), orig.length())
  assert_eq(wv_test_md5_hex(remuxed), wv_test_md5_hex(orig))

  // Roundtrip DecodedAudio::to_wv (16-bit + APEv2 tags)
  let decoded = @libavformat.decode_audio_file(orig)
  let written = decoded.to_wv(
    bits=16,
    block_samples=2048,
    tags=[("title", "Roundtrip"), ("artist", "MoonBit")],
  )
  let re = @libavformat.av_wv_open(written).unwrap()
  assert_eq(re.sample_rate, 44100)
  assert_eq(re.channels, 2)
  assert_eq(re.total_samples, 5292L)
  assert_eq(wv_test_find_tag(re.tags, "title"), Some("Roundtrip"))
  assert_eq(wv_test_find_tag(re.tags, "artist"), Some("MoonBit"))
  let back = @libavformat.decode_audio_file(written)
  assert_eq(
    wv_test_md5_hex(wv_test_wav_pcm(back.to_wav_s16())),
    "5b3ee889efc32f77ee853bedc81140b8",
  )
}
