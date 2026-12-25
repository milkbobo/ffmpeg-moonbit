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
