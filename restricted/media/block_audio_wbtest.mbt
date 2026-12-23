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
///|
/// Build a length-prefixed DVD LPCM packet from its payload bytes.
fn blk_test_dvd_packet(payload : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  out.push(((payload.length() >> 8) & 0xff).to_byte())
  out.push((payload.length() & 0xff).to_byte())
  for b in payload {
    out.push(b)
  }
  out
}

///|
test "block: DVD LPCM length-prefixed packets decode to 16/24-bit WAV" {
  // 16-bit stereo 48 kHz, split across two packets to exercise the
  // cross-packet block state.
  let p16a = blk_test_dvd_packet([
    b'\x00', b'\x01', b'\x00',
    b'\x03', b'\xe8', b'\xfc', b'\x18',
  ])
  let p16b = blk_test_dvd_packet([
    b'\x01', b'\x01', b'\x00',
    b'\x07', b'\xd0', b'\xf8', b'\x30',
  ])
  let raw16 : Array[Byte] = []
  raw16.append(p16a)
  raw16.append(p16b)
  let wav16 = dvd_lpcm_to_wav(Bytes::from_array(raw16))
  assert_eq(wav16.length(), 44 + 4 * 2)
  assert_eq(blk_test_data(wav16), b"\xe8\x03\x18\xfc\xd0\x07\x30\xf8")

  // 20-bit stereo 48 kHz: one 10-byte block yields four samples; the
  // decoder produces 20-bit values shifted 12, and the 24-bit WAV entry
  // shifts them to the 24-bit container (>> 8).
  let raw20 = blk_test_dvd_packet([
    b'\x00', b'\x41', b'\x80',
    b'\x12', b'\x34', b'\x56', b'\x78', b'\x9a', b'\xbc', b'\xde', b'\xf0',
    b'\xa5', b'\x5a',
  ])
  let wav20 = dvd_lpcm_to_wav(Bytes::from_array(raw20))
  assert_eq(wav20.length(), 44 + 4 * 3)
  assert_eq(
    blk_test_data(wav20),
    b"\xa0\x34\x12\x50\x78\x56\x50\xbc\x9a\xa0\xf0\xde",
  )

  // 24-bit stereo 48 kHz: one 12-byte block.
  let raw24 = blk_test_dvd_packet([
    b'\x00', b'\x81', b'\x00',
    b'\x12', b'\x34', b'\x56', b'\x78', b'\x9a', b'\xbc', b'\xde', b'\xf0',
    b'\x11', b'\x22', b'\x33', b'\x44',
  ])
  let wav24 = dvd_lpcm_to_wav(Bytes::from_array(raw24))
  assert_eq(wav24.length(), 44 + 4 * 3)
  assert_eq(
    blk_test_data(wav24),
    b"\x11\x34\x12\x22\x78\x56\x33\xbc\x9a\x44\xf0\xde",
  )

  // Malformed inputs: truncated packet, empty input, unsupported 28-bit
  // depth and changing stream parameters between packets.
  let bad_change : Array[Byte] = []
  bad_change.append(blk_test_dvd_packet([b'\x00', b'\x01', b'\x00', b'\x03', b'\xe8', b'\xfc', b'\x18']))
  bad_change.append(blk_test_dvd_packet([b'\x00', b'\x81', b'\x00', b'\x12', b'\x34']))
  let bad_cases : Array[(String, Bytes)] = [
    ("empty", b""),
    ("truncated", Bytes::from_array(raw16)[:5].to_owned()),
    ("unsupported-depth", Bytes::from_array(blk_test_dvd_packet([b'\x00', b'\xc1', b'\x00', b'\x00']))),
    ("bad-size", Bytes::from_array([b'\xff', b'\xff', b'\x00'])),
    ("no-samples", Bytes::from_array(blk_test_dvd_packet([b'\x00', b'\x01', b'\x00']))),
    ("parameter-change", Bytes::from_array(bad_change)),
  ]
  for c in bad_cases {
    let (_label, input) = c
    try dvd_lpcm_to_wav(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected DVD LPCM rejection")
    }
  }
}

///|
test "block: Blu-ray LPCM 20-bit padding and 24-bit WAV round trip" {
  let wav16 = encode_wav(2, 48000, 16, blk_test_pcm(100, 2))
  // 20-bit samples are 20-bit values left-justified in 24-bit words with
  // four zero low bits; decoding produces a 24-bit WAV that round-trips.
  let src24 : Array[Byte] = []
  let pcm20 = blk_test_pcm(100, 2)
  for i in 0..<(100 * 2) {
    let v = (pcm20[i * 2].to_int() | (pcm20[i * 2 + 1].to_int() << 8)) << 16 >> 16
    let u = v << 4
    src24.push((u & 0xff).to_byte())
    src24.push(((u >> 8) & 0xff).to_byte())
    src24.push(((u >> 16) & 0xff).to_byte())
  }
  let wav24 = encode_wav(2, 48000, 24, Bytes::from_array(src24))
  let raw20 = wav_to_bluray_lpcm(wav24, 20)
  assert_eq(raw20.length(), 4 + 100 * 2 * 3)
  assert_eq(raw20[2], 0x31)
  assert_eq(raw20[3], 0x80)
  let decoded20 = bluray_lpcm_to_wav(raw20)
  assert_eq(decoded20.length(), wav24.length())
  assert_eq(blk_test_data(decoded20), blk_test_data(wav24))
  // A 16-bit source encoded at 20 bits decodes to a 24-bit WAV.
  let raw20from16 = wav_to_bluray_lpcm(wav16, 20)
  let decoded20from16 = bluray_lpcm_to_wav(raw20from16)
  assert_eq(decoded20from16.length(), 44 + 100 * 2 * 3)
  // Invalid depths are still rejected.
  try wav_to_bluray_lpcm(wav16, 32) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid Blu-ray LPCM depth to be rejected")
  }
}
