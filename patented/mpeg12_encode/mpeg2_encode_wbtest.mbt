///|`
/// End-to-end checks of the intra-only MPEG-2 encoder. The fixture frames are
/// synthetic 8-bit yuv420p patterns generated deterministically below; the
/// golden stream/frame MD5s come from the encoder output decoded by FFmpeg
/// 9.0.2 (`ffmpeg -i out.m2v -pix_fmt yuv420p -f framemd5 -`).

///|
fn m2e_gen_planes(w : Int, h : Int, f : Int) -> (Bytes, Bytes, Bytes) {
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let y : Array[Byte] = []
  for yy in 0..<h {
    for xx in 0..<w {
      let v = (16 + (xx * 7 + yy * 5 + f * 29 + ((xx * yy) >> 3)) % 220) & 0xFF
      y.push(v.to_byte())
    }
  }
  let u : Array[Byte] = []
  for yy in 0..<ch {
    for xx in 0..<cw {
      let v = (64 + (xx * 9 + yy * 3 + f * 11) % 120) & 0xFF
      u.push(v.to_byte())
    }
  }
  let vplane : Array[Byte] = []
  for yy in 0..<ch {
    for xx in 0..<cw {
      let v = (96 + (xx * 5 + yy * 7 + f * 13) % 120) & 0xFF
      vplane.push(v.to_byte())
    }
  }
  (Bytes::from_array(y), Bytes::from_array(u), Bytes::from_array(vplane))
}

///|
fn m2e_gen_422_planes(w : Int, h : Int, frame : Int) -> (Bytes, Bytes, Bytes) {
  let luma : Array[Byte] = []
  let u : Array[Byte] = []
  let v : Array[Byte] = []
  for y in 0..<h {
    for x in 0..<w {
      let xx = if x < frame { 0 } else { x - frame }
      luma.push((16 + (xx * 7 + y * 5 + ((xx * y) >> 3) + frame * 3) % 220).to_byte())
    }
    for x in 0..<((w + 1) / 2) {
      let xx = if x < frame / 2 { 0 } else { x - frame / 2 }
      u.push((48 + (xx * 8 + y * 6 + frame * 11 + 37) % 160).to_byte())
      v.push((48 + (xx * 9 + y * 7 + frame * 11 + 74) % 160).to_byte())
    }
  }
  (Bytes::from_array(luma), Bytes::from_array(u), Bytes::from_array(v))
}

///|
fn m2e_gen_444_planes(width : Int, height : Int, frame : Int) -> (Bytes, Bytes, Bytes) {
  let y : Array[Byte] = []
  let u : Array[Byte] = []
  let v : Array[Byte] = []
  for row in 0..<height {
    for col in 0..<width {
      let lx = if col < frame { 0 } else { col - frame }
      let cx = if col < frame / 2 { 0 } else { col - frame / 2 }
      y.push((16 + (lx * 7 + row * 5 + ((lx * row) >> 3) + frame * 3) % 220).to_byte())
      u.push((48 + (cx * 8 + row * 6 + frame * 11 + 37) % 160).to_byte())
      v.push((48 + (cx * 9 + row * 7 + frame * 11 + 74) % 160).to_byte())
    }
  }
  (Bytes::from_array(y), Bytes::from_array(u), Bytes::from_array(v))
}

///|
fn m2e_dual_textured_planes(chroma : Int, top_first : Bool, f : Int) -> Array[Bytes] {
  let cw = if chroma == 2 { 64 } else { 32 }
  let ch = if chroma == 0 { 32 } else { 64 }
  let planes : Array[Bytes] = []
  for (plane, sw, sh) in [(0, 64, 64), (1, cw, ch), (2, cw, ch)] {
    planes.push(Bytes::makei(sw * sh, i => {
      let row = i / sw
      let x = i % sw
      let odd = 32 + (x * (if plane == 0 { 9 } else { 5 }) + (row / 2) * (if plane == 0 { 7 } else { 3 }) + plane * 11) % 192
      if ((row % 2 == 0) == top_first) {
        if f == 0 { b'\x80' } else {
          let next = 32 + ((x + 1).min(sw - 1) * (if plane == 0 { 9 } else { 5 }) + (row / 2) * (if plane == 0 { 7 } else { 3 }) + plane * 11) % 192
          let q = if plane == 0 || chroma == 2 { (odd + next + 1) / 2 } else { odd }
          ((128 + q + 1) / 2).to_byte()
        }
      } else { odd.to_byte() }
    }))
  }
  planes
}

///|
test "mpeg2 frame dual-prime references remain correct across B frames" {
  for (top_first, expected) in [
    (true, ["b57ead5fef9b40424245d7f2e12d5cab", "9e29ab034e7d5c49966a8f900194c5d5", "9d883c807cb0e12cceba4098886f8607"]),
    (false, ["32698aead9daca8af3c754c7def54f97", "23261fb700e3b002e1c40d450ea0e5d3", "cc958b67d503b2d137c55162b43cf87b"]),
  ] {
    let enc = Mpeg2Encoder::new(64, 64)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_field_dct(true)
    enc.set_frame_dual_prime(true)
    enc.set_motion_search(true)
    enc.set_motion_range(7)
    enc.set_half_pel(true)
    let a = m2e_dual_textured_planes(0, top_first, 0)
    let b = m2e_dual_textured_planes(0, top_first, 1)
    let c = m2e_dual_textured_planes(0, top_first, 2)
    let stream : Array[Byte] = []
    for part in [enc.sequence_header(), enc.encode_frame(a[0], a[1], a[2])] { for byte in part { stream.push(byte) } }
    enc.set_temporal_reference(2)
    for byte in enc.encode_p_frame(c[0], c[1], c[2]) { stream.push(byte) }
    let reference = enc.ref_y.copy()
    for byte in enc.encode_b_frame(b[0], b[1], b[2], temporal_reference=1) { stream.push(byte) }
    assert_eq(enc.ref_y, reference)
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
  }
}

///|
test "mpeg2 frame dual-prime combines field DCT and half-pixel motion" {
  let cases = [
    (0, true, ["b57ead5fef9b40424245d7f2e12d5cab", "9d883c807cb0e12cceba4098886f8607", "9e29ab034e7d5c49966a8f900194c5d5"]),
    (0, false, ["32698aead9daca8af3c754c7def54f97", "cc958b67d503b2d137c55162b43cf87b", "23261fb700e3b002e1c40d450ea0e5d3"]),
    (1, true, ["0b5d212a64a3f7408547cec993e7a8b1", "f5acfcf21c09a7b09acac11283e4fc79", "b4064b6cb8991b2ced6c514257efe05f"]),
    (1, false, ["31076fa02186157a9ccd89021cf5ab10", "0205e1729d0c3ff7fcea26fab0ef5cbd", "657741b04e25d66ea8d39b85021437ca"]),
    (2, true, ["2a8b5e8ad0b1ff16e0e7430e97efb9bd", "2d68ae75857bf6ff94dd02bececb01e4", "b7e87139f8556beb731594ae8e4b81be"]),
    (2, false, ["fdf9030001abe41ff4c7ae3afde92ca1", "a37c04f276a29534ce24266f6f2eb282", "5b0440b094710670a2ebf6e898864b93"]),
  ]
  for (chroma, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(64, 64)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_field_dct(true)
    enc.set_frame_dual_prime(true)
    enc.set_motion_search(true)
    enc.set_motion_range(7)
    enc.set_half_pel(true)
    let stream : Array[Byte] = []
    for byte in enc.sequence_header() { stream.push(byte) }
    for f in 0..<3 {
      let p = m2e_dual_textured_planes(chroma, top_first, f)
      let packet = if f == 0 { enc.encode_frame(p[0], p[1], p[2]) } else { enc.encode_p_frame(p[0], p[1], p[2]) }
      for byte in packet { stream.push(byte) }
    }
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    let cw = if chroma == 2 { 64 } else { 32 }
    let ch = if chroma == 0 { 32 } else { 64 }
    let last = frames[2].data
    for i in 0..<(64 * 64) { assert_eq(last[i].to_int(), enc.ref_y[i]) }
    for i in 0..<(cw * ch) {
      assert_eq(last[64 * 64 + i].to_int(), enc.ref_u[i])
      assert_eq(last[64 * 64 + cw * ch + i].to_int(), enc.ref_v[i])
    }
  }
}

///|
test "mpeg2 VCR2 and BW10 decode headerless container packets" {
  // FFmpeg N-92722-gf22fcd4483 AVI decode with the respective fourcc and
  // sequence header removed; the container supplies 16x16 coded dimensions.
  let cases : Array[(String, Bytes, Bytes, String)] = [
    ("VCR2", b"\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\xb5\x8f\xff\xf3\x41\x80\x00\x00\x01\x01\x23\xf9\x45\x29\x4b\xf7\x0b\xcd\x80", b"\x00\x00\x01\x00\x00\x57\xff\xfb\x80\x00\x00\x01\xb5\x81\x1f\xf3\x41\x80\x00\x00\x01\x01\x22\x70", "3862f8a9c82fde4baabf596983e375bd"),
    ("BW10", b"\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\x01\x23\xf9\x45\x29\x4b\xf7\x0b\xcd\x80", b"\x00\x00\x01\x00\x00\x57\xff\xf8\x80\x00\x00\x01\x01\x22\x70", "449f1aa73405fb30c333533ce279a095"),
  ]
  for (tag, first, second, expected) in cases {
    let dec = @mpeg12.Mpeg12Decoder::new_tagged(tag, 16, 16)
    let f0 = dec.decode(first)
    let f1 = dec.decode(second)
    assert_eq(f0.length(), 1)
    assert_eq(f1.length(), 1)
    assert_eq((f0[0].width, f0[0].height, f0[0].pix_fmt), (16, 16, "yuv420p"))
    assert_eq((f0[0].pict_type, f1[0].pict_type), (1, 2))
    assert_eq(m2e_md5(f0[0].data), expected)
    assert_eq(m2e_md5(f1[0].data), expected)
    assert_true(!f0[0].corrupt && !f1[0].corrupt)
    assert_eq(dec.error_count(), 0)
    assert_eq(dec.flush().length(), 0)
    assert_eq(f0[0].codec_tag, tag)
    dec.reset()
    let after_reset = dec.decode(first)
    assert_eq(after_reset.length(), 1)
    assert_eq(m2e_md5(after_reset[0].data), expected)
  }
}

///|
test "mpeg2 SLIF accepts its special first slice bit" {
  let enc = Mpeg2Encoder::new(48, 32)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let picture = enc.encode_frame(y, u, v)
  let mut start = -1
  for i in 0..<(picture.length() - 4) {
    if picture[i] == b'\x00' && picture[i + 1] == b'\x00' && picture[i + 2] == b'\x01' && picture[i + 3] == b'\x01' { start = i; break }
  }
  assert_true(start >= 0)
  assert_true((picture[start + 4].to_int() & 2) != 0)
  let slif = Bytes::makei(picture.length(), i => if i == start + 4 { (picture[i].to_int() & 0xFD).to_byte() } else { picture[i] })
  let header = enc.sequence_header()
  let stream : Array[Byte] = []
  for part in [header, picture, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
  let (expected, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  let packet : Array[Byte] = []
  for part in [header, slif] { for byte in part { packet.push(byte) } }
  let dec = @mpeg12.Mpeg12Decoder::new_tagged("SLIF", 0, 0)
  let frames : Array[@mpeg12.Mpeg12Frame] = []
  for frame in dec.decode(Bytes::from_array(packet)) { frames.push(frame) }
  for frame in dec.flush() { frames.push(frame) }
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_true(!frames[0].corrupt)
  assert_eq(frames[0].data, expected[0].data)
}

///|
test "mpeg2 tagged decoder validates container dimensions" {
  for (tag, width, height) in [
    ("VCR2", 0, 16), ("BW10", 16, -1), ("VCR2", 8193, 16),
    ("BW10", 8192, 8192), ("other", 16, 16),
  ] {
    let rejected = try {
      ignore(@mpeg12.Mpeg12Decoder::new_tagged(tag, width, height))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
  // SLIF obtains its dimensions from the sequence header, not the container.
  ignore(@mpeg12.Mpeg12Decoder::new_tagged("SLIF", 0, 0))
}

///|
test "mpeg2 tall picture rejects truncated extended slice header" {
  // The extra slice vertical-position bits are present above 2800 lines.
  let prefix = b"\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\xb5\x8f\xff\xf3\x41\x80\x00\x00\x01\x01"
  for packet in [
    prefix, prefix + b"\x00", prefix + b"\x00\x00\x01\xb7",
    prefix + b"\x80\x00\x00\x01\xb7",
  ] {
    let dec = @mpeg12.Mpeg12Decoder::new_tagged("VCR2", 16, 2816)
    assert_eq(dec.decode(packet).length(), 0)
    assert_true(dec.error_count() > 0)
  }
}

///|
test "mpeg2 truncated picture extension marks its output corrupt" {
  let enc = Mpeg2Encoder::new(16, 16)
  let (y, u, v) = m2e_gen_planes(16, 16, 0)
  let picture = enc.encode_frame(y, u, v)
  let mut ext = -1
  let mut slice = -1
  for i in 0..<(picture.length() - 4) {
    if picture[i] == b'\x00' && picture[i + 1] == b'\x00' && picture[i + 2] == b'\x01' {
      if picture[i + 3] == b'\xb5' && picture[i + 4].to_int() >> 4 == 8 { ext = i }
      if picture[i + 3] == b'\x01' { slice = i; break }
    }
  }
  assert_true(ext >= 0 && slice > ext + 5)
  let packet : Array[Byte] = []
  for part in [enc.sequence_header(), picture[:ext + 5].to_owned(), picture[slice:].to_owned()] {
    for byte in part { packet.push(byte) }
  }
  let dec = @mpeg12.Mpeg12Decoder::new()
  let frames = dec.decode(Bytes::from_array(packet))
  for frame in dec.flush() { frames.push(frame) }
  assert_eq(frames.length(), 1)
  assert_true(frames[0].corrupt)
  assert_true(dec.error_count() > 0)
  dec.reset()
  let clean = dec.decode(enc.sequence_header() + picture)
  for frame in dec.flush() { clean.push(frame) }
  assert_eq(clean.length(), 1)
  assert_true(!clean[0].corrupt)
}

///|
fn m2e_test_sequence_display() -> Bytes {
  let w = M2eWriter::new()
  w.start_code(0xB5)
  w.write(2, 4)
  w.write(5, 3)
  w.write(1, 1)
  w.write(1, 8)
  w.write(16, 8)
  w.write(9, 8)
  w.write(40, 14)
  w.write(1, 1)
  w.write(24, 14)
  w.finish()
}

///|
fn m2e_test_display_offset(x : Int, y : Int) -> Bytes {
  let w = M2eWriter::new()
  w.start_code(0xB5)
  w.write(7, 4)
  w.write(x & 0xFFFF, 16)
  w.write(1, 1)
  w.write(y & 0xFFFF, 16)
  w.write(1, 1)
  w.finish()
}

///|
fn m2e_test_user_data(payload : Bytes) -> Bytes {
  let w = M2eWriter::new()
  w.start_code(0xB2)
  for byte in payload { w.write(byte.to_int(), 8) }
  w.finish()
}

///|
fn m2e_test_scte20() -> Bytes {
  let w = M2eWriter::new()
  w.write(3, 8); w.write(1, 8)
  w.write(1, 5) // cc_count
  w.write(0, 2); w.write(2, 2); w.write(0, 5)
  w.write(0x12, 8); w.write(0x34, 8); w.write(1, 1)
  w.finish()
}

///|
test "mpeg2 caption formats convert to A53 triplets" {
  let cases : Array[(Bytes, Bytes)] = [
    (b"GA94\x03\x41\xff\xfc\x94\x2c\xff", b"\xfc\x94\x2c"),
    (m2e_test_scte20(), b"\x04\x48\x2c"),
    (b"CC\x01\xf8\x80\xff\x12\x34\xfe\x56\x78", b"\xfc\x12\x34\xfd\x56\x78"),
    (b"\x05\x02\xff\xff\xff\xff\xff\x02\xff\x12\x34\x04", b"\xfc\x12\x34\xfc\x12\x34"),
  ]
  for (payload, expected) in cases {
    let enc = Mpeg2Encoder::new(48, 32)
    let (y, u, v) = m2e_gen_planes(48, 32, 0)
    let packet = m2e_test_insert_before_slice(enc.encode_frame(y, u, v), m2e_test_user_data(payload))
    let stream : Array[Byte] = []
    for part in [enc.sequence_header(), packet, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].a53_cc, expected)
  }
}

///|
test "mpeg2 user metadata follows B frame reordering without leaking" {
  let enc = Mpeg2Encoder::new(48, 32)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let extras : Array[Byte] = []
  for part in [m2e_test_user_data(b"GA94\x03\x41\xff\xfc\x94\x2c\xff"), m2e_test_user_data(b"DTG1\x40\x0a"), m2e_test_user_data(b"JP3D\x03\x03")] { for byte in part { extras.push(byte) } }
  let first = m2e_test_insert_before_slice(enc.encode_frame(y, u, v), Bytes::from_array(extras))
  enc.set_temporal_reference(2)
  let future = enc.encode_p_frame(y, u, v)
  let middle = m2e_test_insert_before_slice(enc.encode_b_frame(y, u, v, temporal_reference=1), m2e_test_user_data(b"GA94\x03\x41\xff\xfd\x21\x43\xff"))
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), first, future, middle, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 3)
  assert_eq(frames[0].a53_cc, b"\xfc\x94\x2c")
  assert_eq(frames[0].afd, 10)
  assert_eq(frames[0].stereo_3d, "side_by_side")
  assert_eq(frames[1].a53_cc, b"\xfd\x21\x43")
  assert_eq(frames[1].afd, -1)
  assert_eq(frames[1].stereo_3d, "")
  assert_eq(frames[2].a53_cc, b"")
  assert_eq(frames[2].afd, -1)
}

///|
test "mpeg2 user data is bounded and attaches after a slice" {
  let enc = Mpeg2Encoder::new(48, 32)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let extras : Array[Byte] = []
  // The first payload announces two triplets but contains only one.
  for part in [m2e_test_user_data(b"GA94\x03\x42\xff\xfc\x12\x34"), m2e_test_user_data(b"DTG1\xc0\x11")] { for byte in part { extras.push(byte) } }
  let first = m2e_test_insert_before_slice(enc.encode_frame(y, u, v), Bytes::from_array(extras))
  let second = enc.encode_p_frame(y, u, v)
  let trailing = m2e_test_user_data(b"GA94\x03\x41\xff\xfc\x45\x67\xff")
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), first, second, trailing, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].a53_cc, b"")
  assert_eq(frames[0].afd, -1)
  assert_eq(frames[1].a53_cc, b"\xfc\x45\x67")
}

///|
fn m2e_test_insert_before_slice(packet : Bytes, extra : Bytes) -> Bytes raise {
  let mut offset = -1
  for i in 0..<(packet.length() - 3) {
    if packet[i] == b'\x00' && packet[i + 1] == b'\x00' && packet[i + 2] == b'\x01' && packet[i + 3].to_int() >= 1 && packet[i + 3].to_int() <= 0xAF {
      offset = i
      break
    }
  }
  guard offset >= 0 else { fail("test: no MPEG-2 slice") }
  let out : Array[Byte] = []
  for b in packet[:offset] { out.push(b) }
  for b in extra { out.push(b) }
  for b in packet[offset:] { out.push(b) }
  Bytes::from_array(out)
}

///|
fn m2e_test_damage_slice(packet : Bytes, code : Int, remove : Bool) -> Bytes raise {
  let mut start = -1
  let mut end = packet.length()
  for i in 0..<(packet.length() - 3) {
    if packet[i] == b'\x00' && packet[i + 1] == b'\x00' && packet[i + 2] == b'\x01' {
      if start < 0 && packet[i + 3].to_int() == code { start = i }
      else if start >= 0 { end = i; break }
    }
  }
  if start < 0 || start + 4 >= end { fail("test: target slice missing") }
  let result : Array[Byte] = []
  for i in 0..<packet.length() {
    if remove && i >= start && i < end { continue }
    result.push(if !remove && i == start + 4 { b'\x00' } else { packet[i] })
  }
  Bytes::from_array(result)
}

///|
fn m2e_test_truncate_slice(packet : Bytes, code : Int, keep : Int) -> Bytes raise {
  let mut start = -1
  let mut end = packet.length()
  for i in 0..<(packet.length() - 3) {
    if packet[i] == b'\x00' && packet[i + 1] == b'\x00' && packet[i + 2] == b'\x01' {
      if start < 0 && packet[i + 3].to_int() == code { start = i }
      else if start >= 0 { end = i; break }
    }
  }
  if start < 0 || start + 4 + keep >= end { fail("test: target slice too short") }
  let result : Array[Byte] = []
  for i in 0..<packet.length() {
    if i >= start + 4 + keep && i < end { continue }
    result.push(packet[i])
  }
  Bytes::from_array(result)
}

