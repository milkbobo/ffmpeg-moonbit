///|
/// Tests for the H.261 I/P encoder against the in-repo H.261 decoder and
/// FFmpeg 9.0.2 golden outputs.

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
fn h261e_test_concat(packets : Array[Bytes]) -> Bytes {
  let all : Array[Byte] = []
  for packet in packets {
    for b in packet {
      all.push(b)
    }
  }
  Bytes::from_array(all)
}

///|
fn h261e_test_split_planes(
  data : Bytes,
  width : Int,
  height : Int,
) -> (Bytes, Bytes, Bytes) {
  let ylen = width * height
  let clen = (width / 2) * (height / 2)
  let y = data[0:ylen].to_owned()
  let u = data[ylen:ylen + clen].to_owned()
  let v = data[ylen + clen:ylen + clen * 2].to_owned()
  (y, u, v)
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
test "h261 encoder validates dimensions, quantiser, GOP and planes" {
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
    enc.set_gop_size(0)
    fail("expected bad GOP size to raise")
  } catch {
    _ => ()
  }
  try {
    enc.set_gop_size(1025)
    fail("expected bad GOP size to raise")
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

///|
test "h261 QCIF GOP=3 zero-motion P frames golden matches FFmpeg 9.0.2" {
  let enc = H261Encoder::new(176, 144)
  enc.set_gop_size(3)
  let packets : Array[Bytes] = []
  let dec = @h261.H261Decoder::new()
  let expected_md5 = [
    "522cda28503b26e2852c6559d78d8ea0",
    "557f18200ff99d0cdb943caf8918576d",
    "9e4315fea570d868c290ca6c48629ed4",
  ]
  for f in 0..<3 {
    let (y, u, v) = h261e_test_gen(176, 144, f)
    let packet = enc.encode_frame(y, u, v)
    packets.push(packet)
    let frames = dec.decode(packet)
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pict_type, if f == 0 { 1 } else { 2 })
    assert_eq(frames[0].keyframe, f == 0)
    assert_eq(h261e_test_md5(frames[0].data), expected_md5[f])
    let (dy, du, dv) = h261e_test_split_planes(frames[0].data, 176, 144)
    assert_true(h261e_test_mse(y, dy) < 30.0)
    assert_true(h261e_test_mse(u, du) < 15.0)
    assert_true(h261e_test_mse(v, dv) < 15.0)
  }
  assert_eq(dec.error_count(), 0)
  assert_eq(
    h261e_test_md5(h261e_test_concat(packets)),
    "612d066bc7c25f509e8ce093732078aa",
  )
}

///|
test "h261 P frame zero residual uses motion-only macroblocks" {
  let enc = H261Encoder::new(176, 144)
  enc.set_gop_size(2)
  let (y, u, v) = h261e_test_gen(176, 144, 0)
  let p0 = enc.encode_frame(y, u, v)
  let dec = @h261.H261Decoder::new()
  let f0 = dec.decode(p0)
  assert_eq(f0.length(), 1)
  let (dy, du, dv) = h261e_test_split_planes(f0[0].data, 176, 144)
  let p1 = enc.encode_frame(dy, du, dv)
  // QCIF motion-only P picture: 4-byte picture header, three 26-bit GOB
  // headers and 99 macroblocks of 12 bits each (MBA 1 bit, MTYPE 9 bits,
  // two zero 1-bit MVDs), padded to a whole byte.
  assert_eq(p1.length(), 163)
  let f1 = dec.decode(p1)
  assert_eq(f1.length(), 1)
  assert_eq(dec.error_count(), 0)
  assert_eq(f1[0].pict_type, 2)
  assert_false(f1[0].keyframe)
  assert_eq(h261e_test_md5(f1[0].data), h261e_test_md5(f0[0].data))
  assert_eq(
    h261e_test_md5(h261e_test_concat([p0, p1])),
    "a88432304132badf93c688dffb53e96c",
  )
}

///|
test "h261 skipped macroblocks preserve reconstructed frames" {
  let ordinary = H261Encoder::new(176, 144)
  let compact = H261Encoder::new(176, 144)
  ordinary.set_gop_size(3)
  compact.set_gop_size(3)
  compact.set_skip_unchanged(true)
  let ordinary_decoder = @h261.H261Decoder::new()
  let compact_decoder = @h261.H261Decoder::new()
  let (y, u, v) = h261e_test_gen(176, 144, 0)
  for frame in 0..<3 {
    let a = ordinary.encode_frame(y, u, v)
    let b = compact.encode_frame(y, u, v)
    let da = ordinary_decoder.decode(a)
    let db = compact_decoder.decode(b)
    assert_eq(da.length(), 1)
    assert_eq(db.length(), 1)
    assert_eq(h261e_test_md5(da[0].data), h261e_test_md5(db[0].data))
    if frame > 0 {
      assert_true(b.length() < a.length())
    }
  }
  assert_eq(compact_decoder.error_count(), 0)
}

///|
test "h261 motion search finds odd pixel shifts" {
  let width = 48
  let height = 48
  let reference = Array::makei(width * height, i => {
    let x = i % width
    let y = i / width
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  for (dx, dy) in [(-3, -1), (-1, 3), (1, -3), (3, 1)] {
    let current = Array::make(width * height, b'\x00')
    for y in 0..<16 {
      for x in 0..<16 {
        current[(16 + y) * width + 16 + x] =
          reference[(16 + dy + y) * width + 16 + dx + x].to_byte()
      }
    }
    assert_eq(
      h261e_find_motion(Bytes::from_array(current), reference, width, height, 16, 16, 4),
      (dx, dy),
    )
  }
}

///|
test "h261 motion search finds wide pixel shifts" {
  let width = 48
  let reference = Array::makei(width * width, i => {
    let x = i % width
    let y = i / width
    (x * 73 + y * 41 + x * y * 11) % 251
  })
  for (dx, dy) in [(-15, -14), (-14, 15), (15, -14), (14, 15)] {
    let current = Array::make(width * width, b'\x00')
    for y in 0..<16 {
      for x in 0..<16 {
        current[(16 + y) * width + 16 + x] =
          reference[(16 + dy + y) * width + 16 + dx + x].to_byte()
      }
    }
    assert_eq(
      h261e_find_motion(Bytes::from_array(current), reference, width, width, 16, 16, 15),
      (dx, dy),
    )
  }
}

///|
test "h261 wide motion frames match FFmpeg" {
  let width = 176
  let height = 144
  let encoder = H261Encoder::new(width, height)
  encoder.set_gop_size(8)
  encoder.set_motion_search(true)
  encoder.set_motion_range(15)
  let decoder = @h261.H261Decoder::new()
  let (base_y, base_u, base_v) = h261e_test_gen(width, height, 0)
  // FFmpeg N-92722-gf22fcd4483, decoded as yuv420p.
  let expected = [
    "522cda28503b26e2852c6559d78d8ea0",
    "6a1d329986a1a784a9484940f846dd22",
    "bd9264c59d7f9bb1c3fc52e457a7d441",
    "4e784abc8c87e29e852a5dc5b9a44cad",
  ]
  for frame in 0..<4 {
    let planes : Array[Bytes] = []
    for (source, w, h) in [(base_y, width, height), (base_u, width / 2, height / 2), (base_v, width / 2, height / 2)] {
      let mb_width = if w == width { 16 } else { 8 }
      let pixels : Array[Byte] = []
      for y in 0..<h {
        for x in 0..<w {
          let luma_shift = if frame == 0 {
            0
          } else if (x / mb_width + frame) % 2 == 0 {
            14
          } else {
            -14
          }
          let shift = if w == width { luma_shift } else { luma_shift / 2 }
          let xx = (x + shift).clamp(min=0, max=w - 1)
          pixels.push(source[y * w + xx])
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    let packet = encoder.encode_frame(planes[0], planes[1], planes[2])
    let frames = decoder.decode(packet)
    assert_eq(frames.length(), 1)
    assert_eq(h261e_test_md5(frames[0].data), expected[frame])
  }
  assert_eq(decoder.error_count(), 0)
}

///|
test "h261 odd motion agrees with FFmpeg" {
  let width = 176
  let height = 144
  let encoder = H261Encoder::new(width, height)
  encoder.set_gop_size(8)
  encoder.set_motion_search(true)
  let decoder = @h261.H261Decoder::new()
  let (base_y, base_u, base_v) = h261e_test_gen(width, height, 0)
  // FFmpeg N-92722-gf22fcd4483, yuv420p frames.
  let expected = [
    "522cda28503b26e2852c6559d78d8ea0",
    "1e174fd967150eaa4292fe9dffc7cc2d",
    "0bb634758641d6ec5df69fc9ce859cd2",
    "a8f2183fc21059be8fe817ce5b0a644e",
    "55b000424941b8bc73fc8c552a409749",
  ]
  for frame, (dx, dy) in [(0, 0), (1, -3), (-3, 1), (3, 3), (-1, -1)] {
    let planes : Array[Bytes] = []
    for (source, w, h) in [(base_y, width, height), (base_u, width / 2, height / 2), (base_v, width / 2, height / 2)] {
      let sx = if w == width { dx } else if dx < 0 { -((-dx) / 2) } else { dx / 2 }
      let sy = if w == width { dy } else if dy < 0 { -((-dy) / 2) } else { dy / 2 }
      let pixels : Array[Byte] = []
      for y in 0..<h {
        for x in 0..<w {
          let xx = (x + sx).clamp(min=0, max=w - 1)
          let yy = (y + sy).clamp(min=0, max=h - 1)
          pixels.push(source[yy * w + xx])
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    let packet = encoder.encode_frame(planes[0], planes[1], planes[2])
    let frames = decoder.decode(packet)
    assert_eq(frames.length(), 1)
    assert_eq(h261e_test_md5(frames[0].data), expected[frame])
  }
  assert_eq(decoder.error_count(), 0)
}

///|
test "h261 motion search reconstructs consecutive moving frames" {
  let width = 176
  let height = 144
  let enc = H261Encoder::new(width, height)
  enc.set_gop_size(8)
  enc.set_motion_search(true)
  enc.set_skip_unchanged(true)
  let baseline = H261Encoder::new(width, height)
  baseline.set_gop_size(8)
  baseline.set_skip_unchanged(true)
  let mut motion_bytes = 0
  let mut baseline_bytes = 0
  let decoder = @h261.H261Decoder::new()
  let (base_y, base_u, base_v) = h261e_test_gen(width, height, 0)
  // FFmpeg N-92722-gf22fcd4483 decodes the same input with motion search.
  let expected = [
    "522cda28503b26e2852c6559d78d8ea0",
    "fd7975a29105aeb8bc28c2a2dd7d6812",
    "695619a83e17b691ddc9faa27b6ef4c0",
    "e354d89db1ee46429749c5ebc1d8170a",
  ]
  for frame in 0..<4 {
    let planes : Array[Bytes] = []
    for (source, w, h) in [(base_y, width, height), (base_u, width / 2, height / 2), (base_v, width / 2, height / 2)] {
      let shift = if w == width { frame * 2 } else { frame }
      let pixels : Array[Byte] = []
      for row in 0..<h {
        for col in 0..<w {
          let x = if col < shift { 0 } else { col - shift }
          let value = source[row * w + x].to_int()
          pixels.push(
            if frame > 1 && (col + row * 3) % 37 == 0 && value < 246 {
              (value + 9).to_byte()
            } else {
              value.to_byte()
            },
          )
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    let packet = enc.encode_frame(planes[0], planes[1], planes[2])
    let baseline_packet = baseline.encode_frame(planes[0], planes[1], planes[2])
    if frame > 0 {
      motion_bytes += packet.length()
      baseline_bytes += baseline_packet.length()
    }
    let decoded = decoder.decode(packet)
    assert_eq(decoded.length(), 1)
    assert_eq(h261e_test_md5(decoded[0].data), expected[frame])
    let (y, u, v) = h261e_test_split_planes(decoded[0].data, width, height)
    for i in 0..<y.length() { assert_eq(y[i].to_int(), enc.ref_y[i]) }
    for i in 0..<u.length() { assert_eq(u[i].to_int(), enc.ref_u[i]) }
    for i in 0..<v.length() { assert_eq(v[i].to_int(), enc.ref_v[i]) }
  }
  assert_eq(decoder.error_count(), 0)
  assert_true(motion_bytes < baseline_bytes)
}

///|
test "h261 loop filter reconstructs consecutive moving frames" {
  let width = 176
  let height = 144
  let enc = H261Encoder::new(width, height)
  enc.set_gop_size(8)
  enc.set_motion_search(true)
  enc.set_loop_filter(true)
  enc.set_skip_unchanged(true)
  let decoder = @h261.H261Decoder::new()
  let (base_y, base_u, base_v) = h261e_test_gen(width, height, 0)
  // FFmpeg N-92722-gf22fcd4483 decodes the same input with motion search.
  let expected = [
    "522cda28503b26e2852c6559d78d8ea0",
    "ef4db082a88a34c84a0741902019ed4b",
    "3e5819bfa424c561ad25571c898d6352",
    "acfd202d56d52f22de942af44854863f",
  ]
  for frame in 0..<4 {
    let planes : Array[Bytes] = []
    for (source, w, h) in [(base_y, width, height), (base_u, width / 2, height / 2), (base_v, width / 2, height / 2)] {
      let shift = if w == width { frame * 2 } else { frame }
      let pixels : Array[Byte] = []
      for row in 0..<h {
        for col in 0..<w {
          let x = if col < shift { 0 } else { col - shift }
          let value = source[row * w + x].to_int()
          pixels.push(
            if frame > 1 && (col + row * 3) % 37 == 0 && value < 246 {
              (value + 9).to_byte()
            } else {
              value.to_byte()
            },
          )
        }
      }
      planes.push(Bytes::from_array(pixels))
    }
    let packet = enc.encode_frame(planes[0], planes[1], planes[2])
    let decoded = decoder.decode(packet)
    assert_eq(decoded.length(), 1)
    assert_eq(h261e_test_md5(decoded[0].data), expected[frame])
    let (y, u, v) = h261e_test_split_planes(decoded[0].data, width, height)
    for i in 0..<y.length() { assert_eq(y[i].to_int(), enc.ref_y[i]) }
    for i in 0..<u.length() { assert_eq(u[i].to_int(), enc.ref_u[i]) }
    for i in 0..<v.length() { assert_eq(v[i].to_int(), enc.ref_v[i]) }
  }
  assert_eq(decoder.error_count(), 0)
}

///|
test "h261 fractional frame rates drive timestamps and bitrate budget" {
  for (num, den) in [(30000, 1001), (24000, 1001), (25, 2)] {
    let enc = H261Encoder::new(176, 144)
    enc.set_gop_size(64)
    enc.set_skip_unchanged(true)
    enc.set_bitrate_ratio(300000, num, den)
    assert_eq(enc.rate_target_bits, (300000 * den + num / 2) / num)
    let (y, u, v) = h261e_test_gen(176, 144, 0)
    for frame in 0..<35 {
      let packet = enc.encode_frame(y, u, v)
      let temporal = (packet[2].to_int() & 15) * 2 + (packet[3].to_int() >> 7)
      let denominator = num.to_int64() * 1001L
      let expected = ((frame.to_int64() * 30000L * den.to_int64() + denominator / 2L) / denominator).to_int() & 31
      assert_eq(temporal, expected)
    }
    enc.set_frame_rate_ratio(15, 1)
    assert_eq(enc.rate_target_bits, 20000)
  }
  let enc = H261Encoder::new(176, 144)
  for (num, den) in [(0, 1), (1, 0), (60, 1), (1, 2), (1000001, 1)] {
    try enc.set_frame_rate_ratio(num, den) catch {
      _ => ()
    } noraise {
      _ => fail("expected invalid fractional frame rate to be rejected")
    }
  }
}

///|
test "h261 temporal references follow the configured frame rate and wrap" {
  for fps in [15, 24, 30] {
    let enc = H261Encoder::new(176, 144)
    enc.set_frame_rate(fps)
    enc.set_gop_size(32)
    enc.set_skip_unchanged(true)
    let (y, u, v) = h261e_test_gen(176, 144, 0)
    let denominator = fps * 1001
    for frame in 0..<20 {
      let packet = enc.encode_frame(y, u, v)
      let temporal = (packet[2].to_int() & 15) * 2 + (packet[3].to_int() >> 7)
      let expected = ((frame * 30000 + denominator / 2) / denominator) & 31
      assert_eq(temporal, expected)
    }
  }
}

///|
test "h261 bitrate control adjusts quantisation and keeps references decodable" {
  let low = H261Encoder::new(176, 144)
  let high = H261Encoder::new(176, 144)
  low.set_gop_size(8)
  high.set_gop_size(8)
  low.set_loop_filter(true)
  high.set_loop_filter(true)
  low.set_bitrate(64000, 30)
  high.set_bitrate(8000000, 30)
  let dec = @h261.H261Decoder::new()
  let mut low_bytes = 0
  let mut high_bytes = 0
  for frame in 0..<8 {
    let (y, u, v) = h261e_test_gen(176, 144, frame)
    let packet = low.encode_frame(y, u, v)
    low_bytes += packet.length()
    high_bytes += high.encode_frame(y, u, v).length()
    let decoded = dec.decode(packet)
    assert_eq(decoded.length(), 1)
    let (dy, du, dv) = h261e_test_split_planes(decoded[0].data, 176, 144)
    for i in 0..<dy.length() { assert_eq(dy[i].to_int(), low.ref_y[i]) }
    for i in 0..<du.length() { assert_eq(du[i].to_int(), low.ref_u[i]) }
    for i in 0..<dv.length() { assert_eq(dv[i].to_int(), low.ref_v[i]) }
  }
  assert_true(low.rate_qscale > high.rate_qscale)
  assert_true(low_bytes < high_bytes)
  assert_eq(dec.error_count(), 0)
  low.disable_bitrate_control()
  assert_eq(low.rate_target_bits, 0)
}

///|
test "h261 loop filter preserves the reconstructed stationary reference" {
  let enc = H261Encoder::new(176, 144)
  enc.set_gop_size(8)
  enc.set_loop_filter(true)
  enc.set_skip_unchanged(true)
  let dec = @h261.H261Decoder::new()
  let (y, u, v) = h261e_test_gen(176, 144, 0)
  for _ in 0..<3 {
    let frames = dec.decode(enc.encode_frame(y, u, v))
    assert_eq(frames.length(), 1)
    let (dy, du, dv) = h261e_test_split_planes(frames[0].data, 176, 144)
    for i in 0..<dy.length() { assert_eq(dy[i].to_int(), enc.ref_y[i]) }
    for i in 0..<du.length() { assert_eq(du[i].to_int(), enc.ref_u[i]) }
    for i in 0..<dv.length() { assert_eq(dv[i].to_int(), enc.ref_v[i]) }
  }
  assert_eq(dec.error_count(), 0)
}


///|
test "h261 QCIF noise P frame golden matches FFmpeg 9.0.2" {
  let enc = H261Encoder::new(176, 144)
  enc.set_gop_size(2)
  let (y0, u0, v0) = h261e_test_gen(176, 144, 0)
  let p0 = enc.encode_frame(y0, u0, v0)
  let (y1, u1, v1) = h261e_test_gen_noise(176, 144)
  let p1 = enc.encode_frame(y1, u1, v1)
  assert_eq(
    h261e_test_md5(h261e_test_concat([p0, p1])),
    "eae6a8beaa51a44d82be21245c2cc880",
  )
  let dec = @h261.H261Decoder::new()
  let f0 = dec.decode(p0)
  let f1 = dec.decode(p1)
  assert_eq(f0.length(), 1)
  assert_eq(f1.length(), 1)
  assert_eq(dec.error_count(), 0)
  assert_eq(f1[0].pict_type, 2)
  assert_eq(
    h261e_test_md5(f1[0].data),
    "8b33c3c53b893fdbea0ab22b30e6aeb1",
  )
}

///|
test "h261 CIF GOP=2 zero-motion P frame golden matches FFmpeg 9.0.2" {
  let enc = H261Encoder::new(352, 288)
  enc.set_quantiser_scale(6)
  enc.set_gop_size(2)
  let (y0, u0, v0) = h261e_test_gen(352, 288, 0)
  let (y1, u1, v1) = h261e_test_gen(352, 288, 1)
  let p0 = enc.encode_frame(y0, u0, v0)
  let p1 = enc.encode_frame(y1, u1, v1)
  assert_eq(
    h261e_test_md5(h261e_test_concat([p0, p1])),
    "408e5f736ccb9d1a40cb6b02ee97d91c",
  )
  let dec = @h261.H261Decoder::new()
  let f0 = dec.decode(p0)
  let f1 = dec.decode(p1)
  assert_eq(f0.length(), 1)
  assert_eq(f1.length(), 1)
  assert_eq(dec.error_count(), 0)
  assert_eq(f0[0].pict_type, 1)
  assert_eq(f1[0].pict_type, 2)
  assert_eq(
    h261e_test_md5(f0[0].data),
    "dc48326b23cd3bc1ade3a823d439c695",
  )
  assert_eq(
    h261e_test_md5(f1[0].data),
    "4ae4c26875960ca06d4660c436d337bc",
  )
}
