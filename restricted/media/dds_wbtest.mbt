///|
/// White-box tests for the extended DDS decoder: DX10 uncompressed formats,
/// UYVY/YUY2, paletted surfaces and the FFmpeg post-processing modes.
fn dds_test_w32(b : Array[Byte], off : Int, v : Int) -> Unit {
  b[off] = (v & 0xff).to_byte()
  b[off + 1] = ((v >> 8) & 0xff).to_byte()
  b[off + 2] = ((v >> 16) & 0xff).to_byte()
  b[off + 3] = ((v >> 24) & 0xff).to_byte()
}

///|
fn dds_test_make(
  width : Int,
  height : Int,
  flags : Int,
  fourcc : String,
  bpp : Int,
  r : Int,
  g : Int,
  b : Int,
  a : Int,
  gimp : String,
  payload : Array[Byte],
  dxgi : Int,
) -> Bytes {
  let has_dx10 = fourcc == "DX10"
  let off = if has_dx10 { 148 } else { 128 }
  let buf = Array::make(off + payload.length(), b'\x00')
  for i in 0..<4 {
    buf[i] = b"DDS "[i]
  }
  dds_test_w32(buf, 4, 124)
  dds_test_w32(buf, 8, 0x1007)
  dds_test_w32(buf, 12, height)
  dds_test_w32(buf, 16, width)
  dds_test_w32(buf, 20, width * 4)
  if gimp.length() >= 4 {
    for i in 0..<4 {
      buf[44 + i] = gimp[i].to_byte()
    }
  }
  dds_test_w32(buf, 76, 32)
  dds_test_w32(buf, 80, flags)
  for i in 0..<4 {
    buf[84 + i] = fourcc[i].to_byte()
  }
  dds_test_w32(buf, 88, bpp)
  dds_test_w32(buf, 92, r)
  dds_test_w32(buf, 96, g)
  dds_test_w32(buf, 100, b)
  dds_test_w32(buf, 104, a)
  if has_dx10 {
    dds_test_w32(buf, 128, dxgi)
    dds_test_w32(buf, 132, 3)
    dds_test_w32(buf, 136, 0)
    dds_test_w32(buf, 140, 0)
    dds_test_w32(buf, 144, 0)
  }
  for i in 0..<payload.length() {
    buf[off + i] = payload[i]
  }
  Bytes::from_array(buf)
}

///|
fn dds_test_decode(
  dds : Bytes,
  fmt : String,
  w : Int,
  h : Int,
) -> Bytes raise {
  let (info, pixels) = decode(dds)
  guard info is {
    "format": "dds",
    "width": Number(width, ..),
    "height": Number(height, ..),
    "pixel_format": String(pix_fmt),
    ..
  } else {
    fail("unexpected DDS info shape")
  }
  if width.to_int() != w || height.to_int() != h || pix_fmt != fmt {
    fail("unexpected DDS info: \{info.stringify()}")
  }
  pixels.to_owned()
}

