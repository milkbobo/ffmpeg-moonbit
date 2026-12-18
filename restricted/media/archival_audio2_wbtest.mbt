///|
/// Tests for the archival/speech decoders wired from restricted/media/archival_audio2.mbt.

///|
fn aenc_dsf(channels : Int32, dsd : Bytes) -> Bytes {
  let stride = 4
  let bytes = dsd.length() / channels
  let blocks = (bytes + stride - 1) / stride
  let data_size = blocks * stride * channels
  let file_size = 28 + 52 + 12 + data_size
  let out : Array[Byte] = []
  fn le32(v : Int32) -> Unit {
    out.push((v & 0xff).to_byte())
    out.push(((v >> 8) & 0xff).to_byte())
    out.push(((v >> 16) & 0xff).to_byte())
    out.push(((v >> 24) & 0xff).to_byte())
  }
  fn le64(v : Int64) -> Unit {
    for i in 0..<8 {
      out.push(((v >> (8 * i)).to_int() & 0xff).to_byte())
    }
  }
  fn tag(s : String) -> Unit {
    for c in s {
      out.push(c.to_int().to_byte())
    }
  }
  tag("DSD ")
  le64(28L)
  le64(file_size.to_int64())
  for i in 0..<8 {
    out.push(b'\x00')
  }
  tag("fmt ")
  le64(52L)
  le32(1)
  le32(0)
  le32(channels)
  le32(channels)
  le32(2822400)
  le32(8)
  le64(bytes.to_int64() * 8L)
  le32(stride)
  for i in 0..<4 {
    out.push(b'\x00')
  }
  tag("data")
  le64((12 + data_size).to_int64())
  let per = data_size / channels
  for i in 0..<data_size {
    let ch = i / per
    let off = i % per
    out.push(if off < bytes { dsd[ch * bytes + off] } else { b'\x80' })
  }
  Bytes::from_array(out)
}

///|
fn aenc_wav_data(wav : Bytes) -> (Int32, Int32, Int32, Int32, Bytes) {
  // (channels, rate, bits, float_format, payload)
  let ch = wav[22].to_int() | (wav[23].to_int() << 8)
  let rate = wav[24].to_int() | (wav[25].to_int() << 8) |
    (wav[26].to_int() << 16) | (wav[27].to_int() << 24)
  let bits = wav[34].to_int() | (wav[35].to_int() << 8)
  let fmt = wav[20].to_int() | (wav[21].to_int() << 8)
  let mut pos = 12
  let mut payload = b""
  while pos + 8 <= wav.length() {
    let id = wav[pos:pos + 4]
    let size = wav[pos + 4].to_int() | (wav[pos + 5].to_int() << 8) |
      (wav[pos + 6].to_int() << 16) | (wav[pos + 7].to_int() << 24)
    if id == b"data"[:] {
      payload = wav[pos + 8:pos + 8 + size].to_owned()
    }
    pos += 8 + size + (size & 1)
  }
  (ch, rate, bits, fmt, payload)
}

///|
test "archival2: MLP, TrueHD and G.723.1 reject malformed streams" {
  try mlp_to_wav(b"not an mlp access unit stream") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed MLP input to be rejected")
  }
  try truehd_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed TrueHD input to be rejected")
  }
  try g7231_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty G.723.1 input to be rejected")
  }
  try dsf_to_wav(b"DSD ") catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated DSF input to be rejected")
  }
}

///|
test "archival2: G.723.1 SID frames decode to 240-sample blocks" {
  // Two 4-byte type-2 (SID) frames: first byte low bits select the mode.
  let raw = Bytes::from_array([
    b'\x02', b'\x00', b'\x00', b'\x00',
    b'\x02', b'\x00', b'\x00', b'\x00',
  ])
  let wav = g7231_to_wav(raw)
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(rate, 8000)
  assert_eq(bits, 16)
  assert_eq(fmt, 1)
  // SID comfort noise fills 240 samples per frame.
  assert_eq(payload.length(), 2 * 240 * 2)
}

///|
test "archival2: DSF decodes to float WAV at sample_rate" {
  let dsd = Bytes::from_array([
    b'\x01', b'\x03', b'\x80', b'\xff',
    b'\x7f', b'\x55', b'\xaa', b'\x2a',
  ])
  let mono = aenc_dsf(1, dsd)
  let wav = dsf_to_wav(mono)
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(rate, 352800)
  assert_eq(bits, 32)
  assert_eq(fmt, 3)
  assert_eq(payload.length(), 8 * 4)
  // DSD 0x80 sits at the midpoint of the float range.
  let mid = payload[8].to_int() | (payload[9].to_int() << 8) |
    (payload[10].to_int() << 16) | (payload[11].to_int() << 24)
  let v = Float::reinterpret_from_int(mid)
  assert_true(v > -0.6 && v < 0.6)
  // Stereo: interleaved float pairs from two channel planes.
  let stereo_dsd = Bytes::from_array([
    b'\x01', b'\x03', b'\x80', b'\xff',
    b'\x7f', b'\x55', b'\xaa', b'\x2a',
    b'\x10', b'\x30', b'\x80', b'\x0f',
    b'\xf7', b'\x5a', b'\xa5', b'\xa2',
  ])
  let stereo = aenc_dsf(2, stereo_dsd)
  let (sch, _, _, sfmt, spayload) = aenc_wav_data(dsf_to_wav(stereo))
  assert_eq(sch, 2)
  assert_eq(sfmt, 3)
  assert_eq(spayload.length(), 8 * 2 * 4)
}