///|
test "mpeg2 motion concealment propagates across several missing slices" {
  let width = 80
  let height = 112
  let enc = Mpeg2Encoder::new(width, height)
  enc.set_motion_search(true)
  enc.set_motion_range(4)
  let (y0, u0, v0) = m2e_gen_planes(width, height, 0)
  let y1 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 4).max(0)])
  let u1 = Bytes::makei(40 * 56, i => u0[(i / 40) * 40 + (i % 40 - 2).max(0)])
  let v1 = Bytes::makei(40 * 56, i => v0[(i / 40) * 40 + (i % 40 - 2).max(0)])
  let header = enc.sequence_header()
  let first = enc.encode_frame(y0, u0, v0)
  let second = enc.encode_p_frame(y1, u1, v1)
  let missing1 = m2e_test_damage_slice(second, 3, true)
  let missing2 = m2e_test_damage_slice(missing1, 4, true)
  let missing3 = m2e_test_damage_slice(missing2, 5, true)
  let good : Array[Byte] = []
  let broken : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
  for part in [header, first, missing3, mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
  let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
  let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
  assert_eq(clean_errors, 0)
  assert_eq(repaired.length(), 2)
  assert_eq(repaired[1].concealed_macroblocks, 15)
  let mut motion_error = 0
  let mut zero_error = 0
  for row in 48..<64 {
    for x in 16..<64 {
      let i = row * width + x
      let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
      let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
      motion_error += if a < 0 { -a } else { a }
      zero_error += if b < 0 { -b } else { b }
    }
  }
  assert_true(motion_error < zero_error)
}

///|
test "mpeg2 motion concealment improves a damaged moving B slice" {
  let width = 80
  let height = 80
  let enc = Mpeg2Encoder::new(width, height)
  enc.set_motion_search(true)
  enc.set_motion_range(8)
  let (y0, u0, v0) = m2e_gen_planes(width, height, 0)
  let y1 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 4).max(0)])
  let u1 = Bytes::makei(40 * 40, i => u0[(i / 40) * 40 + (i % 40 - 2).max(0)])
  let v1 = Bytes::makei(40 * 40, i => v0[(i / 40) * 40 + (i % 40 - 2).max(0)])
  let y2 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 8).max(0)])
  let u2 = Bytes::makei(40 * 40, i => u0[(i / 40) * 40 + (i % 40 - 4).max(0)])
  let v2 = Bytes::makei(40 * 40, i => v0[(i / 40) * 40 + (i % 40 - 4).max(0)])
  let header = enc.sequence_header()
  let first = enc.encode_frame(y0, u0, v0)
  enc.set_temporal_reference(2)
  let future = enc.encode_p_frame(y2, u2, v2)
  let middle = enc.encode_b_frame(y1, u1, v1, temporal_reference=1)
  let good : Array[Byte] = []
  let broken : Array[Byte] = []
  for part in [header, first, future, middle, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
  for part in [header, first, future, m2e_test_damage_slice(middle, 3, true), mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
  let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
  let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
  assert_eq(clean_errors, 0)
  assert_eq(repaired.length(), 3)
  assert_true(repaired[1].corrupt)
  assert_eq(repaired[1].concealed_macroblocks, 5)
  let mut motion_error = 0
  let mut zero_error = 0
  for row in 32..<48 {
    for x in 16..<64 {
      let i = row * width + x
      let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
      let zero = (clean[0].data[i].to_int() + clean[2].data[i].to_int() + 1) >> 1
      let b = zero - clean[1].data[i].to_int()
      motion_error += if a < 0 { -a } else { a }
      zero_error += if b < 0 { -b } else { b }
    }
  }
  assert_true(motion_error < zero_error)
}

///|
test "mpeg2 motion concealment handles half-pixel motion and chroma formats" {
  let width = 80
  let height = 80
  for chroma in 0..<3 {
    let enc = Mpeg2Encoder::new(width, height)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    enc.set_motion_search(true)
    enc.set_motion_range(4)
    enc.set_half_pel(true)
    let (y0, u0, v0) = if chroma == 0 { m2e_gen_planes(width, height, 0) } else if chroma == 1 { m2e_gen_422_planes(width, height, 0) } else { m2e_gen_444_planes(width, height, 0) }
    let y1 = Bytes::makei(width * height, i => ((y0[i].to_int() + y0[(i / width) * width + (i % width - 1).max(0)].to_int() + 1) >> 1).to_byte())
    let cw = if chroma == 2 { width } else { width / 2 }
    let ch = if chroma == 0 { height / 2 } else { height }
    let u1 = if chroma == 2 { Bytes::makei(cw * ch, i => ((u0[i].to_int() + u0[(i / cw) * cw + (i % cw - 1).max(0)].to_int() + 1) >> 1).to_byte()) } else { u0 }
    let v1 = if chroma == 2 { Bytes::makei(cw * ch, i => ((v0[i].to_int() + v0[(i / cw) * cw + (i % cw - 1).max(0)].to_int() + 1) >> 1).to_byte()) } else { v0 }
    let header = enc.sequence_header()
    let first = enc.encode_frame(y0, u0, v0)
    let second = enc.encode_p_frame(y1, u1, v1)
    let good : Array[Byte] = []
    let broken : Array[Byte] = []
    for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    for part in [header, first, m2e_test_damage_slice(second, 3, true), mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
    let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
    let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
    assert_eq(clean_errors, 0)
    assert_eq(repaired.length(), 2)
    assert_true(repaired[1].corrupt)
    assert_eq(repaired[1].concealed_macroblocks, 5)
    let mut motion_error = 0
    let mut zero_error = 0
    for row in 32..<48 {
      for x in 16..<64 {
        let i = row * width + x
        let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
        let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
        motion_error += if a < 0 { -a } else { a }
        zero_error += if b < 0 { -b } else { b }
      }
    }
    assert_true(motion_error < zero_error)
    if chroma == 2 {
      let mut repaired_chroma_error = 0
      let mut zero_chroma_error = 0
      for plane in 0..<2 {
        for row in 32..<48 {
          for x in 16..<64 {
            let i = width * height + plane * cw * ch + row * cw + x
            let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
            let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
            repaired_chroma_error += if a < 0 { -a } else { a }
            zero_chroma_error += if b < 0 { -b } else { b }
          }
        }
      }
      assert_true(repaired_chroma_error < zero_chroma_error)
    }
  }
}

///|
test "mpeg2 motion concealment improves a damaged moving P slice" {
  let width = 80
  let height = 80
  let enc = Mpeg2Encoder::new(width, height)
  enc.set_motion_search(true)
  enc.set_motion_range(4)
  let (y0, u0, v0) = m2e_gen_planes(width, height, 0)
  let y1 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 4).max(0)])
  let u1 = Bytes::makei(40 * 40, i => u0[(i / 40) * 40 + (i % 40 - 2).max(0)])
  let v1 = Bytes::makei(40 * 40, i => v0[(i / 40) * 40 + (i % 40 - 2).max(0)])
  let header = enc.sequence_header()
  let first = enc.encode_frame(y0, u0, v0)
  let second = enc.encode_p_frame(y1, u1, v1)
  let good : Array[Byte] = []
  let broken : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
  for part in [header, first, m2e_test_damage_slice(second, 3, true), mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
  let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
  let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
  assert_eq(clean_errors, 0)
  assert_eq(repaired.length(), 2)
  assert_true(repaired[1].corrupt)
  assert_eq(repaired[1].concealed_macroblocks, 5)
  let mut motion_error = 0
  let mut zero_error = 0
  for row in 32..<48 {
    for x in 16..<64 {
      let i = row * width + x
      let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
      let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
      motion_error += if a < 0 { -a } else { a }
      zero_error += if b < 0 { -b } else { b }
    }
  }
  assert_true(motion_error < zero_error)
}

///|
test "mpeg2 truncated slice leaves later valid slices intact" {
  let enc = Mpeg2Encoder::new(48, 48)
  let (y0, u0, v0) = m2e_gen_planes(48, 48, 0)
  let (y1, u1, v1) = m2e_gen_planes(48, 48, 1)
  let header = enc.sequence_header()
  let first = enc.encode_frame(y0, u0, v0)
  let second = enc.encode_p_frame(y1, u1, v1)
  let clean_bytes : Array[Byte] = []
  let damaged_bytes : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { clean_bytes.push(byte) } }
  for part in [header, first, m2e_test_truncate_slice(second, 2, 2), mpeg2_sequence_end()] { for byte in part { damaged_bytes.push(byte) } }
  let (clean, _) = m2e_decode_all(Bytes::from_array(clean_bytes))
  let (frames, errors) = m2e_decode_all(Bytes::from_array(damaged_bytes))
  assert_eq(frames.length(), 2)
  assert_true(errors > 0 || frames[1].corrupt)
  assert_true(frames[1].corrupt)
  assert_true(frames[1].concealed_macroblocks > 0)
  for row in 32..<48 { for x in 0..<48 { let i = row * 48 + x; assert_eq(frames[1].data[i], clean[1].data[i]) } }
}

///|
test "mpeg2 concealment repairs missing and damaged P slices" {
  for chroma in 0..<3 {
    let enc = Mpeg2Encoder::new(48, 48)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    let (y0, u0, v0) = if chroma == 0 { m2e_gen_planes(48, 48, 0) } else if chroma == 1 { m2e_gen_422_planes(48, 48, 0) } else { m2e_gen_444_planes(48, 48, 0) }
    let (y1, u1, v1) = if chroma == 0 { m2e_gen_planes(48, 48, 1) } else if chroma == 1 { m2e_gen_422_planes(48, 48, 1) } else { m2e_gen_444_planes(48, 48, 1) }
    let header = enc.sequence_header()
    let first = enc.encode_frame(y0, u0, v0)
    let second = enc.encode_p_frame(y1, u1, v1)
    let complete : Array[Byte] = []
    for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { complete.push(byte) } }
    let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(complete))
    assert_eq(clean_errors, 0)
    assert_eq(clean.length(), 2)
    assert_true(!clean[0].corrupt && !clean[1].corrupt)
    let cw = if chroma == 2 { 48 } else { 24 }
    let ch = if chroma == 0 { 24 } else { 48 }
    for remove in [true, false] {
      let damaged = m2e_test_damage_slice(second, 2, remove)
      let stream : Array[Byte] = []
      for part in [header, first, damaged, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
      let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
      if !remove { assert_true(errors > 0) }
      assert_eq(frames.length(), 2)
      assert_true(!frames[0].corrupt)
      assert_true(frames[1].corrupt)
      assert_eq(frames[1].concealed_macroblocks, 3)
      for row in 0..<48 {
        for x in 0..<48 {
          let i = row * 48 + x
          assert_eq(frames[1].data[i], if row >= 16 && row < 32 { clean[0].data[i] } else { clean[1].data[i] })
        }
      }
      let c_start = if chroma == 0 { 8 } else { 16 }
      let c_end = if chroma == 0 { 16 } else { 32 }
      for plane in 0..<2 {
        for row in 0..<ch {
          for x in 0..<cw {
            let i = 48 * 48 + plane * cw * ch + row * cw + x
            assert_eq(frames[1].data[i], if row >= c_start && row < c_end { clean[0].data[i] } else { clean[1].data[i] })
          }
        }
      }
    }
  }
}

///|
test "mpeg2 concealment repairs missing intra slices from decoded neighbors" {
  let enc = Mpeg2Encoder::new(48, 48)
  let (y, u, v) = m2e_gen_planes(48, 48, 0)
  let header = enc.sequence_header()
  let first = enc.encode_frame(y, u, v)
  let damaged = m2e_test_damage_slice(first, 2, true)
  let stream : Array[Byte] = []
  for part in [header, damaged, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
  let (frames, _) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(frames.length(), 1)
  assert_true(frames[0].corrupt)
  assert_eq(frames[0].concealed_macroblocks, 3)
  let data = frames[0].data
  for row in 0..<16 {
    for x in 0..<48 { assert_eq(data[(row + 16) * 48 + x], data[row * 48 + x]) }
  }
  for plane in 0..<2 {
    let off = 48 * 48 + plane * 24 * 24
    for row in 0..<8 {
      for x in 0..<24 { assert_eq(data[off + (row + 8) * 24 + x], data[off + row * 24 + x]) }
    }
  }
}

///|
test "mpeg2 B concealment averages available past and future references" {
  for chroma in 0..<3 {
    let enc = Mpeg2Encoder::new(48, 48)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    let cw = if chroma == 2 { 48 } else { 24 }
    let ch = if chroma == 0 { 24 } else { 48 }
    let first_y = Bytes::make(48 * 48, b'\x40')
    let next_y = Bytes::make(48 * 48, b'\xc0')
    let middle_y = Bytes::make(48 * 48, b'\x8c')
    let first_c = Bytes::make(cw * ch, b'\x50')
    let next_c = Bytes::make(cw * ch, b'\xb0')
    let middle_c = Bytes::make(cw * ch, b'\x8c')
    let header = enc.sequence_header()
    let first = enc.encode_frame(first_y, first_c, first_c)
    enc.set_temporal_reference(2)
    let future = enc.encode_p_frame(next_y, next_c, next_c)
    let middle = enc.encode_b_frame(middle_y, middle_c, middle_c, temporal_reference=1)
    let complete : Array[Byte] = []
    for part in [header, first, future, middle, mpeg2_sequence_end()] { for byte in part { complete.push(byte) } }
    let (clean, errors) = m2e_decode_all(Bytes::from_array(complete))
    assert_eq(errors, 0)
    assert_eq(clean.length(), 3)
    for frame in clean { assert_true(!frame.corrupt) }
    let stream : Array[Byte] = []
    for part in [header, first, future, m2e_test_damage_slice(middle, 2, true), mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
    let (frames, _) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(frames.length(), 3)
    assert_true(frames[1].corrupt)
    assert_eq(frames[1].concealed_macroblocks, 3)
    for row in 0..<48 {
      for x in 0..<48 {
        let i = row * 48 + x
        let expected = if row >= 16 && row < 32 { ((clean[0].data[i].to_int() + clean[2].data[i].to_int() + 1) >> 1).to_byte() } else { clean[1].data[i] }
        assert_eq(frames[1].data[i], expected)
      }
    }
    let c_start = if chroma == 0 { 8 } else { 16 }
    let c_end = if chroma == 0 { 16 } else { 32 }
    for plane in 0..<2 {
      for row in 0..<ch {
        for x in 0..<cw {
          let i = 48 * 48 + plane * cw * ch + row * cw + x
          let expected = if row >= c_start && row < c_end { ((clean[0].data[i].to_int() + clean[2].data[i].to_int() + 1) >> 1).to_byte() } else { clean[1].data[i] }
          assert_eq(frames[1].data[i], expected)
        }
      }
    }
  }
}

///|
test "mpeg2 field-motion concealment improves moving B fields" {
  let width = 80
  let height = 128
  for (chroma, top_first) in [(0, true), (0, false), (1, true), (1, false), (2, true), (2, false)] {
    let enc = Mpeg2Encoder::new(width, height)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_motion_search(true)
    enc.set_motion_range(8)
    let (y0, u0, v0) = if chroma == 0 { m2e_gen_planes(width, height, 0) } else if chroma == 1 { m2e_gen_422_planes(width, height, 0) } else { m2e_gen_444_planes(width, height, 0) }
    let cw = if chroma == 2 { width } else { width / 2 }
    let ch = if chroma == 0 { height / 2 } else { height }
    let shift = if chroma == 2 { 4 } else { 2 }
    let y1 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 4).max(0)])
    let u1 = Bytes::makei(cw * ch, i => u0[(i / cw) * cw + (i % cw - shift).max(0)])
    let v1 = Bytes::makei(cw * ch, i => v0[(i / cw) * cw + (i % cw - shift).max(0)])
    let y2 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 8).max(0)])
    let u2 = Bytes::makei(cw * ch, i => u0[(i / cw) * cw + (i % cw - shift * 2).max(0)])
    let v2 = Bytes::makei(cw * ch, i => v0[(i / cw) * cw + (i % cw - shift * 2).max(0)])
    let header = enc.sequence_header()
    let first = enc.encode_i_field_pair(y0, u0, v0)
    enc.set_temporal_reference(2)
    let future = enc.encode_p_field_pair(y2, u2, v2)
    let middle = enc.encode_b_field_pair(y1, u1, v1, temporal_reference=1)
    let good : Array[Byte] = []
    let broken : Array[Byte] = []
    for part in [header, first, future, middle, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    for part in [header, first, future, m2e_test_damage_slice(middle, 2, true), mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
    let (clean, errors) = m2e_decode_all(Bytes::from_array(good))
    let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
    assert_eq(errors, 0)
    assert_eq(repaired.length(), 3)
    assert_true(repaired[1].corrupt)
    assert_eq(repaired[1].concealed_macroblocks, 5)
    let parity = if top_first { 0 } else { 1 }
    let mut motion_error = 0
    let mut zero_error = 0
    for row in 32..<64 {
      if row % 2 != parity { continue }
      for x in 16..<64 {
        let i = row * width + x
        let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
        let zero = (clean[0].data[i].to_int() + clean[2].data[i].to_int() + 1) >> 1
        let b = zero - clean[1].data[i].to_int()
        motion_error += if a < 0 { -a } else { a }
        zero_error += if b < 0 { -b } else { b }
      }
    }
    assert_true(motion_error < zero_error)
    assert_eq(repaired[2].data, clean[2].data)
  }
}

///|
test "mpeg2 concealment uses 16x8 field-motion candidates" {
  let width = 64
  let height = 128
  let enc = Mpeg2Encoder::new(width, height)
  let baseline = Mpeg2Encoder::new(width, height)
  for e in [enc, baseline] {
    e.set_interlaced(true, top_field_first=true)
    e.set_motion_search(true)
    e.set_motion_range(7)
    e.set_half_pel(true)
  }
  enc.set_field_16x8(true)
  let (y0, u0, v0) = m2e_gen_planes(width, height, 0)
  let y1 = Bytes::makei(width * height, i => {
    let row = i / width
    let shift = if (row / 2 / 8) % 2 == 0 { 4 } else { -4 }
    y0[row * width + (i % width - shift).clamp(min=0, max=width - 1)]
  })
  let u1 = Bytes::makei(32 * 64, i => {
    let row = i / 32
    let shift = if (row / 2 / 4) % 2 == 0 { 2 } else { -2 }
    u0[row * 32 + (i % 32 - shift).clamp(min=0, max=31)]
  })
  let v1 = Bytes::makei(32 * 64, i => {
    let row = i / 32
    let shift = if (row / 2 / 4) % 2 == 0 { 2 } else { -2 }
    v0[row * 32 + (i % 32 - shift).clamp(min=0, max=31)]
  })
  let header = enc.sequence_header()
  let first = enc.encode_i_field_pair(y0, u0, v0)
  let second = enc.encode_p_field_pair(y1, u1, v1)
  ignore(baseline.encode_i_field_pair(y0, u0, v0))
  let base_second = baseline.encode_p_field_pair(y1, u1, v1)
  assert_true(second.length() < base_second.length())
  let good : Array[Byte] = []
  let broken : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
  for part in [header, first, m2e_test_damage_slice(second, 2, true), mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
  let (clean, errors) = m2e_decode_all(Bytes::from_array(good))
  let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
  assert_eq(errors, 0)
  assert_eq(repaired.length(), 2)
  assert_eq(repaired[1].concealed_macroblocks, 4)
  assert_true(repaired[1].corrupt)
  for row in 0..<height {
    if row % 2 != 0 || (row >= 32 && row < 64) { continue }
    for x in 0..<width { let i = row * width + x; assert_eq(repaired[1].data[i], clean[1].data[i]) }
  }
}

///|
test "mpeg2 field-motion concealment improves moving interlaced frames" {
  let width = 80
  let height = 80
  for top_first in [true, false] {
    let enc = Mpeg2Encoder::new(width, height)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_field_motion(true)
    enc.set_motion_search(true)
    enc.set_motion_range(4)
    let (y0, u0, v0) = m2e_gen_planes(width, height, 0)
    let y1 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 4).max(0)])
    let u1 = Bytes::makei(40 * 40, i => u0[(i / 40) * 40 + (i % 40 - 2).max(0)])
    let v1 = Bytes::makei(40 * 40, i => v0[(i / 40) * 40 + (i % 40 - 2).max(0)])
    let header = enc.sequence_header()
    let first = enc.encode_frame(y0, u0, v0)
    let second = enc.encode_p_frame(y1, u1, v1)
    let good : Array[Byte] = []
    let broken : Array[Byte] = []
    for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    for part in [header, first, m2e_test_damage_slice(second, 3, true), mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
    let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
    let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
    assert_eq(clean_errors, 0)
    assert_eq(repaired.length(), 2)
    assert_eq(repaired[1].concealed_macroblocks, 5)
    let mut motion_error = 0
    let mut zero_error = 0
    for row in 32..<48 {
      for x in 16..<64 {
        let i = row * width + x
        let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
        let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
        motion_error += if a < 0 { -a } else { a }
        zero_error += if b < 0 { -b } else { b }
      }
    }
    assert_true(motion_error < zero_error)
    for row in 0..<height {
      if row >= 32 && row < 48 { continue }
      for x in 0..<width { let i = row * width + x; assert_eq(repaired[1].data[i], clean[1].data[i]) }
    }
  }
}