///|
fn dds_test_bytes_eq(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
test "DDS DX10 raw, UYVY and palette formats decode" {
  let payload : Array[Byte] = Array::makei(64, i => ((i * 11 + 3) & 0xff).to_byte())
  // DX10 uncompressed formats copy pixels and report the FFmpeg format name.
  for c in [
    (28, "bgra", 4 * 4),
    (87, "rgba", 4 * 4),
    (85, "rgb565le", 2 * 4),
    (11, "bgra64le", 8 * 4),
  ] {
    let (dxgi, fmt, len) = c
    let pl = payload[:2 * 2 * len / 4].to_owned()
    let dds = dds_test_make(2, 2, 4, "DX10", 32, 0, 0, 0, 0, "    ", pl, dxgi)
    let pixels = dds_test_decode(dds, fmt, 2, 2)
    assert_true(dds_test_bytes_eq(pixels, Bytes::from_array(pl)))
  }
  let dds_uyvy = dds_test_make(4, 2, 4, "UYVY", 16, 0, 0, 0, 0, "", payload[:16].to_owned(), 0)
  assert_true(
    dds_test_bytes_eq(
      dds_test_decode(dds_uyvy, "uyvy422", 4, 2),
      Bytes::from_array(payload[:16].to_owned()),
    ),
  )
  let dds_yuyv = dds_test_make(4, 2, 4, "YUY2", 16, 0, 0, 0, 0, "", payload[:16].to_owned(), 0)
  assert_true(
    dds_test_bytes_eq(
      dds_test_decode(dds_yuyv, "yuyv422", 4, 2),
      Bytes::from_array(payload[:16].to_owned()),
    ),
  )
  // Paletted P8 surface: 1024-byte palette is reordered per entry and the
  // index plane is appended by the media wrapper (indices + palette).
  let pl = Array::make(1032, b'\x00')
  for i in 0..<1024 {
    pl[i] = ((i * 5 + 1) & 0xff).to_byte()
  }
  for i in 0..<8 {
    pl[1024 + i] = i.to_byte()
  }
  let dds_p8 = dds_test_make(4, 2, 4, "P8  ", 8, 0, 0, 0, 0, "", pl, 0)
  let out = dds_test_decode(dds_p8, "pal8", 4, 2)
  assert_eq(out.length(), 8 + 1024)
  for i in 0..<8 {
    assert_eq(out[i].to_int(), i)
  }
  for i in 0..<4 {
    assert_eq(out[8 + i * 4].to_int(), pl[i * 4 + 2].to_int())
    assert_eq(out[8 + i * 4 + 1].to_int(), pl[i * 4 + 1].to_int())
    assert_eq(out[8 + i * 4 + 2].to_int(), pl[i * 4].to_int())
    assert_eq(out[8 + i * 4 + 3].to_int(), pl[i * 4 + 3].to_int())
  }
  let dds_pal = dds_test_make(4, 2, 32, "    ", 8, 0, 0, 0, 0, "", pl, 0)
  assert_true(dds_test_bytes_eq(dds_test_decode(dds_pal, "pal8", 4, 2), out))
  // Swapped YA8 masks exchange luma and alpha bytes.
  let raw_ya : Array[Byte] = [10, 20, 30, 40]
  let dds_ya = dds_test_make(2, 1, 0, "    ", 16, 0xff00, 0, 0, 0xff, "", raw_ya, 0)
  let expected_ya : Array[Byte] = [20, 10, 40, 30]
  assert_true(dds_test_bytes_eq(dds_test_decode(dds_ya, "ya8", 2, 1), Bytes::from_array(expected_ya)))
  // 16-bit RGB555 masks with or without alpha select rgb555le.
  let raw_555 : Array[Byte] = [0x1f, 0x00, 0xe0, 0x03]
  let dds_555 = dds_test_make(2, 1, 0, "    ", 16, 0x7c00, 0x3e0, 0x1f, 0, "", raw_555, 0)
  assert_true(dds_test_bytes_eq(dds_test_decode(dds_555, "rgb555le", 2, 1), Bytes::from_array(raw_555)))
}

///|
test "DDS post-processing and malformed input rejection" {
  let raw : Array[Byte] = [100, 200, 50, 128, 0, 0, 0, 255]
  let dds_aexp = dds_test_make(2, 1, 0, "    ", 32, 0xff, 0xff00, 0xff0000, 0xff000000, "AEXP", raw, 0)
  let out = dds_test_decode(dds_aexp, "rgba", 2, 1)
  let expected_aexp : Array[Byte] = [50, 100, 25, 255, 0, 0, 0, 255]
  assert_true(dds_test_bytes_eq(out, Bytes::from_array(expected_aexp)))
  // Raw YCoCg post-processing (YCG1) converts to RGBA bytes.
  let raw_ycg : Array[Byte] = [10, 138, 118, 100]
  let dds_ycg = dds_test_make(1, 1, 0, "    ", 32, 0xff, 0xff00, 0xff0000, 0xff000000, "YCG1", raw_ycg, 0)
  let expected_ycg : Array[Byte] = [80, 110, 100, 10]
  assert_true(
    dds_test_bytes_eq(
      dds_test_decode(dds_ycg, "rgba", 1, 1),
      Bytes::from_array(expected_ycg),
    ),
  )
  // A DXT1 block with color0 red, color1 green and selector 0 decodes to
  // opaque red; the A2XY swizzle tag swaps R and G.
  let dxt1 : Array[Byte] = [0x00, 0xF8, 0xE0, 0x07, 0, 0, 0, 0]
  let dds_swz = dds_test_make(4, 4, 4, "DXT1", 0x59_58_32_41, 0, 0, 0, 0, "", dxt1, 0)
  let swz = dds_test_decode(dds_swz, "rgba", 4, 4)
  assert_eq(swz.length(), 64)
  assert_eq(swz[0].to_int(), 0)
  assert_eq(swz[1].to_int(), 255)
  assert_eq(swz[2].to_int(), 0)
  assert_eq(swz[3].to_int(), 255)
  // Malformed or unsupported surfaces are rejected.
  let bad : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("bad-fourcc", dds_test_make(4, 4, 4, "ABCD", 0, 0, 0, 0, 0, "", Array::make(8, b'\x00'), 0)),
    ("bad-palette-bpp", dds_test_make(4, 4, 32, "    ", 4, 0, 0, 0, 0, "", [], 0)),
    ("truncated-pixels", dds_test_make(4, 4, 0, "    ", 32, 0xff, 0xff00, 0xff0000, 0xff000000, "", Array::make(8, b'\x00'), 0)),
    ("truncated-dx10", dds_test_make(2, 2, 4, "DX10", 32, 0, 0, 0, 0, "", [], 11)),
    ("bad-dxgi", dds_test_make(2, 2, 4, "DX10", 32, 0, 0, 0, 0, "", Array::make(32, b'\x00'), 99)),
  ]
  for c in bad {
    let (label, input) = c
    ignore(label)
    try decode(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected DDS rejection")
    }
  }
}

