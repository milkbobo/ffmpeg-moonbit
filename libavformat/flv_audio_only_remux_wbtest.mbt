///|
/// Audio-only MP4/Matroska/MPEG-TS to FLV stream-copy remux tests.

///|
test "remux: audio-only MP4, Matroska and MPEG-TS Opus to Enhanced FLV keeps pre-skip and PCM" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=48000,
    serial=0x2468,
  ).unwrap()
  for _ in 0..<20 {
    mux.write_packet(packet).unwrap()
  }
  let ogg = mux.finish_trimmed(18000L).unwrap()
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 18000)
  let inputs : Array[(String, Bytes)] = [
    ("matroska", av_remux_to(ogg, output_format="matroska").unwrap()),
    ("mp4", av_remux_to(ogg, output_format="mp4").unwrap()),
    ("ts", av_remux_to(ogg, output_format="ts").unwrap()),
  ]
  for (label, input) in inputs {
    let flv = av_remux_to(input, output_format="flv").unwrap()
    assert_true(av_flv_open(flv) is Err("flv: no video track"), msg=label)
    let demux = av_flv_audio_open(flv).unwrap()
    assert_eq(demux.codec, "opus", msg=label)
    assert_eq(demux.sample_rate, 48000, msg=label)
    assert_eq(demux.channels, 1, msg=label)
    assert_eq(demux.priming, 312, msg=label)
    assert_eq(demux.extradata.unwrap().length(), 19, msg=label)
    assert_eq(demux.packets.length(), 20, msg=label)
    let mut last_pts = -1L
    for i, p in demux.packets {
      assert_eq(
        flv[p.pos:p.pos + p.size].to_owned(),
        packet,
        msg="\{label} opus \{i}",
      )
      assert_true(p.pts >= last_pts, msg="\{label} pts \{i}")
      last_pts = p.pts
    }
    let decoded = decode_audio_file(flv)
    assert_eq(decoded.codec_id(), "opus", msg=label)
    assert_eq(decoded.sample_rate(), 48000, msg=label)
    assert_eq(decoded.channels(), 1, msg=label)
    // FLV has no trailing discard, so the 888 end-trim samples stay.
    assert_eq(decoded.samples()[0].length(), 18000 + 888, msg=label)
    flv_opus_test_check_pcm(source, decoded, 888)
  }
}

///|
test "remux: audio-only MP4, Matroska and MPEG-TS AAC to FLV keeps ASC and packets" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let inputs : Array[(String, Bytes)] = [
    ("matroska", source.to_mkv_aac()),
    ("mp4", source.to_mp4_aac()),
    ("ts", source.to_ts_aac()),
  ]
  let outputs : Array[DecodedAudio] = []
  for (label, input) in inputs {
    let flv = av_remux_to(input, output_format="flv").unwrap()
    assert_true(av_flv_open(flv) is Err("flv: no video track"), msg=label)
    let demux = av_flv_audio_open(flv).unwrap()
    assert_eq(demux.codec, "aac", msg=label)
    assert_eq(demux.sample_rate, 44100, msg=label)
    assert_eq(demux.channels, 1, msg=label)
    assert_eq(demux.extradata.unwrap(), b"\x12\x08", msg=label)
    assert_true(demux.packets.length() > 0, msg=label)
    for i, p in demux.packets {
      assert_true(p.size > 0, msg="\{label} packet \{i}")
    }
    let decoded = decode_audio_file(flv)
    assert_eq(decoded.codec_id(), "aac", msg=label)
    assert_eq(decoded.sample_rate(), 44100, msg=label)
    assert_eq(decoded.channels(), 1, msg=label)
    assert_eq(
      decoded.samples()[0].length(),
      demux.packets.length() * 1024,
      msg=label,
    )
    outputs.push(decoded)
  }
  assert_eq(outputs.length(), 3)
  for i in 1..<outputs.length() {
    mkv_mp4_test_pcm_equal(outputs[0], outputs[i])
  }
}

///|
test "remux: audio-only MPEG-TS MP3 to FLV keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp3 = source.to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let mux = ts_muxer_new(video=false, audio_stream_type=0x03)
  let mut samples = 0L
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    let data = mp3[start:start + frame.size].to_owned()
    let pts = @libavutil.av_rescale(
      samples,
      90000L,
      parsed.sample_rate.to_int64(),
    )
    mux.write_audio(pts, data)
    samples += frame.duration.to_int64()
  }
  let ts = mux.finish()
  let flv = av_remux_to(ts, output_format="flv").unwrap()
  assert_true(av_flv_open(flv) is Err("flv: no video track"))
  let demux = av_flv_audio_open(flv).unwrap()
  assert_eq(demux.codec, "mp3")
  assert_eq(demux.sample_rate, parsed.sample_rate)
  assert_eq(demux.channels, parsed.channels)
  assert_eq(demux.priming, 0)
  assert_true(demux.packets.length() > 0)
  let decoded = decode_audio_file(flv)
  assert_eq(decoded.codec_id(), "mp3")
  assert_eq(decoded.sample_rate(), parsed.sample_rate)
  assert_eq(decoded.channels(), parsed.channels)
  mkv_mp4_test_pcm_equal(decode_audio_file(ts), decoded)
}
