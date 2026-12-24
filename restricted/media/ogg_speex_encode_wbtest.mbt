///|
/// In-memory tests for `wav_to_ogg_speex` in `ogg_audio.mbt`: integer PCM
/// WAVs are encoded with the native Speex encoder, parsed with the restricted
/// Ogg Speex demuxer and decoded back with the restricted Speex decoder.

///|
/// `frames` interleaved signed-16 samples of a 440 Hz tone (plus a second
/// partial on channel 2 when `channels == 2`).
fn speex_test_tone(frames : Int32, rate : Int32, channels : Int32) -> Array[Int] {
  let out : Array[Int] = []
  let w = 2.0 * 3.141592653589793
  for i in 0..<frames {
    let t = i.to_double() / rate.to_double()
    out.push((@math.sin(w * 440.0 * t) * 12000.0).to_int())
    if channels == 2 {
      // Same tone at half amplitude: in-band stereo reconstructs correlated
      // channels well (uncorrelated ones are deliberately coarse).
      out.push((@math.sin(w * 440.0 * t) * 6000.0).to_int())
    }
  }
  out
}

///|
/// Best signal-to-noise ratio (energy ratio, not dB) of one channel over
/// decoder lags `0..=max_shift`, comparing `got[shift + i]` with `expect[i]`.
fn speex_test_best_snr(
  got : Array[Int],
  expect : Array[Int],
  channels : Int32,
  channel : Int,
  max_shift : Int,
) -> Double {
  let frames = expect.length() / channels
  let avail = got.length() / channels
  let mut best = 0.0
  for shift in 0..=max_shift {
    let n = if avail - shift < frames { avail - shift } else { frames }
    if n < frames / 2 {
      continue
    }
    let mut sig = 0.0
    let mut noise = 0.0
    for i in 0..<n {
      let o = expect[i * channels + channel]
      let d = got[(i + shift) * channels + channel] - o
      sig = sig + o.to_double() * o.to_double()
      noise = noise + d.to_double() * d.to_double()
    }
    let snr = if noise == 0.0 { 1.0e9 } else { sig / noise }
    if snr > best {
      best = snr
    }
  }
  best
}

///|
test "Ogg Speex encode: NB, WB and UWB mono round trip" {
  let cases : Array[(Int32, Int32, Int32)] = [
    (8000, 160, 40),
    (16000, 320, 143),
    (32000, 640, 349),
  ]
  let frames = 2000
  for mode, (rate, frame, lookahead) in cases {
    let samples = speex_test_tone(frames, rate, 1)
    let wav = ogg_test_wav(ogg_test_pack_s16(samples), 1, rate, 16)
    let spx = wav_to_ogg_speex(wav)
    let stream = require(@format_decode.av_ogg_speex_open(spx))
    assert_eq(stream.rate, rate)
    assert_eq(stream.channels, 1)
    assert_eq(stream.mode, mode)
    assert_eq(stream.frame_size, frame)
    assert_eq(stream.frames_per_packet, 1)
    assert_eq(stream.vbr, false)
    assert_eq(stream.total_samples, frames.to_int64())
    let nframes = (frames + lookahead + frame - 1) / frame
    assert_eq(stream.packets.length(), nframes)
    let comment = stream.comment_header
    assert_true(comment.length() > 11)
    assert_eq(comment[4:11], b"moonbit")
    let back = ogg_speex_to_wav(spx)
    let decoded = require(@wav.pcm_wav_read(back))
    assert_eq(decoded.sample_rate, rate)
    assert_eq(decoded.channels, 1)
    assert_eq(decoded.bits_per_sample, 16)
    let got = ogg_test_unpack_s16(decoded.samples)
    assert_eq(got.length(), nframes * frame)
    let snr = speex_test_best_snr(got, samples, 1, 0, lookahead + frame)
    assert_true(snr > 16.0, msg="mode \{mode}: snr \{snr}")
  }
}

