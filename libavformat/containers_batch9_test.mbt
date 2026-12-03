///|
fn b9_s16le_bytes(samples : Array[Array[Double]], channels : Int32) -> Bytes {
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
fn b9_md5_hex(data : Bytes) -> String {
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
fn b9_decode_stream(
  blob : Bytes,
  stream_index : Int32,
  filename~ : String = "",
) -> (Array[Array[Double]], Int32, Int32) raise @libavformat.MediaError {
  let mf = @libavformat.MediaFile::open(blob, filename~)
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
test "audible aa, nuv, and sgi mv demux match FFmpeg 9.0.3 MD5s" {
  // 1. Audible AA (TEA16 decrypted 2-chapter mp332 + metadata + chapters)
  let aa_m = vec_aa_mp3()
  let (f_aa, s_aa) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(aa_m),
  )
  assert_true(f_aa is Some(Aa))
  assert_eq(s_aa, @libavformat.probe_score_max / 2)
  let ad = @libavformat.av_aa_open(aa_m).unwrap()
  assert_eq(ad.codec, "mp3")
  assert_eq(ad.sample_rate, 22050)
  assert_eq(ad.channels, 1)
  assert_eq(ad.chapters.length(), 2)
  assert_eq(ad.metadata.length(), 2)
  assert_eq(ad.metadata[0], ("title", "MoonBit Book"))
  assert_eq(ad.metadata[1], ("author", "FFmpeg 9.0.3"))
  let aa_raw_mp3 : Array[Byte] = []
  for p in ad.packets {
    for b in p.data {
      aa_raw_mp3.push(b)
    }
  }
  assert_eq(
    b9_md5_hex(Bytes::from_array(aa_raw_mp3)),
    ref_stream_md5_aa_mp3_mp3(),
  )
  let dec_aa_m = @libavformat.decode_audio_file(aa_m)
  assert_eq(dec_aa_m.format_name, "aa")
  assert_eq(dec_aa_m.codec_id, "mp3")
  assert_true(dec_aa_m.samples[0].length() >= 1152)

  // 2. Audible AA (TEA16 decrypted acelp16 / sipr 16kHz: exact decrypted stream MD5 + decode)
  let aa_s = vec_aa_sipr()
  let ads = @libavformat.av_aa_open(aa_s).unwrap()
  assert_eq(ads.codec, "sipr")
  assert_eq(ads.block_align, 20)
  assert_eq(ads.packets.length(), 4)
  let aa_raw_sipr : Array[Byte] = []
  for p in ads.packets {
    for b in p.data {
      aa_raw_sipr.push(b)
    }
  }
  assert_eq(
    b9_md5_hex(Bytes::from_array(aa_raw_sipr)),
    ref_stream_md5_aa_sipr_sipr(),
  )
  let dec_aa_s = @libavformat.decode_audio_file(aa_s)
  assert_eq(dec_aa_s.format_name, "aa")
  assert_eq(dec_aa_s.codec_id, "sipr")
  assert_eq(dec_aa_s.sample_rate, 16000)
  assert_eq(dec_aa_s.channels, 1)
  assert_eq(dec_aa_s.samples[0].length(), 640)

  // 3. NuppelVideo NUV PCM_S16LE stereo
  let nuv_p = vec_nuv_pcm()
  let (f_nuv, s_nuv) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(nuv_p),
  )
  assert_true(f_nuv is Some(Nuv))
  assert_eq(s_nuv, @libavformat.probe_score_max)
  let dec_np = @libavformat.decode_audio_file(nuv_p)
  assert_eq(dec_np.format_name, "nuv")
  assert_eq(dec_np.codec_id, "pcm_s16le")
  assert_eq(dec_np.sample_rate, 44100)
  assert_eq(dec_np.channels, 2)
  assert_eq(
    b9_md5_hex(b9_s16le_bytes(dec_np.samples, dec_np.channels)),
    ref_md5_nuv_pcm_pcm(),
  )

  // 4. MythTV NUV with 'X' extended header + LAME MP3
  let nuv_m = vec_nuv_mp3()
  let nd = @libavformat.av_nuv_open(nuv_m).unwrap()
  assert_true(nd.is_mythtv)
  assert_eq(nd.streams[0].codec, "mp3")
  let nuv_raw_mp3 : Array[Byte] = []
  for p in nd.packets {
    for b in p.data {
      nuv_raw_mp3.push(b)
    }
  }
  assert_eq(
    b9_md5_hex(Bytes::from_array(nuv_raw_mp3)),
    ref_stream_md5_nuv_mp3_mp3(),
  )
  let dec_nm = @libavformat.decode_audio_file(nuv_m)
  assert_eq(dec_nm.codec_id, "mp3")
  assert_true(dec_nm.samples[0].length() >= 2304)

  // 5. Silicon Graphics Movie MV v2 (pcm_s16be + video + metadata) & v3
  let mv2 = vec_mv_v2()
  let (f_mv, s_mv) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(mv2),
  )
  assert_true(f_mv is Some(Mv))
  assert_eq(s_mv, @libavformat.probe_score_max)
  let md2 = @libavformat.av_mv_open(mv2).unwrap()
  assert_eq(md2.version, 2)
  assert_eq(md2.metadata[0], ("title", "SGI Demo"))
  assert_eq(md2.metadata[1], ("comment", "FFmpeg 9.0.3 MV2"))
  let (m2_s, m2_ch, m2_sr) = b9_decode_stream(mv2, 0)
  assert_eq(m2_ch, 2)
  assert_eq(m2_sr, 22050)
  assert_eq(b9_md5_hex(b9_s16le_bytes(m2_s, m2_ch)), ref_md5_mv_v2_pcm())

  let mv3 = vec_mv_v3()
  let dec_m3 = @libavformat.decode_audio_file(mv3)
  assert_eq(dec_m3.format_name, "mv")
  assert_eq(dec_m3.codec_id, "pcm_s16be")
  assert_eq(dec_m3.sample_rate, 16000)
  assert_eq(dec_m3.channels, 1)
  assert_eq(
    b9_md5_hex(b9_s16le_bytes(dec_m3.samples, dec_m3.channels)),
    ref_md5_mv_v3_pcm(),
  )

  // Error rejection
  assert_true(@libavformat.av_aa_open(b"NOPE") is Err(_))
  assert_true(@libavformat.av_nuv_open(b"NuppelVideo\x00") is Err(_))
  assert_true(@libavformat.av_mv_open(b"MOVI") is Err(_))
}

