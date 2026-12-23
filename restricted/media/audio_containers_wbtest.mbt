///|
/// White-box tests for the Wave64 / AIFF / AU container conversions.
/// All fixtures are synthetic; expected values are derived with the same
/// primitives the production decoders use.

///|
fn test_be16(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn test_be32(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 24) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn test_tag(out : Array[Byte], tag : String) -> Unit {
  for c in tag {
    out.push(c.to_int().to_byte())
  }
}

///|
/// Build a minimal AIFF (mono) or AIFC file with the given SSND payload.
fn test_aiff(
  aifc_tag : String,
  channels : Int32,
  frames : Int32,
  bits : Int32,
  rate : Int32,
  payload : Bytes,
) -> Bytes {
  let comm : Array[Byte] = []
  test_be16(comm, channels)
  test_be32(comm, frames)
  test_be16(comm, bits)
  comm.append(@format_encode.aiff_mux_ext80(rate))
  if aifc_tag != "" {
    test_tag(comm, aifc_tag)
    test_be16(comm, 0)
  }
  let ssnd : Array[Byte] = []
  test_be32(ssnd, 0)
  test_be32(ssnd, 0)
  for b in payload {
    ssnd.push(b)
  }
  let body : Array[Byte] = []
  if aifc_tag == "" {
    test_tag(body, "AIFF")
  } else {
    test_tag(body, "AIFC")
    test_tag(body, "FVER")
    test_be32(body, 4)
    test_be32(body, -0x5D7FAAA0) // 0xA2805140
  }
  test_tag(body, "COMM")
  test_be32(body, comm.length())
  body.append(comm)
  test_tag(body, "SSND")
  test_be32(body, ssnd.length())
  body.append(ssnd)
  let out : Array[Byte] = []
  test_tag(out, "FORM")
  test_be32(out, body.length())
  out.append(body)
  Bytes::from_array(out)
}

///|
/// Build a minimal Sun AU file with the given encoding tag and payload.
fn test_au(tag : Int32, rate : Int32, channels : Int32, payload : Bytes) -> Bytes {
  let out : Array[Byte] = [b'.', b's', b'n', b'd']
  test_be32(out, 24)
  test_be32(out, payload.length())
  test_be32(out, tag)
  test_be32(out, rate)
  test_be32(out, channels)
  for b in payload {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn test_le16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn test_le32(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
/// Build an integer PCM WAV from raw little-endian payload bytes.
fn test_wav(
  channels : Int32,
  rate : Int32,
  bits : Int32,
  payload : Bytes,
) -> Bytes raise {
  require(
    @wav_encoder.pcm_wav_write({
      channels,
      sample_rate: rate,
      bits_per_sample: bits,
      samples: payload[:],
    }),
  )
}

///|
/// Deterministic sample payload generator (little-endian packing for the
/// requested width, 8-bit unsigned).
fn test_payload(bits : Int32, count : Int32) -> Bytes {
  let out : Array[Byte] = []
  let width = bits / 8
  for i in 0..<count {
    let s = ((i * 4409 - 32667) % 32767) - 16384
    let v = if bits == 8 {
      (s + 128) & 0xFF
    } else {
      s & (((1 << (bits - 1)) - 1) | ((s >> 31) << (bits - 1)))
    }
    for k in 0..<width {
      out.push(((v >> (8 * k)) & 0xFF).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
test "wav/w64 integer roundtrip for 8/16/24/32 bit" {
  for bits in [8, 16, 24, 32] {
    let wav = test_wav(2, 32000, bits, test_payload(bits, 200))
    let w64 = wav_to_w64(wav)
    let back = w64_to_wav(w64)
    let wave = require(@wav.pcm_wav_read(back))
    inspect(wave.channels, content="2")
    inspect(wave.sample_rate, content="32000")
    inspect(wave.bits_per_sample, content="\{bits}")
    // Sample-level identity: the data payload must be byte identical.
    inspect(
      back.length() > 44 && back[44:] == wav[44:],
      content="true",
    )
  }
}

///|
test "wav/aiff roundtrip for 8/16/24/32 bit" {
  for bits in [8, 16, 24, 32] {
    let wav = test_wav(1, 44100, bits, test_payload(bits, 100))
    let aiff = wav_to_aiff(wav)
    let back = aiff_to_wav(aiff)
    let wave = require(@wav.pcm_wav_read(back))
    inspect(wave.channels, content="1")
    inspect(wave.sample_rate, content="44100")
    inspect(wave.bits_per_sample, content="\{bits}")
    inspect(back[44:] == wav[44:], content="true")
  }
}

///|
test "wav/au roundtrip for 8/16/24/32 bit" {
  for bits in [8, 16, 24, 32] {
    let wav = test_wav(2, 8000, bits, test_payload(bits, 60))
    let au = wav_to_au(wav)
    let back = au_to_wav(au)
    let wave = require(@wav.pcm_wav_read(back))
    inspect(wave.channels, content="2")
    inspect(wave.sample_rate, content="8000")
    inspect(wave.bits_per_sample, content="\{bits}")
    inspect(back[44:] == wav[44:], content="true")
  }
}

///|
test "aiff big-endian and sowt decode" {
  // pcm_s16be: bytes 0x12 0x34, 0xFE 0xDC decode to s16le 0x34 0x12, 0xDC 0xFE.
  let be = test_aiff("", 1, 2, 16, 8000, b"\x12\x34\xfe\xdc")
  let wav = aiff_to_wav(be)
  debug_inspect(wav[44:].to_array(), content="[0x34, 0x12, 0xdc, 0xfe]")
  // AIFC sowt (pcm_s16le): payload passes through in little-endian order.
  let le = test_aiff("sowt", 1, 2, 16, 8000, b"\x12\x34\xfe\xdc")
  let wav2 = aiff_to_wav(le)
  debug_inspect(wav2[44:].to_array(), content="[0x12, 0x34, 0xfe, 0xdc]")
  // pcm_s8 maps to unsigned 8-bit WAV (+128 offset).
  let s8 = test_aiff("", 1, 2, 8, 8000, b"\x00\x7f")
  let wav3 = aiff_to_wav(s8)
  debug_inspect(wav3[44:].to_array(), content="[0x80, 0xff]")
}

///|
test "aiff unsupported codec fails" {
  // Unknown AIFC compression tags are rejected.
  let bad = test_aiff("zzzz", 1, 1, 16, 8000, b"\x00\x00")
  try aiff_to_wav(bad) catch {
    err => inspect(err is _, content="true")
  } noraise {
    _ => fail("expected unknown AIFC compression to be rejected")
  }
}

///|
test "au g711 and big-endian decode" {
  let samples : Array[Int32] = [0, 1024, -1024, 32767, -32768]
  let mulaw = @audio_encode.pcm_mulaw_encode(samples[:])
  let au = test_au(1, 8000, 1, Bytes::from_array(mulaw.to_array()))
  let wav = au_to_wav(au)
  // The output equals the reference G.711 mu-law decode.
  let expected = @audio_decode.pcm_mulaw_decode(
    Bytes::from_array(mulaw.to_array()),
  )
  let out : Array[Byte] = []
  for s in expected {
    test_le16(out, s)
  }
  inspect(wav[44:44 + out.length()].to_array() == out, content="true")
  // tag 3 pcm_s16be decode.
  let be = test_au(3, 8000, 1, b"\x12\x34\xfe\xdc")
  let wav2 = au_to_wav(be)
  debug_inspect(wav2[44:].to_array(), content="[0x34, 0x12, 0xdc, 0xfe]")
}

///|
test "w64 float32 to float wav" {
  // Build a minimal Wave64 with format tag 3 (IEEE float, 32-bit), two
  // samples: 1.0f and -2.0f.
  let fmt : Array[Byte] = []
  test_le16(fmt, 3) // format tag: IEEE float
  test_le16(fmt, 1) // channels
  test_le32(fmt, 8000) // rate
  test_le32(fmt, 32000) // byte rate
  test_le16(fmt, 4) // block align
  test_le16(fmt, 32) // bits
  test_le16(fmt, 0) // cbSize
  let payload = b"\x00\x00\x80\x3f\x00\x00\x00\xc0"
  let align8 = n => {
    let v = n + 7
    v - v % 8
  }
  let fmt_size = align8(24 + fmt.length())
  let data_size = 24 + payload.length()
  let data_span = align8(data_size)
  let fact_size = 32
  let total = 40 + fmt_size + fact_size + data_span
  let out : Array[Byte] = []
  for b in @format_shared.w64_guid_riff {
    out.push(b)
  }
  let le64 = (v : Int64) => {
    for i in 0..<8 {
      out.push(((v >> (8 * i)) & 0xFFL).to_int().to_byte())
    }
  }
  le64(total.to_int64())
  for b in @format_shared.w64_guid_wave {
    out.push(b)
  }
  for b in @format_shared.w64_guid_fmt {
    out.push(b)
  }
  le64(fmt_size.to_int64())
  for b in fmt {
    out.push(b)
  }
  while out.length() % 8 != 0 {
    out.push(b'\x00')
  }
  for b in @format_shared.w64_guid_fact {
    out.push(b)
  }
  le64(32L)
  le64(2L)
  for b in @format_shared.w64_guid_data {
    out.push(b)
  }
  le64(data_span.to_int64())
  for b in payload {
    out.push(b)
  }
  while out.length() % 8 != 0 {
    out.push(b'\x00')
  }
  let w64 = Bytes::from_array(out)
  let wav = w64_to_wav(w64)
  // Float WAV: fmt tag 3, a fact chunk, then the identical f32 bit payload
  // at the end of the data chunk (the WAV muxer writes fact before data).
  debug_inspect(wav[20:22].to_array(), content="[0x03, 0x00]")
  inspect(wav.length() >= 8 && wav[wav.length() - 8:].to_array() == payload.to_array(), content="true")
}

///|
test "w64 unsupported float64 fails" {
  // Truncated but structurally plausible input is irrelevant here: use the
  // G.711 path with a codec the function rejects by construction.
  let fmt : Array[Byte] = []
  test_le16(fmt, 1)
  test_le16(fmt, 1)
  test_le32(fmt, 8000)
  test_le32(fmt, 8000)
  test_le16(fmt, 1)
  test_le16(fmt, 64)
  let payload = b"\x00"
  let align8 = n => {
    let v = n + 7
    v - v % 8
  }
  let fmt_size = align8(24 + fmt.length())
  let data_size = 24 + payload.length()
  let total = 40 + fmt_size + 32 + align8(data_size)
  let out : Array[Byte] = []
  for b in @format_shared.w64_guid_riff {
    out.push(b)
  }
  let le64 = (v : Int64) => {
    for i in 0..<8 {
      out.push(((v >> (8 * i)) & 0xFFL).to_int().to_byte())
    }
  }
  le64(total.to_int64())
  for b in @format_shared.w64_guid_wave {
    out.push(b)
  }
  for b in @format_shared.w64_guid_fmt {
    out.push(b)
  }
  le64(fmt_size.to_int64())
  for b in fmt {
    out.push(b)
  }
  while out.length() % 8 != 0 {
    out.push(b'\x00')
  }
  for b in @format_shared.w64_guid_fact {
    out.push(b)
  }
  le64(32L)
  le64(1L)
  for b in @format_shared.w64_guid_data {
    out.push(b)
  }
  le64(data_size.to_int64())
  for b in payload {
    out.push(b)
  }
  try w64_to_wav(Bytes::from_array(out)) catch {
    err => inspect(err is _, content="true")
  } noraise {
    _ => fail("expected pcm_s64le to be rejected")
  }
}

///|
test "wav_to_w64 rejects malformed input" {
  try wav_to_w64(b"not a wav file") catch {
    err => inspect(err is _, content="true")
  } noraise {
    _ => fail("expected malformed WAV input to be rejected")
  }
}

///|
test "ffmpeg-generated aiff decodes to the ffmpeg s16le reference" {
  let wav = aiff_to_wav(ext_aiff)
  let wave = require(@wav.pcm_wav_read(wav))
  // 400 frames of 8000 Hz mono s16, matching the COMM sample count and the
  // ffmpeg raw s16le dump of the same file.
  inspect(wave.sample_rate, content="8000")
  inspect(wave.channels, content="1")
  inspect(wave.bits_per_sample, content="16")
  inspect(wave.samples.length(), content="800")
  inspect(wave.samples.to_owned() == ext_aiff_pcm, content="true")
}

///|
test "ffmpeg-generated au decodes to the ffmpeg s16le reference" {
  let wav = au_to_wav(ext_au)
  let wave = require(@wav.pcm_wav_read(wav))
  inspect(wave.sample_rate, content="8000")
  inspect(wave.channels, content="1")
  inspect(wave.samples.length(), content="800")
  inspect(wave.samples.to_owned() == ext_au_pcm, content="true")
}

///|
test "ffmpeg-generated w64 decodes to the ffmpeg s16le reference" {
  let wav = w64_to_wav(ext_w64)
  let wave = require(@wav.pcm_wav_read(wav))
  inspect(wave.sample_rate, content="8000")
  inspect(wave.channels, content="1")
  inspect(wave.samples.length(), content="800")
  inspect(wave.samples.to_owned() == ext_w64_pcm, content="true")
}
///|
/// 50 ms / 400 samples / 8000 Hz mono fixtures generated with ffmpeg
/// (D:\MediaToolkit\ffmpeg.exe); the *.pcm references are the matching
/// `ffmpeg -i <fixture> -f s16le` raw output, so byte equality here also
/// validates the external decoders against ffmpeg.
let ext_aiff : Bytes = b"\x46\x4f\x52\x4d\x00\x00\x03\x4e\x41\x49\x46\x46\x43\x4f\x4d\x4d\x00\x00\x00\x12\x00\x01\x00\x00\x01\x90\x00\x10\x40\x0b\xfa\x00\x00\x00\x00\x00\x00\x00\x53\x53\x4e\x44\x00\x00\x03\x28\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x05\x6b\x0a\x32\x0d\xc5\x0f\xb6\x0f\xcd\x0e\x05\x0a\x94\x05\xe4\x00\x81\xfb\x0f\xf6\x33\xf2\x7f\xf0\x64\xf0\x21\xf1\xbf\xf5\x0c\xf9\xa6\xfe\xff\x04\x76\x09\x66\x0d\x3b\x0f\x7e\x0f\xed\x0e\x7a\x0b\x50\x06\xd0\x01\x82\xfc\x06\xf7\x03\xf3\x0f\xf0\xa4\xf0\x09\xf1\x51\xf4\x57\xf8\xbd\xfd\xfe\x03\x7d\x08\x92\x0c\xa4\x0f\x37\x0f\xfd\x0e\xe0\x0c\x00\x07\xb5\x02\x81\xfd\x01\xf7\xdc\xf3\xad\xf0\xf3\xf0\x01\xf0\xf3\xf3\xac\xf7\xdb\xfd\x00\x02\x80\x07\xb4\x0b\xff\x0e\xdf\x0f\xfd\x0f\x37\x0c\xa4\x08\x93\x03\x7d\xfd\xff\xf8\xbd\xf4\x57\xf1\x52\xf0\x09\xf0\xa3\xf3\x0f\xf7\x02\xfc\x05\x01\x81\x06\xcf\x0b\x4f\x0e\x79\x0f\xed\x0f\x7f\x0d\x3b\x09\x67\x04\x77\xfe\xff\xf9\xa6\xf5\x0d\xf1\xbf\xf0\x21\xf0\x63\xf2\x7e\xf6\x32\xfb\x0e\x00\x80\x05\xe3\x0a\x94\x0e\x04\x0f\xcd\x0f\xb7\x0d\xc5\x0a\x33\x05\x6c\x00\x01\xfa\x95\xf5\xce\xf2\x3b\xf0\x4a\xf0\x33\xf1\xfb\xf5\x6c\xfa\x1c\xff\x7f\x04\xf1\x09\xcd\x0d\x81\x0f\x9c\x0f\xdf\x0e\x41\x0a\xf4\x06\x5a\x01\x01\xfb\x8a\xf6\x9a\xf2\xc5\xf0\x82\xf0\x13\xf1\x86\xf4\xb0\xf9\x30\xfe\x7e\x03\xfa\x08\xfd\x0c\xf1\x0f\x5c\x0f\xf7\x0e\xaf\x0b\xa9\x07\x43\x02\x02\xfc\x83\xf7\x6e\xf3\x5c\xf0\xc9\xf0\x03\xf1\x20\xf4\x00\xf8\x4b\xfd\x7f\x02\xff\x08\x24\x0c\x53\x0f\x0d\x0f\xff\x0f\x0d\x0c\x54\x08\x25\x03\x00\xfd\x80\xf8\x4c\xf4\x01\xf1\x21\xf0\x03\xf0\xc9\xf3\x5c\xf7\x6d\xfc\x83\x02\x01\x07\x43\x0b\xa9\x0e\xae\x0f\xf7\x0f\x5d\x0c\xf1\x08\xfe\x03\xfb\xfe\x7f\xf9\x31\xf4\xb1\xf1\x87\xf0\x13\xf0\x81\xf2\xc5\xf6\x99\xfb\x89\x01\x01\x06\x5a\x0a\xf3\x0e\x41\x0f\xdf\x0f\x9d\x0d\x82\x09\xce\x04\xf2\xff\x80\xfa\x1d\xf5\x6c\xf1\xfc\xf0\x33\xf0\x49\xf2\x3b\xf5\xcd\xfa\x94\xff\xff\x05\x6b\x0a\x32\x0d\xc5\x0f\xb6\x0f\xcd\x0e\x05\x0a\x94\x05\xe4\x00\x81\xfb\x0f\xf6\x33\xf2\x7f\xf0\x64\xf0\x21\xf1\xbf\xf5\x0c\xf9\xa6\xfe\xff\x04\x76\x09\x66\x0d\x3b\x0f\x7e\x0f\xed\x0e\x7a\x0b\x50\x06\xd0\x01\x82\xfc\x06\xf7\x03\xf3\x0f\xf0\xa4\xf0\x09\xf1\x51\xf4\x57\xf8\xbd\xfd\xfe\x03\x7d\x08\x92\x0c\xa4\x0f\x37\x0f\xfd\x0e\xe0\x0c\x00\x07\xb5\x02\x81\xfd\x01\xf7\xdc\xf3\xad\xf0\xf3\xf0\x01\xf0\xf3\xf3\xac\xf7\xdb\xfd\x00\x02\x80\x07\xb4\x0b\xff\x0e\xdf\x0f\xfd\x0f\x37\x0c\xa4\x08\x93\x03\x7d\xfd\xff\xf8\xbd\xf4\x57\xf1\x52\xf0\x09\xf0\xa3\xf3\x0f\xf7\x02\xfc\x05\x01\x81\x06\xcf\x0b\x4f\x0e\x79\x0f\xed\x0f\x7f\x0d\x3b\x09\x67\x04\x77\xfe\xff\xf9\xa6\xf5\x0d\xf1\xbf\xf0\x21\xf0\x63\xf2\x7e\xf6\x32\xfb\x0e\x00\x80\x05\xe3\x0a\x94\x0e\x04\x0f\xcd\x0f\xb7\x0d\xc5\x0a\x33\x05\x6c\x00\x01\xfa\x95\xf5\xce\xf2\x3b\xf0\x4a\xf0\x33\xf1\xfb\xf5\x6c\xfa\x1c\xff\x7f\x04\xf1\x09\xcd\x0d\x81\x0f\x9c\x0f\xdf\x0e\x41\x0a\xf4\x06\x5a\x01\x01\xfb\x8a\xf6\x9a\xf2\xc5\xf0\x82\xf0\x13\xf1\x86\xf4\xb0\xf9\x30\xfe\x7e\x03\xfa\x08\xfd\x0c\xf1\x0f\x5c\x0f\xf7\x0e\xaf\x0b\xa9\x07\x43\x02\x02\xfc\x83\xf7\x6e\xf3\x5c\xf0\xc9\xf0\x03\xf1\x20\xf4\x00\xf8\x4b\xfd\x7f\x02\xff\x08\x24\x0c\x53\x0f\x0d\x0f\xff\x0f\x0d\x0c\x54\x08\x25\x03\x00\xfd\x80\xf8\x4c\xf4\x01\xf1\x21\xf0\x03\xf0\xc9\xf3\x5c\xf7\x6d\xfc\x83\x02\x01\x07\x43\x0b\xa9\x0e\xae\x0f\xf7\x0f\x5d\x0c\xf1\x08\xfe\x03\xfb\xfe\x7f\xf9\x31\xf4\xb1\xf1\x87\xf0\x13\xf0\x81\xf2\xc5\xf6\x99\xfb\x89\x01\x01\x06\x5a\x0a\xf3\x0e\x41\x0f\xdf\x0f\x9d\x0d\x82\x09\xce\x04\xf2\xff\x80\xfa\x1d\xf5\x6c\xf1\xfc\xf0\x33\xf0\x49\xf2\x3b\xf5\xcd\xfa\x94"

///|
let ext_au : Bytes = b"\x2e\x73\x6e\x64\x00\x00\x00\x20\x00\x00\x01\x90\x00\x00\x00\x01\x00\x00\x1f\x40\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\xff\xc8\xba\xb3\xaf\xaf\xb2\xb9\xc6\xef\x4a\x3b\x33\x2f\x2f\x32\x39\x44\x67\xcc\xbc\xb4\xb0\xaf\xb2\xb8\xc2\xdf\x4d\x3c\x35\x30\x2f\x31\x37\x40\x5b\xd0\xbd\xb5\xb0\xaf\xb1\xb6\xbf\xd7\x53\x3e\x36\x30\x2f\x30\x36\x3e\x53\xd7\xbf\xb6\xb1\xaf\xb0\xb5\xbd\xd0\x5b\x40\x37\x31\x2f\x30\x35\x3c\x4d\xdf\xc2\xb8\xb2\xaf\xb0\xb4\xbc\xcc\x67\x44\x39\x32\x2f\x2f\x33\x3b\x4a\xef\xc6\xb9\xb2\xaf\xaf\xb3\xba\xc8\xff\x48\x3a\x33\x2f\x2f\x32\x39\x46\x6f\xca\xbb\xb3\xaf\xaf\xb2\xb9\xc4\xe7\x4c\x3c\x34\x30\x2f\x31\x38\x42\x5f\xce\xbc\xb5\xb0\xaf\xb1\xb7\xc0\xdb\x50\x3d\x35\x30\x2f\x31\x36\x3f\x57\xd3\xbe\xb6\xb0\xaf\xb0\xb6\xbe\xd3\x57\x3f\x36\x31\x2f\x30\x35\x3d\x50\xdb\xc0\xb7\xb1\xaf\xb0\xb5\xbc\xce\x5f\x42\x38\x31\x2f\x30\x34\x3c\x4c\xe7\xc4\xb9\xb2\xaf\xaf\xb3\xbb\xca\x6f\x46\x39\x32\x2f\x2f\x33\x3a\x48\x7e\xc8\xba\xb3\xaf\xaf\xb2\xb9\xc6\xef\x4a\x3b\x33\x2f\x2f\x32\x39\x44\x67\xcc\xbc\xb4\xb0\xaf\xb2\xb8\xc2\xdf\x4d\x3c\x35\x30\x2f\x31\x37\x40\x5b\xd0\xbd\xb5\xb0\xaf\xb1\xb6\xbf\xd7\x53\x3e\x36\x30\x2f\x30\x36\x3e\x53\xd7\xbf\xb6\xb1\xaf\xb0\xb5\xbd\xd0\x5b\x40\x37\x31\x2f\x30\x35\x3c\x4d\xdf\xc2\xb8\xb2\xaf\xb0\xb4\xbc\xcc\x67\x44\x39\x32\x2f\x2f\x33\x3b\x4a\xef\xc6\xb9\xb2\xaf\xaf\xb3\xba\xc8\xff\x48\x3a\x33\x2f\x2f\x32\x39\x46\x6f\xca\xbb\xb3\xaf\xaf\xb2\xb9\xc4\xe7\x4c\x3c\x34\x30\x2f\x31\x38\x42\x5f\xce\xbc\xb5\xb0\xaf\xb1\xb7\xc0\xdb\x50\x3d\x35\x30\x2f\x31\x36\x3f\x57\xd3\xbe\xb6\xb0\xaf\xb0\xb6\xbe\xd3\x57\x3f\x36\x31\x2f\x30\x35\x3d\x50\xdb\xc0\xb7\xb1\xaf\xb0\xb5\xbc\xce\x5f\x42\x38\x31\x2f\x30\x34\x3c\x4c\xe7\xc4\xb9\xb2\xaf\xaf\xb3\xbb\xca\x6f\x46\x39\x32\x2f\x2f\x33\x3a\x48"

///|
let ext_w64 : Bytes = b"\x72\x69\x66\x66\x2e\x91\xcf\x11\xa5\xd6\x28\xdb\x04\xc1\x00\x00\x88\x03\x00\x00\x00\x00\x00\x00\x77\x61\x76\x65\xf3\xac\xd3\x11\x8c\xd1\x00\xc0\x4f\x8e\xdb\x8a\x66\x6d\x74\x20\xf3\xac\xd3\x11\x8c\xd1\x00\xc0\x4f\x8e\xdb\x8a\x28\x00\x00\x00\x00\x00\x00\x00\x01\x00\x01\x00\x40\x1f\x00\x00\x80\x3e\x00\x00\x02\x00\x10\x00\x64\x61\x74\x61\xf3\xac\xd3\x11\x8c\xd1\x00\xc0\x4f\x8e\xdb\x8a\x38\x03\x00\x00\x00\x00\x00\x00\x00\x00\x6b\x05\x32\x0a\xc5\x0d\xb6\x0f\xcd\x0f\x05\x0e\x94\x0a\xe4\x05\x81\x00\x0f\xfb\x33\xf6\x7f\xf2\x64\xf0\x21\xf0\xbf\xf1\x0c\xf5\xa6\xf9\xff\xfe\x76\x04\x66\x09\x3b\x0d\x7e\x0f\xed\x0f\x7a\x0e\x50\x0b\xd0\x06\x82\x01\x06\xfc\x03\xf7\x0f\xf3\xa4\xf0\x09\xf0\x51\xf1\x57\xf4\xbd\xf8\xfe\xfd\x7d\x03\x92\x08\xa4\x0c\x37\x0f\xfd\x0f\xe0\x0e\x00\x0c\xb5\x07\x81\x02\x01\xfd\xdc\xf7\xad\xf3\xf3\xf0\x01\xf0\xf3\xf0\xac\xf3\xdb\xf7\x00\xfd\x80\x02\xb4\x07\xff\x0b\xdf\x0e\xfd\x0f\x37\x0f\xa4\x0c\x93\x08\x7d\x03\xff\xfd\xbd\xf8\x57\xf4\x52\xf1\x09\xf0\xa3\xf0\x0f\xf3\x02\xf7\x05\xfc\x81\x01\xcf\x06\x4f\x0b\x79\x0e\xed\x0f\x7f\x0f\x3b\x0d\x67\x09\x77\x04\xff\xfe\xa6\xf9\x0d\xf5\xbf\xf1\x21\xf0\x63\xf0\x7e\xf2\x32\xf6\x0e\xfb\x80\x00\xe3\x05\x94\x0a\x04\x0e\xcd\x0f\xb7\x0f\xc5\x0d\x33\x0a\x6c\x05\x01\x00\x95\xfa\xce\xf5\x3b\xf2\x4a\xf0\x33\xf0\xfb\xf1\x6c\xf5\x1c\xfa\x7f\xff\xf1\x04\xcd\x09\x81\x0d\x9c\x0f\xdf\x0f\x41\x0e\xf4\x0a\x5a\x06\x01\x01\x8a\xfb\x9a\xf6\xc5\xf2\x82\xf0\x13\xf0\x86\xf1\xb0\xf4\x30\xf9\x7e\xfe\xfa\x03\xfd\x08\xf1\x0c\x5c\x0f\xf7\x0f\xaf\x0e\xa9\x0b\x43\x07\x02\x02\x83\xfc\x6e\xf7\x5c\xf3\xc9\xf0\x03\xf0\x20\xf1\x00\xf4\x4b\xf8\x7f\xfd\xff\x02\x24\x08\x53\x0c\x0d\x0f\xff\x0f\x0d\x0f\x54\x0c\x25\x08\x00\x03\x80\xfd\x4c\xf8\x01\xf4\x21\xf1\x03\xf0\xc9\xf0\x5c\xf3\x6d\xf7\x83\xfc\x01\x02\x43\x07\xa9\x0b\xae\x0e\xf7\x0f\x5d\x0f\xf1\x0c\xfe\x08\xfb\x03\x7f\xfe\x31\xf9\xb1\xf4\x87\xf1\x13\xf0\x81\xf0\xc5\xf2\x99\xf6\x89\xfb\x01\x01\x5a\x06\xf3\x0a\x41\x0e\xdf\x0f\x9d\x0f\x82\x0d\xce\x09\xf2\x04\x80\xff\x1d\xfa\x6c\xf5\xfc\xf1\x33\xf0\x49\xf0\x3b\xf2\xcd\xf5\x94\xfa\xff\xff\x6b\x05\x32\x0a\xc5\x0d\xb6\x0f\xcd\x0f\x05\x0e\x94\x0a\xe4\x05\x81\x00\x0f\xfb\x33\xf6\x7f\xf2\x64\xf0\x21\xf0\xbf\xf1\x0c\xf5\xa6\xf9\xff\xfe\x76\x04\x66\x09\x3b\x0d\x7e\x0f\xed\x0f\x7a\x0e\x50\x0b\xd0\x06\x82\x01\x06\xfc\x03\xf7\x0f\xf3\xa4\xf0\x09\xf0\x51\xf1\x57\xf4\xbd\xf8\xfe\xfd\x7d\x03\x92\x08\xa4\x0c\x37\x0f\xfd\x0f\xe0\x0e\x00\x0c\xb5\x07\x81\x02\x01\xfd\xdc\xf7\xad\xf3\xf3\xf0\x01\xf0\xf3\xf0\xac\xf3\xdb\xf7\x00\xfd\x80\x02\xb4\x07\xff\x0b\xdf\x0e\xfd\x0f\x37\x0f\xa4\x0c\x93\x08\x7d\x03\xff\xfd\xbd\xf8\x57\xf4\x52\xf1\x09\xf0\xa3\xf0\x0f\xf3\x02\xf7\x05\xfc\x81\x01\xcf\x06\x4f\x0b\x79\x0e\xed\x0f\x7f\x0f\x3b\x0d\x67\x09\x77\x04\xff\xfe\xa6\xf9\x0d\xf5\xbf\xf1\x21\xf0\x63\xf0\x7e\xf2\x32\xf6\x0e\xfb\x80\x00\xe3\x05\x94\x0a\x04\x0e\xcd\x0f\xb7\x0f\xc5\x0d\x33\x0a\x6c\x05\x01\x00\x95\xfa\xce\xf5\x3b\xf2\x4a\xf0\x33\xf0\xfb\xf1\x6c\xf5\x1c\xfa\x7f\xff\xf1\x04\xcd\x09\x81\x0d\x9c\x0f\xdf\x0f\x41\x0e\xf4\x0a\x5a\x06\x01\x01\x8a\xfb\x9a\xf6\xc5\xf2\x82\xf0\x13\xf0\x86\xf1\xb0\xf4\x30\xf9\x7e\xfe\xfa\x03\xfd\x08\xf1\x0c\x5c\x0f\xf7\x0f\xaf\x0e\xa9\x0b\x43\x07\x02\x02\x83\xfc\x6e\xf7\x5c\xf3\xc9\xf0\x03\xf0\x20\xf1\x00\xf4\x4b\xf8\x7f\xfd\xff\x02\x24\x08\x53\x0c\x0d\x0f\xff\x0f\x0d\x0f\x54\x0c\x25\x08\x00\x03\x80\xfd\x4c\xf8\x01\xf4\x21\xf1\x03\xf0\xc9\xf0\x5c\xf3\x6d\xf7\x83\xfc\x01\x02\x43\x07\xa9\x0b\xae\x0e\xf7\x0f\x5d\x0f\xf1\x0c\xfe\x08\xfb\x03\x7f\xfe\x31\xf9\xb1\xf4\x87\xf1\x13\xf0\x81\xf0\xc5\xf2\x99\xf6\x89\xfb\x01\x01\x5a\x06\xf3\x0a\x41\x0e\xdf\x0f\x9d\x0f\x82\x0d\xce\x09\xf2\x04\x80\xff\x1d\xfa\x6c\xf5\xfc\xf1\x33\xf0\x49\xf0\x3b\xf2\xcd\xf5\x94\xfa"

///|
let ext_aiff_pcm : Bytes = b"\x00\x00\x6b\x05\x32\x0a\xc5\x0d\xb6\x0f\xcd\x0f\x05\x0e\x94\x0a\xe4\x05\x81\x00\x0f\xfb\x33\xf6\x7f\xf2\x64\xf0\x21\xf0\xbf\xf1\x0c\xf5\xa6\xf9\xff\xfe\x76\x04\x66\x09\x3b\x0d\x7e\x0f\xed\x0f\x7a\x0e\x50\x0b\xd0\x06\x82\x01\x06\xfc\x03\xf7\x0f\xf3\xa4\xf0\x09\xf0\x51\xf1\x57\xf4\xbd\xf8\xfe\xfd\x7d\x03\x92\x08\xa4\x0c\x37\x0f\xfd\x0f\xe0\x0e\x00\x0c\xb5\x07\x81\x02\x01\xfd\xdc\xf7\xad\xf3\xf3\xf0\x01\xf0\xf3\xf0\xac\xf3\xdb\xf7\x00\xfd\x80\x02\xb4\x07\xff\x0b\xdf\x0e\xfd\x0f\x37\x0f\xa4\x0c\x93\x08\x7d\x03\xff\xfd\xbd\xf8\x57\xf4\x52\xf1\x09\xf0\xa3\xf0\x0f\xf3\x02\xf7\x05\xfc\x81\x01\xcf\x06\x4f\x0b\x79\x0e\xed\x0f\x7f\x0f\x3b\x0d\x67\x09\x77\x04\xff\xfe\xa6\xf9\x0d\xf5\xbf\xf1\x21\xf0\x63\xf0\x7e\xf2\x32\xf6\x0e\xfb\x80\x00\xe3\x05\x94\x0a\x04\x0e\xcd\x0f\xb7\x0f\xc5\x0d\x33\x0a\x6c\x05\x01\x00\x95\xfa\xce\xf5\x3b\xf2\x4a\xf0\x33\xf0\xfb\xf1\x6c\xf5\x1c\xfa\x7f\xff\xf1\x04\xcd\x09\x81\x0d\x9c\x0f\xdf\x0f\x41\x0e\xf4\x0a\x5a\x06\x01\x01\x8a\xfb\x9a\xf6\xc5\xf2\x82\xf0\x13\xf0\x86\xf1\xb0\xf4\x30\xf9\x7e\xfe\xfa\x03\xfd\x08\xf1\x0c\x5c\x0f\xf7\x0f\xaf\x0e\xa9\x0b\x43\x07\x02\x02\x83\xfc\x6e\xf7\x5c\xf3\xc9\xf0\x03\xf0\x20\xf1\x00\xf4\x4b\xf8\x7f\xfd\xff\x02\x24\x08\x53\x0c\x0d\x0f\xff\x0f\x0d\x0f\x54\x0c\x25\x08\x00\x03\x80\xfd\x4c\xf8\x01\xf4\x21\xf1\x03\xf0\xc9\xf0\x5c\xf3\x6d\xf7\x83\xfc\x01\x02\x43\x07\xa9\x0b\xae\x0e\xf7\x0f\x5d\x0f\xf1\x0c\xfe\x08\xfb\x03\x7f\xfe\x31\xf9\xb1\xf4\x87\xf1\x13\xf0\x81\xf0\xc5\xf2\x99\xf6\x89\xfb\x01\x01\x5a\x06\xf3\x0a\x41\x0e\xdf\x0f\x9d\x0f\x82\x0d\xce\x09\xf2\x04\x80\xff\x1d\xfa\x6c\xf5\xfc\xf1\x33\xf0\x49\xf0\x3b\xf2\xcd\xf5\x94\xfa\xff\xff\x6b\x05\x32\x0a\xc5\x0d\xb6\x0f\xcd\x0f\x05\x0e\x94\x0a\xe4\x05\x81\x00\x0f\xfb\x33\xf6\x7f\xf2\x64\xf0\x21\xf0\xbf\xf1\x0c\xf5\xa6\xf9\xff\xfe\x76\x04\x66\x09\x3b\x0d\x7e\x0f\xed\x0f\x7a\x0e\x50\x0b\xd0\x06\x82\x01\x06\xfc\x03\xf7\x0f\xf3\xa4\xf0\x09\xf0\x51\xf1\x57\xf4\xbd\xf8\xfe\xfd\x7d\x03\x92\x08\xa4\x0c\x37\x0f\xfd\x0f\xe0\x0e\x00\x0c\xb5\x07\x81\x02\x01\xfd\xdc\xf7\xad\xf3\xf3\xf0\x01\xf0\xf3\xf0\xac\xf3\xdb\xf7\x00\xfd\x80\x02\xb4\x07\xff\x0b\xdf\x0e\xfd\x0f\x37\x0f\xa4\x0c\x93\x08\x7d\x03\xff\xfd\xbd\xf8\x57\xf4\x52\xf1\x09\xf0\xa3\xf0\x0f\xf3\x02\xf7\x05\xfc\x81\x01\xcf\x06\x4f\x0b\x79\x0e\xed\x0f\x7f\x0f\x3b\x0d\x67\x09\x77\x04\xff\xfe\xa6\xf9\x0d\xf5\xbf\xf1\x21\xf0\x63\xf0\x7e\xf2\x32\xf6\x0e\xfb\x80\x00\xe3\x05\x94\x0a\x04\x0e\xcd\x0f\xb7\x0f\xc5\x0d\x33\x0a\x6c\x05\x01\x00\x95\xfa\xce\xf5\x3b\xf2\x4a\xf0\x33\xf0\xfb\xf1\x6c\xf5\x1c\xfa\x7f\xff\xf1\x04\xcd\x09\x81\x0d\x9c\x0f\xdf\x0f\x41\x0e\xf4\x0a\x5a\x06\x01\x01\x8a\xfb\x9a\xf6\xc5\xf2\x82\xf0\x13\xf0\x86\xf1\xb0\xf4\x30\xf9\x7e\xfe\xfa\x03\xfd\x08\xf1\x0c\x5c\x0f\xf7\x0f\xaf\x0e\xa9\x0b\x43\x07\x02\x02\x83\xfc\x6e\xf7\x5c\xf3\xc9\xf0\x03\xf0\x20\xf1\x00\xf4\x4b\xf8\x7f\xfd\xff\x02\x24\x08\x53\x0c\x0d\x0f\xff\x0f\x0d\x0f\x54\x0c\x25\x08\x00\x03\x80\xfd\x4c\xf8\x01\xf4\x21\xf1\x03\xf0\xc9\xf0\x5c\xf3\x6d\xf7\x83\xfc\x01\x02\x43\x07\xa9\x0b\xae\x0e\xf7\x0f\x5d\x0f\xf1\x0c\xfe\x08\xfb\x03\x7f\xfe\x31\xf9\xb1\xf4\x87\xf1\x13\xf0\x81\xf0\xc5\xf2\x99\xf6\x89\xfb\x01\x01\x5a\x06\xf3\x0a\x41\x0e\xdf\x0f\x9d\x0f\x82\x0d\xce\x09\xf2\x04\x80\xff\x1d\xfa\x6c\xf5\xfc\xf1\x33\xf0\x49\xf0\x3b\xf2\xcd\xf5\x94\xfa"

///|
let ext_au_pcm : Bytes = b"\x00\x00\x5c\x05\x3c\x0a\xbc\x0d\xfc\x0f\xfc\x0f\x3c\x0e\xbc\x0a\xdc\x05\x84\x00\x24\xfb\x44\xf6\x44\xf2\x04\xf0\x04\xf0\xc4\xf1\x44\xf5\xa4\xf9\xfc\xfe\x5c\x04\x3c\x09\x3c\x0d\x3c\x0f\xfc\x0f\x3c\x0e\x3c\x0b\xdc\x06\x8c\x01\xe4\xfb\xc4\xf6\x44\xf3\xc4\xf0\x04\xf0\x44\xf1\x44\xf4\xa4\xf8\xf4\xfd\x6c\x03\xbc\x08\xbc\x0c\x3c\x0f\xfc\x0f\xbc\x0e\x3c\x0c\xbc\x07\x8c\x02\xf4\xfc\xc4\xf7\xc4\xf3\xc4\xf0\x04\xf0\xc4\xf0\xc4\xf3\xc4\xf7\xf4\xfc\x8c\x02\xbc\x07\x3c\x0c\xbc\x0e\xfc\x0f\x3c\x0f\xbc\x0c\xbc\x08\x6c\x03\xf4\xfd\xa4\xf8\x44\xf4\x44\xf1\x04\xf0\xc4\xf0\x44\xf3\xc4\xf6\xe4\xfb\x8c\x01\xdc\x06\x3c\x0b\x3c\x0e\xfc\x0f\x3c\x0f\x3c\x0d\x3c\x09\x5c\x04\xfc\xfe\xa4\xf9\x44\xf5\xc4\xf1\x04\xf0\x04\xf0\x44\xf2\x44\xf6\x24\xfb\x84\x00\xdc\x05\xbc\x0a\x3c\x0e\xfc\x0f\xfc\x0f\xbc\x0d\x3c\x0a\x5c\x05\x00\x00\xa4\xfa\xc4\xf5\x44\xf2\x04\xf0\x04\xf0\xc4\xf1\x44\xf5\x24\xfa\x7c\xff\xdc\x04\xbc\x09\xbc\x0d\xfc\x0f\xfc\x0f\x3c\x0e\xbc\x0a\x5c\x06\x04\x01\xa4\xfb\xc4\xf6\xc4\xf2\xc4\xf0\x04\xf0\x44\xf1\xc4\xf4\x24\xf9\x74\xfe\xdc\x03\x3c\x09\xbc\x0c\x3c\x0f\xfc\x0f\xbc\x0e\xbc\x0b\x5c\x07\x0c\x02\x94\xfc\x44\xf7\x44\xf3\xc4\xf0\x04\xf0\x44\xf1\xc4\xf3\x44\xf8\x74\xfd\x0c\x03\x3c\x08\x3c\x0c\x3c\x0f\xfc\x0f\x3c\x0f\x3c\x0c\x3c\x08\x0c\x03\x74\xfd\x44\xf8\xc4\xf3\x44\xf1\x04\xf0\xc4\xf0\x44\xf3\x44\xf7\x94\xfc\x0c\x02\x5c\x07\xbc\x0b\xbc\x0e\xfc\x0f\x3c\x0f\xbc\x0c\x3c\x09\xdc\x03\x74\xfe\x24\xf9\xc4\xf4\x44\xf1\x04\xf0\xc4\xf0\xc4\xf2\xc4\xf6\xa4\xfb\x04\x01\x5c\x06\xbc\x0a\x3c\x0e\xfc\x0f\xfc\x0f\xbc\x0d\xbc\x09\xdc\x04\x7c\xff\x24\xfa\x44\xf5\xc4\xf1\x04\xf0\x04\xf0\x44\xf2\xc4\xf5\xa4\xfa\xf8\xff\x5c\x05\x3c\x0a\xbc\x0d\xfc\x0f\xfc\x0f\x3c\x0e\xbc\x0a\xdc\x05\x84\x00\x24\xfb\x44\xf6\x44\xf2\x04\xf0\x04\xf0\xc4\xf1\x44\xf5\xa4\xf9\xfc\xfe\x5c\x04\x3c\x09\x3c\x0d\x3c\x0f\xfc\x0f\x3c\x0e\x3c\x0b\xdc\x06\x8c\x01\xe4\xfb\xc4\xf6\x44\xf3\xc4\xf0\x04\xf0\x44\xf1\x44\xf4\xa4\xf8\xf4\xfd\x6c\x03\xbc\x08\xbc\x0c\x3c\x0f\xfc\x0f\xbc\x0e\x3c\x0c\xbc\x07\x8c\x02\xf4\xfc\xc4\xf7\xc4\xf3\xc4\xf0\x04\xf0\xc4\xf0\xc4\xf3\xc4\xf7\xf4\xfc\x8c\x02\xbc\x07\x3c\x0c\xbc\x0e\xfc\x0f\x3c\x0f\xbc\x0c\xbc\x08\x6c\x03\xf4\xfd\xa4\xf8\x44\xf4\x44\xf1\x04\xf0\xc4\xf0\x44\xf3\xc4\xf6\xe4\xfb\x8c\x01\xdc\x06\x3c\x0b\x3c\x0e\xfc\x0f\x3c\x0f\x3c\x0d\x3c\x09\x5c\x04\xfc\xfe\xa4\xf9\x44\xf5\xc4\xf1\x04\xf0\x04\xf0\x44\xf2\x44\xf6\x24\xfb\x84\x00\xdc\x05\xbc\x0a\x3c\x0e\xfc\x0f\xfc\x0f\xbc\x0d\x3c\x0a\x5c\x05\x00\x00\xa4\xfa\xc4\xf5\x44\xf2\x04\xf0\x04\xf0\xc4\xf1\x44\xf5\x24\xfa\x7c\xff\xdc\x04\xbc\x09\xbc\x0d\xfc\x0f\xfc\x0f\x3c\x0e\xbc\x0a\x5c\x06\x04\x01\xa4\xfb\xc4\xf6\xc4\xf2\xc4\xf0\x04\xf0\x44\xf1\xc4\xf4\x24\xf9\x74\xfe\xdc\x03\x3c\x09\xbc\x0c\x3c\x0f\xfc\x0f\xbc\x0e\xbc\x0b\x5c\x07\x0c\x02\x94\xfc\x44\xf7\x44\xf3\xc4\xf0\x04\xf0\x44\xf1\xc4\xf3\x44\xf8\x74\xfd\x0c\x03\x3c\x08\x3c\x0c\x3c\x0f\xfc\x0f\x3c\x0f\x3c\x0c\x3c\x08\x0c\x03\x74\xfd\x44\xf8\xc4\xf3\x44\xf1\x04\xf0\xc4\xf0\x44\xf3\x44\xf7\x94\xfc\x0c\x02\x5c\x07\xbc\x0b\xbc\x0e\xfc\x0f\x3c\x0f\xbc\x0c\x3c\x09\xdc\x03\x74\xfe\x24\xf9\xc4\xf4\x44\xf1\x04\xf0\xc4\xf0\xc4\xf2\xc4\xf6\xa4\xfb\x04\x01\x5c\x06\xbc\x0a\x3c\x0e\xfc\x0f\xfc\x0f\xbc\x0d\xbc\x09\xdc\x04\x7c\xff\x24\xfa\x44\xf5\xc4\xf1\x04\xf0\x04\xf0\x44\xf2\xc4\xf5\xa4\xfa"

///|
let ext_w64_pcm : Bytes = b"\x00\x00\x6b\x05\x32\x0a\xc5\x0d\xb6\x0f\xcd\x0f\x05\x0e\x94\x0a\xe4\x05\x81\x00\x0f\xfb\x33\xf6\x7f\xf2\x64\xf0\x21\xf0\xbf\xf1\x0c\xf5\xa6\xf9\xff\xfe\x76\x04\x66\x09\x3b\x0d\x7e\x0f\xed\x0f\x7a\x0e\x50\x0b\xd0\x06\x82\x01\x06\xfc\x03\xf7\x0f\xf3\xa4\xf0\x09\xf0\x51\xf1\x57\xf4\xbd\xf8\xfe\xfd\x7d\x03\x92\x08\xa4\x0c\x37\x0f\xfd\x0f\xe0\x0e\x00\x0c\xb5\x07\x81\x02\x01\xfd\xdc\xf7\xad\xf3\xf3\xf0\x01\xf0\xf3\xf0\xac\xf3\xdb\xf7\x00\xfd\x80\x02\xb4\x07\xff\x0b\xdf\x0e\xfd\x0f\x37\x0f\xa4\x0c\x93\x08\x7d\x03\xff\xfd\xbd\xf8\x57\xf4\x52\xf1\x09\xf0\xa3\xf0\x0f\xf3\x02\xf7\x05\xfc\x81\x01\xcf\x06\x4f\x0b\x79\x0e\xed\x0f\x7f\x0f\x3b\x0d\x67\x09\x77\x04\xff\xfe\xa6\xf9\x0d\xf5\xbf\xf1\x21\xf0\x63\xf0\x7e\xf2\x32\xf6\x0e\xfb\x80\x00\xe3\x05\x94\x0a\x04\x0e\xcd\x0f\xb7\x0f\xc5\x0d\x33\x0a\x6c\x05\x01\x00\x95\xfa\xce\xf5\x3b\xf2\x4a\xf0\x33\xf0\xfb\xf1\x6c\xf5\x1c\xfa\x7f\xff\xf1\x04\xcd\x09\x81\x0d\x9c\x0f\xdf\x0f\x41\x0e\xf4\x0a\x5a\x06\x01\x01\x8a\xfb\x9a\xf6\xc5\xf2\x82\xf0\x13\xf0\x86\xf1\xb0\xf4\x30\xf9\x7e\xfe\xfa\x03\xfd\x08\xf1\x0c\x5c\x0f\xf7\x0f\xaf\x0e\xa9\x0b\x43\x07\x02\x02\x83\xfc\x6e\xf7\x5c\xf3\xc9\xf0\x03\xf0\x20\xf1\x00\xf4\x4b\xf8\x7f\xfd\xff\x02\x24\x08\x53\x0c\x0d\x0f\xff\x0f\x0d\x0f\x54\x0c\x25\x08\x00\x03\x80\xfd\x4c\xf8\x01\xf4\x21\xf1\x03\xf0\xc9\xf0\x5c\xf3\x6d\xf7\x83\xfc\x01\x02\x43\x07\xa9\x0b\xae\x0e\xf7\x0f\x5d\x0f\xf1\x0c\xfe\x08\xfb\x03\x7f\xfe\x31\xf9\xb1\xf4\x87\xf1\x13\xf0\x81\xf0\xc5\xf2\x99\xf6\x89\xfb\x01\x01\x5a\x06\xf3\x0a\x41\x0e\xdf\x0f\x9d\x0f\x82\x0d\xce\x09\xf2\x04\x80\xff\x1d\xfa\x6c\xf5\xfc\xf1\x33\xf0\x49\xf0\x3b\xf2\xcd\xf5\x94\xfa\xff\xff\x6b\x05\x32\x0a\xc5\x0d\xb6\x0f\xcd\x0f\x05\x0e\x94\x0a\xe4\x05\x81\x00\x0f\xfb\x33\xf6\x7f\xf2\x64\xf0\x21\xf0\xbf\xf1\x0c\xf5\xa6\xf9\xff\xfe\x76\x04\x66\x09\x3b\x0d\x7e\x0f\xed\x0f\x7a\x0e\x50\x0b\xd0\x06\x82\x01\x06\xfc\x03\xf7\x0f\xf3\xa4\xf0\x09\xf0\x51\xf1\x57\xf4\xbd\xf8\xfe\xfd\x7d\x03\x92\x08\xa4\x0c\x37\x0f\xfd\x0f\xe0\x0e\x00\x0c\xb5\x07\x81\x02\x01\xfd\xdc\xf7\xad\xf3\xf3\xf0\x01\xf0\xf3\xf0\xac\xf3\xdb\xf7\x00\xfd\x80\x02\xb4\x07\xff\x0b\xdf\x0e\xfd\x0f\x37\x0f\xa4\x0c\x93\x08\x7d\x03\xff\xfd\xbd\xf8\x57\xf4\x52\xf1\x09\xf0\xa3\xf0\x0f\xf3\x02\xf7\x05\xfc\x81\x01\xcf\x06\x4f\x0b\x79\x0e\xed\x0f\x7f\x0f\x3b\x0d\x67\x09\x77\x04\xff\xfe\xa6\xf9\x0d\xf5\xbf\xf1\x21\xf0\x63\xf0\x7e\xf2\x32\xf6\x0e\xfb\x80\x00\xe3\x05\x94\x0a\x04\x0e\xcd\x0f\xb7\x0f\xc5\x0d\x33\x0a\x6c\x05\x01\x00\x95\xfa\xce\xf5\x3b\xf2\x4a\xf0\x33\xf0\xfb\xf1\x6c\xf5\x1c\xfa\x7f\xff\xf1\x04\xcd\x09\x81\x0d\x9c\x0f\xdf\x0f\x41\x0e\xf4\x0a\x5a\x06\x01\x01\x8a\xfb\x9a\xf6\xc5\xf2\x82\xf0\x13\xf0\x86\xf1\xb0\xf4\x30\xf9\x7e\xfe\xfa\x03\xfd\x08\xf1\x0c\x5c\x0f\xf7\x0f\xaf\x0e\xa9\x0b\x43\x07\x02\x02\x83\xfc\x6e\xf7\x5c\xf3\xc9\xf0\x03\xf0\x20\xf1\x00\xf4\x4b\xf8\x7f\xfd\xff\x02\x24\x08\x53\x0c\x0d\x0f\xff\x0f\x0d\x0f\x54\x0c\x25\x08\x00\x03\x80\xfd\x4c\xf8\x01\xf4\x21\xf1\x03\xf0\xc9\xf0\x5c\xf3\x6d\xf7\x83\xfc\x01\x02\x43\x07\xa9\x0b\xae\x0e\xf7\x0f\x5d\x0f\xf1\x0c\xfe\x08\xfb\x03\x7f\xfe\x31\xf9\xb1\xf4\x87\xf1\x13\xf0\x81\xf0\xc5\xf2\x99\xf6\x89\xfb\x01\x01\x5a\x06\xf3\x0a\x41\x0e\xdf\x0f\x9d\x0f\x82\x0d\xce\x09\xf2\x04\x80\xff\x1d\xfa\x6c\xf5\xfc\xf1\x33\xf0\x49\xf0\x3b\xf2\xcd\xf5\x94\xfa"

///|
test "aifc ima4 decodes a silent block" {
  let payload : Array[Byte] = Array::make(34, (0).to_byte())
  let aifc = test_aiff("ima4", 1, 1, 16, 8000, Bytes::from_array(payload))
  let wav = aiff_to_wav(aifc)
  inspect(wav.length(), content="172")
  let mut nonzero = 0
  for i in 44..<172 {
    if wav[i] != (0).to_byte() {
      nonzero += 1
    }
  }
  inspect(nonzero, content="0")
}

///|
test "flac_set_tags writes, replaces and clears Vorbis comments" {
  let pcm = b"\x01\x00\x02\x00\x03\x00\x04\x00\x05\x00\x06\x00"
  let wav = test_wav(1, 44100, 16, pcm)
  let flac = wav_to_flac(wav)
  let tagged = flac_set_tags(flac, [
    ("TITLE", "Song"),
    ("ARTIST", "Band"),
    ("TRACKNUMBER", "3"),
    ("CUSTOM", "Value"),
  ])
  let tags = require(@format_shared.flac_read_tags(tagged))
  assert_eq(tags.length(), 4)
  let mut title = ""
  let mut artist = ""
  let mut track = ""
  let mut custom = ""
  for pair in tags {
    match pair.0 {
      "TITLE" => title = pair.1
      "ARTIST" => artist = pair.1
      "track" => track = pair.1
      "CUSTOM" => custom = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Song")
  assert_eq(artist, "Band")
  assert_eq(track, "3")
  assert_eq(custom, "Value")
  assert_eq(require(@wav.pcm_wav_read(flac_to_wav(tagged))).samples.to_owned(), pcm)
  let replaced = flac_set_tags(tagged, [("ALBUM", "Only")])
  let relist = require(@format_shared.flac_read_tags(replaced))
  assert_eq(relist.length(), 1)
  assert_eq(relist[0].0, "ALBUM")
  assert_eq(relist[0].1, "Only")
  assert_eq(require(@wav.pcm_wav_read(flac_to_wav(replaced))).samples.to_owned(), pcm)
  let cleared = flac_set_tags(replaced, [])
  assert_eq(require(@format_shared.flac_read_tags(cleared)).length(), 0)
  assert_eq(require(@wav.pcm_wav_read(flac_to_wav(cleared))).samples.to_owned(), pcm)
  try flac_set_tags(flac, [("BAD=KEY", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected Vorbis comment key with '=' to be rejected")
  }
  try flac_set_tags(b"junk", []) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-FLAC input to be rejected")
  }
}

///|
test "wav_set_tags replaces, clears and validates RIFF INFO tags" {
  let pcm = b"\x01\x00\x02\x00\x03\x00\x04\x00"
  let wav = test_wav(2, 8000, 16, pcm)
  let tagged = wav_set_tags(wav, [
    ("title", "Song"),
    ("IART", "Artist"),
    ("album", "Album"),
    ("track", "3"),
    ("encoded_by", "Engineer"),
  ])
  let tags = require(@format_shared.wav_read_tags(tagged))
  assert_eq(tags.length(), 5)
  let mut title = ""
  let mut artist = ""
  let mut album = ""
  let mut track = ""
  let mut encoded_by = ""
  for pair in tags {
    match pair.0 {
      "title" => title = pair.1
      "artist" => artist = pair.1
      "album" => album = pair.1
      "track" => track = pair.1
      "encoded_by" => encoded_by = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Song")
  assert_eq(artist, "Artist")
  assert_eq(album, "Album")
  assert_eq(track, "3")
  assert_eq(encoded_by, "Engineer")
  let wave = require(@wav.pcm_wav_read(tagged))
  assert_eq(wave.samples.to_owned(), pcm)
  // Calling again replaces the whole INFO list rather than appending.
  let replaced = wav_set_tags(tagged, [("title", "New"), ("comment", "")])
  let relist = require(@format_shared.wav_read_tags(replaced))
  assert_eq(relist.length(), 1)
  assert_eq(relist[0].0, "title")
  assert_eq(relist[0].1, "New")
  assert_eq(require(@wav.pcm_wav_read(replaced)).samples.to_owned(), pcm)
  // An empty list removes the LIST/INFO chunk.
  let cleared = wav_set_tags(replaced, [])
  assert_eq(require(@format_shared.wav_read_tags(cleared)).length(), 0)
  assert_eq(require(@wav.pcm_wav_read(cleared)).samples.to_owned(), pcm)
  try wav_set_tags(wav, [("bogus", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected unknown INFO key to be rejected")
  }
  try wav_set_tags(b"junk", []) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-RIFF input to be rejected")
  }
}


///|
fn test_au_raw(
  tag : Int32,
  rate : Int32,
  channels : Int32,
  payload : Bytes,
) -> Bytes {
  let out : Array[Byte] = []
  test_tag(out, ".snd")
  test_be32(out, 24)
  test_be32(out, payload.length())
  test_be32(out, tag)
  test_be32(out, rate)
  test_be32(out, channels)
  for b in payload {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "au_to_wav: float32/float64 and G.72x encodings" {
  let f32 = au_to_wav(
    test_au_raw(6, 8000, 1, b"\x3f\x80\x00\x00\xbf\x00\x00\x00"),
  )
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(f32)
  assert_eq(ch, 1)
  assert_eq(rate, 8000)
  assert_eq(bits, 32)
  assert_eq(fmt, 3)
  assert_eq(payload, b"\x00\x00\x80\x3f\x00\x00\x00\xbf")
  let f64 = au_to_wav(
    test_au_raw(
      7,
      8000,
      1,
      b"\x3f\xf0\x00\x00\x00\x00\x00\x00\xc0\x00\x00\x00\x00\x00\x00\x00",
    ),
  )
  let (ch64, rate64, bits64, fmt64, payload64) = aenc_wav_data(f64)
  assert_eq(ch64, 1)
  assert_eq(rate64, 8000)
  assert_eq(bits64, 64)
  assert_eq(fmt64, 0xFFFE)
  assert_eq(
    payload64,
    b"\x00\x00\x00\x00\x00\x00\xf0\x3f\x00\x00\x00\x00\x00\x00\x00\xc0",
  )
  let g722 = au_to_wav(
    test_au_raw(24, 8000, 1, b"\x00\x01\x7f\x80\x40\xc0\x20\x60"),
  )
  let (ch7, rate7, bits7, fmt7, payload7) = aenc_wav_data(g722)
  assert_eq(ch7, 1)
  assert_eq(rate7, 8000)
  assert_eq(bits7, 16)
  assert_eq(fmt7, 1)
  assert_eq(payload7.length(), 8 * 2 * 2)
  let raw12 = b"\x01\x23\x45\x67\x89\xab\xcd\xef\x12\x34\x56\x78"
  let (_, _, _, _, p2) = aenc_wav_data(au_to_wav(test_au_raw(0x37323632, 8000, 1, raw12)))
  assert_eq(p2.length(), 12 * 8 / 2 * 2)
  let (_, _, _, _, p3) = aenc_wav_data(au_to_wav(test_au_raw(25, 8000, 1, raw12)))
  assert_eq(p3.length(), 12 * 8 / 3 * 2)
  let (_, _, _, _, p4) = aenc_wav_data(au_to_wav(test_au_raw(23, 8000, 1, raw12)))
  assert_eq(p4.length(), 12 * 8 / 4 * 2)
  let (_, _, _, _, p5) = aenc_wav_data(au_to_wav(test_au_raw(26, 8000, 1, raw12)))
  assert_eq(p5.length(), 12 * 8 / 5 * 2)
  try au_to_wav(test_au_raw(24, 8000, 2, b"\x00\x01\x02\x03")) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo G.722 AU to be rejected")
  }
}

///|
test "aiff_to_wav: AIFC fl64 becomes 64-bit float WAV" {
  let wav = aiff_to_wav(
    test_aiff(
      "fl64",
      1,
      2,
      64,
      8000,
      b"\x3f\xf0\x00\x00\x00\x00\x00\x00\xc0\x00\x00\x00\x00\x00\x00\x00",
    ),
  )
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(rate, 8000)
  assert_eq(bits, 64)
  assert_eq(fmt, 0xFFFE)
  assert_eq(
    payload,
    b"\x00\x00\x00\x00\x00\x00\xf0\x3f\x00\x00\x00\x00\x00\x00\x00\xc0",
  )
}

///|
test "wav_to_w64: float32/float64 and six channels" {
  let f64bytes = b"\x00\x00\x00\x00\x00\x00\xf0\x3f\x00\x00\x00\x00\x00\x00\x00\xc0"
  let f64out : Array[Byte] = []
  test_tag(f64out, "RIFF")
  test_le32(f64out, 52)
  test_tag(f64out, "WAVE")
  test_tag(f64out, "fmt ")
  test_le32(f64out, 16)
  test_le16(f64out, 3)
  test_le16(f64out, 1)
  test_le32(f64out, 8000)
  test_le32(f64out, 64000)
  test_le16(f64out, 8)
  test_le16(f64out, 64)
  test_tag(f64out, "data")
  test_le32(f64out, 16)
  for b in f64bytes {
    f64out.push(b)
  }
  let w64 = wav_to_w64(Bytes::from_array(f64out))
  let back = w64_to_wav(w64)
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(back)
  assert_eq(ch, 1)
  assert_eq(rate, 8000)
  assert_eq(bits, 64)
  assert_eq(fmt, 0xFFFE)
  assert_eq(payload, f64bytes)
  let f32bytes = b"\x00\x00\x80\x3f\x00\x00\x00\xbf"
  let f32out : Array[Byte] = []
  test_tag(f32out, "RIFF")
  test_le32(f32out, 44)
  test_tag(f32out, "WAVE")
  test_tag(f32out, "fmt ")
  test_le32(f32out, 16)
  test_le16(f32out, 3)
  test_le16(f32out, 1)
  test_le32(f32out, 8000)
  test_le32(f32out, 32000)
  test_le16(f32out, 4)
  test_le16(f32out, 32)
  test_tag(f32out, "data")
  test_le32(f32out, 8)
  for b in f32bytes {
    f32out.push(b)
  }
  let w64f32 = wav_to_w64(Bytes::from_array(f32out))
  let (_, _, bits32, fmt32, payload32) = aenc_wav_data(w64_to_wav(w64f32))
  assert_eq(bits32, 32)
  assert_eq(fmt32, 3)
  assert_eq(payload32, f32bytes)
  // Six-channel integer PCM: extensible Wave64 round trip.
  let pcm = test_payload(16, 60)
  let wav6 = test_wav(6, 48000, 16, pcm)
  let w64six = wav_to_w64(wav6)
  let back6 = w64_to_wav(w64six)
  let wave = require(@wav.pcm_wav_read(back6))
  assert_eq(wave.channels, 6)
  assert_eq(wave.sample_rate, 48000)
  assert_eq(wave.samples.to_owned(), pcm)
}

///|
test "container_tags: read WAV/FLAC tags and build JSON" {
  let pcm = b"\x01\x00\x02\x00\x03\x00\x04\x00"
  let wav = test_wav(1, 8000, 16, pcm)
  let tagged = wav_set_tags(wav, [("title", "Song"), ("artist", "Band")])
  let tags = wav_read_tags(tagged)
  assert_eq(tags.length(), 2)
  let mut title = ""
  let mut artist = ""
  for pair in tags {
    match pair.0 {
      "title" => title = pair.1
      "artist" => artist = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Song")
  assert_eq(artist, "Band")
  let json = tags_json(tags).stringify()
  assert_true(json.contains("\"title\":\"Song\""))
  assert_true(json.contains("\"artist\":\"Band\""))
  let flac = flac_set_tags(
    wav_to_flac(wav), [("TITLE", "Song"), ("ARTIST", "Band")],
  )
  let ftags = flac_read_tags(flac)
  assert_eq(ftags.length(), 2)
  let mut ftitle = ""
  let mut fartist = ""
  for pair in ftags {
    match pair.0 {
      "TITLE" => ftitle = pair.1
      "ARTIST" => fartist = pair.1
      _ => ()
    }
  }
  assert_eq(ftitle, "Song")
  assert_eq(fartist, "Band")
  try wav_read_tags(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed WAV tag read to be rejected")
  }
  try flac_read_tags(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed FLAC tag read to be rejected")
  }
}

///|
test "wav_to_aiff/au: IEEE float32/float64 input round trips" {
  let f32 = au_to_wav(
    test_au_raw(6, 8000, 1, b"\x3f\x80\x00\x00\xbf\x00\x00\x00"),
  )
  let (_, _, _, _, f32pcm) = aenc_wav_data(f32)
  let aiff32 = wav_to_aiff(f32)
  let (ach, arate, abits, afmt, apayload) = aenc_wav_data(aiff_to_wav(aiff32))
  assert_eq(ach, 1)
  assert_eq(arate, 8000)
  assert_eq(abits, 32)
  assert_eq(afmt, 3)
  assert_eq(apayload, f32pcm)
  let (_, _, _, _, aupayload) = aenc_wav_data(au_to_wav(wav_to_au(f32)))
  assert_eq(aupayload, f32pcm)
  let f64 = au_to_wav(
    test_au_raw(
      7,
      8000,
      1,
      b"\x3f\xf0\x00\x00\x00\x00\x00\x00\xc0\x00\x00\x00\x00\x00\x00\x00",
    ),
  )
  let (_, _, _, _, f64pcm) = aenc_wav_data(f64)
  let aiff64 = wav_to_aiff(f64)
  let (bch, brate, bbits, bfmt, bpayload) = aenc_wav_data(aiff_to_wav(aiff64))
  assert_eq(bch, 1)
  assert_eq(brate, 8000)
  assert_eq(bbits, 64)
  assert_eq(bfmt, 0xFFFE)
  assert_eq(bpayload, f64pcm)
  let (_, _, _, _, au64payload) = aenc_wav_data(au_to_wav(wav_to_au(f64)))
  assert_eq(au64payload, f64pcm)
}///|
let tiny_mp4_alac_b64 = "AAAAGGZ0eXBNNEEgAAACAGlzb21pc28yAAACq21vb3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAABkAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAHVdHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAABkAAAAAAAAAAAAAAABAQAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAAZAAAAAAAAQAAAAABTW1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAH0AAAAMgVcQAAAAAAC1oZGxyAAAAAAAAAABzb3VuAAAAAAAAAAAAAAAAU291bmRIYW5kbGVyAAAAAPhtaW5mAAAAEHNtaGQAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAALxzdGJsAAAAWHN0c2QAAAAAAAAAAQAAAEhhbGFjAAAAAAAAAAEAAAAAAAAAAAACABAAAAAAH0AAAAAAACRhbGFjAAAAAAAAEAAAECgKDgEAAAAAIAQAAfQAAAAfQAAAABhzdHRzAAAAAAAAAAEAAAABAAADIAAAABxzdHNjAAAAAAAAAAEAAAABAAAAAQAAAAEAAAAUc3RzegAAAAAAAAKHAAAAAQAAABRzdGNvAAAAAAAAAAEAAALTAAAAYnVkdGEAAABabWV0YQAAAAAAAAAhaGRscgAAAAAAAAAAbWRpcmFwcGwAAAAAAAAAAAAAAAAtaWxzdAAAACWpdG9vAAAAHWRhdGEAAAABAAAAAExhdmY1Ny4yNC4xMDAAAAAIZnJlZQAAAo9tZGF0AAAQAAAGQAAADQwBg/5qAJv/zgBX/9IP+Fav/CY7+Lu5gv6TAQZEJGPpQBMIgUMC8OF6mXmByrEYgCkBIRaHwicgTECg5QmAOKAIMZMaINKEqHvPWfQfRpjvabKTKA0H8h8hcw7U04cPXx/M8iLU5uZOYAIFfl5/sp4GgCy+EMXElS0qsZpJlAol0t0DxAYppkYxZwGQ+j+x9RaRbjWG0m06JL9ej8MVirG/INUbWjKVh+895dBbRG27Pm5ffHAKFnk6NipfbAIrdiCQiC1IXW3QXIBBqqZpFjFYeLp3/Di9ERwM0hsptZKh7z1n0H0aY72mykygNB/IfIXMO1NOHD18fzPIi1ObmTmACBX5ef7KeBoAsvhDFxJUtKrGaSZQKJdLdA8QGKaZGMWcBkPo/sfUWkW41htJtOiS/Xo/DFYqxvyDVG1oylYfvPeXQW0Rtuz5uX3xwChZ5OjYqX2wCK3YgkIgtSF1t0FyAQaqmaRYxWHi6d/w4vREcDNIbKbWSoe89Z9B9GmO9pspMoDQfyHyFzDtTThw9fH8zyItTm5k5gAgV+Xn+yngaALL4QxcSVLSqxmkmUCiXS3QPEBimmRjFnAZD6P7H1FpFuNYbSbTokv16PwxWKsb8g1RtaMpWH7z3l0FtEbbs+bl98cAoWeTo2Kl9sAit2IJCILUhdbdBcgEGqpmkWMVh4unf8OL0RHAzSGym1kqHvPWfQfRpjvabKTKA0H8h8hcw7U04cPXx/M8iLU5uZOYAIFfl5/sp4GgCy+EMXElS0qsZpJlAol0t0DxAYppkYxZwGQ+j+x9RaRbjWG0m06JL9ej8MVirG/INUbWjKVh+895dBbRG27Pm5ffH4A="

///|
let tiny_mov_ima4_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAcJtZGF0AABwd3d3yrqqEFM0IwLJ66ubCFM0MxG5zcuqCEJEMhGozAO3rJsJMjZDEajLrasJMkUzEqDMvKuJQUQzIqDbzKoKMET+NyQikNrLq4ohNSUTkcq8rJohYzMzgNq8rJogUzQjgcnM/7i7mihjQyMBus27qhBjQyMBqc27mxljQyMCuL2tmwhCNAG2JAKo67u7CFI0JBKo27yrCUFEMxKg68uriTJFMyKY68v7uKuJIUUzE5Hry6uKITUlE4DKvKyaIWMzM4DavKyaIFM0BjcjgcnMu5ooY0MjAbrNu6oQY0MjAbjNu5sZY0MjAqm9rfi4mwhCNCQCqOu7uwhSNCQSqNu8qwlBRDMiqOvLq4kyRTMKNiKY68uriTBFMxOR68uriiE1JROAyrysmiFjMzOA2rys9TeaIFM0I4HJzLuaKGNDIwG6zbuqEGNDIwG4zbubGWNDIww2Aqm9rZsIQjQkAqjru7sIUjQkEqjbvKsJQUQzIqjry6vyNokyRTMimOvLq4kwRTMTkevLq4ohNSUTgMq8rJohYzMUDreRuc26iihEQxMBur7LmRhTA4CACIAIgAgIgIAICIAIgAAAApptb292AAAAbG12aGQAAAAAAAAAAAAAAAAAAAPoAAAAaAABAAABAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAACBXRyYWsAAABcdGtoZAAAAAMAAAAAAAAAAAAAAAEAAAAAAAAAaAAAAAAAAAAAAAAAAQEAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAACRlZHRzAAAAHGVsc3QAAAAAAAAAAQAAAGgAAAAAAAEAAAAAAX1tZGlhAAAAIG1kaGQAAAAAAAAAAAAAAAAAAB9AAAADQAAAAAAAAAAtaGRscgAAAABtaGxyc291bgAAAAAAAAAAAAAAAAxTb3VuZEhhbmRsZXIAAAEobWluZgAAABBzbWhkAAAAAAAAAAAAAAAsaGRscgAAAABkaGxydXJsIAAAAAAAAAAAAAAAAAtEYXRhSGFuZGxlcgAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAMBzdGJsAAAAXHN0c2QAAAAAAAAAAQAAAExpbWE0AAAAAAAAAAEAAQAAAAAAAAABABD//gAAH0AAAAAAAEAAAAAAAAAAAAAAAAIAAAAYY2hhbgAAAAAAAQAAAAAABAAAAAAAAAAYc3R0cwAAAAAAAAABAAAADQAAAEAAAAAcc3RzYwAAAAAAAAABAAAAAQAAAA0AAAABAAAAFHN0c3oAAAAAAAAAIgAAAA0AAAAUc3RjbwAAAAAAAAABAAAAJAAAACF1ZHRhAAAAGalzd3IADVXETGF2ZjU3LjI0LjEwMA=="

///|
test "container: MP4 ALAC and MOV IMA4 decode match FFmpeg fixtures" {
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("invalid ALAC fixture base64")
  }
  let wav = mp4_alac_to_wav(alac)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (1).to_byte())
  assert_eq(wav[24], (0x40).to_byte())
  assert_eq(wav[25], (0x1F).to_byte())
  assert_eq(wav.length(), 44 + 1600)
  assert_eq(md5_hex(wav[44:].to_owned()), "bb4ace65825c321a6829f0a8756739de")
  let ima = @base64.decode(tiny_mov_ima4_b64) catch {
    _ => fail("invalid IMA4 fixture base64")
  }
  let wav2 = mov_ima4_to_wav(ima)
  assert_true(wav2.has_prefix(b"RIFF"))
  assert_eq(wav2[22], (1).to_byte())
  assert_eq(wav2[24], (0x40).to_byte())
  assert_eq(wav2[25], (0x1F).to_byte())
  assert_eq(wav2.length(), 44 + 1664)
  assert_eq(md5_hex(wav2[44:].to_owned()), "330d61d962f0d510b33b5cd353b3e6e8")
  try mp4_alac_to_wav(ima) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC decoder to reject an IMA4 MOV")
  }
  try mov_ima4_to_wav(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 decoder to reject an ALAC MP4")
  }
  try mp4_alac_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MP4 rejection")
  }
  try mov_ima4_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV rejection")
  }
}
///|
let tiny_mkv_alac_b64 = "GkXfowEAAAAAAAAjQoaBAUL3gQFC8oEEQvOBCEKCiG1hdHJvc2thQoeBBEKFgQIYU4BnAQAAAAAABPwRTZt0QCxNu4tTq4QVSalmU6yB3027jFOrhBZUrmtTrIIBME27jFOrhBJUw2dTrIIBluwBAAAAAAAApAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFUmpZgEAAAAAAABFKtexgw9CQE2AjUxhdmY1Ny4yNC4xMDBXQY1MYXZmNTcuMjQuMTAwc6SQfx5aoPwlv2uxVj5naS3MWkSJiEBZAAAAAAAAFlSuawEAAAAAAABargEAAAAAAABR14EBc8WBAZyBACK1nIN1bmSGhkFfQUxBQ4OBAuEBAAAAAAAAEZ+BAbWIQL9AAAAAAABiZIEQY6KYAAAQAAAQKAoOAQAAAAAgBAAB9AAAAB9AElTDZwEAAAAAAAC9c3MBAAAAAAAALmPAAQAAAAAAAABnyAEAAAAAAAAaRaOHRU5DT0RFUkSHjUxhdmY1Ny4yNC4xMDBzcwEAAAAAAAA3Y8ABAAAAAAAABGPFgQFnyAEAAAAAAAAfRaOHRU5DT0RFUkSHkkxhdmM1Ny4yNC4xMDEgYWxhY3NzAQAAAAAAADpjwAEAAAAAAAAEY8WBAWfIAQAAAAAAACJFo4hEVVJBVElPTkSHlDAwOjAwOjAwLjEwMDAwMDAwMAAAH0O2dQEAAAAAAAKR54EAo0KLgQAAgAAAEAAABkAAAA0MAYP+agCb/84AV//SD/hWr/wmO/i7uYL+kwEGRCRj6UATCIFDAvDhepl5gcqxGIApASEWh8InIExAoOUJgDigCDGTGiDShKh7z1n0H0aY72mykygNB/IfIXMO1NOHD18fzPIi1ObmTmACBX5ef7KeBoAsvhDFxJUtKrGaSZQKJdLdA8QGKaZGMWcBkPo/sfUWkW41htJtOiS/Xo/DFYqxvyDVG1oylYfvPeXQW0Rtuz5uX3xwChZ5OjYqX2wCK3YgkIgtSF1t0FyAQaqmaRYxWHi6d/w4vREcDNIbKbWSoe89Z9B9GmO9pspMoDQfyHyFzDtTThw9fH8zyItTm5k5gAgV+Xn+yngaALL4QxcSVLSqxmkmUCiXS3QPEBimmRjFnAZD6P7H1FpFuNYbSbTokv16PwxWKsb8g1RtaMpWH7z3l0FtEbbs+bl98cAoWeTo2Kl9sAit2IJCILUhdbdBcgEGqpmkWMVh4unf8OL0RHAzSGym1kqHvPWfQfRpjvabKTKA0H8h8hcw7U04cPXx/M8iLU5uZOYAIFfl5/sp4GgCy+EMXElS0qsZpJlAol0t0DxAYppkYxZwGQ+j+x9RaRbjWG0m06JL9ej8MVirG/INUbWjKVh+895dBbRG27Pm5ffHAKFnk6NipfbAIrdiCQiC1IXW3QXIBBqqZpFjFYeLp3/Di9ERwM0hsptZKh7z1n0H0aY72mykygNB/IfIXMO1NOHD18fzPIi1ObmTmACBX5ef7KeBoAsvhDFxJUtKrGaSZQKJdLdA8QGKaZGMWcBkPo/sfUWkW41htJtOiS/Xo/DFYqxvyDVG1oylYfvPeXQW0Rtuz5uX3x+A"

///|
test "container: MKV ALAC decode matches FFmpeg and own muxer round-trips" {
  let mka = @base64.decode(tiny_mkv_alac_b64) catch {
    _ => fail("invalid MKV ALAC fixture base64")
  }
  let wav = mkv_alac_to_wav(mka)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (1).to_byte())
  assert_eq(wav[24], (0x40).to_byte())
  assert_eq(wav[25], (0x1F).to_byte())
  assert_eq(wav.length(), 44 + 1600)
  assert_eq(md5_hex(wav[44:].to_owned()), "bb4ace65825c321a6829f0a8756739de")
  // Round trip through the restricted Matroska ALAC muxer.
  let samples : Array[Int32] = []
  for i in 0..<1200 {
    samples.push(((i * 37 + 11) % 16000) - 8000)
  }
  let src = acw_wav_from_samples(samples, 16, 44100, 2)
  let muxed = wav_to_mkv_alac(src)
  let decoded = mkv_alac_to_wav(muxed)
  assert_eq(decoded[22], (2).to_byte())
  assert_eq(decoded.length(), src.length())
  assert_eq(decoded[44:].to_owned(), src[44:].to_owned())
  // A FLAC-only Matroska file is rejected, as are junk and empty inputs.
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_alac_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC-only MKV to be rejected by MKV ALAC")
  }
  try mkv_alac_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MKV rejection")
  }
  try mkv_alac_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MKV rejection")
  }
}
///|
let tiny_wmav2_asf_b64 = "MCaydY5mzxGm2QCqAGLObO4BAAAAAAAABQAAAAECodyrjEepzxGO5ADADCBTZWgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKAOAAAAAAAAAIA+1d6xnQEBAAAAAAAAAGAU7gEAAAAAoA4VAAAAAAAcDAAAAAAAAAIAAACADAAAgAwAAAB9AAC1A79fLqnPEY7jAMAMIFNlLgAAAAAAAAAR0tOruqnPEY7mAMAMIFNlBgAAAAAAQKTQ0gfj0hGX8ACgyV6oUGQAAAAAAAAAAQAoAFcATQAvAEUAbgBjAG8AZABpAG4AZwBTAGUAdAB0AGkAbgBnAHMAAAAAABwATABhAHYAZgA1ADcALgAyADQALgAxADAAMAAAAJEH3Le3qc8RjuYAwAwgU2VyAAAAAAAAAECeafhNW88RqP0AgF9cRCtQzcO/j2HPEYuyAKoAtOIgAAAAAAAAAAAcAAAACAAAAAEAAAAAAGEBAQAiVgAAoA8AALkAEAAKAAAAAAABAAAAAAABuQC5AAEAAEBS0YYdMdARo6QAoMkDSPZkAAAAAAAAAEFS0YYdMdARo6QAoMkDSPYBAAAAAgAXAFcAaQBuAGQAbwB3AHMAIABNAGUAZABpAGEAIABBAHUAZABpAG8AIABWADgAAAAAAAIAYQE2JrJ1jmbPEabZAKoAYs5ssgwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAABAYIAABFdFAoAAAAAXACDAQEAAAAACLkAAAAcDAAAuQDD/0AAADKcoyjKcpyjKMp/P8vy/P8/ywF+eA8Bea835vzVY1Y9cOezpZ0v4RcRMGzPldP+CY/F38m4I9cS3jz17wFXgB8B6YAfAeuAHwFcgBcS2VxFZVz/J7iGrTHhG2PrgdLebrH/LAX7/O3ZRx/vity3xrXE/W3y0/W6H1L+h9TSihNKKE0ooSlCEpQgpCCkIKQgpCCQCQCQCQCQCQCQCQCQCQJiYmJiYmJiYmJiYmHgTk5OTk5OTgECAAAAAAi5AAAASgwAALkAxv9AAAA8aYFJtz50+XwFjgA8B8YAMowGmgJiXk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk5OTk4BAwAAAAAIuQAAAHgMAAC5AMP/QAAAMBHAf5o81lD+sf98VcFut9cPHlGey1gN0vTntgkHhHwiM+TBsfukbWmfydPplXH4v8BKoAcEe+AnsAHgMJAB4D/wA+AqkAHgJmAB+s+B/yatuIZ0/I8I4JQ6W81TWP+335cT/KVt9+qFu3pfLQfrbsPnZpD6gv0ihCaSigJTURVTURVIQCkhAKYEmBJgSYBMCTAkwJMCWNgSYEmGsaxrwE5OTk5OTk5OTk5OTk5OTk5OTk5OAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

///|
test "container: ASF WMA v2 decode matches reference semantics" {
  let asf = @base64.decode(tiny_wmav2_asf_b64) catch {
    _ => fail("invalid WMA ASF fixture base64")
  }
  let wav = wma_to_wav(asf)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (1).to_byte())
  assert_eq(wav[24], (0x22).to_byte())
  assert_eq(wav[25], (0x56).to_byte())
  assert_eq(wav.length(), 44 + 4096)
  assert_eq(md5_hex(wav[44:].to_owned()), "9bfe5832663a4b5837be28b013cd0e2d")
  // Unsupported ASF audio format tag (replace WMA v2 0x0161 with 0x0055).
  let bad : Array[Byte] = asf.to_array()
  let mut found = false
  let bad_len = bad.length() - 1
  for i in 0..<bad_len {
    if !found && bad[i] == b'\x61' && bad[i + 1] == b'\x01' {
      bad[i] = b'\x55'
      bad[i + 1] = b'\x00'
      found = true
    }
  }
  assert_true(found)
  try wma_to_wav(Bytes::from_array(bad)) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported ASF codec rejection")
  }
  try wma_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk ASF rejection")
  }
  try wma_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty ASF rejection")
  }
  try wma_to_wav(asf[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated ASF rejection")
  }
}

///|
let tiny_wmv2_asf_b64 = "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AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACQCAAzseXPEYn0AKDJA0nLVgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgJaYAAAAAAAAAAAABQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

///|
test "container: ASF WMV2 video decode matches FFmpeg fixture" {
  let asf = @base64.decode(tiny_wmv2_asf_b64) catch {
    _ => fail("invalid WMV ASF fixture base64")
  }
  let (info, frames) = wmv_decode_frames(asf)
  guard info is {
    "format": "asf",
    "codec": "wmv2",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected WMV info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 384)
  assert_eq(frames[1].length(), 384)
  assert_eq(md5_hex(frames[0]), "2388533ef5f6dc1fb6bb66c013fb6699")
  assert_eq(md5_hex(frames[1]), "b9509cac7c132bcfe417c0d6f6ca93ec")
  // An ASF file with only WMA audio is rejected by the video decoder.
  let wma_only = @base64.decode(tiny_wmav2_asf_b64) catch {
    _ => fail("invalid WMA fixture base64")
  }
  try wmv_decode_frames(wma_only) catch {
    _ => ()
  } noraise {
    _ => fail("expected audio-only ASF rejection")
  }
  try wmv_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk ASF rejection")
  }
  try wmv_decode_frames(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty ASF rejection")
  }
  try wmv_decode_frames(asf[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated ASF rejection")
  }
}///|
let tiny_msmpeg4v2_asf_b64 = "MCaydY5mzxGm2QCqAGLObFMCAAAAAAAABQAAAAECodyrjEepzxGO5ADADCBTZWgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFsPAAAAAAAAAIA+1d6xnQEBAAAAAAAAAECK9wEAAAAAgIQeAAAAAAAcDAAAAAAAAAIAAACADAAAgAwAAEANAwC1A79fLqnPEY7jAMAMIFNlnAAAAAAAAAAR0tOruqnPEY7mAMAMIFNlBgBuAAAA6sv4xa9bd0iEZ6qMRPpMym4AAAAAAAAAAgAAAAEAGgADAAQAAABBAHMAcABlAGMAdABSAGEAdABpAG8AWAAAAAEAAAAAAAEAGgADAAQAAABBAHMAcABlAGMAdABSAGEAdABpAG8AWQAAAAEAAABApNDSB+PSEZfwAKDJXqhQZAAAAAAAAAABACgAVwBNAC8ARQBuAGMAbwBkAGkAbgBnAFMAZQB0AHQAaQBuAGcAcwAAAAAAHABMAGEAdgBmADUANwAuADIANAAuADEAMAAwAAAAkQfct7epzxGO5gDADCBTZYEAAAAAAAAAwO8ZvE1bzxGo/QCAX1xEKwBX+yBVW88RqP0AgF9cRCsAAAAAAAAAADMAAAAAAAAAAQAAAAAAEAAAABAAAAACKAAoAAAAEAAAABAAAAABABgATVA0MgADAAAAAAAAAAAAAAAAAAAAAAAAQFLRhh0x0BGjpACgyQNI9kwAAAAAAAAAQVLRhh0x0BGjpACgyQNI9gEAAAABAAoAbQBzAG0AcABlAGcANAB2ADIAAAAAAAQATVA0MjYmsnWOZs8RptkAqgBizmyyDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAEBggAAEV1ECwAAAABkAIKBAQAAAAAI/gAAABwMAAD+AAt1+dA2mANB6O2mVXmUhcrbH0YSse2X6SMqk/9yjnNmpy7rFoOgz1Ue/Rb60DwhaDpxGVpi9Wy2P/sNgiJ1aduqE+B/9gc7YzaxfqmPMh5/Q+7GlGqK7tpvj0QgUIj6DiAlZqcfj8f+wsb9aBtlKrvsBWfUjiJYVxHJN5ik5yQdpOOgQh8mL/jsubU97mssKiwC8X2/+hZ4ii8JTiH2g8oOEOA4k9Bx7AcfAwCJAwJ6xVAYC9NUUfAhwEBTaJQGwUAId9BHA8DnErHQIAB4PQDtgBysGAQ0FBRK0ewdg4IFBwhg46gOB0uiv/gcIIOPQOeisD4ky6DqQZC/VDDAAQIAAAAACA4AAACADAAADgBLJnxooBI1skSGd4DToAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACQCAAzseXPEYn0AKDJA0nLVgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgJaYAAAAAAAAAAAABQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

///|
test "container: ASF MSMPEG4v2 video decode matches FFmpeg fixture" {
  let asf = @base64.decode(tiny_msmpeg4v2_asf_b64) catch {
    _ => fail("invalid MSMPEG4 ASF fixture base64")
  }
  let (info, frames) = wmv_decode_frames(asf)
  guard info is {
    "format": "asf",
    "codec": "msmpeg4v2",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MSMPEG4 info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 384)
  assert_eq(md5_hex(frames[0]), "4fb1c4a2356feea514bcb7118102ee4c")
  assert_eq(md5_hex(frames[1]), "d1a6d6045f9642ecdf59205e1b0f7879")
}///
let tiny_mov_qtrle_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAoZtZGF0AAACfgAAAf4AAAD+/wAA/gD/AP7//wD+AAD//v8A//4A///+/////wH+AAAA/v8AAAIA/wD/AP/+AAD//v//AP4A/wD+AP///v////8B/gAAAAL/AAAA///+/wD//gAA//7//wD+AP8A/v8AAP7/////Af4AAAD+AP///v8A//4AAP/+//8A/gD/AP7/AAACAAAA/////wH+AAAA/gD///7/AP/+AAD//v//AP4A/wD+/wAAAgAAAP////8BAgAAAP////4A///+/wD//gAA//7//wD+AP8A/v8AAP4AAAD/AQIAAAD////+AP///v8A//4AAP/+//8A/gD/AP7/AAD+AAAA/wECAAAA/////gD///7/AP/+AAD//v//AP4A/wD+/wAA/gAAAP8BAgAAAP////4A///+/wD//gAA//7//wD+AP8A/v8AAP4AAAD/AQIAAAD////+AP///v8A//4AAP/+//8A/gD/AP7/AAD+AAAA/wECAAAA/////gD///7/AP/+AAD//v//AP4A/wD+/wAA/gAAAP8BAgAAAP////4A///+/wD//gAA//7//wD+AP8A/v8AAP4AAAD/ARD/AAD/YAD/wADf/wB//wAf/wAA/0AA/6AA//8An/8AP/8gAP+AAP/gAP//AL//AF//ARD/AAD/YAD/wADf/wB//wAf/wAA/0AA/6AA//8An/8AP/8gAP+AAP/gAP//AL//AF//ARD/AAD/YAD/wADf/wB//wAf/wAA/0AA/6AA//8An/8AP/8gAP+AAP/gAP//AL//AF//Af4AAAD+/wAAAgD/AP8A//4AAP/+//8A/gD/AP4A///+/////wAAAAKybW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAAGQAAQAAAQAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAh10cmFrAAAAXHRraGQAAAADAAAAAAAAAAAAAAABAAAAAAAAAGQAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAABAAAAAQAAAAAAAkZWR0cwAAABxlbHN0AAAAAAAAAAEAAABkAAAAAAABAAAAAAGVbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAAAoAAAABAAAAAAAAAAALWhkbHIAAAAAbWhscnZpZGUAAAAAAAAAAAAAAAAMVmlkZW9IYW5kbGVyAAABQG1pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACxoZGxyAAAAAGRobHJ1cmwgAAAAAAAAAAAAAAAAC0RhdGFIYW5kbGVyAAAAJGRpbmYAAAAcZHJlZgAAAAAAAAABAAAADHVybCAAAAABAAAA1HN0YmwAAABwc3RzZAAAAAAAAAABAAAAYHJsZSAAAAAAAAAAAQAAAABGRk1QAAACAAAAAgAAEAAQAEgAAABIAAAAAAAAAAETTGF2YzU3LjI0LjEwMSBxdHJsZQAAAAAAAAAAAAAAAAAY//8AAAAKZmllbAEAAAAAGHN0dHMAAAAAAAAAAQAAAAEAAAQAAAAAHHN0c2MAAAAAAAAAAQAAAAEAAAABAAAAAQAAABRzdHN6AAAAAAAAAn4AAAABAAAAFHN0Y28AAAAAAAAAAQAAACQAAAAhdWR0YQAAABmpc3dyAA1VxExhdmY1Ny4yNC4xMDA="

///
let tiny_mov_cinepak_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAe5tZGF0AAAB5gAQABAAARAAAdwAAAAAABAAECAAAYQAAAAAAAAkJCQkbe3a2trakhIAAAAAgIBtbW1tSEhILUgtYupISEhI21tItra2EtIAAAAAgID/////AABIfwAA5iYAAAAAgIBJZElkVCy2tra2JKQAAAAAgICRkZGRt7cAAAD/AACaqJqo568AAAAAgIBkVv//DCgAAAAAgIBtbZGRAAAAAAAAgIAAAAAAgIC2f7Z/MrIA/wAAAAAAAAAAgIAAAAAAgIAAAAAAgIC20bbRnRUAAAAAgIBILZGRDNAA/wD/AADa2iQkAAAAAAAAgID//wD/AAC1mrWaq9MAAAAAgIBJZLa2POgAAAAAgIAkJNraAAAAAAAAgIAAAAAAgICaqCQkKs4AAAAAgIAAAAAAgIAAAAAAgIAAAAAAgIBIf0h/zU0AAAAAgIC2f9ra4uIAAAAAgICRkZFt29sAAAAAgIAAAAAAgIC20UhIvDgAAAAAgIBkVmRWGFAAAAAAgIAAAAAAgIAAAAAAgIAAAAAAgIC1mpFt1ekAAAAAgIAiAAAEMAAASP//AAAABgAHNCEEASgVAg8NCQYjEA0gDQQBBAECDwIPBhkGACANIA0EAQQBAg8CDwYABgAwHQo3JBE+KxgFMh8MOSYTAAACsm1vb3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAABkAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAIddHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAABkAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAQAAAAEAAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAAZAAAAAAAAQAAAAABlW1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAKAAAAAQAAAAAAAAAAC1oZGxyAAAAAG1obHJ2aWRlAAAAAAAAAAAAAAAADFZpZGVvSGFuZGxlcgAAAUBtaW5mAAAAFHZtaGQAAAABAAAAAAAAAAAAAAAsaGRscgAAAABkaGxydXJsIAAAAAAAAAAAAAAAAAtEYXRhSGFuZGxlcgAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAANRzdGJsAAAAcHN0c2QAAAAAAAAAAQAAAGBjdmlkAAAAAAAAAAEAAAAARkZNUAAAAgAAAAIAABAAEABIAAAASAAAAAAAAAABFUxhdmM1Ny4yNC4xMDEgY2luZXBhawAAAAAAAAAAAAAAGP//AAAACmZpZWwBAAAAABhzdHRzAAAAAAAAAAEAAAABAAAEAAAAABxzdHNjAAAAAAAAAAEAAAABAAAAAQAAAAEAAAAUc3RzegAAAAAAAAHmAAAAAQAAABRzdGNvAAAAAAAAAAEAAAAkAAAAIXVkdGEAAAAZqXN3cgANVcRMYXZmNTcuMjQuMTAw"

///
let tiny_mov_msvideo1_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAQZtZGF0/1VhvAAAwXkAAEBwRH1Ac8J/DwAYIecXAwDgfzoKAwD/A7ls3REAgP9//wMAAAAA/38AAP8D/zMf/AAAHwAAAB98AAAAAB8A/zPg/wAA4AMAAOB/AAAAAOAD/zMA/AAAAAAAAAB8AAAAAAAA3TEAgP9//wMAAAAA/38AAP8D/zMf/AAAHwAAAB98AAAAAB8A/zPg/wAA4AMAAOB/AAAAAOAD/zMA/AAAAAAAAAB8AAAAAAgh/zMAgAAAGCMAAAAAAAAAAAB8/wEf/AAAHwAAAHNKJBMAABBC/zPg/wAA4AMAABBCAAAAABBCNzMA/AAAAAD/f/8DAAAAAP9/AAAAAAKybW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAAGQAAQAAAQAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAh10cmFrAAAAXHRraGQAAAADAAAAAAAAAAAAAAABAAAAAAAAAGQAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAABAAAAAQAAAAAAAkZWR0cwAAABxlbHN0AAAAAAAAAAEAAABkAAAAAAABAAAAAAGVbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAAAoAAAABAAAAAAAAAAALWhkbHIAAAAAbWhscnZpZGUAAAAAAAAAAAAAAAAMVmlkZW9IYW5kbGVyAAABQG1pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACxoZGxyAAAAAGRobHJ1cmwgAAAAAAAAAAAAAAAAC0RhdGFIYW5kbGVyAAAAJGRpbmYAAAAcZHJlZgAAAAAAAAABAAAADHVybCAAAAABAAAA1HN0YmwAAABwc3RzZAAAAAAAAAABAAAAYE1TVkMAAAAAAAAAAQAAAABGRk1QAAACAAAAAgAAEAAQAEgAAABIAAAAAAAAAAEWTGF2YzU3LjI0LjEwMSBtc3ZpZGVvMQAAAAAAAAAAAAAQ//8AAAAKZmllbAEAAAAAGHN0dHMAAAAAAAAAAQAAAAEAAAQAAAAAHHN0c2MAAAAAAAAAAQAAAAEAAAABAAAAAQAAABRzdHN6AAAAAAAAAP4AAAABAAAAFHN0Y28AAAAAAAAAAQAAACQAAAAhdWR0YQAAABmpc3dyAA1VxExhdmY1Ny4yNC4xMDA="

///
test "container: MOV QTRLE video track decodes to RGB24" {
  let mov = @base64.decode(tiny_mov_qtrle_b64) catch {
    _ => fail("invalid MOV QTRLE fixture base64")
  }
  let (info, frames) = mov_decode_frames(mov)
  guard info is {
    "format": "mov",
    "codec": "qtrle",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MOV QTRLE info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(n.to_int(), 1)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 768)
  assert_eq(md5_hex(frames[0]), "9c1ea82ec2fb433e88d5e14be01b9fa7")
  // Audio-only, junk, empty and truncated inputs are rejected.
  let ima = @base64.decode(tiny_mov_ima4_b64) catch {
    _ => fail("invalid IMA4 fixture base64")
  }
  try mov_decode_frames(ima) catch {
    _ => ()
  } noraise {
    _ => fail("expected audio-only MOV rejection")
  }
  try mov_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV rejection")
  }
  try mov_decode_frames(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV rejection")
  }
  try mov_decode_frames(mov[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated MOV rejection")
  }
}

///
test "container: MOV Cinepak video track decodes to RGB24" {
  let mov = @base64.decode(tiny_mov_cinepak_b64) catch {
    _ => fail("invalid MOV Cinepak fixture base64")
  }
  let (info, frames) = mov_decode_frames(mov)
  guard info is {
    "format": "mov",
    "codec": "cinepak",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MOV Cinepak info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(n.to_int(), 1)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 768)
  assert_eq(md5_hex(frames[0]), "b237e500aeaeffa831e06342e4b2f5e8")
}

///
test "container: MOV MSVideo1 video track decodes to RGB24" {
  let mov = @base64.decode(tiny_mov_msvideo1_b64) catch {
    _ => fail("invalid MOV MSVideo1 fixture base64")
  }
  let (info, frames) = mov_decode_frames(mov)
  guard info is {
    "format": "mov",
    "codec": "msvideo1",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MOV MSVideo1 info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(n.to_int(), 1)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 768)
  assert_eq(md5_hex(frames[0]), "75bbb5e5555eb89bdae466afba6ea13c")
}///
let tiny_mov_rpza_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAA9tZGF04QAAB6B8AAAAArJtb292AAAAbG12aGQAAAAAAAAAAAAAAAAAAAPoAAAAZAABAAABAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAACHXRyYWsAAABcdGtoZAAAAAMAAAAAAAAAAAAAAAEAAAAAAAAAZAAAAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAABAAAAAQAAAAAACRlZHRzAAAAHGVsc3QAAAAAAAAAAQAAAGQAAAAAAAEAAAAAAZVtZGlhAAAAIG1kaGQAAAAAAAAAAAAAAAAAACgAAAAEAAAAAAAAAAAtaGRscgAAAABtaGxydmlkZQAAAAAAAAAAAAAAAAxWaWRlb0hhbmRsZXIAAAFAbWluZgAAABR2bWhkAAAAAQAAAAAAAAAAAAAALGhkbHIAAAAAZGhscnVybCAAAAAAAAAAAAAAAAALRGF0YUhhbmRsZXIAAAAkZGluZgAAABxkcmVmAAAAAAAAAAEAAAAMdXJsIAAAAAEAAADUc3RibAAAAHBzdHNkAAAAAAAAAAEAAABgcnB6YQAAAAAAAAABAAAAAEZGTVAAAAIAAAACAAAEAAQASAAAAEgAAAAAAAAAARNMYXZjNTcuMjQuMTAxIHF0cmxlAAAAAAAAAAAAAAAAABj//wAAAApmaWVsAQAAAAAYc3R0cwAAAAAAAAABAAAAAQAABAAAAAAcc3RzYwAAAAAAAAABAAAAAQAAAAEAAAABAAAAFHN0c3oAAAAAAAAABwAAAAEAAAAUc3RjbwAAAAAAAAABAAAAJAAAACF1ZHRhAAAAGalzd3IADVXETGF2ZjU3LjI0LjEwMA=="

///
let tiny_mov_smc_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAA5tZGF0AAAAAGDIAAACsm1vb3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAABkAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAIddHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAABkAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAEAAAABAAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAAZAAAAAAAAQAAAAABlW1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAKAAAAAQAAAAAAAAAAC1oZGxyAAAAAG1obHJ2aWRlAAAAAAAAAAAAAAAADFZpZGVvSGFuZGxlcgAAAUBtaW5mAAAAFHZtaGQAAAABAAAAAAAAAAAAAAAsaGRscgAAAABkaGxydXJsIAAAAAAAAAAAAAAAAAtEYXRhSGFuZGxlcgAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAANRzdGJsAAAAcHN0c2QAAAAAAAAAAQAAAGBzbWMgAAAAAAAAAAEAAAAARkZNUAAAAgAAAAIAAAQABABIAAAASAAAAAAAAAABE0xhdmM1Ny4yNC4xMDEgcXRybGUAAAAAAAAAAAAAAAAACP//AAAACmZpZWwBAAAAABhzdHRzAAAAAAAAAAEAAAABAAAEAAAAABxzdHNjAAAAAAAAAAEAAAABAAAAAQAAAAEAAAAUc3RzegAAAAAAAAAGAAAAAQAAABRzdGNvAAAAAAAAAAEAAAAkAAAAIXVkdGEAAAAZqXN3cgANVcRMYXZmNTcuMjQuMTAw"

///
let tiny_mov_8bps_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAACZtZGF0AAMAAwADAAMAAwADAQoUAR4oATI8AUZQAVpkAW54AAACsm1vb3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAABkAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAIddHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAABkAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAACAAAAAgAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAAZAAAAAAAAQAAAAABlW1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAKAAAAAQAAAAAAAAAAC1oZGxyAAAAAG1obHJ2aWRlAAAAAAAAAAAAAAAADFZpZGVvSGFuZGxlcgAAAUBtaW5mAAAAFHZtaGQAAAABAAAAAAAAAAAAAAAsaGRscgAAAABkaGxydXJsIAAAAAAAAAAAAAAAAAtEYXRhSGFuZGxlcgAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAANRzdGJsAAAAcHN0c2QAAAAAAAAAAQAAAGA4QlBTAAAAAAAAAAEAAAAARkZNUAAAAgAAAAIAAAIAAgBIAAAASAAAAAAAAAABE0xhdmM1Ny4yNC4xMDEgcXRybGUAAAAAAAAAAAAAAAAAGP//AAAACmZpZWwBAAAAABhzdHRzAAAAAAAAAAEAAAABAAAEAAAAABxzdHNjAAAAAAAAAAEAAAABAAAAAQAAAAEAAAAUc3RzegAAAAAAAAAeAAAAAQAAABRzdGNvAAAAAAAAAAEAAAAkAAAAIXVkdGEAAAAZqXN3cgANVcRMYXZmNTcuMjQuMTAw"

///
test "container: MOV RPZA, SMC and 8BPS video tracks decode like FFmpeg" {
  let cases : Array[(String, String, String, Int, Int, Int)] = [
    ("rpza", tiny_mov_rpza_b64, "1a3b5d0c6d431c21a94c2a22d56155c5", 4, 4, 48),
    ("smc", tiny_mov_smc_b64, "a685121e71ae8a9c7d718903c2c7e16d", 4, 4, 48),
    ("8bps", tiny_mov_8bps_b64, "6106e4d54f594989ecba84b33b514f30", 2, 2, 12),
  ]
  for c in cases {
    let (codec, b64, want_md5, want_w, want_h, want_len) = c
    let mov = @base64.decode(b64) catch {
      _ => fail("invalid MOV fixture base64")
    }
    let (info, frames) = mov_decode_frames(mov)
    guard info is {
      "format": "mov",
      "codec": String(got_codec),
      "width": Number(w, ..),
      "height": Number(h, ..),
      "pixel_format": "rgb24",
      "frame_count": Number(n, ..),
      ..
    } else {
      fail("unexpected MOV info shape")
    }
    assert_eq(got_codec, codec)
    assert_eq(w.to_int(), want_w)
    assert_eq(h.to_int(), want_h)
    assert_eq(n.to_int(), 1)
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].length(), want_len)
    assert_eq(md5_hex(frames[0]), want_md5)
  }
}///
let tiny_wmavoice_asf_b64 = "MCaydY5mzxGm2QCqAGLObKEJAAAAAAAABwAAAAECMyaydY5mzxGm2QCqAGLObFQAAAAAAAAACAAKAAYAEAAKAHQAeQB1AAAAeQB1AHQAeQAAAHkAdQAAAGMAdAB5AGoAdAB5AGoAAABqAHUAdAB5AAAAodyrjEepzxGO5ADADCBTZWgAAAAAAAAA7mLAwN5UOEKOKJ2rxcKgU1M1AAAAAAAA8CZDzkQJxAEgAAAAAAAAALBhGQwAAAAAUFV3CwAAAADYDgAAAAAAAAIAAABcAQAAXAEAABARAAC1A79fLqnPEY7jAMAMIFNlkQYAAAAAAAAR0tOruqnPEY7mAMAMIFNlBgBjBgAAqUZDfODv/EuyKTk+3kFchScAAAAAAAAAAQAMZQBuAC0AdQBzAAAAXYvxJoRF7EefXw5lHwRSyRoAAAAAAAAAAgHqy/jFr1t3SIRnqoxE+kzKegAAAAAAAAACAAAAAQAMAAIAAgAAAEkAcwBWAEIAUgAAAAAAAAABADQAAAAGAAAARABlAHYAaQBjAGUAQwBvAG4AZgBvAHIAbQBhAG4AYwBlAFQAZQBtAHAAbABhAHQAZQAAAFMAMQAAAHTUBhjfyglFpLqaq8uWquguBQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMul5hRyxjJDg5mpaVIGW1pYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACgDwAA2A4AAAAAAACgDwAA2A4AAAAAAAAsAQAAAgAAAAEAAAADjToAAAAAAAAAAAAg3qrZF3ycT7wohVXdmOKiIgAAAAAAAAAAAAAAAAAAAAAAQKTQ0gfj0hGX8ACgyV6oUOQAAAAAAAAABQAcAFcATQBGAFMARABLAFYAZQByAHMAaQBvAG4AAAAAABoAOQAuADAAMAAuADAAMAAuADIAOQA4ADAAAAAaAFcATQBGAFMARABLAE4AZQBlAGQAZQBkAAAAAAAWADAALgAwAC4AMAAuADAAMAAwADAAAAAMAEkAcwBWAEIAUgAAAAIABAAAAAAAFABQAGUAYQBrAFYAYQBsAHUAZQAAAAMABAD/fwAAGgBBAHYAZQByAGEAZwBlAEwAZQB2AGUAbAAAAAMABACkGQAAQFLRhh0x0BGjpACgyQNI9pwAAAAAAAAAQVLRhh0x0BGjpACgyQNI9gEAAAACABwAVwBpAG4AZABvAHcAcwAgAE0AZQBkAGkAYQAgAEEAdQBkAGkAbwAgADkAIABWAG8AaQBjAGUAAAAXACAAIAA0ACAAawBiAHAAcwAsACAAIAA4ACAAawBIAHoALAAgAG0AbwBuAG8AAAACAAoAkQfct7epzxGO5gDADCBTZZYAAAAAAAAAQJ5p+E1bzxGo/QCAX1xEK1DNw7+PYc8Ri7IAqgC04iAAAAAAAAAAAEAAAAAIAAAAAQDI9tUCCgABAEAfAAD0AQAAlgAQAC4AEAAEAAAAAAAAAAAAAAAAAAAAp4AaAAASWpKk64AAAAAAAAAAAAAAAAAAAAAAAAEsASwBAQAAznX4e41G0RGNggBgl8misiAAAAAAAAAAAQABABARAAA2JrJ1jmbPEabZAKoAYs5ssisAAAAAAADuYsDA3lQ4Qo4onavFwqBTIAAAAAAAAAABAYIAAAhdFQAAAABYAgECAAAAAAgsAQAA2A4AAAigAnm4c0sKLMjrF4pPO+AbtmWFhlFqq2yKV0qq1NtLMy5KBeJ1oBrbVtzd224rVAdVRQdk+3K+3/tYImpgvmX/KoQ5iCXke/KtTz4DqLQNhW+ej7VMoTBA5sM1thPIY8etvxflulk3xjwmPo3/mVxcocyb2NbfqQ2DDX/B4kF3BX74V+QK37/rEddOI7Rv9Kxb6i2kNBhGmj77j45UUPaL87CZTxuumi7Zvx3hL5b3Dtscm84I2R2s1683QxXuG7vnu58AmfvdfL9wRpvKRIvS3fDn01HzfI8NVpu5Cvi3vSw1Lb3Dv1NGM4MMx7VVuMs6lRuHo+yK+oPgfo3+D0HbmfqRvcrfMRP0/nHrtkQdG39FMon3xjps5vEY8+WPatm0k6yaPghrxOJ0LwAAAAAAAAAAAAAAAAAAAAAAAAAAAIIAAAhdFVgCAABYAgEDAAAAAAgsAQAAfBAAAChhg5XnwF+xeOkXBtoCcnIS8zbxSvU78l8X1cY+a0m1qGc8bngbcZxeGk5g4a0koLXwJKa29fJQ9OMCtk8SsDcc0fOOtAaqtIbgNcpsQaVpR0tLozpnKBhffReG/EOXC+da7GWdOOaDYC5d1DfUiJCIm3nf0PsMh4h5n4XDwcsFCYJffQ8RIXuSWvqj/QC+tgJfq8kcdThh9/ya7pCn5pfTUmHnjGsFN5QhuPd+fhcn97XnstnneXT5ZzXQvb5REA9VoZNGst+0RbDJ+typELqjPaRrUxspbpDrkZWM4J4yFLcrOLkn2DV5L+K6Gp5y4+5b4BDv4Zop04W2xo5/edy6J/magfP8ZQ5QdZK8ENDKrHefDEcu/5vtdur+1xLsnskjvC5bIxBRVUridAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=="

///
test "container: ASF WMA Voice decode matches reference and rejects wrong codec" {
  let asf = @base64.decode(tiny_wmavoice_asf_b64) catch {
    _ => fail("invalid WMA Voice ASF fixture base64")
  }
  let wav = wmavoice_to_wav(asf)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (1).to_byte())
  assert_eq(wav[24], (0x40).to_byte())
  assert_eq(wav[25], (0x1f).to_byte())
  assert_eq(wav.length(), 44 + 11520)
  assert_eq(md5_hex(wav[44:].to_owned()), "3d5fcd21d77fd75a975c2abee125820e")
  // The v1/v2 entry point ignores WMA Voice, and vice versa.
  try wma_to_wav(asf) catch {
    _ => ()
  } noraise {
    _ => fail("expected wma_to_wav to reject WMA Voice ASF")
  }
  let wma = @base64.decode(tiny_wmav2_asf_b64) catch {
    _ => fail("invalid WMA v2 fixture base64")
  }
  try wmavoice_to_wav(wma) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmavoice_to_wav to reject WMA v2 ASF")
  }
  try wmavoice_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk ASF rejection")
  }
  try wmavoice_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty ASF rejection")
  }
  try wmavoice_to_wav(asf[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated ASF rejection")
  }
}///
let tiny_wmapro_asf_b64 = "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"