///|
test "Ogg Speex encode: 8-bit mono tail and stereo in-band packets" {
  // 8-bit unsigned mono at 8 kHz with a partial final frame.
  let frames8 = 1000
  let raw8 = Bytes::makei(frames8, i => {
    let w = 2.0 * 3.141592653589793
    let t = i.to_double() / 8000.0
    ((@math.sin(w * 440.0 * t) * 100.0).to_int() + 128).to_byte()
  })
  let wav8 = ogg_test_wav(raw8, 1, 8000, 8)
  let spx8 = wav_to_ogg_speex(wav8)
  let stream8 = require(@format_decode.av_ogg_speex_open(spx8))
  assert_eq(stream8.rate, 8000)
  assert_eq(stream8.channels, 1)
  assert_eq(stream8.total_samples, frames8.to_int64())
  assert_eq(stream8.packets.length(), 7) // ceil((1000 + 40) / 160)
  let back8 = require(@wav.pcm_wav_read(ogg_speex_to_wav(spx8)))
  assert_eq(back8.bits_per_sample, 16)
  let got8 = ogg_test_unpack_s16(back8.samples)
  assert_eq(got8.length(), 7 * 160)
  let mut peak = 0
  for v in got8 {
    let a = if v < 0 { -v } else { v }
    if a > peak {
      peak = a
    }
  }
  assert_true(peak > 4000, msg="peak \{peak}")
  // Stereo is coded in-band: the header keeps channels = 2 and the packets
  // carry the mid signal plus the stereo side info.
  let frames_st = 1500
  let samples_st = speex_test_tone(frames_st, 16000, 2)
  let wav_st = ogg_test_wav(ogg_test_pack_s16(samples_st), 2, 16000, 16)
  let spx_st = wav_to_ogg_speex(wav_st, quality=6)
  let stream_st = require(@format_decode.av_ogg_speex_open(spx_st))
  assert_eq(stream_st.rate, 16000)
  assert_eq(stream_st.channels, 2)
  assert_eq(stream_st.mode, 1)
  assert_eq(stream_st.total_samples, frames_st.to_int64())
  let nframes_st = (frames_st + 143 + 320 - 1) / 320
  assert_eq(stream_st.packets.length(), nframes_st)
  let back_st = require(@wav.pcm_wav_read(ogg_speex_to_wav(spx_st)))
  assert_eq(back_st.sample_rate, 16000)
  assert_eq(back_st.channels, 2)
  let got_st = ogg_test_unpack_s16(back_st.samples)
  assert_eq(got_st.length(), nframes_st * 320 * 2)
  for channel in 0..<2 {
    let snr = speex_test_best_snr(got_st, samples_st, 2, channel, 143 + 320)
    assert_true(snr > 6.0, msg="channel \{channel}: snr \{snr}")
  }
}

///|
test "Ogg Speex encode: quality option and rejected inputs" {
  let samples = speex_test_tone(1600, 8000, 1)
  let wav = ogg_test_wav(ogg_test_pack_s16(samples), 1, 8000, 16)
  let default = wav_to_ogg_speex(wav)
  assert_true(default == wav_to_ogg_speex(wav, quality=8))
  let low = wav_to_ogg_speex(wav, quality=0)
  let high = wav_to_ogg_speex(wav, quality=10)
  assert_true(low != high)
  assert_true(low.length() < high.length())
  try {
    ignore(wav_to_ogg_speex(wav, quality=-1))
    fail("accepted quality -1")
  } catch {
    _ => ()
  }
  try {
    ignore(wav_to_ogg_speex(wav, quality=11))
    fail("accepted quality 11")
  } catch {
    _ => ()
  }
  // 44.1 kHz is not a Speex encoder rate.
  let wav44 = ogg_test_wav(ogg_test_pack_s16(samples), 1, 44100, 16)
  try {
    ignore(wav_to_ogg_speex(wav44))
    fail("accepted a 44.1 kHz WAV")
  } catch {
    _ => ()
  }
  // 24-bit PCM is outside the 8/16-bit scope.
  let wav24 = ogg_test_wav(Bytes::make(160 * 3, 0), 1, 8000, 24)
  try {
    ignore(wav_to_ogg_speex(wav24))
    fail("accepted a 24-bit WAV")
  } catch {
    _ => ()
  }
  // Empty audio and malformed input are rejected.
  let wav_empty = ogg_test_wav(b"", 1, 8000, 16)
  try {
    ignore(wav_to_ogg_speex(wav_empty))
    fail("accepted an empty WAV")
  } catch {
    _ => ()
  }
  try {
    ignore(wav_to_ogg_speex(b"not a wav"))
    fail("accepted junk bytes")
  } catch {
    _ => ()
  }
}