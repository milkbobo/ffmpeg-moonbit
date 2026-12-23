///|
/// White-box round-trip tests for the file/elementary-stream audio encoders.

///|
fn aenc_test_pcm(frames : Int32, channels : Int32) -> Bytes {
  let out : Array[Byte] = []
  for i in 0..<(frames * channels) {
    let phase = (i * 41) % 2400
    let v = if phase < 1200 { phase - 600 } else { 600 - (phase - 1200) }
    let s = v * 3
    out.push((s & 0xff).to_byte())
    out.push(((s >> 8) & 0xff).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn aenc_test_data(wav : Bytes) -> Bytes {
  wav[44:].to_owned()
}

///|
test "encoders: TTA and WavPack are lossless round trips" {
  let pcm = aenc_test_pcm(400, 2)
  let wav = encode_wav(2, 8000, 16, pcm)
  // TTA: stereo 8 kHz, 16-bit.
  let tta = wav_to_tta(wav)
  assert_true(tta.has_prefix(b"TTA1"))
  let tta_back = tta_to_wav(tta)
  assert_eq(tta_back.length(), 44 + 400 * 2 * 2)
  assert_eq(aenc_test_data(tta_back), pcm)
  let tta8wav = encode_wav(1, 8000, 8, Bytes::makei(400, i => ((i * 7) & 0xff).to_byte()))
  let tta8 = wav_to_tta(tta8wav)
  assert_eq(aenc_test_data(tta_to_wav(tta8)), aenc_test_data(tta8wav))
  // WavPack: stereo 16-bit and mono 32-bit.
  let wv = wav_to_wavpack(wav)
  assert_true(wv.length() > 4)
  let wv_back = wavpack_to_wav(wv)
  assert_eq(wv_back.length(), 44 + 400 * 2 * 2)
  assert_eq(aenc_test_data(wv_back), pcm)
  let pcm32 : Array[Byte] = Array::makei(400 * 4, i => {
    let idx = i / 4
    let phase = (idx * 41) % 2400
    let v = if phase < 1200 { phase - 600 } else { 600 - (phase - 1200) }
    let s = v * 50000
    ((s >> (8 * (i % 4))) & 0xff).to_byte()
  })
  let wav32 = encode_wav(1, 8000, 32, Bytes::from_array(pcm32))
  let wv32 = wav_to_wavpack(wav32)
  assert_eq(aenc_test_data(wavpack_to_wav(wv32)), Bytes::from_array(pcm32))
  // TTA rejects 32-bit input.
  try wav_to_tta(wav32) catch {
    _ => ()
  } noraise {
    _ => fail("expected 32-bit TTA input to be rejected")
  }
}

///|
test "encoders: QOA file round trip is lossy but keeps length" {
  let pcm = aenc_test_pcm(500, 1)
  let wav = encode_wav(1, 8000, 16, pcm)
  let qoa = wav_to_qoa(wav)
  assert_true(qoa.has_prefix(b"qoaf"))
  let back = qoa_to_wav(qoa)
  assert_eq(back.length(), 44 + 500 * 2)
  let mut signal = 0.0
  let mut noise = 0.0
  for i in 0..<500 {
    let want = (pcm[i * 2].to_int() | (pcm[i * 2 + 1].to_int() << 8)) << 16 >> 16
    let got = (back[44 + i * 2].to_int() | (back[45 + i * 2].to_int() << 8)) << 16 >> 16
    signal = signal + want.to_double() * want.to_double()
    let diff = (want - got).to_double()
    noise = noise + diff * diff
  }
  // 16-bit QOA should be within 20 dB of the source: noise under 1% energy.
  assert_true(noise < signal / 100.0)
}

///|
test "encoders: RoQ DPCM chunks round trip with 735-frame padding" {
  let pcm = aenc_test_pcm(100, 2)
  let wav = encode_wav(2, 8000, 16, pcm)
  let raw = wav_to_roq_dpcm(wav)
  assert_true(raw.length() > 8)
  assert_eq(raw[0].to_int(), 0x21)
  assert_eq(raw[1], b'\x10')
  let back = roq_dpcm_to_wav(raw, 2, 8000)
  // One 735-frame chunk is produced and zero padded.
  assert_eq(back.length(), 44 + 735 * 2 * 2)
  // Mono also round-trips to a whole chunk.
  let mono = encode_wav(1, 8000, 16, aenc_test_pcm(100, 1))
  let raw_mono = wav_to_roq_dpcm(mono)
  assert_eq(raw_mono[0].to_int(), 0x20)
  assert_eq(roq_dpcm_to_wav(raw_mono, 1, 8000).length(), 44 + 735 * 2)
  // Invalid channels are rejected.
  try roq_dpcm_to_wav(raw, 3, 8000) catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel RoQ DPCM to be rejected")
  }
}

///|
test "encoders: ADPCM WAV round trip for IMA, MS and Yamaha" {
  let pcm = aenc_test_pcm(400, 2)
  let wav = encode_wav(2, 8000, 16, pcm)
  for codec in ["adpcm_ima_wav", "adpcm_ms", "adpcm_yamaha"] {
    for block in [256, 1024] {
      let coded = wav_to_adpcm_wav(wav, codec, block)
      assert_true(coded.has_prefix(b"RIFF"))
      assert_eq(coded[8:12], b"WAVE")
      let decoded = adpcm_wav_to_wav(coded)
      assert_eq(decoded.length(), 44 + 400 * 2 * 2)
      let mut energy = 0
      for b in aenc_test_data(decoded) {
        if b != 0 {
          energy += 1
        }
      }
      assert_true(energy > 0)
    }
  }
  // Unknown codec and invalid block sizes are rejected.
  try wav_to_adpcm_wav(wav, "adpcm_unknown", 1024) catch {
    _ => ()
  } noraise {
    _ => fail("expected unknown ADPCM codec to be rejected")
  }
  try wav_to_adpcm_wav(wav, "adpcm_ms", 1000) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-power-of-two block size to be rejected")
  }
}

///|
test "encoders: MP2 and MP3 elementary streams decode" {
  let pcm = aenc_test_pcm(3 * 1152, 2)
  let wav = encode_wav(2, 44100, 16, pcm)
  // MP2 at 192 kbit/s: three frames of 1152 samples decode back at full length.
  let mp2 = wav_to_mp2(wav, 192000)
  assert_true(mp2.length() > 100)
  let mp2_wav = mpeg_audio_to_wav(mp2)
  assert_eq(mp2_wav.length(), 44 + 3 * 1152 * 2 * 2)
  // MP3 at 128 kbit/s: framed stream decodes, with encoder/decoder delay.
  let mp3 = wav_to_mp3(wav, 128000)
  assert_true(mp3.length() > 100)
  let mp3_wav = mpeg_audio_to_wav(mp3)
  assert_true(mp3_wav.length() > 44 + 2 * 1152 * 2 * 2)
  // Unsupported configurations fail cleanly.
  try wav_to_mp3(wav, 12345) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid MP3 bitrate to be rejected")
  }
  try wav_to_mp2(wav, 12345) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid MP2 bitrate to be rejected")
  }
}

