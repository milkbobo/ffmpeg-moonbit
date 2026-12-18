///|
/// White-box tests for the block and packet audio codecs. Inputs are
/// generated inline; lossy codecs are checked for exact framing and lengths
/// while PCM-like codecs (S302M, Blu-ray LPCM, DAUD, planar) round-trip
/// byte-exactly.

///|
fn blk_test_pcm(frames : Int32, channels : Int32) -> Bytes {
  let out : Array[Byte] = []
  for i in 0..<(frames * channels) {
    let phase = (i * 37) % 2400
    let v = if phase < 1200 { phase - 600 } else { 600 - (phase - 1200) }
    let s = v * 2
    out.push((s & 0xff).to_byte())
    out.push(((s >> 8) & 0xff).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn blk_test_data(wav : Bytes) -> Bytes {
  wav[44:].to_owned()
}

///|
test "block: SBC and mSBC round trip" {
  let mono = blk_test_pcm(512, 1)
  let wav = encode_wav(1, 16000, 16, mono)
  let sbc = wav_to_sbc(wav, false)
  assert_true(sbc.length() > 0)
  let decoded = sbc_to_wav(sbc)
  // 512 input frames are four whole 128-sample SBC frames.
  assert_eq(decoded.length(), 44 + 512 * 2)
  let msbc = wav_to_sbc(wav, true)
  // mSBC frames carry 120 samples; 512 input frames yield four frames.
  assert_eq(msbc.length(), 4 * 57)
  let decoded_msbc = sbc_to_wav(msbc)
  assert_eq(decoded_msbc.length(), 44 + 480 * 2)
  let mut nonzero = 0
  for b in blk_test_data(decoded_msbc) {
    if b != 0 {
      nonzero += 1
    }
  }
  assert_true(nonzero > 0)
  // Garbage is rejected rather than treated as frames.
  try sbc_to_wav(b"\x00\x01\x02\x03") catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid SBC input to be rejected")
  }
}

///|
test "block: classic aptX stereo round trip" {
  let stereo = blk_test_pcm(64, 2)
  let wav = encode_wav(2, 44100, 16, stereo)
  let aptx = wav_to_aptx(wav)
  // 64 frames are 16 four-frame blocks of 4 bytes.
  assert_eq(aptx.length(), 64)
  let decoded = aptx_to_wav(aptx, 44100)
  // 32-bit stereo WAV with 64 frames.
  assert_eq(decoded.length(), 44 + 64 * 2 * 4)
  let mono = encode_wav(1, 44100, 16, blk_test_pcm(64, 1))
  try wav_to_aptx(mono) catch {
    _ => ()
  } noraise {
    _ => fail("expected mono aptX input to be rejected")
  }
}

///|
test "block: S302M round trip preserves 16-bit and 24-bit samples" {
  let stereo16 = blk_test_pcm(100, 2)
  let wav16 = encode_wav(2, 48000, 16, stereo16)
  for bits in [16, 24] {
    let srcWav = if bits == 16 {
      wav16
    } else {
      let pcm = blk_test_pcm(100, 2)
      let out : Array[Byte] = []
      for i in 0..<(100 * 2) {
        let v = (pcm[i * 2].to_int() | (pcm[i * 2 + 1].to_int() << 8)) << 16 >> 16
        let u = v << 8
        out.push((u & 0xff).to_byte())
        out.push(((u >> 8) & 0xff).to_byte())
        out.push(((u >> 16) & 0xff).to_byte())
      }
      encode_wav(2, 48000, 24, Bytes::from_array(out))
    }
    let raw = wav_to_s302m(srcWav, bits)
    assert_true(raw.length() > 4)
    let decoded = s302m_to_wav(raw)
    assert_eq(decoded.length(), srcWav.length())
    assert_eq(blk_test_data(decoded), blk_test_data(srcWav))
  }
  // 48 kHz stereo is required by SMPTE 302M; mono is not a valid layout.
  let mono = encode_wav(1, 48000, 16, blk_test_pcm(100, 1))
  try wav_to_s302m(mono, 16) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid S302M channel layout to be rejected")
  }
}

///|
test "block: Blu-ray LPCM round trip preserves 16-bit and 24-bit samples" {
  let stereo16 = blk_test_pcm(100, 2)
  let wav16 = encode_wav(2, 48000, 16, stereo16)
  for bits in [16, 24] {
    let srcWav = if bits == 16 {
      wav16
    } else {
      let pcm = blk_test_pcm(100, 2)
      let out : Array[Byte] = []
      for i in 0..<(100 * 2) {
        let v = (pcm[i * 2].to_int() | (pcm[i * 2 + 1].to_int() << 8)) << 16 >> 16
        let u = v << 8
        out.push((u & 0xff).to_byte())
        out.push(((u >> 8) & 0xff).to_byte())
        out.push(((u >> 16) & 0xff).to_byte())
      }
      encode_wav(2, 48000, 24, Bytes::from_array(out))
    }
    let raw = wav_to_bluray_lpcm(srcWav, bits)
    assert_eq(raw.length(), 4 + 100 * 2 * (bits / 8))
    let decoded = bluray_lpcm_to_wav(raw)
    assert_eq(decoded.length(), srcWav.length())
    assert_eq(blk_test_data(decoded), blk_test_data(srcWav))
  }
  // Only 48/96/192 kHz are valid Blu-ray LPCM rates.
  let bad = encode_wav(2, 44100, 16, blk_test_pcm(100, 2))
  try wav_to_bluray_lpcm(bad, 16) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid Blu-ray LPCM rate to be rejected")
  }
}

