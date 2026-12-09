///|
/// AAC container reads: the ADTS-versus-raw-frame sniff, the ASC synthesis and
/// the CAF packet-duration check that WAV/Wave64, AVI and CAF share.

///|
/// One AAC-LC 44.1 kHz stereo ADTS frame with `payload_len` bytes of payload.
fn ca_read_adts_frame(payload_len : Int32) -> Array[Byte] {
  let len = 7 + payload_len
  let out : Array[Byte] = [
    b'\xff',
    b'\xf1',
    b'\x50',
    (0x80 | ((len >> 11) & 0x03)).to_byte(),
    ((len >> 3) & 0xFF).to_byte(),
    (((len & 0x07) << 5) | 0x1F).to_byte(),
    b'\xfc',
  ]
  for i in 0..<payload_len {
    out.push(b'\x00')
  }
  out
}

///|
test "adts frame: ASC is built from the first frame header" {
  // profile 1 (AAC-LC), sampling index 4 (44.1 kHz), channel config 2.
  let frame = Bytes::from_array(ca_read_adts_frame(13))
  assert_eq(adts_frame_asc(frame).unwrap(), b"\x12\x10")
  match adts_frame_asc(b"\x00\x00") {
    Ok(_) => fail("expected a truncated header error")
    Err(e) => assert_true(e.contains("adts"))
  }
}

///|
test "wav aac layout: ADTS chunks are reframed" {
  let frames : Array[Byte] = []
  frames.append(ca_read_adts_frame(13))
  frames.append(ca_read_adts_frame(13))
  let data = Bytes::from_array(frames[:])
  let (track, asc, raw_whole) = wav_aac_layout(data, 0L, 40L)
  assert_false(raw_whole)
  assert_eq(asc, b"\x12\x10")
  let t = track.unwrap()
  assert_eq(t.frames.length(), 2)
  assert_eq(t.sample_rate, 44100)
  assert_eq(t.channels, 2)
  assert_eq(t.frames[0].size, 20)
}

///|
test "wav aac layout: the chunk offset is honoured" {
  let prefix : Array[Byte] = [b'\x00', b'\x00', b'\x00', b'\x00']
  prefix.append(ca_read_adts_frame(13))
  prefix.append(ca_read_adts_frame(13))
  let data = Bytes::from_array(prefix[:])
  let (track, asc, raw_whole) = wav_aac_layout(data, 4L, 40L)
  assert_false(raw_whole)
  assert_eq(asc, b"\x12\x10")
  assert_eq(track.unwrap().frames.length(), 2)
}

///|
test "wav aac layout: a chunk without an ADTS header stays one packet" {
  let zeros = Bytes::make(40, b'\x00')
  let (track, asc, raw_whole) = wav_aac_layout(zeros, 0L, 40L)
  assert_true(raw_whole)
  assert_true(track is None)
  assert_eq(asc.length(), 0)
  // Too short to sniff: neither framed nor RAW_AAC1.
  let (short, _, short_raw) = wav_aac_layout(zeros, 0L, 8L)
  assert_true(short is None)
  assert_false(short_raw)
}

///|
test "caf aac: packet durations must be whole AAC frames" {
  assert_true(caf_check_aac_packet(1024, 1024) is Ok(_))
  assert_true(caf_check_aac_packet(2048, 1024) is Ok(_))
  // A zero frame length means the config said nothing: no check applies.
  assert_true(caf_check_aac_packet(1500, 0) is Ok(_))
  match caf_check_aac_packet(1500, 1024) {
    Ok(_) => fail("expected a duration mismatch")
    Err(e) => assert_true(e.contains("AudioSpecificConfig"))
  }
}
