///|
fn b7_s16le_bytes(samples : Array[Array[Double]], channels : Int32) -> Bytes {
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
fn b7_md5_hex(data : Bytes) -> String {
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
fn b7_decode_stream(
  blob : Bytes,
  stream_index : Int32,
) -> (Array[Array[Double]], Int32, Int32) raise @libavformat.MediaError {
  let mf = @libavformat.MediaFile::open(blob)
  let info = mf.streams[stream_index]
  let dec = @libavformat.AudioDecoder::open(info)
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
test "gxf and lxf broadcast audio containers match FFmpeg 9.0.3 MD5s" {
  // 1. GXF multi-track (PCM_S16LE with window, PCM_S24LE with window, AC-3, timecodes)
  let gxf_blob = vec_gxf_multi()
  let (gxf_fmt, gxf_score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(gxf_blob),
  )
  assert_true(gxf_fmt is Some(Gxf))
  assert_eq(gxf_score, @libavformat.probe_score_max)

  let gd = @libavformat.av_gxf_open(gxf_blob).unwrap()
  assert_eq(gd.streams.length(), 3)
  assert_eq(gd.streams[0].codec, "pcm_s16le")
  assert_eq(gd.streams[1].codec, "pcm_s24le")
  assert_eq(gd.streams[2].codec, "ac3")
  assert_eq(gd.metadata.length(), 3)
  assert_eq(gd.metadata[0], ("timecode", "01:02:03:04"))
  assert_eq(gd.metadata[1], ("timecode_at_mark_in", "00:00:01:00"))
  assert_eq(gd.metadata[2], ("timecode_at_mark_out", "00:00:05:00"))

  let (g0, g0_ch, g0_sr) = b7_decode_stream(gxf_blob, 0)
  assert_eq(g0_ch, 1)
  assert_eq(g0_sr, 48000)
  assert_eq(g0[0].length(), 64)
  assert_eq(b7_md5_hex(b7_s16le_bytes(g0, g0_ch)), ref_md5_gxf_multi_pcm16())

  let (g1, g1_ch, g1_sr) = b7_decode_stream(gxf_blob, 1)
  assert_eq(g1_ch, 1)
  assert_eq(g1_sr, 48000)
  assert_eq(g1[0].length(), 48)
  assert_eq(b7_md5_hex(b7_s16le_bytes(g1, g1_ch)), ref_md5_gxf_multi_pcm24())

  // Stream 2: AC-3 elementary stream exact match + decodable
  let ac3_bytes : Array[Byte] = []
  for p in gd.packets {
    if p.stream_index == 2 {
      for b in p.data {
        ac3_bytes.push(b)
      }
    }
  }
  assert_eq(
    b7_md5_hex(Bytes::from_array(ac3_bytes)),
    ref_stream_md5_gxf_multi_ac3(),
  )
  let (g2, g2_ch, g2_sr) = b7_decode_stream(gxf_blob, 2)
  assert_eq(g2_ch, 2)
  assert_eq(g2_sr, 48000)
  assert_true(g2[0].length() > 0)

  // 2. LXF v1 16-bit 4ch planar, v0 24-bit 2ch planar, v1 32-bit 2ch planar
  let lxf16 = vec_lxf_s16()
  let (l_fmt, l_score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(lxf16),
  )
  assert_true(l_fmt is Some(Lxf))
  assert_eq(l_score, @libavformat.probe_score_max)

  let dec_l16 = @libavformat.decode_audio_file(lxf16)
  assert_eq(dec_l16.format_name, "lxf")
  assert_eq(dec_l16.codec_id, "pcm_s16le_planar")
  assert_eq(dec_l16.sample_rate, 48000)
  assert_eq(dec_l16.channels, 4)
  assert_eq(dec_l16.samples[0].length(), 64)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_l16.samples, dec_l16.channels)),
    ref_md5_lxf_s16_pcm(),
  )

  let dec_l24 = @libavformat.decode_audio_file(vec_lxf_s24())
  assert_eq(dec_l24.codec_id, "pcm_s24le_planar")
  assert_eq(dec_l24.channels, 2)
  assert_eq(dec_l24.samples[0].length(), 48)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_l24.samples, dec_l24.channels)),
    ref_md5_lxf_s24_pcm(),
  )

  let dec_l32 = @libavformat.decode_audio_file(vec_lxf_s32())
  assert_eq(dec_l32.codec_id, "pcm_s32le_planar")
  assert_eq(dec_l32.channels, 2)
  assert_eq(dec_l32.samples[0].length(), 48)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_l32.samples, dec_l32.channels)),
    ref_md5_lxf_s32_pcm(),
  )

  // Error rejection
  assert_true(@libavformat.av_gxf_open(b"NOPE") is Err(_))
  assert_true(@libavformat.av_lxf_open(b"LEITCH\x00\x00") is Err(_))
}

