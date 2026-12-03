///|
fn rm_mux_test_find_tag(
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
fn rm_mux_test_make_audio(
  sample_rate : Int32,
  channels : Int32,
  frames : Int32,
) -> @libavformat.DecodedAudio raise @libavformat.MediaError {
  let wav = @libavformat.wav_muxer_new(sample_rate, channels, 16).unwrap()
  let pcm : Array[Int32] = []
  for i = 0; i < frames; i = i + 1 {
    let t = i.to_double() / sample_rate.to_double()
    let l = (@math.sin(2.0 * 3.141592653589793 * 440.0 * t) * 14000.0).to_int()
    pcm.push(l)
    if channels == 2 {
      let r = (@math.sin(2.0 * 3.141592653589793 * 554.37 * t) * 12000.0).to_int()
      pcm.push(r)
    }
  }
  wav.write_samples(pcm[:])
  @libavformat.decode_audio_file(wav.finish())
}

///|
test "rm audio muxer AC-3 dnet roundtrip, metadata, and playback decode" {
  let src = rm_mux_test_make_audio(48000, 2, 4608)
  let rm_bytes = src.to_rm_ac3(
    tags=[
      ("title", "RM AC3 Test"),
      ("author", "MoonBit"),
      ("copyright", "2026"),
      ("comment", "RealMedia dnet"),
    ],
  )

  // Probe as RealMedia with max score
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(rm_bytes),
  )
  assert_true(fmt is Some(RealMedia))
  assert_eq(score, @libavformat.probe_score_max)

  // Demux with av_realmedia_open
  let rm = @libavformat.av_realmedia_open(rm_bytes).unwrap()
  assert_eq(rm.tracks.length(), 1)
  assert_eq(rm.tracks[0].codec, "ac3")
  assert_eq(rm.tracks[0].sample_rate, 48000)
  assert_eq(rm.tracks[0].channels, 2)
  assert_true(rm.packets.length() >= 3)
  assert_eq(rm_mux_test_find_tag(rm.metadata, "title"), Some("RM AC3 Test"))
  assert_eq(rm_mux_test_find_tag(rm.metadata, "author"), Some("MoonBit"))
  assert_eq(rm_mux_test_find_tag(rm.metadata, "copyright"), Some("2026"))
  assert_eq(
    rm_mux_test_find_tag(rm.metadata, "comment"),
    Some("RealMedia dnet"),
  )

  // End-to-end decode through playback pipeline
  let dec = @libavformat.decode_audio_file(rm_bytes)
  assert_eq(dec.format_name, "rm")
  assert_eq(dec.codec_id, "ac3")
  assert_eq(dec.sample_rate, 48000)
  assert_eq(dec.channels, 2)
  assert_true(dec.samples[0].length() >= 4608)
  let mut energy = 0.0
  for s in dec.samples[0] {
    energy = energy + s * s
  }
  assert_true(energy > 50.0)
}

///|
test "rm audio muxer validation and error rejection" {
  assert_true(
    @libavformat.rm_audio_muxer_new("ac3", 0, 2, 192000) is Err(_),
  )
  assert_true(
    @libavformat.rm_audio_muxer_new("ac3", 96000, 2, 192000) is Err(_),
  )
  assert_true(
    @libavformat.rm_audio_muxer_new("opus", 48000, 2, 192000) is Err(_),
  )
  assert_true(@libavformat.av_rm_mux_ac3(b"not-ac3") is Err(_))
}
