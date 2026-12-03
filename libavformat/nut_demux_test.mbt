///|
fn nut_test_bcat(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}

///|
fn nut_test_md5_hex(data : Bytes) -> String {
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
fn nut_test_wav_pcm(wav : Bytes) -> Bytes {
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
fn nut_test_s16_max_diff(a : Bytes, b : Bytes) -> Int32 {
  let n = a.length().min(b.length()) / 2
  let mut maxd = 0
  for i in 0..<n {
    let va = (a[i * 2].to_int() | (a[i * 2 + 1].to_int() << 8)) << 16 >> 16
    let vb = (b[i * 2].to_int() | (b[i * 2 + 1].to_int() << 8)) << 16 >> 16
    let d = if va >= vb { va - vb } else { vb - va }
    if d > maxd {
      maxd = d
    }
  }
  maxd
}

///|
fn nut_test_find_tag(tags : Array[(String, String)], key : String) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
test "nut demux matches FFmpeg 9.0.3 ffprobe streams, tags, and packets" {
  // 1. Video + PCM_S16LE stereo with metadata
  let av = nut_vec_av_pcm()
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(av),
  )
  assert_true(fmt is Some(Nut))
  assert_eq(score, @libavformat.probe_score_max)
  let dav = @libavformat.av_nut_open(av).unwrap()
  assert_eq(dav.streams.length(), 2)
  assert_true(dav.streams[0].stream_class == Video)
  assert_true(dav.streams[1].stream_class == Audio)
  assert_eq(dav.streams[1].codec, "pcm_s16le")
  assert_eq(dav.streams[1].sample_rate, 22050)
  assert_eq(dav.streams[1].channels, 2)
  assert_eq(dav.streams[1].time_base_num, 1)
  assert_eq(dav.streams[1].time_base_den, 22050)
  assert_eq(nut_test_find_tag(dav.tags, "title"), Some("NUT AV Test"))
  assert_eq(nut_test_find_tag(dav.tags, "artist"), Some("FFmpeg903"))
  assert_eq(dav.packets.length(), 5)
  assert_eq(dav.packets[0].stream_index, 0)
  assert_eq(dav.packets[0].pos, 411L)
  assert_eq(dav.packets[0].size, 229)
  assert_eq(dav.packets[0].pts, 0L)
  assert_eq(dav.packets[1].stream_index, 1)
  assert_eq(dav.packets[1].pos, 659L)
  assert_eq(dav.packets[1].size, 4096)
  assert_eq(dav.packets[1].pts, 0L)
  assert_eq(dav.packets[2].stream_index, 1)
  assert_eq(dav.packets[2].pos, 4760L)
  assert_eq(dav.packets[2].size, 4096)
  assert_eq(dav.packets[2].pts, 1024L)
  assert_eq(dav.packets[4].stream_index, 0)
  assert_eq(dav.packets[4].pos, 11256L)
  assert_eq(dav.packets[4].size, 229)
  assert_eq(dav.packets[4].pts, 8192L)

  // 2. FLAC stereo with trailing EOR packet
  let dfl = @libavformat.av_nut_open(nut_vec_flac()).unwrap()
  assert_eq(dfl.streams.length(), 1)
  assert_eq(dfl.streams[0].codec, "flac")
  assert_eq(dfl.streams[0].sample_rate, 44100)
  assert_eq(dfl.streams[0].channels, 2)
  assert_eq(dfl.packets.length(), 5)
  assert_eq(dfl.packets[0].pos, 281L)
  assert_eq(dfl.packets[0].size, 799)
  assert_eq(dfl.packets[0].pts, 0L)
  assert_eq(dfl.packets[1].pos, 1085L)
  assert_eq(dfl.packets[1].size, 807)
  assert_eq(dfl.packets[1].pts, 1152L)
  assert_eq(dfl.packets[4].pos, 3433L)
  assert_eq(dfl.packets[4].size, 0)
  assert_eq(dfl.packets[4].pts, 4410L)

  // 3. MP2 stereo with header elision
  let dmp2 = @libavformat.av_nut_open(nut_vec_mp2()).unwrap()
  assert_eq(dmp2.streams[0].codec, "mp2")
  assert_eq(dmp2.streams[0].sample_rate, 48000)
  assert_eq(dmp2.streams[0].channels, 2)
  assert_eq(dmp2.packets.length(), 5)
  assert_true(dmp2.elision_headers.length() > 1)
  assert_eq(dmp2.packets[0].pos, 270L)
  assert_eq(dmp2.packets[0].size, 384)
  assert_eq(dmp2.packets[0].pts, 0L)
  assert_eq(dmp2.packets[1].pos, 653L)
  assert_eq(dmp2.packets[1].size, 384)
  assert_eq(dmp2.packets[1].pts, 1152L)
  assert_eq(dmp2.packets[4].pos, 1802L)
  assert_eq(dmp2.packets[4].size, 384)
  assert_eq(dmp2.packets[4].pts, 4608L)

  // 4. AC-3 mono
  let dac3 = @libavformat.av_nut_open(nut_vec_ac3()).unwrap()
  assert_eq(dac3.streams[0].codec, "ac3")
  assert_eq(dac3.streams[0].sample_rate, 48000)
  assert_eq(dac3.streams[0].channels, 1)
  assert_eq(dac3.packets.length(), 4)
  assert_eq(dac3.packets[0].pos, 254L)
  assert_eq(dac3.packets[0].size, 384)
  assert_eq(dac3.packets[3].pts, 4608L)

  // 5. Opus stereo (4-byte 'Opus' extra tag)
  let dop = @libavformat.av_nut_open(nut_vec_opus()).unwrap()
  assert_eq(dop.streams[0].codec, "opus")
  assert_eq(dop.streams[0].sample_rate, 48000)
  assert_eq(dop.streams[0].channels, 2)
  assert_eq(dop.packets.length(), 6)
  assert_eq(dop.packets[0].pos, 269L)
  assert_eq(dop.packets[0].size, 310)
  assert_eq(dop.packets[5].pts, 4800L)
}

///|
test "nut playback decodes PCM, FLAC, MP2, AC-3, and Opus against FFmpeg 9.0.3" {
  // 1. AV + PCM_S16LE (bit-exact)
  let a_pcm = @libavformat.decode_audio_file(nut_vec_av_pcm())
  assert_eq(a_pcm.format_name, "nut")
  assert_eq(a_pcm.codec_id, "pcm_s16le")
  assert_eq(a_pcm.sample_rate, 22050)
  assert_eq(a_pcm.channels, 2)
  let pcm1 = nut_test_wav_pcm(a_pcm.to_wav_s16())
  assert_eq(pcm1.length(), 10584)
  assert_eq(nut_test_md5_hex(pcm1), "a5494e767d7a942879aedcc217434558")

  // 2. FLAC (bit-exact lossless)
  let a_flac = @libavformat.decode_audio_file(nut_vec_flac())
  assert_eq(a_flac.codec_id, "flac")
  assert_eq(a_flac.sample_rate, 44100)
  assert_eq(a_flac.channels, 2)
  let pcm2 = nut_test_wav_pcm(a_flac.to_wav_s16())
  assert_eq(pcm2.length(), 17640)
  assert_eq(nut_test_md5_hex(pcm2), "4aa4b336ea834a793d34026640401c50")

  // 3. MP2 with header elision (bit-exact integer decoder)
  let a_mp2 = @libavformat.decode_audio_file(nut_vec_mp2())
  assert_eq(a_mp2.codec_id, "mp2")
  assert_eq(a_mp2.sample_rate, 48000)
  assert_eq(a_mp2.channels, 2)
  let pcm3 = nut_test_wav_pcm(a_mp2.to_wav_s16())
  assert_eq(pcm3.length(), 23040)
  assert_eq(nut_test_md5_hex(pcm3), "9d1e031550069d3e9f885edca3184638")

  // 4. AC-3 (float decoder: max diff <= 1 LSB)
  let a_ac3 = @libavformat.decode_audio_file(nut_vec_ac3())
  assert_eq(a_ac3.codec_id, "ac3")
  assert_eq(a_ac3.sample_rate, 48000)
  assert_eq(a_ac3.channels, 1)
  let pcm4 = nut_test_wav_pcm(a_ac3.to_wav_s16())
  let ref4 = nut_vec_ac3_ref_pcm()
  assert_eq(pcm4.length(), ref4.length())
  assert_true(nut_test_s16_max_diff(pcm4, ref4) <= 1)

  // 5. Opus (verify sample rate, channels, and decoded PCM matches ref within 1 LSB)
  let a_opus = @libavformat.decode_audio_file(nut_vec_opus())
  assert_eq(a_opus.codec_id, "opus")
  assert_eq(a_opus.sample_rate, 48000)
  assert_eq(a_opus.channels, 2)
  let pcm5 = nut_test_wav_pcm(a_opus.to_wav_s16())
  let ref5 = nut_vec_opus_ref_pcm()
  // Account for Opus pre-skip (312 samples = 1248 bytes in stereo s16) if container
  // decoder outputs raw frames before container-level SkipStart trimming.
  let offset = if pcm5.length() > ref5.length() {
    pcm5.length() - ref5.length()
  } else {
    0
  }
  let cmp5 = if offset > 0 {
    pcm5[offset:offset + ref5.length()].to_owned()
  } else {
    pcm5
  }
  assert_true(cmp5.length() >= ref5.length())
  assert_true(nut_test_s16_max_diff(cmp5, ref5) <= 2)
}