///
test "container: ASF WMA Pro decode matches reference for 5.1 stream" {
  let asf = @base64.decode(tiny_wmapro_asf_b64) catch {
    _ => fail("invalid WMA Pro ASF fixture base64")
  }
  let wav = wmapro_to_wav(asf)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (6).to_byte())
  assert_eq(wav[24], (0x80).to_byte())
  assert_eq(wav[25], (0xbb).to_byte())
  assert_eq(wav.length(), 811052)
  assert_eq(md5_hex(wav[44:].to_owned()), "1fbde19afef5b8af0ceea0029fc84e5e")
  // WMA Pro and WMA Voice entry points reject each other's streams.
  try wmavoice_to_wav(asf) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmavoice_to_wav to reject WMA Pro ASF")
  }
  let voice = @base64.decode(tiny_wmavoice_asf_b64) catch {
    _ => fail("invalid WMA Voice fixture base64")
  }
  try wmapro_to_wav(voice) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmapro_to_wav to reject WMA Voice ASF")
  }
  try wmapro_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk ASF rejection")
  }
  try wmapro_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty ASF rejection")
  }
  try wmapro_to_wav(asf[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated ASF rejection")
  }
}///
let tiny_wmalossless_asf_b64 = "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"

///
test "container: ASF WMA Lossless 24-bit decode matches reference prefix" {
  let asf = @base64.decode(tiny_wmalossless_asf_b64) catch {
    _ => fail("invalid WMA Lossless ASF fixture base64")
  }
  let wav = wmalossless_to_wav(asf)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (2).to_byte())
  assert_eq(wav[24], (0x80).to_byte())
  assert_eq(wav[25], (0xbb).to_byte())
  assert_eq(wav[34], (24).to_byte())
  assert_eq(wav.length(), 61484)
  assert_eq(md5_hex(wav[44:].to_owned()), "ca85cf21f9ad89617aa49d5b26d7ce57")
  // WMA Lossless and WMA Pro entry points reject each other's streams.
  let pro = @base64.decode(tiny_wmapro_asf_b64) catch {
    _ => fail("invalid WMA Pro fixture base64")
  }
  try wmapro_to_wav(asf) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmapro_to_wav to reject WMA Lossless ASF")
  }
  try wmalossless_to_wav(pro) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmalossless_to_wav to reject WMA Pro ASF")
  }
  try wmalossless_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk ASF rejection")
  }
  try wmalossless_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty ASF rejection")
  }
  try wmalossless_to_wav(asf[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated ASF rejection")
  }
}///
let tiny_wmapro_wav_b64 = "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"