///|
test "mpeg2 dual-prime concealment uses the reconstructed first P field" {
  let width = 80
  let height = 128
  for top_first in [true, false] {
    let enc = Mpeg2Encoder::new(width, height)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_motion_search(true)
    enc.set_motion_range(4)
    enc.set_field_dual_prime(true)
    let first_y = Bytes::makei(width * height, i => if ((i / width) % 2 == 0) == top_first { b'\x40' } else { b'\xc0' })
    let next_y = Bytes::makei(width * height, i => if ((i / width) % 2 == 0) == top_first { b'\x80' } else { b'\xa0' })
    let chroma = Bytes::make(40 * 64, b'\x80')
    let header = enc.sequence_header()
    let first = enc.encode_i_field_pair(first_y, chroma, chroma)
    let second = enc.encode_p_field_pair(next_y, chroma, chroma)
    let mut offset = -1
    for i in 4..<(second.length() - 3) {
      if second[i] == b'\x00' && second[i + 1] == b'\x00' && second[i + 2] == b'\x01' && second[i + 3] == b'\x00' { offset = i; break }
    }
    assert_true(offset > 0)
    let damaged_second = m2e_test_damage_slice(second[offset:].to_owned(), 2, true)
    let good : Array[Byte] = []
    let broken : Array[Byte] = []
    for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    for part in [header, first, second[:offset].to_owned(), damaged_second, mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
    let (clean, errors) = m2e_decode_all(Bytes::from_array(good))
    let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
    assert_eq(errors, 0)
    assert_eq(repaired.length(), 2)
    assert_true(repaired[1].corrupt)
    assert_eq(repaired[1].concealed_macroblocks, 5)
    assert_eq(repaired[1].data, clean[1].data)
  }
}

///|
test "mpeg2 repairs the first P field before decoding dependent second field" {
  let width = 80
  let height = 128
  for top_first in [true, false] {
    let enc = Mpeg2Encoder::new(width, height)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_motion_search(true)
    enc.set_motion_range(4)
    enc.set_field_dual_prime(true)
    let first_y = Bytes::makei(width * height, i => if ((i / width) % 2 == 0) == top_first { b'\x40' } else { b'\xc0' })
    let next_y = Bytes::make(width * height, b'\x80')
    let chroma = Bytes::make(40 * 64, b'\x80')
    let header = enc.sequence_header()
    let first = enc.encode_i_field_pair(first_y, chroma, chroma)
    let second = enc.encode_p_field_pair(next_y, chroma, chroma)
    let third = enc.encode_p_field_pair(next_y, chroma, chroma)
    let good : Array[Byte] = []
    for part in [header, first, second, third, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    let (clean, errors) = m2e_decode_all(Bytes::from_array(good))
    assert_eq(errors, 0)
    assert_eq(clean.length(), 3)
    let damaged = m2e_test_damage_slice(second, 2, true)
    let broken : Array[Byte] = []
    for part in [header, first, damaged, third, mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
    let (split_frames, _) = m2e_decode_all(Bytes::from_array(broken))
    let dec = @mpeg12.Mpeg12Decoder::new()
    let frames : Array[@mpeg12.Mpeg12Frame] = []
    let first_packet : Array[Byte] = []
    for part in [header, first] { for byte in part { first_packet.push(byte) } }
    for packet in [Bytes::from_array(first_packet), damaged, third] { for frame in dec.decode(packet) { frames.push(frame) } }
    for frame in dec.flush() { frames.push(frame) }
    for result in [split_frames, frames] {
      assert_eq(result.length(), 3)
      assert_true(result[1].corrupt)
      assert_eq(result[1].concealed_macroblocks, 5)
      assert_eq(result[1].data, clean[1].data)
      assert_eq(result[2].data, clean[2].data)
    }
  }
}

///|
test "mpeg2 field-motion concealment improves moving P fields" {
  let width = 80
  let height = 128
  for (chroma, top_first) in [(0, true), (0, false), (1, true), (1, false), (2, true), (2, false)] {
    let enc = Mpeg2Encoder::new(width, height)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_motion_search(true)
    enc.set_motion_range(4)
    let (y0, u0, v0) = if chroma == 0 { m2e_gen_planes(width, height, 0) } else if chroma == 1 { m2e_gen_422_planes(width, height, 0) } else { m2e_gen_444_planes(width, height, 0) }
    let cw = if chroma == 2 { width } else { width / 2 }
    let ch = if chroma == 0 { height / 2 } else { height }
    let cshift = if chroma == 2 { 4 } else { 2 }
    let y1 = Bytes::makei(width * height, i => y0[(i / width) * width + (i % width - 4).max(0)])
    let u1 = Bytes::makei(cw * ch, i => u0[(i / cw) * cw + (i % cw - cshift).max(0)])
    let v1 = Bytes::makei(cw * ch, i => v0[(i / cw) * cw + (i % cw - cshift).max(0)])
    let header = enc.sequence_header()
    let first = enc.encode_i_field_pair(y0, u0, v0)
    let second = enc.encode_p_field_pair(y1, u1, v1)
    let third = enc.encode_p_field_pair(y1, u1, v1)
    let good : Array[Byte] = []
    let broken : Array[Byte] = []
    for part in [header, first, second, third, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    for part in [header, first, m2e_test_damage_slice(second, 2, true), third, mpeg2_sequence_end()] { for byte in part { broken.push(byte) } }
    let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
    let (repaired, _) = m2e_decode_all(Bytes::from_array(broken))
    assert_eq(clean_errors, 0)
    assert_eq(repaired.length(), 3)
    assert_eq(repaired[1].concealed_macroblocks, 5)
    assert_true(repaired[1].corrupt)
    assert_true(!repaired[2].corrupt)
    let parity = if top_first { 0 } else { 1 }
    let mut motion_error = 0
    let mut zero_error = 0
    for row in 32..<64 {
      if row % 2 != parity { continue }
      for x in 16..<64 {
        let i = row * width + x
        let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
        let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
        motion_error += if a < 0 { -a } else { a }
        zero_error += if b < 0 { -b } else { b }
      }
    }
    assert_true(motion_error < zero_error)
    let mut chroma_motion_error = 0
    let mut chroma_zero_error = 0
    let start = if chroma == 0 { 16 } else { 32 }
    let end = if chroma == 0 { 32 } else { 64 }
    let left = if chroma == 2 { 16 } else { 8 }
    let right = if chroma == 2 { 64 } else { 32 }
    for plane in 0..<2 {
      for row in start..<end {
        if row % 2 != parity { continue }
        for x in left..<right {
          let i = width * height + plane * cw * ch + row * cw + x
          let a = repaired[1].data[i].to_int() - clean[1].data[i].to_int()
          let b = clean[0].data[i].to_int() - clean[1].data[i].to_int()
          chroma_motion_error += if a < 0 { -a } else { a }
          chroma_zero_error += if b < 0 { -b } else { b }
        }
      }
    }
    assert_true(chroma_motion_error < chroma_zero_error)
    for row in 0..<height {
      // The second field may legitimately reference the repaired first field.
      if row % 2 != parity || (row >= 32 && row < 64) { continue }
      for x in 0..<width { let i = row * width + x; assert_eq(repaired[1].data[i], clean[1].data[i]) }
    }
  }
}

///|
test "mpeg2 field concealment repairs only the missing field rows" {
  for top_first in [true, false] {
    let enc = Mpeg2Encoder::new(48, 64)
    enc.set_interlaced(true, top_field_first=top_first)
    let (y0, u0, v0) = m2e_gen_planes(48, 64, 0)
    let (y1, u1, v1) = m2e_gen_planes(48, 64, 1)
    let header = enc.sequence_header()
    let first = enc.encode_i_field_pair(y0, u0, v0)
    let second = enc.encode_p_field_pair(y1, u1, v1)
    let good : Array[Byte] = []
    for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { good.push(byte) } }
    let (clean, clean_errors) = m2e_decode_all(Bytes::from_array(good))
    assert_eq(clean_errors, 0)
    assert_eq(clean.length(), 2)
    assert_true(!clean[0].corrupt && !clean[1].corrupt)
    let damaged : Array[Byte] = []
    for part in [header, first, m2e_test_damage_slice(second, 2, true), mpeg2_sequence_end()] { for byte in part { damaged.push(byte) } }
    let (frames, _) = m2e_decode_all(Bytes::from_array(damaged))
    assert_eq(frames.length(), 2)
    assert_true(frames[1].corrupt)
    assert_eq(frames[1].concealed_macroblocks, 3)
    let parity = if top_first { 0 } else { 1 }
    for row in 0..<64 {
      for x in 0..<48 {
        let i = row * 48 + x
        assert_eq(frames[1].data[i], if row >= 32 && row % 2 == parity { clean[0].data[i] } else { clean[1].data[i] })
      }
    }
    for plane in 0..<2 {
      for row in 0..<32 {
        for x in 0..<24 {
          let i = 48 * 64 + plane * 24 * 32 + row * 24 + x
          assert_eq(frames[1].data[i], if row >= 16 && row % 2 == parity { clean[0].data[i] } else { clean[1].data[i] })
        }
      }
    }
  }
}

///|
test "mpeg2 concealment can be disabled while reporting corruption" {
  let enc = Mpeg2Encoder::new(48, 48)
  let (y0, u0, v0) = m2e_gen_planes(48, 48, 0)
  let (y1, u1, v1) = m2e_gen_planes(48, 48, 1)
  let header = enc.sequence_header()
  let first = enc.encode_frame(y0, u0, v0)
  let second = m2e_test_damage_slice(enc.encode_p_frame(y1, u1, v1), 2, true)
  let stream : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
  let dec = @mpeg12.Mpeg12Decoder::new()
  dec.set_error_concealment(false)
  let frames : Array[@mpeg12.Mpeg12Frame] = []
  for packet in m2e_split(Bytes::from_array(stream)) { for frame in dec.decode(packet) { frames.push(frame) } }
  for frame in dec.flush() { frames.push(frame) }
  assert_eq(frames.length(), 2)
  assert_true(frames[1].corrupt)
  assert_eq(frames[1].concealed_macroblocks, 0)
  for row in 16..<32 { for x in 0..<48 { assert_eq(frames[1].data[row * 48 + x], b'\x80') } }
}

///|
test "mpeg2 display metadata follows pictures through B frame reordering" {
  let enc = Mpeg2Encoder::new(48, 32)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let first = m2e_test_insert_before_slice(enc.encode_frame(y, u, v), m2e_test_display_offset(-16, 24))
  enc.set_temporal_reference(2)
  let future = m2e_test_insert_before_slice(enc.encode_p_frame(y, u, v), m2e_test_display_offset(32, -48))
  let middle = m2e_test_insert_before_slice(enc.encode_b_frame(y, u, v, temporal_reference=1), m2e_test_display_offset(-7, -9))
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), m2e_test_sequence_display(), first, future, middle, mpeg2_sequence_end()] {
    for byte in part { stream.push(byte) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 3)
  let offsets : Array[Array[(Int32, Int32)]] = [[(-16, 24)], [(-7, -9)], [(32, -48)]]
  for i in 0..<3 {
    assert_eq(frames[i].temporal_reference, i)
    assert_eq(frames[i].video_format, 5)
    assert_eq(frames[i].color_primaries, 1)
    assert_eq(frames[i].color_transfer, 16)
    assert_eq(frames[i].color_matrix, 9)
    assert_eq((frames[i].display_width, frames[i].display_height), (40, 24))
    assert_eq(frames[i].display_offsets, offsets[i])
  }
}

///|
test "mpeg2 display metadata rejects truncated extensions" {
  let enc = Mpeg2Encoder::new(48, 32)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let extras : Array[Byte] = []
  for part in [m2e_test_display_offset(-16, 24), b"\x00\x00\x01\xb5\x70"] { for byte in part { extras.push(byte) } }
  let picture = m2e_test_insert_before_slice(enc.encode_frame(y, u, v), Bytes::from_array(extras))
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), m2e_test_sequence_display(), b"\x00\x00\x01\xb5\x2b", picture, mpeg2_sequence_end()] {
    for byte in part { stream.push(byte) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 1)
  assert_eq((frames[0].display_width, frames[0].display_height), (40, 24))
  assert_eq((frames[0].color_primaries, frames[0].color_transfer, frames[0].color_matrix), (1, 16, 9))
  assert_eq(frames[0].display_offsets, [(-16, 24)])
}

///|
test "mpeg2 sequence display extension defaults unspecified colours" {
  let enc = Mpeg2Encoder::new(48, 32)
  let w = M2eWriter::new()
  w.start_code(0xB5)
  w.write(2, 4); w.write(3, 3); w.write(0, 1)
  w.write(42, 14); w.write(1, 1); w.write(28, 14)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), w.finish(), enc.encode_frame(y, u, v), mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].video_format, 3)
  assert_eq((frames[0].display_width, frames[0].display_height), (42, 28))
  assert_eq((frames[0].color_primaries, frames[0].color_transfer, frames[0].color_matrix), (2, 2, 2))
  assert_eq(frames[0].display_offsets, [])
}

///|
test "mpeg2 display offsets survive two field picture packets" {
  for top_first in [true, false] {
    let enc = Mpeg2Encoder::new(48, 32)
    enc.set_interlaced(true, top_field_first=top_first)
    let (y, u, v) = m2e_gen_planes(48, 32, 0)
    let pair = enc.encode_i_field_pair(y, u, v)
    let mut second = -1
    for i in 4..<(pair.length() - 3) {
      if pair[i] == b'\x00' && pair[i + 1] == b'\x00' && pair[i + 2] == b'\x01' && pair[i + 3] == b'\x00' { second = i; break }
    }
    assert_true(second > 0)
    let extra_first : Array[Byte] = []
    for part in [m2e_test_display_offset(-16, 24), m2e_test_user_data(b"GA94\x03\x41\xff\xfc\x11\x22\xff")] { for byte in part { extra_first.push(byte) } }
    let extra_last : Array[Byte] = []
    for part in [m2e_test_display_offset(32, -48), m2e_test_user_data(b"GA94\x03\x41\xff\xfd\x33\x44\xff"), m2e_test_user_data(b"DTG1\x40\x09")] { for byte in part { extra_last.push(byte) } }
    let first = m2e_test_insert_before_slice(pair[:second].to_owned(), Bytes::from_array(extra_first))
    let last = m2e_test_insert_before_slice(pair[second:].to_owned(), Bytes::from_array(extra_last))
    let stream : Array[Byte] = []
    for part in [enc.sequence_header(), m2e_test_sequence_display(), first, last, mpeg2_sequence_end()] { for byte in part { stream.push(byte) } }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].top_field_first, top_first)
    assert_eq(frames[0].display_offsets, [(-16, 24), (32, -48)])
    assert_eq(frames[0].a53_cc, b"\xfc\x11\x22\xfd\x33\x44")
    assert_eq(frames[0].afd, 9)
  }
}

///|
test "mpeg2 interlaced P frames use dual-prime prediction" {
  // FFmpeg N-92722-gf22fcd4483, interlaced 64x96 frame pictures.
  let cases = [
    (0, true, ["fc59390b459be5dad31a8364eae2c35b", "f5f82216c473ae58558fc58750b1e846", "d15ef0a7f358280e1596ded0a412ac4f"]),
    (0, false, ["b0b3ea6c57ba0e4cf3ea641ca6134630", "9cb7a1faa783d2f8735d45f31570f17b", "fd14055744321de895b0eec1711b6096"]),
    (1, true, ["5464174557b88fb9f625a0fb6bea6241", "1d7462f145f5187165d796e022df5161", "bf04b6c94ca9c71ce232db5ceaa29c11"]),
    (1, false, ["6b1189767557b2222f613ddca3fa306c", "961c869726f8b33e850ca8fa93e1f081", "02d5043d8837bb72a2a9ec57d6298357"]),
    (2, true, ["1604e74f2fec5619528f9f561bb1c88b", "3c97d9551c3e8adeb56b054d69f746e6", "72aa4eca6f4e324bcbb08d39af6ebaa3"]),
    (2, false, ["0fcd3a343ad8a669c8600dd7f9062e03", "06488ade1029d767549626a60eae9ad1", "16d3ccc3a2184d5b646a67062507df63"]),
  ]
  for (chroma, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(64, 96)
    let baseline = Mpeg2Encoder::new(64, 96)
    for e in [enc, baseline] {
      e.set_chroma_422(chroma == 1)
      e.set_chroma_444(chroma == 2)
      e.set_interlaced(true, top_field_first=top_first)
      e.set_field_motion(true)
      e.set_motion_search(true)
    }
    enc.set_frame_dual_prime(true)
    let cw = if chroma == 2 { 64 } else { 32 }
    let ch = if chroma == 0 { 48 } else { 96 }
    let stream : Array[Byte] = []
    for byte in enc.sequence_header() { stream.push(byte) }
    let mut dual_bytes = 0
    let mut base_bytes = 0
    for f in 0..<3 {
      let y = Bytes::makei(64 * 96, i => if f == 0 { if ((i / 64) % 2 == 0) == top_first { b'\x40' } else { b'\xc0' } } else { b'\x80' })
      let c = Bytes::make(cw * ch, b'\x80')
      let packet = if f == 0 { enc.encode_frame(y, c, c) } else { enc.encode_p_frame(y, c, c) }
      let base = if f == 0 { baseline.encode_frame(y, c, c) } else { baseline.encode_p_frame(y, c, c) }
      if f > 0 { dual_bytes += packet.length(); base_bytes += base.length() }
      for byte in packet { stream.push(byte) }
    }
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    let last = frames[2].data
    for i in 0..<(64 * 96) { assert_eq(last[i].to_int(), enc.ref_y[i]) }
    for i in 0..<(cw * ch) {
      assert_eq(last[64 * 96 + i].to_int(), enc.ref_u[i])
      assert_eq(last[64 * 96 + cw * ch + i].to_int(), enc.ref_v[i])
    }
    assert_true(dual_bytes < base_bytes)
  }
}

///|
test "mpeg2 dual-prime search finds nonzero differential vectors" {
  let width = 48
  let same = Array::make(width * width, 128)
  let other = Array::makei(width * width, i => {
    let x = i % width
    let y = i / width
    16 + (x * 13 + y * 11 + (x * y) % 31) % 220
  })
  let current = same.copy()
  for y in 16..<32 {
    for x in 16..<32 {
      let pos = y * width + x
      let half = (other[pos] + other[pos + 1] + 1) >> 1
      current[pos] = (128 + half + 1) >> 1
    }
  }
  let (vx, vy, dx, dy, _) = m2e_find_field_dual_prime(current, same, other, width, width, 16, 16, 4, true, 0)
  assert_eq((vx, vy, dx, dy), (0, 0, 1, 1))
  let (vx2, vy2, dx2, dy2, _) = m2e_find_field_dual_prime(current, same, other, width, width, 16, 16, 4, true, 1)
  assert_eq((vx2, vy2, dx2, dy2), (0, 0, 1, -1))
}

///|
test "mpeg2 dual-prime field motion handles textured chroma and half pixels" {
  // FFmpeg N-92722-gf22fcd4483 with 16x8 search enabled as a competing mode.
  let cases = [
    (0, true, ["b47101bea2bda29b21f8e67126bcac58", "14aab6940f5eadd2031da25d398d1ff9", "af3ba9f49e15b347b9665764a796501f"]),
    (0, false, ["07af9f58111426302c26054685e304ff", "ecf9c4092efe16b022f7acd93b53d97d", "71604facc35d8d42e2f91561dc854f72"]),
    (1, true, ["0b5d212a64a3f7408547cec993e7a8b1", "cbe8d9e912674bb4d0b173edd975381a", "fa0213f03b6e39660fdbbc7d6e21abbd"]),
    (1, false, ["31076fa02186157a9ccd89021cf5ab10", "88423f023424ce727d36403f9838a6fa", "8fedab0696c0a16172a90e961f894770"]),
    (2, true, ["2a8b5e8ad0b1ff16e0e7430e97efb9bd", "3a2ed492754dbbb368b342f85e16e6ed", "62c2775a143367cbeed17baa6250a4ca"]),
    (2, false, ["fdf9030001abe41ff4c7ae3afde92ca1", "e31f57ca96db8764a3d7d6258a664b2a", "9959d931bacaeeba178956da05182be8"]),
  ]
  for (chroma, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(64, 64)
    let baseline = Mpeg2Encoder::new(64, 64)
    for e in [enc, baseline] {
      e.set_chroma_422(chroma == 1)
      e.set_chroma_444(chroma == 2)
      e.set_interlaced(true, top_field_first=top_first)
      e.set_motion_search(true)
      e.set_motion_range(7)
      e.set_half_pel(true)
      e.set_field_16x8(true)
    }
    enc.set_field_dual_prime(true)
    let cw = if chroma == 2 { 64 } else { 32 }
    let ch = if chroma == 0 { 32 } else { 64 }
    let stream : Array[Byte] = []
    for byte in enc.sequence_header() { stream.push(byte) }
    let mut dual_bytes = 0
    let mut base_bytes = 0
    for f in 0..<3 {
      let planes : Array[Bytes] = []
      for (plane, sw, sh) in [(0, 64, 64), (1, cw, ch), (2, cw, ch)] {
        planes.push(Bytes::makei(sw * sh, i => {
          let row = i / sw
          let x = i % sw
          let odd = 32 + (x * (if plane == 0 { 9 } else { 5 }) + (row / 2) * (if plane == 0 { 7 } else { 3 }) + plane * 11) % 192
          if ((row % 2 == 0) == top_first) {
            if f == 0 { b'\x80' } else {
              let next = 32 + ((x + 1).min(sw - 1) * (if plane == 0 { 9 } else { 5 }) + (row / 2) * (if plane == 0 { 7 } else { 3 }) + plane * 11) % 192
              let q = if plane == 0 || chroma == 2 { (odd + next + 1) / 2 } else { odd }
              ((128 + q + 1) / 2).to_byte()
            }
          } else { odd.to_byte() }
        }))
      }
      let packet = if f == 0 { enc.encode_i_field_pair(planes[0], planes[1], planes[2]) } else { enc.encode_p_field_pair(planes[0], planes[1], planes[2]) }
      let base = if f == 0 { baseline.encode_i_field_pair(planes[0], planes[1], planes[2]) } else { baseline.encode_p_field_pair(planes[0], planes[1], planes[2]) }
      if f > 0 { dual_bytes += packet.length(); base_bytes += base.length() }
      for byte in packet { stream.push(byte) }
    }
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    assert_true(dual_bytes < base_bytes)
    let last = frames[2].data
    for i in 0..<(64 * 64) { assert_eq(last[i].to_int(), enc.ref_y[i]) }
    for i in 0..<(cw * ch) {
      assert_eq(last[64 * 64 + i].to_int(), enc.ref_u[i])
      assert_eq(last[64 * 64 + cw * ch + i].to_int(), enc.ref_v[i])
    }
  }
}

