///|
/// White-box tests for the PCM container wiring (VOC / PVF / EPAF / SVX).

///|
fn pc_aenc_wav_data(wav : Bytes) -> (Int32, Int32, Int32, Int32, Bytes) {
  // (channels, rate, bits, format_tag, payload)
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
fn pc_pvf(channels : Int, rate : Int, s16be : Bytes) -> Bytes {
  let head = "PVF1\n\{channels} \{rate} 16\n"
  let out : Array[Byte] = []
  for c in head {
    out.push(c.to_int().to_byte())
  }
  for b in s16be {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn pc_s16be(v : Int32) -> (Byte, Byte) {
  let u = v & 0xffff
  ((u >> 8).to_byte(), (u & 0xff).to_byte())
}

///|
test "pcm containers: PVF big-endian PCM becomes little-endian WAV" {
  let body : Array[Byte] = []
  for v in [1, -1, 1234, -1234, 32767, -32768, 258] {
    let (hi, lo) = pc_s16be(v)
    body.push(hi)
    body.push(lo)
  }
  let wav = pvf_to_wav(pc_pvf(1, 8000, Bytes::from_array(body)))
  let (ch, rate, bits, fmt, payload) = pc_aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(rate, 8000)
  assert_eq(bits, 16)
  assert_eq(fmt, 1)
  assert_eq(payload.length(), 14)
  // s16be 0x0001 -> s16le bytes (1, 0)
  assert_eq(payload[0].to_int(), 1)
  assert_eq(payload[1].to_int(), 0)
  // s16be 0xffff -> s16le bytes (255, 255)
  assert_eq(payload[2].to_int(), 255)
  assert_eq(payload[3].to_int(), 255)
}

///|
test "pcm containers: VOC rate header and rejection paths" {
  // A VOC header (magic + le16(26) + 4 reserved bytes) followed by one
  // type-9 block with a 12-byte sound header (rate 8000, mono, tag 0
  // pcm_u8) and 4 samples.
  let rate = 8000
  let out : Array[Byte] = []
  let magic = "Creative Voice File\x1a"
  for c in magic {
    out.push(c.to_int().to_byte())
  }
  out.push(26) // header size, little-endian u16
  out.push(0)
  for i in 0..<4 {
    out.push(b'\x00')
  }
  out.push(9)
  out.push(16)
  out.push(0)
  out.push(0)
  out.push(rate.to_byte())
  out.push(((rate >> 8) & 0xff).to_byte())
  out.push(((rate >> 16) & 0xff).to_byte())
  out.push(0)
  out.push(0) // unused field
  out.push(1) // channels
  out.push(0) // codec tag 0 = pcm_u8, little-endian u16
  out.push(0)
  out.push(0)
  out.push(0)
  out.push(0)
  out.push(0)
  for i in 0..<4 {
    out.push((100 + i).to_byte())
  }
  let wav = voc_to_wav(Bytes::from_array(out))
  let (ch, wrate, bits, fmt, payload) = pc_aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(wrate, rate)
  assert_eq(bits, 16)
  assert_eq(fmt, 1)
  assert_eq(payload.length(), 8)
  // pcm_u8 100 -> (100-128)<<8 = -7168 -> s16le bytes (0x00, 0xE4)
  assert_eq(payload[0].to_int(), 0)
  assert_eq(payload[1].to_int(), 228)
  // Garbage headers are rejected.
  try voc_to_wav(b"Creative Voice File") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated VOC header to be rejected")
  }
  try pvf_to_wav(b"PVF1\n") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated PVF header to be rejected")
  }
  try epaf_to_wav(b"fap ") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated EPAF header to be rejected")
  }
  try svx_to_wav(b"FORM") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated SVX header to be rejected")
  }
}

///|
test "pcm containers: SDS and WSD reject empty inputs" {
  try sds_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected an empty SDS to be rejected")
  }
  try wsd_to_wav(b"WSD ") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated WSD to be rejected")
  }
}

///|
test "pcm containers: SWF audio rejects garbage and empty streams" {
  try swf_audio_to_wav(b"FWS") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated SWF to be rejected")
  }
  try swf_audio_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected an empty SWF to be rejected")
  }
}///|
/// White-box tests for the PCM container wiring (VOC / PVF / EPAF / SVX).

