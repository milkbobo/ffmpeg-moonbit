///|
fn b6_s16le_bytes(dec : @libavformat.DecodedAudio) -> Bytes {
  let chs = dec.channels
  let n = dec.samples[0].length()
  let out : Array[Byte] = Array(capacity=n * chs * 2)
  for i = 0; i < n; i = i + 1 {
    for ch = 0; ch < chs; ch = ch + 1 {
      let scaled = dec.samples[ch][i] * 32768.0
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
fn b6_md5_hex(data : Bytes) -> String {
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
test "dtshd demux and FFmpeg 9.0.3 exact PCM MD5 verification" {
  let blob = vec_dtshd_stereo()
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(blob),
  )
  assert_true(fmt is Some(Dtshd))
  assert_eq(score, @libavformat.probe_score_max)

  let d = @libavformat.av_dtshd_open(blob).unwrap()
  assert_eq(d.sample_rate, 48000)
  assert_eq(d.channels, 2)
  assert_eq(d.duration, 2048L)
  assert_eq(d.orig_nb_samples, 2048L)
  assert_eq(d.initial_padding, 0)
  assert_eq(d.metadata.length(), 1)
  assert_eq(d.metadata[0].0, "fileinfo")
  assert_eq(d.metadata[0].1, "MoonBit DTS-HD test")
  assert_eq(d.frames.length(), 4)

  // Verify extracted DTS elementary stream matches FFmpeg 9.0.3 `-c:a copy`
  // byte-for-byte, and decoded PCM matches raw DTS decoding bit-for-bit.
  let raw_dts_arr : Array[Byte] = []
  for f in d.frames {
    let start = f.pos.to_int()
    for i = 0; i < f.size; i = i + 1 {
      raw_dts_arr.push(blob[start + i])
    }
  }
  let raw_dts = Bytes::from_array(raw_dts_arr)
  assert_eq(b6_md5_hex(raw_dts), ref_stream_md5_dtshd_stereo())

  let dec = @libavformat.decode_audio_file(blob)
  assert_eq(dec.format_name, "dtshd")
  assert_eq(dec.codec_id, "dts")
  assert_eq(dec.sample_rate, 48000)
  assert_eq(dec.channels, 2)
  assert_eq(dec.samples[0].length(), 2048)
  let dec_raw = @libavformat.decode_audio_file(raw_dts)
  assert_eq(b6_s16le_bytes(dec), b6_s16le_bytes(dec_raw))

  // Error rejection
  assert_true(@libavformat.av_dtshd_open(b"DTSHDHDR") is Err(_))
  assert_true(@libavformat.av_dtshd_open(b"NOPE") is Err(_))
}

///|
test "swf audio demux (FWS/CWS, Stream/DefineSound) and mux round-trip" {
  // 1. FFmpeg 9.0.3 native FWS MP3 stereo
  let fws_mp3 = vec_swf_fws_mp3()
  let (fmt1, score1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(fws_mp3),
  )
  assert_true(fmt1 is Some(Swf))
  assert_eq(score1, @libavformat.probe_score_extension + 1)
  let d1 = @libavformat.av_swf_open(fws_mp3).unwrap()
  assert_eq(d1.compressed, false)
  assert_eq(d1.codec, "mp3")
  assert_eq(d1.sample_rate, 44100)
  assert_eq(d1.channels, 2)
  assert_true(d1.packets.length() >= 3)
  let mp3_pkts : Array[Bytes] = []
  let raw_mp3_arr : Array[Byte] = []
  for p in d1.packets {
    mp3_pkts.push(p.data)
    for b in p.data {
      raw_mp3_arr.push(b)
    }
  }
  assert_eq(
    b6_md5_hex(Bytes::from_array(raw_mp3_arr)),
    ref_stream_md5_swf_fws_mp3(),
  )

  let dec1 = @libavformat.decode_audio_file(fws_mp3)
  assert_eq(dec1.format_name, "swf")
  assert_eq(dec1.codec_id, "mp3")
  assert_eq(dec1.sample_rate, 44100)
  assert_eq(dec1.channels, 2)
  assert_eq(dec1.samples[0].length(), 5760)
  let dec1_pcm = b6_s16le_bytes(dec1)

  // 1b. Mux back with av_swf_mux (FWS v4 and AVM2 v9) and verify byte-exact
  //     wire match against FFmpeg 9.0.3 swfenc.c + identical PCM round-trip
  let remuxed = @libavformat.av_swf_mux(44100, 2, mp3_pkts).unwrap()
  assert_eq(remuxed, fws_mp3)
  let remux_dec = @libavformat.decode_audio_file(remuxed)
  assert_eq(b6_s16le_bytes(remux_dec), dec1_pcm)

  let avm2_swf = @libavformat.av_swf_mux(44100, 2, mp3_pkts, avm2=true).unwrap()
  let avm2_d = @libavformat.av_swf_open(avm2_swf).unwrap()
  assert_eq(avm2_d.version, 9)
  assert_eq(avm2_d.packets.length(), d1.packets.length())
  let avm2_dec = @libavformat.decode_audio_file(avm2_swf)
  assert_eq(b6_s16le_bytes(avm2_dec), dec1_pcm)

  // 2. Compressed CWS SWF with SoundStreamHead2 PCM s16le mono
  let cws_pcm = vec_swf_cws_pcm16()
  let (fmt2, score2) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(cws_pcm),
  )
  assert_true(fmt2 is Some(Swf))
  assert_eq(score2, @libavformat.probe_score_max / 4 + 1)
  let d2 = @libavformat.av_swf_open(cws_pcm).unwrap()
  assert_eq(d2.compressed, true)
  assert_eq(d2.codec, "pcm_s16le")
  assert_eq(d2.sample_rate, 22050)
  assert_eq(d2.channels, 1)
  let dec2 = @libavformat.decode_audio_file(cws_pcm)
  assert_eq(dec2.samples[0].length(), 128)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec2)), ref_md5_swf_cws_pcm16())

  // 3. FWS DefineSound PCM u8 stereo
  let ds_pcm8 = vec_swf_definesound_pcm8()
  let dec3 = @libavformat.decode_audio_file(ds_pcm8)
  assert_eq(dec3.format_name, "swf")
  assert_eq(dec3.codec_id, "pcm_u8")
  assert_eq(dec3.sample_rate, 11025)
  assert_eq(dec3.channels, 2)
  assert_eq(dec3.samples[0].length(), 64)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec3)), ref_md5_swf_definesound_pcm8())

  // 4. FWS DefineSound ADPCM_SWF mono
  let ds_adpcm = vec_swf_definesound_adpcm()
  let dec4 = @libavformat.decode_audio_file(ds_adpcm)
  assert_eq(dec4.format_name, "swf")
  assert_eq(dec4.codec_id, "adpcm_swf")
  assert_eq(dec4.sample_rate, 22050)
  assert_eq(dec4.channels, 1)
  assert_eq(dec4.samples[0].length(), 4096)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec4)), ref_md5_swf_definesound_adpcm())

  // Error rejection
  assert_true(@libavformat.av_swf_open(b"NOPE") is Err(_))
  assert_true(@libavformat.av_swf_mux(48000, 2, mp3_pkts) is Err(_))
  assert_true(@libavformat.av_swf_mux(44100, 3, mp3_pkts) is Err(_))
  assert_true(@libavformat.av_swf_mux(44100, 2, []) is Err(_))
}

