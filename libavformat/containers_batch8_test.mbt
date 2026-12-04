///|
fn b8_s16le_bytes(samples : Array[Array[Double]], channels : Int32) -> Bytes {
  let n = samples[0].length()
  let out : Array[Byte] = Array(capacity=n * channels * 2)
  for i = 0; i < n; i = i + 1 {
    for ch = 0; ch < channels; ch = ch + 1 {
      let scaled = samples[ch][i] * 32768.0
      let mut s = if scaled >= 0.0 {
        (scaled + 0.5).to_int()
      } else {
        (scaled - 0.5).to_int()
      }
      if s > 32767 {
        s = 32767
      } else if s < -32768 {
        s = -32768
      }
      out.push((s & 0xff).to_byte())
      out.push(((s >> 8) & 0xff).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn b8_s16le_trunc_bytes(
  samples : Array[Array[Double]],
  channels : Int32,
) -> Bytes {
  let n = samples[0].length()
  let out : Array[Byte] = Array(capacity=n * channels * 2)
  for i = 0; i < n; i = i + 1 {
    for ch = 0; ch < channels; ch = ch + 1 {
      let raw = (samples[ch][i] * 2147483648.0).to_int64()
      let mut s = (raw >> 16).to_int()
      if s > 32767 {
        s = 32767
      } else if s < -32768 {
        s = -32768
      }
      out.push((s & 0xff).to_byte())
      out.push(((s >> 8) & 0xff).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn b8_md5_hex(data : Bytes) -> String {
  let digest : FixedArray[Byte] = FixedArray::make(16, (0 : Byte))
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let buf = StringBuilder()
  for i = 0; i < 16; i = i + 1 {
    let v = digest[i].to_int()
    buf.write_char(hex[v >> 4].to_int().unsafe_to_char())
    buf.write_char(hex[v & 15].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn b8_decode_stream(
  blob : Bytes,
  stream_index : Int32,
) -> (Array[Array[Double]], Int32, Int32) raise @libavformat.MediaError {
  let mf = @libavformat.MediaFile::open(blob)
  let dec = mf.audio_decoder(stream_index)
  let chs = dec.channels()
  let out : Array[Array[Double]] = Array::makei(chs, _ => [])
  while mf.next_packet() is Some(pkt) {
    if pkt.stream_index != stream_index {
      continue
    }
    match dec.decode(pkt) {
      Some(frame) =>
        for ch = 0; ch < chs; ch = ch + 1 {
          for v in frame.samples[ch] {
            out[ch].push(v)
          }
        }
      None => ()
    }
  }
  (out, dec.channels(), dec.sample_rate())
}

///|
test "cri aax and square enix scd demux match FFmpeg 9.0.3 MD5s" {
  // 1. CRI AAX dual-segment seamless ADX inside @UTF table
  let aax = vec_aax_dual()
  let (f_aax, s_aax) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(aax),
  )
  assert_true(f_aax is Some(Aax))
  assert_eq(s_aax, @libavformat.probe_score_max)

  let ad = @libavformat.av_aax_open(aax).unwrap()
  assert_eq(ad.segment_count, 2)
  assert_eq(ad.channels, 2)
  assert_eq(ad.sample_rate, 22050)
  assert_eq(ad.packets.length(), 6)
  assert_true(ad.packets[0].new_extradata is None)
  assert_true(ad.packets[3].new_extradata is Some(_))

  let dec_aax = @libavformat.decode_audio_file(aax)
  assert_eq(dec_aax.format_name, "aax")
  assert_eq(dec_aax.codec_id, "adpcm_adx")
  assert_eq(dec_aax.sample_rate, 22050)
  assert_eq(dec_aax.channels, 2)
  assert_eq(dec_aax.samples[0].length(), 192)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_aax.samples, dec_aax.channels)),
    ref_md5_aax_dual_pcm(),
  )

  // 2. Square Enix SCD single-track PCM_S16BE full 256B MD5
  let scd_p = vec_scd_pcm()
  let (f_sp, s_sp) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(scd_p),
  )
  assert_true(f_sp is Some(Scd))
  assert_eq(s_sp, @libavformat.probe_score_max)
  let dec_sp = @libavformat.decode_audio_file(scd_p)
  assert_eq(dec_sp.format_name, "scd")
  assert_eq(dec_sp.codec_id, "pcm_s16be")
  assert_eq(dec_sp.sample_rate, 44100)
  assert_eq(dec_sp.channels, 2)
  assert_eq(dec_sp.samples[0].length(), 64)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_sp.samples, dec_sp.channels)),
    ref_md5_scd_pcm_pcm(),
  )

  // 3. Square Enix SCD dual-track (PCM_S16BE + MP3 with +1 sample_rate fix & metadata)
  let scd_m = vec_scd_multi()
  let sd = @libavformat.av_scd_open(scd_m).unwrap()
  assert_eq(sd.tracks.length(), 2)
  assert_eq(sd.tracks[0].codec, "pcm_s16be")
  assert_eq(sd.tracks[0].sample_rate, 44100)
  assert_eq(sd.tracks[0].loop_start, 10)
  assert_eq(sd.tracks[0].loop_end, 50)
  assert_eq(sd.tracks[1].codec, "mp3")
  assert_eq(sd.tracks[1].sample_rate, 44100)

  let (s0, s0_ch, s0_sr) = b8_decode_stream(scd_m, 0)
  assert_eq(s0_ch, 2)
  assert_eq(s0_sr, 44100)
  assert_eq(s0[0].length(), 64)
  let s0_pcm = b8_s16le_bytes(s0, s0_ch)
  // Full 256B matches single-track reference; first 8B matches stock scd.c round-robin stop
  assert_eq(b8_md5_hex(s0_pcm), ref_md5_scd_pcm_pcm())
  assert_eq(b8_md5_hex(s0_pcm[:8].to_owned()), ref_md5_scd_multi_pcm())

  // Track 1: MP3 elementary stream byte-for-byte match + decodable
  let mp3_raw : Array[Byte] = []
  for p in sd.packets {
    if p.stream_index == 1 {
      for b in p.data {
        mp3_raw.push(b)
      }
    }
  }
  assert_eq(
    b8_md5_hex(Bytes::from_array(mp3_raw)),
    ref_stream_md5_scd_multi_mp3(),
  )
  let (s1, s1_ch, s1_sr) = b8_decode_stream(scd_m, 1)
  assert_eq(s1_ch, 2)
  assert_eq(s1_sr, 44100)
  assert_true(s1[0].length() >= 2304)

  // Error rejection
  assert_true(@libavformat.av_aax_open(b"@UTF") is Err(_))
  assert_true(@libavformat.av_scd_open(b"SEDBSSCF") is Err(_))
}

///|
test "thp, capcom mca, and redspark adpcm_thp containers match FFmpeg 9.0.3 MD5s" {
  // 1. Nintendo THP v1.1 (video + stereo native adpcm_thp)
  let thp = vec_thp_av()
  let (f_t, s_t) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(thp),
  )
  assert_true(f_t is Some(Thp))
  assert_eq(s_t, @libavformat.probe_score_max)
  let td = @libavformat.av_thp_open(thp).unwrap()
  assert_eq(td.streams.length(), 2)
  assert_eq(td.streams[0].codec, "thp")
  assert_eq(td.streams[0].width, 16)
  assert_eq(td.streams[0].height, 16)
  assert_eq(td.streams[1].codec, "adpcm_thp")
  assert_eq(td.packets.length(), 4)

  let (t1, t1_ch, t1_sr) = b8_decode_stream(thp, 1)
  assert_eq(t1_ch, 2)
  assert_eq(t1_sr, 32000)
  assert_eq(t1[0].length(), 56)
  assert_eq(b8_md5_hex(b8_s16le_bytes(t1, t1_ch)), ref_md5_thp_av_pcm())

  // 2. Capcom MCA v4 stereo adpcm_thp_le + loop metadata
  let m4 = vec_mca_v4()
  let (f_m, s_m) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(m4),
  )
  assert_true(f_m is Some(Mca))
  assert_eq(s_m, @libavformat.probe_score_max / 3 * 2)
  let md4 = @libavformat.av_mca_open(m4).unwrap()
  assert_eq(md4.metadata.length(), 2)
  assert_eq(md4.metadata[0].0, "loop_start")
  assert_eq(md4.metadata[1].0, "loop_end")
  let dec_m4 = @libavformat.decode_audio_file(m4)
  assert_eq(dec_m4.format_name, "mca")
  assert_eq(dec_m4.codec_id, "adpcm_thp_le")
  assert_eq(dec_m4.sample_rate, 32000)
  assert_eq(dec_m4.channels, 2)
  assert_eq(dec_m4.samples[0].length(), 56)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_m4.samples, dec_m4.channels)),
    ref_md5_mca_v4_pcm(),
  )

  // 3. Capcom MCA v5 mono adpcm_thp_le (v5 non-adjacent data_start pointer)
  let dec_m5 = @libavformat.decode_audio_file(vec_mca_v5())
  assert_eq(dec_m5.format_name, "mca")
  assert_eq(dec_m5.codec_id, "adpcm_thp_le")
  assert_eq(dec_m5.sample_rate, 24000)
  assert_eq(dec_m5.channels, 1)
  assert_eq(dec_m5.samples[0].length(), 84)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_m5.samples, dec_m5.channels)),
    ref_md5_mca_v5_pcm(),
  )

  // 4. RedSpark encrypted 4KB header + stereo adpcm_thp
  let rs = vec_redspark_thp()
  let (f_r, s_r) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(rs),
  )
  assert_true(f_r is Some(RedSpark))
  assert_eq(s_r, @libavformat.probe_score_max)
  let dec_r = @libavformat.decode_audio_file(rs)
  assert_eq(dec_r.format_name, "redspark")
  assert_eq(dec_r.codec_id, "adpcm_thp")
  assert_eq(dec_r.sample_rate, 32000)
  assert_eq(dec_r.channels, 2)
  assert_eq(dec_r.samples[0].length(), 56)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_r.samples, dec_r.channels)),
    ref_md5_redspark_thp_pcm(),
  )

  // Error rejection
  assert_true(@libavformat.av_thp_open(b"THP\x00") is Err(_))
  assert_true(@libavformat.av_mca_open(b"MADP") is Err(_))
  assert_true(@libavformat.av_redspark_open(b"RedSpark") is Err(_))
}

