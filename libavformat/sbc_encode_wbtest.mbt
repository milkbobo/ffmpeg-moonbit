///|
/// The deterministic interleaved test signal shared with the FFmpeg runs:
/// sample i is `i * 12289 % 65536 - 32768`, 5203 samples per channel.
fn sbc_test_pcm(channels : Int32) -> Array[Int32] {
  Array::makei(5203 * channels, i => i * 12289 % 65536 - 32768)
}

///|
/// Encode the test signal with explicit encoder parameters, whole frames
/// only.
fn sbc_test_encode(
  rate : Int32,
  channels : Int32,
  msbc~ : Bool = false,
  bit_rate~ : Int32 = 128000,
  max_delay~ : Int32 = 13000,
  bitpool~ : Int32 = 0,
) -> Bytes {
  let encoder = @libavcodec.SbcEncoder::new(
    rate,
    channels,
    msbc~,
    bit_rate~,
    max_delay~,
    bitpool~,
  ).unwrap()
  let pcm = sbc_test_pcm(channels)
  let per_frame = encoder.frame_samples() * channels
  let out : Array[Byte] = []
  for i = 0; i + per_frame <= pcm.length(); i = i + per_frame {
    for byte in encoder.encode_frame(pcm[i:i + per_frame]) {
      out.push(byte)
    }
  }
  Bytes::from_array(out)
}

///|
/// FFmpeg 9.0.2 `ffmpeg -f s16le -ar RATE -ac CH -i pcm -c:a sbc OPTIONS
/// -f sbc` output for the test signal. `bit_rate` is `-b:a`, `max_delay`
/// is `-sbc_delay` in microseconds and `bitpool` is `-q:a`; unset values
/// are the encoder defaults. `samples` and `size` describe one frame.
test "SBC and mSBC encoders match FFmpeg byte for byte across frame layouts" {
  for
    (rate, channels, msbc, bit_rate, max_delay, bitpool, samples, size, md5) in [
      (
        48000, 2, false, 128000, 13000, 0, 128, 43, "c0a8265760345605503fa38bd697bb8c",
      ),
      (
        44100, 1, false, 128000, 13000, 0, 128, 46, "80076082c530a04d84314627c448e2ab",
      ),
      (
        16000, 2, false, 128000, 13000, 0, 128, 129, "61c1ff32492245fb45306995f5e3682d",
      ),
      (
        16000, 1, false, 128000, 13000, 0, 128, 128, "1eb38300b6b85c5cf9bff8b2bccc39f1",
      ),
      (
        32000, 2, false, 128000, 13000, 0, 128, 65, "999b92dc1e3b5ab77d125dfd8820c089",
      ),
      (
        32000, 1, false, 128000, 13000, 0, 128, 64, "48cf571f77b83c4a6d728fdb5d73a0e2",
      ),
      (
        48000, 1, false, 128000, 13000, 0, 128, 42, "f11b7d2a60976296f638f3fd29fa0314",
      ),
      (
        44100, 2, false, 128000, 13000, 0, 128, 47, "a2594ed5796f161f886265c649dd815d",
      ),
      // Plain stereo instead of joint stereo.
      (
        48000, 2, false, 320000, 13000, 0, 128, 106, "2becc597a5cf73f0034025bc81a9da34",
      ),
      // Four subbands, either requested by the bit rate or the delay.
      (
        48000, 2, false, 512000, 13000, 0, 64, 85, "5f1853efb20a62c5580c0892f60d7d6c",
      ),
      (
        16000, 1, false, 96000, 3000, 0, 16, 12, "03ae2436c4d88633bc942dcc1570cece",
      ),
      (
        48000, 2, false, 128000, 2000, 0, 48, 16, "1457ed7b56884ecb298b1e8015e38b00",
      ),
      (
        16000, 2, false, 200000, 5000, 0, 32, 50, "93fb95befd3b056a64e56b83356f3834",
      ),
      // A fixed bitpool.
      (
        44100, 2, false, 128000, 13000, 40, 128, 93, "1aea436eb64a937600913c9069813858",
      ),
      (
        16000, 1, true, 128000, 13000, 0, 120, 57, "504235a60c711beb63771c53a5e22278",
      ),
    ] {
    let data = sbc_test_encode(
      rate,
      channels,
      msbc~,
      bit_rate~,
      max_delay~,
      bitpool~,
    )
    assert_eq(telephony_md5(data), md5)
    let frames = 5203 / samples
    assert_eq(data.length(), frames * size)
    let track = av_sbc_open(data).unwrap()
    assert_eq(track.sample_rate, rate)
    assert_eq(track.channels, channels)
    assert_eq(track.total_samples, (frames * samples).to_int64())
    assert_eq(track.frames.length(), frames)
    for frame in track.frames {
      assert_eq(frame.size, size)
    }
    assert_eq(track.profile, if msbc { "mSBC" } else { "SBC" })
    // The stream decodes back to the padded length.
    let audio = decode_audio_file(data)
    assert_eq(audio.samples[0].length(), frames * samples)
    assert_eq(audio.channels(), channels)
  }
}

///|
test "SBC export uses FFmpeg's default layout and drops an incomplete final frame" {
  for
    (rate, channels, size, md5) in [
      (48000, 2, 43, "c0a8265760345605503fa38bd697bb8c"),
      (44100, 1, 46, "80076082c530a04d84314627c448e2ab"),
    ] {
    let wav = wav_muxer_new(rate, channels, 16).unwrap()
    wav.write_samples(sbc_test_pcm(channels)[:])
    let audio = decode_audio_file(wav.finish())
    let data = audio.to_sbc()
    assert_eq(telephony_md5(data), md5)
    let track = av_sbc_open(data).unwrap()
    assert_eq(track.frames.length(), 40)
    assert_eq((track.frames[0].size, track.frames[39].size), (size, size))
    assert_eq(track.total_samples, 5120L)
  }
}

///|
test "mSBC export resamples to 16 kHz mono and rejects stereo" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(sbc_test_pcm(1)[:])
  let data = decode_audio_file(wav.finish()).to_sbc(msbc=true)
  let track = av_sbc_open(data).unwrap()
  assert_eq((track.sample_rate, track.profile), (16000, "mSBC"))
  assert_eq(track.frames.length(), data.length() / 57)
  let joint = @libavutil.av_base64_decode(sbc_joint_fixture, 2048).unwrap()
  let stereo = decode_audio_file(joint)
  let error = try stereo.to_sbc(msbc=true) catch {
    UnsupportedCodec(message) => message
    _ => fail("stereo mSBC export raised a different error")
  } noraise {
    _ => fail("stereo mSBC export should fail")
  }
  assert_eq(error, "mSBC export requires a mono track")
  assert_eq(
    @libavcodec.encode_sbc(sbc_test_pcm(2)[:], 22050, 2).unwrap_err(),
    "sbc: supported sample rates are 16000, 32000, 44100 and 48000",
  )
}