///|
fn pc_be32(v : Int32, out : Array[Byte]) -> Unit {
  out.push(((v >> 24) & 0xff).to_byte())
  out.push(((v >> 16) & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
  out.push((v & 0xff).to_byte())
}

///|
test "pcm containers: sound-only SIFF decodes unsigned PCM" {
  let rate = 8000
  let out : Array[Byte] = []
  let head = "SIFF"
  for c in head {
    out.push(c.to_int().to_byte())
  }
  pc_be32(36 + 5, out)
  let soun = "SOUN"
  for c in soun {
    out.push(c.to_int().to_byte())
  }
  let shdr = "SHDR"
  for c in shdr {
    out.push(c.to_int().to_byte())
  }
  pc_be32(8, out)
  out.push(0)
  out.push(0)
  out.push(0)
  out.push(0)
  out.push((rate & 0xff).to_byte())
  out.push(((rate >> 8) & 0xff).to_byte())
  out.push(8)
  out.push(0)
  let body = "BODY"
  for c in body {
    out.push(c.to_int().to_byte())
  }
  pc_be32(5, out)
  for v in [128, 129, 127, 255, 0] {
    out.push(v.to_byte())
  }
  let wav = siff_audio_to_wav(Bytes::from_array(out))
  let (ch, wrate, bits, fmt, payload) = pc_aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(wrate, rate)
  assert_eq(bits, 16)
  assert_eq(fmt, 1)
  assert_eq(payload.length(), 10)
  // unsigned 128 is the zero point
  assert_eq(payload[0].to_int(), 0)
  assert_eq(payload[1].to_int(), 0)
  // unsigned 255 -> (255-128)<<8 = 0x7F00 -> s16le (0, 127)
  assert_eq(payload[6].to_int(), 0)
  assert_eq(payload[7].to_int(), 127)
  // unsigned 0 -> (0-128)<<8 = 0x8000 -> s16le (0, 128)
  assert_eq(payload[8].to_int(), 0)
  assert_eq(payload[9].to_int(), 128)
  try siff_audio_to_wav(b"SIFF") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated SIFF to be rejected")
  }
}
///|
test "pcm containers: LXF without audio packets is rejected" {
  try lxf_audio_to_wav(b"LEITCH") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated LXF to be rejected")
  }
}///|
/// White-box tests for the PCM container wiring (VOC / PVF / EPAF / SVX).

///|
test "pcm containers: VQA rejects truncated and video-only inputs" {
  try wsvqa_audio_to_wav(b"FORM") catch {
    _ => ()
  } noraise {
    _ => fail("expected a truncated VQA to be rejected")
  }
  try wsvqa_audio_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected an empty VQA to be rejected")
  }
}///|
test "additional pcm containers: ircam/sox/sphere roundtrip" {
  let samples : Array[Int32] = [0, 1, -1, 12345, -12345, 32767, -32768]
  let wav = acw_wav_from_samples(samples, 16, 8000, 1)
  let ircam = wav_to_ircam(wav, "pcm_s16le")
  assert_eq(ircam_to_wav(ircam), wav)
  let sphere = wav_to_sphere(wav, "pcm_s16le")
  assert_true(sphere.has_prefix(b"NIST_1A\n"))
  assert_eq(sphere_to_wav(sphere), wav)
  let expected32 = acw_wav_from_samples(
    samples.map(v => v << 16),
    32,
    8000,
    1,
  )
  assert_eq(sox_to_wav(wav_to_sox(wav, false)), expected32)
  assert_eq(sox_to_wav(wav_to_sox(wav, true)), expected32)
}

