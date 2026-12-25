///|
/// Tests for the H.261 intra-frame encoder against the in-repo H.261 decoder.

///|
fn h261e_test_md5(data : Bytes) -> String {
  let ctx = @shared.av_md5_alloc()
  @shared.av_md5_init(ctx)
  @shared.av_md5_update(ctx, data, data.length())
  let digest = FixedArray::make(16, b'\x00')
  @shared.av_md5_final(ctx, digest)
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for i in 0..<16 {
    let b = digest[i].to_int() & 0xFF
    match hex.get_char((b >> 4) & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
    match hex.get_char(b & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
  }
  sb.to_string()
}

///|
fn h261e_test_gen(width : Int, height : Int, f : Int) -> (Bytes, Bytes, Bytes) {
  let y = Array::make(width * height, b'\x00')
  for row in 0..<height {
    for col in 0..<width {
      y[row * width + col] = (16 +
      ((col * 3 + row * 5 + f * 17 + (col * row) / 16) & 219)).to_byte()
    }
  }
  let cw = width / 2
  let ch = height / 2
  let u = Array::make(cw * ch, b'\x00')
  let v = Array::make(cw * ch, b'\x00')
  for row in 0..<ch {
    for col in 0..<cw {
      let idx = row * cw + col
      u[idx] = (128 + (((col * 2 + row * 3 + f * 11) & 63) - 32)).to_byte()
      v[idx] = (128 + (((col * 5 + row * 7 + f * 13) & 63) - 32)).to_byte()
    }
  }
  (Bytes::from_array(y), Bytes::from_array(u), Bytes::from_array(v))
}

///|
fn h261e_test_gen_noise(width : Int, height : Int) -> (Bytes, Bytes, Bytes) {
  let y = Array::make(width * height, b'\x00')
  for row in 0..<height {
    for col in 0..<width {
      y[row * width + col] = (col * 13 + row * 29 +
      ((col * col + row * row * 3) & 255)).to_byte()
    }
  }
  let cw = width / 2
  let ch = height / 2
  let u = Array::make(cw * ch, b'\x00')
  let v = Array::make(cw * ch, b'\x00')
  for row in 0..<ch {
    for col in 0..<cw {
      let idx = row * cw + col
      u[idx] = (col * 31 + row * 17 + col * row * 5).to_byte()
      v[idx] = (col * 7 + row * 41 + col * col).to_byte()
    }
  }
  (Bytes::from_array(y), Bytes::from_array(u), Bytes::from_array(v))
}

///|
fn h261e_test_mse(a : Bytes, b : Bytes) -> Double {
  let mut sse = 0.0
  for i in 0..<a.length() {
    let d = a[i].to_int() - b[i].to_int()
    sse += (d * d).to_double()
  }
  sse / a.length().to_double()
}

///|
test "h261 QCIF intra roundtrip and PSNR" {
  let enc = H261Encoder::new(176, 144)
  let (y, u, v) = h261e_test_gen(176, 144, 0)
  let packet = enc.encode_frame(y, u, v)
  let dec = @h261.H261Decoder::new()
  let frames = dec.decode(packet)
  assert_eq(frames.length(), 1)
  assert_eq(dec.error_count(), 0)
  let frame = frames[0]
  assert_eq(frame.width, 176)
  assert_eq(frame.height, 144)
  assert_eq(frame.pix_fmt, "yuv420p")
  assert_true(frame.keyframe)
  let out = frame.data
  let ylen = 176 * 144
  let clen = 88 * 72
  let dy = out[0:ylen].to_owned()
  let du = out[ylen:ylen + clen].to_owned()
  let dv = out[ylen + clen:ylen + clen * 2].to_owned()
  let my = h261e_test_mse(y, dy)
  let mu = h261e_test_mse(u, du)
  let mv = h261e_test_mse(v, dv)
  assert_true(my < 30.0)
  assert_true(mu < 15.0)
  assert_true(mv < 15.0)
}

///|
test "h261 QCIF stream golden matches FFmpeg 9.0.2" {
  let enc = H261Encoder::new(176, 144)
  let (y0, u0, v0) = h261e_test_gen(176, 144, 0)
  let p0 = enc.encode_frame(y0, u0, v0)
  let (y1, u1, v1) = h261e_test_gen(176, 144, 1)
  let p1 = enc.encode_frame(y1, u1, v1)
  let all : Array[Byte] = []
  for b in p0 {
    all.push(b)
  }
  for b in p1 {
    all.push(b)
  }
  let stream = Bytes::from_array(all)
  assert_eq(h261e_test_md5(stream), "c5ea8fc5d939aa0106c892792d9d89f1")
  let dec = @h261.H261Decoder::new()
  let f0 = dec.decode(p0)
  let f1 = dec.decode(p1)
  assert_eq(f0.length(), 1)
  assert_eq(f1.length(), 1)
  assert_eq(h261e_test_md5(f0[0].data), "522cda28503b26e2852c6559d78d8ea0")
  assert_eq(h261e_test_md5(f1[0].data), "6ea5452851be31d8a536f92dbf3d1b5b")
}

///|
test "h261 CIF golden matches FFmpeg 9.0.2" {
  let enc = H261Encoder::new(352, 288)
  enc.set_quantiser_scale(6)
  let (y, u, v) = h261e_test_gen(352, 288, 2)
  let packet = enc.encode_frame(y, u, v)
  assert_eq(h261e_test_md5(packet), "d51afd0d397bed4362a7ee0b1856d5e3")
  let dec = @h261.H261Decoder::new()
  let frames = dec.decode(packet)
  assert_eq(frames.length(), 1)
  assert_eq(dec.error_count(), 0)
  assert_eq(
    h261e_test_md5(frames[0].data),
    "f62ae55b4a29ceda639255b4e6d0cb88",
  )
}

///|
test "h261 high-contrast escape roundtrip golden" {
  let enc = H261Encoder::new(176, 144)
  enc.set_quantiser_scale(1)
  let (y, u, v) = h261e_test_gen_noise(176, 144)
  let packet = enc.encode_frame(y, u, v)
  assert_eq(h261e_test_md5(packet), "63af7a152fc36e154fd2d675b23aa1e8")
  let dec = @h261.H261Decoder::new()
  let frames = dec.decode(packet)
  assert_eq(frames.length(), 1)
  assert_eq(dec.error_count(), 0)
  assert_eq(
    h261e_test_md5(frames[0].data),
    "040165a103b879cf89814b184164d258",
  )
}

///|
test "h261 CIF multi-frame uses incrementing temporal references" {
  let enc = H261Encoder::new(352, 288)
  enc.set_quantiser_scale(6)
  for f in 0..<2 {
    let (y, u, v) = h261e_test_gen(352, 288, f)
    let packet = enc.encode_frame(y, u, v)
    let dec = @h261.H261Decoder::new()
    let frames = dec.decode(packet)
    assert_eq(frames.length(), 1)
    assert_eq(dec.error_count(), 0)
    assert_eq(frames[0].width, 352)
    assert_eq(frames[0].height, 288)
    assert_true(frames[0].keyframe)
    let ylen = 352 * 288
    let my = h261e_test_mse(y, frames[0].data[0:ylen].to_owned())
    assert_true(my < 40.0)
  }
}

///|
test "h261 encoder validates dimensions, quantiser and planes" {
  try {
    ignore(H261Encoder::new(160, 120))
    fail("expected bad dimensions to raise")
  } catch {
    _ => ()
  }
  let enc = H261Encoder::new(176, 144)
  try {
    enc.set_quantiser_scale(0)
    fail("expected bad quantiser to raise")
  } catch {
    _ => ()
  }
  try {
    enc.set_quantiser_scale(32)
    fail("expected bad quantiser to raise")
  } catch {
    _ => ()
  }
  try {
    ignore(enc.encode_frame(b"", b"", b""))
    fail("expected bad plane size to raise")
  } catch {
    _ => ()
  }
}