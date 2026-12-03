///|
fn amr_mux_test_bcat(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}

///|
fn amr_mux_test_md5_hex(data : Bytes) -> String {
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
fn amr_mux_test_wav_pcm(wav : Bytes) -> Bytes {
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
/// FFmpeg 9.0.3 (`libopencore_amrnb`, 12.2 kbps, 8 kHz mono, 7 frames)
fn amr_vec_nb_ref() -> Bytes {
  amr_mux_test_bcat([
    b"\x23\x21\x41\x4D\x52\x0A\x3C\x24\x02\x07\x48\x10\x4B\xC7\xE8\xCC\x01\xFA\xF7\x50",
    b"\x45\x15\xC0\x00\x61\x1C\x0D\x6D\x83\x20\x00\x00\x1A\xE1\x20\x06\xEB\xB0\x3C\x2D",
    b"\x7A\xE6\x90\x00\x37\x87\x60\x3C\x01\xDA\x03\xA6\x6C\xBF\xF1\x3D\x09\xC9\x2F\xBF",
    b"\xDA\x27\x5F\x07\xE5\x80\xA6\x3B\xC4\xB0\x3C\x24\x06\xE2\xE8\x00\x35\x9F\xE0\x90",
    b"\x03\x7A\xF2\x7E\x75\xAF\xFB\x9B\x2E\x4A\x02\x34\x83\x70\x41\x34\x33\x05\xD4\x02",
    b"\x8C\x20\x3C\x2D\x80\xE5\x98\x00\x65\x9F\xF0\x08\x06\x2A\xCE\x61\x3A\xD2\xC2\x93",
    b"\x4C\x6E\x0A\x46\x9A\x78\x4F\xC4\xC2\xD2\x6C\x5C\xC1\xF0\x3C\x24\x07\xA9\x48\x00",
    b"\x1B\xDB\x21\x1E\x03\x6A\xDC\x91\xE0\x38\xEB\xDE\xF2\x3F\xEA\xFD\x47\xAA\xCA\x11",
    b"\xF8\xD9\x09\x13\xA5\x70\x3C\x2D\x80\xE2\x88\x00\x63\xF9\x81\x08\x06\x5A\xDB\x53",
    b"\x6A\x97\xC1\xD8\x6A\x2B\x9E\x1B\xBF\x8D\xA1\x98\xA0\x53\x5B\x65\x11\xA0\x3C\x2E",
    b"\x87\x1A\x88\xA0\x5B\x11\x19\x90\x20\xCA\x8C\xB3\x2B\x78\xC6\x53\x0C\x87\x03\x20",
    b"\x00\xC1\x09\xA0\x82\x00\x21\x83\x5E\x00",
  ])
}

///|
test "amr raw mux and 3gp samr mux roundtrip bit-exact against FFmpeg 9.0.3" {
  let orig = amr_vec_nb_ref()
  let track = @libavformat.av_amr_open(orig).unwrap()
  assert_eq(track.codec, "amrnb")
  assert_eq(track.sample_rate, 8000)
  assert_eq(track.frames.length(), 7)

  // 1. Raw .amr remux matches FFmpeg 9.0.3 byte-for-byte
  let frames : Array[Bytes] = []
  for f in track.frames {
    let s = f.pos.to_int()
    frames.push(orig[s:s + f.size].to_owned())
  }
  let remuxed_amr = @libavformat.av_amr_mux(frames, wideband=false).unwrap()
  assert_eq(remuxed_amr.length(), orig.length())
  assert_eq(amr_mux_test_md5_hex(remuxed_amr), amr_mux_test_md5_hex(orig))

  // 2. 3GP (.3gp) samr + damr mux opens via MediaFile::open and decodes identically
  let tgp = @libavformat.av_3gp_mux_amr_file(orig).unwrap()
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(tgp),
  )
  assert_true(fmt is Some(Mov))
  assert_eq(score, @libavformat.probe_score_max)
  let mf = @libavformat.MediaFile::open(tgp)
  assert_eq(mf.streams().length(), 1)
  assert_eq(mf.streams()[0].codec_id, "amrnb")
  assert_eq(mf.streams()[0].sample_rate, 8000)
  assert_eq(mf.streams()[0].channels, 1)

  let dec_raw = @libavformat.decode_audio_file(orig)
  let dec_3gp = @libavformat.decode_audio_file(tgp)
  assert_eq(dec_3gp.codec_id, "amrnb")
  assert_eq(dec_3gp.sample_rate, 8000)
  assert_eq(dec_3gp.channels, 1)
  assert_eq(dec_3gp.samples[0].length(), 7 * 160)
  assert_eq(
    amr_mux_test_md5_hex(amr_mux_test_wav_pcm(dec_3gp.to_wav_s16())),
    amr_mux_test_md5_hex(amr_mux_test_wav_pcm(dec_raw.to_wav_s16())),
  )
}

///|
test "amr-wb raw mux and 3gp sawb mux roundtrip and reject invalid frames" {
  // 4 valid AMR-WB mode 0 (6.60 kbps, 18 bytes each, header byte 0x04) frames
  let wb_frame : Array[Byte] = Array::make(18, b'\x00')
  wb_frame[0] = b'\x04'
  let f0 = Bytes::from_array(wb_frame)
  let frames = [f0, f0, f0, f0]

  let awb = @libavformat.av_amr_mux(frames, wideband=true).unwrap()
  assert_eq(awb.length(), 9 + 4 * 18)
  let track = @libavformat.av_amr_open(awb).unwrap()
  assert_eq(track.codec, "amrwb")
  assert_eq(track.sample_rate, 16000)
  assert_eq(track.frames.length(), 4)

  let tgp_wb = @libavformat.av_3gp_mux_amr_file(awb).unwrap()
  let mf = @libavformat.MediaFile::open(tgp_wb)
  assert_eq(mf.streams().length(), 1)
  assert_eq(mf.streams()[0].codec_id, "amrwb")
  assert_eq(mf.streams()[0].sample_rate, 16000)
  assert_eq(mf.streams()[0].channels, 1)
  let dec_awb = @libavformat.decode_audio_file(awb)
  let dec_3gp = @libavformat.decode_audio_file(tgp_wb)
  assert_eq(dec_3gp.samples[0].length(), 4 * 320)
  assert_eq(
    amr_mux_test_md5_hex(amr_mux_test_wav_pcm(dec_3gp.to_wav_s16())),
    amr_mux_test_md5_hex(amr_mux_test_wav_pcm(dec_awb.to_wav_s16())),
  )

  // Reject wrong frame length
  assert_true(@libavformat.av_amr_mux([b"\x3C\x00"], wideband=false) is Err(_))
  assert_true(@libavformat.av_3gp_mux_amr([], wideband=false) is Err(_))
}