///|
test "westwood vqa and beam software siff demux match FFmpeg 9.0.3 MD5s" {
  // 1. Westwood VQA SND0 (pcm_s16le)
  let vqa0 = vec_wsvqa_snd0()
  let (f_v, s_v) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(vqa0),
  )
  assert_true(f_v is Some(Wsvqa))
  assert_eq(s_v, @libavformat.probe_score_max)
  let (a0, a0_ch, a0_sr) = b9_decode_stream(vqa0, 1)
  assert_eq(a0_ch, 1)
  assert_eq(a0_sr, 22050)
  assert_eq(b9_md5_hex(b9_s16le_bytes(a0, a0_ch)), ref_md5_wsvqa_snd0_pcm())

  // 2. Westwood VQA SND1 (ws_snd1 verbatim + RLE compressed)
  let (a1, a1_ch, a1_sr) = b9_decode_stream(vec_wsvqa_snd1(), 1)
  assert_eq(a1_ch, 1)
  assert_eq(a1_sr, 22050)
  assert_eq(a1[0].length(), 48)
  assert_eq(b9_md5_hex(b9_s16le_bytes(a1, a1_ch)), ref_md5_wsvqa_snd1_pcm())

  // 3. Westwood VQA SND2 (stereo adpcm_ima_ws v2)
  let (a2, a2_ch, a2_sr) = b9_decode_stream(vec_wsvqa_snd2(), 1)
  assert_eq(a2_ch, 2)
  assert_eq(a2_sr, 22050)
  assert_eq(b9_md5_hex(b9_s16le_bytes(a2, a2_ch)), ref_md5_wsvqa_snd2_pcm())

  // 4. Beam Software SIFF SOUN (audio-only pcm_u8)
  let son = vec_siff_soun()
  let (f_s, s_s) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(son),
  )
  assert_true(f_s is Some(Siff))
  assert_eq(s_s, @libavformat.probe_score_max)
  let dec_son = @libavformat.decode_audio_file(son)
  assert_eq(dec_son.format_name, "siff")
  assert_eq(dec_son.codec_id, "pcm_u8")
  assert_eq(dec_son.sample_rate, 11025)
  assert_eq(dec_son.channels, 1)
  assert_eq(
    b9_md5_hex(b9_s16le_bytes(dec_son.samples, dec_son.channels)),
    ref_md5_siff_soun_pcm(),
  )

  // 5. Beam Software SIFF VBV1 (video + audio pcm_u8)
  let (vb_a, vb_ch, vb_sr) = b9_decode_stream(vec_siff_vbv1(), 1)
  assert_eq(vb_ch, 1)
  assert_eq(vb_sr, 11025)
  assert_eq(b9_md5_hex(b9_s16le_bytes(vb_a, vb_ch)), ref_md5_siff_vbv1_pcm())

  // Error rejection
  assert_true(@libavformat.av_wsvqa_open(b"FORM\x00\x00\x00\x04WVQA") is Err(_))
  assert_true(@libavformat.av_siff_open(b"SIFF\x00\x00\x00\x04SOUN") is Err(_))
}