///|
test "additional pcm containers: wve roundtrip and wav validation" {
  let samples : Array[Int32] = []
  for i in 0..<200 {
    samples.push(((i * 53) % 20000) - 10000)
  }
  let wav = acw_wav_from_samples(samples, 16, 8000, 1)
  let wve = wav_to_wve(wav)
  assert_eq(wve[:18], b"ALawSoundFile**\x00\x0f\x10"[:])
  let back = wve_to_wav(wve)
  assert_true(back.has_prefix(b"RIFF"))
  assert_eq(back[22], (1).to_byte())
  assert_eq(back[24], (0x40).to_byte())
  assert_eq(back[25], (0x1f).to_byte())
  assert_true(back.length() > 44 + 300)
  let wav16 = acw_wav_from_samples(samples, 16, 16000, 1)
  try wav_to_wve(wav16) catch {
    _ => ()
  } noraise {
    _ => fail("expected 16 kHz WVE rejection")
  }
}
///|
test "additional pcm containers: mmf rejects malformed input" {
  try mmf_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed MMF rejection")
  }
  try mmf_to_wav(b"MMMD") catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated MMF rejection")
  }
}
///|
test "additional pcm containers: msnsiren rejects malformed input" {
  try msnsiren_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Siren WAV rejection")
  }
  let wav = acw_wav_from_samples([0, 1, 2], 16, 16000, 1)
  try msnsiren_to_wav(wav) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-Siren WAV rejection")
  }
}
///|
test "additional pcm containers: realaudio decoders reject malformed input" {
  try ra144_to_wav(b"junk", 8000) catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed RealAudio 14.4 rejection")
  }
  try ra288_to_wav(b"junk", 8000) catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed RealAudio 28.8 rejection")
  }
}
///|
test "additional pcm containers: atrac3 rejects malformed input" {
  try atrac3_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed ATRAC3 WAV rejection")
  }
  let wav = acw_wav_from_samples([0, 0, 1, 1], 16, 44100, 2)
  try atrac3_to_wav(wav) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-ATRAC3 WAV rejection")
  }
}
///|
test "additional pcm containers: sol rejects malformed input" {
  try sol_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed SOL rejection")
  }
}
///|
test "additional pcm containers: apc rejects malformed input" {
  try apc_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed APC rejection")
  }
}
///|
test "additional pcm containers: maud rejects malformed input" {
  try maud_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed MAUD rejection")
  }
}
///|
test "additional pcm containers: derf/wady reject malformed input" {
  try derf_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed DERF rejection")
  }
  try wady_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed WADY rejection")
  }
}
///
let tiny_oma_atrac3_b64 = "ZWEzAwAAAAAAAEVBMwAAYP//AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIgGAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKJ6FhKMuFOFXg020bSJJJJJJJJJM1FEb0L7r77jTzbbbjbSy6iSiiahmWOrazrT54LfVvX7hkQl/+yKzsbVtZL+zP5oR+xmyzPwMS7mxplfmM/MExn1maAH9z6gBxLuAN5dxhw4/MAXeJhgnB9dACrvL/+i7/8xMNDeJh+ZvKDnOYAhwB/QunL8y7iXcEvyZphQYFhdApiAwruw3OVnHHdhms90yX7J7sL7aa6GaVu2bdvXheVpJkmSJJkxEDj8/6IFbNirYrg41hSJJJJJJJJJJJNlVEMcb7D7zbrjjrrrsL7rjjj7zjTIAolMfe/OEtvv/JZN+HAQvdTs97p4F0bhCcrPlcNXOH/jxt3SY+l/sA0kmukAAd0AAO+U4QBZ4AGBrG8Tgmhh7gazdNB5QA5gKaKAa/s/GtlSz+yqIaIYNFK5c5n8YKMz+wDKz+4J/7+wgAOW+cFxgIk9NMFpKMAA07+rJOrXLpc+Ca8LbtM0jds8DwTHtUySJJFUYwD8r6IAA41hJJJJJJJJJJJJNl1L78UDjzjzrrb8UEMD7bbrzjrrbABJ9K/BX7dD82i5zcsZ5fanz9Z2lJPrRuqmNrhx8Ldl12YmMdE+LL3YxuHDP/GKBNcwCHNBZtAkvY+mvtYjejT5N1nP+G3m2CAwabg73KFhcFTeX58rQrRfgAalALAI2BNG1ou+mx/M1c1QQ7jNMMWhD2rzRqlA9Ymbv8+Zy6XERpacNvs4tk4Mpuu8jtO27gPLVU2SJEk0YwD8rw=="

///
test "additional pcm containers: OMA ATRAC3 decode matches reference and rejects malformed input" {
  let oma = @base64.decode(tiny_oma_atrac3_b64) catch {
    _ => fail("invalid OMA ATRAC3 fixture base64")
  }
  let wav = oma_atrac3_to_wav(oma)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (2).to_byte())
  assert_eq(wav[24], (0x44).to_byte())
  assert_eq(wav[25], (0xac).to_byte())
  assert_eq(wav.length(), 44 + 12288)
  assert_eq(md5_hex(wav[44:].to_owned()), "9aa2fa21860b0359d921e82ba4ba07dc")
  // Dropping the optional 10-byte ea3 ID3 prefix decodes identically.
  let bare = oma_atrac3_to_wav(oma[10:].to_owned())
  assert_eq(bare, wav)
  // Encrypted EA3 header (eid 0x0001) is rejected.
  let enc : Array[Byte] = oma.to_array()
  enc[16] = (0).to_byte()
  enc[17] = (1).to_byte()
  try oma_atrac3_to_wav(Bytes::from_array(enc)) catch {
    _ => ()
  } noraise {
    _ => fail("expected encrypted OMA rejection")
  }
  // ATRAC3+ codec tag (1) is not handled by the ATRAC3 entry point.
  let a3p : Array[Byte] = oma.to_array()
  a3p[42] = (1).to_byte()
  try oma_atrac3_to_wav(Bytes::from_array(a3p)) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-ATRAC3 OMA rejection")
  }
  try oma_atrac3_to_wav(oma[:60].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated OMA header rejection")
  }
  try oma_atrac3_to_wav(oma[:oma.length() - 1].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected incomplete OMA packet rejection")
  }
  try oma_atrac3_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk OMA rejection")
  }
  try oma_atrac3_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty OMA rejection")
  }
}///
let tiny_rm_atrac3_b64 = "LlJNRgAAABIAAAAAAAAAAAAFUFJPUAAAADIAAAACsRAAArEQAAAEAAAABAAAAA/RAALesQAAAAAAAAAAAAAA/gABAAJDT05UAAAAEgAAAAAAAAAAAABNRFBSAAAAqAAAAAAAArEQAAKxEAAABAAAAAQAAAAAAAAACuIAAt6xDEF1ZGlvIFN0cmVhbRRhdWRpby94LXBuLXJlYWxhdWRpbwAAAFoucmH9AAUAAC5yYTU6x5fZAAUAAABIAAUAAAQAAD9IAAAUL/gAAAAAAAECAAIAAAAAAKxEAACsRAAAABAAAmdlbnJhdHJjAQIAAAAAAAoAAAAECAAIjgACAABEQVRBAAACHgAAAAAP0QAAAAEAAAIMAAAAAAAAAALwf2F7U39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2ED8H9he1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hA1N/YQNTf2EDU39hAw=="

