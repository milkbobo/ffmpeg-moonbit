///|
/// White-box tests for the additional audio container writers (VOC, SVX,
/// AVR, MAUD, MMF, telephony WAV/W64, AU G.722/G.726, CAF GSM/FLAC/MPEG/
/// ADPCM/float/G.711, MOV GSM, FLAC-in-WAV/W64, Wave64 float/G.711 and
/// Wave64 ADPCM). Inputs are generated inline.

///|
fn muxx_test_pcm16(n : Int32) -> Bytes {
  Bytes::makei(n * 2, i => {
    let idx = i / 2
    let phase = (idx * 53) % 2000
    let v = if phase < 1000 { phase - 500 } else { 500 - (phase - 1000) }
    let scaled = v * 8
    (scaled >> (8 * (i % 2))).to_byte()
  })
}

///|
fn muxx_test_pcm8(n : Int32) -> Bytes {
  Bytes::makei(n, i => {
    let phase = (i * 13) % 200
    (128 + phase - 100).to_byte()
  })
}

///|
test "audio mux extra: VOC round trips all codecs" {
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(200))
  for codec in ["pcm_u8", "pcm_s16le", "pcm_alaw", "pcm_mulaw"] {
    let voc = wav_to_voc(wav, codec)
    assert_eq(voc[0:20], b"Creative Voice File\x1a")
    let decoded = voc_to_wav(voc)
    assert_eq(decoded[0:4], b"RIFF")
    assert_true(decoded.length() > 44)
  }
  // 8 kHz mono 8-bit uses the legacy type 1 block; stereo uses type 8.
  let wav8 = encode_wav(1, 8000, 8, muxx_test_pcm8(300))
  let voc8 = wav_to_voc(wav8, "pcm_u8")
  assert_eq(voc8[26], b'\x01')
  let stereo8 = encode_wav(2, 8000, 8, muxx_test_pcm8(600))
  let voc_stereo = wav_to_voc(stereo8, "pcm_u8")
  assert_eq(voc_stereo[26], b'\x08')
  assert_true(voc_to_wav(voc_stereo).length() > 44)
  try wav_to_voc(wav, "pcm_s24le") catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported VOC codec to be rejected")
  }
}

///|
test "audio mux extra: SVX round trips 8 and 16 bit" {
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(160))
  let svx8 = wav_to_svx(wav, 8)
  assert_eq(svx8[0:4], b"FORM")
  assert_eq(svx8[8:12], b"8SVX")
  assert_eq(svx_to_wav(svx8)[0:4], b"RIFF")
  let svx16 = wav_to_svx(wav, 16)
  assert_eq(svx16[8:12], b"16SV")
  assert_eq(svx_to_wav(svx16)[0:4], b"RIFF")
  // Stereo adds a CHAN chunk.
  let stereo = encode_wav(2, 8000, 16, muxx_test_pcm16(320))
  let svx_stereo = wav_to_svx(stereo, 16)
  assert_true(svx_stereo.length() > 60)
  try wav_to_svx(wav, 12) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported SVX depth to be rejected")
  }
}

///|
test "audio mux extra: AVR round trips signed and unsigned" {
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(160))
  for bits in [8, 16] {
    for signed in [true, false] {
      let avr = wav_to_avr(wav, bits, signed)
      assert_eq(avr[0:4], b"2BIT")
      let decoded = avr_to_wav(avr)
      assert_eq(decoded[0:4], b"RIFF")
      assert_true(decoded.length() > 44)
    }
  }
  let stereo = encode_wav(2, 8000, 16, muxx_test_pcm16(320))
  assert_eq(avr_to_wav(wav_to_avr(stereo, 16, true))[0:4], b"RIFF")
  try wav_to_avr(wav, 24, true) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported AVR depth to be rejected")
  }
}

///|
test "audio mux extra: MAUD round trips all codecs" {
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(200))
  for codec in ["pcm_u8", "pcm_s16be", "pcm_alaw", "pcm_mulaw"] {
    let maud = wav_to_maud(wav, codec)
    assert_eq(maud[0:4], b"FORM")
    assert_eq(maud[8:12], b"MAUD")
    assert_eq(maud_to_wav(maud)[0:4], b"RIFF")
  }
  let stereo = encode_wav(2, 8000, 16, muxx_test_pcm16(400))
  assert_eq(maud_to_wav(wav_to_maud(stereo, "pcm_s16be"))[0:4], b"RIFF")
  try wav_to_maud(wav, "pcm_s24be") catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported MAUD codec to be rejected")
  }
}