///|
test "swf muxer: encodes wav to mp3 swf and decodes back" {
  let samples : Array[Int32] = []
  for i in 0..<5000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let swf = wav_to_swf(wav, 128000, false)
  assert_true(swf.has_prefix(b"FWS"))
  assert_eq(swf[3], (4).to_byte())
  let back = swf_audio_to_wav(swf)
  assert_true(back.has_prefix(b"RIFF"))
  assert_eq(back[22], (1).to_byte())
  assert_eq(back[24], (0x44).to_byte())
  assert_eq(back[25], (0xac).to_byte())
  assert_true(back.length() > 44)
  let swf9 = wav_to_swf(wav, 128000, true)
  assert_eq(swf9[3], (9).to_byte())
  let wav16 = acw_wav_from_samples(samples, 16, 16000, 1)
  try wav_to_swf(wav16, 128000, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected 16 kHz SWF rejection")
  }
}///|
test "mp3 tagging: info frame and id3 tags keep decoded PCM identical" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let raw = wav_to_mp3(wav, 128000)
  let tagged = wav_to_mp3_tagged(
    wav, 128000, true, "My Title", "My Artist", "My Album",
  )
  assert_true(tagged.has_prefix(b"ID3"))
  let mut found_info = false
  for i in 0..<(tagged.length() - 4) {
    if tagged[i:i + 4] == b"Info"[:] {
      found_info = true
    }
  }
  assert_true(found_info)
  assert_eq(mpeg_audio_to_wav(tagged), mpeg_audio_to_wav(raw))
  let tags = @format_shared.id3v2_read_tags(tagged).unwrap()
  assert_eq(tags.length(), 3)
  assert_eq(tags[0], ("title", "My Title"))
  assert_eq(tags[1], ("artist", "My Artist"))
  assert_eq(tags[2], ("album", "My Album"))
}
///|
test "mkv flac: encodes wav to matroska and rejects malformed flac" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
    samples.push(((i * 53 + 7) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 2)
  let mkv = wav_to_mkv_flac(wav)
  assert_eq(mkv[:4], b"\x1a\x45\xdf\xa3"[:])
  let mut found = false
  for i in 0..<(mkv.length() - 6) {
    if mkv[i:i + 6] == b"A_FLAC"[:] {
      found = true
    }
  }
  assert_true(found)
  try flac_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed FLAC rejection")
  }
}
///|
test "mkv vorbis: encodes wav to matroska and rejects malformed ogg" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
    samples.push(((i * 53 + 7) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 2)
  let mkv = wav_to_mkv_vorbis(wav)
  assert_eq(mkv[:4], b"\x1a\x45\xdf\xa3"[:])
  let mut found = false
  for i in 0..<(mkv.length() - 8) {
    if mkv[i:i + 8] == b"A_VORBIS"[:] {
      found = true
    }
  }
  assert_true(found)
  try vorbis_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Ogg Vorbis rejection")
  }
}
///|
test "mkv mp3: encodes wav to matroska and rejects malformed mp3" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let mkv = wav_to_mkv_mp3(wav, 128000)
  assert_eq(mkv[:4], b"\x1a\x45\xdf\xa3"[:])
  let mut found = false
  for i in 0..<(mkv.length() - 9) {
    if mkv[i:i + 9] == b"A_MPEG/L3"[:] {
      found = true
    }
  }
  assert_true(found)
  try mp3_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed MP3 rejection")
  }
}
///|
test "mkv alac: encodes wav to matroska and rejects malformed input" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
    samples.push(((i * 53 + 7) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 2)
  let mkv = wav_to_mkv_alac(wav)
  assert_eq(mkv[:4], b"\x1a\x45\xdf\xa3"[:])
  let mut found = false
  for i in 0..<(mkv.length() - 6) {
    if mkv[i:i + 6] == b"A_ALAC"[:] {
      found = true
    }
  }
  assert_true(found)
  try wav_to_mkv_alac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed ALAC WAV rejection")
  }
}