///|
test "genh and cri aix demux match FFmpeg 9.0.3 exact PCM MD5s" {
  // 1. GENH PSX ADPCM stereo
  let gp = vec_genh_psx()
  let (f_gp, s_gp) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(gp),
  )
  assert_true(f_gp is Some(Genh))
  assert_eq(s_gp, @libavformat.probe_score_max / 3 * 2)
  let dec_gp = @libavformat.decode_audio_file(gp)
  assert_eq(dec_gp.format_name, "genh")
  assert_eq(dec_gp.codec_id, "adpcm_psx")
  assert_eq(dec_gp.sample_rate, 44100)
  assert_eq(dec_gp.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_gp.samples, dec_gp.channels)),
    ref_md5_genh_psx_pcm(),
  )

  // 2. GENH THP ADPCM stereo type-1 interleave=2
  let dec_gt = @libavformat.decode_audio_file(vec_genh_thp())
  assert_eq(dec_gt.codec_id, "adpcm_thp")
  assert_eq(dec_gt.sample_rate, 32000)
  assert_eq(dec_gt.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_gt.samples, dec_gt.channels)),
    ref_md5_genh_thp_pcm(),
  )

  // 3. GENH PCM_S16BE_PLANAR stereo
  let dec_g16 = @libavformat.decode_audio_file(vec_genh_pcm16be())
  assert_eq(dec_g16.codec_id, "pcm_s16be_planar")
  assert_eq(dec_g16.sample_rate, 22050)
  assert_eq(dec_g16.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_g16.samples, dec_g16.channels)),
    ref_md5_genh_pcm16be_pcm(),
  )

  // 4. GENH ADPCM_IMA_WAV mono
  let dec_gi = @libavformat.decode_audio_file(vec_genh_imawav())
  assert_eq(dec_gi.codec_id, "adpcm_ima_wav")
  assert_eq(dec_gi.sample_rate, 16000)
  assert_eq(dec_gi.channels, 1)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_gi.samples, dec_gi.channels)),
    ref_md5_genh_imawav_pcm(),
  )

  // 5. CRI AIX dual-stream ADX (mono + stereo across AIXE segment boundary)
  let aix = vec_aix_dual()
  let (f_aix, s_aix) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(aix),
  )
  assert_true(f_aix is Some(Aix))
  assert_eq(s_aix, @libavformat.probe_score_max)
  let ad = @libavformat.av_aix_open(aix).unwrap()
  assert_eq(ad.streams.length(), 2)
  assert_eq(ad.packets.length(), 4)

  let (a0, a0_ch, a0_sr) = b7_decode_stream(aix, 0)
  assert_eq(a0_ch, 1)
  assert_eq(a0_sr, 22050)
  assert_eq(b7_md5_hex(b7_s16le_bytes(a0, a0_ch)), ref_md5_aix_dual_st0())

  let (a1, a1_ch, a1_sr) = b7_decode_stream(aix, 1)
  assert_eq(a1_ch, 2)
  assert_eq(a1_sr, 22050)
  assert_eq(b7_md5_hex(b7_s16le_bytes(a1, a1_ch)), ref_md5_aix_dual_st1())

  // Error rejection
  assert_true(@libavformat.av_genh_open(b"GENH") is Err(_))
  assert_true(@libavformat.av_aix_open(b"AIXF") is Err(_))
}