///|
test "audio mux extra: MMF round trips Yamaha ADPCM" {
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(200))
  let mmf = wav_to_mmf(wav)
  assert_eq(mmf[0:4], b"MMMD")
  assert_eq(mmf_to_wav(mmf)[0:4], b"RIFF")
  let stereo = encode_wav(2, 8000, 16, muxx_test_pcm16(400))
  assert_eq(mmf_to_wav(wav_to_mmf(stereo))[0:4], b"RIFF")
  let bad_rate = encode_wav(1, 48000, 16, muxx_test_pcm16(200))
  try wav_to_mmf(bad_rate) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported MMF sample rate to be rejected")
  }
}

///|
test "audio mux extra: WAV and W64 telephony containers" {
  let wav8 = encode_wav(1, 8000, 16, muxx_test_pcm16(320))
  let gsm = wav_to_wav_gsm49(wav8, false)
  assert_eq(gsm[0:4], b"RIFF")
  assert_eq(gsm[20], b'\x31')
  let w64_gsm = wav_to_wav_gsm49(wav8, true)
  assert_eq(w64_gsm[0:16], @format_shared.w64_guid_riff)
  // G.722 at 16 kHz.
  let wav16 = encode_wav(1, 16000, 16, muxx_test_pcm16(400))
  let g722 = wav_to_wav_g722(wav16)
  assert_eq(g722[0:4], b"RIFF")
  assert_eq(g722[20], b'\x8f')
  assert_eq(g722[21], b'\x02')
  // G.726 at 8 kHz.
  let g726 = wav_to_wav_g726(wav8, 4)
  assert_eq(g726[20], b'\x45')
  assert_eq(g726[22], b'\x01')
  assert_eq(g726[34], b'\x04')
  // Wrong rate or stereo input is rejected without a resampler.
  let wav44 = encode_wav(1, 44100, 16, muxx_test_pcm16(320))
  try wav_to_wav_gsm49(wav44, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-8 kHz WAV49 input to be rejected")
  }
  let stereo16 = encode_wav(2, 16000, 16, muxx_test_pcm16(400))
  try wav_to_wav_g722(stereo16) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo G.722 WAV input to be rejected")
  }
}

///|
test "audio mux extra: AU G.722 and G.726LE round trip" {
  let wav16 = encode_wav(1, 16000, 16, muxx_test_pcm16(400))
  let au722 = wav_to_au_g722(wav16)
  assert_eq(au722[0:4], b".snd")
  assert_eq(au722[0], b'.')
  let decoded722 = au_to_wav(au722)
  assert_eq(decoded722[0:4], b"RIFF")
  assert_true(decoded722.length() > 44)
  let wav8 = encode_wav(1, 8000, 16, muxx_test_pcm16(320))
  for bits in [2, 3, 4, 5] {
    let au726 = wav_to_au_g726le(wav8, bits)
    assert_eq(au726[0:4], b".snd")
    assert_true(au_to_wav(au726).length() > 44)
  }
  try wav_to_au_g726le(wav8, 6) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid AU G.726 codeword width to be rejected")
  }
}

///|
test "audio mux extra: CAF GSM, ADPCM, FLAC, MP2, MP3 and samples" {
  let wav8 = encode_wav(1, 8000, 16, muxx_test_pcm16(320))
  let caf_gsm = wav_to_caf_gsm(wav8, false)
  assert_eq(caf_gsm[0:4], b"caff")
  assert_eq(caf_gsm[8:12], b"desc")
  let caf_gsm49 = wav_to_caf_gsm(wav8, true)
  assert_true(caf_gsm49.length() > 40)
  assert_true(caf_gsm != caf_gsm49)
  // ADPCM: 1024-byte blocks with the ms\0\1x fourcc.
  let wav_adpcm = encode_wav(1, 8000, 16, muxx_test_pcm16(2000))
  for codec in ["adpcm_ima_wav", "adpcm_ms"] {
    let caf = wav_to_caf_adpcm(wav_adpcm, codec)
    assert_eq(caf[0:4], b"caff")
    assert_true(caf.length() > 100)
  }
  // FLAC: 16- and 24-bit.
  let wav44 = encode_wav(1, 44100, 16, muxx_test_pcm16(1000))
  for bits in [16, 24, 32] {
    let caf = wav_to_caf_flac(wav44, bits)
    assert_eq(caf[0:4], b"caff")
    assert_true(caf.length() > 100)
  }
  try wav_to_caf_flac(wav44, 20) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported CAF FLAC depth to be rejected")
  }
  // MP2 and MP3: descriptor tag ".mp2"/".mp3" with a pakt table.
  let wav_mp = encode_wav(1, 44100, 16, muxx_test_pcm16(2000))
  let caf_mp2 = wav_to_caf_mp2(wav_mp)
  assert_eq(caf_mp2[0:4], b"caff")
  assert_eq(caf_mp2[8:12], b"desc")
  let caf_mp3 = wav_to_caf_mp3(wav_mp)
  assert_eq(caf_mp3[0:4], b"caff")
  assert_true(caf_mp2 != caf_mp3)
  // Floating-point and G.711 CAF samples.
  for codec in ["pcm_f32le", "pcm_f32be", "pcm_f64le", "pcm_f64be"] {
    let caf = wav_to_caf_samples(wav44, codec)
    assert_eq(caf[0:4], b"caff")
    assert_true(caf.length() > 100)
  }
  for codec in ["pcm_alaw", "pcm_mulaw"] {
    let caf = wav_to_caf_samples(wav8, codec)
    assert_eq(caf[0:4], b"caff")
    assert_true(caf.length() > 100)
  }
  try wav_to_caf_samples(wav8, "pcm_s16le") catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported CAF sample codec to be rejected")
  }
}

