///|
test "amix accepts named and positional settings" {
  let (inputs, mix) = decode_audio_parse_mix(
    "3:duration=shortest:weights=1 -0.5:normalize=0:dropout_transition=0",
  )
  assert_eq(inputs, Some(3))
  assert_true(mix.duration is Shortest)
  assert_eq(mix.weights, [1.0, -0.5])
  assert_false(mix.normalize)
  assert_eq(mix.dropout_transition, 0.0)
}

///|
test "amix validates command-line options" {
  for
    options in [
      "duration=end", "inputs=0", "normalize=maybe", "dropout_transition=-1", "weights=bad",
      "weights=", "unused=1",
    ] {
    let parsed = Some(decode_audio_parse_mix(options)) catch { _ => None }
    assert_true(parsed is None)
  }
}

///|
test "amix converts overlays to the main PCM rate and layout before the filter chain" {
  let main_wav = @avf.wav_muxer_new(16000, 2, 16).unwrap()
  let main_samples = Array::makei(128, i => {
    if i % 2 == 0 {
      8192
    } else {
      -8192
    }
  })
  main_wav.write_samples(main_samples[:])
  let mono_wav = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  let mono_samples : Array[Int32] = Array::make(64, 16384)
  mono_wav.write_samples(mono_samples[:])
  let main_audio = @avf.decode_audio_file(main_wav.finish())
  let overlay = @avf.decode_audio_file(mono_wav.finish())
  let (_, options) = decode_audio_parse_mix("duration=first:normalize=0")
  let mixed = decode_audio_mix_tracks(main_audio, [overlay], options)
  let edited = decode_audio_apply_edits(
    mixed,
    decode_audio_parse_edits("volume=0.5"),
    integer_output=true,
    source_domain=Some(Floating),
  )
  assert_eq(edited.sample_rate(), 16000)
  let rows = edited.samples()
  assert_eq(rows.length(), 2)
  assert_eq(rows[0].length(), 64)
  assert_true((rows[0][32] - 0.3017767).abs() < 0.0001)
  assert_true((rows[1][32] - 0.0517767).abs() < 0.0001)
}
