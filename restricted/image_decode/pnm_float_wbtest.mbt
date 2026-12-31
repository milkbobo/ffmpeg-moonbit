///|
/// PFM/PHM decoding: signed scale selects endianness, rows are bottom-up,
/// RGB files become planar gbrpf32le, and half floats widen to binary32.

///|
fn pnm_f32_le(v : Float) -> Array[Byte] {
  let bits = v.reinterpret_as_uint()
  let out : Array[Byte] = []
  for i in 0..<4 {
    out.push(((bits >> (8 * i)) & 0xFFU).to_byte())
  }
  out
}

///|
fn pnm_f32_be(v : Float) -> Array[Byte] {
  let bits = v.reinterpret_as_uint()
  let out : Array[Byte] = []
  for i in 0..<4 {
    out.push(((bits >> (8 * (3 - i))) & 0xFFU).to_byte())
  }
  out
}

///|
fn pnm_u16_bytes(v : Int, little : Bool) -> Array[Byte] {
  if little {
    [(v & 0xFF).to_byte(), ((v >> 8) & 0xFF).to_byte()]
  } else {
    [((v >> 8) & 0xFF).to_byte(), (v & 0xFF).to_byte()]
  }
}

///|
fn pnm_f32_plane(values : Array[Float]) -> Bytes {
  let out : Array[Byte] = []
  for v in values {
    out.append(pnm_f32_le(v))
  }
  Bytes::from_array(out)
}

///|
test "pfm rgb little-endian maps bottom-up rows into gbrpf32le planes" {
  let data : Array[Byte] = []
  data.append(b"PF\n2 2\n-1.0\n".to_array()[:])
  for v in ([`n    // file row 0 (bottom): pixel (0,1) then pixel (1,1)
    0.0, 1.0, 2.0, 3.0, 4.0, 5.0,
    // file row 1 (top): pixel (0,0) then pixel (1,0)
    6.0, 7.0, 8.0, 9.0, 10.0, 11.0,
  ] : Array[Float]) {
    data.append(pnm_f32_le(v))
  }
  let image = av_pnm_decode(Bytes::from_array(data)).unwrap()
  assert_eq(image.width, 2)
  assert_eq(image.height, 2)
  assert_eq(image.pix_fmt, "gbrpf32le")
  assert_eq(image.bit_depth, 32)
  let expect_g = pnm_f32_plane([7.0, 10.0, 1.0, 4.0])
  let expect_b = pnm_f32_plane([8.0, 11.0, 2.0, 5.0])
  let expect_r = pnm_f32_plane([6.0, 9.0, 0.0, 3.0])
  let all = expect_g + expect_b + expect_r
  assert_eq(image.data, all)
}

///|
test "pfm gray big-endian scales samples by one over the positive scale" {
  let data : Array[Byte] = []
  data.append(b"Pf\n2 2\n2.0\n".to_array()[:])
  for v in ([2.0, 4.0, 6.0, 8.0] : Array[Float]) {
    data.append(pnm_f32_be(v))
  }
  let image = av_pnm_decode(Bytes::from_array(data)).unwrap()
  assert_eq(image.pix_fmt, "grayf32le")
  assert_eq(image.data, pnm_f32_plane([3.0, 4.0, 1.0, 2.0]))
}

///|
test "phm half floats widen and flip rows for RGB and gray" {
  let gray : Array[Byte] = []
  gray.append(b"Ph\n2 2\n-1.0\n".to_array()[:])
  // bottom row: 0.0, 0.5 (0x3800); top row: 1.0 (0x3C00), 2.0 (0x4000)
  for h in [0x0000, 0x3800, 0x3C00, 0x4000] {
    gray.append(pnm_u16_bytes(h, true))
  }
  let g = av_pnm_decode(Bytes::from_array(gray)).unwrap()
  assert_eq(g.pix_fmt, "grayf32le")
  assert_eq(g.data, pnm_f32_plane([1.0, 2.0, 0.0, 0.5]))

  let rgb : Array[Byte] = []
  rgb.append(b"PH\n1 1\n1.0\n".to_array()[:])
  // R=1.0, G=2.0, B=-0.0
  for h in [0x3C00, 0x4000, 0x8000] {
    rgb.append(pnm_u16_bytes(h, false))
  }
  let c = av_pnm_decode(Bytes::from_array(rgb)).unwrap()
  assert_eq(c.pix_fmt, "gbrpf32le")
  assert_eq(c.data, pnm_f32_plane([2.0, -0.0, 1.0]))
}

///|
test "pfm and phm reject invalid scale and truncated samples" {
  assert_true(av_pnm_decode(b"PF\n2 2\n0\n") is Err(_))
  assert_true(av_pnm_decode(b"PF\n2 2\nnan\n") is Err(_))
  assert_true(av_pnm_decode(b"PF\n2 2\n1.0\n" + b"\x00\x00\x00\x00") is Err(_))
}
