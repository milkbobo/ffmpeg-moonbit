///|
fn mlp_shn_test_bcat(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}

///|
fn mlp_shn_test_md5_hex(data : Bytes) -> String {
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
fn mlp_shn_test_wav_pcm(wav : Bytes) -> Bytes {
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
priv struct ShnTestBitWriter {
  bytes : Array[Byte]
  mut bit_pos : Int32
}

///|
fn ShnTestBitWriter::put(
  self : ShnTestBitWriter,
  width : Int32,
  value : Int32,
) -> Unit {
  for i = width - 1; i >= 0; i = i - 1 {
    let octet = self.bit_pos / 8
    if self.bit_pos % 8 == 0 {
      self.bytes.push(b'\x00')
    }
    let bit = ((value >> i) & 1) << (7 - self.bit_pos % 8)
    self.bytes[octet] = (self.bytes[octet].to_int() | bit).to_byte()
    self.bit_pos = self.bit_pos + 1
  }
}

///|
fn ShnTestBitWriter::rice(
  self : ShnTestBitWriter,
  width : Int32,
  value : Int32,
) -> Unit {
  for _ in 0..<(value >> width) {
    self.put(1, 0)
  }
  self.put(1, 1)
  self.put(width, value)
}

///|
fn ShnTestBitWriter::signed(
  self : ShnTestBitWriter,
  width : Int32,
  value : Int32,
) -> Unit {
  self.rice(width + 1, if value < 0 { -2 * value - 1 } else { 2 * value })
}

///|
fn ShnTestBitWriter::uvar(self : ShnTestBitWriter, value : Int32) -> Unit {
  let mut k = 0
  while (value >> k) > 0 {
    k = k + 1
  }
  self.rice(2, k)
  self.rice(k, value)
}

///|
fn build_test_shorten_v2() -> Bytes {
  let wav_hdr : Array[Byte] = [
    b'R', b'I', b'F', b'F', b'\x2C', b'\x00', b'\x00', b'\x00',
    b'W', b'A', b'V', b'E',
    b'f', b'm', b't', b' ', b'\x10', b'\x00', b'\x00', b'\x00',
    b'\x01', b'\x00', // PCM
    b'\x01', b'\x00', // mono
    b'\x22', b'\x56', b'\x00', b'\x00', // 22050 Hz
    b'\x44', b'\xAC', b'\x00', b'\x00', // byte rate
    b'\x02', b'\x00', // block align
    b'\x10', b'\x00', // 16-bit
    b'd', b'a', b't', b'a', b'\x08', b'\x00', b'\x00', b'\x00',
  ]
  let w : ShnTestBitWriter = { bytes: [], bit_pos: 0 }
  w.put(32, 0x616a6b67) // ajkg
  w.put(8, 2) // version 2
  w.uvar(5) // TYPE_S16LH
  w.uvar(1) // 1 channel
  w.uvar(4) // block_size = 4
  w.uvar(0) // maxnlpc = 0
  w.uvar(0) // nmean = 0
  w.uvar(0) // nskip = 0
  // FN_VERBATIM (9) + 44-byte WAV header
  w.rice(2, 9)
  w.rice(5, wav_hdr.length())
  for b in wav_hdr {
    w.rice(8, b.to_int())
  }
  // FN_DIFF0 (0), energy k = 4, 4 signed samples: [100, -200, 300, -400]
  w.rice(2, 0)
  w.rice(3, 4)
  w.signed(4, 100)
  w.signed(4, -200)
  w.signed(4, 300)
  w.signed(4, -400)
  // FN_QUIT (4)
  w.rice(2, 4)
  Bytes::from_array(w.bytes)
}

///|
test "mlp and truehd standalone containers probe, demux, and decode bit-exact against FFmpeg 9.0.3" {
  // 1. Raw MLP
  let mlp = mlp_vec_stereo()
  let (fmt_m, score_m) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(mlp),
  )
  assert_true(fmt_m is Some(Mlp))
  assert_true(score_m > @libavformat.probe_score_extension)
  let dm = @libavformat.av_mlp_open(mlp).unwrap()
  assert_eq(dm.truehd, false)
  assert_eq(dm.sample_rate, 48000)
  assert_eq(dm.channels, 2)
  assert_eq(dm.access_unit_samples, 40)
  assert_eq(dm.packets.length(), 60)
  assert_true(dm.packets[0].is_major_sync)
  assert_eq(dm.packets[0].pts, 0L)
  assert_eq(dm.packets[1].pts, 40L)
  let mf_m = @libavformat.MediaFile::open(mlp)
  assert_eq(mf_m.format_name(), "mlp")
  assert_eq(mf_m.streams().length(), 1)
  assert_eq(mf_m.streams()[0].codec_id, "mlp")
  let am = @libavformat.decode_audio_file(mlp)
  let pcm_m = mlp_shn_test_wav_pcm(am.to_wav_s16())
  assert_eq(pcm_m.length(), 9600)
  assert_eq(mlp_shn_test_md5_hex(pcm_m), "fafe7b2d0c17489d575c92d27dda4aa6")

  // 2. Raw TrueHD
  let thd = thd_vec_stereo()
  let (fmt_t, score_t) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(thd),
  )
  assert_true(fmt_t is Some(TrueHd))
  assert_true(score_t > @libavformat.probe_score_extension)
  let dt = @libavformat.av_truehd_open(thd).unwrap()
  assert_eq(dt.truehd, true)
  assert_eq(dt.sample_rate, 48000)
  assert_eq(dt.channels, 2)
  assert_eq(dt.access_unit_samples, 40)
  assert_eq(dt.packets.length(), 60)
  let mf_t = @libavformat.MediaFile::open(thd)
  assert_eq(mf_t.format_name(), "truehd")
  assert_eq(mf_t.streams()[0].codec_id, "truehd")
  let at = @libavformat.decode_audio_file(thd)
  let pcm_t = mlp_shn_test_wav_pcm(at.to_wav_s16())
  assert_eq(pcm_t.length(), 9600)
  assert_eq(mlp_shn_test_md5_hex(pcm_t), "beda5e2c3aa856bae743719554e1b842")
}

///|
test "shorten standalone container probes, opens via MediaFile, and decodes bit-exact" {
  let shn = build_test_shorten_v2()
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(shn),
  )
  assert_true(fmt is Some(Shorten))
  assert_eq(score, @libavformat.probe_score_extension + 1)

  let ds = @libavformat.av_shorten_open(shn).unwrap()
  assert_eq(ds.version, 2)
  assert_eq(ds.file_type, 5)
  assert_eq(ds.channels, 1)
  assert_eq(ds.block_size, 4)
  assert_eq(ds.sample_rate, 22050)
  assert_eq(ds.bits_per_sample, 16)

  let mf = @libavformat.MediaFile::open(shn)
  assert_eq(mf.format_name(), "shn")
  assert_eq(mf.streams().length(), 1)
  assert_eq(mf.streams()[0].codec_id, "shorten")
  assert_eq(mf.streams()[0].sample_rate, 22050)
  assert_eq(mf.streams()[0].channels, 1)

  let decoded = @libavformat.decode_audio_file(shn)
  assert_eq(decoded.format_name, "shn")
  assert_eq(decoded.codec_id, "shorten")
  assert_eq(decoded.sample_rate, 22050)
  assert_eq(decoded.channels, 1)
  assert_eq(decoded.samples[0].length(), 4)
  let expected = [100, -200, 300, -400]
  for i in 0..<4 {
    let s = (decoded.samples[0][i] * 32768.0).round().to_int()
    assert_eq(s, expected[i])
  }
}