///|
test "playstation ads, vpk, svag, and xvag demux match FFmpeg 9.0.3 MD5s" {
  // 1. ADS PSX ADPCM stereo
  let ads_p = vec_ads_psx()
  let (f_a, s_a) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(ads_p),
  )
  assert_true(f_a is Some(Ads))
  assert_eq(s_a, @libavformat.probe_score_max / 3 * 2)
  let dec_ap = @libavformat.decode_audio_file(ads_p)
  assert_eq(dec_ap.format_name, "ads")
  assert_eq(dec_ap.codec_id, "adpcm_psx")
  assert_eq(dec_ap.sample_rate, 44100)
  assert_eq(dec_ap.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_ap.samples, dec_ap.channels)),
    ref_md5_ads_psx_pcm(),
  )

  // 2. ADS PCM_S16LE_PLANAR stereo
  let dec_a16 = @libavformat.decode_audio_file(vec_ads_pcm16())
  assert_eq(dec_a16.codec_id, "pcm_s16le_planar")
  assert_eq(dec_a16.sample_rate, 22050)
  assert_eq(dec_a16.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_a16.samples, dec_a16.channels)),
    ref_md5_ads_pcm16_pcm(),
  )

  // 3. VPK PSX ADPCM stereo (3 full blocks; stock n9.0.3 drops the 3rd block
  //    before FFmpeg commit 0dd458b6f6, so verify first 2 blocks match n9.0.3
  //    exact PCM MD5 and verify all 3 blocks / 168 samples are preserved)
  let vpk = vec_vpk_psx()
  let (f_v, s_v) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(vpk),
  )
  assert_true(f_v is Some(Vpk))
  assert_eq(s_v, @libavformat.probe_score_max / 3 * 2)
  let dec_v = @libavformat.decode_audio_file(vpk)
  assert_eq(dec_v.format_name, "vpk")
  assert_eq(dec_v.codec_id, "adpcm_psx")
  assert_eq(dec_v.sample_rate, 44100)
  assert_eq(dec_v.channels, 2)
  assert_eq(dec_v.samples[0].length(), 168)
  let vpk_pcm = b7_s16le_bytes(dec_v.samples, dec_v.channels)
  assert_eq(b7_md5_hex(vpk_pcm[:448].to_owned()), ref_md5_vpk_psx_pcm())

  // 3b. VPK partial last block de-padding matches FFmpeg 9.0.3 `-c:a copy` byte-for-byte
  let vpk_part = vec_vpk_partial()
  let vd = @libavformat.av_vpk_open(vpk_part).unwrap()
  assert_eq(vd.packets.length(), 3)
  assert_eq(vd.packets[0].data.length(), 64)
  assert_eq(vd.packets[1].data.length(), 64)
  assert_eq(vd.packets[2].data.length(), 32)
  let vpk_stream : Array[Byte] = []
  for p in vd.packets {
    for b in p.data {
      vpk_stream.push(b)
    }
  }
  assert_eq(
    b7_md5_hex(Bytes::from_array(vpk_stream)),
    ref_stream_md5_vpk_partial_stream(),
  )

  // 4. SVAG PSX ADPCM stereo
  let svag = vec_svag_psx()
  let (f_s, s_s) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(svag),
  )
  assert_true(f_s is Some(Svag))
  assert_eq(s_s, @libavformat.probe_score_max)
  let dec_s = @libavformat.decode_audio_file(svag)
  assert_eq(dec_s.format_name, "svag")
  assert_eq(dec_s.codec_id, "adpcm_psx")
  assert_eq(dec_s.sample_rate, 48000)
  assert_eq(dec_s.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_s.samples, dec_s.channels)),
    ref_md5_svag_psx_pcm(),
  )

  // 5. XVAG big-endian PSX ADPCM stereo
  let xvag_p = vec_xvag_be_psx()
  let (f_x, s_x) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(xvag_p),
  )
  assert_true(f_x is Some(Xvag))
  assert_eq(s_x, @libavformat.probe_score_max)
  let dec_xp = @libavformat.decode_audio_file(xvag_p)
  assert_eq(dec_xp.format_name, "xvag")
  assert_eq(dec_xp.codec_id, "adpcm_psx")
  assert_eq(dec_xp.sample_rate, 48000)
  assert_eq(dec_xp.channels, 2)
  assert_eq(
    b7_md5_hex(b7_s16le_bytes(dec_xp.samples, dec_xp.channels)),
    ref_md5_xvag_be_psx_pcm(),
  )

  // 6. XVAG little-endian MP3 stereo (exact elementary stream MD5 + decode)
  let xvag_m = vec_xvag_le_mp3()
  let xd = @libavformat.av_xvag_open(xvag_m).unwrap()
  assert_eq(xd.codec, "mp3")
  assert_eq(xd.sample_rate, 44100)
  assert_eq(xd.channels, 2)
  let raw_mp3 : Array[Byte] = []
  for p in xd.packets {
    for b in p.data {
      raw_mp3.push(b)
    }
  }
  assert_eq(
    b7_md5_hex(Bytes::from_array(raw_mp3)),
    ref_stream_md5_xvag_le_mp3_stream(),
  )
  let dec_xm = @libavformat.decode_audio_file(xvag_m)
  assert_eq(dec_xm.format_name, "xvag")
  assert_eq(dec_xm.codec_id, "mp3")
  assert_true(dec_xm.samples[0].length() >= 2304)

  // Error rejection
  assert_true(@libavformat.av_ads_open(b"SShd") is Err(_))
  assert_true(@libavformat.av_vpk_open(b" KPV") is Err(_))
  assert_true(@libavformat.av_svag_open(b"Svag") is Err(_))
  assert_true(@libavformat.av_xvag_open(b"XVAG") is Err(_))
}