///|
fn adv_u16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
fn adv_u32(out : Array[Byte], v : Int32) -> Unit {
  adv_u16(out, v & 0xffff)
  adv_u16(out, (v >> 16) & 0xffff)
}

///|
fn adv_pattern(n : Int) -> Array[Byte] {
  Array::makei(n, i => ((i * 37 + 11) & 0xff).to_byte())
}

///|
fn adv_wav(
  tag : Int32,
  channels : Int32,
  rate : Int32,
  bits : Int32,
  block_align : Int32,
  data : Array[Byte],
) -> Bytes {
  let out : Array[Byte] = []
  for b in b"RIFF" {
    out.push(b)
  }
  adv_u32(out, 36 + data.length())
  for b in b"WAVE" {
    out.push(b)
  }
  for b in b"fmt " {
    out.push(b)
  }
  adv_u32(out, 16)
  adv_u16(out, tag)
  adv_u16(out, channels)
  adv_u32(out, rate)
  adv_u32(out, rate * block_align / 32)
  adv_u16(out, block_align)
  adv_u16(out, bits)
  for b in b"data" {
    out.push(b)
  }
  adv_u32(out, data.length())
  out.append(data)
  Bytes::from_array(out)
}

///|
test "encoders: ADPCM WAV decodes OKI, CT, DK3 and DK4 like FFmpeg" {
  let checks : Array[(Bytes, Int, String)] = []
  checks.push((
    adv_wav(0x0010, 1, 8000, 4, 32, adv_pattern(128)),
    512,
    "26309501b1bedb80fb5bf21755773948",
  ))
  checks.push((
    adv_wav(0x0017, 2, 8000, 4, 32, adv_pattern(128)),
    512,
    "20913e477f612095000b07cbe5d23e6b",
  ))
  checks.push((
    adv_wav(0x0200, 1, 8000, 4, 32, adv_pattern(128)),
    512,
    "883be0abd02a662a684ed8ceab1a570f",
  ))
  checks.push((
    adv_wav(0x0200, 2, 8000, 4, 32, adv_pattern(128)),
    512,
    "ce8c438c737cefa7c06f892140303ff5",
  ))
  let dk4m : Array[Byte] = []
  for _blk in 0..<2 {
    dk4m.push(b'\x01')
    dk4m.push(b'\x00')
    dk4m.push(b'\x0a')
    dk4m.push(b'\x00')
    dk4m.append(adv_pattern(60))
  }
  checks.push((
    adv_wav(0x0061, 1, 8000, 4, 64, dk4m),
    484,
    "a503e1da039c584637a3f20543764e8a",
  ))
  let dk4s : Array[Byte] = []
  for _blk in 0..<2 {
    for ch in 0..<2 {
      dk4s.push(((ch + 1) & 0xff).to_byte())
      dk4s.push(b'\x00')
      dk4s.push(b'\x08')
      dk4s.push(b'\x00')
    }
    dk4s.append(adv_pattern(120))
  }
  checks.push((
    adv_wav(0x0061, 2, 8000, 4, 128, dk4s),
    968,
    "184775a43b96a8fffd1d01a0aa813267",
  ))
  let dk3 : Array[Byte] = []
  for _blk in 0..<2 {
    for _i in 0..<10 {
      dk3.push(b'\x00')
    }
    dk3.push(b'\x01')
    dk3.push(b'\x00')
    dk3.push(b'\x02')
    dk3.push(b'\x00')
    dk3.push(b'\x05')
    dk3.push(b'\x06')
    dk3.append(adv_pattern(48))
  }
  checks.push((
    adv_wav(0x0062, 2, 8000, 4, 64, dk3),
    512,
    "725edcc88b6658dc45721be56e735fc5",
  ))
  for check in checks {
    let (input, pcm_bytes, md5) = check
    let decoded = adpcm_wav_to_wav(input)
    let payload = decoded[44:].to_owned()
    assert_eq(payload.length(), pcm_bytes)
    assert_eq(md5_hex(payload), md5)
  }
  // DK3 requires stereo and unknown tags are rejected.
  try adpcm_wav_to_wav(adv_wav(0x0062, 1, 8000, 4, 64, dk3)) catch {
    _ => ()
  } noraise {
    _ => fail("expected mono DK3 to be rejected")
  }
  try adpcm_wav_to_wav(adv_wav(0x9999, 1, 8000, 4, 32, adv_pattern(32))) catch {
    _ => ()
  } noraise {
    _ => fail("expected unknown ADPCM WAV tag to be rejected")
  }
}///|
test "swf muxer: ADPCM stream round trip and container checks" {
  let samples : Array[Int32] = []
  for i in 0..<5000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let swf = wav_to_swf_adpcm(wav, false)
  assert_true(swf.has_prefix(b"FWS"))
  assert_eq(swf[3], (4).to_byte())
  let demux = @format_decode.av_swf_open(swf).unwrap()
  assert_eq(demux.codec, "adpcm_swf")
  assert_eq(demux.sample_rate, 44100)
  assert_eq(demux.channels, 1)
  assert_eq(demux.samples_per_frame, 4096)
  assert_eq(demux.packets.length(), 2)
  let back = swf_audio_to_wav(swf)
  assert_true(back.has_prefix(b"RIFF"))
  assert_eq(back[22], (1).to_byte())
  assert_eq(back[24], (0x44).to_byte())
  assert_eq(back[25], (0xac).to_byte())
  // Two 4096-sample blocks; the first block is lossy 4-bit ADPCM.
  assert_eq(back.length(), 44 + 2 * 4096 * 2)
  // Compare with the codec primitives directly.
  let pcm = samples.map(v => @shared.adpcm_clip_int16(v))
  let packets = @audio_encode.encode_swf_adpcm(pcm[:], 1).unwrap()
  let expected : Array[Int32] = []
  for p in packets {
    expected.append(@audio_decode.decode_swf_adpcm(p, 1).unwrap())
  }
  let wav_expected = acw_wav_from_samples(expected, 16, 44100, 1)
  assert_eq(
    swf_audio_to_wav(swf)[44:].to_owned(),
    wav_expected[44:].to_owned(),
  )
  // AVM2 writes Flash 9 with a stereo stream header.
  let stereo_samples : Array[Int32] = []
  for i in 0..<12000 {
    stereo_samples.push(((i * 53 + 7) % 12000) - 6000)
  }
  let stereo = acw_wav_from_samples(stereo_samples, 16, 22050, 2)
  let swf9 = wav_to_swf_adpcm(stereo, true)
  assert_eq(swf9[3], (9).to_byte())
  let demux2 = @format_decode.av_swf_open(swf9).unwrap()
  assert_eq(demux2.channels, 2)
  assert_eq(demux2.sample_rate, 22050)
  assert_eq(demux2.packets.length(), 2)
  let wav16 = acw_wav_from_samples(samples, 16, 16000, 1)
  try wav_to_swf_adpcm(wav16, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected 16 kHz SWF ADPCM rejection")
  }
  let wav3 = acw_wav_from_samples(
    Array::makei(300, _ => 100),
    16,
    44100,
    3,
  )
  try wav_to_swf_adpcm(wav3, false) catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel SWF ADPCM rejection")
  }
}