///|
test "svs, black ops boa, and sdx 8/16/24/32-bit unsigned pcm match FFmpeg 9.0.3 MD5s" {
  // 1. Square Enix SVS stereo adpcm_psx (pitch 3763 -> 44098 Hz)
  let svs = vec_svs_psx()
  let (f_svs, s_svs) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(svs),
  )
  assert_true(f_svs is Some(Svs))
  assert_eq(s_svs, @libavformat.probe_score_max / 3)
  let dec_svs = @libavformat.decode_audio_file(svs)
  assert_eq(dec_svs.format_name, "svs")
  assert_eq(dec_svs.codec_id, "adpcm_psx")
  assert_eq(dec_svs.sample_rate, 44098)
  assert_eq(dec_svs.channels, 2)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_svs.samples, dec_svs.channels)),
    ref_md5_svs_psx_pcm(),
  )

  // 2. Black Ops Audio (BOA) stereo adpcm_ms
  let boa = vec_boa_ms()
  let (f_boa, s_boa) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(boa),
  )
  assert_true(f_boa is Some(Boa))
  assert_eq(s_boa, @libavformat.probe_score_extension)
  let dec_boa = @libavformat.decode_audio_file(boa)
  assert_eq(dec_boa.format_name, "boa")
  assert_eq(dec_boa.codec_id, "adpcm_ms")
  assert_eq(dec_boa.sample_rate, 22050)
  assert_eq(dec_boa.channels, 2)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_boa.samples, dec_boa.channels)),
    ref_md5_boa_ms_pcm(),
  )

  // 3. Sample Dump eXchange (SDX) 8/16/24/32-bit unsigned LE PCM
  let sdx8 = vec_sdx_u8()
  let (f_sdx, s_sdx) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(sdx8),
  )
  assert_true(f_sdx is Some(Sdx))
  assert_eq(s_sdx, @libavformat.probe_score_extension)
  let dec_s8 = @libavformat.decode_audio_file(sdx8)
  assert_eq(dec_s8.format_name, "sdx")
  assert_eq(dec_s8.codec_id, "pcm_u8")
  assert_eq(dec_s8.sample_rate, 16000)
  assert_eq(dec_s8.channels, 1)
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_s8.samples, dec_s8.channels)),
    ref_md5_sdx_u8_pcm(),
  )

  let dec_s16 = @libavformat.decode_audio_file(vec_sdx_u16())
  assert_eq(dec_s16.codec_id, "pcm_u16le")
  assert_eq(
    b8_md5_hex(b8_s16le_bytes(dec_s16.samples, dec_s16.channels)),
    ref_md5_sdx_u16_pcm(),
  )

  let dec_s24 = @libavformat.decode_audio_file(vec_sdx_u24())
  assert_eq(dec_s24.codec_id, "pcm_u24le")
  assert_eq(
    b8_md5_hex(b8_s16le_trunc_bytes(dec_s24.samples, dec_s24.channels)),
    ref_md5_sdx_u24_pcm(),
  )

  let dec_s32 = @libavformat.decode_audio_file(vec_sdx_u32())
  assert_eq(dec_s32.codec_id, "pcm_u32le")
  assert_eq(
    b8_md5_hex(b8_s16le_trunc_bytes(dec_s32.samples, dec_s32.channels)),
    ref_md5_sdx_u32_pcm(),
  )

  // Error rejection
  assert_true(@libavformat.av_svs_open(b"SVS\x00") is Err(_))
  assert_true(@libavformat.av_boa_open(b"\x01\x00\x00\x00") is Err(_))
  assert_true(@libavformat.av_sdx_open(b"SDX:") is Err(_))
}