///|
test "mpeg2 P field dual-prime predicts from both field parities" {
  // FFmpeg N-92722-gf22fcd4483; both temporal fields contribute to prediction.
  let cases = [
    (0, true, ["f6b869ee79e5c184b437baabb4bc606c", "9cf5525a093a9bee3c55997464f4707e", "832bc84f4f1b2c5b82a3786646699e65"]),
    (0, false, ["52319e425d7a99ba84d6077da6cedbca", "98d82c2ae38198ce357154a47d99062b", "2e21d7d4c5afa8435692abb240cd5ed0"]),
    (1, true, ["b8024abbb7ed8bc2f813846e2e8470e4", "9acba705861cbb924f3cbca46aec231d", "8dd3152a6dcc04062d9fdf063b0605dc"]),
    (1, false, ["351a13c52dcb174b9311258eeb62e068", "0aae2a5e808e37a88cebab0688427957", "c061f99467a23a2e731b2acf13e5fe88"]),
    (2, true, ["f06a82b921756f2a447e0050e7236401", "168ab58e293ac9711503f5591e5fc44d", "14addf871438e79c064d6fb0a8df0a00"]),
    (2, false, ["40fd71bc4d2286bed004912c4dc1ee53", "379200815fe3d181c167abc7bc5435d2", "496e930c9be25c95d70e436608d6b6c3"]),
  ]
  for (chroma, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(48, 48)
    let baseline = Mpeg2Encoder::new(48, 48)
    for e in [enc, baseline] {
      e.set_chroma_422(chroma == 1)
      e.set_chroma_444(chroma == 2)
      e.set_interlaced(true, top_field_first=top_first)
      e.set_motion_search(true)
      e.set_motion_range(4)
    }
    enc.set_field_dual_prime(true)
    let cw = if chroma == 2 { 48 } else { 24 }
    let ch = if chroma == 0 { 24 } else { 48 }
    let stream : Array[Byte] = []
    for byte in enc.sequence_header() { stream.push(byte) }
    let mut dual_bytes = 0
    let mut base_bytes = 0
    for frame, (first, second) in [(64, 192), (128, 160), (144, 152)] {
      let y = Bytes::makei(48 * 48, i => (if ((i / 48) % 2 == 0) == top_first { first } else { second }).to_byte())
      let c = Bytes::make(cw * ch, b'\x80')
      let packet = if frame == 0 { enc.encode_i_field_pair(y, c, c) } else { enc.encode_p_field_pair(y, c, c) }
      let base = if frame == 0 { baseline.encode_i_field_pair(y, c, c) } else { baseline.encode_p_field_pair(y, c, c) }
      if frame > 0 { dual_bytes += packet.length(); base_bytes += base.length() }
      for byte in packet { stream.push(byte) }
    }
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    assert_true(dual_bytes < base_bytes)
  }
}

///|
fn m2e_split_field_planes(chroma : Int, f : Int) -> Array[Bytes] {
  let cw = if chroma == 2 { 64 } else { 32 }
  let ch = if chroma == 0 { 32 } else { 64 }
  let planes : Array[Bytes] = []
  for (plane, sw, sh) in [(0, 64, 64), (1, cw, ch), (2, cw, ch)] {
    let step = if plane == 0 || chroma == 2 { 4 } else { 2 }
    let half_height = if plane == 0 || chroma != 0 { 8 } else { 4 }
    planes.push(Bytes::makei(sw * sh, i => {
      let row = i / sw
      let shift = if f == 0 { 0 } else { (if (row / 2 / half_height) % 2 == 0 { step } else { -step }) * (if f == 1 { 1 } else { -1 }) }
      let x = (i % sw - shift).clamp(min=0, max=sw - 1)
      (16 + (x * 7 + row * 5 + ((x * row) >> 3) + plane * 37) % 220).to_byte()
    }))
  }
  planes
}

///|
test "mpeg2 16x8 B fields preserve future reference for later P fields" {
  let enc = Mpeg2Encoder::new(64, 64)
  enc.set_interlaced(true, top_field_first=false)
  enc.set_motion_search(true)
  enc.set_motion_range(15)
  enc.set_half_pel(true)
  enc.set_field_16x8(true)
  let a = m2e_split_field_planes(0, 0)
  let b = m2e_split_field_planes(0, 1)
  let c = m2e_split_field_planes(0, 2)
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), enc.encode_i_field_pair(a[0], a[1], a[2])] { for byte in part { stream.push(byte) } }
  enc.set_temporal_reference(3)
  for byte in enc.encode_p_field_pair(c[0], c[1], c[2]) { stream.push(byte) }
  let saved = enc.ref_y.copy()
  for tr in [1, 2] {
    for byte in enc.encode_b_field_pair(b[0], b[1], b[2], temporal_reference=tr) { stream.push(byte) }
    assert_eq(enc.ref_y, saved)
  }
  for byte in enc.encode_p_field_pair(a[0], a[1], a[2]) { stream.push(byte) }
  for byte in mpeg2_sequence_end() { stream.push(byte) }
  let expected = ["2dcb3f7b172c3e347d210a27d61f74eb", "c002dc7bf671ed6d9795060983ba921e", "c002dc7bf671ed6d9795060983ba921e", "5fa239de7e5bb95b775497cf16fb9921", "9e9005d711edc065a2c720783ff6348f"]
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 5)
  for i in 0..<5 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
}

///|
test "mpeg2 B fields encode independent 16x8 motion" {
  // FFmpeg N-92722-gf22fcd4483, including both field orders and half-pel motion.
  let cases = [
    (0, false, 7, true, ["2dcb3f7b172c3e347d210a27d61f74eb", "1f478ca6ae6da45756aed99bfe57536b", "fd84bff6291451e7652c16f665b9463a"]),
    (1, false, 7, true, ["34776cc4e2c67ed9933532b7da4c5f9a", "a4886884bb1dfb8d3a3568e727862d85", "a23cfb74bec70cf579bf81368476c501"]),
    (2, false, 7, true, ["4280971edc4e641bdd77534bf5edcdb3", "d218db6b7f39622964bb182358bb86f3", "7790b8cf09b2511864095f9465a4aa32"]),
    (0, true, 15, false, ["2dcb3f7b172c3e347d210a27d61f74eb", "c002dc7bf671ed6d9795060983ba921e", "5fa239de7e5bb95b775497cf16fb9921"]),
  ]
  for (chroma, half, range, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(64, 64)
    let baseline = Mpeg2Encoder::new(64, 64)
    for e in [enc, baseline] {
      e.set_chroma_422(chroma == 1)
      e.set_chroma_444(chroma == 2)
      e.set_interlaced(true, top_field_first=top_first)
      e.set_motion_search(true)
      e.set_motion_range(range)
      e.set_half_pel(half)
    }
    enc.set_field_16x8(true)
    let a = m2e_split_field_planes(chroma, 0)
    let b = m2e_split_field_planes(chroma, 1)
    let c = m2e_split_field_planes(chroma, 2)
    let stream : Array[Byte] = []
    for part in [enc.sequence_header(), enc.encode_i_field_pair(a[0], a[1], a[2])] { for byte in part { stream.push(byte) } }
    ignore(baseline.encode_i_field_pair(a[0], a[1], a[2]))
    enc.set_temporal_reference(2)
    baseline.set_temporal_reference(2)
    let future = enc.encode_p_field_pair(c[0], c[1], c[2])
    let base_future = baseline.encode_p_field_pair(c[0], c[1], c[2])
    for byte in future { stream.push(byte) }
    let saved = enc.ref_y.copy()
    let picture = enc.encode_b_field_pair(b[0], b[1], b[2], temporal_reference=1)
    let base_picture = baseline.encode_b_field_pair(b[0], b[1], b[2], temporal_reference=1)
    assert_eq(enc.ref_y, saved)
    assert_true(future.length() + picture.length() < base_future.length() + base_picture.length())
    for byte in picture { stream.push(byte) }
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
  }
}

///|
test "mpeg2 P fields encode independent 16x8 motion" {
  // FFmpeg N-92722-gf22fcd4483 decodes these field-picture streams.
  let cases = [
    (0, false, 7, true, ["2dcb3f7b172c3e347d210a27d61f74eb", "30b974e1989baba28502fa4705d150f3", "a919cfbc2bd4fbe63a74f146b9cbf728"]),
    (1, false, 7, true, ["34776cc4e2c67ed9933532b7da4c5f9a", "589241d7ee5748b2234a74bc7ba23d33", "97b29110bb7a07ff76e5b39108bdd41d"]),
    (2, false, 7, true, ["4280971edc4e641bdd77534bf5edcdb3", "7dcba447846d6f3cbde01b326d405bab", "0d923e88377251bcdd0f29ed0aafa2ed"]),
    (0, true, 15, false, ["2dcb3f7b172c3e347d210a27d61f74eb", "c2e9b3c708a2db6aae2a656c0a6ab386", "227e6fea9e5fe44fe74ce620d02305fe"]),
  ]
  for (chroma, half, range, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(64, 64)
    let baseline = Mpeg2Encoder::new(64, 64)
    for e in [enc, baseline] {
      e.set_chroma_422(chroma == 1)
      e.set_chroma_444(chroma == 2)
      e.set_interlaced(true, top_field_first=top_first)
      e.set_motion_search(true)
      e.set_motion_range(range)
      e.set_half_pel(half)
    }
    enc.set_field_16x8(true)
    let cw = if chroma == 2 { 64 } else { 32 }
    let ch = if chroma == 0 { 32 } else { 64 }
    let stream : Array[Byte] = []
    for b in enc.sequence_header() { stream.push(b) }
    let mut split_bytes = 0
    let mut base_bytes = 0
    for f in 0..<3 {
      let planes : Array[Bytes] = []
      for (plane, sw, sh) in [(0, 64, 64), (1, cw, ch), (2, cw, ch)] {
        let step = if plane == 0 || chroma == 2 { 4 } else { 2 }
        let half_height = if plane == 0 || chroma != 0 { 8 } else { 4 }
        planes.push(Bytes::makei(sw * sh, i => {
          let row = i / sw
          let shift = if f == 0 { 0 } else { (if (row / 2 / half_height) % 2 == 0 { step } else { -step }) * (if f == 1 { 1 } else { -1 }) }
          let x = (i % sw - shift).clamp(min=0, max=sw - 1)
          (16 + (x * 7 + row * 5 + ((x * row) >> 3) + plane * 37) % 220).to_byte()
        }))
      }
      let packet = if f == 0 { enc.encode_i_field_pair(planes[0], planes[1], planes[2]) } else { enc.encode_p_field_pair(planes[0], planes[1], planes[2]) }
      let base = if f == 0 { baseline.encode_i_field_pair(planes[0], planes[1], planes[2]) } else { baseline.encode_p_field_pair(planes[0], planes[1], planes[2]) }
      if f > 0 { split_bytes += packet.length(); base_bytes += base.length() }
      for b in packet { stream.push(b) }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    let last = frames[2].data
    for i in 0..<(64 * 64) { assert_eq(last[i].to_int(), enc.ref_y[i]) }
    for i in 0..<(cw * ch) {
      assert_eq(last[64 * 64 + i].to_int(), enc.ref_u[i])
      assert_eq(last[64 * 64 + cw * ch + i].to_int(), enc.ref_v[i])
    }
    assert_true(split_bytes < base_bytes)
  }
}

///|
test "mpeg2 B fields select opposite fields in both directions" {
  let enc = Mpeg2Encoder::new(48, 48)
  enc.set_interlaced(true, top_field_first=true)
  enc.set_motion_search(true)
  enc.set_motion_range(4)
  let first = Bytes::makei(48 * 48, i => if (i / 48) % 2 == 0 { b'\x40' } else { b'\x60' })
  let next = Bytes::makei(48 * 48, i => if (i / 48) % 2 == 0 { b'\x40' } else { b'\xc0' })
  let middle = Bytes::makei(48 * 48, i => if (i / 48) % 2 != 0 { b'\x40' } else if i % 48 < 16 { b'\x60' } else if i % 48 < 32 { b'\xc0' } else { b'\x90' })
  let c = Bytes::make(24 * 24, b'\x80')
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), enc.encode_i_field_pair(first, c, c)] { for b in part { stream.push(b) } }
  enc.set_temporal_reference(2)
  for b in enc.encode_p_field_pair(next, c, c) { stream.push(b) }
  for b in enc.encode_b_field_pair(middle, c, c, temporal_reference=1) { stream.push(b) }
  for b in mpeg2_sequence_end() { stream.push(b) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  let expected = ["9b8b75deb9f9037ab97e8d4b46188338", "b488faa702539a405be95184585d779c", "f6b869ee79e5c184b437baabb4bc606c"]
  assert_eq(errors, 0)
  assert_eq(frames.length(), 3)
  for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
}

