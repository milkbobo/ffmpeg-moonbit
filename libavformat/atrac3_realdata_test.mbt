///|
fn check_atrac3_pcm(
  audio : @libavformat.DecodedAudio,
  reference_b64 : Bytes,
  frames : Int32,
  stride : Int32,
) -> Unit raise {
  assert_eq(audio.codec_id(), "atrac3")
  assert_eq(audio.sample_rate(), 44100)
  assert_eq(audio.channels(), 2)
  let wav = audio.to_wav_s16()
  assert_eq(wav.length(), 44 + frames * 1024 * 4)
  let reference = @libavutil.av_base64_decode(
    reference_b64,
    reference_b64.length(),
  ).unwrap()
  assert_eq(reference.length(), (frames * 2048 + stride - 1) / stride * 2)
  for i in 0..<(reference.length() / 2) {
    let offset = 44 + 2 * i * stride
    let got = wav[offset].to_int() | (wav[offset + 1].to_int() << 8)
    let expected = reference[2 * i].to_int() |
      (reference[2 * i + 1].to_int() << 8)
    let delta = (got - expected) << 16 >> 16
    assert_true(
      delta.abs() <= 1,
      msg="interleaved sample \{i * stride}: delta \{delta}",
    )
  }
}

///|
fn check_atrac3_wav(
  input_b64 : Bytes,
  reference_b64 : Bytes,
  frames : Int32,
) -> Unit raise {
  let input = @libavutil.av_base64_decode(input_b64, input_b64.length()).unwrap()
  let audio = @libavformat.decode_audio_file(input)
  assert_eq(audio.format_name(), "wav")
  check_atrac3_pcm(audio, reference_b64, frames, 23)
}

///|
fn check_atrac3_rm(
  input_b64 : Bytes,
  reference_b64 : Bytes,
  frames : Int32,
) -> Unit raise {
  let input = @libavutil.av_base64_decode(input_b64, input_b64.length()).unwrap()
  let audio = @libavformat.decode_audio_file(input)
  assert_eq(audio.format_name(), "rm")
  check_atrac3_pcm(audio, reference_b64, frames, 127)
}

///|
test "ATRAC3 playback through OMA remux" {
  let input = @libavutil.av_base64_decode(at3_wav_066, at3_wav_066.length()).unwrap()
  let oma = @libavformat.av_oma_mux(
    "atrac3",
    44100,
    2,
    input[60:].to_owned(),
    block_align=192,
    extradata=input[38:52].to_owned(),
  ).unwrap()
  let audio = @libavformat.decode_audio_file(oma)
  assert_eq(audio.format_name(), "oma")
  check_atrac3_pcm(audio, at3_pcm_066, 17, 23)
}