///|
test "epaf, pvf, and sds demux and FFmpeg 9.0.3 exact PCM MD5 verification" {
  // 1. EPAF little-endian s16 stereo
  let epaf_le = vec_epaf_le_s16()
  let (f_e1, s_e1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(epaf_le),
  )
  assert_true(f_e1 is Some(Epaf))
  assert_eq(s_e1, @libavformat.probe_score_max / 4 * 3)
  let dec_e1 = @libavformat.decode_audio_file(epaf_le)
  assert_eq(dec_e1.format_name, "epaf")
  assert_eq(dec_e1.codec_id, "pcm_s16le")
  assert_eq(dec_e1.sample_rate, 44100)
  assert_eq(dec_e1.channels, 2)
  assert_eq(dec_e1.samples[0].length(), 48)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_e1)), ref_md5_epaf_le_s16())

  // 2. EPAF big-endian s16 mono
  let epaf_be = vec_epaf_be_s16()
  let dec_e2 = @libavformat.decode_audio_file(epaf_be)
  assert_eq(dec_e2.codec_id, "pcm_s16be")
  assert_eq(dec_e2.sample_rate, 22050)
  assert_eq(dec_e2.channels, 1)
  assert_eq(dec_e2.samples[0].length(), 64)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_e2)), ref_md5_epaf_be_s16())

  // 3. EPAF s8 mono
  let epaf_8 = vec_epaf_s8()
  let dec_e3 = @libavformat.decode_audio_file(epaf_8)
  assert_eq(dec_e3.codec_id, "pcm_s8")
  assert_eq(dec_e3.sample_rate, 16000)
  assert_eq(dec_e3.channels, 1)
  assert_eq(dec_e3.samples[0].length(), 64)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_e3)), ref_md5_epaf_s8())

  // 4. PVF s16be stereo
  let pvf_16 = vec_pvf_s16be()
  let (f_p1, s_p1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(pvf_16),
  )
  assert_true(f_p1 is Some(Pvf))
  assert_eq(s_p1, @libavformat.probe_score_max)
  let dec_p1 = @libavformat.decode_audio_file(pvf_16)
  assert_eq(dec_p1.format_name, "pvf")
  assert_eq(dec_p1.codec_id, "pcm_s16be")
  assert_eq(dec_p1.sample_rate, 24000)
  assert_eq(dec_p1.channels, 2)
  assert_eq(dec_p1.samples[0].length(), 48)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_p1)), ref_md5_pvf_s16be())

  // 5. PVF s32be mono
  let pvf_32 = vec_pvf_s32be()
  let dec_p2 = @libavformat.decode_audio_file(pvf_32)
  assert_eq(dec_p2.codec_id, "pcm_s32be")
  assert_eq(dec_p2.sample_rate, 48000)
  assert_eq(dec_p2.channels, 1)
  assert_eq(dec_p2.samples[0].length(), 48)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_p2)), ref_md5_pvf_s32be())

  // 6. SDS 12-bit (2 bytes/sample), 16-bit (3 bytes/sample), 24-bit (4 bytes/sample)
  let sds_12 = vec_sds_12bit()
  let (f_s1, s_s1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(sds_12),
  )
  assert_true(f_s1 is Some(Sds))
  assert_eq(s_s1, @libavformat.probe_score_extension)
  let dec_s1 = @libavformat.decode_audio_file(sds_12)
  assert_eq(dec_s1.format_name, "sds")
  assert_eq(dec_s1.codec_id, "pcm_u32le")
  assert_eq(dec_s1.sample_rate, 22050)
  assert_eq(dec_s1.channels, 1)
  assert_eq(dec_s1.samples[0].length(), 120)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_s1)), ref_md5_sds_12bit())

  let sds_16 = vec_sds_16bit()
  let dec_s2 = @libavformat.decode_audio_file(sds_16)
  assert_eq(dec_s2.sample_rate, 44101)
  assert_eq(dec_s2.samples[0].length(), 80)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_s2)), ref_md5_sds_16bit())

  let sds_24 = vec_sds_24bit()
  let dec_s3 = @libavformat.decode_audio_file(sds_24)
  assert_eq(dec_s3.sample_rate, 48000)
  assert_eq(dec_s3.samples[0].length(), 60)
  assert_eq(b6_md5_hex(b6_s16le_bytes(dec_s3)), ref_md5_sds_24bit())

  // Error rejection
  assert_true(@libavformat.av_epaf_open(b"fap ") is Err(_))
  assert_true(@libavformat.av_pvf_open(b"PVF1\nbad\n") is Err(_))
  assert_true(@libavformat.av_sds_open(b"\xF0\x7E\x00\x01") is Err(_))
}
