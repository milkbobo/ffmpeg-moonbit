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
let tiny_wmav2_asf_b64 = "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AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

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
}