///|
fn game_audio_s16le_bytes(dec : @libavformat.DecodedAudio) -> Bytes {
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
fn game_audio_md5_hex(data : Bytes) -> String {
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
fn game_audio_find_tag(tags : Array[(String, String)], key : String) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
test "brstm and bfstm/bcstm demux and FFmpeg 9.0.3 exact PCM MD5 verification" {
  // 1. Big-endian BRSTM stereo ADPCM_THP with loop_start & partial last block
  let brstm_thp = vec_brstm_thp_stereo()
  let (fmt1, score1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(brstm_thp),
  )
  assert_true(fmt1 is Some(Brstm))
  assert_eq(score1, 66)
  let d1 = @libavformat.av_brstm_open(brstm_thp).unwrap()
  assert_eq(d1.format_name, "brstm")
  assert_eq(d1.codec, "adpcm_thp")
  assert_eq(d1.sample_rate, 32000)
  assert_eq(d1.channels, 2)
  assert_eq(d1.block_count, 2)
  assert_eq(d1.packets.length(), 2)
  assert_eq(game_audio_find_tag(d1.metadata, "loop_start"), Some("438"))
  let dec1 = @libavformat.decode_audio_file(brstm_thp)
  assert_eq(dec1.format_name, "brstm")
  assert_eq(dec1.codec_id, "adpcm_thp")
  assert_eq(dec1.samples[0].length(), 48)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec1)),
    ref_md5_brstm_thp_stereo(),
  )

  // 2. Big-endian BRSTM stereo pcm_s16be_planar (first block matches FFmpeg 9.0.3
  //    byte-for-byte, and last block is decoded cleanly without FFmpeg's THP truncation)
  let brstm_pcm = vec_brstm_pcm16be_stereo()
  let dec2 = @libavformat.decode_audio_file(brstm_pcm)
  assert_eq(dec2.format_name, "brstm")
  assert_eq(dec2.codec_id, "pcm_s16be_planar")
  assert_eq(dec2.sample_rate, 24000)
  assert_eq(dec2.channels, 2)
  assert_eq(dec2.samples[0].length(), 32)
  let pcm2 = game_audio_s16le_bytes(dec2)
  assert_eq(
    game_audio_md5_hex(pcm2[:64].to_owned()),
    ref_md5_brstm_pcm16be_stereo(),
  )

  // 3. Little-endian BFSTM stereo ADPCM_THP_LE
  let bfstm_thp = vec_bfstm_thp_le_stereo()
  let (fmt3, score3) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(bfstm_thp),
  )
  assert_true(fmt3 is Some(Bfstm))
  assert_eq(score3, 66)
  let dec3 = @libavformat.decode_audio_file(bfstm_thp)
  assert_eq(dec3.format_name, "bfstm")
  assert_eq(dec3.codec_id, "adpcm_thp_le")
  assert_eq(dec3.sample_rate, 44100)
  assert_eq(dec3.channels, 2)
  assert_eq(dec3.samples[0].length(), 56)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec3)),
    ref_md5_bfstm_thp_le_stereo(),
  )

  // 4. Little-endian BCSTM (CSTM magic) stereo pcm_s16le_planar
  let bcstm_pcm = vec_bcstm_pcm16le_stereo()
  let (fmt4, _) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(bcstm_pcm),
  )
  assert_true(fmt4 is Some(Bfstm))
  let dec4 = @libavformat.decode_audio_file(bcstm_pcm)
  assert_eq(dec4.format_name, "bfstm")
  assert_eq(dec4.codec_id, "pcm_s16le_planar")
  assert_eq(dec4.sample_rate, 22050)
  assert_eq(dec4.channels, 2)
  assert_eq(dec4.samples[0].length(), 32)
  let pcm4 = game_audio_s16le_bytes(dec4)
  assert_eq(
    game_audio_md5_hex(pcm4[:64].to_owned()),
    ref_md5_bcstm_pcm16le_stereo(),
  )

  // Error rejection
  assert_true(@libavformat.av_brstm_open(b"RSTM\x00\x00") is Err(_))
  assert_true(@libavformat.av_bfstm_open(b"FSTM\x00\x00") is Err(_))
}