///
let tiny_wmalossless_wav_b64 = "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"

///
test "container: WMA Pro and Lossless in RIFF/WAVE decode like ASF" {
  let pro = @base64.decode(tiny_wmapro_wav_b64) catch {
    _ => fail("invalid WMA Pro WAV fixture base64")
  }
  let pro_wav = wmapro_to_wav(pro)
  assert_true(pro_wav.has_prefix(b"RIFF"))
  assert_eq(pro_wav[22], (6).to_byte())
  assert_eq(pro_wav.length(), 811052)
  assert_eq(md5_hex(pro_wav[44:].to_owned()), "1fbde19afef5b8af0ceea0029fc84e5e")
  let ll = @base64.decode(tiny_wmalossless_wav_b64) catch {
    _ => fail("invalid WMA Lossless WAV fixture base64")
  }
  let ll_wav = wmalossless_to_wav(ll)
  assert_true(ll_wav.has_prefix(b"RIFF"))
  assert_eq(ll_wav[22], (2).to_byte())
  assert_eq(ll_wav[34], (24).to_byte())
  assert_eq(ll_wav.length(), 61484)
  assert_eq(md5_hex(ll_wav[44:].to_owned()), "ca85cf21f9ad89617aa49d5b26d7ce57")
  try wmalossless_to_wav(pro) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmalossless_to_wav to reject WMA Pro WAV")
  }
  try wmapro_to_wav(ll) catch {
    _ => ()
  } noraise {
    _ => fail("expected wmapro_to_wav to reject WMA Lossless WAV")
  }
  let plain = acw_wav_from_samples([0, 0, 1, 1], 16, 8000, 1)
  try wmapro_to_wav(plain) catch {
    _ => ()
  } noraise {
    _ => fail("expected plain WAV rejection by WMA Pro")
  }
  try wmalossless_to_wav(plain) catch {
    _ => ()
  } noraise {
    _ => fail("expected plain WAV rejection by WMA Lossless")
  }
  try wmapro_to_wav(pro[:100].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated WAV rejection")
  }
}
///|
test "container: MKV FLAC/Vorbis/MP3 tracks decode and cross-reject" {
  let samples : Array[Int32] = []
  for i in 0..<1200 {
    samples.push(((i * 37 + 11) % 16000) - 8000)
  }
  let src = acw_wav_from_samples(samples, 16, 44100, 2)
  // FLAC track: lossless, matches the native FLAC path.
  let flac_mkv = wav_to_mkv_flac(src)
  let flac_wav = mkv_flac_to_wav(flac_mkv)
  assert_eq(flac_wav[22], (2).to_byte())
  assert_eq(flac_wav[24], (0x44).to_byte())
  assert_eq(flac_wav, flac_to_wav(wav_to_flac(src)))
  assert_eq(flac_wav[44:].to_owned(), src[44:].to_owned())
  // MP3 track: matches decoding the same frames as a raw MP3 stream.
  let mp3 = wav_to_mp3(src, 128000)
  let mp3_mkv = mp3_to_mkv(mp3)
  let mp3_wav = mkv_mp3_to_wav(mp3_mkv)
  assert_eq(mp3_wav[22], (2).to_byte())
  assert_eq(mp3_wav[24], (0x44).to_byte())
  assert_eq(mp3_wav, mpeg_audio_to_wav(mp3))
  // Vorbis track: Matroska has no Ogg granule, so the decoder keeps the
  // final packet's full output; the trimmed Ogg PCM is a prefix.
  let ogg = wav_to_ogg_vorbis(src)
  let vorbis_mkv = vorbis_to_mkv(ogg)
  let vorbis_wav = mkv_vorbis_to_wav(vorbis_mkv)
  let ogg_wav = ogg_vorbis_to_wav(ogg)
  assert_eq(vorbis_wav[22], (2).to_byte())
  assert_eq(vorbis_wav[24], (0x44).to_byte())
  assert_true(vorbis_wav.length() >= ogg_wav.length())
  let ogg_pcm = ogg_wav[44:ogg_wav.length()].to_owned()
  assert_eq(vorbis_wav[44:44 + ogg_pcm.length()].to_owned(), ogg_pcm)
  // Cross-codec rejection: each entry point accepts only its own codec id.
  try mkv_flac_to_wav(mp3_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC entry to reject an MP3 MKV")
  }
  try mkv_vorbis_to_wav(mp3_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected Vorbis entry to reject an MP3 MKV")
  }
  try mkv_mp3_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 entry to reject a FLAC MKV")
  }
  try mkv_flac_to_wav(vorbis_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC entry to reject a Vorbis MKV")
  }
  try mkv_vorbis_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected Vorbis entry to reject a FLAC MKV")
  }
  try mkv_mp3_to_wav(vorbis_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 entry to reject a Vorbis MKV")
  }
  // Malformed inputs are rejected by every entry point.
  try mkv_flac_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MKV FLAC rejection")
  }
  try mkv_vorbis_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MKV Vorbis rejection")
  }
  try mkv_mp3_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MKV MP3 rejection")
  }
  try mkv_flac_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MKV FLAC rejection")
  }
  try mkv_vorbis_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MKV Vorbis rejection")
  }
  try mkv_mp3_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MKV MP3 rejection")
  }
}

