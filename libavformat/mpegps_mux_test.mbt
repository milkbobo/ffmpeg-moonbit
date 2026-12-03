///|
fn mps_mux_test_md5_hex(data : Bytes) -> String {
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
fn mps_mux_test_wav_pcm(wav : Bytes) -> Bytes {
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
fn mps_mux_test_decoded_s32le(audio : @libavformat.DecodedAudio) -> Bytes {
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
test "mpegps mux 16-bit and 24-bit DVD LPCM roundtrips bit-exact" {
  // 1. 16-bit stereo 44.1 kHz DVD LPCM
  let orig16 = @libavformat.decode_audio_file(wv_vec_stereo16())
  let vob16 = orig16.to_mpegps_lpcm(bits=16)
  let (fmt16, score16) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(vob16),
  )
  assert_true(fmt16 is Some(MpegPs))
  assert_true(score16 >= @libavformat.probe_score_extension)
  let d16 = @libavformat.av_mpegps_open(vob16).unwrap()
  assert_eq(d16.streams.length(), 1)
  assert_eq(d16.streams[0].id, 0xA0)
  assert_eq(d16.streams[0].codec, "pcm_dvd")
  let back16 = @libavformat.decode_audio_file(vob16)
  assert_eq(back16.format_name, "mpeg")
  assert_eq(back16.codec_id, "pcm_dvd")
  assert_eq(back16.sample_rate, 44100)
  assert_eq(back16.channels, 2)
  assert_eq(
    mps_mux_test_md5_hex(mps_mux_test_wav_pcm(back16.to_wav_s16())),
    "5b3ee889efc32f77ee853bedc81140b8",
  )

  // 2. 24-bit mono 48 kHz DVD LPCM
  let orig24 = @libavformat.decode_audio_file(wv_vec_mono24())
  let vob24 = orig24.to_mpegps_lpcm(bits=24)
  let d24 = @libavformat.av_mpegps_open(vob24).unwrap()
  assert_eq(d24.streams[0].codec, "pcm_dvd")
  let back24 = @libavformat.decode_audio_file(vob24)
  assert_eq(back24.sample_rate, 48000)
  assert_eq(back24.channels, 1)
  let pcm24 = mps_mux_test_decoded_s32le(back24)
  assert_eq(pcm24.length(), 15360)
  assert_eq(mps_mux_test_md5_hex(pcm24), "f3cbb2ef85ce9327231cc630a55f7064")
}

///|
test "mpegps mux AC-3 and MP2 roundtrips through demuxer and playback" {
  // 1. AC-3 via Private Stream 1 (0x80)
  let rate = 48000
  let total_n = 3 * 1536
  let plane : FixedArray[Int32] = FixedArray::makei(total_n, i => {
    let t = i.to_double() / rate.to_double()
    (16000.0 * @math.sin(2.0 * 3.141592653589793 * 440.0 * t)).to_int()
  })
  let raw_ac3 = @libavcodec.ff_ac3_fixed_encode_stream([plane], rate, 96000, 4).unwrap()
  let ac3_track = @libavformat.av_ac3_open(raw_ac3).unwrap()
  let ac3_pkts : Array[(Bytes, Int64)] = []
  for idx, f in ac3_track.frames {
    let s = f.pos.to_int()
    let pts = idx.to_int64() * 1536L * 90000L / 48000L
    ac3_pkts.push((raw_ac3[s:s + f.size].to_owned(), pts))
  }
  let vob_ac3 = @libavformat.av_mpegps_mux_audio(
    @libavformat.MpegPsStreamConfig::new("ac3", 48000, 1, bit_rate=96000),
    ac3_pkts,
  ).unwrap()
  let dac3 = @libavformat.av_mpegps_open(vob_ac3).unwrap()
  assert_eq(dac3.streams.length(), 1)
  assert_eq(dac3.streams[0].id, 0x80)
  assert_eq(dac3.streams[0].codec, "ac3")
  assert_eq(dac3.packets.length(), 3)
  assert_eq(dac3.packets[0].pts, 0L)
  assert_eq(dac3.packets[1].pts, 2880L)
  let dec_ac3 = @libavformat.decode_audio_file(vob_ac3)
  assert_eq(dec_ac3.codec_id, "ac3")
  assert_eq(dec_ac3.samples[0].length(), 3 * 1536)

  // 2. MP2 via standard MPEG audio stream (0xC0) reusing NUT MP2 reference frames
  let nut_mp2 = nut_vec_mp2()
  let dnut = @libavformat.av_nut_open(nut_mp2).unwrap()
  let mp2_pkts : Array[(Bytes, Int64)] = []
  for p in dnut.packets {
    let payload = dnut.packet_data(nut_mp2, p).unwrap()
    let pts = p.pts * 90000L / 48000L
    mp2_pkts.push((payload, pts))
  }
  let mpg_mp2 = @libavformat.av_mpegps_mux_audio(
    @libavformat.MpegPsStreamConfig::new("mp2", 48000, 2, bit_rate=128000),
    mp2_pkts,
  ).unwrap()
  let dmp2 = @libavformat.av_mpegps_open(mpg_mp2).unwrap()
  assert_eq(dmp2.streams[0].id, 0x1C0)
  assert_eq(dmp2.streams[0].codec, "mp2")
  assert_eq(dmp2.packets.length(), 5)
  let dec_mp2 = @libavformat.decode_audio_file(mpg_mp2)
  assert_eq(dec_mp2.codec_id, "mp2")
  assert_eq(
    mps_mux_test_md5_hex(mps_mux_test_wav_pcm(dec_mp2.to_wav_s16())),
    "9d1e031550069d3e9f885edca3184638",
  )
}