///|
test "block: DAUD packet framing round trip" {
  let pcm = blk_test_pcm(300, 6)
  let wav = encode_wav(6, 96000, 16, pcm)
  let raw = wav_to_daud(wav)
  // One 2000-frame packet: 4-byte header + 300 frames * 6 ch * 3 bytes.
  assert_eq(raw.length(), 4 + 300 * 6 * 3)
  assert_eq(raw[0:4], b"\x15\x18\x80\x10")
  let decoded = daud_to_wav(raw, 6, 96000)
  assert_eq(decoded.length(), 44 + 300 * 6 * 2)
  assert_eq(blk_test_data(decoded), pcm)
  // D-Cinema DAUD is 5.1 at 96 kHz.
  let stereo = encode_wav(2, 96000, 16, blk_test_pcm(100, 2))
  try wav_to_daud(stereo) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-5.1 DAUD input to be rejected")
  }
}

///|
test "block: planar s16le and s16be interleave to interleaved WAV" {
  let frames = 100
  let interleaved = blk_test_pcm(frames, 2)
  let le : Array[Byte] = []
  let be : Array[Byte] = []
  for c in 0..<2 {
    for i in 0..<frames {
      let lo = interleaved[(i * 2 + c) * 2]
      let hi = interleaved[(i * 2 + c) * 2 + 1]
      le.push(lo)
      le.push(hi)
      be.push(hi)
      be.push(lo)
    }
  }
  let wav_le = planar_s16le_to_wav(
    Bytes::from_array(le),
    2,
    48000,
  )
  assert_eq(wav_le.length(), 44 + frames * 2 * 2)
  assert_eq(blk_test_data(wav_le), interleaved)
  let wav_be = planar_s16be_to_wav(
    Bytes::from_array(be),
    2,
    48000,
  )
  assert_eq(blk_test_data(wav_be), interleaved)
  try planar_s16le_to_wav(b"\x00\x01\x02", 2, 48000) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated planar input to be rejected")
  }
}


///|
test "block: SBC bitpool and bit-rate options change framing and round trip" {
  let stereo = blk_test_pcm(512, 2)
  let wav = encode_wav(2, 48000, 16, stereo)
  let default = wav_to_sbc(wav, false)
  let custom = wav_to_sbc(
    wav, false, bit_rate=256000, max_delay=13000, bitpool=40,
  )
  assert_true(default.length() > 0)
  assert_true(custom.length() > default.length())
  assert_eq(custom[2].to_int(), 40)
  assert_eq(sbc_to_wav(custom).length(), 44 + 512 * 2 * 2)
  try wav_to_sbc(wav, false, bitpool=256) catch {
    _ => ()
  } noraise {
    _ => fail("expected out-of-range SBC bitpool to be rejected")
  }
}