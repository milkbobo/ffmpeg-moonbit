///|
fn avi_mux_test_md5_hex(data : Bytes) -> String {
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
fn avi_mux_test_wav_pcm(wav : Bytes) -> Bytes {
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
fn avi_mux_test_find_tag(
  tags : Array[(String, String)],
  key : String,
) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
test "avi mux PCM roundtrip with LIST INFO tags and idx1" {
  let orig = @libavformat.decode_audio_file(wv_vec_stereo16())
  let orig_pcm = avi_mux_test_wav_pcm(orig.to_wav_s16())
  let avi_bytes = orig.to_avi_pcm(tags=[
    ("title", "AVI Mux Stereo"),
    ("artist", "MoonBit"),
    ("comment", "PCM16"),
    ("encoder", "Lavf63"),
  ])
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(avi_bytes),
  )
  assert_true(fmt is Some(Avi))
  assert_eq(score, @libavformat.probe_score_max)

  let demux = @libavformat.av_avi_open(avi_bytes).unwrap()
  assert_eq(demux.tracks.length(), 1)
  assert_eq(demux.tracks[0].codec, "pcm_s16le")
  assert_eq(demux.tracks[0].scale, 1U)
  assert_eq(demux.tracks[0].rate, 44100U)
  assert_eq(demux.tracks[0].sample_size, 4)
  assert_eq(demux.tracks[0].nb_frames, 5292U)
  assert_eq(avi_mux_test_find_tag(demux.tags, "title"), Some("AVI Mux Stereo"))
  assert_eq(avi_mux_test_find_tag(demux.tags, "artist"), Some("MoonBit"))
  assert_eq(avi_mux_test_find_tag(demux.tags, "comment"), Some("PCM16"))
  assert_eq(avi_mux_test_find_tag(demux.tags, "software"), Some("Lavf63"))

  let back = @libavformat.decode_audio_file(avi_bytes)
  assert_eq(back.format_name, "avi")
  assert_eq(back.codec_id, "pcm_s16le")
  assert_eq(back.sample_rate, 44100)
  assert_eq(back.channels, 2)
  let back_pcm = avi_mux_test_wav_pcm(back.to_wav_s16())
  assert_eq(back_pcm.length(), orig_pcm.length())
  assert_eq(avi_mux_test_md5_hex(back_pcm), avi_mux_test_md5_hex(orig_pcm))
}

///|
test "avi mux compressed AC-3 and multi-track audio" {
  // Encode 3 AC-3 frames using ported ac3 encoder, mux into AVI, decode back.
  let rate = 48000
  let ch = 1
  let total_n = 3 * 1536
  let plane : FixedArray[Int32] = FixedArray::makei(total_n, i => {
    let t = i.to_double() / rate.to_double()
    (16000.0 * @math.sin(2.0 * 3.141592653589793 * 440.0 * t)).to_int()
  })
  let raw_ac3 = @libavcodec.ff_ac3_fixed_encode_stream([plane], rate, 96000, 4).unwrap()
  let ac3_track = @libavformat.av_ac3_open(raw_ac3).unwrap()
  assert_eq(ac3_track.frames.length(), 3)
  let frames : Array[Bytes] = []
  for f in ac3_track.frames {
    let s = f.pos.to_int()
    frames.push(raw_ac3[s:s + f.size].to_owned())
  }
  let cfg0 = @libavformat.AviAudioStreamConfig::new(
    "ac3",
    rate,
    ch,
    bit_rate=96000,
    frame_size=1536,
    title="Primary AC3",
  )
  let cfg1 = @libavformat.AviAudioStreamConfig::new(
    "pcm_s16le",
    rate,
    1,
    bits_per_sample=16,
    title="Backup PCM",
  )
  let mux = @libavformat.AviMuxer::new([cfg0, cfg1], tags=[("title", "Dual")]).unwrap()
  let pcm_chunk = Bytes::make(256, b'\x00')
  for pkt in frames {
    mux.write_packet(0, pkt).unwrap()
    mux.write_packet(1, pcm_chunk).unwrap()
  }
  let avi_bytes = mux.finish()
  let demux = @libavformat.av_avi_open(avi_bytes).unwrap()
  assert_eq(demux.tracks.length(), 2)
  assert_eq(demux.tracks[0].codec, "ac3")
  assert_eq(demux.tracks[1].codec, "pcm_s16le")
  assert_eq(
    avi_mux_test_find_tag(demux.tracks[0].tags, "title"),
    Some("Primary AC3"),
  )
  assert_eq(
    avi_mux_test_find_tag(demux.tracks[1].tags, "title"),
    Some("Backup PCM"),
  )
  assert_eq(demux.packets.length(), 6)

  // Decode first audio track (AC-3) via unified playback pipeline
  let decoded = @libavformat.decode_audio_file(avi_bytes)
  assert_eq(decoded.format_name, "avi")
  assert_eq(decoded.codec_id, "ac3")
  assert_eq(decoded.sample_rate, 48000)
  assert_eq(decoded.channels, 1)
  assert_eq(decoded.samples[0].length(), 3 * 1536)
}