///|
test "encoders: ADPCM WAV OKI, CT, DK4 and DK3 round trips" {
  let pcm = aenc_test_pcm(400, 2)
  let wav = encode_wav(2, 8000, 16, pcm)
  for entry in [
    ("adpcm_ima_oki", 0x0010),
    ("adpcm_ct", 0x0200),
    ("adpcm_ima_dk4", 0x0061),
    ("adpcm_ima_dk3", 0x0062),
  ] {
    let (codec, tag) = entry
    for block in [256, 1024] {
      let coded = wav_to_adpcm_wav(wav, codec, block)
      assert_true(coded.has_prefix(b"RIFF"))
      assert_eq(coded[8:12], b"WAVE")
      assert_eq(coded[20].to_int() | (coded[21].to_int() << 8), tag)
      let decoded = adpcm_wav_to_wav(coded)
      assert_eq(decoded.length(), 44 + 400 * 2 * 2)
      let mut energy = 0
      for b in aenc_test_data(decoded) {
        if b != 0 {
          energy += 1
        }
      }
      assert_true(energy > 0)
    }
  }
  let mono = encode_wav(1, 8000, 16, aenc_test_pcm(200, 1))
  try wav_to_adpcm_wav(mono, "adpcm_ima_dk3", 1024) catch {
    _ => ()
  } noraise {
    _ => fail("expected mono DK3 encoding to be rejected")
  }
}