///|
fn mp3_test_info_frame(
  magic : String,
  frames : Int,
  version : String,
  delay : Int,
  pad : Int,
) -> Array[Byte] {
  let out : Array[Byte] = Array::make(417, b'\x00')
  out[0] = b'\xff'
  out[1] = b'\xfb'
  out[2] = b'\x90'
  out[3] = b'\x00'
  let m = magic.to_array()
  for i in 0..<4 {
    out[36 + i] = m[i].to_int().to_byte()
  }
  out[43] = (0x0F).to_byte()
  out[44] = ((frames >> 24) & 0xFF).to_byte()
  out[45] = ((frames >> 16) & 0xFF).to_byte()
  out[46] = ((frames >> 8) & 0xFF).to_byte()
  out[47] = (frames & 0xFF).to_byte()
  let vv = version.to_array()
  for i in 0..<vv.length() {
    out[156 + i] = vv[i].to_int().to_byte()
  }
  let v = (delay << 12) | pad
  out[177] = ((v >> 16) & 0xFF).to_byte()
  out[178] = ((v >> 8) & 0xFF).to_byte()
  out[179] = (v & 0xFF).to_byte()
  out
}

///|
test "MP3 Xing/Info LAME delay and padding trim decoded PCM" {
  let samples : Array[Int32] = []
  for i in 0..<12000 {
    samples.push(((i * 71 + 13) % 12000) - 6000)
  }
  let src = acw_wav_from_samples(samples, 16, 44100, 2)
  let raw = wav_to_mp3(src, 128000)
  let track = require(@format_shared.av_mp3_open(raw))
  let nframes = track.frames.length()
  assert_true(nframes >= 3)
  let stride = (track.channels * 2).to_int()
  let full = mpeg_audio_to_wav(raw)
  let full_pcm = full[44:].to_owned()
  assert_eq(full_pcm.length() / stride, nframes * track.frame_size)
  let start_trim = (576 + 529) * stride
  let end_trim = (972 - 529) * stride
  assert_true(full_pcm.length() > start_trim + end_trim)
  // LAME delay 576 + 529 samples at the start; end_pad 972 trims 972-529
  // samples from the end of the final counted frame.
  let info = mp3_test_info_frame("Info", nframes, "LAME", 576, 972)
  let joined : Array[Byte] = [..info]
  for b in raw {
    joined.push(b)
  }
  let wav = mpeg_audio_to_wav(Bytes::from_array(joined))
  let expected = full_pcm[start_trim:full_pcm.length() - end_trim].to_owned()
  assert_eq(wav[44:].to_owned(), expected)
  // "Xing" with a Lavf version string applies the same trim.
  let xing = mp3_test_info_frame("Xing", nframes, "Lavf", 576, 972)
  let joined_x : Array[Byte] = [..xing]
  for b in raw {
    joined_x.push(b)
  }
  assert_eq(mpeg_audio_to_wav(Bytes::from_array(joined_x)), wav)
  // A leading ID3v2 tag is skipped before locating the Info frame.
  let id3 = b"ID3\x04\x00\x00\x00\x00\x00\x00"
  let joined_id3 : Array[Byte] = []
  for b in id3 {
    joined_id3.push(b)
  }
  for b in joined {
    joined_id3.push(b)
  }
  assert_eq(mpeg_audio_to_wav(Bytes::from_array(joined_id3)), wav)
  // Non-LAME/Lavf/Lavc version strings carry no gapless metadata.
  let other = mp3_test_info_frame("Info", nframes, "LavX", 576, 972)
  let joined_o : Array[Byte] = [..other]
  for b in raw {
    joined_o.push(b)
  }
  assert_eq(mpeg_audio_to_wav(Bytes::from_array(joined_o)), full)
  // A frame count larger than the real stream suppresses end trimming
  // (FFmpeg's concatenated-file guard) while keeping the start skip.
  let larger = mp3_test_info_frame("Info", nframes + 1, "Lavc", 576, 972)
  let joined_l : Array[Byte] = [..larger]
  for b in raw {
    joined_l.push(b)
  }
  let wav_l = mpeg_audio_to_wav(Bytes::from_array(joined_l))
  assert_eq(wav_l[44:].to_owned(), full_pcm[start_trim:].to_owned())
  // End padding of 400 (< 529) discards nothing from the tail.
  let small = mp3_test_info_frame("Info", nframes, "Lavc", 576, 400)
  let joined_s : Array[Byte] = [..small]
  for b in raw {
    joined_s.push(b)
  }
  let wav_s = mpeg_audio_to_wav(Bytes::from_array(joined_s))
  assert_eq(wav_s[44:].to_owned(), full_pcm[start_trim:].to_owned())
}

///|
test "container: MKV integer PCM muxer and decoder round-trip all depths" {
  for bits in [8, 16, 24, 32] {
    let scale = if bits == 8 {
      1
    } else if bits == 16 {
      100
    } else if bits == 24 {
      30000
    } else {
      8000000
    }
    let samples : Array[Int32] = Array::makei(1200, i => {
      let base = ((i * 37 + 11) % 101) - 50
      base * scale
    })
    let src = acw_wav_from_samples(samples, bits, 44100, 2)
    let mkv = wav_to_mkv_pcm(src)
    let decoded = mkv_pcm_to_wav(mkv)
    assert_eq(decoded.length(), src.length())
    assert_eq(decoded[22], (2).to_byte())
    assert_eq(decoded[34], bits.to_byte())
    assert_eq(decoded[44:].to_owned(), src[44:].to_owned())
  }
  let samples : Array[Int32] = Array::makei(200, i => ((i * 17) % 1000) - 500)
  let src = acw_wav_from_samples(samples, 16, 48000, 1)
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_pcm_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC-only MKV to be rejected by MKV PCM")
  }
  try mkv_pcm_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MKV rejection")
  }
  try mkv_pcm_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MKV rejection")
  }
}

///|
test "container: probe reports Matroska audio tracks" {
  let samples : Array[Int32] = Array::makei(2400, i => ((i * 37) % 1000) - 500)
  let src = acw_wav_from_samples(samples, 16, 44100, 2)
  let exact = [true, false, false, true, true]
  let cases = [
    (wav_to_mkv_flac(src), "flac"),
    (wav_to_mkv_vorbis(src), "vorbis"),
    (wav_to_mkv_mp3(src, 128000), "mp3"),
    (wav_to_mkv_alac(src), "alac"),
    (wav_to_mkv_pcm(src), "pcm_s16le"),
  ]
  for i, entry in cases {
    let (mkv, codec) = entry
    guard probe_media(mkv) is Some(envelope) else {
      fail("MKV probe returned none for " + codec)
    }
    guard envelope is {
      "ok": true,
      "probe": {
        "format": {
          "format_name": "matroska,webm",
          "duration": Number(duration, ..),
          ..
        },
        "streams": Array(streams),
        ..
      },
      ..
    } else {
      fail("unexpected MKV probe envelope " + envelope.stringify())
    }
    assert_eq(streams.length(), 1)
    guard streams[0] is {
      "codec_type": "audio",
      "codec_name": String(name),
      "sample_rate": Number(rate, ..),
      "channels": Number(ch, ..),
      ..
    } else {
      fail("unexpected MKV probe stream " + streams[0].stringify())
    }
    assert_eq(name, codec)
    assert_eq(rate.to_int(), 44100)
    assert_eq(ch.to_int(), 2)
    assert_true(duration > 0.0)
    if exact[i] {
      assert_true((duration - 1200.0 / 44100.0).abs() < 0.0001)
    }
  }
  // 24-bit PCM reports the matching little-endian codec name.
  let s24 : Array[Int32] = Array::makei(1200, i => ((i * 53) % 100000) - 50000)
  let src24 = acw_wav_from_samples(s24, 24, 48000, 2)
  let mkv24 = wav_to_mkv_pcm(src24)
  guard probe_media(mkv24) is Some(env24) else { fail("MKV 24 probe none") }
  assert_true(env24.stringify().contains("\"codec_name\":\"pcm_s24le\""))
  assert_true(env24.stringify().contains("\"sample_rate\":48000"))
  // Unknown inputs are not probed as Matroska.
  match probe_media(b"junk") {
    None => ()
    Some(_) => fail("junk should not probe")
  }
  match probe_media(b"") {
    None => ()
    Some(_) => fail("empty input should not probe")
  }
}

///|
test "container: MKV IEEE float PCM round-trips float32 and float64 WAV" {
  let f32 : Array[Byte] = Bytes::makei(600 * 2 * 4, i => {
    ((i * 29 + 11) & 255).to_byte()
  }).to_array()
  let src32 = acw_float_wav_from_bits(Bytes::from_array(f32), false, 44100, 2)
  let mkv32 = wav_to_mkv_pcm(src32)
  let dec32 = mkv_pcm_to_wav(mkv32)
  assert_eq(dec32, src32)
  guard probe_media(mkv32) is Some(env32) else { fail("float32 probe none") }
  assert_true(env32.stringify().contains("\"codec_name\":\"pcm_f32le\""))
  assert_true(env32.stringify().contains("\"sample_rate\":44100"))
  let f64 : Array[Byte] = Bytes::makei(300 * 2 * 8, i => {
    ((i * 41 + 7) & 255).to_byte()
  }).to_array()
  let src64 = acw_float64_wav_from_bits(
    Bytes::from_array(f64),
    false,
    48000,
    2,
  )
  let mkv64 = wav_to_mkv_pcm(src64)
  let dec64 = mkv_pcm_to_wav(mkv64)
  assert_eq(dec64, src64)
  guard probe_media(mkv64) is Some(env64) else { fail("float64 probe none") }
  assert_true(env64.stringify().contains("\"codec_name\":\"pcm_f64le\""))
  assert_true(env64.stringify().contains("\"sample_rate\":48000"))
}

///|
test "container: MKV MP2 MPEG audio track decode, mux and probe" {
  let samples : Array[Int32] = Array::makei(4096 * 2, i => {
    ((i * 37 + 11) % 8000) - 4000
  })
  let src = acw_wav_from_samples(samples, 16, 44100, 2)
  let mp2 = wav_to_mp2(src, 192000)
  let reference = mpeg_audio_to_wav(mp2)
  let mkv_encoded = wav_to_mkv_mp2(src, 192000)
  let mkv_raw = mp2_to_mkv(mp2)
  assert_eq(mkv_mpeg_audio_to_wav(mkv_encoded), reference)
  assert_eq(mkv_mpeg_audio_to_wav(mkv_raw), reference)
  guard probe_media(mkv_encoded) is Some(env) else { fail("MP2 probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"mp2\""))
  assert_true(text.contains("\"sample_rate\":44100"))
  assert_true(text.contains("\"channels\":2"))
  // The MP3-specific entry rejects an A_MPEG/L2 track.
  try mkv_mp3_to_wav(mkv_encoded) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP2 MKV to be rejected by MKV MP3")
  }
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_mpeg_audio_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC-only MKV to be rejected by MKV MPEG audio")
  }
}

///|
let speex_ogg_b64 = "T2dnUwACAAAAAAAAAABX3+iFAAAAAKDewFEBUFNwZWV4ICAgMS4ycmMyAAAAAAAAAAAAAAAAAAABAAAAUAAAAIA+AAABAAAABAAAAAEAAACYbAAAQAEAAAAAAAABAAAAAAAAAAAAAAAAAAAAT2dnUwAAAAAAAAAAAABX3+iFAQAAAMCZfI0BNw0AAABMYXZmNTcuMjQuMTAwAQAAAB4AAABlbmNvZGVyPUxhdmM1Ny4yNC4xMDEgbGlic3BlZXhPZ2dTAATxCwAAAAAAAFff6IUCAAAAvs+cMgpGRkZGRkZGRkZGMFSYItIAAGjo6Ojo6Ojogfn0dHRgSI2adED22H0gjhGcPSuk66QixT0sTytEKzv0q6urq6sKuriaurCrq6urqwq6urq6tzBUmCLQA11aLTXdee5IINP4s36oOlcHtq0lODrl1752Ug46EpwZ6TBgElsvPss4YKurq6urCrq6urqwq6urq6sKurq6urcwVIIg0JQcnID4aOjI+DXTmspwlGEcfBRcZVE0j6yHrXo+GjKHoGlgYe0XGRkbOGCrq6urqwq6urq6sKurq6urCrq6urq3MFSYItC5fRSRKPixKKiISsyTZrS77n0kPOV2m6gTvTuaO01yuyvgECTbnsnv2zhgq6urq6sKurq6urCrq6urqwq6urq6tzBUmCLQlR04YpSbC9kksVyOQu9XamIHO05lOAyNSFrQzpU+EpwL2C1iUiLCEds4YKurq6urCrq6urqwq6urq6sKurq6urcwVIIg0JQcgL7ueEjouIJTmoG9JBiUYRxMpVFEwC4hWjo6OjKHkM9in28xEEcbOGCrq6urqwq6urq6sKurq6urCrq6urq3MFSYItCmJYMyMXkIdh6FXGyQ+CI6fE9ncGV2hT+hmGo2TXIyuzKX3B/WHGa+mzhgq6urq6sKurq6urCrq6urqwq6urq6tzBUgiDQuR1eTykINcTOANwO9mq8DGyEWJwlUSbkXNONzFo6MoegbhJlLwcdHws4YKurq6urCrq6urqwq6urq6sKurq6urcwVJgi0Ll9FJEo7nmwqTpKzItmoK2BOldcZXZ3oCG/WjIqLjK7JOARJwYsG03bOGCrq6urqwq6urq6sKurq6urCrq6urq3MFSYItCVHSj+lJsYYEhZXI5P3Q9wW4dDWqU4ACRBYCXTjI2ynAxTJBvb3Z2pqzhgq6urq6sKurq6urCrq6urqwq6urq6tw=="
///|
test "container: MKV Speex track mux, decode and probe" {
  let ogg = @base64.decode(speex_ogg_b64) catch {
    _ => fail("invalid Speex fixture")
  }
  let reference = ogg_speex_to_wav(ogg)
  let mkv = speex_to_mkv(ogg)
  let decoded = mkv_speex_to_wav(mkv)
  assert_eq(decoded, reference)
  guard probe_media(mkv) is Some(env) else { fail("Speex probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"speex\""))
  assert_true(text.contains("\"sample_rate\":16000"))
  assert_true(text.contains("\"channels\":1"))
  // Other Matroska audio entries reject A_MS/ACM.
  try mkv_mpeg_audio_to_wav(mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected Speex MKV rejection by MPEG audio entry")
  }
  try mkv_pcm_to_wav(mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected Speex MKV rejection by PCM entry")
  }
}

///|
test "container: MKV TTA track mux, decode and probe" {
  let samples : Array[Int32] = Array::makei(52000, i => {
    let phase = (i * 37) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 1)
  let tta = wav_to_tta(src)
  let reference = tta_to_wav(tta)
  let mkv_raw = tta_to_mkv(tta)
  let mkv_enc = wav_to_mkv_tta(src)
  assert_eq(mkv_tta_to_wav(mkv_raw), reference)
  assert_eq(mkv_tta_to_wav(mkv_enc), reference)
  guard probe_media(mkv_raw) is Some(env) else { fail("TTA probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"tta\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":1"))
  // Cross-codec entries reject the TTA track.
  try mkv_flac_to_wav(mkv_raw) catch {
    _ => ()
  } noraise {
    _ => fail("expected TTA MKV rejection by MKV FLAC entry")
  }
  let flac_wav = acw_wav_from_samples(Array::makei(1000, i => i - 500), 16, 48000, 1)
  let flac_mkv = wav_to_mkv_flac(flac_wav)
  try mkv_tta_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV rejection by MKV TTA entry")
  }
}