///|
test "audio mux extra: MOV GSM with exact presentation duration" {
  // 400 samples span three 160-sample GSM packets (480 coded samples).
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(400))
  let mov = wav_to_mov_gsm(wav)
  assert_eq(mov[4:8], b"ftyp")
  let decoded = mov_gsm_to_wav(mov)
  assert_eq(decoded[0:4], b"RIFF")
  assert_eq(decoded.length(), 44 + 480 * 2)
  let wav16 = encode_wav(1, 16000, 16, muxx_test_pcm16(400))
  try wav_to_mov_gsm(wav16) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-8 kHz MOV GSM input to be rejected")
  }
}

///|
test "audio mux extra: FLAC in WAV and Wave64" {
  let wav = encode_wav(1, 44100, 16, muxx_test_pcm16(1000))
  let riff = wav_to_wav_flac(wav, 16, false)
  assert_eq(riff[0:4], b"RIFF")
  assert_eq(riff[20], b'\xac')
  assert_eq(riff[21], b'\xf1')
  let w64 = wav_to_wav_flac(wav, 16, true)
  assert_eq(w64[0:16], @format_shared.w64_guid_riff)
  // More than two channels select WAVE_FORMAT_EXTENSIBLE.
  let surround = encode_wav(4, 44100, 16, muxx_test_pcm16(400 * 4))
  let ext = wav_to_wav_flac(surround, 16, false)
  assert_eq(ext[20], b'\xfe')
  assert_eq(ext[21], b'\xff')
  try wav_to_wav_flac(wav, 20, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported FLAC depth to be rejected")
  }
}

///|
test "audio mux extra: Wave64 float, G.711 and ADPCM" {
  let wav = encode_wav(1, 8000, 16, muxx_test_pcm16(320))
  for codec in ["pcm_alaw", "pcm_mulaw", "pcm_f64le"] {
    let w64 = wav_to_w64_samples(wav, codec)
    assert_eq(w64[0:16], @format_shared.w64_guid_riff)
    let decoded = w64_to_wav(w64)
    assert_eq(decoded[0:4], b"RIFF")
    assert_true(decoded.length() > 44)
  }
  for codec in ["adpcm_ima_wav", "adpcm_ms", "adpcm_yamaha"] {
    let w64 = wav_to_w64_adpcm(wav, codec, 1024)
    assert_eq(w64[0:16], @format_shared.w64_guid_riff)
    assert_true(w64.length() > 100)
  }
  try wav_to_w64_samples(wav, "pcm_f32le") catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported Wave64 sample codec to be rejected")
  }
}

///|
test "audio mux extra: DFPWM in WAV and Wave64" {
  let wav8 = encode_wav(1, 8000, 8, muxx_test_pcm8(800))
  let riff = wav_to_wav_dfpwm(wav8, false)
  assert_eq(riff[0:4], b"RIFF")
  assert_true(riff.length() > 60)
  let w64 = wav_to_wav_dfpwm(wav8, true)
  assert_eq(w64[0:16], @format_shared.w64_guid_riff)
  assert_true(w64.length() > 80)
  let stereo = encode_wav(2, 8000, 8, muxx_test_pcm8(800))
  try wav_to_wav_dfpwm(stereo, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo WAV DFPWM input to be rejected")
  }
}