///|
test "mp3 vbr: varying level encodes valid frames, Xing header and tags" {
  let samples : Array[Int32] = []
  for i in 0..<6000 {
    let base = ((i * 97 + 3) % 2000) - 1000
    let amp = if (i / 1000) % 2 == 0 { 1 } else { 15 }
    samples.push(base * amp)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let best = wav_to_mp3_vbr(wav, 0)
  let mid = wav_to_mp3_vbr(wav, 5)
  let low = wav_to_mp3_vbr(wav, 9)
  assert_true(best.length() > low.length())
  assert_true(mid.length() > 0)
  let decoded = mpeg_audio_to_wav(mid)
  assert_true(decoded.length() > 44)
  let tagged = wav_to_mp3_vbr_tagged(
    wav, 5, true, "Title", "Artist", "Album",
  )
  assert_true(tagged.has_prefix(b"ID3"))
  let mut found_xing = false
  for i in 0..<(tagged.length() - 4) {
    if tagged[i:i + 4] == b"Xing"[:] {
      found_xing = true
    }
  }
  assert_true(found_xing)
  assert_eq(mpeg_audio_to_wav(tagged), decoded)
  let tags = @format_shared.id3v2_read_tags(tagged).unwrap()
  assert_eq(tags.length(), 3)
  assert_eq(tags[0], ("title", "Title"))
  assert_eq(tags[1], ("artist", "Artist"))
  assert_eq(tags[2], ("album", "Album"))
  try wav_to_mp3_vbr(wav, 10) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 VBR quality out of range rejection")
  }
}