///|
test "dcstr, musx, and argo_cvg demux and mux match FFmpeg 9.0.3 MD5s" {
  // 1. Sega Dreamcast STR 4ch (2x2) pcm_s16le_planar
  let dc = vec_dcstr_pcm()
  let (f_dc, s_dc) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(dc),
  )
  assert_true(f_dc is Some(Dcstr))
  assert_eq(s_dc, @libavformat.probe_score_max)
  let dec_dc = @libavformat.decode_audio_file(dc)
  assert_eq(dec_dc.format_name, "dcstr")
  assert_eq(dec_dc.codec_id, "pcm_s16le_planar")
  assert_eq(dec_dc.sample_rate, 22050)
  assert_eq(dec_dc.channels, 4)
  assert_eq(
    b9_md5_hex(b9_s16le_bytes(dec_dc.samples, dec_dc.channels)),
    ref_md5_dcstr_pcm_pcm(),
  )

  // 2. Eurocom MUSX v10 PS2_ stereo adpcm_psx
  let mx = vec_musx_ps2()
  let (f_mx, s_mx) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(mx),
  )
  assert_true(f_mx is Some(Musx))
  assert_eq(s_mx, @libavformat.probe_score_max / 5 * 2)
  let dec_mx = @libavformat.decode_audio_file(mx)
  assert_eq(dec_mx.format_name, "musx")
  assert_eq(dec_mx.codec_id, "adpcm_psx")
  assert_eq(dec_mx.sample_rate, 32000)
  assert_eq(dec_mx.channels, 2)
  assert_eq(
    b9_md5_hex(b9_s16le_bytes(dec_mx.samples, dec_mx.channels)),
    ref_md5_musx_ps2_pcm(),
  )

  // 3. Argonaut Games CVG demux + mux byte-for-byte round-trip vs FFmpeg 9.0.3
  let cvg = vec_argo_cvg()
  let (f_cvg, s_cvg) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(cvg, filename="test.cvg"),
  )
  assert_true(f_cvg is Some(ArgoCvg))
  assert_eq(s_cvg, @libavformat.probe_score_max / 4 + 1)

  let muxed = @libavformat.av_argo_cvg_mux(
    vec_argo_cvg_raw_psx(),
    loop_flag=true,
    reverb=true,
  ).unwrap()
  assert_eq(muxed, cvg)

  let cd = @libavformat.av_argo_cvg_open(muxed).unwrap()
  assert_eq(cd.metadata[0], ("loop", "1"))
  assert_eq(cd.metadata[1], ("reverb", "1"))
  assert_eq(cd.duration, 168L)

  let dec_cvg = @libavformat.decode_audio_file(muxed, filename="test.cvg")
  assert_eq(dec_cvg.format_name, "argo_cvg")
  assert_eq(dec_cvg.codec_id, "adpcm_psx")
  assert_eq(dec_cvg.sample_rate, 22050)
  assert_eq(dec_cvg.channels, 1)
  assert_eq(
    b9_md5_hex(b9_s16le_bytes(dec_cvg.samples, dec_cvg.channels)),
    ref_md5_argo_cvg_pcm(),
  )

  // Error rejection
  assert_true(@libavformat.av_dcstr_open(b"NOPE") is Err(_))
  assert_true(@libavformat.av_musx_open(b"MUSX") is Err(_))
  assert_true(@libavformat.av_argo_cvg_open(b"\x00\x00\x00\x00") is Err(_))
  assert_true(@libavformat.av_argo_cvg_mux(b"\x01\x02\x03") is Err(_))
}