///|
test "container: MKV WavPack track mux, decode and probe" {
  let samples : Array[Int32] = Array::makei(10000 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let wv = wav_to_wavpack(src)
  let reference = wavpack_to_wav(wv)
  let mkv_raw = wavpack_to_mkv(wv)
  let mkv_enc = wav_to_mkv_wavpack(src)
  assert_eq(mkv_wavpack_to_wav(mkv_raw), reference)
  assert_eq(mkv_wavpack_to_wav(mkv_enc), reference)
  guard probe_media(mkv_raw) is Some(env) else { fail("WavPack probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"wavpack\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  // A 24-bit source decodes to a 32-bit WAV through Matroska.
  let s24 : Array[Int32] = Array::makei(1000, i => ((i * 53) % 100000) - 50000)
  let src24 = acw_wav_from_samples(s24, 24, 44100, 1)
  let mkv24 = wav_to_mkv_wavpack(src24)
  assert_eq(mkv_wavpack_to_wav(mkv24), wavpack_to_wav(wav_to_wavpack(src24)))
  // Cross-codec entries reject the WavPack track.
  try mkv_flac_to_wav(mkv_raw) catch {
    _ => ()
  } noraise {
    _ => fail("expected WavPack MKV rejection by MKV FLAC entry")
  }
  let flac_wav = acw_wav_from_samples(Array::makei(1000, i => i - 500), 16, 48000, 1)
  let flac_mkv = wav_to_mkv_flac(flac_wav)
  try mkv_wavpack_to_wav(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV rejection by MKV WavPack entry")
  }
}

///|
let caf_ima4_tiny_b64 = "Y2FmZgABAABkZXNjAAAAAAAAACBA5YiAAAAAAGltYTQAAAAAAAAARAAAAEAAAAACAAAABGNoYW4AAAAAAAAADABlAAIAAAAAAAAAAGluZm8AAAAAAAAAGgAAAAFlbmNvZGVyAExhdmY1Ny4yNC4xMDAAZGF0YQAAAAAAAACMAAAAAAAA////vwABARESISIzMzQkQzNDQ0IyM///CQgACAABAAAAAP///78QABERESIxMjM0NDM0Q0MzQ0P//4AAgAAACAAB/LUBEREREjIyMzQ0MzT//4gACAAAAAAAAREQERIiMjI0M/44ABABEREhISMzQ0Pz/48ACAAIAAAAARAQESAhITIzQ0M="

///|
test "container: CAF IMA4 decode and CAF probe" {
  let caf = @base64.decode(caf_ima4_tiny_b64) catch {
    _ => fail("invalid CAF IMA4 fixture")
  }
  let wav = caf_ima4_to_wav(caf)
  assert_eq(wav.length(), 44 + 128 * 2 * 2)
  assert_eq(md5_hex(wav[44:].to_owned()), "585157ad66944e8090570afd7679a979")
  guard probe_media(caf) is Some(env) else { fail("CAF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":44100"))
  assert_true(text.contains("\"channels\":2"))
  // The ALAC entry rejects an IMA4 CAF; the IMA4 entry rejects ALAC.
  try caf_alac_to_wav(caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF rejection by ALAC entry")
  }
  let alac_wav = acw_wav_from_samples(Array::makei(1000, i => i - 500), 16, 8000, 1)
  let alac_caf = wav_to_caf_alac(alac_wav)
  try caf_ima4_to_wav(alac_caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC CAF rejection by IMA4 entry")
  }
  guard probe_media(alac_caf) is Some(aenv) else { fail("CAF ALAC probe none") }
  assert_true(aenv.stringify().contains("\"codec_name\":\"alac\""))
}

///|
test "container: AIFF and AU probe envelopes" {
  let samples : Array[Int32] = Array::makei(1000, i => ((i * 37) % 12000) - 6000)
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let aiff = wav_to_aiff(wav)
  guard probe_media(aiff) is Some(env) else { fail("AIFF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"aiff\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16be\""))
  assert_true(text.contains("\"sample_rate\":44100"))
  assert_true(text.contains("\"channels\":1"))
  guard env is {
    "probe": { "format": { "duration": Number(d, ..), .. }, .. },
    ..
  } else {
    fail("AIFF probe missing duration")
  }
  assert_true((d - 1000.0 / 44100.0).abs() < 0.000000001)
  let au = wav_to_au(wav)
  guard probe_media(au) is Some(aenv) else { fail("AU probe none") }
  let atext = aenv.stringify()
  assert_true(atext.contains("\"format_name\":\"au\""))
  assert_true(atext.contains("\"codec_name\":\"pcm_s16be\""))
  assert_true(atext.contains("\"sample_rate\":44100"))
  assert_true(atext.contains("\"channels\":1"))
  guard aenv is {
    "probe": { "format": { "duration": Number(ad, ..), .. }, .. },
    ..
  } else {
    fail("AU probe missing duration")
  }
  assert_true((ad - 1000.0 / 44100.0).abs() < 0.000000001)
}

///|
test "container: ASF audio probe envelope" {
  let asf = @base64.decode(tiny_wmav2_asf_b64) catch {
    _ => fail("invalid WMA ASF fixture base64")
  }
  guard probe_media(asf) is Some(env) else { fail("ASF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"asf\""))
  assert_true(text.contains("\"codec_name\":\"wmav2\""))
  assert_true(text.contains("\"sample_rate\":22050"))
  assert_true(text.contains("\"channels\":1"))
  guard env is {
    "probe": { "format": { "duration": Number(d, ..), .. }, .. },
    ..
  } else {
    fail("ASF probe missing duration")
  }
  assert_true(d > 0.0)
  // A video-only ASF has no audio track and is not probed as audio.
  let wmv = @base64.decode(tiny_wmv2_asf_b64) catch {
    _ => fail("invalid WMV ASF fixture base64")
  }
  match probe_media(wmv) {
    None => ()
    Some(_) => fail("video-only ASF should not produce an audio probe")
  }
}

///|
let caf_lpcm_s16be_b64 = "Y2FmZgABAABkZXNjAAAAAAAAACBA5YiAAAAAAGxwY20AAAAAAAAAAgAAAAEAAAABAAAAEGNoYW4AAAAAAAAADABkAAEAAAAAAAAAAGluZm8AAAAAAAAAGgAAAAFlbmNvZGVyAExhdmY1Ny4yNC4xMDAAZGF0YQAAAAAAAACEAAAAAOit6Tbpv+pI6tHrWuvj7Gzs9e1+7gfukO8Z76LwK/C08T3xxvJP8tjzYfPq9HP0/PWF9g72l/cg96n4Mvi7+UT5zfpW+t/7aPvx/Hr9A/2M/hX+nv8n/7AAOQDCAUsB1AJdAuYDbwP4BIEFCgWTBhwGpQcuB7cIQAjJCVIJ2wpk"
///|
let caf_lpcm_s24be_b64 = "Y2FmZgABAABkZXNjAAAAAAAAACBA5YiAAAAAAGxwY20AAAAAAAAAAwAAAAEAAAABAAAAGGNoYW4AAAAAAAAADABkAAEAAAAAAAAAAGluZm8AAAAAAAAAGgAAAAFlbmNvZGVyAExhdmY1Ny4yNC4xMDAAZGF0YQAAAAAAAADEAAAAAOitAOk2AOm/AOpIAOrRAOtaAOvjAOxsAOz1AO1+AO4HAO6QAO8ZAO+iAPArAPC0APE9APHGAPJPAPLYAPNhAPPqAPRzAPT8APWFAPYOAPaXAPcgAPepAPgyAPi7APlEAPnNAPpWAPrfAPtoAPvxAPx6AP0DAP2MAP4VAP6eAP8nAP+wAAA5AADCAAFLAAHUAAJdAALmAANvAAP4AASBAAUKAAWTAAYcAAalAAcuAAe3AAhAAAjJAAlSAAnbAApkAA=="
///|
let caf_lpcm_f32le_b64 = "Y2FmZgABAABkZXNjAAAAAAAAACBA5YiAAAAAAGxwY20AAAADAAAABAAAAAEAAAABAAAAIGNoYW4AAAAAAAAADABkAAEAAAAAAAAAAGluZm8AAAAAAAAAGgAAAAFlbmNvZGVyAExhdmY1Ny4yNC4xMDAAZGF0YQAAAAAAAAEEAAAAAACYOr4AUDa+AAgyvgDALb4AeCm+ADAlvgDoIL4AoBy+AFgYvgAQFL4AyA++AIALvgA4B74A8AK+AFD9vQDA9L0AMOy9AKDjvQAQ270AgNK9APDJvQBgwb0A0Li9AECwvQCwp70AIJ+9AJCWvQAAjr0AcIW9AMB5vQCgaL0AgFe9AGBGvQBANb0AICS9AAATvQDgAb0AgOG8AEC/vAAAnbwAgHW8AAAxvAAA2bsAACC7AADkOgAAwjsAgCU8AABqPABAlzwAgLk8AMDbPAAA/jwAIBA9AEAhPQBgMj0AgEM9AKBUPQDAZT0A4HY9AACEPQCQjD0AIJU9ALCdPQBApj0="

///|
test "container: CAF LPCM integer/float decode and probe" {
  let s16 = @base64.decode(caf_lpcm_s16be_b64) catch {
    _ => fail("invalid CAF LPCM s16be fixture")
  }
  let wav16 = caf_pcm_to_wav(s16)
  assert_eq(wav16.length(), 44 + 128)
  assert_eq(md5_hex(wav16[44:].to_owned()), "e35bd12fb74ae5f35692a9a7fc71f8ba")
  guard probe_media(s16) is Some(env16) else { fail("CAF LPCM s16be probe none") }
  let t16 = env16.stringify()
  assert_true(t16.contains("\"format_name\":\"caf\""))
  assert_true(t16.contains("\"codec_name\":\"pcm_s16be\""))
  assert_true(t16.contains("\"sample_rate\":44100"))
  assert_true(t16.contains("\"channels\":1"))
  let s24 = @base64.decode(caf_lpcm_s24be_b64) catch {
    _ => fail("invalid CAF LPCM s24be fixture")
  }
  let wav24 = caf_pcm_to_wav(s24)
  assert_eq(wav24.length(), 44 + 192)
  assert_eq(md5_hex(wav24[44:].to_owned()), "3bc4c06a8d41fd657c816715db69d282")
  guard probe_media(s24) is Some(env24) else { fail("CAF LPCM s24be probe none") }
  assert_true(env24.stringify().contains("\"codec_name\":\"pcm_s24be\""))
  let f32 = @base64.decode(caf_lpcm_f32le_b64) catch {
    _ => fail("invalid CAF LPCM f32le fixture")
  }
  let wav32 = caf_pcm_to_wav(f32)
  assert_eq(wav32.length(), 56 + 256)
  assert_eq(md5_hex(wav32[56:].to_owned()), "22eb8600cbdc7afc90c01ccbda3a1d38")
  guard probe_media(f32) is Some(env32) else { fail("CAF LPCM f32le probe none") }
  assert_true(env32.stringify().contains("\"codec_name\":\"pcm_f32le\""))
  // Cross-codec entries reject the other CAF codec.
  try caf_ima4_to_wav(s16) catch {
    _ => ()
  } noraise {
    _ => fail("expected CAF LPCM rejection by IMA4 entry")
  }
  let ima4 = @base64.decode(caf_ima4_tiny_b64) catch {
    _ => fail("invalid CAF IMA4 fixture")
  }
  try caf_pcm_to_wav(ima4) catch {
    _ => ()
  } noraise {
    _ => fail("expected CAF IMA4 rejection by LPCM entry")
  }
}

///|
test "container: CAF LPCM encoding round trips integer and float WAV" {
  let samples : Array[Int32] = Array::makei(1000 * 2, i => {
    ((i * 73) % 60000) - 30000
  })
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf16 = wav_to_caf_pcm(wav16)
  assert_true(caf16.has_prefix(b"caff"))
  assert_eq(caf_pcm_to_wav(caf16), wav16)
  guard probe_media(caf16) is Some(env16) else { fail("CAF PCM encode probe none") }
  let t16 = env16.stringify()
  assert_true(t16.contains("\"format_name\":\"caf\""))
  assert_true(t16.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(t16.contains("\"sample_rate\":48000"))
  assert_true(t16.contains("\"channels\":2"))
  let s24 : Array[Int32] = Array::makei(500, i => ((i * 53) % 100000) - 50000)
  let wav24 = acw_wav_from_samples(s24, 24, 44100, 1)
  let caf24 = wav_to_caf_pcm(wav24)
  assert_eq(caf_pcm_to_wav(caf24), wav24)
  guard probe_media(caf24) is Some(env24) else { fail("CAF PCM 24 probe none") }
  assert_true(env24.stringify().contains("\"codec_name\":\"pcm_s24le\""))
  let f32 : Array[Byte] = Bytes::makei(300 * 2 * 4, i => {
    ((i * 29 + 11) & 255).to_byte()
  }).to_array()
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32), false, 44100, 2)
  let caf32 = wav_to_caf_pcm(wav32)
  assert_eq(caf_pcm_to_wav(caf32), wav32)
  guard probe_media(caf32) is Some(env32) else { fail("CAF PCM float probe none") }
  assert_true(env32.stringify().contains("\"codec_name\":\"pcm_f32le\""))
  try wav_to_caf_pcm(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF LPCM encode rejection")
  }
  try caf_ima4_to_wav(caf16) catch {
    _ => ()
  } noraise {
    _ => fail("expected CAF LPCM rejection by IMA4 entry")
  }
  try caf_alac_to_wav(caf16) catch {
    _ => ()
  } noraise {
    _ => fail("expected CAF LPCM rejection by ALAC entry")
  }
}

///|
test "wav_to_aiff_ima4 writes AIFF-C ima4 blocks and round-trips" {
  let wav = test_wav(1, 48000, 16, test_payload(16, 384))
  let aifc = wav_to_aiff_ima4(wav)
  assert_eq(aifc[0:4].to_owned(), b"FORM")
  assert_eq(aifc[8:12].to_owned(), b"AIFC")
  // COMM: channels 1, packet count 6 (384/64), sample size 4, "ima4"
  assert_true(aifc.length() > 72)
  assert_eq(aifc[33].to_int(), 1)
  assert_eq(aifc[37].to_int(), 6)
  assert_eq(aifc[39].to_int(), 4)
  let mut found_ima4 = false
  for i in 0..<(aifc.length() - 4) {
    if aifc[i:i + 4] == b"ima4"[:] {
      found_ima4 = true
    }
  }
  assert_true(found_ima4)
  // Payload is the IMA4 encoder output for the 16-bit source samples.
  let wave = require(@wav.pcm_wav_read(wav))
  let samples = telem_to_s16(acw_wav_to_int_samples(wave), 16)
  let expected = require(@audio_encode.encode_adpcm_ima_qt(samples[:], 1))
  let ssnd = aifc.length() - expected.length()
  assert_eq(aifc[ssnd:].to_owned(), expected)
  let back = aiff_to_wav(aifc)
  let back_wave = require(@wav.pcm_wav_read(back))
  assert_eq(back_wave.channels, 1)
  assert_eq(back_wave.sample_rate, 48000)
  assert_eq(back_wave.bits_per_sample, 16)
  assert_eq(back_wave.samples.length(), 384 * 2)

  let stereo = test_wav(2, 44100, 16, test_payload(16, 2 * 128))
  let stereo_back = aiff_to_wav(wav_to_aiff_ima4(stereo))
  let stereo_wave = require(@wav.pcm_wav_read(stereo_back))
  assert_eq(stereo_wave.channels, 2)
  assert_eq(stereo_wave.samples.length(), 128 * 2 * 2)

  let multich = test_wav(3, 48000, 16, test_payload(16, 3 * 64))
  try
    wav_to_aiff_ima4(multich)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel AIFF IMA4 rejection")
  }
  try
    wav_to_aiff_ima4(b"junk")
  catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AIFF IMA4 rejection")
  }
}

///|
test "wav_to_caf_ima4 writes CAF ima4 blocks and round-trips" {
  let wav = test_wav(1, 48000, 16, test_payload(16, 384))
  let caf = wav_to_caf_ima4(wav)
  assert_eq(caf[0:4].to_owned(), b"caff")
  let mut found_ima4 = false
  for i in 0..<(caf.length() - 4) {
    if caf[i:i + 4] == b"ima4"[:] {
      found_ima4 = true
    }
  }
  assert_true(found_ima4)
  let from_caf = caf_ima4_to_wav(caf)
  let from_aiff = aiff_to_wav(wav_to_aiff_ima4(wav))
  let wc = require(@wav.pcm_wav_read(from_caf))
  let wa = require(@wav.pcm_wav_read(from_aiff))
  assert_eq(wc.channels, 1)
  assert_eq(wc.sample_rate, 48000)
  assert_eq(wc.bits_per_sample, 16)
  assert_eq(wc.samples, wa.samples)

  let stereo = test_wav(2, 44100, 16, test_payload(16, 2 * 128))
  let scaf = wav_to_caf_ima4(stereo)
  let sw = require(@wav.pcm_wav_read(caf_ima4_to_wav(scaf)))
  assert_eq(sw.channels, 2)
  assert_eq(sw.sample_rate, 44100)
  assert_eq(sw.samples.length(), 128 * 2 * 2)

  let multich = test_wav(3, 48000, 16, test_payload(16, 3 * 64))
  for input in [multich, b"junk"] {
    try
      wav_to_caf_ima4(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected CAF IMA4 rejection")
    }
  }
}

///|
test "wav_to_aiff_adp4 writes AIFC ADP4 matching FFmpeg reference md5s" {
  let cases : Array[(Int32, String, String)] = [
    (
      1,
      "a0ed733742c9f790ba504ecfd7428ffc",
      "384d60d384599b8da19d0f5f5f42c691",
    ),
    (
      2,
      "bdf11ceed70e98b675ddd8b2000cb9b3",
      "45eaf7d55d38935385cadf65e8695d45",
    ),
  ]
  for case in cases {
    let (channels, file_md5, pcm_md5) = case
    let raw : Array[Byte] = []
    let count = 8346 * channels.to_int()
    for i in 0..<count {
      let s = (i * 12289) % 65536 - 32768
      raw.push((s & 0xff).to_byte())
      raw.push(((s >> 8) & 0xff).to_byte())
    }
    let wav = test_wav(channels, 22050, 16, Bytes::from_array(raw))
    let aifc = wav_to_aiff_adp4(wav)
    assert_eq(md5_hex(aifc), file_md5)
    assert_true(aifc.length() % 2 == 0)
    guard probe_media(aifc) is Some(env) else {
      fail("AIFF ADP4 probe none")
    }
    assert_true(env.stringify().contains("\"codec_name\":\"adpcm_ima_ws\""))
    let back = aiff_to_wav(aifc)
    let wave = require(@wav.pcm_wav_read(back))
    assert_eq(wave.channels, channels)
    assert_eq(wave.sample_rate, 22050)
    assert_eq(wave.samples.length(), 8346 * channels.to_int() * 2)
    assert_eq(md5_hex(wave.samples.to_owned()), pcm_md5)
  }
  let multich = test_wav(3, 22050, 16, test_payload(16, 3 * 16))
  for input in [multich, b"junk"] {
    try
      wav_to_aiff_adp4(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected AIFF ADP4 rejection")
    }
  }
}
///|
test "Ogg Speex remux preserves packets and can replace tags" {
  let ogg = @base64.decode(speex_ogg_b64) catch {
    _ => fail("invalid Speex fixture")
  }
  let stream = require(@format_decode.av_ogg_speex_open(ogg))
  let reference = ogg_speex_to_wav(ogg)
  let remux = ogg_speex_remux(ogg, None)
  let back = require(@format_decode.av_ogg_speex_open(remux))
  assert_eq(back.rate, stream.rate)
  assert_eq(back.channels, stream.channels)
  assert_eq(back.frame_size, stream.frame_size)
  assert_eq(back.total_samples, stream.total_samples)
  assert_eq(back.packets.length(), stream.packets.length())
  for i, packet in stream.packets {
    assert_eq(back.packets[i].data, packet.data)
  }
  assert_eq(back.extradata, stream.extradata)
  assert_eq(back.comment_header, stream.comment_header)
  assert_eq(back.tags.length(), stream.tags.length())
  assert_eq(ogg_speex_to_wav(remux), reference)
  let tagged = ogg_speex_remux(
    ogg,
    Some([("TITLE", "Clip"), ("ARTIST", "Band")]),
  )
  let tagged_stream = require(@format_decode.av_ogg_speex_open(tagged))
  assert_eq(tagged_stream.tags.length(), 2)
  assert_eq(tagged_stream.tags[0].0, "TITLE")
  assert_eq(tagged_stream.tags[0].1, "Clip")
  assert_eq(tagged_stream.tags[1].0, "ARTIST")
  assert_eq(tagged_stream.tags[1].1, "Band")
  assert_eq(tagged_stream.total_samples, stream.total_samples)
  assert_eq(ogg_speex_to_wav(tagged), reference)
  let cleared = ogg_speex_remux(ogg, Some([]))
  assert_eq(require(@format_decode.av_ogg_speex_open(cleared)).tags.length(), 0)
  try ogg_speex_remux(b"junk", None) catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Ogg Speex input to be rejected")
  }
}
///|
test "FLAC extraction from Ogg FLAC and Matroska FLAC" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 41 + 7) % 8000
    phase - 4000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let native = wav_to_flac(wav)
  let ogg = flac_to_ogg_flac(native)
  let expected_pcm = flac_to_wav(native)
  let ogg_flac = ogg_flac_to_flac(ogg)
  assert_eq(flac_to_wav(ogg_flac), expected_pcm)
  assert_eq(ogg_flac_to_wav(ogg), expected_pcm)
  guard probe_media(ogg_flac) is Some(env) else {
    fail("extracted Ogg FLAC probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"flac\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  let mkv = wav_to_mkv_flac(wav)
  let mkv_flac = mkv_flac_to_flac(mkv)
  assert_eq(flac_to_wav(mkv_flac), expected_pcm)
  assert_eq(mkv_flac_to_wav(mkv), expected_pcm)
  guard probe_media(mkv_flac) is Some(env2) else {
    fail("extracted MKV FLAC probe none")
  }
  let text2 = env2.stringify()
  assert_true(text2.contains("\"format_name\":\"flac\""))
  assert_true(text2.contains("\"codec_name\":\"flac\""))
  let pcm_mkv = wav_to_mkv_pcm(wav)
  try mkv_flac_to_flac(pcm_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MKV to be rejected by MKV FLAC extraction")
  }
  try ogg_flac_to_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Ogg FLAC input to be rejected")
  }
  try mkv_flac_to_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "Matroska WavPack track extraction to native WavPack" {
  let samples : Array[Int32] = Array::makei(10000 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let wv = wav_to_wavpack(src)
  let mkv = wavpack_to_mkv(wv)
  let extracted = mkv_wavpack_to_wavpack(mkv)
  assert_eq(extracted, wv)
  assert_eq(wavpack_to_wav(extracted), wavpack_to_wav(wv))
  assert_eq(mkv_wavpack_to_wav(mkv), wavpack_to_wav(wv))
  guard probe_media(extracted) is Some(env) else {
    fail("extracted WavPack probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"wv\""))
  assert_true(text.contains("\"codec_name\":\"wavpack\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_wavpack_to_wavpack(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV WavPack extraction")
  }
  try mkv_wavpack_to_wavpack(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "Matroska TTA track extraction to native TTA" {
  let samples : Array[Int32] = Array::makei(52000, i => {
    let phase = (i * 37) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 1)
  let tta = wav_to_tta(src)
  let mkv = tta_to_mkv(tta)
  let extracted = mkv_tta_to_tta(mkv)
  let reference = tta_to_wav(tta)
  assert_eq(tta_to_wav(extracted), reference)
  assert_eq(mkv_tta_to_wav(mkv), reference)
  assert_eq(extracted, tta)
  guard probe_media(extracted) is Some(env) else {
    fail("extracted TTA probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"tta\""))
  assert_true(text.contains("\"codec_name\":\"tta\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":1"))
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_tta_to_tta(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV TTA extraction")
  }
  try mkv_tta_to_tta(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "Matroska MPEG audio track extraction to raw stream" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let mp3 = wav_to_mp3(src, 128000)
  let mp3_mkv = mp3_to_mkv(mp3)
  let extracted_mp3 = mkv_mpeg_audio_to_raw(mp3_mkv)
  assert_eq(extracted_mp3, mp3)
  assert_eq(mpeg_audio_to_wav(extracted_mp3), mkv_mp3_to_wav(mp3_mkv))
  assert_eq(mkv_mpeg_audio_to_wav(mp3_mkv), mkv_mp3_to_wav(mp3_mkv))
  let mp2 = wav_to_mp2(src, 192000)
  let mp2_mkv = mp2_to_mkv(mp2)
  let extracted_mp2 = mkv_mpeg_audio_to_raw(mp2_mkv)
  assert_eq(extracted_mp2, mp2)
  assert_eq(mpeg_audio_to_wav(extracted_mp2), mkv_mpeg_audio_to_wav(mp2_mkv))
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_mpeg_audio_to_raw(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV MPEG audio extraction")
  }
  try mkv_mpeg_audio_to_raw(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "Matroska Speex track extraction to Ogg Speex" {
  let ogg = @base64.decode(speex_ogg_b64) catch {
    _ => fail("invalid Speex fixture")
  }
  let mkv = speex_to_mkv(ogg)
  let extracted = mkv_speex_to_ogg(mkv)
  let reference = ogg_speex_to_wav(ogg)
  assert_eq(ogg_speex_to_wav(extracted), reference)
  assert_eq(mkv_speex_to_wav(mkv), reference)
  let src = require(@format_decode.av_ogg_speex_open(ogg))
  let out = require(@format_decode.av_ogg_speex_open(extracted))
  assert_eq(out.rate, src.rate)
  assert_eq(out.channels, src.channels)
  assert_eq(out.packets.length(), src.packets.length())
  for i, packet in src.packets {
    assert_eq(out.packets[i].data, packet.data)
  }
  assert_eq(out.extradata, src.extradata)
  assert_eq(out.total_samples, src.total_samples)
  let flac_mkv = wav_to_mkv_flac(
    acw_wav_from_samples(Array::makei(1000, i => i - 500), 16, 48000, 1),
  )
  try mkv_speex_to_ogg(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV Speex extraction")
  }
  try mkv_speex_to_ogg(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "Matroska ALAC track extraction to CAF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv = wav_to_mkv_alac(src)
  let caf = mkv_alac_to_caf(mkv)
  assert_eq(caf_alac_to_wav(caf), mkv_alac_to_wav(mkv))
  guard probe_media(caf) is Some(env) else {
    fail("extracted ALAC CAF probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let samples24 : Array[Int32] = Array::makei(1000, i => {
    ((i * 53) % 100000) - 50000
  })
  let src24 = acw_wav_from_samples(samples24, 24, 44100, 1)
  let mkv24 = wav_to_mkv_alac(src24)
  let caf24 = mkv_alac_to_caf(mkv24)
  assert_eq(caf_alac_to_wav(caf24), mkv_alac_to_wav(mkv24))
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_alac_to_caf(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV ALAC extraction")
  }
  try mkv_alac_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "AIFF-C G.722, G.726LE and G.711 exports match FFmpeg md5s" {
  let samples7 = Array::makei(5207, i => i * 12289 % 65536 - 32768)
  let g722_wav = acw_wav_from_samples(samples7, 16, 16000, 1)
  let g722_file = wav_to_aiff_g722(g722_wav)
  assert_eq(md5_hex(g722_file), "70fe6cf43257f7de4ad7e3af7c33015d")
  let g722_track = require(@format_decode.av_aiff_open(g722_file))
  assert_eq(g722_track.format.codec, "adpcm_g722")
  assert_eq(g722_track.data_size, 2604L)
  assert_eq(g722_track.sample_count, 5208L)
  let g722_wav_out = require(@wav.pcm_wav_read(aiff_to_wav(g722_file)))
  assert_eq(
    md5_hex(g722_wav_out.samples.to_owned()),
    "94c1c1eeeaa2003445d3b88f316fbf8c",
  )
  let g726_wav = acw_wav_from_samples(samples7, 16, 8000, 1)
  let g726_file = wav_to_aiff_g726le(g726_wav)
  assert_eq(md5_hex(g726_file), "434c7a7d7784a45dd4c09cb2f9e77259")
  let g726_track = require(@format_decode.av_aiff_open(g726_file))
  assert_eq(g726_track.format.codec, "adpcm_g726le")
  assert_eq(g726_track.data_size, 3255L)
  assert_eq(g726_track.sample_count, 5208L)
  let g726_wav_out = require(@wav.pcm_wav_read(aiff_to_wav(g726_file)))
  assert_eq(
    md5_hex(g726_wav_out.samples.to_owned()),
    "3915b60092f444e931af41e8df7b0737",
  )
  let samples_st = Array::makei(5207 * 2, i => i * 12289 % 65536 - 32768)
  let g711_wav = acw_wav_from_samples(samples_st, 16, 22050, 2)
  let alaw_file = wav_to_aiff_g711(g711_wav, false)
  assert_eq(md5_hex(alaw_file), "7997ab075ed83ca57eb47a89b3ae1c79")
  let alaw_out = require(@wav.pcm_wav_read(aiff_to_wav(alaw_file)))
  assert_eq(
    md5_hex(alaw_out.samples.to_owned()),
    "5bec30e4af7556edb4e1f202c5a29b76",
  )
  let mulaw_file = wav_to_aiff_g711(g711_wav, true)
  assert_eq(md5_hex(mulaw_file), "76dac5f8ad332ed54e1ef234933f784f")
  let mulaw_out = require(@wav.pcm_wav_read(aiff_to_wav(mulaw_file)))
  assert_eq(
    md5_hex(mulaw_out.samples.to_owned()),
    "42623ca508920cba7211e67627456b58",
  )
}

///|
test "AIFF-C GSM export pads the final frame and IFF block" {
  let samples = Array::makei(641, i => i * 7919 % 65536 - 32768)
  let wav = acw_wav_from_samples(samples, 16, 8000, 1)
  let file = wav_to_aiff_gsm(wav)
  let native = wav_to_gsm(wav, false)
  let track = require(@format_decode.av_aiff_open(file))
  assert_eq(track.format.codec, "gsm")
  assert_eq(track.format.block_align, 33)
  assert_eq(track.sample_count, 800L)
  assert_eq(track.data_size, 165L)
  assert_eq(file.length(), track.data_offset.to_int() + 165 + 1)
  assert_eq(file[file.length() - 1], b'\x00')
  let start = track.data_offset.to_int()
  assert_eq(file[start:start + 165], native)
  assert_eq(aiff_to_wav(file), gsm_to_wav(native, 8000, false))
  let wrong_rate = acw_wav_from_samples(
    Array::makei(641, i => i - 300),
    16,
    8000,
    1,
  )
  try wav_to_aiff_g722(wrong_rate) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-16000 Hz AIFF G.722 to be rejected")
  }
  let stereo = acw_wav_from_samples(
    Array::makei(641 * 2, i => i - 300),
    16,
    8000,
    2,
  )
  try wav_to_aiff_gsm(stereo) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo AIFF GSM to be rejected")
  }
  try wav_to_aiff_g726le(stereo) catch {
    _ => ()
  } noraise {
    _ => fail("expected stereo AIFF G.726LE to be rejected")
  }
}

///|
test "MP4 ALAC track extraction to CAF" {
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("invalid ALAC fixture base64")
  }
  guard probe_media(alac) is Some(aenv) else { fail("MP4 ALAC probe none") }
  let atext = aenv.stringify()
  assert_true(atext.contains("\"codec_name\":\"alac\""))
  assert_true(atext.contains("\"sample_rate\":8000"))
  assert_true(atext.contains("\"channels\":1"))
  let caf = mp4_alac_to_caf(alac)
  assert_eq(caf_alac_to_wav(caf), mp4_alac_to_wav(alac))
  guard probe_media(caf) is Some(env) else {
    fail("extracted MP4 ALAC CAF probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":8000"))
  assert_true(text.contains("\"channels\":1"))
  let ima = @base64.decode(tiny_mov_ima4_b64) catch {
    _ => fail("invalid IMA4 fixture base64")
  }
  try mp4_alac_to_caf(ima) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MP4 ALAC extraction")
  }
  try mp4_alac_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MP4 to be rejected")
  }
  try mp4_alac_to_caf(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MP4 to be rejected")
  }
}

///|
test "MOV IMA4 track extraction to CAF" {
  let ima = @base64.decode(tiny_mov_ima4_b64) catch {
    _ => fail("invalid IMA4 fixture base64")
  }
  guard probe_media(ima) is Some(ienv) else { fail("MOV IMA4 probe none") }
  let itext = ienv.stringify()
  assert_true(itext.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(itext.contains("\"sample_rate\":8000"))
  assert_true(itext.contains("\"channels\":1"))
  let caf = mov_ima4_to_caf(ima)
  assert_eq(caf_ima4_to_wav(caf), mov_ima4_to_wav(ima))
  guard probe_media(caf) is Some(env) else {
    fail("extracted MOV IMA4 CAF probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":8000"))
  assert_true(text.contains("\"channels\":1"))
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("invalid ALAC fixture base64")
  }
  try mov_ima4_to_caf(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC MP4 to be rejected by MOV IMA4 extraction")
  }
  try mov_ima4_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_ima4_to_caf(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}

///|
test "WAV ALAC encoding to M4A" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let m4a = wav_to_m4a_alac(src16)
  guard probe_media(m4a) is Some(penv) else { fail("M4A ALAC probe none") }
  let ptext = penv.stringify()
  assert_true(ptext.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(ptext.contains("\"codec_name\":\"alac\""))
  assert_true(ptext.contains("\"sample_rate\":48000"))
  assert_true(ptext.contains("\"channels\":2"))
  assert_eq(mp4_alac_to_wav(m4a), src16)
  assert_eq(mp4_alac_to_caf(m4a), wav_to_caf_alac(src16))
  let samples24 : Array[Int32] = Array::makei(1000, i => {
    ((i * 53) % 100000) - 50000
  })
  let src24 = acw_wav_from_samples(samples24, 24, 44100, 1)
  let m4a24 = wav_to_m4a_alac(src24)
  assert_eq(
    mp4_alac_to_wav(m4a24),
    caf_alac_to_wav(wav_to_caf_alac(src24)),
  )
  try wav_to_m4a_alac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk WAV to be rejected by M4A ALAC encoder")
  }
  let bad = acw_wav_from_samples(Array::makei(100, i => i - 50), 8, 8000, 1)
  try wav_to_m4a_alac(bad) catch {
    _ => ()
  } noraise {
    _ => fail("expected 8-bit WAV to be rejected by M4A ALAC encoder")
  }
}

///|
test "CAF ALAC extraction to M4A" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf = wav_to_caf_alac(src16)
  let m4a = caf_alac_to_m4a(caf)
  guard probe_media(m4a) is Some(cenv) else { fail("CAF M4A probe none") }
  let ctext = cenv.stringify()
  assert_true(ctext.contains("\"codec_name\":\"alac\""))
  assert_true(ctext.contains("\"sample_rate\":48000"))
  assert_eq(m4a, wav_to_m4a_alac(src16))
  assert_eq(mp4_alac_to_wav(m4a), src16)
  let samples24 : Array[Int32] = Array::makei(1000, i => {
    ((i * 53) % 100000) - 50000
  })
  let src24 = acw_wav_from_samples(samples24, 24, 44100, 1)
  assert_eq(
    caf_alac_to_m4a(wav_to_caf_alac(src24)),
    wav_to_m4a_alac(src24),
  )
  let ima4_caf = wav_to_caf_ima4(src16)
  try caf_alac_to_m4a(ima4_caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by CAF ALAC extraction")
  }
  try caf_alac_to_m4a(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF to be rejected")
  }
  try caf_alac_to_m4a(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF to be rejected")
  }
}
///|
test "MP4/MOV audio track probes" {
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("invalid ALAC fixture base64")
  }
  guard probe_media(alac) is Some(env) else { fail("MP4 ALAC probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_type\":\"audio\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":8000"))
  assert_true(text.contains("\"channels\":1"))
  guard env is {
    "probe": { "format": { "duration": Number(alac_dur, ..), .. }, .. },
    ..
  } else {
    fail("MP4 ALAC probe missing duration")
  }
  assert_true((alac_dur - 0.1).abs() < 0.000001)

  let ima = @base64.decode(tiny_mov_ima4_b64) catch {
    _ => fail("invalid IMA4 fixture base64")
  }
  guard probe_media(ima) is Some(ienv) else { fail("MOV IMA4 probe none") }
  let itext = ienv.stringify()
  assert_true(itext.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(itext.contains("\"codec_type\":\"audio\""))
  assert_true(itext.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(itext.contains("\"sample_rate\":8000"))
  assert_true(itext.contains("\"channels\":1"))
  guard ienv is {
    "probe": { "format": { "duration": Number(ima_dur, ..), .. }, .. },
    ..
  } else {
    fail("MOV IMA4 probe missing duration")
  }
  assert_true((ima_dur - 0.104).abs() < 0.000001)

  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let m4a = wav_to_m4a_alac(src16)
  guard probe_media(m4a) is Some(menv) else { fail("encoded M4A probe none") }
  let mtext = menv.stringify()
  assert_true(mtext.contains("\"codec_name\":\"alac\""))
  assert_true(mtext.contains("\"sample_rate\":48000"))
  assert_true(mtext.contains("\"channels\":2"))
  guard menv is {
    "probe": { "format": { "duration": Number(mdur, ..), .. }, .. },
    ..
  } else {
    fail("encoded M4A probe missing duration")
  }
  assert_true((mdur - 0.05).abs() < 0.000001)
  let cafM4a = caf_alac_to_m4a(wav_to_caf_alac(src16))
  guard probe_media(cafM4a) is Some(cenv) else {
    fail("CAF-extracted M4A probe none")
  }
  assert_eq(cenv.stringify(), menv.stringify())

  match probe_media(alac[:32].to_owned()) {
    Some(_) => fail("expected truncated MP4 probe rejection")
    None => ()
  }
  match probe_media(ima[:32].to_owned()) {
    Some(_) => fail("expected truncated MOV probe rejection")
    None => ()
  }
  match probe_media(b"junk") {
    Some(_) => fail("expected junk probe rejection")
    None => ()
  }
  match probe_media(b"") {
    Some(_) => fail("expected empty probe rejection")
    None => ()
  }
}
///|
test "CAF IMA4 extraction to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf = wav_to_caf_ima4(src16)
  let mov = caf_ima4_to_mov(caf)
  assert_eq(mov_ima4_to_caf(mov), caf)
  assert_eq(mov_ima4_to_wav(mov), caf_ima4_to_wav(caf))
  guard probe_media(mov) is Some(env) else { fail("CAF IMA4 MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  guard env is {
    "probe": { "format": { "duration": Number(dur, ..), .. }, .. },
    ..
  } else {
    fail("CAF IMA4 MOV probe missing duration")
  }
  assert_true((dur - 2432.0 / 48000.0).abs() < 0.000001)

  let mono : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let monoWav = acw_wav_from_samples(mono, 16, 8000, 1)
  let monoCaf = wav_to_caf_ima4(monoWav)
  let monoMov = caf_ima4_to_mov(monoCaf)
  assert_eq(mov_ima4_to_caf(monoMov), monoCaf)
  assert_eq(mov_ima4_to_wav(monoMov), caf_ima4_to_wav(monoCaf))
  guard probe_media(monoMov) is Some(menv) else { fail("mono MOV probe none") }
  let mtext = menv.stringify()
  assert_true(mtext.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(mtext.contains("\"sample_rate\":8000"))
  assert_true(mtext.contains("\"channels\":1"))

  let alacCaf = wav_to_caf_alac(src16)
  try caf_ima4_to_mov(alacCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC CAF to be rejected by IMA4 MOV extraction")
  }
  try caf_ima4_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF to be rejected")
  }
  try caf_ima4_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF to be rejected")
  }
}
///|
test "WAV IMA4 encoding to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let mov = wav_to_mov_ima4(wav)
  let caf = wav_to_caf_ima4(wav)
  assert_eq(mov_ima4_to_caf(mov), caf)
  assert_eq(mov_ima4_to_wav(mov), caf_ima4_to_wav(caf))
  guard probe_media(mov) is Some(env) else { fail("WAV IMA4 MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  guard env is {
    "probe": { "format": { "duration": Number(dur, ..), .. }, .. },
    ..
  } else {
    fail("WAV IMA4 MOV probe missing duration")
  }
  assert_true((dur - 0.05).abs() < 0.000001)

  let mono : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let monoWav = acw_wav_from_samples(mono, 16, 8000, 1)
  let monoMov = wav_to_mov_ima4(monoWav)
  let monoCaf = wav_to_caf_ima4(monoWav)
  assert_eq(mov_ima4_to_caf(monoMov), monoCaf)
  assert_eq(mov_ima4_to_wav(monoMov), caf_ima4_to_wav(monoCaf))
  guard probe_media(monoMov) is Some(menv) else { fail("mono WAV IMA4 MOV probe none") }
  let mtext = menv.stringify()
  assert_true(mtext.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(mtext.contains("\"sample_rate\":8000"))
  assert_true(mtext.contains("\"channels\":1"))

  let wav24 = acw_wav_from_samples(samples, 24, 48000, 2)
  let mov24 = wav_to_mov_ima4(wav24)
  assert_eq(mov_ima4_to_wav(mov24), caf_ima4_to_wav(wav_to_caf_ima4(wav24)))

  let tri : Array[Int32] = Array::makei(300, i => i - 150)
  let triWav = acw_wav_from_samples(tri, 16, 8000, 3)
  try wav_to_mov_ima4(triWav) catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel WAV to be rejected by MOV IMA4 encoding")
  }
  try wav_to_mov_ima4(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk WAV to be rejected")
  }
  try wav_to_mov_ima4(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty WAV to be rejected")
  }
}
///|
test "MP4 ALAC extraction to M4A" {
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let m4a = mp4_alac_to_m4a(alac)
  assert_eq(mp4_alac_to_wav(m4a), mp4_alac_to_wav(alac))
  assert_eq(mp4_alac_to_caf(m4a), mp4_alac_to_caf(alac))
  guard probe_media(m4a) is Some(env) else { fail("MP4 ALAC M4A probe none") }
  let envText = env.stringify()
  assert_true(envText.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(envText.contains("\"codec_name\":\"alac\""))
  assert_true(envText.contains("\"sample_rate\":8000"))
  assert_true(envText.contains("\"channels\":1"))

  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let own = wav_to_m4a_alac(src16)
  assert_eq(mp4_alac_to_m4a(own), own)
  assert_eq(mp4_alac_to_caf(mp4_alac_to_m4a(own)), wav_to_caf_alac(src16))

  let src24 = acw_wav_from_samples(samples, 24, 48000, 2)
  let own24 = wav_to_m4a_alac(src24)
  assert_eq(mp4_alac_to_m4a(own24), own24)
  assert_eq(mp4_alac_to_wav(mp4_alac_to_m4a(own24)), mp4_alac_to_wav(own24))

  let ima4Mov = wav_to_mov_ima4(src16)
  try mp4_alac_to_m4a(ima4Mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MP4 ALAC extraction")
  }
  try mp4_alac_to_m4a(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MP4 to be rejected")
  }
  try mp4_alac_to_m4a(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MP4 to be rejected")
  }
}
///|
test "MOV PCM audio tracks decode to WAV" {
  let pcm = @base64.decode(tiny_mov_pcm_s16le_b64) catch {
    _ => fail("tiny MOV PCM s16 fixture is not base64")
  }
  let wav = mov_pcm_to_wav(pcm)
  let wave = require(@wav.pcm_wav_read(wav))
  inspect(wave.channels, content="1")
  inspect(wave.sample_rate, content="8000")
  inspect(wave.bits_per_sample, content="16")
  inspect(wave.samples.length(), content="160")

  let pcm24 = @base64.decode(tiny_mov_pcm_s24be_b64) catch {
    _ => fail("tiny MOV PCM s24 fixture is not base64")
  }
  let wav24 = mov_pcm_to_wav(pcm24)
  let wave24 = require(@wav.pcm_wav_read(wav24))
  inspect(wave24.channels, content="1")
  inspect(wave24.sample_rate, content="8000")
  inspect(wave24.bits_per_sample, content="24")
  inspect(wave24.samples.length(), content="240")

  let sowt = probe_find_bytes(pcm, b"sowt")
  assert_true(sowt >= 0)
  let twos = mov_pcm_to_wav(probe_patch(pcm, sowt, b"twos"))
  assert_eq(twos.length(), wav.length())
  let alaw = mov_pcm_to_wav(probe_patch(pcm, sowt, b"alaw"))
  assert_true(alaw.length() > wav.length())

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let src16 = acw_wav_from_samples(samples, 16, 8000, 1)
  let ima4Mov = wav_to_mov_ima4(src16)
  try mov_pcm_to_wav(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV PCM decoding")
  }
  try mov_pcm_to_wav(ima4Mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MOV PCM decoding")
  }
  try mov_pcm_to_wav(pcm[:32].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated MOV PCM to be rejected")
  }
  try mov_pcm_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV PCM to be rejected")
  }
  try mov_pcm_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV PCM to be rejected")
  }
}
///|
test "WAV PCM encoding to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let mov16 = wav_to_mov_pcm(wav16)
  assert_eq(mov_pcm_to_wav(mov16), wav16)
  guard probe_media(mov16) is Some(env) else { fail("WAV PCM MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  guard env is {
    "probe": { "format": { "duration": Number(dur, ..), .. }, .. },
    ..
  } else {
    fail("WAV PCM MOV probe missing duration")
  }
  assert_true((dur - 0.05).abs() < 0.000001)

  let wav24 = acw_wav_from_samples(samples, 24, 48000, 2)
  let mov24 = wav_to_mov_pcm(wav24)
  assert_eq(mov_pcm_to_wav(mov24), wav24)
  guard probe_media(mov24) is Some(env24) else { fail("WAV PCM MOV 24-bit probe none") }
  let text24 = env24.stringify()
  assert_true(text24.contains("\"codec_name\":\"pcm_s24be\""))
  assert_true(text24.contains("\"sample_rate\":48000"))

  let wav8 = acw_wav_from_samples(samples, 8, 48000, 2)
  let mov8 = wav_to_mov_pcm(wav8)
  assert_eq(mov_pcm_to_wav(mov8), wav8)
  guard probe_media(mov8) is Some(env8) else { fail("WAV PCM MOV 8-bit probe none") }
  assert_true(env8.stringify().contains("\"codec_name\":\"pcm_u8\""))

  let mono : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let monoWav = acw_wav_from_samples(mono, 16, 8000, 1)
  let monoMov = wav_to_mov_pcm(monoWav)
  assert_eq(mov_pcm_to_wav(monoMov), monoWav)
  guard probe_media(monoMov) is Some(menv) else { fail("mono WAV PCM MOV probe none") }
  let mtext = menv.stringify()
  assert_true(mtext.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(mtext.contains("\"sample_rate\":8000"))
  assert_true(mtext.contains("\"channels\":1"))

  let tri : Array[Int32] = Array::makei(300, i => i - 150)
  let triWav = acw_wav_from_samples(tri, 16, 8000, 3)
  try wav_to_mov_pcm(triWav) catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel WAV to be rejected by MOV PCM encoding")
  }
  try wav_to_mov_pcm(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk WAV to be rejected")
  }
  try wav_to_mov_pcm(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty WAV to be rejected")
  }
}
///|
let tiny_mov_mp3_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAOBtZGF0/+MYxAAMII69GAhMDOAnLdtx+MfkAC8Y/MYEZMBgMBkx58ocwfyhz95d+nUc0/l+nKOw/qdl+//+n/rP4gWNIBNySAAMBN8Z/+MYxAoNGJbaWBhGIpl+EIV9mZv6qqvGYBOwVBWWBp8ShqsGnxEDNYKnZYO4KurBrET8Nan5LWpWWWOhsrWWWBgoYGCBmWoi/+MYxBAMUJmgABmMYUhIoDECyBNclaaYQNVEDEVVVVdNNIlbtNNFVVV///+mmmpMQU1FMy45OS41qqqqqqqqqqqqqqqqqqqqAAACom1vb3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAACVAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAINdHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAACVAAAAAAAAAAAAAAABAQAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAACgAABFEAAQAAAAABhW1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAH0AAAAShAAAAAAAAAC1oZGxyAAAAAG1obHJzb3VuAAAAAAAAAAAAAAAADFNvdW5kSGFuZGxlcgAAATBtaW5mAAAAEHNtaGQAAAAAAAAAAAAAACxoZGxyAAAAAGRobHJ1cmwgAAAAAAAAAAAAAAAAC0RhdGFIYW5kbGVyAAAAJGRpbmYAAAAcZHJlZgAAAAAAAAABAAAADHVybCAAAAABAAAAyHN0YmwAAABcc3RzZAAAAAAAAAABAAAATC5tcDMAAAAAAAAAAQABAAAAAAAAAAEAEP/+AAAfQAAAAAACQAAAAAAAAAAAAAAAAgAAABhjaGFuAAAAAAABAAAAAAAEAAAAAAAAACBzdHRzAAAAAAAAAAIAAAACAAACQAAAAAEAAAAhAAAAHHN0c2MAAAAAAAAAAQAAAAEAAAADAAAAAQAAABRzdHN6AAAAAAAAAEgAAAADAAAAFHN0Y28AAAAAAAAAAQAAACQAAAAhdWR0YQAAABmpc3dyAA1VxExhdmY1Ny4yNC4xMDA="

///|
test "MOV MP3 audio track decodes to WAV" {
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let wav = mov_mp3_to_wav(mp3)
  let wave = require(@wav.pcm_wav_read(wav))
  inspect(wave.channels, content="1")
  inspect(wave.sample_rate, content="8000")
  inspect(wave.bits_per_sample, content="16")
  assert_true(wave.samples.length() > 0)
  guard probe_media(mp3) is Some(env) else { fail("MOV MP3 probe none") }
  assert_true(env.stringify().contains("\"codec_name\":\"mp3\""))

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let pcmMov = wav_to_mov_pcm(
    acw_wav_from_samples(samples, 16, 8000, 1),
  )
  try mov_mp3_to_wav(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV MP3 decoding")
  }
  try mov_mp3_to_wav(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV MP3 decoding")
  }
  try mov_mp3_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV MP3 to be rejected")
  }
  try mov_mp3_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV MP3 to be rejected")
  }
}
///|
test "MOV FLAC audio tracks decode to WAV" {
  let flac = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  let wav = mov_flac_to_wav(flac)
  let wave = require(@wav.pcm_wav_read(wav))
  inspect(wave.channels, content="1")
  inspect(wave.sample_rate, content="8000")
  inspect(wave.bits_per_sample, content="16")
  assert_true(wave.samples.length() > 0)
  guard probe_media(flac) is Some(env) else { fail("MOV FLAC probe none") }
  assert_true(env.stringify().contains("\"codec_name\":\"flac\""))

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let pcmMov = wav_to_mov_pcm(
    acw_wav_from_samples(samples, 16, 8000, 1),
  )
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  try mov_flac_to_wav(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV FLAC decoding")
  }
  try mov_flac_to_wav(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV FLAC decoding")
  }
  try mov_flac_to_wav(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV FLAC decoding")
  }
  try mov_flac_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV FLAC to be rejected")
  }
  try mov_flac_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV FLAC to be rejected")
  }
}
///|
let tiny_mov_gsm_b64 = "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAACltZGF00jq8KaJQTPyBmzSdUAN47a0pJK5htg35ky3WIXZEtibbAAACmm1vb3YAAABsbXZoZAAAAAAAAAAAAAAAAAAAA+gAAAAUAAEAAAEAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAIFdHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAQAAAAAAAAAUAAAAAAAAAAAAAAABAQAAAAABAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAAFAAAAAAAAQAAAAABfW1kaWEAAAAgbWRoZAAAAAAAAAAAAAAAAAAAH0AAAACgAAAAAAAAAC1oZGxyAAAAAG1obHJzb3VuAAAAAAAAAAAAAAAADFNvdW5kSGFuZGxlcgAAAShtaW5mAAAAEHNtaGQAAAAAAAAAAAAAACxoZGxyAAAAAGRobHJ1cmwgAAAAAAAAAAAAAAAAC0RhdGFIYW5kbGVyAAAAJGRpbmYAAAAcZHJlZgAAAAAAAAABAAAADHVybCAAAAABAAAAwHN0YmwAAABcc3RzZAAAAAAAAAABAAAATGFnc20AAAAAAAAAAQABAAAAAAAAAAEAEP/+AAAfQAAAAAAAoAAAAAAAAAAAAAAAAgAAABhjaGFuAAAAAAABAAAAAAAEAAAAAAAAABhzdHRzAAAAAAAAAAEAAAABAAAAoAAAABxzdHNjAAAAAAAAAAEAAAABAAAAAQAAAAEAAAAUc3RzegAAAAAAAAAhAAAAAQAAABRzdGNvAAAAAAAAAAEAAAAkAAAAIXVkdGEAAAAZqXN3cgANVcRMYXZmNTcuMjQuMTAw"

///|
test "MOV GSM audio tracks decode to WAV" {
  let gsm = @base64.decode(tiny_mov_gsm_b64) catch {
    _ => fail("tiny MOV GSM fixture is not base64")
  }
  let wav = mov_gsm_to_wav(gsm)
  let wave = require(@wav.pcm_wav_read(wav))
  inspect(wave.channels, content="1")
  inspect(wave.sample_rate, content="8000")
  inspect(wave.bits_per_sample, content="16")
  inspect(wave.samples.length(), content="320")
  guard probe_media(gsm) is Some(env) else { fail("MOV GSM probe none") }
  assert_true(env.stringify().contains("\"codec_name\":\"gsm\""))

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let pcmMov = wav_to_mov_pcm(
    acw_wav_from_samples(samples, 16, 8000, 1),
  )
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let flac = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  try mov_gsm_to_wav(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV GSM decoding")
  }
  try mov_gsm_to_wav(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV GSM decoding")
  }
  try mov_gsm_to_wav(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV GSM decoding")
  }
  try mov_gsm_to_wav(flac) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MOV to be rejected by MOV GSM decoding")
  }
  try mov_gsm_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV GSM to be rejected")
  }
  try mov_gsm_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV GSM to be rejected")
  }
}
///|
test "CAF LPCM extraction to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf16 = wav_to_caf_pcm(wav16)
  let mov16 = caf_pcm_to_mov(caf16)
  assert_eq(mov_pcm_to_wav(mov16), wav16)
  guard probe_media(mov16) is Some(env) else { fail("CAF LPCM MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  guard env is {
    "probe": { "format": { "duration": Number(dur, ..), .. }, .. },
    ..
  } else {
    fail("CAF LPCM MOV probe missing duration")
  }
  assert_true((dur - 0.05).abs() < 0.000001)

  let wav24 = acw_wav_from_samples(samples, 24, 48000, 2)
  let mov24 = caf_pcm_to_mov(wav_to_caf_pcm(wav24))
  assert_eq(mov_pcm_to_wav(mov24), wav24)
  guard probe_media(mov24) is Some(env24) else { fail("CAF LPCM MOV 24-bit probe none") }
  assert_true(env24.stringify().contains("\"codec_name\":\"pcm_s24be\""))

  let wav8 = acw_wav_from_samples(samples, 8, 48000, 2)
  let mov8 = caf_pcm_to_mov(wav_to_caf_pcm(wav8))
  assert_eq(mov_pcm_to_wav(mov8), wav8)
  guard probe_media(mov8) is Some(env8) else { fail("CAF LPCM MOV 8-bit probe none") }
  assert_true(env8.stringify().contains("\"codec_name\":\"pcm_u8\""))

  let mono : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let monoWav = acw_wav_from_samples(mono, 16, 8000, 1)
  let monoMov = caf_pcm_to_mov(wav_to_caf_pcm(monoWav))
  assert_eq(mov_pcm_to_wav(monoMov), monoWav)

  let alacCaf = wav_to_caf_alac(wav16)
  let ima4Caf = wav_to_caf_ima4(wav16)
  let tri : Array[Int32] = Array::makei(300, i => i - 150)
  let triCaf = wav_to_caf_pcm(acw_wav_from_samples(tri, 16, 8000, 3))
  try caf_pcm_to_mov(alacCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC CAF to be rejected by CAF LPCM MOV extraction")
  }
  try caf_pcm_to_mov(ima4Caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by CAF LPCM MOV extraction")
  }
  try caf_pcm_to_mov(triCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel CAF LPCM to be rejected")
  }
  try caf_pcm_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF to be rejected")
  }
  try caf_pcm_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF to be rejected")
  }
}
///|
test "AIFF-C IMA4 extraction to MOV" {
  let frames = 2304
  let samples : Array[Int32] = Array::makei(frames * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let aiff = wav_to_aiff_ima4(wav)
  let mov = aiff_ima4_to_mov(aiff)
  assert_eq(mov_ima4_to_wav(mov), aiff_to_wav(aiff))
  assert_eq(mov_ima4_to_caf(mov), wav_to_caf_ima4(wav))
  guard probe_media(mov) is Some(env) else { fail("AIFF IMA4 MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  guard env is {
    "probe": { "format": { "duration": Number(dur, ..), .. }, .. },
    ..
  } else {
    fail("AIFF IMA4 MOV probe missing duration")
  }
  assert_true((dur - 0.048).abs() < 0.000001)

  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoAiff = wav_to_aiff_ima4(monoWav)
  let monoMov = aiff_ima4_to_mov(monoAiff)
  assert_eq(mov_ima4_to_wav(monoMov), aiff_to_wav(monoAiff))
  guard probe_media(monoMov) is Some(menv) else { fail("mono AIFF IMA4 MOV probe none") }
  let mtext = menv.stringify()
  assert_true(mtext.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(mtext.contains("\"sample_rate\":8000"))
  assert_true(mtext.contains("\"channels\":1"))

  let pcmAiff = wav_to_aiff(wav)
  let adp4Aiff = wav_to_aiff_adp4(wav)
  let caf = wav_to_caf_ima4(wav)
  try aiff_ima4_to_mov(pcmAiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM AIFF to be rejected")
  }
  try aiff_ima4_to_mov(adp4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected ADP4 AIFF to be rejected")
  }
  try aiff_ima4_to_mov(caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by AIFF extraction")
  }
  try aiff_ima4_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AIFF to be rejected")
  }
  try aiff_ima4_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty AIFF to be rejected")
  }
}
///|
test "AIFF-C IMA4 extraction to CAF" {
  let frames = 2304
  let samples : Array[Int32] = Array::makei(frames * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let aiff = wav_to_aiff_ima4(wav)
  let caf = aiff_ima4_to_caf(aiff)
  assert_eq(caf, wav_to_caf_ima4(wav))
  assert_eq(caf_ima4_to_wav(caf), aiff_to_wav(aiff))
  assert_eq(caf_ima4_to_mov(caf), aiff_ima4_to_mov(aiff))
  guard probe_media(caf) is Some(env) else { fail("AIFF IMA4 CAF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))

  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoAiff = wav_to_aiff_ima4(monoWav)
  let monoCaf = aiff_ima4_to_caf(monoAiff)
  assert_eq(monoCaf, wav_to_caf_ima4(monoWav))
  assert_eq(caf_ima4_to_wav(monoCaf), aiff_to_wav(monoAiff))

  let pcmAiff = wav_to_aiff(wav)
  let adp4Aiff = wav_to_aiff_adp4(wav)
  let cafSrc = wav_to_caf_ima4(wav)
  try aiff_ima4_to_caf(pcmAiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM AIFF to be rejected")
  }
  try aiff_ima4_to_caf(adp4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected ADP4 AIFF to be rejected")
  }
  try aiff_ima4_to_caf(cafSrc) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by AIFF extraction")
  }
  try aiff_ima4_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AIFF to be rejected")
  }
  try aiff_ima4_to_caf(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty AIFF to be rejected")
  }
}
///|
test "CAF IMA4 extraction to AIFF-C" {
  let frames = 2304
  let samples : Array[Int32] = Array::makei(frames * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf = wav_to_caf_ima4(wav)
  let aiff = caf_ima4_to_aiff(caf)
  assert_eq(aiff, wav_to_aiff_ima4(wav))
  assert_eq(aiff_to_wav(aiff), caf_ima4_to_wav(caf))
  guard probe_media(aiff) is Some(env) else { fail("CAF IMA4 AIFF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))

  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoCaf = wav_to_caf_ima4(monoWav)
  let monoAiff = caf_ima4_to_aiff(monoCaf)
  assert_eq(monoAiff, wav_to_aiff_ima4(monoWav))
  assert_eq(aiff_to_wav(monoAiff), caf_ima4_to_wav(monoCaf))

  let alacCaf = wav_to_caf_alac(wav)
  let pcmCaf = wav_to_caf_pcm(wav)
  let ima4Mov = wav_to_mov_ima4(wav)
  try caf_ima4_to_aiff(alacCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC CAF to be rejected")
  }
  try caf_ima4_to_aiff(pcmCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected LPCM CAF to be rejected")
  }
  try caf_ima4_to_aiff(ima4Mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by CAF extraction")
  }
  try caf_ima4_to_aiff(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF to be rejected")
  }
  try caf_ima4_to_aiff(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF to be rejected")
  }
}
///|
test "MOV IMA4 extraction to AIFF-C" {
  let frames = 2304
  let samples : Array[Int32] = Array::makei(frames * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let mov = wav_to_mov_ima4(wav)
  let aiff = mov_ima4_to_aiff(mov)
  assert_eq(aiff, wav_to_aiff_ima4(wav))
  assert_eq(aiff_to_wav(aiff), mov_ima4_to_wav(mov))
  guard probe_media(aiff) is Some(env) else { fail("MOV IMA4 AIFF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"adpcm_ima_qt\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))

  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoMov = wav_to_mov_ima4(monoWav)
  let monoAiff = mov_ima4_to_aiff(monoMov)
  assert_eq(monoAiff, wav_to_aiff_ima4(monoWav))
  assert_eq(aiff_to_wav(monoAiff), mov_ima4_to_wav(monoMov))

  let caf = wav_to_caf_ima4(wav)
  let pcmMov = wav_to_mov_pcm(wav)
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  try mov_ima4_to_aiff(caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected")
  }
  try mov_ima4_to_aiff(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected")
  }
  try mov_ima4_to_aiff(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV IMA4 extraction")
  }
  try mov_ima4_to_aiff(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_ima4_to_aiff(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}
///|
test "MOV PCM extraction to CAF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let mov = wav_to_mov_pcm(wav)
    let caf = mov_pcm_to_caf(mov)
    assert_eq(caf_pcm_to_wav(caf), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf16 = mov_pcm_to_caf(wav_to_mov_pcm(wav16))
  guard probe_media(caf16) is Some(env) else { fail("MOV PCM CAF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))

  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoCaf = mov_pcm_to_caf(wav_to_mov_pcm(monoWav))
  assert_eq(caf_pcm_to_wav(monoCaf), monoWav)

  let ima4Mov = wav_to_mov_ima4(wav16)
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  try mov_pcm_to_caf(ima4Mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MOV PCM extraction")
  }
  try mov_pcm_to_caf(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV PCM extraction")
  }
  try mov_pcm_to_caf(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV PCM extraction")
  }
  try mov_pcm_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_pcm_to_caf(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}
///|
test "MOV FLAC extraction to native FLAC" {
  let mov = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  let native = mov_flac_to_flac(mov)
  assert_true(native.has_prefix(b"fLaC"))
  assert_eq(flac_to_wav(native), mov_flac_to_wav(mov))
  guard probe_media(native) is Some(env) else { fail("native FLAC probe none") }
  assert_true(env.stringify().contains("\"codec_name\":\"flac\""))

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let pcmMov = wav_to_mov_pcm(
    acw_wav_from_samples(samples, 16, 8000, 1),
  )
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  try mov_flac_to_flac(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV FLAC extraction")
  }
  try mov_flac_to_flac(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV FLAC extraction")
  }
  try mov_flac_to_flac(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV FLAC extraction")
  }
  try mov_flac_to_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV FLAC to be rejected")
  }
  try mov_flac_to_flac(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV FLAC to be rejected")
  }
}
///|
test "MOV MP3 extraction to raw stream" {
  let mov = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let raw = mov_mp3_to_raw(mov)
  assert_true(!raw.is_empty())
  assert_eq(mpeg_audio_to_wav(raw), mov_mp3_to_wav(mov))

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let pcmMov = wav_to_mov_pcm(
    acw_wav_from_samples(samples, 16, 8000, 1),
  )
  let flac = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  try mov_mp3_to_raw(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV MP3 extraction")
  }
  try mov_mp3_to_raw(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV MP3 extraction")
  }
  try mov_mp3_to_raw(flac) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MOV to be rejected by MOV MP3 extraction")
  }
  try mov_mp3_to_raw(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV MP3 to be rejected")
  }
  try mov_mp3_to_raw(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV MP3 to be rejected")
  }
}
///|
test "MOV GSM extraction to raw stream" {
  let mov = @base64.decode(tiny_mov_gsm_b64) catch {
    _ => fail("tiny MOV GSM fixture is not base64")
  }
  let raw = mov_gsm_to_raw(mov)
  inspect(raw.length(), content="33")
  assert_eq(gsm_to_wav(raw, 8000, false), mov_gsm_to_wav(mov))

  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let samples : Array[Int32] = Array::makei(128, i => i * 20 - 1000)
  let pcmMov = wav_to_mov_pcm(
    acw_wav_from_samples(samples, 16, 8000, 1),
  )
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let flac = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  try mov_gsm_to_raw(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV GSM extraction")
  }
  try mov_gsm_to_raw(pcmMov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV GSM extraction")
  }
  try mov_gsm_to_raw(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV GSM extraction")
  }
  try mov_gsm_to_raw(flac) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MOV to be rejected by MOV GSM extraction")
  }
  try mov_gsm_to_raw(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV GSM to be rejected")
  }
  try mov_gsm_to_raw(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV GSM to be rejected")
  }
}
///|
test "Matroska ALAC track extraction to M4A" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv = wav_to_mkv_alac(src)
  let m4a = mkv_alac_to_m4a(mkv)
  assert_eq(m4a, wav_to_m4a_alac(src))
  assert_eq(mp4_alac_to_wav(m4a), mkv_alac_to_wav(mkv))
  guard probe_media(m4a) is Some(env) else {
    fail("extracted ALAC M4A probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let samples24 : Array[Int32] = Array::makei(1000, i => {
    ((i * 53) % 100000) - 50000
  })
  let src24 = acw_wav_from_samples(samples24, 24, 44100, 1)
  let mkv24 = wav_to_mkv_alac(src24)
  let m4a24 = mkv_alac_to_m4a(mkv24)
  assert_eq(mp4_alac_to_wav(m4a24), mkv_alac_to_wav(mkv24))
  let flac_mkv = wav_to_mkv_flac(src)
  try mkv_alac_to_m4a(flac_mkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV ALAC extraction")
  }
  try mkv_alac_to_m4a(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
  try mkv_alac_to_m4a(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty Matroska input to be rejected")
  }
}
///|
test "CAF ALAC extraction to Matroska" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf = wav_to_caf_alac(src)
  let mkv = caf_alac_to_mkv(caf)
  assert_eq(mkv, wav_to_mkv_alac(src))
  assert_eq(mkv_alac_to_wav(mkv), caf_alac_to_wav(caf))
  guard probe_media(mkv) is Some(env) else {
    fail("extracted ALAC Matroska probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let samples24 : Array[Int32] = Array::makei(1000, i => {
    ((i * 53) % 100000) - 50000
  })
  let src24 = acw_wav_from_samples(samples24, 24, 44100, 1)
  let caf24 = wav_to_caf_alac(src24)
  let mkv24 = caf_alac_to_mkv(caf24)
  assert_eq(mkv_alac_to_wav(mkv24), caf_alac_to_wav(caf24))
  let ima4_caf = wav_to_caf_ima4(src)
  try caf_alac_to_mkv(ima4_caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by CAF ALAC extraction")
  }
  let pcm_caf = wav_to_caf_pcm(src)
  try caf_alac_to_mkv(pcm_caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected LPCM CAF to be rejected by CAF ALAC extraction")
  }
  try caf_alac_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed CAF input to be rejected")
  }
  try caf_alac_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF input to be rejected")
  }
}
///|
test "MP4/M4A/MOV ALAC track extraction to Matroska" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let src = acw_wav_from_samples(samples, 16, 48000, 2)
  let m4a = wav_to_m4a_alac(src)
  let mkv = mp4_alac_to_mkv(m4a)
  assert_eq(mkv, wav_to_mkv_alac(src))
  assert_eq(mkv_alac_to_wav(mkv), mp4_alac_to_wav(m4a))
  guard probe_media(mkv) is Some(env) else {
    fail("extracted ALAC Matroska probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let samples24 : Array[Int32] = Array::makei(1000, i => {
    ((i * 53) % 100000) - 50000
  })
  let src24 = acw_wav_from_samples(samples24, 24, 44100, 1)
  let m4a24 = wav_to_m4a_alac(src24)
  let mkv24 = mp4_alac_to_mkv(m4a24)
  assert_eq(mkv_alac_to_wav(mkv24), mp4_alac_to_wav(m4a24))
  let ima4_mov = wav_to_mov_ima4(src)
  try mp4_alac_to_mkv(ima4_mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MP4 ALAC extraction")
  }
  let pcm_mov = wav_to_mov_pcm(src)
  try mp4_alac_to_mkv(pcm_mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MP4 ALAC extraction")
  }
  try mp4_alac_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed MP4 input to be rejected")
  }
  try mp4_alac_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MP4 input to be rejected")
  }
}
///|
test "MOV PCM extraction to AIFF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let aiff = mov_pcm_to_aiff(wav_to_mov_pcm(wav))
    assert_eq(aiff, wav_to_aiff(wav))
    assert_eq(aiff_to_wav(aiff), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let aiff16 = mov_pcm_to_aiff(wav_to_mov_pcm(wav16))
  guard probe_media(aiff16) is Some(env) else { fail("MOV PCM AIFF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"aiff\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16be\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoAiff = mov_pcm_to_aiff(wav_to_mov_pcm(monoWav))
  assert_eq(aiff_to_wav(monoAiff), monoWav)
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<200 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(
    Bytes::from_array(f32bytes), false, 44100, 1,
  )
  let aiff32 = mov_pcm_to_aiff(wav_to_mov_pcm(wav32))
  assert_eq(aiff32, wav_to_aiff(wav32))
  assert_eq(aiff_to_wav(aiff32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<100 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(
    Bytes::from_array(f64bytes), false, 44100, 1,
  )
  let aiff64 = mov_pcm_to_aiff(wav_to_mov_pcm(wav64))
  assert_eq(aiff64, wav_to_aiff(wav64))
  assert_eq(aiff_to_wav(aiff64), wav64)
  let ima4Mov = wav_to_mov_ima4(wav16)
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  try mov_pcm_to_aiff(ima4Mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MOV PCM AIFF extraction")
  }
  try mov_pcm_to_aiff(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV PCM AIFF extraction")
  }
  try mov_pcm_to_aiff(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV PCM AIFF extraction")
  }
  try mov_pcm_to_aiff(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_pcm_to_aiff(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}
///|
test "CAF LPCM extraction to AIFF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let aiff = caf_pcm_to_aiff(wav_to_caf_pcm(wav))
    assert_eq(aiff, wav_to_aiff(wav))
    assert_eq(aiff_to_wav(aiff), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let aiff16 = caf_pcm_to_aiff(wav_to_caf_pcm(wav16))
  guard probe_media(aiff16) is Some(env) else { fail("CAF LPCM AIFF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"aiff\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16be\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoAiff = caf_pcm_to_aiff(wav_to_caf_pcm(monoWav))
  assert_eq(aiff_to_wav(monoAiff), monoWav)
  let cafF32 = @base64.decode(caf_lpcm_f32le_b64) catch {
    _ => fail("CAF LPCM f32le fixture is not base64")
  }
  let f32wav = caf_pcm_to_wav(cafF32)
  let f32aiff = caf_pcm_to_aiff(cafF32)
  assert_eq(f32aiff, wav_to_aiff(f32wav))
  assert_eq(aiff_to_wav(f32aiff), f32wav)
  let ima4Caf = wav_to_caf_ima4(wav16)
  let alacCaf = wav_to_caf_alac(wav16)
  try caf_pcm_to_aiff(ima4Caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by CAF LPCM AIFF extraction")
  }
  try caf_pcm_to_aiff(alacCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC CAF to be rejected by CAF LPCM AIFF extraction")
  }
  try caf_pcm_to_aiff(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF to be rejected")
  }
  try caf_pcm_to_aiff(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF to be rejected")
  }
}
///|
test "AIFF/AIFC PCM extraction to CAF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let caf = aiff_pcm_to_caf(wav_to_aiff(wav))
    assert_eq(caf, wav_to_caf_pcm(wav))
    assert_eq(caf_pcm_to_wav(caf), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf16 = aiff_pcm_to_caf(wav_to_aiff(wav16))
  guard probe_media(caf16) is Some(env) else { fail("AIFF PCM CAF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoCaf = aiff_pcm_to_caf(wav_to_aiff(monoWav))
  assert_eq(caf_pcm_to_wav(monoCaf), monoWav)
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let caf32 = aiff_pcm_to_caf(wav_to_aiff(wav32))
  assert_eq(caf32, wav_to_caf_pcm(wav32))
  assert_eq(caf_pcm_to_wav(caf32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let caf64 = aiff_pcm_to_caf(wav_to_aiff(wav64))
  assert_eq(caf64, wav_to_caf_pcm(wav64))
  assert_eq(caf_pcm_to_wav(caf64), wav64)
  let ima4Aiff = wav_to_aiff_ima4(wav16)
  let adp4Aiff = wav_to_aiff_adp4(wav16)
  let alawAiff = wav_to_aiff_g711(wav16, false)
  try aiff_pcm_to_caf(ima4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 AIFF-C to be rejected by AIFF PCM CAF extraction")
  }
  try aiff_pcm_to_caf(adp4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected ADP4 AIFF-C to be rejected by AIFF PCM CAF extraction")
  }
  try aiff_pcm_to_caf(alawAiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected G.711 AIFF-C to be rejected by AIFF PCM CAF extraction")
  }
  try aiff_pcm_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AIFF to be rejected")
  }
  try aiff_pcm_to_caf(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty AIFF to be rejected")
  }
}
///|
test "AIFF/AIFC PCM extraction to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let mov = aiff_pcm_to_mov(wav_to_aiff(wav))
    assert_eq(mov, wav_to_mov_pcm(wav))
    assert_eq(mov_pcm_to_wav(mov), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let mov16 = aiff_pcm_to_mov(wav_to_aiff(wav16))
  guard probe_media(mov16) is Some(env) else { fail("AIFF PCM MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let monoWav = acw_wav_from_samples(
    Array::makei(128, i => i * 20 - 1000), 16, 8000, 1,
  )
  let monoMov = aiff_pcm_to_mov(wav_to_aiff(monoWav))
  assert_eq(mov_pcm_to_wav(monoMov), monoWav)
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let mov32 = aiff_pcm_to_mov(wav_to_aiff(wav32))
  assert_eq(mov32, wav_to_mov_pcm(wav32))
  assert_eq(mov_pcm_to_wav(mov32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let mov64 = aiff_pcm_to_mov(wav_to_aiff(wav64))
  assert_eq(mov64, wav_to_mov_pcm(wav64))
  assert_eq(mov_pcm_to_wav(mov64), wav64)
  let ima4Aiff = wav_to_aiff_ima4(wav16)
  let adp4Aiff = wav_to_aiff_adp4(wav16)
  let alawAiff = wav_to_aiff_g711(wav16, false)
  try aiff_pcm_to_mov(ima4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 AIFF-C to be rejected by AIFF PCM MOV extraction")
  }
  try aiff_pcm_to_mov(adp4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected ADP4 AIFF-C to be rejected by AIFF PCM MOV extraction")
  }
  try aiff_pcm_to_mov(alawAiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected G.711 AIFF-C to be rejected by AIFF PCM MOV extraction")
  }
  try aiff_pcm_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AIFF to be rejected")
  }
  try aiff_pcm_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty AIFF to be rejected")
  }
}
///|
test "Matroska FLAC track extraction to Ogg FLAC" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 41 + 7) % 8000
    phase - 4000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv = wav_to_mkv_flac(wav)
  let ogg = mkv_flac_to_ogg_flac(mkv)
  assert_eq(ogg, flac_to_ogg_flac(mkv_flac_to_flac(mkv)))
  assert_eq(ogg_flac_to_wav(ogg), mkv_flac_to_wav(mkv))
  guard probe_media(ogg) is Some(env) else {
    fail("Matroska Ogg FLAC probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"oggflac\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let s24 = acw_wav_from_samples(
    Array::makei(1000, i => ((i * 53) % 100000) - 50000), 24, 44100, 1,
  )
  let mkv24 = wav_to_mkv_flac(s24)
  let ogg24 = mkv_flac_to_ogg_flac(mkv24)
  assert_eq(ogg_flac_to_wav(ogg24), mkv_flac_to_wav(mkv24))
  let alacMkv = wav_to_mkv_alac(wav)
  try mkv_flac_to_ogg_flac(alacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC MKV to be rejected by MKV FLAC Ogg extraction")
  }
  try mkv_flac_to_ogg_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
  try mkv_flac_to_ogg_flac(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty Matroska input to be rejected")
  }
}
///|
test "Ogg FLAC extraction to Matroska" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 41 + 7) % 8000
    phase - 4000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let native = wav_to_flac(wav)
  let ogg = flac_to_ogg_flac(native)
  let mkv = ogg_flac_to_mkv(ogg)
  assert_eq(mkv_flac_to_wav(mkv), ogg_flac_to_wav(ogg))
  assert_eq(mkv_flac_to_wav(mkv), flac_to_wav(native))
  guard probe_media(mkv) is Some(env) else {
    fail("Ogg FLAC Matroska probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let s24 = acw_wav_from_samples(
    Array::makei(1000, i => ((i * 53) % 100000) - 50000), 24, 44100, 1,
  )
  let ogg24 = flac_to_ogg_flac(wav_to_flac(s24))
  let mkv24 = ogg_flac_to_mkv(ogg24)
  assert_eq(mkv_flac_to_wav(mkv24), flac_to_wav(wav_to_flac(s24)))
  let vorbis = wav_to_ogg_vorbis(wav)
  try ogg_flac_to_mkv(vorbis) catch {
    _ => ()
  } noraise {
    _ => fail("expected Ogg Vorbis to be rejected by Ogg FLAC MKV extraction")
  }
  try ogg_flac_to_mkv(native) catch {
    _ => ()
  } noraise {
    _ => fail("expected native FLAC to be rejected by Ogg FLAC MKV extraction")
  }
  try ogg_flac_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk input to be rejected")
  }
  try ogg_flac_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty input to be rejected")
  }
}
///|
test "MOV/MP4 FLAC track extraction to Matroska" {
  let mov = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  let mkv = mov_flac_to_mkv(mov)
  assert_eq(mkv_flac_to_wav(mkv), mov_flac_to_wav(mov))
  assert_eq(mkv_flac_to_wav(mkv), flac_to_wav(mov_flac_to_flac(mov)))
  guard probe_media(mkv) is Some(env) else {
    fail("MOV FLAC Matroska probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":8000"))
  assert_true(text.contains("\"channels\":1"))
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let pcm = wav_to_mov_pcm(
    acw_wav_from_samples(Array::makei(128, i => i * 20 - 1000), 16, 8000, 1),
  )
  try mov_flac_to_mkv(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV FLAC Matroska extraction")
  }
  try mov_flac_to_mkv(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV FLAC Matroska extraction")
  }
  try mov_flac_to_mkv(pcm) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV FLAC Matroska extraction")
  }
  try mov_flac_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_flac_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}
///|
test "MOV/MP4 FLAC track extraction to Ogg FLAC" {
  let mov = @base64.decode(tiny_mov_flac_b64) catch {
    _ => fail("tiny MOV FLAC fixture is not base64")
  }
  let ogg = mov_flac_to_ogg_flac(mov)
  assert_eq(ogg, flac_to_ogg_flac(mov_flac_to_flac(mov)))
  assert_eq(ogg_flac_to_wav(ogg), mov_flac_to_wav(mov))
  guard probe_media(ogg) is Some(env) else {
    fail("MOV FLAC Ogg probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"oggflac\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":8000"))
  assert_true(text.contains("\"channels\":1"))
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let pcm = wav_to_mov_pcm(
    acw_wav_from_samples(Array::makei(128, i => i * 20 - 1000), 16, 8000, 1),
  )
  try mov_flac_to_ogg_flac(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV FLAC Ogg extraction")
  }
  try mov_flac_to_ogg_flac(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV FLAC Ogg extraction")
  }
  try mov_flac_to_ogg_flac(pcm) catch {
    _ => ()
  } noraise {
    _ => fail("expected PCM MOV to be rejected by MOV FLAC Ogg extraction")
  }
  try mov_flac_to_ogg_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_flac_to_ogg_flac(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}
///|
test "Matroska PCM track extraction to CAF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let caf = mkv_pcm_to_caf(wav_to_mkv_pcm(wav))
    assert_eq(caf, wav_to_caf_pcm(wav))
    assert_eq(caf_pcm_to_wav(caf), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let caf16 = mkv_pcm_to_caf(wav_to_mkv_pcm(wav16))
  guard probe_media(caf16) is Some(env) else { fail("MKV PCM CAF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"caf\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let caf32 = mkv_pcm_to_caf(wav_to_mkv_pcm(wav32))
  assert_eq(caf32, wav_to_caf_pcm(wav32))
  assert_eq(caf_pcm_to_wav(caf32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let caf64 = mkv_pcm_to_caf(wav_to_mkv_pcm(wav64))
  assert_eq(caf64, wav_to_caf_pcm(wav64))
  assert_eq(caf_pcm_to_wav(caf64), wav64)
  let alacMkv = wav_to_mkv_alac(wav16)
  let flacMkv = wav_to_mkv_flac(wav16)
  try mkv_pcm_to_caf(alacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC MKV to be rejected by MKV PCM CAF extraction")
  }
  try mkv_pcm_to_caf(flacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV PCM CAF extraction")
  }
  try mkv_pcm_to_caf(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk Matroska input to be rejected")
  }
  try mkv_pcm_to_caf(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty Matroska input to be rejected")
  }
}
///|
test "Matroska PCM track extraction to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let mov = mkv_pcm_to_mov(wav_to_mkv_pcm(wav))
    assert_eq(mov, wav_to_mov_pcm(wav))
    assert_eq(mov_pcm_to_wav(mov), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let mov16 = mkv_pcm_to_mov(wav_to_mkv_pcm(wav16))
  guard probe_media(mov16) is Some(env) else { fail("MKV PCM MOV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let mov32 = mkv_pcm_to_mov(wav_to_mkv_pcm(wav32))
  assert_eq(mov32, wav_to_mov_pcm(wav32))
  assert_eq(mov_pcm_to_wav(mov32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let mov64 = mkv_pcm_to_mov(wav_to_mkv_pcm(wav64))
  assert_eq(mov64, wav_to_mov_pcm(wav64))
  assert_eq(mov_pcm_to_wav(mov64), wav64)
  let alacMkv = wav_to_mkv_alac(wav16)
  let flacMkv = wav_to_mkv_flac(wav16)
  try mkv_pcm_to_mov(alacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC MKV to be rejected by MKV PCM MOV extraction")
  }
  try mkv_pcm_to_mov(flacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV PCM MOV extraction")
  }
  try mkv_pcm_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk Matroska input to be rejected")
  }
  try mkv_pcm_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty Matroska input to be rejected")
  }
}
///|
test "Matroska PCM track extraction to AIFF" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let aiff = mkv_pcm_to_aiff(wav_to_mkv_pcm(wav))
    assert_eq(aiff, wav_to_aiff(wav))
    assert_eq(aiff_to_wav(aiff), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let aiff16 = mkv_pcm_to_aiff(wav_to_mkv_pcm(wav16))
  guard probe_media(aiff16) is Some(env) else { fail("MKV PCM AIFF probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"aiff\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16be\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let aiff32 = mkv_pcm_to_aiff(wav_to_mkv_pcm(wav32))
  assert_eq(aiff32, wav_to_aiff(wav32))
  assert_eq(aiff_to_wav(aiff32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let aiff64 = mkv_pcm_to_aiff(wav_to_mkv_pcm(wav64))
  assert_eq(aiff64, wav_to_aiff(wav64))
  assert_eq(aiff_to_wav(aiff64), wav64)
  let alacMkv = wav_to_mkv_alac(wav16)
  let flacMkv = wav_to_mkv_flac(wav16)
  try mkv_pcm_to_aiff(alacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC MKV to be rejected by MKV PCM AIFF extraction")
  }
  try mkv_pcm_to_aiff(flacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV PCM AIFF extraction")
  }
  try mkv_pcm_to_aiff(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk Matroska input to be rejected")
  }
  try mkv_pcm_to_aiff(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty Matroska input to be rejected")
  }
}
///|
test "WAV and native FLAC encoding to MOV FLAC" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let native = wav_to_flac(wav)
  let mov = wav_to_mov_flac(wav)
  assert_eq(mov, flac_to_mov(native))
  assert_eq(mov_flac_to_flac(mov), native)
  assert_eq(mov_flac_to_wav(mov), flac_to_wav(native))
  guard probe_media(mov) is Some(env) else { fail("MOV FLAC probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let monoWav = acw_wav_from_samples(
    Array::makei(1000, i => ((i * 53) % 100000) - 50000), 24, 44100, 1,
  )
  let monoMov = wav_to_mov_flac(monoWav)
  assert_eq(mov_flac_to_flac(monoMov), wav_to_flac(monoWav))
  assert_eq(mov_flac_to_wav(monoMov), flac_to_wav(wav_to_flac(monoWav)))
  let oggFlac = flac_to_ogg_flac(native)
  try flac_to_mov(wav) catch {
    _ => ()
  } noraise {
    _ => fail("expected WAV to be rejected by FLAC to MOV")
  }
  try flac_to_mov(oggFlac) catch {
    _ => ()
  } noraise {
    _ => fail("expected Ogg FLAC to be rejected by FLAC to MOV")
  }
  try flac_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk FLAC to be rejected by FLAC to MOV")
  }
  try wav_to_mov_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk WAV to be rejected by WAV to MOV FLAC")
  }
  try wav_to_mov_flac(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty WAV to be rejected by WAV to MOV FLAC")
  }
}
///|
test "Ogg FLAC extraction to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let native = wav_to_flac(wav)
  let ogg = flac_to_ogg_flac(native)
  let mov = ogg_flac_to_mov(ogg)
  assert_eq(mov_flac_to_wav(mov), ogg_flac_to_wav(ogg))
  assert_eq(mov_flac_to_wav(mov), flac_to_wav(native))
  guard probe_media(mov) is Some(env) else {
    fail("Ogg FLAC MOV probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let s24 = acw_wav_from_samples(
    Array::makei(1000, i => ((i * 53) % 100000) - 50000), 24, 44100, 1,
  )
  let ogg24 = flac_to_ogg_flac(wav_to_flac(s24))
  let mov24 = ogg_flac_to_mov(ogg24)
  assert_eq(mov_flac_to_wav(mov24), flac_to_wav(wav_to_flac(s24)))
  let vorbis = wav_to_ogg_vorbis(wav)
  try ogg_flac_to_mov(vorbis) catch {
    _ => ()
  } noraise {
    _ => fail("expected Ogg Vorbis to be rejected by Ogg FLAC MOV extraction")
  }
  try ogg_flac_to_mov(native) catch {
    _ => ()
  } noraise {
    _ => fail("expected native FLAC to be rejected by Ogg FLAC MOV extraction")
  }
  try ogg_flac_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk input to be rejected")
  }
  try ogg_flac_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty input to be rejected")
  }
}
///|
test "Matroska FLAC track extraction to MOV" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 41 + 7) % 8000
    phase - 4000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv = wav_to_mkv_flac(wav)
  let mov = mkv_flac_to_mov(mkv)
  assert_eq(mov_flac_to_flac(mov), mkv_flac_to_flac(mkv))
  assert_eq(mov_flac_to_wav(mov), mkv_flac_to_wav(mkv))
  guard probe_media(mov) is Some(env) else {
    fail("Matroska FLAC MOV probe none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let s24 = acw_wav_from_samples(
    Array::makei(1000, i => ((i * 53) % 100000) - 50000), 24, 44100, 1,
  )
  let mkv24 = wav_to_mkv_flac(s24)
  let mov24 = mkv_flac_to_mov(mkv24)
  assert_eq(mov_flac_to_wav(mov24), mkv_flac_to_wav(mkv24))
  let alacMkv = wav_to_mkv_alac(wav)
  try mkv_flac_to_mov(alacMkv) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC MKV to be rejected by MKV FLAC MOV extraction")
  }
  try mkv_flac_to_mov(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
  try mkv_flac_to_mov(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty Matroska input to be rejected")
  }
}
///|
test "WAV encoding to MOV ALAC" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let mov = wav_to_mov_alac(wav)
  assert_eq(mp4_alac_to_m4a(mov), wav_to_m4a_alac(wav))
  assert_eq(mp4_alac_to_wav(mov), wav)
  guard probe_media(mov) is Some(env) else { fail("MOV ALAC probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text.contains("\"codec_name\":\"alac\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let s24 = Array::makei(1000, i => ((i * 53) % 100000) - 50000)
  let wav24 = acw_wav_from_samples(s24, 24, 44100, 1)
  let mov24 = wav_to_mov_alac(wav24)
  assert_eq(mp4_alac_to_m4a(mov24), wav_to_m4a_alac(wav24))
  assert_eq(mp4_alac_to_wav(mov24), mp4_alac_to_wav(wav_to_m4a_alac(wav24)))
  let wav8 = acw_wav_from_samples(samples, 8, 48000, 2)
  let tri = acw_wav_from_samples(Array::makei(300, i => i - 150), 16, 48000, 3)
  try wav_to_mov_alac(wav8) catch {
    _ => ()
  } noraise {
    _ => fail("expected 8-bit WAV to be rejected by MOV ALAC encoding")
  }
  try wav_to_mov_alac(tri) catch {
    _ => ()
  } noraise {
    _ => fail("expected 3-channel WAV to be rejected by MOV ALAC encoding")
  }
  try wav_to_mov_alac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk WAV to be rejected by MOV ALAC encoding")
  }
  try wav_to_mov_alac(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty WAV to be rejected by MOV ALAC encoding")
  }
}
///|
test "AIFF/AIFC PCM extraction to Matroska" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let mkv = aiff_pcm_to_mkv(wav_to_aiff(wav))
    assert_eq(mkv, wav_to_mkv_pcm(wav))
    assert_eq(mkv_pcm_to_wav(mkv), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv16 = aiff_pcm_to_mkv(wav_to_aiff(wav16))
  guard probe_media(mkv16) is Some(env) else { fail("AIFF PCM MKV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let mkv32 = aiff_pcm_to_mkv(wav_to_aiff(wav32))
  assert_eq(mkv32, wav_to_mkv_pcm(wav32))
  assert_eq(mkv_pcm_to_wav(mkv32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let mkv64 = aiff_pcm_to_mkv(wav_to_aiff(wav64))
  assert_eq(mkv64, wav_to_mkv_pcm(wav64))
  assert_eq(mkv_pcm_to_wav(mkv64), wav64)
  let ima4Aiff = wav_to_aiff_ima4(wav16)
  let adp4Aiff = wav_to_aiff_adp4(wav16)
  let alawAiff = wav_to_aiff_g711(wav16, false)
  try aiff_pcm_to_mkv(ima4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 AIFF-C to be rejected by AIFF PCM MKV extraction")
  }
  try aiff_pcm_to_mkv(adp4Aiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected ADP4 AIFF-C to be rejected by AIFF PCM MKV extraction")
  }
  try aiff_pcm_to_mkv(alawAiff) catch {
    _ => ()
  } noraise {
    _ => fail("expected G.711 AIFF-C to be rejected by AIFF PCM MKV extraction")
  }
  try aiff_pcm_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AIFF to be rejected")
  }
  try aiff_pcm_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty AIFF to be rejected")
  }
}
///|
test "CAF LPCM encoding to Matroska" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let mkv = caf_pcm_to_mkv(wav_to_caf_pcm(wav))
    assert_eq(mkv, wav_to_mkv_pcm(wav))
    assert_eq(mkv_pcm_to_wav(mkv), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv16 = caf_pcm_to_mkv(wav_to_caf_pcm(wav16))
  guard probe_media(mkv16) is Some(env) else { fail("CAF PCM MKV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let mkv32 = caf_pcm_to_mkv(wav_to_caf_pcm(wav32))
  assert_eq(mkv32, wav_to_mkv_pcm(wav32))
  assert_eq(mkv_pcm_to_wav(mkv32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let mkv64 = caf_pcm_to_mkv(wav_to_caf_pcm(wav64))
  assert_eq(mkv64, wav_to_mkv_pcm(wav64))
  assert_eq(mkv_pcm_to_wav(mkv64), wav64)
  let ima4Caf = wav_to_caf_ima4(wav16)
  let alacCaf = wav_to_caf_alac(wav16)
  try caf_pcm_to_mkv(ima4Caf) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 CAF to be rejected by CAF PCM MKV encoding")
  }
  try caf_pcm_to_mkv(alacCaf) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC CAF to be rejected by CAF PCM MKV encoding")
  }
  try caf_pcm_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk CAF to be rejected")
  }
  try caf_pcm_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty CAF to be rejected")
  }
}
///|
test "MOV PCM encoding to Matroska" {
  let samples : Array[Int32] = Array::makei(2400 * 2, i => {
    let phase = (i * 37 + 11) % 12000
    phase - 6000
  })
  for bits in [8, 16, 24, 32] {
    let wav = acw_wav_from_samples(samples, bits, 48000, 2)
    let mkv = mov_pcm_to_mkv(wav_to_mov_pcm(wav))
    assert_eq(mkv, wav_to_mkv_pcm(wav))
    assert_eq(mkv_pcm_to_wav(mkv), wav)
  }
  let wav16 = acw_wav_from_samples(samples, 16, 48000, 2)
  let mkv16 = mov_pcm_to_mkv(wav_to_mov_pcm(wav16))
  guard probe_media(mkv16) is Some(env) else { fail("MOV PCM MKV probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"sample_rate\":48000"))
  assert_true(text.contains("\"channels\":2"))
  let f32pat = b"\x00\x00\x00\x00\x00\x00\x00\x3f\x00\x00\x80\xbf\x00\x00\x80\x3f"
  let f32bytes : Array[Byte] = []
  for _ in 0..<50 {
    f32bytes.append(f32pat.to_array())
  }
  let wav32 = acw_float_wav_from_bits(Bytes::from_array(f32bytes), false, 44100, 1)
  let mkv32 = mov_pcm_to_mkv(wav_to_mov_pcm(wav32))
  assert_eq(mkv32, wav_to_mkv_pcm(wav32))
  assert_eq(mkv_pcm_to_wav(mkv32), wav32)
  let f64pat = b"\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe0\x3f\x00\x00\x00\x00\x00\x00\xf0\xbf\x00\x00\x00\x00\x00\x00\xf0\x3f"
  let f64bytes : Array[Byte] = []
  for _ in 0..<25 {
    f64bytes.append(f64pat.to_array())
  }
  let wav64 = acw_float64_wav_from_bits(Bytes::from_array(f64bytes), false, 44100, 1)
  let mkv64 = mov_pcm_to_mkv(wav_to_mov_pcm(wav64))
  assert_eq(mkv64, wav_to_mkv_pcm(wav64))
  assert_eq(mkv_pcm_to_wav(mkv64), wav64)
  let ima4Mov = wav_to_mov_ima4(wav16)
  let mp3 = @base64.decode(tiny_mov_mp3_b64) catch {
    _ => fail("tiny MOV MP3 fixture is not base64")
  }
  let alac = @base64.decode(tiny_mp4_alac_b64) catch {
    _ => fail("tiny MP4 ALAC fixture is not base64")
  }
  try mov_pcm_to_mkv(ima4Mov) catch {
    _ => ()
  } noraise {
    _ => fail("expected IMA4 MOV to be rejected by MOV PCM MKV encoding")
  }
  try mov_pcm_to_mkv(mp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected MP3 MOV to be rejected by MOV PCM MKV encoding")
  }
  try mov_pcm_to_mkv(alac) catch {
    _ => ()
  } noraise {
    _ => fail("expected ALAC M4A to be rejected by MOV PCM MKV encoding")
  }
  try mov_pcm_to_mkv(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MOV to be rejected")
  }
  try mov_pcm_to_mkv(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MOV to be rejected")
  }
}

///|
test "restricted browser PCM quantization rounds to nearest even" {
  assert_eq(wav_sample_s16(b"\x00"[:], 0, 1), -32768)
  assert_eq(wav_sample_s16(b"\x80\x00\x00"[:], 0, 3), 0)
  assert_eq(wav_sample_s16(b"\x80\x01\x00"[:], 0, 3), 2)
  assert_eq(wav_sample_s16(b"\x01\x80\x00\x00"[:], 0, 4), 1)
  assert_eq(wav_sample_s16(b"\xff\xff\x7f"[:], 0, 3), 32767)
}
///|
test "probe native FLAC exposes Vorbis comment tags" {
  let wav = test_wav(1, 8000, 16, b"\x01\x00\x02\x00\x03\x00\x04\x00")
  let flac = flac_set_tags(
    wav_to_flac(wav), [("TITLE", "Song"), ("ARTIST", "Band")],
  )
  guard probe_media(flac) is Some(envelope) else {
    fail("native FLAC probe returned none")
  }
  let text = envelope.stringify()
  assert_true(text.contains("\"format_name\":\"flac\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"tags\":{"))
  assert_true(text.contains("\"TITLE\":\"Song\""))
  assert_true(text.contains("\"ARTIST\":\"Band\""))
  let plain = wav_to_flac(wav)
  guard probe_media(plain) is Some(plain_env) else {
    fail("untagged native FLAC probe returned none")
  }
  assert_true(!plain_env.stringify().contains("\"tags\":"))
}///|
let mkv_probe_tags_b64 = "GkXfowEAAAAAAAAjQoaBAUL3gQFC8oEEQvOBCEKCiG1hdHJvc2thQoeBBEKFgQIYU4BnAQAAAAAABBQRTZt0QCxNu4tTq4QVSalmU6yB3027jFOrhBZUrmtTrIIBPE27jFOrhBJUw2dTrIIBtOwBAAAAAAAApAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAFUmpZgEAAAAAAABRKtexgw9CQHupiU1rdiBUaXRsZU2AjUxhdmY1Ny4yNC4xMDBXQY1MYXZmNTcuMjQuMTAwc6SQj9u03Xr3uQfD2XRPWBrDfkSJiEBJAAAAAAAAFlSuawEAAAAAAABsrgEAAAAAAABj14EBc8WBAZyBACK1nIN1bmSGhkFfRkxBQ4OBAuEBAAAAAAAAEZ+BAbWIQL9AAAAAAABiZIEQY6KqZkxhQ4AAACICQAJAAAAAAASVAfQA8AAAAAAAAAAAAAAAAAAAAAAAAAAAElTDZwEAAAAAAAFzc3MBAAAAAAAAv2PAAQAAAAAAAABnyAEAAAAAAAAWRaOGQVJUSVNURIeKTWt2IEFydGlzdGfIAQAAAAAAABRFo4VBTEJVTUSHiU1rdiBBbGJ1bWfIAQAAAAAAAA5Fo4REQVRFRIeEMjAyNmfIAQAAAAAAABhFo4dDT01NRU5URIeLbWt2IGNvbW1lbnRnyAEAAAAAAAAPRaOFR0VOUkVEh4RUZXN0Z8gBAAAAAAAAGkWjh0VOQ09ERVJEh41MYXZmNTcuMjQuMTAwc3MBAAAAAAAAXGPAAQAAAAAAAARjxYEBZ8gBAAAAAAAAG0Wji1RSQUNLX0VYVFJBRIeKVHJhY2tWYWx1ZWfIAQAAAAAAAB9Fo4dFTkNPREVSRIeSTGF2YzU3LjI0LjEwMSBmbGFjc3MBAAAAAAAAOmPAAQAAAAAAAARjxYEBZ8gBAAAAAAAAIkWjiERVUkFUSU9ORIeUMDA6MDA6MDAuMDUwMDAwMDAwAAAfQ7Z1AQAAAAAAANXngQCjQM+BAACA//h0CAABjyROAAAFawoyDcUPtg/NDgUKlOWZyr5sVL+vEHLfMMEs/x4AKZKJCgjFkMI5UWEwiyJrprlESQstd6YRhRIWS1fryiJEkVZDVqEwjAuF1zRhMsEYSksjEeXiiSFEpfTLKJEUIwjXMuKREURa+60iwUikxGEGSZKJCgjFkMI5UWEwiyJrprlESQstd6YRhRIWS1fryiJEkVZDVqEwjAuF1zRhMsEYSksjEeXiiSFEpfTLKJEUIwjXMuKREURa+60iwUiA5qQ="

///|
test "probe Matroska audio exposes container tags and skips track tags" {
  let data = @base64.decode(mkv_probe_tags_b64) catch {
    _ => fail("invalid Matroska tags fixture base64")
  }
  guard probe_media(data) is Some(env) else {
    fail("Matroska tags probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"ARTIST\":\"Mkv Artist\""))
  assert_true(text.contains("\"ALBUM\":\"Mkv Album\""))
  assert_true(text.contains("\"DATE\":\"2026\""))
  assert_true(text.contains("\"COMMENT\":\"mkv comment\""))
  assert_true(text.contains("\"GENRE\":\"Test\""))
  assert_true(text.contains("\"ENCODER\":\"Lavf57.24.100\""))
  assert_true(!text.contains("TRACK_EXTRA"))
  assert_true(!text.contains("Lavc57.24.101 flac"))
  assert_true(!text.contains("DURATION"))
}///|
test "mkv_add_tags appends container tags and preserves audio decode" {
  let data = @base64.decode(mkv_probe_tags_b64) catch {
    _ => fail("invalid Matroska tags fixture base64")
  }
  let out = mkv_add_tags(
    data, [("title", "New Title"), ("artist", "New Artist"), ("custom key", "value")],
  )
  let tags = mkv_read_tags(out)
  assert_eq(tags.length(), 9)
  let mut title = ""
  let mut artist = ""
  let mut custom = ""
  for pair in tags {
    match pair.0 {
      "TITLE" => title = pair.1
      "ARTIST" => artist = pair.1
      "CUSTOM_KEY" => custom = pair.1
      _ => ()
    }
  }
  assert_eq(title, "New Title")
  assert_eq(artist, "New Artist")
  assert_eq(custom, "value")
  guard probe_media(out) is Some(env) else {
    fail("Matroska tagged output probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"TITLE\":\"New Title\""))
  assert_true(text.contains("\"ARTIST\":\"New Artist\""))
  assert_true(text.contains("\"CUSTOM_KEY\":\"value\""))
  assert_true(text.contains("\"ALBUM\":\"Mkv Album\""))
  assert_eq(mkv_flac_to_wav(out), mkv_flac_to_wav(data))
  assert_eq(mkv_add_tags(data, []), data)
  try
    mkv_add_tags(b"junk", [("a", "b")])
  catch {
    _ => ()
  } noraise {
    _ => fail("expected mkv_add_tags junk rejection")
  }
  try
    mkv_read_tags(b"junk")
  catch {
    _ => ()
  } noraise {
    _ => fail("expected mkv_read_tags junk rejection")
  }
}///|
test "w64 summarylist tags write, read, probe and reject invalid input" {
  let pcm = b"\x01\x00\x02\x00\x03\x00\x04\x00"
  let wav = test_wav(2, 8000, 16, pcm)
  let w64 = wav_to_w64(wav)
  assert_eq(w64_read_tags(w64).length(), 0)
  guard probe_media(w64) is Some(plain_env) else {
    fail("untagged Wave64 probe returned none")
  }
  assert_true(!plain_env.stringify().contains("\"tags\":"))
  let tagged = w64_set_tags(w64, [
    ("title", "Song"),
    ("IART", "Artist"),
    ("album", "Album"),
    ("track", "3"),
  ])
  let tags = w64_read_tags(tagged)
  assert_eq(tags.length(), 4)
  let mut title = ""
  let mut artist = ""
  let mut album = ""
  let mut track = ""
  for pair in tags {
    match pair.0 {
      "title" => title = pair.1
      "artist" => artist = pair.1
      "album" => album = pair.1
      "track" => track = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Song")
  assert_eq(artist, "Artist")
  assert_eq(album, "Album")
  assert_eq(track, "3")
  assert_eq(w64_to_wav(tagged), w64_to_wav(w64))
  guard probe_media(tagged) is Some(env) else {
    fail("tagged Wave64 probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"w64\""))
  assert_true(text.contains("\"codec_name\":\"pcm_s16le\""))
  assert_true(text.contains("\"title\":\"Song\""))
  assert_true(text.contains("\"artist\":\"Artist\""))
  // Replacing rewrites the summarylist; an empty list removes it.
  let replaced = w64_set_tags(tagged, [("title", "New"), ("comment", "")])
  let relist = w64_read_tags(replaced)
  assert_eq(relist.length(), 1)
  assert_eq(relist[0].0, "title")
  assert_eq(relist[0].1, "New")
  assert_eq(w64_to_wav(replaced), w64_to_wav(w64))
  let cleared = w64_set_tags(replaced, [])
  assert_eq(w64_read_tags(cleared).length(), 0)
  let restored = w64_to_wav(cleared)
  let orig = w64_to_wav(w64)
  assert_eq(restored, orig)
  // WAV probe exposes RIFF INFO tags as format.tags.
  let tagged_wav = wav_set_tags(wav, [("title", "Wav Song"), ("artist", "Wav Band")])
  guard probe_media(tagged_wav) is Some(wav_env) else {
    fail("tagged WAV probe returned none")
  }
  let wav_text = wav_env.stringify()
  assert_true(wav_text.contains("\"format_name\":\"wav\""))
  assert_true(wav_text.contains("\"tags\":{"))
  assert_true(wav_text.contains("\"title\":\"Wav Song\""))
  assert_true(wav_text.contains("\"artist\":\"Wav Band\""))
  guard probe_media(wav) is Some(plain_wav_env) else {
    fail("untagged WAV probe returned none")
  }
  assert_true(!plain_wav_env.stringify().contains("\"tags\":"))
  try w64_set_tags(w64, [("bogus", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected unknown Wave64 INFO key to be rejected")
  }
  try w64_set_tags(b"junk", []) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-Wave64 input to be rejected by w64_set_tags")
  }
  try w64_read_tags(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected non-Wave64 input to be rejected by w64_read_tags")
  }
  let truncated = tagged[:tagged.length() - 4].to_owned()
  try w64_set_tags(truncated, []) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated Wave64 input to be rejected")
  }
}
///|
test "mp3 ID3v2 tags read, write, replace, clear and probe" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let raw = wav_to_mp3(wav, 128000)
  assert_eq(mp3_read_tags(raw).length(), 0)
  guard probe_media(raw) is Some(raw_env) else {
    fail("untagged raw MP3 probe returned none")
  }
  let raw_text = raw_env.stringify()
  assert_true(raw_text.contains("\"format_name\":\"mp3\""))
  assert_true(raw_text.contains("\"codec_name\":\"mp3\""))
  assert_true(raw_text.contains("\"sample_rate\":44100"))
  assert_true(raw_text.contains("\"channels\":1"))
  assert_true(!raw_text.contains("\"tags\":"))
  let tagged = mp3_set_tags(raw, [
    ("title", "Song"),
    ("artist", "Artist"),
    ("album", "Album"),
    ("album_artist", "Band"),
    ("track", "3"),
    ("date", "2026"),
    ("MY_KEY", "Custom Value"),
  ])
  assert_true(tagged.has_prefix(b"ID3"))
  let tags = mp3_read_tags(tagged)
  assert_eq(tags.length(), 7)
  let mut title = ""
  let mut artist = ""
  let mut album = ""
  let mut album_artist = ""
  let mut track = ""
  let mut date = ""
  let mut custom = ""
  for pair in tags {
    match pair.0 {
      "title" => title = pair.1
      "artist" => artist = pair.1
      "album" => album = pair.1
      "album_artist" => album_artist = pair.1
      "track" => track = pair.1
      "date" => date = pair.1
      "MY_KEY" => custom = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Song")
  assert_eq(artist, "Artist")
  assert_eq(album, "Album")
  assert_eq(album_artist, "Band")
  assert_eq(track, "3")
  assert_eq(date, "2026")
  assert_eq(custom, "Custom Value")
  assert_eq(mpeg_audio_to_wav(tagged), mpeg_audio_to_wav(raw))
  guard probe_media(tagged) is Some(env) else {
    fail("tagged raw MP3 probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mp3\""))
  assert_true(text.contains("\"codec_name\":\"mp3\""))
  assert_true(text.contains("\"title\":\"Song\""))
  assert_true(text.contains("\"artist\":\"Artist\""))
  assert_true(text.contains("\"album_artist\":\"Band\""))
  assert_true(text.contains("\"MY_KEY\":\"Custom Value\""))
  // Replacing rewrites the ID3v2 tag; an empty list strips it again.
  let replaced = mp3_set_tags(tagged, [("title", "New"), ("comment", "")])
  let relist = mp3_read_tags(replaced)
  assert_eq(relist.length(), 1)
  assert_eq(relist[0].0, "title")
  assert_eq(relist[0].1, "New")
  assert_eq(mpeg_audio_to_wav(replaced), mpeg_audio_to_wav(raw))
  let cleared = mp3_set_tags(replaced, [])
  assert_eq(mp3_read_tags(cleared).length(), 0)
  assert_true(!cleared.has_prefix(b"ID3"))
  assert_eq(cleared, raw)
  guard probe_media(cleared) is Some(cleared_env) else {
    fail("cleared raw MP3 probe returned none")
  }
  assert_true(!cleared_env.stringify().contains("\"tags\":"))
  // Invalid keys/values, truncated ID3 tags and non-MPEG payloads are rejected.
  try mp3_set_tags(raw, [("a=b", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected '=' in ID3v2 key to be rejected")
  }
  try mp3_set_tags(raw, [("title", "a\u{0}b")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected NUL in ID3v2 value to be rejected")
  }
  try mp3_set_tags(b"junk", [("title", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-MPEG input to be rejected by mp3_set_tags")
  }
  try
    mp3_read_tags(b"ID3\x04\x00\x00\x00\x00\x00\x10")
  catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated ID3v2 input to be rejected")
  }
  let id3_junk = b"ID3\x04\x00\x00\x00\x00\x00\x00junk-junk"
  try mp3_set_tags(id3_junk, [("title", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected ID3-prefixed non-MPEG payload to be rejected")
  }
}
///|
test "mkv_set_tags replaces all container and targeted tags and preserves audio" {
  let data = @base64.decode(mkv_probe_tags_b64) catch {
    _ => fail("invalid Matroska tags fixture base64")
  }
  let replaced = mkv_set_tags(
    data,
    [("title", "Final Title"), ("artist", "Final Artist"), ("custom key", "value")],
  )
  let tags = mkv_read_tags(replaced)
  assert_eq(tags.length(), 3)
  let mut title = ""
  let mut artist = ""
  let mut custom = ""
  for pair in tags {
    match pair.0 {
      "TITLE" => title = pair.1
      "ARTIST" => artist = pair.1
      "CUSTOM_KEY" => custom = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Final Title")
  assert_eq(artist, "Final Artist")
  assert_eq(custom, "value")
  guard probe_media(replaced) is Some(env) else {
    fail("replaced Matroska tags probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"flac\""))
  assert_true(text.contains("\"TITLE\":\"Final Title\""))
  assert_true(text.contains("\"ARTIST\":\"Final Artist\""))
  assert_true(text.contains("\"CUSTOM_KEY\":\"value\""))
  assert_true(!text.contains("\"ALBUM\":"))
  assert_true(!text.contains("TRACK_EXTRA"))
  assert_true(!text.contains("\"ENCODER\":"))
  assert_eq(mkv_flac_to_wav(replaced), mkv_flac_to_wav(data))
  // Setting after an append removes both Tags elements and keeps only the new one.
  let added = mkv_add_tags(data, [("title", "Added Title")])
  let after_add = mkv_set_tags(added, [("title", "After Add")])
  let after_tags = mkv_read_tags(after_add)
  assert_eq(after_tags.length(), 1)
  assert_eq(after_tags[0].0, "TITLE")
  assert_eq(after_tags[0].1, "After Add")
  assert_eq(mkv_flac_to_wav(after_add), mkv_flac_to_wav(data))
  // An empty list replaces existing Tags with an empty Tags element.
  let cleared = mkv_set_tags(replaced, [])
  assert_eq(mkv_read_tags(cleared).length(), 0)
  guard probe_media(cleared) is Some(cleared_env) else {
    fail("cleared Matroska tags probe returned none")
  }
  let cleared_text = cleared_env.stringify()
  assert_true(cleared_text.contains("\"codec_name\":\"flac\""))
  assert_true(!cleared_text.contains("\"tags\":"))
  assert_eq(mkv_flac_to_wav(cleared), mkv_flac_to_wav(data))
  // A file without Tags is unchanged by an empty set and gets one on demand.
  let wav = test_wav(1, 8000, 16, b"\x01\x00\x02\x00\x03\x00\x04\x00")
  let plain = wav_to_mkv_flac(wav)
  assert_eq(mkv_set_tags(plain, []), plain)
  let inserted = mkv_set_tags(plain, [("title", "Inserted")])
  let inserted_tags = mkv_read_tags(inserted)
  assert_eq(inserted_tags.length(), 1)
  assert_eq(inserted_tags[0].0, "TITLE")
  assert_eq(inserted_tags[0].1, "Inserted")
  assert_eq(mkv_flac_to_wav(inserted), mkv_flac_to_wav(plain))
  try mkv_set_tags(b"junk", []) catch {
    _ => ()
  } noraise {
    _ => fail("expected mkv_set_tags junk rejection")
  }
}
///|
test "wav bext metadata read, write, replace, clear and probe" {
  let pcm = b"\x01\x00\x02\x00\x03\x00\x04\x00"
  let wav = test_wav(2, 8000, 16, pcm)
  guard wav_read_bext(wav) is None else {
    fail("plain WAV unexpectedly has a bext chunk")
  }
  guard probe_media(wav) is Some(plain_env) else {
    fail("untagged WAV probe returned none")
  }
  assert_true(!plain_env.stringify().contains("\"tags\":"))
  let umid = Bytes::makei(64, i => ((i * 7 + 3) & 0xFF).to_byte())
  let umid_hex = @format_shared.wav_bext_umid_hex(umid)
  assert_eq(require(@format_shared.wav_bext_umid_from_hex(umid_hex)), umid)
  assert_eq(
    @format_shared.wav_bext_time_reference_string(1234567890123UL),
    "1234567890123",
  )
  assert_eq(
    require(
      @format_shared.wav_bext_time_reference_parse("18446744073709551615"),
    ),
    18446744073709551615UL,
  )
  let bext = @format_shared.WavBext::new(
    description="Desc",
    originator="Orig",
    originator_reference="Ref",
    origination_date="2026-12-20",
    origination_time="06:45:17",
    time_reference=1234567890123UL,
    umid=umid,
    coding_history="A=PCM\r\n",
  )
  let tagged = wav_set_bext(wav, Some(bext))
  let read = match wav_read_bext(tagged) {
    Some(b) => b
    None => fail("wav_read_bext returned none after write")
  }
  assert_eq(read.description, "Desc")
  assert_eq(read.originator, "Orig")
  assert_eq(read.originator_reference, "Ref")
  assert_eq(read.origination_date, "2026-12-20")
  assert_eq(read.origination_time, "06:45:17")
  assert_eq(read.time_reference, 1234567890123UL)
  assert_eq(read.umid, umid)
  assert_eq(read.coding_history, "A=PCM\r\n")
  assert_eq(require(@wav.pcm_wav_read(tagged)).samples.to_owned(), pcm)
  let json_text = wav_bext_json(read).stringify()
  assert_true(json_text.contains("\"time_reference\":\"1234567890123\""))
  assert_true(json_text.contains("\"umid\":\"\{umid_hex}\""))
  guard probe_media(tagged) is Some(env) else {
    fail("bext WAV probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"comment\":\"Desc\""))
  assert_true(text.contains("\"encoded_by\":\"Orig\""))
  assert_true(text.contains("\"originator_reference\":\"Ref\""))
  assert_true(text.contains("\"date\":\"2026-12-20\""))
  assert_true(text.contains("\"creation_time\":\"06:45:17\""))
  assert_true(text.contains("\"time_reference\":\"1234567890123\""))
  assert_true(text.contains("\"umid\":\"\{umid_hex}\""))
  assert_true(text.contains("\"coding_history\":\"A=PCM\\r\\n\""))
  // INFO tags stay alongside the bext fields; bext wins on duplicate generic
  // keys because it is appended after the INFO pairs.
  let merged = wav_set_tags(tagged, [("title", "T"), ("comment", "InfoComment")])
  guard probe_media(merged) is Some(merged_env) else {
    fail("merged WAV probe returned none")
  }
  let merged_text = merged_env.stringify()
  assert_true(merged_text.contains("\"title\":\"T\""))
  assert_true(merged_text.contains("\"comment\":\"Desc\""))
  let replaced = wav_set_bext(
    tagged, Some(@format_shared.WavBext::new(description="Only")),
  )
  let read2 = match wav_read_bext(replaced) {
    Some(b) => b
    None => fail("wav_read_bext returned none after replace")
  }
  assert_eq(read2.description, "Only")
  assert_eq(read2.originator, "")
  assert_eq(read2.time_reference, 0UL)
  let cleared = wav_set_bext(replaced, None)
  guard wav_read_bext(cleared) is None else {
    fail("cleared WAV still has a bext chunk")
  }
  assert_eq(cleared, wav)
  assert_eq(require(@wav.pcm_wav_read(cleared)).samples.to_owned(), pcm)
  let strings = wav_set_bext_strings(
    wav, "S", "O", "R", "D", "T", "18446744073709551615", "0x0102", "H",
  )
  let read3 = match wav_read_bext(strings) {
    Some(b) => b
    None => fail("wav_read_bext returned none after string helper")
  }
  assert_eq(read3.time_reference, 18446744073709551615UL)
  assert_eq(read3.umid.length(), 64)
  assert_eq(read3.umid[0], b'\x01')
  assert_eq(read3.umid[1], b'\x02')
  assert_eq(read3.umid[2], b'\x00')
  let short_hex = @format_shared.wav_bext_umid_hex(read3.umid)
  assert_true(short_hex.has_prefix("0x0102"))
  assert_eq(short_hex.length(), 66)
  try wav_set_bext_strings(wav, "", "", "", "", "", "abc", "", "") catch {
    _ => ()
  } noraise {
    _ => fail("expected non-decimal time_reference to be rejected")
  }
  try
    wav_set_bext_strings(
      wav, "", "", "", "", "", "18446744073709551616", "", "",
    ) catch {
    _ => ()
  } noraise {
    _ => fail("expected out-of-range time_reference to be rejected")
  }
  try wav_set_bext_strings(wav, "", "", "", "", "", "0", "0x1", "") catch {
    _ => ()
  } noraise {
    _ => fail("expected odd-length UMID hex to be rejected")
  }
  try wav_set_bext_strings(wav, "", "", "", "", "", "0", "0xzz", "") catch {
    _ => ()
  } noraise {
    _ => fail("expected non-hex UMID to be rejected")
  }
  try wav_read_bext(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected non-RIFF input to be rejected by wav_read_bext")
  }
  try wav_set_bext(b"junk", None) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-RIFF input to be rejected by wav_set_bext")
  }
}///|
test "mp3 ID3v1 tags read, write, replace, clear and probe" {
  let samples : Array[Int32] = []
  for i in 0..<3000 {
    samples.push(((i * 97 + 3) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 44100, 1)
  let raw = wav_to_mp3(wav, 128000)
  assert_eq(mp3_read_id3v1(raw).length(), 0)
  let tagged = mp3_set_id3v1(raw, [
    ("title", "Title"),
    ("artist", "Artist"),
    ("album", "Album"),
    ("date", "1999-05-06"),
    ("comment", "Comment"),
    ("track", "7"),
    ("genre", "Jazz"),
  ])
  assert_eq(tagged.length(), raw.length() + 128)
  let tail = tagged.length() - 128
  assert_true(tagged[tail] == b'T' && tagged[tail + 1] == b'A' &&
    tagged[tail + 2] == b'G')
  let tags = mp3_read_id3v1(tagged)
  assert_eq(tags.length(), 7)
  let mut title = ""
  let mut artist = ""
  let mut album = ""
  let mut date = ""
  let mut comment = ""
  let mut track = ""
  let mut genre = ""
  for pair in tags {
    match pair.0 {
      "title" => title = pair.1
      "artist" => artist = pair.1
      "album" => album = pair.1
      "date" => date = pair.1
      "comment" => comment = pair.1
      "track" => track = pair.1
      "genre" => genre = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Title")
  assert_eq(artist, "Artist")
  assert_eq(album, "Album")
  assert_eq(date, "1999")
  assert_eq(comment, "Comment")
  assert_eq(track, "7")
  assert_eq(genre, "Jazz")
  // Without an ID3v2 tag mp3_read_tags and probe fall back to ID3v1.
  let fallback = mp3_read_tags(tagged)
  assert_eq(fallback.length(), 7)
  guard probe_media(tagged) is Some(env) else {
    fail("ID3v1-tagged MP3 probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"mp3\""))
  assert_true(text.contains("\"title\":\"Title\""))
  assert_true(text.contains("\"artist\":\"Artist\""))
  assert_true(text.contains("\"date\":\"1999\""))
  assert_true(text.contains("\"track\":\"7\""))
  assert_true(text.contains("\"genre\":\"Jazz\""))
  assert_eq(mpeg_audio_to_wav(tagged), mpeg_audio_to_wav(raw))
  // With both tags ID3v2 wins for mp3_read_tags/probe while the explicit
  // ID3v1 reader still sees the trailer.
  let both = mp3_set_tags(tagged, [("title", "V2 Title")])
  let v2_tags = mp3_read_tags(both)
  assert_eq(v2_tags.length(), 1)
  assert_eq(v2_tags[0].0, "title")
  assert_eq(v2_tags[0].1, "V2 Title")
  let v1_both = mp3_read_id3v1(both)
  assert_eq(v1_both.length(), 7)
  guard probe_media(both) is Some(both_env) else {
    fail("dual-tagged MP3 probe returned none")
  }
  let both_text = both_env.stringify()
  assert_true(both_text.contains("\"title\":\"V2 Title\""))
  assert_true(!both_text.contains("\"title\":\"Title\""))
  // Replacing and clearing the ID3v1 trailer preserves the ID3v2 tag/audio.
  let replaced = mp3_set_id3v1(both, [
    ("title", "New V1"),
    ("genre", "Rock"),
    ("date", "2026"),
  ])
  let rtags = mp3_read_id3v1(replaced)
  assert_eq(rtags.length(), 3)
  let mut r_title = ""
  let mut r_genre = ""
  let mut r_date = ""
  for pair in rtags {
    match pair.0 {
      "title" => r_title = pair.1
      "genre" => r_genre = pair.1
      "date" => r_date = pair.1
      _ => ()
    }
  }
  assert_eq(r_title, "New V1")
  assert_eq(r_genre, "Rock")
  assert_eq(r_date, "2026")
  assert_eq(replaced.length(), both.length() - 128 + 128)
  assert_eq(mp3_read_tags(replaced).length(), 1)
  let cleared = mp3_set_id3v1(both, [])
  assert_eq(cleared, mp3_set_tags(raw, [("title", "V2 Title")]))
  assert_eq(mp3_read_id3v1(cleared).length(), 0)
  assert_eq(mp3_read_tags(cleared).length(), 1)
  // Unknown keys have no ID3v1 field and remove the trailer.
  assert_eq(mp3_set_id3v1(tagged, [("MY_KEY", "x")]), raw)
  // Clearing ID3v2 on a dual-tagged file exposes the ID3v1 fallback.
  let cleared_v2 = mp3_set_tags(both, [])
  assert_eq(mp3_read_id3v1(cleared_v2).length(), 7)
  assert_eq(mp3_read_tags(cleared_v2).length(), 7)
  // Trailing spaces are trimmed on read, long fields truncated to 30/4
  // bytes, unknown genres stay 0xFF and are not reported.
  let weird = mp3_set_id3v1(raw, [
    ("title", "Trail   "),
    ("artist", "0123456789012345678901234567890123456789"),
    ("comment", "0123456789012345678901234567"),
    ("genre", "NotAGenre"),
  ])
  let wtags = mp3_read_id3v1(weird)
  assert_eq(wtags.length(), 3)
  let mut w_title = ""
  let mut w_artist = ""
  let mut w_comment = ""
  for pair in wtags {
    match pair.0 {
      "title" => w_title = pair.1
      "artist" => w_artist = pair.1
      "comment" => w_comment = pair.1
      _ => ()
    }
  }
  assert_eq(w_title, "Trail")
  assert_eq(w_artist, "012345678901234567890123456789")
  assert_eq(w_comment, "0123456789012345678901234567")
  assert_eq(weird[weird.length() - 1].to_int(), 0xFF)
  // Native ID3v2 frame ids are accepted as aliases, and genre 191 round-trips.
  let native = mp3_set_id3v1(raw, [
    ("TIT2", "Native"),
    ("TPE1", "Native Artist"),
    ("TYER", "2001"),
    ("TRCK", "12"),
    ("TCON", "Psybient"),
  ])
  assert_eq(native[native.length() - 1].to_int(), 191)
  let ntags = mp3_read_id3v1(native)
  assert_eq(ntags.length(), 5)
  assert_eq(ntags[0].1, "Native")
  assert_eq(ntags[1].1, "Native Artist")
  assert_eq(ntags[2].1, "2001")
  assert_eq(ntags[3].1, "12")
  assert_eq(ntags[4].1, "Psybient")
  // Invalid input and keys are rejected.
  try mp3_set_id3v1(b"junk", [("title", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-MPEG input to be rejected by mp3_set_id3v1")
  }
  try mp3_set_id3v1(raw, [("a=b", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected '=' in ID3v1 key to be rejected")
  }
  try mp3_set_id3v1(raw, [("title", "a\u{0}b")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected NUL in ID3v1 value to be rejected")
  }
}
///|
test "wavpack APEv2 tags read, write, replace, clear, probe and reject invalid input" {
  let samples : Array[Int32] = []
  for i in 0..<600 {
    samples.push(((i * 131 + 7) % 16000) - 8000)
  }
  let wav = acw_wav_from_samples(samples, 16, 8000, 1)
  let wv = wav_to_wavpack(wav)
  assert_eq(wavpack_read_tags(wv).length(), 0)
  guard probe_media(wv) is Some(plain_env) else {
    fail("untagged WavPack probe returned none")
  }
  let plain_text = plain_env.stringify()
  assert_true(plain_text.contains("\"format_name\":\"wv\""))
  assert_true(!plain_text.contains("\"tags\":"))
  let tagged = wavpack_set_tags(wv, [
    ("Title", "Song"),
    ("Artist", "Artist"),
    ("Comment", "välue"),
  ])
  let tags = wavpack_read_tags(tagged)
  assert_eq(tags.length(), 3)
  assert_eq(tags[0].0, "Title")
  assert_eq(tags[0].1, "Song")
  assert_eq(tags[1].0, "Artist")
  assert_eq(tags[1].1, "Artist")
  assert_eq(tags[2].0, "Comment")
  assert_eq(tags[2].1, "välue")
  assert_eq(wavpack_to_wav(tagged), wavpack_to_wav(wv))
  guard probe_media(tagged) is Some(env) else {
    fail("tagged WavPack probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"tags\":{"))
  assert_true(text.contains("\"Title\":\"Song\""))
  assert_true(text.contains("\"Comment\":\"välue\""))
  // Replace skips empty values; clearing removes the tag and restores bytes.
  let replaced = wavpack_set_tags(tagged, [
    ("Title", "New"),
    ("Artist", ""),
  ])
  let relist = wavpack_read_tags(replaced)
  assert_eq(relist.length(), 1)
  assert_eq(relist[0].0, "Title")
  assert_eq(relist[0].1, "New")
  assert_eq(wavpack_to_wav(replaced), wavpack_to_wav(wv))
  let cleared = wavpack_set_tags(replaced, [])
  assert_eq(wavpack_read_tags(cleared).length(), 0)
  assert_eq(cleared, wv)
  // Encoding with tags matches encoding then tagging; an empty list is untagged.
  let direct = wav_to_wavpack_tagged(wav, [("Title", "Song"), ("Artist", "Artist"), ("Comment", "välue")])
  assert_eq(direct, tagged)
  assert_eq(wav_to_wavpack_tagged(wav, []), wv)
  // A trailing ID3v1 tag is preserved between the audio and the APEv2 tag.
  let id3v1 : Array[Byte] = []
  for c in "TAG" {
    id3v1.push(c.to_int().to_byte())
  }
  for _ in 0..<125 {
    id3v1.push(b'\x00')
  }
  let with_v1 : Array[Byte] = []
  for b in wv {
    with_v1.push(b)
  }
  for b in id3v1 {
    with_v1.push(b)
  }
  let wv_v1 = Bytes::from_array(with_v1)
  let tagged_v1 = wavpack_set_tags(wv_v1, [("Title", "V1")])
  assert_eq(wavpack_read_tags(tagged_v1).length(), 1)
  assert_eq(wavpack_to_wav(tagged_v1), wavpack_to_wav(wv))
  let base = wv.length()
  assert_eq(tagged_v1[base].to_int(), 'T'.to_int())
  assert_eq(tagged_v1[base + 1].to_int(), 'A'.to_int())
  assert_eq(tagged_v1[base + 2].to_int(), 'G'.to_int())
  // Invalid keys, values and non-WavPack input are rejected.
  try wavpack_set_tags(wv, [("bad key\u{7f}", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-printable APEv2 key to be rejected")
  }
  try wavpack_set_tags(wv, [("bad=key", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected '=' in APEv2 key to be rejected")
  }
  try wavpack_set_tags(wv, [("", "x")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected empty APEv2 key to be rejected")
  }
  try wavpack_set_tags(wv, [("title", "a\u{0}b")]) catch {
    _ => ()
  } noraise {
    _ => fail("expected NUL in APEv2 value to be rejected")
  }
  try wavpack_set_tags(b"junk", []) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-WavPack input to be rejected by wavpack_set_tags")
  }
  try wavpack_read_tags(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected non-WavPack input to be rejected by wavpack_read_tags")
  }
  try wavpack_set_tags(wv[:wv.length() - 4].to_owned(), []) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated WavPack input to be rejected")
  }
}

///|
test "probe WSD exposes playback_time and text metadata tags" {
  let out : Array[Byte] = Array::make(0x800 + 64, b'\x00')
  let put = fn(pos : Int32, text : String) {
    for i in 0..<text.length() {
      out[pos + i] = text[i].to_int().to_byte()
    }
  }
  put(0, "1bit")
  out[8] = b'\x10'
  out[20] = b'\x00'
  out[21] = b'\x00'
  out[22] = b'\x00'
  out[23] = b'\x80'
  out[24] = b'\x00'
  out[25] = b'\x00'
  out[26] = b'\x08'
  out[27] = b'\x00'
  out[32] = b'\x00'
  out[33] = b'\x02'
  out[34] = b'\x01'
  out[35] = b'\x00'
  out[36] = b'\x01'
  out[37] = b'\x58'
  out[38] = b'\x90'
  out[39] = b'\x00'
  out[44] = b'\x02'
  put(0x80, "My Title")
  put(0x80 + 128 * 3, "My Artist")
  for i in 0..<64 {
    out[0x800 + i] = ((i * 37) & 0xff).to_byte()
  }
  let wsd = Bytes::from_array(out)
  guard probe_media(wsd) is Some(env) else {
    fail("WSD probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"wsd\""))
  assert_true(text.contains("\"codec_name\":\"dsd_msbf\""))
  assert_true(text.contains("\"playback_time\":\"00:01:02:00\""))
  assert_true(text.contains("\"title\":\"My Title\""))
  assert_true(text.contains("\"artist\":\"My Artist\""))
}

///|
test "Matroska WMA v1/v2 A_MS/ACM mux, probe and decode" {
  let samples : Array[Int32] = Array::makei(8192 * 2, i => ((i * 37) % 2000) - 1000)
  let wav = acw_wav_from_samples(samples, 16, 44100, 2)
  for version in [1, 2] {
    let xwma = wav_to_wma(wav, version, 128000)
    let mkv = xwma_to_mkv(xwma)
    assert_true(mkv.has_prefix(b"\x1A\x45\xDF\xA3"))
    assert_eq(mkv, wav_to_mkv_wma(wav, version, 128000))
    assert_eq(mkv_wma_to_wav(mkv), xwma_to_wav(xwma))
    guard probe_media(mkv) is Some(env) else {
      fail("Matroska WMA probe returned none")
    }
    let text = env.stringify()
    assert_true(text.contains("\"format_name\":\"matroska,webm\""))
    assert_true(
      text.contains(
        if version == 1 {
          "\"codec_name\":\"wmav1\""
        } else {
          "\"codec_name\":\"wmav2\""
        },
      ),
    )
    assert_true(text.contains("\"sample_rate\":44100"))
    assert_true(text.contains("\"channels\":2"))
  }
  try
    mkv_wma_to_wav(b"junk")
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_wma_to_wav accepted junk")
  }
  try
    wav_to_mkv_wma(wav, 3, 128000)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_wma accepted version 3")
  }
}

///|
test "Matroska A_MS/ACM G.711 and MS ADPCM mux, probe and decode" {
  let samples : Array[Int32] = Array::makei(8192, i => ((i * 37) % 2000) - 1000)
  let wav = acw_wav_from_samples(samples, 16, 8000, 1)
  let alaw_mkv = wav_to_mkv_alaw(wav)
  let mulaw_mkv = wav_to_mkv_mulaw(wav)
  assert_true(alaw_mkv.has_prefix(b"\x1A\x45\xDF\xA3"))
  assert_true(mulaw_mkv.has_prefix(b"\x1A\x45\xDF\xA3"))
  assert_eq(
    mkv_alaw_to_wav(alaw_mkv),
    alaw_to_wav(wav_to_alaw(wav), 1, 8000),
  )
  assert_eq(
    mkv_mulaw_to_wav(mulaw_mkv),
    mulaw_to_wav(wav_to_mulaw(wav), 1, 8000),
  )
  for (mkv, codec) in [(alaw_mkv, "pcm_alaw"), (mulaw_mkv, "pcm_mulaw")] {
    guard probe_media(mkv) is Some(env) else {
      fail("Matroska G.711 probe returned none")
    }
    let text = env.stringify()
    assert_true(text.contains("\"format_name\":\"matroska,webm\""))
    assert_true(text.contains("\"codec_name\":\"\{codec}\""))
    assert_true(text.contains("\"sample_rate\":8000"))
    assert_true(text.contains("\"channels\":1"))
  }
  let adpcm_mkv = wav_to_mkv_adpcm_ms(wav, 1024)
  guard probe_media(adpcm_mkv) is Some(env) else {
    fail("Matroska MS ADPCM probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"adpcm_ms\""))
  assert_true(text.contains("\"sample_rate\":8000"))
  let decoded = mkv_adpcm_ms_to_wav(adpcm_mkv)
  guard @wav.pcm_wav_read(decoded) is Ok(wave) else {
    fail("Matroska MS ADPCM decode is not PCM WAV")
  }
  assert_eq(wave.channels, 1)
  assert_eq(wave.sample_rate, 8000)
  assert_eq(wave.bits_per_sample, 16)
  assert_eq(wave.samples.length() / 2, 5 * 2036)
  try
    mkv_alaw_to_wav(b"junk")
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_alaw_to_wav accepted junk")
  }
  try
    mkv_mulaw_to_wav(alaw_mkv)
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_mulaw_to_wav accepted an A-law track")
  }
  try
    mkv_adpcm_ms_to_wav(mulaw_mkv)
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_adpcm_ms_to_wav accepted a mu-law track")
  }
  try
    wav_to_mkv_adpcm_ms(wav, 24)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_adpcm_ms accepted block size 24")
  }
}

///|
test "Matroska A_MS/ACM G.722, G.726, GSM and IMA ADPCM mux, probe and decode" {
  let samples8 : Array[Int32] = Array::makei(8192, i => ((i * 37) % 2000) - 1000)
  let samples16 : Array[Int32] = Array::makei(4096, i => ((i * 53) % 2000) - 1000)
  let wav8 = acw_wav_from_samples(samples8, 16, 8000, 1)
  let wav16 = acw_wav_from_samples(samples16, 16, 16000, 1)
  let g722_mkv = wav_to_mkv_g722(wav16)
  assert_true(g722_mkv.has_prefix(b"\x1A\x45\xDF\xA3"))
  assert_eq(mkv_g722_to_wav(g722_mkv), g722_to_wav(wav_to_g722(wav16)))
  mkv_test_probe_check(g722_mkv, "adpcm_g722", 16000, 1)
  let g726_mkvs : Array[Bytes] = []
  for bits in [2, 3, 4, 5] {
    let mkv = wav_to_mkv_g726(wav8, bits)
    assert_eq(
      mkv_g726_to_wav(mkv),
      g726_to_wav(wav_to_g726(wav8, bits, false), bits, 8000, false),
    )
    mkv_test_probe_check(mkv, "adpcm_g726", 8000, 1)
    g726_mkvs.push(mkv)
  }
  let gsm_mkv = wav_to_mkv_gsm(wav8)
  assert_eq(mkv_gsm_to_wav(gsm_mkv), gsm_to_wav(wav_to_gsm(wav8, true), 8000, true))
  mkv_test_probe_check(gsm_mkv, "gsm_ms", 8000, 1)
  let ima_mkv = wav_to_mkv_adpcm_ima(wav8, 1024)
  mkv_test_probe_check(ima_mkv, "adpcm_ima_wav", 8000, 1)
  let ima_dec = mkv_adpcm_ima_to_wav(ima_mkv)
  guard @wav.pcm_wav_read(ima_dec) is Ok(wave) else {
    fail("Matroska IMA ADPCM decode is not PCM WAV")
  }
  assert_eq(wave.channels, 1)
  assert_eq(wave.sample_rate, 8000)
  assert_eq(wave.bits_per_sample, 16)
  assert_eq(wave.samples.length() / 2, 5 * 2041)
  let ima_ref = adpcm_wav_to_wav(wav_to_adpcm_wav(wav8, "adpcm_ima_wav", 1024))
  guard @wav.pcm_wav_read(ima_ref) is Ok(ref_wave) else {
    fail("IMA ADPCM WAV decode failed")
  }
  for i in 0..<(ref_wave.samples.length() / 2) {
    assert_eq(wave.samples[i * 2], ref_wave.samples[i * 2])
    assert_eq(wave.samples[i * 2 + 1], ref_wave.samples[i * 2 + 1])
  }
  try
    mkv_g722_to_wav(g726_mkvs[0])
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_g722_to_wav accepted a G.726 track")
  }
  try
    mkv_g726_to_wav(gsm_mkv)
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_g726_to_wav accepted a GSM track")
  }
  try
    mkv_gsm_to_wav(ima_mkv)
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_gsm_to_wav accepted an IMA ADPCM track")
  }
  try
    mkv_adpcm_ima_to_wav(g722_mkv)
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_adpcm_ima_to_wav accepted a G.722 track")
  }
  try
    wav_to_mkv_g726(wav8, 6)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_g726 accepted bits 6")
  }
  try
    wav_to_mkv_g722(wav8)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_g722 accepted an 8 kHz WAV")
  }
  try
    wav_to_mkv_adpcm_ima(wav8, 24)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_adpcm_ima accepted block size 24")
  }
}

///|
fn mkv_test_probe_check(
  mkv : Bytes,
  codec : String,
  rate : Int32,
  channels : Int32,
) -> Unit raise {
  guard probe_media(mkv) is Some(env) else {
    fail("Matroska telephony probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"\{codec}\""))
  assert_true(text.contains("\"sample_rate\":\{rate}"))
  assert_true(text.contains("\"channels\":\{channels}"))
}

///|
test "Matroska A_MS/ACM generic ADPCM variants mux, probe and decode" {
  let mono_samples : Array[Int32] = Array::makei(8192, i => ((i * 37) % 2000) - 1000)
  let wav_mono = acw_wav_from_samples(mono_samples, 16, 8000, 1)
  let stereo_samples : Array[Int32] = Array::makei(4096 * 2, i => ((i * 53) % 2000) - 1000)
  let wav_stereo = acw_wav_from_samples(stereo_samples, 16, 8000, 2)
  for (codec, probe_name) in [
    ("adpcm_yamaha", "adpcm_yamaha"),
    ("adpcm_ima_oki", "adpcm_ima_oki"),
    ("adpcm_ct", "adpcm_ct"),
    ("adpcm_ima_dk4", "adpcm_ima_dk4"),
  ] {
    let mkv = wav_to_mkv_adpcm(wav_mono, codec, 1024)
    assert_true(mkv.has_prefix(b"\x1A\x45\xDF\xA3"))
    mkv_test_probe_check(mkv, probe_name, 8000, 1)
    let decoded = mkv_adpcm_to_wav(mkv)
    let reference = adpcm_wav_to_wav(wav_to_adpcm_wav(wav_mono, codec, 1024))
    guard @wav.pcm_wav_read(decoded) is Ok(wave) else {
      fail("Matroska ADPCM decode is not PCM WAV")
    }
    guard @wav.pcm_wav_read(reference) is Ok(base) else {
      fail("ADPCM WAV decode failed")
    }
    assert_eq(wave.channels, 1)
    assert_eq(wave.sample_rate, 8000)
    assert_true(wave.samples.length() >= base.samples.length())
    for i in 0..<base.samples.length() {
      assert_eq(wave.samples[i], base.samples[i])
    }
  }
  assert_eq(
    wav_to_mkv_adpcm(wav_mono, "adpcm_ms", 1024),
    wav_to_mkv_adpcm_ms(wav_mono, 1024),
  )
  assert_eq(
    wav_to_mkv_adpcm(wav_mono, "adpcm_ima_wav", 1024),
    wav_to_mkv_adpcm_ima(wav_mono, 1024),
  )
  let dk3_mkv = wav_to_mkv_adpcm(wav_stereo, "adpcm_ima_dk3", 1024)
  mkv_test_probe_check(dk3_mkv, "adpcm_ima_dk3", 8000, 2)
  let dk3_dec = mkv_adpcm_to_wav(dk3_mkv)
  let dk3_ref = adpcm_wav_to_wav(
    wav_to_adpcm_wav(wav_stereo, "adpcm_ima_dk3", 1024),
  )
  guard @wav.pcm_wav_read(dk3_dec) is Ok(wave3) else {
    fail("Matroska DK3 decode is not PCM WAV")
  }
  guard @wav.pcm_wav_read(dk3_ref) is Ok(ref3) else {
    fail("DK3 WAV decode failed")
  }
  assert_eq(wave3.channels, 2)
  assert_eq(wave3.sample_rate, 8000)
  assert_true(wave3.samples.length() >= ref3.samples.length())
  for i in 0..<ref3.samples.length() {
    assert_eq(wave3.samples[i], ref3.samples[i])
  }
  let gsm_mkv = wav_to_mkv_gsm(wav_mono)
  try
    mkv_adpcm_to_wav(gsm_mkv)
  catch {
    _ => ()
  } noraise {
    _ => fail("mkv_adpcm_to_wav accepted a GSM track")
  }
  try
    wav_to_mkv_adpcm(wav_mono, "adpcm_ima_dk3", 1024)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_adpcm accepted mono DK3")
  }
  try
    wav_to_mkv_adpcm(wav_mono, "adpcm_bogus", 1024)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_adpcm accepted an unknown codec")
  }
  try
    wav_to_mkv_adpcm(wav_mono, "adpcm_yamaha", 24)
  catch {
    _ => ()
  } noraise {
    _ => fail("wav_to_mkv_adpcm accepted block size 24")
  }
}
///|
fn awt51_contains(data : Bytes, needle : Bytes) -> Bool {
  if needle.length() == 0 {
    return true
  }
  let mut i = 0
  while i + needle.length() <= data.length() {
    let mut j = 0
    while j < needle.length() && data[i + j] == needle[j] {
      j += 1
    }
    if j == needle.length() {
      return true
    }
    i += 1
  }
  false
}

///|
test "wav_to_avi writes PCM, float and tagged AVI files" {
  let samples = Array::makei(300, i => ((i * 53) % 4000 - 2000))
  let wav = acw_wav_from_samples(samples, 16, 48000, 2)
  let avi = wav_to_avi(wav)
  assert_true(avi.has_prefix(b"RIFF"))
  assert_true(avi[8:12] == b"AVI ")
  assert_eq(wav_to_avi_tagged(wav, []), avi)
  let tagged = wav_to_avi_tagged(
    wav,
    [("title", "AVI Sound"), ("artist", "MoonBit")],
  )
  assert_true(tagged.length() > avi.length())
  assert_true(awt51_contains(tagged, b"INAM"))
  assert_true(awt51_contains(tagged, b"AVI Sound"))
  assert_true(awt51_contains(tagged, b"IART"))
  assert_true(awt51_contains(tagged, b"MoonBit"))
  let wav8 = acw_wav_from_samples(samples, 8, 8000, 1)
  assert_true(wav_to_avi(wav8).has_prefix(b"RIFF"))
  let wav24 = acw_wav_from_samples(samples, 24, 44100, 1)
  assert_true(wav_to_avi(wav24).has_prefix(b"RIFF"))
  let wav32 = acw_wav_from_samples(samples, 32, 48000, 1)
  assert_true(wav_to_avi(wav32).has_prefix(b"RIFF"))
  let float_payload = Bytes::makei(16, i => if i % 4 == 3 { 63 } else { 0 })
  let wavf = acw_float_wav_from_bits(float_payload, false, 44100, 1)
  assert_true(wav_to_avi(wavf).has_prefix(b"RIFF"))
  let float64_payload = Bytes::makei(16, i => if i % 8 == 7 { 63 } else { 0 })
  let wavf64 = acw_float64_wav_from_bits(float64_payload, false, 44100, 1)
  assert_true(wav_to_avi(wavf64).has_prefix(b"RIFF"))
  try wav_to_avi(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid WAV rejection")
  }
}
