///|
fn wsd_test_find_tag(tags : Array[(String, String)], key : String) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
fn wsd_test_md5_hex(data : Bytes) -> String {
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
fn wsd_test_wav_pcm(wav : Bytes) -> Bytes {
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
test "wsd demux and decode FFmpeg 9.0.3 verified stereo DSD64 stream" {
  let data = wsd_vec_stereo_dsd64()
  assert_true(@libavformat.av_wsd_probe(data))
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(data),
  )
  assert_true(fmt is Some(Wsd))
  assert_eq(score, @libavformat.probe_score_max)

  let demux = @libavformat.av_wsd_open(data).unwrap()
  assert_eq(demux.version_major, 1)
  assert_eq(demux.version_minor, 1)
  assert_eq(demux.codec, "dsd_msbf")
  assert_eq(demux.sample_rate, 352800)
  assert_eq(demux.channels, 2)
  assert_eq(demux.channel_mask, 3UL) // FL | FR
  assert_eq(demux.playback_time, "01:23:45:00")
  assert_eq(wsd_test_find_tag(demux.tags, "playback_time"), Some("01:23:45:00"))
  assert_eq(wsd_test_find_tag(demux.tags, "title"), Some("WSD Stereo Ref"))
  assert_eq(wsd_test_find_tag(demux.tags, "artist"), Some("FFmpeg 9.0.3"))
  assert_eq(wsd_test_find_tag(demux.tags, "album"), Some("DSD Suite"))
  assert_eq(wsd_test_find_tag(demux.tags, "genre"), Some("Classical"))
  assert_eq(wsd_test_find_tag(demux.tags, "comment"), Some("1-bit DSD64"))
  assert_eq(demux.track.total_samples, 512L)

  // End-to-end DSD64 -> PCM decode via playback pipeline
  let dec = @libavformat.decode_audio_file(data)
  assert_eq(dec.format_name, "wsd")
  assert_eq(dec.codec_id, "dsd_msbf")
  assert_eq(dec.sample_rate, 352800)
  assert_eq(dec.channels, 2)
  assert_eq(dec.samples[0].length(), 512)
  // Matches FFmpeg 9.0.3 `ffmpeg -i ref_stereo.wsd -f md5 -`
  assert_eq(
    wsd_test_md5_hex(wsd_test_wav_pcm(dec.to_wav_s16())),
    "b0da84fbdc4c99647c237ee026a7e73e",
  )
}

///|
test "wsd legacy fixed offsets, 5.1 channel mask, and error rejection" {
  // Build WSD v0.9 (version < 0x10 -> fixed text=0x80, data=0x800) with 6ch mask
  let buf : Array[Byte] = Array::make(0x800 + 60, b'\x00')
  buf[0] = b'1'
  buf[1] = b'b'
  buf[2] = b'i'
  buf[3] = b't'
  buf[8] = b'\x09'
  // 2822400 Hz BE32 at 36..40 (0x002B1100)
  buf[36] = b'\x00'
  buf[37] = b'\x2B'
  buf[38] = b'\x11'
  buf[39] = b'\x00'
  buf[44] = b'\x06' // 6 channels
  // channel_assign: FL(30)|FR(26)|FC(28)|LFE(24)|BL(6)|BR(2) = 0x55000044
  buf[48] = b'\x55'
  buf[49] = b'\x00'
  buf[50] = b'\x00'
  buf[51] = b'\x44'
  // Fill text metadata block (0x80..0x800) with spaces so all tags stay empty
  for i = 0x80; i < 0x800; i = i + 1 {
    buf[i] = b' '
  }
  let data = Bytes::from_array(buf)
  assert_true(@libavformat.av_wsd_probe(data))
  let (format, _) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(data),
  )
  assert_true(format is Some(Wsd))
  let d = @libavformat.av_wsd_open(data).unwrap()
  assert_eq(d.text_offset, 0x80)
  assert_eq(d.data_offset, 0x800)
  assert_eq(d.channels, 6)
  assert_eq(d.channel_mask, 0x3FUL) // 5.1 (FL|FR|FC|LFE|BL|BR)
  assert_eq(d.track.total_samples, 10L)

  // Invalid magic and zero channels rejected
  assert_true(@libavformat.av_wsd_open(b"NOPE") is Err(_))
  buf[44] = b'\x00'
  assert_true(@libavformat.av_wsd_open(Bytes::from_array(buf)) is Err(_))
}