///|
test "mpeg2 P fields select the opposite previous or current field" {
  let current = Array::make(16 * 16, 192)
  let same = Array::make(16 * 16, 64)
  let other = Array::make(16 * 16, 192)
  assert_eq(m2e_choose_field_reference(current, same, other, 16, 16, 0, 0, 4, false, 0), (0, 0, 1))
  let enc = Mpeg2Encoder::new(48, 48)
  let baseline = Mpeg2Encoder::new(48, 48)
  enc.set_interlaced(true, top_field_first=true)
  baseline.set_interlaced(true, top_field_first=true)
  enc.set_motion_search(true)
  let stream : Array[Byte] = []
  for b in enc.sequence_header() { stream.push(b) }
  let mut with_motion = 0
  let mut without_motion = 0
  for f in 0..<3 {
    let y = Bytes::makei(48 * 48, i => if f == 0 { if (i / 48) % 2 == 0 { b'\x40' } else { b'\xc0' } } else if f == 1 { b'\xc0' } else { b'\x40' })
    let c = Bytes::make(24 * 24, b'\x80')
    let packet = if f == 0 { enc.encode_i_field_pair(y, c, c) } else { enc.encode_p_field_pair(y, c, c) }
    let no_search = if f == 0 { baseline.encode_i_field_pair(y, c, c) } else { baseline.encode_p_field_pair(y, c, c) }
    if f > 0 { with_motion += packet.length(); without_motion += no_search.length() }
    for b in packet { stream.push(b) }
  }
  for b in mpeg2_sequence_end() { stream.push(b) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  let expected = ["f6b869ee79e5c184b437baabb4bc606c", "b909cae532f1d7e010995e16854736d0", "68e5bd198bd1700425172b08698646ac"]
  assert_eq(errors, 0)
  assert_eq(frames.length(), 3)
  for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
  assert_true(with_motion < without_motion)
}

///|
fn m2e_field_motion_planes(chroma : Int, frame : Int) -> Array[Bytes] {
  let cw = if chroma == 2 { 64 } else { 32 }
  let ch = if chroma == 0 { 32 } else { 64 }
  let planes : Array[Bytes] = []
  for (plane, sw, sh) in [(0, 64, 64), (1, cw, ch), (2, cw, ch)] {
    let dx = if plane == 0 || chroma == 2 { 2 * frame } else { frame }
    let dy = if plane == 0 || chroma != 0 { 4 * frame } else { 2 * frame }
    planes.push(Bytes::makei(sw * sh, i => {
      let x = (i % sw - dx).max(0)
      let row = i / sw
      let y = (row - dy).max(row % 2)
      (16 + (x * 7 + y * 5 + ((x * y) >> 3) + plane * 37) % 220).to_byte()
    }))
  }
  planes
}

///|
test "mpeg2 consecutive B field pairs retain motion references" {
  let enc = Mpeg2Encoder::new(64, 64)
  enc.set_interlaced(true, top_field_first=false)
  enc.set_motion_search(true)
  enc.set_motion_range(15)
  enc.set_half_pel(true)
  let a = m2e_field_motion_planes(0, 0)
  let b = m2e_field_motion_planes(0, 1)
  let c = m2e_field_motion_planes(0, 2)
  let stream : Array[Byte] = []
  for part in [enc.sequence_header(), enc.encode_i_field_pair(a[0], a[1], a[2])] { for byte in part { stream.push(byte) } }
  enc.set_temporal_reference(3)
  for byte in enc.encode_p_field_pair(c[0], c[1], c[2]) { stream.push(byte) }
  let reference = enc.ref_y.copy()
  for tr in [1, 2] {
    for byte in enc.encode_b_field_pair(b[0], b[1], b[2], temporal_reference=tr) { stream.push(byte) }
    assert_eq(enc.ref_y, reference)
  }
  for byte in mpeg2_sequence_end() { stream.push(byte) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  let expected = ["2dcb3f7b172c3e347d210a27d61f74eb", "9869110fdad2fc307dceab8ed4428582", "9869110fdad2fc307dceab8ed4428582", "09a5163efd812be4cc7039ebd0e3eee9"]
  assert_eq(errors, 0)
  assert_eq(frames.length(), 4)
  for i in 0..<4 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
}

///|
test "mpeg2 B field motion matches FFmpeg across chroma formats" {
  let cases = [
    (0, false, 7, true, ["2dcb3f7b172c3e347d210a27d61f74eb", "e71f662303f6320e5485fb8fa8e0cb36", "f9e4a9d2cd442a61db8615119426b8fc"]),
    (0, true, 7, true, ["2dcb3f7b172c3e347d210a27d61f74eb", "b31ba006af52636175b1c89a373335f4", "914a00fcae58263a4caeace1629b85d7"]),
    (0, true, 15, false, ["2dcb3f7b172c3e347d210a27d61f74eb", "9869110fdad2fc307dceab8ed4428582", "09a5163efd812be4cc7039ebd0e3eee9"]),
    (1, false, 7, true, ["34776cc4e2c67ed9933532b7da4c5f9a", "de60b48e6122638b351916306b3b20dd", "95b9abce497122d81fcf6612f03b6df8"]),
    (1, true, 7, true, ["34776cc4e2c67ed9933532b7da4c5f9a", "fb34dbf5b26a89433e0179b99ebabea3", "3abb990718a95d6606ba7e2d889c9f32"]),
    (2, false, 7, true, ["4280971edc4e641bdd77534bf5edcdb3", "27edb4eb5aecb12c5c3f87f7a29702c0", "fe948358536ae43cefcf99889365adc8"]),
    (2, true, 7, true, ["4280971edc4e641bdd77534bf5edcdb3", "81b4c6beba2fc3ef74e08c288cbcb47d", "0b839971014e853fd7716546b20bbe7d"]),
  ]
  for (chroma, half, range, top_first, expected) in cases {
    let enc = Mpeg2Encoder::new(64, 64)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    enc.set_interlaced(true, top_field_first=top_first)
    enc.set_motion_search(true)
    enc.set_motion_range(range)
    enc.set_half_pel(half)
    let a = m2e_field_motion_planes(chroma, 0)
    let b = m2e_field_motion_planes(chroma, 1)
    let c = m2e_field_motion_planes(chroma, 2)
    let stream : Array[Byte] = []
    for part in [enc.sequence_header(), enc.encode_i_field_pair(a[0], a[1], a[2])] { for byte in part { stream.push(byte) } }
    enc.set_temporal_reference(2)
    for byte in enc.encode_p_field_pair(c[0], c[1], c[2]) { stream.push(byte) }
    for byte in enc.encode_b_field_pair(b[0], b[1], b[2], temporal_reference=1) { stream.push(byte) }
    for byte in mpeg2_sequence_end() { stream.push(byte) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
  }
}
///|
test "mpeg2 P field motion matches FFmpeg across chroma formats" {
  // FFmpeg N-92722-gf22fcd4483; motion vectors include vertical field shifts.
  let cases = [
    (0, false, 7, true, ["2dcb3f7b172c3e347d210a27d61f74eb", "fd092e3796f6983124f6954433748986", "5c7e89880abba51795a911a6f61766e8"]),
    (0, true, 7, true, ["2dcb3f7b172c3e347d210a27d61f74eb", "78f54b133be92acf68b0970af4e5a649", "7ef37aefc9e42a001b0aafd92c3b3495"]),
    (0, true, 15, false, ["2dcb3f7b172c3e347d210a27d61f74eb", "82fb8e88084056a4ade00cab06153123", "e2f86f5304ab43bfd98cb7fef3491d9a"]),
    (1, false, 7, true, ["34776cc4e2c67ed9933532b7da4c5f9a", "55eea5f436ff8cc1d6a9c99885c77dff", "beb532e8396054982224af8e171ad908"]),
    (1, true, 7, true, ["34776cc4e2c67ed9933532b7da4c5f9a", "aa0d9caaa8496e0dc3c17ce600bd0435", "4e4d35f2cf7719682dc6bdf1843a8264"]),
    (2, false, 7, true, ["4280971edc4e641bdd77534bf5edcdb3", "6b5ff5699ba5e39ab9bcb4b9814516ba", "b41ffdd85180b3de246f5f2a81bd25fb"]),
    (2, true, 7, true, ["4280971edc4e641bdd77534bf5edcdb3", "c7b0d065b3425c1b2492adb7f1e30af0", "73681f96d9cef422133b2ae903bf6d7b"]),
  ]
  for (chroma, half, range, top_first, expected) in cases {
    let encoder = Mpeg2Encoder::new(64, 64)
    encoder.set_chroma_422(chroma == 1)
    encoder.set_chroma_444(chroma == 2)
    encoder.set_interlaced(true, top_field_first=top_first)
    encoder.set_motion_search(true)
    encoder.set_motion_range(range)
    encoder.set_half_pel(half)
    let cw = if chroma == 2 { 64 } else { 32 }
    let ch = if chroma == 0 { 32 } else { 64 }
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    for f in 0..<3 {
      let planes : Array[Bytes] = []
      for (plane, sw, sh) in [(0, 64, 64), (1, cw, ch), (2, cw, ch)] {
        let dx = if plane == 0 || chroma == 2 { 2 * f } else { f }
        let dy = if plane == 0 || chroma != 0 { 4 * f } else { 2 * f }
        planes.push(Bytes::makei(sw * sh, i => {
          let x = (i % sw - dx).max(0)
          let row = i / sw
          let y = (row - dy).max(row % 2)
          (16 + (x * 7 + y * 5 + ((x * y) >> 3) + plane * 37) % 220).to_byte()
        }))
      }
      let picture = if f == 0 { encoder.encode_i_field_pair(planes[0], planes[1], planes[2]) } else { encoder.encode_p_field_pair(planes[0], planes[1], planes[2]) }
      for b in picture { stream.push(b) }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    let last = frames[2].data
    for i in 0..<(64 * 64) { assert_eq(last[i].to_int(), encoder.ref_y[i]) }
    for i in 0..<(cw * ch) {
      assert_eq(last[64 * 64 + i].to_int(), encoder.ref_u[i])
      assert_eq(last[64 * 64 + cw * ch + i].to_int(), encoder.ref_v[i])
    }
  }
}
///|
test "mpeg2 P field residuals encode extra chroma blocks" {
  for (chroma, expected) in [(1, "6c4ae262d05021cb3e1579b91166e4a4"), (2, "4ffa238d53c8f0481ddd600e400d1929")] {
    let enc = Mpeg2Encoder::new(48, 32)
    enc.set_chroma_422(chroma == 1)
    enc.set_chroma_444(chroma == 2)
    enc.set_interlaced(true, top_field_first=true)
    let cw = if chroma == 2 { 48 } else { 24 }
    let y = Bytes::make(48 * 32, b'\x80')
    let u0 = Bytes::make(cw * 32, b'\x80')
    let u1 = Bytes::makei(cw * 32, i => if i / cw >= 16 && (chroma == 1 || i % cw % 16 >= 8) { b'\x86' } else { b'\x80' })
    let stream : Array[Byte] = []
    for part in [enc.sequence_header(), enc.encode_i_field_pair(y, u0, u0), enc.encode_p_field_pair(y, u1, u0), mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 2)
    assert_eq(m2e_md5(frames[1].data), expected)
  }
}

///|
test "mpeg2 P field residuals match FFmpeg in all chroma formats" {
  // FFmpeg N-92722-gf22fcd4483 with bottom field first.
  let cases = [
    (0, ["ac2dbf994730c9d0eeb0c6624973142a", "d12945ffa2370fe73bf4d52192f1aeb4", "b10f442881f4a194b4d488eb178c7677", "ff5364e0b2aa82c669e334db22178f7e"]),
    (1, ["76210843ab1bb085f7af7523a281b6f6", "9ea804238a148c8a7fc4e9c0a4a5371b", "ae0ed73c1d5bed426a366485802c8cf2", "3ec774b67c0815cfe697a72e3d1a4b06"]),
    (2, ["16d99bcc78a2cfaa7fc380f3ea75d900", "9514c488db29c28423eb79cae132320c", "161f292b4dcd3bbf6599977a1481c95b", "77724a4eb06c7763421b592c9e4113a3"]),
  ]
  for (chroma, expected) in cases {
    let encoder = Mpeg2Encoder::new(48, 32)
    encoder.set_chroma_422(chroma == 1)
    encoder.set_chroma_444(chroma == 2)
    encoder.set_interlaced(true, top_field_first=false)
    let cw = if chroma == 2 { 48 } else { 24 }
    let ch = if chroma == 0 { 16 } else { 32 }
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    for f in 0..<4 {
      let y = Bytes::make(48 * 32, (128 + 3 * f).to_byte())
      let u = Bytes::make(cw * ch, (128 + 6 * f).to_byte())
      let v = Bytes::make(cw * ch, (128 - 3 * f).to_byte())
      let picture = if f == 0 { encoder.encode_i_field_pair(y, u, v) } else { encoder.encode_p_field_pair(y, u, v) }
      for b in picture { stream.push(b) }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 4)
    for i in 0..<4 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    let last = frames[3].data
    for i in 0..<(48 * 32) { assert_eq(last[i].to_int(), encoder.ref_y[i]) }
    for i in 0..<(cw * ch) {
      assert_eq(last[48 * 32 + i].to_int(), encoder.ref_u[i])
      assert_eq(last[48 * 32 + cw * ch + i].to_int(), encoder.ref_v[i])
    }
  }
}

///|
test "mpeg2 B field pairs select forward backward and bidirectional prediction" {
  // FFmpeg N-92722-gf22fcd4483: each B-field macroblock matches one mode exactly.
  for (delta, middle_hash) in [(0, "e898a31d4b5ccd4630d56df05ad2a8b4"), (6, "ca55ac9f7a528c47cc531ec881cc262a")] {
  let enc = Mpeg2Encoder::new(48, 32)
  enc.set_interlaced(true, top_field_first=false)
  let past = Bytes::make(48 * 32, b'\x40')
  let future = Bytes::make(48 * 32, b'\xc0')
  let middle = Bytes::makei(48 * 32, i => ((if i % 48 < 16 { 64 } else if i % 48 < 32 { 192 } else { 128 }) + delta).to_byte())
  let c = Bytes::make(24 * 16, b'\x80')
  let stream : Array[Byte] = []
  for b in enc.sequence_header() { stream.push(b) }
  for b in enc.encode_i_field_pair(past, c, c) { stream.push(b) }
  enc.set_temporal_reference(2)
  for b in enc.encode_p_field_pair(future, c, c) { stream.push(b) }
  let picture = enc.encode_b_field_pair(middle, c, c, temporal_reference=1)
  assert_true(picture.length() < 100)
  for b in picture { stream.push(b) }
  for b in mpeg2_sequence_end() { stream.push(b) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 3)
  let expected = ["96ce12b192c04036b6b7250cf2f72371", middle_hash, "71dc96814a296621a9e1d91378949d10"]
  for i in 0..<3 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
  }
}

///|
test "mpeg2 B field pairs retain references and display order" {
  let expected = ["ac2dbf994730c9d0eeb0c6624973142a", "7060a45a81905b16f3c7f36235bf9b5d", "ac2dbf994730c9d0eeb0c6624973142a", "ac2dbf994730c9d0eeb0c6624973142a", "ac2dbf994730c9d0eeb0c6624973142a"]
  for top_first in [true, false] {
    let encoder = Mpeg2Encoder::new(48, 32)
    encoder.set_interlaced(true, top_field_first=top_first)
    let blank = Bytes::make(48 * 32, b'\x80')
    let changed = Bytes::makei(48 * 32, i => if i % 48 >= 16 && i % 48 < 32 { b'\xa0' } else { b'\x80' })
    let chroma = Bytes::make(24 * 16, b'\x80')
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    for b in encoder.encode_i_field_pair(blank, chroma, chroma) { stream.push(b) }
    encoder.set_temporal_reference(3)
    for b in encoder.encode_p_field_pair(blank, chroma, chroma) { stream.push(b) }
    let reference = encoder.ref_y.copy()
    for b in encoder.encode_b_field_pair(changed, chroma, chroma, temporal_reference=1) { stream.push(b) }
    for b in encoder.encode_b_field_pair(blank, chroma, chroma, temporal_reference=2) { stream.push(b) }
    assert_eq(encoder.ref_y, reference)
    assert_eq(encoder.temporal_reference, 4)
    for b in encoder.encode_p_field_pair(blank, chroma, chroma) { stream.push(b) }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 5)
    for i in 0..<5 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
  }
}

///|
test "mpeg2 P field pairs preserve unchanged and changed macroblocks" {
  // FFmpeg N-92722-gf22fcd4483 decodes these frames losslessly.
  let expected = ["ac2dbf994730c9d0eeb0c6624973142a", "7060a45a81905b16f3c7f36235bf9b5d", "ac2dbf994730c9d0eeb0c6624973142a", "ac2dbf994730c9d0eeb0c6624973142a"]
  for top_first in [true, false] {
    let encoder = Mpeg2Encoder::new(48, 32)
    encoder.set_interlaced(true, top_field_first=top_first)
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let mut p_size = 0
    for f in 0..<4 {
      let y = Bytes::makei(48 * 32, i => if f == 1 && i % 48 >= 16 && i % 48 < 32 { b'\xa0' } else { b'\x80' })
      let u = Bytes::make(24 * 16, b'\x80')
      let v = Bytes::make(24 * 16, b'\x80')
      let picture = if f == 0 { encoder.encode_i_field_pair(y, u, v) } else { encoder.encode_p_field_pair(y, u, v) }
      if f == 3 { p_size = picture.length() }
      for b in picture { stream.push(b) }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 4)
    for i in 0..<4 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    assert_true(p_size < 100)
  }
}

///|
test "mpeg2 paired intra field pictures reconstruct both field orders" {
  // FFmpeg N-92722-gf22fcd4483, decoded in the source pixel format.
  let cases = [
    (48, 32, 0, true, ["15b041a632b65673c4533c4a7d001a71", "0887a91b9af88a63e494ca08bf45d3c8"]),
    (40, 24, 0, false, ["489945bcf14d624518b553296d423311", "8a50ac3cc28748037258f9d6c01af34e"]),
    (41, 25, 0, true, ["8c85fd2a69481b662a35de8023df3a79", "8e76eaea2f082b2ec5f862cda3d498db"]),
    (48, 32, 1, false, ["26915638b07387b85e4d91d0c8e5b144", "45b40b87dcfc7d1c23b374593c836e4f"]),
    (48, 32, 2, true, ["6206f1f3f8ac32d46c48b3c95b5bfcaa", "4fc8d8c3dbfb4fa28f4b06b0b5c412e3"]),
  ]
  for (width, height, chroma, top_first, expected) in cases {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_422(chroma == 1)
    encoder.set_chroma_444(chroma == 2)
    encoder.set_interlaced(true, top_field_first=top_first)
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    for f in 0..<2 {
      let (y, u, v) = if chroma == 0 { m2e_gen_planes(width, height, f) } else if chroma == 1 { m2e_gen_422_planes(width, height, f) } else { m2e_gen_444_planes(width, height, f) }
      for b in encoder.encode_i_field_pair(y, u, v) { stream.push(b) }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 2)
    for i in 0..<2 { assert_eq(m2e_md5(frames[i].data), expected[i]) }
    let frame = frames[1].data
    let cw = if chroma == 2 { width } else { (width + 1) / 2 }
    let ch = if chroma == 0 { (height + 1) / 2 } else { height }
    let pw = encoder.mb_width * 16
    let pcw = encoder.mb_width * (if chroma == 2 { 16 } else { 8 })
    for row in 0..<height {
      for col in 0..<width { assert_eq(frame[row * width + col].to_int(), encoder.ref_y[row * pw + col]) }
    }
    for row in 0..<ch {
      for col in 0..<cw {
        let pos = row * cw + col
        assert_eq(frame[width * height + pos].to_int(), encoder.ref_u[row * pcw + col])
        assert_eq(frame[width * height + cw * ch + pos].to_int(), encoder.ref_v[row * pcw + col])
      }
    }
    let mixed = Mpeg2Encoder::new(width, height)
    mixed.set_chroma_422(chroma == 1)
    mixed.set_chroma_444(chroma == 2)
    mixed.set_interlaced(true, top_field_first=top_first)
    let reordered : Array[Byte] = []
    for b in mixed.sequence_header() { reordered.push(b) }
    let (y0, u0, v0) = if chroma == 0 { m2e_gen_planes(width, height, 0) } else if chroma == 1 { m2e_gen_422_planes(width, height, 0) } else { m2e_gen_444_planes(width, height, 0) }
    let (y1, u1, v1) = if chroma == 0 { m2e_gen_planes(width, height, 1) } else if chroma == 1 { m2e_gen_422_planes(width, height, 1) } else { m2e_gen_444_planes(width, height, 1) }
    for b in mixed.encode_i_field_pair(y0, u0, v0) { reordered.push(b) }
    mixed.set_temporal_reference(3)
    for b in mixed.encode_p_field_pair(y1, u1, v1) { reordered.push(b) }
    for b in mixed.encode_b_field_pair(y1, u1, v1, temporal_reference=1) { reordered.push(b) }
    for b in mixed.encode_b_field_pair(y0, u0, v0, temporal_reference=2) { reordered.push(b) }
    for b in mpeg2_sequence_end() { reordered.push(b) }
    let (mixed_frames, mixed_errors) = m2e_decode_all(Bytes::from_array(reordered))
    assert_eq(mixed_errors, 0)
    assert_eq(mixed_frames.length(), 4)
    let b_expected = if width == 40 {
      ["fa083d9377c76fe417e05f4593dcdad5", "9d65c6856160734651e0589e8e5d9d7c"]
    } else if width == 41 {
      ["6bc51e7d30d74d3255bc389e79c81e04", "6ecb44decab1925bdb5b6ac31a29f5a8"]
    } else if chroma == 0 {
      ["e64ea3affd774d428ea4d79ad8355e33", "090cc7941fe8d6796ab9a2220e8b35df"]
    } else if chroma == 1 {
      ["68306a5158cf1d25e91867a804252f21", "52418a4605cf13f7c5cfadaed26df1e9"]
    } else {
      ["ca6d9fc7e20db6e00dbc285b3ab1a5dd", "06c6274120adcbb234f2a82842c6f1fe"]
    }
    assert_eq(m2e_md5(mixed_frames[0].data), expected[0])
    assert_eq(m2e_md5(mixed_frames[1].data), b_expected[0])
    assert_eq(m2e_md5(mixed_frames[2].data), b_expected[1])
    assert_eq(m2e_md5(mixed_frames[3].data), expected[1])
  }
}

///|
test "mpeg2 4:2:2 I P and B pictures match FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483 decoded as yuv422p in display order.
  let cases = [
    (48, 32, 0, [
      "4744f2afddc03cd3a6de641396d72233", "b966df27ace36f4d1966164371369049",
      "612da249fa500de82207cbe392d19491", "9b2732568fb0d36236fafafefc724041",
      "0dbda9d41956a0dfcdf244cf79d9e158",
    ]),
    (48, 32, 1, [
      "4744f2afddc03cd3a6de641396d72233", "65fe6cce3b5e334ea0d1783636a08e1c",
      "1cffe2f03d321c37961635597886d073", "c3347f202e219511f9fd54d9e2928824",
      "eea779246f85375582b5482f962cd103",
    ]),
    (48, 32, 2, [
      "4744f2afddc03cd3a6de641396d72233", "ba36af5cfbbe234e83161386e1d78b35",
      "8e04565946618110d1269ab1ac16e144", "9b2732568fb0d36236fafafefc724041",
      "227b2deeb19c0a8a7dbca72d3b9a05db",
    ]),
    (40, 24, 2, [
      "41d5bac1a65078aba27ab70034a0f427", "15d4466f9dc60bfb231de448b9f88631",
      "0e5b39865d8b388bcdb32b12862ed03a", "d121d5b9562ac89cfe92485e8039b388",
      "3236a7b6ee521af46a324f06b7140531",
    ]),
    (41, 25, 2, [
      "20676d16ca3dd5a95325dda19b70ec5b", "2046d637bd0f54974d3d9b9d0f3f7dab",
      "f49b2dd7ab40b3cb52d3eb09bb3dff47", "b89c422126bc4cd9ba539c52173b210f",
      "5ebc732c08169c72a5533a6688ba4fc4",
    ]),
  ]
  for (width, height, mode, expected) in cases {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_422(true)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    let inputs = Array::makei(5, frame => m2e_gen_422_planes(width, height, frame))
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    for b in first { stream.push(b) }
    if mode == 2 {
      encoder.set_temporal_reference(3)
      let (y3, u3, v3) = inputs[3]
      let future = encoder.encode_p_frame(y3, u3, v3)
      for b in future { stream.push(b) }
      for frame in 1..<3 {
        let (y, u, v) = inputs[frame]
        let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
        for b in picture { stream.push(b) }
      }
      let (y4, u4, v4) = inputs[4]
      let last = encoder.encode_p_frame(y4, u4, v4)
      for b in last { stream.push(b) }
    } else {
      for frame in 1..<5 {
        let (y, u, v) = inputs[frame]
        let picture = if mode == 0 {
          encoder.encode_frame(y, u, v)
        } else {
          encoder.encode_p_frame(y, u, v)
        }
        for b in picture { stream.push(b) }
      }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(frame.pix_fmt, "yuv422p")
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 4:2:2 P picture codes lower chroma blocks independently" {
  let encoder = Mpeg2Encoder::new(16, 16)
  encoder.set_chroma_422(true)
  let y = Bytes::make(256, b'\x50')
  let u0 = Bytes::make(128, b'\x60')
  let v0 = Bytes::make(128, b'\x80')
  let u1 = Bytes::from_array(Array::makei(128, i => if i < 64 { b'\x60' } else { b'\x74' }))
  let v1 = Bytes::from_array(Array::makei(128, i => if i < 64 { b'\x80' } else { b'\x94' }))
  let header = encoder.sequence_header()
  let first = encoder.encode_frame(y, u0, v0)
  let second = encoder.encode_p_frame(y, u1, v1)
  let stream : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 2)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv422p.
  assert_eq(m2e_md5(frames[0].data), "2bbd0135232e609d22bf6d4a7743d4ec")
  assert_eq(m2e_md5(frames[1].data), "faed16fc19dca4d6cdeac0c43bff9673")
}

///|
test "mpeg2 4:4:4 I P and B pictures match FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p in display order.
  let cases = [
    (48, 32, 0, [
      "f1304e2baf2c08cea21ce1d15a76df67", "666bf639b882f1aeb53afdca30477160",
      "4ff2d4940f38247ceab44fe10e047c0a", "77449d3d9af350afeac6a1bcb8ebede3",
      "0a1b959d13d7d88fbfe89fc5148ecc3b",
    ]),
    (48, 32, 1, [
      "f1304e2baf2c08cea21ce1d15a76df67", "666bf639b882f1aeb53afdca30477160",
      "31dd2bb0ca7e4e7efc9f2b388cec4422", "77449d3d9af350afeac6a1bcb8ebede3",
      "37c9528361bfa32247a9e1a2ed9f0004",
    ]),
    (48, 32, 2, [
      "f1304e2baf2c08cea21ce1d15a76df67", "666bf639b882f1aeb53afdca30477160",
      "0d06830180d086a6c587198b40ddeb51", "77449d3d9af350afeac6a1bcb8ebede3",
      "37c9528361bfa32247a9e1a2ed9f0004",
    ]),
    (40, 24, 2, [
      "037724124e8e80bcd57c418dc57417fe", "8bb23039d9da3e012684d7cb7e60b22d",
      "fb8a4ba77bd7b76cf2293c8b0137516d", "91e62a911f5159c8cf85cefc7068a0de",
      "39e7459cff892f3b8dec232a8bb44b50",
    ]),
    (41, 25, 2, [
      "8962e4278bebb6017b62169fb4796d94", "460e3b01c062049d1f3fbc30943b2d38",
      "4e9144ad75991c05daa59f9479d30ab6", "60fd3813a6c510c33898131cefab2bd4",
      "8950dd684fc6a28b1783768ef6e62ce9",
    ]),
  ]
  for (width, height, mode, expected) in cases {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_444(true)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    let inputs = Array::makei(5, frame => m2e_gen_444_planes(width, height, frame))
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    for b in first { stream.push(b) }
    if mode == 2 {
      encoder.set_temporal_reference(3)
      let (y3, u3, v3) = inputs[3]
      let future = encoder.encode_p_frame(y3, u3, v3)
      for b in future { stream.push(b) }
      for frame in 1..<3 {
        let (y, u, v) = inputs[frame]
        let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
        for b in picture { stream.push(b) }
      }
      let (y4, u4, v4) = inputs[4]
      let last = encoder.encode_p_frame(y4, u4, v4)
      for b in last { stream.push(b) }
    } else {
      for frame in 1..<5 {
        let (y, u, v) = inputs[frame]
        let picture = if mode == 0 {
          encoder.encode_frame(y, u, v)
        } else {
          encoder.encode_p_frame(y, u, v)
        }
        for b in picture { stream.push(b) }
      }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(frame.pix_fmt, "yuv444p")
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 4:4:4 P picture codes separate chroma blocks" {
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p.
  let cases = [
    (8, 0, "1b3ea835cfbab7af2e6d5200d73d8170"),
    (0, 8, "e33a6a70753f505283207ca579d058e7"),
    (8, 8, "292a857a2985c43ac26e1993a75d1df8"),
  ]
  for (x0, y0, expected) in cases {
    let encoder = Mpeg2Encoder::new(16, 16)
    encoder.set_chroma_444(true)
    let y = Bytes::make(256, b'\x50')
    let u0 = Bytes::make(256, b'\x60')
    let v = Bytes::make(256, b'\x80')
    let u1 = Bytes::from_array(Array::makei(256, i => {
      let x = i % 16
      let row = i / 16
      if x >= x0 && x < x0 + 8 && row >= y0 && row < y0 + 8 {
        b'\x74'
      } else {
        b'\x60'
      }
    }))
    let header = encoder.sequence_header()
    let first = encoder.encode_frame(y, u0, v)
    let second = encoder.encode_p_frame(y, u1, v)
    let stream : Array[Byte] = []
    for part in [header, first, second, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 2)
    assert_eq(m2e_md5(frames[0].data), "4e62a9cbdbb2e864025272a0dfc7771e")
    assert_eq(m2e_md5(frames[1].data), expected)
  }
}

///|
test "mpeg2 interlaced frame pictures preserve field order" {
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p or yuv422p.
  for chroma_422 in [false, true] {
    for top_first in [false, true] {
      let encoder = Mpeg2Encoder::new(48, 32)
      encoder.set_chroma_422(chroma_422)
      encoder.set_interlaced(true, top_field_first=top_first)
      let inputs = Array::makei(4, frame => {
        if chroma_422 {
          m2e_gen_422_planes(48, 32, frame)
        } else {
          m2e_gen_planes(48, 32, frame)
        }
      })
      let stream : Array[Byte] = []
      for b in encoder.sequence_header() { stream.push(b) }
      let (y0, u0, v0) = inputs[0]
      let first = encoder.encode_frame(y0, u0, v0)
      encoder.set_temporal_reference(2)
      let (y2, u2, v2) = inputs[2]
      let future = encoder.encode_p_frame(y2, u2, v2)
      let (y1, u1, v1) = inputs[1]
      let middle = encoder.encode_b_frame(y1, u1, v1, temporal_reference=1)
      let (y3, u3, v3) = inputs[3]
      let last = encoder.encode_p_frame(y3, u3, v3)
      for part in [first, future, middle, last, mpeg2_sequence_end()] {
        for b in part { stream.push(b) }
      }
      let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
      assert_eq(errors, 0)
      let expected = if chroma_422 {
        [
          "4744f2afddc03cd3a6de641396d72233",
          "246967bffda84d4e9097e82024c06d42",
          "612da249fa500de82207cbe392d19491",
          "9b2732568fb0d36236fafafefc724041",
        ]
      } else {
        [
          "1c144594a21b6cf1a7fd5a9320bc6a06",
          "4de9e3f4cae4bad31bb08ccd9c325add",
          "35dc30ed8c452acf77ef961adfa12c20",
          "55a239d71821f3678482068efee0a220",
        ]
      }
      assert_eq(frames.length(), expected.length())
      for i, frame in frames {
        assert_eq(frame.interlaced_frame, true)
        assert_eq(frame.top_field_first, top_first)
        assert_eq(frame.progressive_sequence, false)
        assert_eq(m2e_md5(frame.data), expected[i])
      }
    }
  }
}

///|
test "mpeg2 4:4:4 interlaced motion matches FFmpeg" {
  let width = 41
  let height = 25
  let inputs = Array::makei(5, frame => m2e_gen_444_planes(width, height, frame))
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p.
  let expected = [
    "8962e4278bebb6017b62169fb4796d94",
    "460e3b01c062049d1f3fbc30943b2d38",
    "4e9144ad75991c05daa59f9479d30ab6",
    "60fd3813a6c510c33898131cefab2bd4",
    "8950dd684fc6a28b1783768ef6e62ce9",
  ]
  for top_first in [false, true] {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_444(true)
    encoder.set_interlaced(true, top_field_first=top_first)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(3)
    let (y3, u3, v3) = inputs[3]
    let future = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future] { for b in part { stream.push(b) } }
    for frame in 1..<3 {
      let (y, u, v) = inputs[frame]
      let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
      for b in picture { stream.push(b) }
    }
    let (y4, u4, v4) = inputs[4]
    let last = encoder.encode_p_frame(y4, u4, v4)
    for part in [last, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(frame.interlaced_frame, true)
      assert_eq(frame.top_field_first, top_first)
      assert_eq(frame.pix_fmt, "yuv444p")
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 field DCT I P and B pictures match FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483, decoded in display order.
  let cases = [
    (0, 48, 32, [
      "0638f6a518d307cbdf4fe689c3ea7393", "2a29801d58ba59350cad32b0cf42ad7f",
      "fcaa3a4865ddf23beafd84b5441826a1", "e637c67df62be944e1291a1aca13d6c4",
      "4ae05b4f42eba66ce3689fcfb7dfcb18",
    ]),
    (1, 48, 32, [
      "26915638b07387b85e4d91d0c8e5b144", "ad01b1f76d365cef6c3adb703cf5ee38",
      "dc0637cc72c7903ab5ebb3ae81decab0", "b3926bd627feb79b3d6884f3a97fb050",
      "fef4b0eca4db69ae476e113b3c39907b",
    ]),
    (2, 48, 32, [
      "6206f1f3f8ac32d46c48b3c95b5bfcaa", "4fc8d8c3dbfb4fa28f4b06b0b5c412e3",
      "f707396a720e390e64f131d7e4c6a21d", "418449490d3e5388f4f64af9186f0839",
      "b8a715381aa4730a3366f0d90d5472b5",
    ]),
    (0, 41, 25, [
      "adef95711d147676e7d18c8de39068aa", "46e90d0f9c812cda989d98a073cddaf3",
      "c36874caf03764513e4879d45501b047", "249f1ade5951c8b06c6c9c10e2cb6400",
      "0a7556d1a25b5d47d924fe31d9f1ddad",
    ]),
    (1, 41, 25, [
      "bf6c8d7927a5846c21dfb60e90254eae", "ebc1604ed9e5bc5abfe3bd4ef286f611",
      "3d913a17664e520691b8ef5e192cb7b4", "50a7ef2bea824ad4f3a374afeee75134",
      "6f1ac3840bf772fdee58b53b1915a88a",
    ]),
    (2, 41, 25, [
      "7f4b0489ac76f420e61e61565c14b147", "ec7834dd2c07d8b60754272ac1c94bc6",
      "3e58cd37acc35cb1a8dd8470eea32a9a", "544394e1c06ff67301fcfd860e68335b",
      "34ec42647a6627bc962a365ddfdc1e65",
    ]),
  ]
  for (format, width, height, expected) in cases {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_422(format == 1)
    encoder.set_chroma_444(format == 2)
    encoder.set_interlaced(true, top_field_first=true)
    encoder.set_field_dct(true)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    let inputs = Array::makei(5, frame => {
      if format == 0 {
        m2e_gen_planes(width, height, frame)
      } else if format == 1 {
        m2e_gen_422_planes(width, height, frame)
      } else {
        m2e_gen_444_planes(width, height, frame)
      }
    })
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(3)
    let (y3, u3, v3) = inputs[3]
    let future = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future] { for b in part { stream.push(b) } }
    for frame in 1..<3 {
      let (y, u, v) = inputs[frame]
      let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
      for b in picture { stream.push(b) }
    }
    let (y4, u4, v4) = inputs[4]
    let last = encoder.encode_p_frame(y4, u4, v4)
    for part in [last, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(frame.interlaced_frame, true)
      assert_eq(frame.top_field_first, true)
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 field DCT handles skipped and zero-motion blocks" {
  // FFmpeg N-92722-gf22fcd4483, decoded in display order.
  let cases = [
    (0, false, "0b81dd2434a1701c9c991f3461fe0288", "d675dff94a58586f27e5ad2dd2ce0b2a"),
    (1, false, "5a769250b560540de34a451220a1296d", "8ba50729a41a7a0c4adc3629c04f5865"),
    (2, false, "eac61d63c8d1a07e7d5ad89088fa9dd7", "5c7c0ab7cadddbafe096dae367b4e268"),
    (0, true, "0b81dd2434a1701c9c991f3461fe0288", "d675dff94a58586f27e5ad2dd2ce0b2a"),
    (1, true, "5a769250b560540de34a451220a1296d", "8ba50729a41a7a0c4adc3629c04f5865"),
    (2, true, "eac61d63c8d1a07e7d5ad89088fa9dd7", "5c7c0ab7cadddbafe096dae367b4e268"),
  ]
  for (format, field_motion, unchanged, changed) in cases {
    let encoder = Mpeg2Encoder::new(32, 32)
    encoder.set_chroma_422(format == 1)
    encoder.set_chroma_444(format == 2)
    encoder.set_interlaced(true, top_field_first=false)
    encoder.set_field_dct(true)
    encoder.set_field_motion(field_motion)
    let cw = if format == 2 { 32 } else { 16 }
    let ch = if format == 0 { 16 } else { 32 }
    let inputs = Array::makei(4, frame => {
      let y = Bytes::from_array(Array::makei(32 * 32, i => {
        (80 + (if frame == 3 && (i / 32) % 2 != 0 { 20 } else { 0 })).to_byte()
      }))
      let u = Bytes::from_array(Array::makei(cw * ch, i => {
        (96 + (if frame == 3 && (i / cw) % 2 != 0 { 20 } else { 0 })).to_byte()
      }))
      let v = Bytes::from_array(Array::makei(cw * ch, i => {
        (128 + (if frame == 3 && (i / cw) % 2 != 0 { 20 } else { 0 })).to_byte()
      }))
      (y, u, v)
    })
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(2)
    let (y2, u2, v2) = inputs[2]
    let future = encoder.encode_p_frame(y2, u2, v2)
    let (y1, u1, v1) = inputs[1]
    let middle = encoder.encode_b_frame(y1, u1, v1, temporal_reference=1)
    let (y3, u3, v3) = inputs[3]
    let last = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future, middle, last, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 4)
    for i, frame in frames {
      assert_eq(frame.interlaced_frame, true)
      assert_eq(frame.top_field_first, false)
      assert_eq(m2e_md5(frame.data), if i == 3 { changed } else { unchanged })
    }
  }
}

///|
test "mpeg2 field motion searches each parity independently" {
  let width = 64
  let height = 64
  let reference = Array::makei(width * height, i => {
    let x = i % width
    let y = i / width
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  let current = Array::make(width * height, 0)
  let vectors = [(3, 1), (-4, -2)]
  for field in 0..<2 {
    let (dx, dy) = vectors[field]
    for y in 0..<8 {
      for x in 0..<16 {
        let destination = ((8 + y) * 2 + field) * width + 16 + x
        let source = ((8 + dy + y) * 2 + field) * width + 16 + dx + x
        current[destination] = reference[source]
      }
    }
  }
  for field in 0..<2 {
    let (dx, dy) = vectors[field]
    assert_eq(
      m2e_find_field_motion(current, reference, width, height, 16, 8, field, 6, false),
      (dx * 2, dy * 2, field),
    )
  }
}

///|
test "mpeg2 field motion encodes opposite-parity references" {
  let width = 16
  let reference = Array::makei(width * width, i => if (i / width) % 2 == 0 { b'\x40' } else { b'\xc0' })
  let swapped = Array::makei(width * width, i => if (i / width) % 2 == 0 { b'\xc0' } else { b'\x40' })
  let first_plane = Bytes::from_array(reference)
  let second_plane = Bytes::from_array(swapped)
  let encoder = Mpeg2Encoder::new(width, width)
  encoder.set_chroma_444(true)
  encoder.set_interlaced(true)
  encoder.set_field_dct(true)
  encoder.set_field_motion(true)
  encoder.set_motion_search(true)
  let header = encoder.sequence_header()
  let first = encoder.encode_frame(first_plane, first_plane, first_plane)
  let second = encoder.encode_p_frame(second_plane, second_plane, second_plane)
  let mut slice = -1
  for i in 0..<(second.length() - 6) {
    if second[i] == b'\x00' && second[i + 1] == b'\x00' &&
      second[i + 2] == b'\x01' && second[i + 3] == b'\x01' {
      slice = i + 4
      break
    }
  }
  assert_true(slice >= 0)
  let read_bits = fn(offset : Int, count : Int) -> Int {
    let mut value = 0
    for bit in offset..<(offset + count) {
      let byte = second[slice + bit / 8].to_int()
      value = (value << 1) | ((byte >> (7 - bit % 8)) & 1)
    }
    value
  }
  assert_eq(read_bits(7, 3), 1) // P motion-only macroblock
  assert_eq(read_bits(10, 2), 1) // field motion
  assert_eq(read_bits(12, 6), 0b111011) // opposite fields, zero vectors
  let stream : Array[Byte] = []
  for part in [header, first, second, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 2)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p.
  assert_eq(m2e_md5(frames[0].data), "eece95af0e19e49eede765b120d0636d")
  assert_eq(m2e_md5(frames[1].data), "9870c274e71eeb1698e29cf6365f944c")
}

///|
test "mpeg2 field motion refines half-pixel shifts" {
  let width = 64
  let height = 64
  let reference = Array::makei(width * height, i => {
    let x = i % width
    let y = i / width
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  for (vx, vy) in [(-1, -1), (-1, 1), (1, -1), (1, 1)] {
    let current = Array::make(width * height, 0)
    for field in 0..<2 {
      for y in 0..<8 {
        for x in 0..<16 {
          let pos = ((8 + y) * 2 + field) * width + 16 + x
          current[pos] = m2e_field_prediction(reference, width, 16 + x, 8 + y, field, vx, vy)
        }
      }
      assert_eq(
        m2e_find_field_motion(current, reference, width, height, 16, 8, field, 6, true),
        (vx, vy, field),
      )
    }
  }
}

///|
test "mpeg2 field motion I P and B pictures match FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483, decoded in display order.
  let cases = [
    (0, 48, 32, false, [
      "1c144594a21b6cf1a7fd5a9320bc6a06", "0bf72d5187ee4e9028e394581641f1be",
      "4c69ba25aa48c6701fa267f018470b77", "e950f8189890f120661a0cc7cdc70b6c",
      "69422013527ec134792b6f2f2260f11a",
    ]),
    (0, 48, 32, true, [
      "0638f6a518d307cbdf4fe689c3ea7393", "19b782cdf2a6f9b78423ec41b33de2d6",
      "b0227b4081afe527ee078141d670ba56", "4d9815e7420105ed24cc3c3a1622fe62",
      "7fa9a34ba137ea5b1def38fdcba1804d",
    ]),
    (0, 41, 25, false, [
      "b9129a545eb299f975b31253d162d6d5", "d68c15bd719cdc52979b99f597c40562",
      "fddeef6e9983f8db7b98dfdaa06de6f9", "852273b7d264c8fea1735ebc5d107ec1",
      "dfa1b251f3d49bbbefd162abdc97dd1f",
    ]),
    (0, 41, 25, true, [
      "adef95711d147676e7d18c8de39068aa", "8dc0bfcdce317c2cf3d00ad8e3e79998",
      "1aa95ff06ab2228af69a76e518f5e48d", "8792ca1b8322df4f7abecc36d3563ec1",
      "aca690f708120ca9311f1c9e9a4267b3",
    ]),
    (1, 41, 25, false, [
      "20676d16ca3dd5a95325dda19b70ec5b", "579b7b22bf98cbeb0b867cebb0f2306e",
      "619c566d306e7778b2efe8f24d8a0360", "b89c422126bc4cd9ba539c52173b210f",
      "21a0e7838b9cb85772c550de75433a6a",
    ]),
    (1, 41, 25, true, [
      "bf6c8d7927a5846c21dfb60e90254eae", "0d0e5ede4344eb3f1696cfe56eb1c7f1",
      "3a979413977b87aeff0a93dc460fcbbc", "50a7ef2bea824ad4f3a374afeee75134",
      "fa280e7ecac42f08096802026185f024",
    ]),
    (2, 41, 25, false, [
      "8962e4278bebb6017b62169fb4796d94", "460e3b01c062049d1f3fbc30943b2d38",
      "4e9144ad75991c05daa59f9479d30ab6", "60fd3813a6c510c33898131cefab2bd4",
      "51339ea088e496e78cc046ca42d16652",
    ]),
    (2, 41, 25, true, [
      "7f4b0489ac76f420e61e61565c14b147", "ec7834dd2c07d8b60754272ac1c94bc6",
      "3e58cd37acc35cb1a8dd8470eea32a9a", "544394e1c06ff67301fcfd860e68335b",
      "987edcd6201e755b222f292bbbee0e4b",
    ]),
  ]
  for (format, width, height, field_dct, expected) in cases {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_422(format == 1)
    encoder.set_chroma_444(format == 2)
    encoder.set_interlaced(true, top_field_first=true)
    encoder.set_field_motion(true)
    encoder.set_field_dct(field_dct)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    let inputs = Array::makei(5, frame => {
      if format == 0 {
        m2e_gen_planes(width, height, frame)
      } else if format == 1 {
        m2e_gen_422_planes(width, height, frame)
      } else {
        m2e_gen_444_planes(width, height, frame)
      }
    })
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(3)
    let (y3, u3, v3) = inputs[3]
    let future = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future] { for b in part { stream.push(b) } }
    for frame in 1..<3 {
      let (y, u, v) = inputs[frame]
      let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
      for b in picture { stream.push(b) }
    }
    let (y4, u4, v4) = inputs[4]
    let last = encoder.encode_p_frame(y4, u4, v4)
    for part in [last, mpeg2_sequence_end()] { for b in part { stream.push(b) } }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(frame.interlaced_frame, true)
      assert_eq(frame.top_field_first, true)
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 independent field vectors match FFmpeg" {
  let width = 96
  let height = 64
  let shifts = [
    [(0, 0), (0, 0)], [(3, 1), (-4, -2)], [(-2, -1), (3, 1)],
    [(4, 2), (-3, -1)], [(0, 0), (1, 0)],
  ]
  let inputs = Array::makei(5, frame => {
    let planes : Array[Bytes] = []
    for plane in 0..<3 {
      let pixels : Array[Byte] = []
      for row in 0..<height {
        let field = row % 2
        let (dx, dy) = shifts[frame][field]
        let field_y = (row / 2 + dy).clamp(min=0, max=height / 2 - 1)
        let yy = field_y * 2 + field
        for col in 0..<width {
          let xx = (col + dx).clamp(min=0, max=width - 1)
          let value = if plane == 0 {
            16 + (xx * 7 + yy * 5 + ((xx * yy) >> 3) + frame * 3) % 220
          } else if plane == 1 {
            48 + (xx * 8 + yy * 6 + frame * 11 + 37) % 160
          } else {
            48 + (xx * 9 + yy * 7 + frame * 11 + 74) % 160
          }
          pixels.push(value.to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    planes
  })
  let encoder = Mpeg2Encoder::new(width, height)
  encoder.set_chroma_444(true)
  encoder.set_interlaced(true, top_field_first=true)
  encoder.set_field_motion(true)
  encoder.set_field_dct(true)
  encoder.set_motion_search(true)
  encoder.set_half_pel(true)
  encoder.set_motion_range(15)
  let stream : Array[Byte] = []
  for b in encoder.sequence_header() { stream.push(b) }
  let first = encoder.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2])
  encoder.set_temporal_reference(3)
  let future = encoder.encode_p_frame(inputs[3][0], inputs[3][1], inputs[3][2])
  for part in [first, future] { for b in part { stream.push(b) } }
  for frame in 1..<3 {
    let picture = encoder.encode_b_frame(
      inputs[frame][0], inputs[frame][1], inputs[frame][2],
      temporal_reference=frame,
    )
    for b in picture { stream.push(b) }
  }
  let last = encoder.encode_p_frame(inputs[4][0], inputs[4][1], inputs[4][2])
  for part in [last, mpeg2_sequence_end()] { for b in part { stream.push(b) } }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p.
  let expected = [
    "eacf49f3fb1a79f9b9dedacd3b12d79b", "cecd2d60b199bb24bf3d027c8f70caca",
    "39b4f1116a26881afff608342d0a88ca", "2d13fd613e5b5e957052fdff54485e0a",
    "2428e100b2e6f9d65738493f49f5bca7",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(frame.interlaced_frame, true)
    assert_eq(frame.top_field_first, true)
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 B picture searches independent backward field vectors" {
  let width = 96
  let height = 64
  let inputs = Array::makei(3, frame => {
    let planes : Array[Bytes] = []
    for plane in 0..<3 {
      let pixels : Array[Byte] = []
      for row in 0..<height {
        let field = row % 2
        let (dx, dy) = if frame != 1 {
          (0, 0)
        } else if field == 0 {
          (3, 1)
        } else {
          (-4, -2)
        }
        let yy = (row / 2 + dy).clamp(min=0, max=height / 2 - 1) * 2 + field
        for col in 0..<width {
          let xx = (col + dx).clamp(min=0, max=width - 1)
          let value = if frame == 0 {
            32
          } else if plane == 0 {
            16 + (xx * 7 + yy * 5 + ((xx * yy) >> 3)) % 220
          } else if plane == 1 {
            48 + (xx * 8 + yy * 6 + 37) % 160
          } else {
            48 + (xx * 9 + yy * 7 + 74) % 160
          }
          pixels.push(value.to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    planes
  })
  let encoder = Mpeg2Encoder::new(width, height)
  encoder.set_chroma_444(true)
  encoder.set_interlaced(true)
  encoder.set_field_dct(true)
  encoder.set_field_motion(true)
  encoder.set_motion_search(true)
  encoder.set_half_pel(true)
  encoder.set_motion_range(15)
  let header = encoder.sequence_header()
  let first = encoder.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2])
  encoder.set_temporal_reference(2)
  let future = encoder.encode_p_frame(inputs[2][0], inputs[2][1], inputs[2][2])
  let middle = encoder.encode_b_frame(
    inputs[1][0], inputs[1][1], inputs[1][2], temporal_reference=1,
  )
  let baseline = Mpeg2Encoder::new(width, height)
  baseline.set_chroma_444(true)
  baseline.set_interlaced(true)
  baseline.set_field_dct(true)
  baseline.set_field_motion(true)
  ignore(baseline.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2]))
  baseline.set_temporal_reference(2)
  ignore(baseline.encode_p_frame(inputs[2][0], inputs[2][1], inputs[2][2]))
  let without_search = baseline.encode_b_frame(
    inputs[1][0], inputs[1][1], inputs[1][2], temporal_reference=1,
  )
  assert_true(middle.length() < without_search.length())
  let stream : Array[Byte] = []
  for part in [header, first, future, middle, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p.
  let expected = [
    "dc5313900ab8e31c0e59aa0e1512131e",
    "7db43c3f50169c288f493479d1a37606",
    "eacf49f3fb1a79f9b9dedacd3b12d79b",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames { assert_eq(m2e_md5(frame.data), expected[i]) }
}

///|
test "mpeg2 field DCT with custom matrices matches FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483, decoded in display order.
  let cases = [
    (0, 48, 32, false, [
      "546c576a5458a178ed1b56b43fe1ae55", "4b164e26df2dcdfb2d9744a33ea1e28f",
      "e75081122daaa2ae079d40da14a69702", "6efe296923bda3685cd8a5e8202f9e50",
      "d34674435c93d8c104e38624dd55d2aa",
    ]),
    (1, 41, 25, false, [
      "ea7757e45dc67dc2a74158ec545fd5d9", "4a7add8f8706ce319cfbf3fe9f8f0ee4",
      "769a2885599e0dc34d9443f9de525e6b", "6c6da831fba3b2e582963ab09c6c5b1b",
      "00915e2769e5be3e43657090af22198d",
    ]),
    (2, 41, 25, false, [
      "00151200bd3dc8ad2cf51ace40cfe038", "6f0a485c014699fd99f7a920f648d485",
      "7ffcaad2157a73ce7d84666a6e52ec2c", "f04cd12611b5e33bb877b160148998fd",
      "6356e94ed1cea5de71d5c1bc0b7aa3ba",
    ]),
    (2, 41, 25, true, [
      "00151200bd3dc8ad2cf51ace40cfe038", "6f0a485c014699fd99f7a920f648d485",
      "7ffcaad2157a73ce7d84666a6e52ec2c", "f04cd12611b5e33bb877b160148998fd",
      "739e64f9c43405276fc84aaec1e24057",
    ]),
  ]
  for (format, width, height, field_motion, expected) in cases {
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_chroma_422(format == 1)
    encoder.set_chroma_444(format == 2)
    encoder.set_interlaced(true, top_field_first=false)
    encoder.set_field_dct(true)
    encoder.set_field_motion(field_motion)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    if field_motion { encoder.set_motion_range(15) }
    encoder.set_intra_matrix(Array::makei(64, i => if i == 0 { 8 } else { 12 + (i * 7) % 52 }))
    encoder.set_inter_matrix(Array::makei(64, i => 16 + (i * 11) % 48))
    let inputs = Array::makei(5, frame => {
      if format == 0 {
        m2e_gen_planes(width, height, frame)
      } else if format == 1 {
        m2e_gen_422_planes(width, height, frame)
      } else {
        m2e_gen_444_planes(width, height, frame)
      }
    })
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(3)
    let (y3, u3, v3) = inputs[3]
    let future = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future] { for b in part { stream.push(b) } }
    for frame in 1..<3 {
      let (y, u, v) = inputs[frame]
      let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
      for b in picture { stream.push(b) }
    }
    let (y4, u4, v4) = inputs[4]
    let last = encoder.encode_p_frame(y4, u4, v4)
    for part in [last, mpeg2_sequence_end()] { for b in part { stream.push(b) } }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(frame.interlaced_frame, true)
      assert_eq(frame.top_field_first, false)
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 custom quantizer matrices match FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p, yuv422p and yuv444p.
  let cases = [
    (0, 0, [
      "ca92263bcb792d3eb66bb5b6044b22ba", "7981fae58833bf0b066346b98df45f5f",
      "1c2fe233ff8df5d70e951db84a74a8c1", "89af4b49b57316388f7cbb7e8b2c5647",
      "b394841d8e74871427193d46d80ab83e",
    ]),
    (1, 0, [
      "46db64603f70696a39f005462d16b227", "ef2ef6827e834ac9a999ce608a32c888",
      "03de0057bc222e07d03cca73d2796cf3", "361f57f1dc201623f58e0ee857db4023",
      "8a23e4df5816a18b130931f2bbec4b63",
    ]),
    (2, 0, [
      "e10aeb81580b63435643931019d69dbd", "fc75453717ec31287e80e73c9d1415ca",
      "fa7015b9d0d1c60917b637af821ea5e4", "d1699b7c9584afa6f6528146b0c5d1a1",
      "87da2bf8967e8ac1fced581536b10243",
    ]),
    (0, 1, [
      "ca92263bcb792d3eb66bb5b6044b22ba", "717296d2f0b28171898479f6e81eefe2",
      "b6adea9b3a6ec825df40515c447bdcfa", "036e10c269e20959907270507af1f095",
      "9d5063f4ad8813814f59ef03eac8792d",
    ]),
    (0, 2, [
      "1c144594a21b6cf1a7fd5a9320bc6a06", "07cbd8a64c37cc20e13810df8db88459",
      "cc54ba42f33b2ed5bc1b6deb547dc36d", "8324e732a7f946728a92328267274754",
      "3b77abb77178239f6905c9dad0afc389",
    ]),
  ]
  for (format, matrix_mode, expected) in cases {
    let encoder = Mpeg2Encoder::new(48, 32)
    encoder.set_chroma_422(format == 1)
    encoder.set_chroma_444(format == 2)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    let intra = Array::makei(64, i => if i == 0 { 8 } else { 12 + (i * 7) % 52 })
    let inter = Array::makei(64, i => 16 + (i * 11) % 48)
    if matrix_mode != 2 { encoder.set_intra_matrix(intra) }
    if matrix_mode != 1 { encoder.set_inter_matrix(inter) }
    intra[5] = 255
    inter[5] = 255
    let inputs = Array::makei(5, frame => {
      if format == 0 {
        m2e_gen_planes(48, 32, frame)
      } else if format == 1 {
        m2e_gen_422_planes(48, 32, frame)
      } else {
        m2e_gen_444_planes(48, 32, frame)
      }
    })
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(3)
    let (y3, u3, v3) = inputs[3]
    let future = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future] { for b in part { stream.push(b) } }
    for frame in 1..<3 {
      let (y, u, v) = inputs[frame]
      let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
      for b in picture { stream.push(b) }
    }
    let (y4, u4, v4) = inputs[4]
    let last = encoder.encode_p_frame(y4, u4, v4)
    for part in [last, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 extreme quantizer matrices match FFmpeg" {
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv444p.
  let cases = [
    (1, [
      "eb45b8652adfe70f29ad02b96cc44a40", "902d2ebd529254d7577c524c85387b92",
      "3bb692bbbceb8edb8a2603d9732963bf", "7eb62bf8066946a1c11e94d3172f2793",
      "f4a189d432d11b105686c44ee374ad57",
    ]),
    (31, [
      "d24a350fca24de7f5875c9d2200b6666", "b99dc2a93e22c9cc8cc58ff5a4e9781a",
      "5bef2c68d2cc9f9095a4df636068531e", "22f859d5708335cb3fa662ace4ffe155",
      "15eccb8d2a8af69bcd6cb9016b9fdaea",
    ]),
  ]
  for (q, expected) in cases {
    let encoder = Mpeg2Encoder::new(41, 25)
    encoder.set_chroma_444(true)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    encoder.set_quantiser_scale_code(q)
    encoder.set_intra_matrix(Array::makei(64, i => {
      if i == 0 { 8 } else if i % 2 == 0 { 1 } else { 255 }
    }))
    encoder.set_inter_matrix(Array::makei(64, i => if i % 2 == 0 { 255 } else { 1 }))
    let inputs = Array::makei(5, frame => m2e_gen_444_planes(41, 25, frame))
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let (y0, u0, v0) = inputs[0]
    let first = encoder.encode_frame(y0, u0, v0)
    encoder.set_temporal_reference(3)
    let (y3, u3, v3) = inputs[3]
    let future = encoder.encode_p_frame(y3, u3, v3)
    for part in [first, future] { for b in part { stream.push(b) } }
    for frame in 1..<3 {
      let (y, u, v) = inputs[frame]
      let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
      for b in picture { stream.push(b) }
    }
    let (y4, u4, v4) = inputs[4]
    let last = encoder.encode_p_frame(y4, u4, v4)
    for part in [last, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
fn m2e_encode_fixture(
  w : Int,
  h : Int,
  frames : Int,
  q : Int,
) -> Bytes raise {
  let enc = Mpeg2Encoder::new(w, h)
  enc.set_quantiser_scale_code(q)
  let out : Array[Byte] = []
  for b in enc.sequence_header() {
    out.push(b)
  }
  for f in 0..<frames {
    let (y, u, v) = m2e_gen_planes(w, h, f)
    for b in enc.encode_frame(y, u, v) {
      out.push(b)
    }
  }
  for b in mpeg2_sequence_end() {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn m2e_md5(data : Bytes) -> String {
  let ctx = @shared.av_md5_alloc()
  @shared.av_md5_init(ctx)
  @shared.av_md5_update(ctx, data, data.length())
  let digest = FixedArray::make(16, b'\x00')
  @shared.av_md5_final(ctx, digest)
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
fn m2e_split(es : Bytes) -> Array[Bytes] {
  let out : Array[Bytes] = []
  let n = es.length()
  let mut start = 0
  let mut have_picture = false
  for i in 0..<(n - 3) {
    if es[i].to_int() == 0 && es[i + 1].to_int() == 0 && es[i + 2].to_int() == 1 {
      let code = es[i + 3].to_int()
      if code == 0x00 {
        have_picture = true
      }
      if have_picture && (code == 0xB3 || code == 0xB8 || code == 0x00) {
        out.push(es[start:i].to_owned())
        start = i
        have_picture = code == 0x00
      }
    }
  }
  if start < n {
    out.push(es[start:].to_owned())
  }
  out
}

///|
fn m2e_decode_all(es : Bytes) -> (Array[@mpeg12.Mpeg12Frame], Int) {
  let dec = @mpeg12.Mpeg12Decoder::new()
  let got : Array[@mpeg12.Mpeg12Frame] = []
  for p in m2e_split(es) {
    for f in dec.decode(p) {
      got.push(f)
    }
  }
  for f in dec.flush() {
    got.push(f)
  }
  (got, dec.error_count())
}

///|
test "mpeg2 B pictures retain reference and display order" {
  let enc = Mpeg2Encoder::new(48, 32)
  let (y0, u0, v0) = m2e_gen_planes(48, 32, 0)
  let (y1, u1, v1) = m2e_gen_planes(48, 32, 1)
  let (y2, u2, v2) = m2e_gen_planes(48, 32, 2)
  let (y3, u3, v3) = m2e_gen_planes(48, 32, 3)
  let header = enc.sequence_header()
  let first = enc.encode_frame(y0, u0, v0)
  enc.set_temporal_reference(2)
  let future = enc.encode_p_frame(y2, u2, v2)
  let ref_y = enc.ref_y.copy()
  let ref_u = enc.ref_u.copy()
  let ref_v = enc.ref_v.copy()
  let middle = enc.encode_b_frame(y1, u1, v1, temporal_reference=1)
  assert_eq(enc.ref_y, ref_y)
  assert_eq(enc.ref_u, ref_u)
  assert_eq(enc.ref_v, ref_v)
  let last = enc.encode_p_frame(y3, u3, v3)
  let stream : Array[Byte] = []
  for part in [header, first, future, middle, last, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  assert_eq(frames.length(), 4)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p in display order.
  let expected = [
    "1c144594a21b6cf1a7fd5a9320bc6a06",
    "4de9e3f4cae4bad31bb08ccd9c325add",
    "35dc30ed8c452acf77ef961adfa12c20",
    "55a239d71821f3678482068efee0a220",
  ]
  for i in 0..<4 {
    assert_eq(frames[i].pict_type, [1, 3, 2, 2][i])
    assert_eq(frames[i].temporal_reference, i)
    assert_eq(m2e_md5(frames[i].data), expected[i])
  }
}

///|
test "mpeg2 B picture matches FFmpeg and preserves references" {
  let encoder = Mpeg2Encoder::new(48, 32)
  encoder.set_motion_search(true)
  let (y, u, v) = m2e_gen_planes(48, 32, 0)
  let header = encoder.sequence_header()
  let first = encoder.encode_frame(y, u, v)
  encoder.set_temporal_reference(2)
  let future = encoder.encode_p_frame(y, u, v)
  let current_ref = encoder.ref_y.copy()
  let previous_ref = encoder.previous_y.copy()
  let current_u = encoder.ref_u.copy()
  let current_v = encoder.ref_v.copy()
  let previous_u = encoder.previous_u.copy()
  let previous_v = encoder.previous_v.copy()
  let middle = encoder.encode_b_frame(y, u, v, temporal_reference=1)
  assert_true(middle.length() < first.length())
  assert_eq(encoder.ref_y, current_ref)
  assert_eq(encoder.previous_y, previous_ref)
  assert_eq(encoder.ref_u, current_u)
  assert_eq(encoder.ref_v, current_v)
  assert_eq(encoder.previous_u, previous_u)
  assert_eq(encoder.previous_v, previous_v)
  let last = encoder.encode_p_frame(y, u, v)
  let stream : Array[Byte] = []
  for part in [header, first, future, middle, last, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  let expected = [
    "1c144594a21b6cf1a7fd5a9320bc6a06",
    "c1d3602d854b7944d0e59bf0d2ce93e9",
    "73c4f9bc0027625f22617cb0d92de90c",
    "cf38d3a20d3b6f7044e0ac65f2788190",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(frame.pict_type, [1, 3, 2, 2][i])
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 consecutive B pictures match FFmpeg in display order" {
  let encoder = Mpeg2Encoder::new(48, 32)
  let inputs : Array[(Bytes, Bytes, Bytes)] = []
  for frame in 0..<7 {
    inputs.push(m2e_gen_planes(48, 32, frame % 4))
  }
  let stream : Array[Byte] = []
  for b in encoder.sequence_header() { stream.push(b) }
  let (y0, u0, v0) = inputs[0]
  let first = encoder.encode_frame(y0, u0, v0)
  for b in first { stream.push(b) }
  encoder.set_temporal_reference(4)
  let (y4, u4, v4) = inputs[4]
  let future = encoder.encode_p_frame(y4, u4, v4)
  for b in future { stream.push(b) }
  for frame in 1..<4 {
    let (y, u, v) = inputs[frame]
    let picture = encoder.encode_b_frame(y, u, v, temporal_reference=frame)
    for b in picture { stream.push(b) }
  }
  encoder.set_temporal_reference(6)
  let (y6, u6, v6) = inputs[6]
  let last_reference = encoder.encode_p_frame(y6, u6, v6)
  for b in last_reference { stream.push(b) }
  let (y5, u5, v5) = inputs[5]
  let last_b = encoder.encode_b_frame(y5, u5, v5, temporal_reference=5)
  for part in [last_b, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p in display order.
  let expected = [
    "1c144594a21b6cf1a7fd5a9320bc6a06",
    "c8bd79ce2aecc001b1ba93d7a44f6ea5",
    "35dc30ed8c452acf77ef961adfa12c20",
    "55a239d71821f3678482068efee0a220",
    "73c4f9bc0027625f22617cb0d92de90c",
    "4de9e3f4cae4bad31bb08ccd9c325add",
    "35dc30ed8c452acf77ef961adfa12c20",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(frame.temporal_reference, i)
    assert_eq(frame.pict_type, [1, 3, 3, 3, 2, 3, 2][i])
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 B pictures select backward and bidirectional macroblocks" {
  for (sample, bidirectional) in [(192, false), (128, true)] {
    let encoder = Mpeg2Encoder::new(16, 16)
    let first_y = Bytes::make(256, b'\x40')
    let first_c = Bytes::make(64, b'\x40')
    let future_y = Bytes::make(256, b'\xc0')
    let future_c = Bytes::make(64, b'\xc0')
    let header = encoder.sequence_header()
    let first = encoder.encode_frame(first_y, first_c, first_c)
    encoder.set_temporal_reference(2)
    let future = encoder.encode_p_frame(future_y, future_c, future_c)
    let y = Bytes::make(256, sample.to_byte())
    let c = Bytes::make(64, sample.to_byte())
    let packet = encoder.encode_b_frame(y, c, c, temporal_reference=1)
    let mut slice = -1
    for i in 0..<(packet.length() - 5) {
      if packet[i] == b'\x00' && packet[i + 1] == b'\x00' &&
        packet[i + 2] == b'\x01' && packet[i + 3] == b'\x01' {
        slice = i + 4
        break
      }
    }
    assert_true(slice >= 0)
    let first_bit = packet[slice].to_int() & 1
    let next = packet[slice + 1].to_int()
    if bidirectional {
      assert_eq((first_bit << 1) | (next >> 7), 2) // B forward + backward
    } else {
      assert_eq((first_bit << 2) | (next >> 6), 2) // B backward
    }
    let stream : Array[Byte] = []
    for part in [header, first, future, packet, mpeg2_sequence_end()] {
      for b in part { stream.push(b) }
    }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    assert_eq(frames.length(), 3)
    // Decoded by FFmpeg N-92722-gf22fcd4483.
    assert_eq(
      m2e_md5(frames[1].data),
      if bidirectional {
        "02b5d5d5ba2a5de00017b31c40c527bc"
      } else {
        "9fed7584c10bc57410d525b6a45b6e70"
      },
    )
  }
}

///|
test "mpeg2 B picture searches nonzero backward motion" {
  let width = 96
  let height = 64
  let inputs : Array[Array[Bytes]] = []
  for frame in 0..<3 {
    let planes : Array[Bytes] = []
    for (w, h, seed) in [(width, height, 1), (width / 2, height / 2, 2), (width / 2, height / 2, 3)] {
      let pixels : Array[Byte] = []
      let mb_width = if w == width { 16 } else { 8 }
      for y in 0..<h {
        for x in 0..<w {
          let luma_shift = if frame != 1 {
            0
          } else if (x / mb_width) % 2 == 0 {
            14
          } else {
            -14
          }
          let shift = if w == width { luma_shift } else { luma_shift / 2 }
          let xx = (x + shift).clamp(min=0, max=w - 1)
          let value = if frame == 0 {
            32
          } else {
            (xx * 7 + y * 5 + ((xx * y) >> 3) + seed * 37) % 180 + 30
          }
          pixels.push(value.to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    inputs.push(planes)
  }
  let encoder = Mpeg2Encoder::new(width, height)
  encoder.set_motion_search(true)
  encoder.set_motion_range(15)
  let header = encoder.sequence_header()
  let first = encoder.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2])
  encoder.set_temporal_reference(2)
  let future = encoder.encode_p_frame(inputs[2][0], inputs[2][1], inputs[2][2])
  let middle = encoder.encode_b_frame(inputs[1][0], inputs[1][1], inputs[1][2], temporal_reference=1)
  let baseline = Mpeg2Encoder::new(width, height)
  ignore(baseline.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2]))
  baseline.set_temporal_reference(2)
  ignore(baseline.encode_p_frame(inputs[2][0], inputs[2][1], inputs[2][2]))
  let without_search = baseline.encode_b_frame(inputs[1][0], inputs[1][1], inputs[1][2], temporal_reference=1)
  assert_true(middle.length() < without_search.length())
  let stream : Array[Byte] = []
  for part in [header, first, future, middle, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // Decoded by FFmpeg N-92722-gf22fcd4483 as yuv420p.
  let expected = [
    "1d5418e7b3bec7af0018879b12fa3bed",
    "cabcf09efdbdd8a919fa43c222db07d5",
    "87614ce86d46c8741ada5106ddd8cef5",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 motion search finds odd and six pixel displacements" {
  let stride = 48
  let height = 48
  let reference = Array::makei(stride * height, i => {
    let x = i % stride
    let y = i / stride
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  for (dx, dy) in [(-6, -6), (-6, 6), (6, -6), (6, 6), (-3, 1), (1, -3), (3, 5), (-5, -1)] {
    let current = Array::make(stride * height, 0)
    for y in 0..<16 {
      for x in 0..<16 {
        current[(16 + y) * stride + 16 + x] =
          reference[(16 + dy + y) * stride + 16 + dx + x]
      }
    }
    assert_eq(m2e_find_motion(current, reference, stride, height, 16, 16, 6), (dx, dy))
  }
}

///|
test "mpeg2 motion search finds wide displacements" {
  let stride = 48
  let reference = Array::makei(stride * stride, i => {
    let x = i % stride
    let y = i / stride
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  for (dx, dy) in [(-15, -14), (-14, 15), (15, -14), (14, 15)] {
    let current = Array::make(stride * stride, 0)
    for y in 0..<16 {
      for x in 0..<16 {
        current[(16 + y) * stride + 16 + x] =
          reference[(16 + dy + y) * stride + 16 + dx + x]
      }
    }
    assert_eq(m2e_find_motion(current, reference, stride, stride, 16, 16, 15), (dx, dy))
  }
}

///|
test "mpeg2 chroma prediction interpolates signed odd displacements" {
  let stride = 8
  let plane = Array::makei(stride * 8, i => {
    (i % stride) * 10 + (i / stride) * 20
  })
  assert_eq(m2e_halfpel_prediction(plane, stride, 3, 3, 1, 0), 95)
  assert_eq(m2e_halfpel_prediction(plane, stride, 3, 3, -1, 0), 85)
  assert_eq(m2e_halfpel_prediction(plane, stride, 3, 3, 0, 1), 100)
  assert_eq(m2e_halfpel_prediction(plane, stride, 3, 3, 0, -1), 80)
  assert_eq(m2e_halfpel_prediction(plane, stride, 3, 3, 1, -1), 85)
}

///|
test "mpeg2 half-pixel refinement finds signed diagonal shifts" {
  let stride = 48
  let reference = Array::makei(stride * stride, i => {
    let x = i % stride
    let y = i / stride
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  for (vx, vy) in [(-1, -1), (-1, 1), (1, -1), (1, 1)] {
    let current = Array::make(stride * stride, 0)
    for y in 0..<16 {
      for x in 0..<16 {
        current[(16 + y) * stride + 16 + x] =
          m2e_halfpel_prediction(reference, stride, 16 + x, 16 + y, vx, vy)
      }
    }
    assert_eq(
      m2e_refine_half_motion(current, reference, stride, stride, 16, 16, 6, 0, 0),
      (vx, vy),
    )
  }
}

///|
test "mpeg2 half-pixel P and B pictures match FFmpeg" {
  let width = 64
  let height = 48
  let inputs : Array[Array[Bytes]] = []
  for (vx, vy) in [(0, 0), (1, 1), (-1, 1), (3, -1), (-3, -1)] {
    let planes : Array[Bytes] = []
    for (w, h, seed) in [(width, height, 1), (width / 2, height / 2, 2), (width / 2, height / 2, 3)] {
      let base = Array::makei(w * h, i => {
        let x = i % w
        let y = i / w
        (x * 7 + y * 5 + ((x * y) >> 3) + seed * 37) % 180 + 30
      })
      let pixels : Array[Byte] = []
      for y in 0..<h {
        for x in 0..<w {
          let x0 = (x + (vx >> 1)).clamp(min=0, max=w - 1)
          let x1 = (x + (vx >> 1) + 1).clamp(min=0, max=w - 1)
          let y0 = (y + (vy >> 1)).clamp(min=0, max=h - 1)
          let y1 = (y + (vy >> 1) + 1).clamp(min=0, max=h - 1)
          let a = base[y0 * w + x0]
          let value = if (vx & 1) != 0 && (vy & 1) != 0 {
            (a + base[y0 * w + x1] + base[y1 * w + x0] + base[y1 * w + x1] + 2) >> 2
          } else if (vx & 1) != 0 {
            (a + base[y0 * w + x1] + 1) >> 1
          } else if (vy & 1) != 0 {
            (a + base[y1 * w + x0] + 1) >> 1
          } else {
            a
          }
          pixels.push(value.to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    inputs.push(planes)
  }
  for mode in [0, 1, 2] {
    let use_b = mode != 0
    let encoder = Mpeg2Encoder::new(width, height)
    encoder.set_motion_search(true)
    encoder.set_half_pel(true)
    if mode == 2 { encoder.set_motion_range(15) }
    let stream : Array[Byte] = []
    for b in encoder.sequence_header() { stream.push(b) }
    let first = encoder.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2])
    for b in first { stream.push(b) }
    if use_b {
      encoder.set_temporal_reference(3)
      let future = encoder.encode_p_frame(inputs[3][0], inputs[3][1], inputs[3][2])
      for b in future { stream.push(b) }
      for frame in 1..<3 {
        let picture = encoder.encode_b_frame(
          inputs[frame][0], inputs[frame][1], inputs[frame][2],
          temporal_reference=frame,
        )
        for b in picture { stream.push(b) }
      }
      let last = encoder.encode_p_frame(inputs[4][0], inputs[4][1], inputs[4][2])
      for b in last { stream.push(b) }
    } else {
      for frame in 1..<5 {
        let picture = encoder.encode_p_frame(inputs[frame][0], inputs[frame][1], inputs[frame][2])
        for b in picture { stream.push(b) }
      }
    }
    for b in mpeg2_sequence_end() { stream.push(b) }
    let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
    assert_eq(errors, 0)
    // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p.
    let expected = if mode == 2 {
      [
        "bbc034fcf658fc6beb6c314b17f5091d",
        "e8de26ba5540fc27e238656d54190bd5",
        "7ce1a527838faace3039d571cfe07de5",
        "6049c3b9360dc87726016fca41971003",
        "d7e0ccdaf708c701c714f1eecd893202",
      ]
    } else if use_b {
      [
        "bbc034fcf658fc6beb6c314b17f5091d",
        "e8a58765cabb21ed3d489cabd8aea8a5",
        "c15301f5063a1f77a9c6f0b8e2316c43",
        "2f1f45576a59b66fe919fba06ace7a75",
        "c1cca66bd0450f65cc1662d5795bc23f",
      ]
    } else {
      [
        "bbc034fcf658fc6beb6c314b17f5091d",
        "70cb88dda1d35fb54432d104d74c23bf",
        "9aaa21dab5da840cdd2803f908c29e89",
        "851bec542c27a33ee6b22c32fb11e624",
        "2f537dba3d425a2709dce834129b4d10",
      ]
    }
    assert_eq(frames.length(), expected.length())
    for i, frame in frames {
      assert_eq(m2e_md5(frame.data), expected[i])
    }
  }
}

///|
test "mpeg2 wide motion vectors match FFmpeg" {
  let width = 96
  let height = 64
  let encoder = Mpeg2Encoder::new(width, height)
  encoder.set_motion_search(true)
  encoder.set_motion_range(15)
  let stream : Array[Byte] = []
  let inputs : Array[Array[Bytes]] = []
  for b in encoder.sequence_header() { stream.push(b) }
  for frame in 0..<4 {
    let planes : Array[Bytes] = []
    for (w, h, seed) in [(width, height, 1), (width / 2, height / 2, 2), (width / 2, height / 2, 3)] {
      let pixels : Array[Byte] = []
      let mb_width = if w == width { 16 } else { 8 }
      for y in 0..<h {
        for x in 0..<w {
          let base_shift = if frame == 0 {
            0
          } else if (x / mb_width + frame) % 2 == 0 {
            14
          } else {
            -14
          }
          let shift = if w == width { base_shift } else { base_shift / 2 }
          let xx = (x + shift).clamp(min=0, max=w - 1)
          pixels.push(((xx * 7 + y * 5 + ((xx * y) >> 3) + seed * 37) % 180 + 30).to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    inputs.push(planes)
    let packet = if frame == 0 {
      encoder.encode_frame(planes[0], planes[1], planes[2])
    } else {
      encoder.encode_p_frame(planes[0], planes[1], planes[2])
    }
    for b in packet { stream.push(b) }
  }
  for b in mpeg2_sequence_end() { stream.push(b) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // Decoded as yuv420p by FFmpeg N-92722-gf22fcd4483.
  let expected = [
    "87614ce86d46c8741ada5106ddd8cef5",
    "280ef50bc2ad2843c8049287f02d817e",
    "3c83eb42ef60ff56cfe4387fb7dee25e",
    "f48e6f42358ae737600327e759f2b38e",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(m2e_md5(frame.data), expected[i])
  }
  let b_encoder = Mpeg2Encoder::new(width, height)
  b_encoder.set_motion_search(true)
  b_encoder.set_motion_range(15)
  let b_header = b_encoder.sequence_header()
  let first = b_encoder.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2])
  b_encoder.set_temporal_reference(2)
  let future = b_encoder.encode_p_frame(inputs[2][0], inputs[2][1], inputs[2][2])
  let middle = b_encoder.encode_b_frame(inputs[1][0], inputs[1][1], inputs[1][2], temporal_reference=1)
  let last = b_encoder.encode_p_frame(inputs[3][0], inputs[3][1], inputs[3][2])
  let b_stream : Array[Byte] = []
  for part in [b_header, first, future, middle, last, mpeg2_sequence_end()] {
    for b in part { b_stream.push(b) }
  }
  let (b_frames, b_errors) = m2e_decode_all(Bytes::from_array(b_stream))
  assert_eq(b_errors, 0)
  let b_expected = [
    "87614ce86d46c8741ada5106ddd8cef5",
    "280ef50bc2ad2843c8049287f02d817e",
    "cabcf09efdbdd8a919fa43c222db07d5",
    "f48e6f42358ae737600327e759f2b38e",
  ]
  assert_eq(b_frames.length(), b_expected.length())
  for i, frame in b_frames {
    assert_eq(m2e_md5(frame.data), b_expected[i])
  }
}

///|
test "mpeg2 odd motion frames match FFmpeg" {
  let width = 64
  let height = 48
  let encoder = Mpeg2Encoder::new(width, height)
  encoder.set_motion_search(true)
  let stream : Array[Byte] = []
  for b in encoder.sequence_header() { stream.push(b) }
  for frame, (dx, dy) in [(0, 0), (1, -3), (-3, 1), (3, 3), (-1, -1)] {
    let planes : Array[Bytes] = []
    for (w, h, seed) in [(width, height, 1), (width / 2, height / 2, 2), (width / 2, height / 2, 3)] {
      let sx = if w == width { dx } else if dx < 0 { -((-dx) / 2) } else { dx / 2 }
      let sy = if w == width { dy } else if dy < 0 { -((-dy) / 2) } else { dy / 2 }
      let pixels : Array[Byte] = []
      for y in 0..<h {
        for x in 0..<w {
          let xx = (x + sx).clamp(min=0, max=w - 1)
          let yy = (y + sy).clamp(min=0, max=h - 1)
          pixels.push(((xx * 7 + yy * 5 + ((xx * yy) >> 3) + seed * 37) % 180 + 30).to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    let packet = if frame == 0 {
      encoder.encode_frame(planes[0], planes[1], planes[2])
    } else {
      encoder.encode_p_frame(planes[0], planes[1], planes[2])
    }
    for b in packet { stream.push(b) }
  }
  for b in mpeg2_sequence_end() { stream.push(b) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // Decoded as yuv420p by FFmpeg N-92722-gf22fcd4483.
  let expected = [
    "bbc034fcf658fc6beb6c314b17f5091d",
    "bbcb1840a74c4ad214e7eaa870990680",
    "022f4f27afb697920133b4992fc0ae32",
    "c8068a1178f2d0b86dbd0ccb99c25414",
    "07ae019a8003d1ea96785f2d6adac4a9",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 B motion frames match FFmpeg" {
  let width = 64
  let height = 48
  let encoder = Mpeg2Encoder::new(width, height)
  encoder.set_motion_search(true)
  let inputs : Array[Array[Bytes]] = []
  for (dx, dy) in [(0, 0), (1, -3), (-3, 1), (3, 3), (-1, -1)] {
    let planes : Array[Bytes] = []
    for (w, h, seed) in [(width, height, 1), (width / 2, height / 2, 2), (width / 2, height / 2, 3)] {
      let sx = if w == width { dx } else if dx < 0 { -((-dx) / 2) } else { dx / 2 }
      let sy = if w == width { dy } else if dy < 0 { -((-dy) / 2) } else { dy / 2 }
      let pixels : Array[Byte] = []
      for y in 0..<h {
        for x in 0..<w {
          let xx = (x + sx).clamp(min=0, max=w - 1)
          let yy = (y + sy).clamp(min=0, max=h - 1)
          pixels.push(((xx * 7 + yy * 5 + ((xx * yy) >> 3) + seed * 37) % 180 + 30).to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    inputs.push(planes)
  }
  let stream : Array[Byte] = []
  for b in encoder.sequence_header() { stream.push(b) }
  let first = encoder.encode_frame(inputs[0][0], inputs[0][1], inputs[0][2])
  encoder.set_temporal_reference(2)
  let second_reference = encoder.encode_p_frame(inputs[2][0], inputs[2][1], inputs[2][2])
  let first_b = encoder.encode_b_frame(inputs[1][0], inputs[1][1], inputs[1][2], temporal_reference=1)
  encoder.set_temporal_reference(4)
  let third_reference = encoder.encode_p_frame(inputs[4][0], inputs[4][1], inputs[4][2])
  let second_b = encoder.encode_b_frame(inputs[3][0], inputs[3][1], inputs[3][2], temporal_reference=3)
  for part in [first, second_reference, first_b, third_reference, second_b, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p.
  let expected = [
    "bbc034fcf658fc6beb6c314b17f5091d",
    "40be6c79f8645d97254c015136fa2609",
    "fbbc55a8d936a5bef98f1a8a34a5f745",
    "5081f5fae10d1d78d17c1477bc3e1b7b",
    "45fa7abf25098084766bb287586118f5",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(frame.pict_type, [1, 3, 2, 3, 2][i])
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 motion search agrees with FFmpeg on moving frames" {
  let width = 64
  let height = 48
  let enc = Mpeg2Encoder::new(width, height)
  enc.set_motion_search(true)
  let stream : Array[Byte] = []
  for b in enc.sequence_header() { stream.push(b) }
  for frame in 0..<6 {
    let planes : Array[Bytes] = []
    for (w, h, seed) in [(width, height, 1), (width / 2, height / 2, 2), (width / 2, height / 2, 3)] {
      let pixels : Array[Byte] = []
      let shift = if w == width { frame * 2 } else { frame }
      for y in 0..<h {
        for x in 0..<w {
          let xx = if x < shift { 0 } else { x - shift }
          let mut value = (xx * 7 + y * 5 + ((xx * y) >> 3) + seed * 37) % 180 + 30
          if frame >= 3 && (x + 3 * y + frame) % 19 == 0 {
            value += 13
          }
          pixels.push(value.to_byte())
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    let picture = if frame == 0 {
      enc.encode_frame(planes[0], planes[1], planes[2])
    } else {
      enc.encode_p_frame(planes[0], planes[1], planes[2])
    }
    for b in picture { stream.push(b) }
  }
  for b in mpeg2_sequence_end() { stream.push(b) }
  let (frames, errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(errors, 0)
  // Decoded as yuv420p by FFmpeg N-92722-gf22fcd4483.
  let expected = [
    "bbc034fcf658fc6beb6c314b17f5091d",
    "0dd353151469e7c36c8bac47d63a6980",
    "641d142d156b0ce50e280ecbb5726c96",
    "b61c98540d8a9369ec9cc235bea8bde3",
    "d6cb3cc968dcd7a2739659a3a3a053b6",
    "67dfb07dc7b41eea99719ec539043d76",
  ]
  assert_eq(frames.length(), expected.length())
  for i, frame in frames {
    assert_eq(m2e_md5(frame.data), expected[i])
  }
}

///|
test "mpeg2 motion search reconstructs shifted reference pixels" {
  let width = 48
  let height = 32
  let enc = Mpeg2Encoder::new(width, height)
  enc.set_motion_search(true)
  let (y, u, v) = m2e_gen_planes(width, height, 0)
  let header = enc.sequence_header()
  let first = enc.encode_frame(y, u, v)
  let initial : Array[Byte] = []
  for part in [header, first, mpeg2_sequence_end()] {
    for b in part { initial.push(b) }
  }
  let (decoded, errors) = m2e_decode_all(Bytes::from_array(initial))
  assert_eq(errors, 0)
  let reference = decoded[0].data
  let shifted : Array[Byte] = []
  for (start, w, h) in [(0, width, height), (width * height, width / 2, height / 2), (width * height * 5 / 4, width / 2, height / 2)] {
    let offset = if w == width { 2 } else { 1 }
    for row in 0..<h {
      for col in 0..<w {
        let source = if col + offset < w { col + offset } else { w - 1 }
        shifted.push(reference[start + row * w + source])
      }
    }
  }
  let frame = Bytes::from_array(shifted)
  let ysize = width * height
  let csize = ysize / 4
  let second = enc.encode_p_frame(
    frame[0:ysize].to_owned(),
    frame[ysize:ysize + csize].to_owned(),
    frame[ysize + csize:].to_owned(),
  )
  let baseline = Mpeg2Encoder::new(width, height)
  ignore(baseline.encode_frame(y, u, v))
  let baseline_second = baseline.encode_p_frame(
    frame[0:ysize].to_owned(),
    frame[ysize:ysize + csize].to_owned(),
    frame[ysize + csize:].to_owned(),
  )
  assert_true(second.length() < baseline_second.length())
  let modified = Array::makei(frame.length(), i => {
    let value = frame[i].to_int()
    if i % 17 == 0 && value < 247 { (value + 8).to_byte() } else { frame[i] }
  })
  let third = enc.encode_p_frame(
    Bytes::from_array(modified[0:ysize].to_array()),
    Bytes::from_array(modified[ysize:ysize + csize].to_array()),
    Bytes::from_array(modified[ysize + csize:].to_array()),
  )
  let stream : Array[Byte] = []
  for part in [header, first, second, third, mpeg2_sequence_end()] {
    for b in part { stream.push(b) }
  }
  let (frames, decode_errors) = m2e_decode_all(Bytes::from_array(stream))
  assert_eq(decode_errors, 0)
  assert_eq(frames.length(), 3)
  for row in 0..<16 {
    for col in 0..<32 {
      assert_eq(frames[1].data[row * width + col], frame[row * width + col])
    }
  }
  for row in 0..<height {
    for col in 0..<width {
      assert_eq(frames[2].data[row * width + col].to_int(), enc.ref_y[row * width + col])
    }
  }
  for row in 0..<(height / 2) {
    for col in 0..<(width / 2) {
      let offset = row * (width / 2) + col
      assert_eq(frames[2].data[ysize + offset].to_int(), enc.ref_u[offset])
      assert_eq(frames[2].data[ysize + csize + offset].to_int(), enc.ref_v[offset])
    }
  }
}

///|
test "mpeg2 encoder q4 stream matches FFmpeg golden" {
  let es = m2e_encode_fixture(48, 32, 3, 4)
  assert_eq(m2e_md5(es), "bbe7800f8f579ef06879cbeea77a8d37")
  let (got, errors) = m2e_decode_all(es)
  assert_eq(errors, 0)
  assert_eq(got.length(), 3)
  let want = [
    "1c144594a21b6cf1a7fd5a9320bc6a06",
    "c8bd79ce2aecc001b1ba93d7a44f6ea5",
    "35dc30ed8c452acf77ef961adfa12c20",
  ]
  let all : Array[Byte] = []
  for i, f in got {
    assert_eq(f.width, 48)
    assert_eq(f.height, 32)
    assert_eq(f.pix_fmt, "yuv420p")
    assert_eq(f.pict_type, 1)
    assert_eq(f.progressive_sequence, true)
    assert_eq(f.frame_rate_num, 25)
    assert_eq(f.frame_rate_den, 1)
    assert_eq(m2e_md5(f.data), want[i])
    for b in f.data {
      all.push(b)
    }
  }
  assert_eq(m2e_md5(Bytes::from_array(all)), "ef8ccb29c06c345feb0af1625d3606b8")
}

///|
test "mpeg2 encoder handles partial macroblocks at the right and bottom edges" {
  let es = m2e_encode_fixture(40, 24, 2, 6)
  assert_eq(m2e_md5(es), "b776c5de17f808d37b22d84c930de602")
  let (got, errors) = m2e_decode_all(es)
  assert_eq(errors, 0)
  assert_eq(got.length(), 2)
  let want = [
    "f7e3a2a3360846fe64fd44dd17f1c19c",
    "0a3963d176e0d9e52f9da9033e0ab509",
  ]
  for i, f in got {
    assert_eq(f.width, 40)
    assert_eq(f.height, 24)
    assert_eq(m2e_md5(f.data), want[i])
  }
}

///|
test "mpeg2 encoder parameter range checks" {
  let enc = Mpeg2Encoder::new(16, 16)
  enc.set_quantiser_scale_code(1)
  enc.set_aspect_ratio(2)
  enc.set_frame_rate_code(5)
  let hdr = enc.sequence_header()
  assert_eq(hdr[0].to_int(), 0)
  assert_eq(hdr[3].to_int(), 0xB3)
  let mut saw_slice = false
  for i in 0..<(hdr.length() - 3) {
    if hdr[i].to_int() == 0 && hdr[i + 1].to_int() == 0 && hdr[i + 2].to_int() == 1 && hdr[i + 3].to_int() == 0xB8 {
      saw_slice = true
    }
  }
  assert_eq(saw_slice, true)
}



///|
fn m2e_encode_p_fixture(
  w : Int,
  h : Int,
  frame_indices : Array[Int],
  q : Int,
  gop : Int,
) -> Bytes raise {
  let enc = Mpeg2Encoder::new(w, h)
  enc.set_quantiser_scale_code(q)
  let out : Array[Byte] = []
  for b in enc.sequence_header() {
    out.push(b)
  }
  for idx, f in frame_indices {
    let (y, u, v) = m2e_gen_planes(w, h, f)
    let picture = if idx % gop == 0 {
      enc.encode_frame(y, u, v)
    } else {
      enc.encode_p_frame(y, u, v)
    }
    for b in picture {
      out.push(b)
    }
  }
  for b in mpeg2_sequence_end() {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "mpeg2 encoder P pictures match FFmpeg golden and decode cleanly" {
  let es = m2e_encode_p_fixture(48, 32, [0, 0, 0, 4], 4, 10)
  assert_eq(m2e_md5(es), "a338e081a2eadc7b5bb78ca2ce82af27")
  let (got, errors) = m2e_decode_all(es)
  assert_eq(errors, 0)
  assert_eq(got.length(), 4)
  let want = [
    "1c144594a21b6cf1a7fd5a9320bc6a06",
    "73c4f9bc0027625f22617cb0d92de90c",
    "cf38d3a20d3b6f7044e0ac65f2788190",
    "50689193296ea77d0cb5d4db0e87d5c7",
  ]
  let types = [1, 2, 2, 2]
  for i, f in got {
    assert_eq(f.width, 48)
    assert_eq(f.height, 32)
    assert_eq(f.pix_fmt, "yuv420p")
    assert_eq(f.pict_type, types[i])
    assert_eq(m2e_md5(f.data), want[i])
  }
}

///|
test "mpeg2 P pictures handle partial macroblocks at frame edges" {
  let es = m2e_encode_p_fixture(40, 24, [0, 0, 1], 6, 10)
  assert_eq(m2e_md5(es), "c7c0fa3cd591a5b6cd6157cbdabc62ef")
  let (got, errors) = m2e_decode_all(es)
  assert_eq(errors, 0)
  assert_eq(got.length(), 3)
  let want = [
    "f7e3a2a3360846fe64fd44dd17f1c19c",
    "80b26c2de41d4cf43da5298fcac0475c",
    "0a3963d176e0d9e52f9da9033e0ab509",
  ]
  let types = [1, 2, 2]
  for i, f in got {
    assert_eq(f.width, 40)
    assert_eq(f.height, 24)
    assert_eq(f.pict_type, types[i])
    assert_eq(m2e_md5(f.data), want[i])
  }
}
