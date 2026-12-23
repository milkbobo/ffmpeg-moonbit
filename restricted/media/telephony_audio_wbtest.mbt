///|
/// White-box tests for the raw telephony and bit-packed audio codecs. All
/// inputs are generated inline so no filesystem fixtures are needed.

///|
fn telem_test_pcm16(n : Int32) -> Bytes {
  Bytes::makei(n * 2, i => {
    let idx = i / 2
    // A small triangle wave keeps every lossy codec exercised with non-zero
    // signal and no clipping.
    let phase = (idx * 53) % 2000
    let v = if phase < 1000 { phase - 500 } else { 500 - (phase - 1000) }
    let scaled = v * 8
    (scaled >> (8 * (i % 2))).to_byte()
  })
}

///|
fn telem_test_samples(wav : Bytes) -> Array[Int32] {
  let out : Array[Int32] = []
  for i in (44 / 2)..<(wav.length() / 2) {
    let v = (wav[i * 2].to_int() | (wav[i * 2 + 1].to_int() << 8)) & 0xFFFF
    out.push(if v >= 32768 { v - 65536 } else { v })
  }
  out
}

///|
test "telephony: G.711 A-law and mu-law round trip" {
  let pcm = telem_test_pcm16(200)
  let wav = encode_wav(1, 8000, 16, pcm)
  for law in ["alaw", "mulaw"] {
    let raw = if law == "alaw" {
      wav_to_alaw(wav)
    } else {
      wav_to_mulaw(wav)
    }
    assert_eq(raw.length(), 200)
    let decoded = if law == "alaw" {
      alaw_to_wav(raw, 1, 8000)
    } else {
      mulaw_to_wav(raw, 1, 8000)
    }
    assert_eq(decoded.length(), 44 + 400)
    let samples = telem_test_samples(decoded)
    assert_eq(samples.length(), 200)
    let mut max = 0
    for i in 0..<200 {
      let lo = pcm[i * 2].to_int()
      let hi = pcm[i * 2 + 1].to_int()
      let unsigned = lo | (hi << 8)
      let want = if unsigned >= 32768 { unsigned - 65536 } else { unsigned }
      let got = samples[i]
      let diff = if got > want { got - want } else { want - got }
      if diff > max {
        max = diff
      }
    }
    assert_true(max <= 512)
  }
}

///|
test "telephony: G.722 encodes pairs and decodes to 16 kHz mono" {
  let wav = encode_wav(1, 16000, 16, telem_test_pcm16(400))
  let raw = wav_to_g722(wav)
  assert_eq(raw.length(), 200)
  let decoded = g722_to_wav(raw)
  assert_eq(decoded.length(), 44 + 400 * 2)
  let samples = telem_test_samples(decoded)
  assert_eq(samples.length(), 400)
  let mut nonzero = false
  for v in samples {
    if v != 0 {
      nonzero = true
    }
  }
  assert_true(nonzero)
  // G.722 requires mono input.
  let stereo = encode_wav(2, 16000, 16, telem_test_pcm16(400))
  try wav_to_g722(stereo) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo G.722 input to be rejected")
  }
}

///|
test "telephony: G.726 all code sizes round trip" {
  let wav = encode_wav(1, 8000, 16, telem_test_pcm16(400))
  for bits in [2, 3, 4, 5] {
    let raw = wav_to_g726(wav, bits, false)
    assert_eq(raw.length(), (400 * bits + 7) / 8)
    let decoded = g726_to_wav(raw, bits, 8000, false)
    assert_eq(decoded.length(), 44 + 400 * 2)
    assert_eq(telem_test_samples(decoded).length(), 400)
  }
  // Little-endian packing round-trips with the same length.
  let le = wav_to_g726(wav, 4, true)
  assert_eq(le.length(), 200)
  let leWav = g726_to_wav(le, 4, 8000, true)
  assert_eq(leWav.length(), 44 + 400 * 2)
  // 6-bit G.726 is not defined.
  try wav_to_g726(wav, 6, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid G.726 code size to be rejected")
  }
}

///|
test "telephony: GSM 06.10 native and WAV49 round trip" {
  let wav = encode_wav(1, 8000, 16, telem_test_pcm16(320))
  let native = wav_to_gsm(wav, false)
  assert_eq(native.length(), 2 * 33)
  let decoded = gsm_to_wav(native, 8000, false)
  assert_eq(decoded.length(), 44 + 320 * 2)
  let wav49 = wav_to_gsm(wav, true)
  assert_eq(wav49.length(), 65)
  let decoded49 = gsm_to_wav(wav49, 8000, true)
  assert_eq(decoded49.length(), 44 + 320 * 2)
  // A truncated native frame is rejected.
  try gsm_to_wav(native[0:20].to_owned(), 8000, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated GSM stream to be rejected")
  }
}

///|
test "telephony: DFPWM encode and decode" {
  let pcm : Array[Byte] = Array::makei(800, i => {
    let phase = (i * 17) % 300
    let v = if phase < 150 { phase * 2 } else { 300 - phase * 2 }
    (128 + v).to_byte()
  })
  let wav = encode_wav(1, 8000, 8, Bytes::from_array(pcm))
  let raw = wav_to_dfpwm(wav)
  assert_eq(raw.length(), 100)
  let decoded = dfpwm_to_wav(raw, 8000)
  assert_eq(decoded.length(), 44 + 800)
  let mut differing = 0
  for i in 0..<800 {
    if decoded[44 + i] != b'\x80' {
      differing += 1
    }
  }
  assert_true(differing > 0)
  // DFPWM input must be mono 8/16-bit PCM.
  let stereo = encode_wav(2, 8000, 8, Bytes::make(64, b'\x80'))
  try wav_to_dfpwm(stereo) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo DFPWM input to be rejected")
  }
}