///|
test "DDS 4bpp palette and G1 monochrome decode" {
  // 4bpp paletted surface: 16-entry palette (64 bytes) then packed nibbles,
  // low nibble first; the media wrapper appends the 1024-byte palette.
  let pl4 = Array::make(68, b'\x00')
  for i in 0..<64 {
    pl4[i] = ((i * 7 + 5) & 0xff).to_byte()
  }
  pl4[64] = b'\x21'
  pl4[65] = b'\x43'
  pl4[66] = b'\x8f'
  pl4[67] = b'\xaa'
  let dds4 = dds_test_make(4, 2, 0, "    ", 4, 0, 0, 0, 0, "", pl4, 0)
  let out4 = dds_test_decode(dds4, "pal8", 4, 2)
  assert_eq(out4.length(), 8 + 1024)
  let expected_idx : Array[Byte] = [1, 2, 3, 4, 15, 8, 10, 10]
  for i in 0..<8 {
    assert_eq(out4[i], expected_idx[i])
  }
  for i in 0..<16 {
    assert_eq(out4[8 + i * 4].to_int(), pl4[i * 4 + 2].to_int())
    assert_eq(out4[8 + i * 4 + 1].to_int(), pl4[i * 4 + 1].to_int())
    assert_eq(out4[8 + i * 4 + 2].to_int(), pl4[i * 4].to_int())
    assert_eq(out4[8 + i * 4 + 3].to_int(), pl4[i * 4 + 3].to_int())
  }
  for i in 72..<1032 {
    assert_eq(out4[i].to_int(), 0)
  }
  // Odd width: the high nibble of the last byte is padding and dropped.
  // Byte 0x0A supplies pixel 2 (low nibble 10); its high nibble is unused.
  let pl4_odd = Array::make(66, b'\x00')
  pl4_odd[64] = b'\x21'
  pl4_odd[65] = b'\x0a'
  let dds4_odd = dds_test_make(3, 1, 0, "    ", 4, 0, 0, 0, 0, "", pl4_odd, 0)
  let out4_odd = dds_test_decode(dds4_odd, "pal8", 3, 1)
  let expected_odd : Array[Byte] = [1, 2, 10]
  for i in 0..<3 {
    assert_eq(out4_odd[i], expected_odd[i])
  }
  // G1 monochrome bitmap: rows are MSB-first, padded to whole bytes.
  let raw_g1 : Array[Byte] = [0xAA, 0x55, 0x0F, 0xF0]
  let dds_g1 = dds_test_make(10, 2, 4, "G1  ", 1, 0, 0, 0, 0, "", raw_g1, 0)
  assert_true(
    dds_test_bytes_eq(
      dds_test_decode(dds_g1, "monob", 10, 2),
      Bytes::from_array(raw_g1),
    ),
  )
  // Truncated 4bpp / G1 payloads are rejected.
  let bad4 = dds_test_make(4, 2, 0, "    ", 4, 0, 0, 0, 0, "", pl4[:67].to_owned(), 0)
  let bad_g1 = dds_test_make(10, 2, 4, "G1  ", 1, 0, 0, 0, 0, "", raw_g1[:3].to_owned(), 0)
  for input in [bad4, bad_g1] {
    try decode(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected DDS rejection")
    }
  }
}