///
test "additional pcm containers: RealMedia ATRAC3 genr decode matches reference prefix" {
  let rm = @base64.decode(tiny_rm_atrac3_b64) catch {
    _ => fail("invalid RealMedia ATRAC3 fixture base64")
  }
  let wav = realmedia_atrac3_to_wav(rm)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[22], (2).to_byte())
  assert_eq(wav[24], (0x44).to_byte())
  assert_eq(wav[25], (0xac).to_byte())
  assert_eq(wav.length(), 4140)
  assert_eq(md5_hex(wav[44:].to_owned()), "620f0b67a91f7f74151bc5be745b7110")
  let bad_deint : Array[Byte] = rm.to_array()
  bad_deint[226] = b'I'
  bad_deint[227] = b'n'
  bad_deint[228] = b't'
  bad_deint[229] = b'0'
  try realmedia_atrac3_to_wav(Bytes::from_array(bad_deint)) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported interleaver rejection")
  }
  let bad_codec : Array[Byte] = rm.to_array()
  bad_codec[230] = b'c'
  bad_codec[231] = b'o'
  bad_codec[232] = b'o'
  bad_codec[233] = b'k'
  try realmedia_atrac3_to_wav(Bytes::from_array(bad_codec)) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-ATRAC3 RealMedia rejection")
  }
  try realmedia_atrac3_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk RealMedia rejection")
  }
  try realmedia_atrac3_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty RealMedia rejection")
  }
  try realmedia_atrac3_to_wav(rm[:150].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated RealMedia header rejection")
  }
}
///|
let lxf_pcm_lxf_b64 = "TEVJVENIAAAAAAAAPAAAAAIAAAAAAAAAAAAAAAAAAAAAAAAAeAAAAAAAAAAAAAAAAAAAAAAAAAC7cbarAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABkAAAAAAAAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAATEVJVENIAAAAAAAAPAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABQFAAADAAAAFAAAAAAAAAAJbbarAB06V3Rmg6C92szpCyhFN1RxjquryOUHJBYzUG2KfJm20/DiBCE+Ww=="

///|
test "pcm containers: LXF pcm_lxf 20-bit audio decodes to 32-bit WAV" {
  let lxf = @base64.decode(lxf_pcm_lxf_b64) catch {
    _ => fail("invalid LXF pcm_lxf fixture")
  }
  assert_eq(lxf.length(), 280)
  let wav = lxf_audio_to_wav(lxf)
  assert_true(wav.has_prefix(b"RIFF"))
  assert_eq(wav[20], (1).to_byte())
  assert_eq(wav[22], (2).to_byte())
  assert_eq(wav[24], (0x80).to_byte())
  assert_eq(wav[25], (0xBB).to_byte())
  assert_eq(wav[34], (32).to_byte())
  assert_eq(wav.length(), 44 + 64)
  assert_eq(md5_hex(wav[44:].to_owned()), "251d45161461fbd39acfb0bcf20f6439")
  // An LXF pcm_lxf packet whose per-channel plane is not a multiple of the
  // 5-byte (40-bit) block is rejected.
  let bad : Array[Byte] = lxf.to_array()
  bad[228] = (6).to_byte()
  bad[229] = b'\x00'
  bad[230] = b'\x00'
  bad[231] = b'\x00'
  try lxf_audio_to_wav(Bytes::from_array(bad)) catch {
    _ => ()
  } noraise {
    _ => fail("expected misaligned LXF pcm_lxf packet rejection")
  }
}