///|
test "RealMedia RA144 muxer and demuxer round trip" {
  let samples : Array[Int32] = []
  for i in 0..<1600 {
    samples.push(((i * 257) % 12000) - 6000)
  }
  let wav = acw_wav_from_samples(samples, 16, 8000, 1)
  let rm = wav_to_rm(wav)
  assert_true(rm.has_prefix(b".RMF"))
  let back = realmedia_ra144_to_wav(rm)
  assert_eq(back[22].to_int(), 1)
  assert_eq(back[24].to_int(), 8000 & 255)
  assert_eq(back[34].to_int(), 16)
  let pcm = back[44:].to_owned()
  assert_eq(pcm.length(), 3200)
  let mut energy = 0.0
  for i in 0..<(pcm.length() / 2) {
    let v = pcm[i * 2].to_int() | (pcm[i * 2 + 1].to_int() << 8)
    let s = (v << 16 >> 16).to_double()
    energy = energy + s * s
  }
  assert_true(energy > 1000000.0)
  // FFmpeg N-78313 real_144 output (11 packets) decodes to the reference PCM.
  let ref_b64 = "LlJNRgAAABIAAAAAAAAAAAAFUFJPUAAAADIAAAAAH0AAAB9AAAAEAAAAABQAAAALAAAAAAAAAAAAAAAAAAAA8QABAANDT05UAAAAEgAAAAAAAAAAAABNRFBSAAAAmwAAAAAAAB9AAAAfQAAABAAAAAAUAAAAAAAAAAAAAAAAEFRoZSBBdWRpbyBTdHJlYW0UYXVkaW8veC1wbi1yZWFsYXVkaW8AAABJLnJh/QAEAAAucmE0AbU1MAAEAAAAOQADAAAAAAAFFUAAAOpgAADqYAABAAAAAAAAH0AAAAAQAAEESW50MARscGNKAAAAAAAAAERBVEEAAAGEAAAAAAALAAAAAAAAACAAAAAAAAAAAieUOFXGYAAAAAAAAAAAEAAAgO/+AAAAIAAAAAAAAAACk+Coutqp+kRyJUutlKWx5sl2ddYAAAAgAAAAAAAAAAKT4Ki62qR7yYHb2mtMjvEjdnehbgAAACAAAAAAAAAAAkPgl7baqTv7n0ffFMWPM9x0Z0dOAAAAIAAAAAAAAAACk+C6umap7VeCd+uV6R70g0j2lugAAAAgAAAAAAAAAAKT4Lq6Zq27Zke13xWv7v+F2vef1gAAACAAAAAAAAAAApPgqLrarbtMPNvaoKNe9Xakd+DKAAAAIAAAAAAAAAACk+Coutqo+9o++97AHs75KX935KwAAAAgAAAAAAAAAAJD4Je22rI7+pv92thtn4Xa9GeiygAAACAAAAAAAAAAApPgurpmpZ3PyyXvNiEu+IfJd6iIAAAAIAAAAAAAAAACK/AoVdaI/JIwI5emmR9EihneKWYAAAAAAAAAAA=="
  let ref_rm = @base64.decode(ref_b64) catch {
    _ => fail("invalid RealMedia RA144 fixture")
  }
  let ref_wav = realmedia_ra144_to_wav(ref_rm)
  assert_eq(ref_wav[22].to_int(), 1)
  assert_eq(ref_wav[34].to_int(), 16)
  let ref_pcm = ref_wav[44:].to_owned()
  assert_eq(ref_pcm.length(), 3520)
  assert_eq(md5_hex(ref_pcm), "d0a3a6603bc35a4009778d32db4fb10c")
  // Only 8 kHz mono WAV can be encoded; bad containers are rejected.
  let stereo : Array[Int32] = [1, -1, 2, -2]
  let bad_stereo = acw_wav_from_samples(stereo, 16, 8000, 2)
  let mut rejected = false
  let _ = wav_to_rm(bad_stereo) catch {
    _ => {
      rejected = true
      b""
    }
  }
  assert_true(rejected)
  let bad_rate = acw_wav_from_samples(samples, 16, 44100, 1)
  rejected = false
  let _ = wav_to_rm(bad_rate) catch {
    _ => {
      rejected = true
      b""
    }
  }
  assert_true(rejected)
  let empty_wav = acw_wav_from_samples(Array::make(0, 0), 16, 8000, 1)
  rejected = false
  let _ = wav_to_rm(empty_wav) catch {
    _ => {
      rejected = true
      b""
    }
  }
  assert_true(rejected)
  for bad in [b"", b"junk", rm[:200].to_owned(), ref_rm[:120].to_owned()] {
    let mut failed = false
    let _ = realmedia_ra144_to_wav(bad) catch {
      _ => {
        failed = true
        b""
      }
    }
    assert_true(failed)
  }
}