///|
test "fsb3 and fsb4 demux and FFmpeg 9.0.3 exact PCM MD5 verification" {
  // 1. FSB3 stereo ADPCM_THP (2-byte interleaved channels)
  let fsb3_thp = vec_fsb3_thp_stereo()
  let (fmt1, score1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(fsb3_thp),
  )
  assert_true(fmt1 is Some(Fsb))
  assert_eq(score1, @libavformat.probe_score_max)
  let d1 = @libavformat.av_fsb_open(fsb3_thp).unwrap()
  assert_eq(d1.version, 3)
  assert_eq(d1.codec, "adpcm_thp")
  assert_eq(d1.sample_rate, 32000)
  assert_eq(d1.channels, 2)
  assert_eq(d1.packets.length(), 3)
  let dec1 = @libavformat.decode_audio_file(fsb3_thp)
  assert_eq(dec1.samples[0].length(), 42)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec1)),
    ref_md5_fsb3_thp_stereo(),
  )

  // 2. FSB3 stereo ADPCM_PSX
  let fsb3_psx = vec_fsb3_psx_stereo()
  let dec2 = @libavformat.decode_audio_file(fsb3_psx)
  assert_eq(dec2.format_name, "fsb")
  assert_eq(dec2.codec_id, "adpcm_psx")
  assert_eq(dec2.sample_rate, 44100)
  assert_eq(dec2.channels, 2)
  assert_eq(dec2.samples[0].length(), 84)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec2)),
    ref_md5_fsb3_psx_stereo(),
  )

  // 3. FSB3 mono PCM s16le
  let fsb3_pcm = vec_fsb3_pcm_mono()
  let dec3 = @libavformat.decode_audio_file(fsb3_pcm)
  assert_eq(dec3.codec_id, "pcm_s16le")
  assert_eq(dec3.sample_rate, 22050)
  assert_eq(dec3.channels, 1)
  assert_eq(dec3.samples[0].length(), 64)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec3)),
    ref_md5_fsb3_pcm_mono(),
  )

  // 4. FSB4 stereo ADPCM_THP
  let fsb4_thp = vec_fsb4_thp_stereo()
  let d4 = @libavformat.av_fsb_open(fsb4_thp).unwrap()
  assert_eq(d4.version, 4)
  assert_eq(d4.codec, "adpcm_thp")
  assert_eq(d4.packets.length(), 4)
  let dec4 = @libavformat.decode_audio_file(fsb4_thp)
  assert_eq(dec4.samples[0].length(), 56)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec4)),
    ref_md5_fsb4_thp_stereo(),
  )

  // Error rejection (unsupported FSB5 & bad magic)
  assert_true(
    @libavformat.av_fsb_open(
      b"FSB5\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00",
    )
    is Err(_),
  )
  assert_true(@libavformat.av_fsb_open(b"NOPE") is Err(_))
}

///|
test "sony msf and vag demux and FFmpeg 9.0.3 exact PCM MD5 verification" {
  // 1. MSF stereo ADPCM_PSX
  let msf_psx = vec_msf_psx_stereo()
  let (fmt1, score1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(msf_psx),
  )
  assert_true(fmt1 is Some(Msf))
  assert_eq(score1, 66)
  let dec1 = @libavformat.decode_audio_file(msf_psx)
  assert_eq(dec1.format_name, "msf")
  assert_eq(dec1.codec_id, "adpcm_psx")
  assert_eq(dec1.sample_rate, 44100)
  assert_eq(dec1.channels, 2)
  assert_eq(dec1.samples[0].length(), 84)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec1)),
    ref_md5_msf_psx_stereo(),
  )

  // 2. MSF stereo PCM s16be
  let msf_pcm = vec_msf_pcm16be_stereo()
  let dec2 = @libavformat.decode_audio_file(msf_pcm)
  assert_eq(dec2.format_name, "msf")
  assert_eq(dec2.codec_id, "pcm_s16be")
  assert_eq(dec2.sample_rate, 48000)
  assert_eq(dec2.channels, 2)
  assert_eq(dec2.samples[0].length(), 48)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec2)),
    ref_md5_msf_pcm16be_stereo(),
  )

  // 3. MSF mono MP3/MP2 stream
  let msf_mp3 = vec_msf_mp3_mono()
  let d_mp3 = @libavformat.av_msf_open(msf_mp3).unwrap()
  assert_eq(d_mp3.codec, "mp3")
  assert_eq(d_mp3.channels, 1)
  assert_eq(d_mp3.sample_rate, 44100)
  assert_true(d_mp3.packets.length() >= 3)
  let dec_mp3 = @libavformat.decode_audio_file(msf_mp3)
  assert_eq(dec_mp3.format_name, "msf")
  assert_eq(dec_mp3.codec_id, "mp3")
  assert_true(dec_mp3.samples[0].length() >= 3000)

  // 4. VAG mono ADPCM_PSX
  let vag_mono = vec_vag_mono()
  let (fmt4, score4) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(vag_mono),
  )
  assert_true(fmt4 is Some(Vag))
  assert_eq(score4, @libavformat.probe_score_max)
  let dec4 = @libavformat.decode_audio_file(vag_mono)
  assert_eq(dec4.format_name, "vag")
  assert_eq(dec4.codec_id, "adpcm_psx")
  assert_eq(dec4.sample_rate, 22050)
  assert_eq(dec4.channels, 1)
  assert_eq(dec4.samples[0].length(), 112)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec4)),
    ref_md5_vag_mono(),
  )

  // 5. VAG stereo ADPCM_PSX
  let vag_st = vec_vag_stereo()
  let dec5 = @libavformat.decode_audio_file(vag_st)
  assert_eq(dec5.format_name, "vag")
  assert_eq(dec5.codec_id, "adpcm_psx")
  assert_eq(dec5.sample_rate, 44100)
  assert_eq(dec5.channels, 2)
  assert_eq(dec5.samples[0].length(), 84)
  assert_eq(
    game_audio_md5_hex(game_audio_s16le_bytes(dec5)),
    ref_md5_vag_stereo(),
  )

  // Error rejection
  assert_true(@libavformat.av_msf_open(b"MSF") is Err(_))
  assert_true(@libavformat.av_vag_open(b"VAGp") is Err(_))
}
