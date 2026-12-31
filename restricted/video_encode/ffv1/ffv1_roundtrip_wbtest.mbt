/// Whitebox roundtrip tests: encode with the ported FFV1 encoder, decode
/// with the ported decoder, compare the packed picture bytes.

///|
fn mk_yuv420_picture(w : Int, h : Int, phase : Int) -> Ffv1Picture {
  let y : FixedArray[Int] = FixedArray::make(w * h, 0)
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let u : FixedArray[Int] = FixedArray::make(cw * ch, 0)
  let v : FixedArray[Int] = FixedArray::make(cw * ch, 0)
  for j = 0; j < h; j = j + 1 {
    for i = 0; i < w; i = i + 1 {
      y[j * w + i] = ((i * 4 + j * 3 + phase) % 256)
    }
  }
  for j = 0; j < ch; j = j + 1 {
    for i = 0; i < cw; i = i + 1 {
      u[j * cw + i] = (128 + i + phase) % 256
      v[j * cw + i] = (200 - j + phase) % 256
    }
  }
  { pix_fmt: "yuv420p", width: w, height: h, planes: [y, u, v] }
}

///|
fn pack_yuv420(p : Ffv1Picture) -> Bytes {
  let w = p.width
  let h = p.height
  let cw = (w + 1) / 2
  let ch = (h + 1) / 2
  let out : Array[Byte] = []
  for i = 0; i < w * h; i = i + 1 {
    out.push(p.planes[0][i].to_byte())
  }
  for i = 0; i < cw * ch; i = i + 1 {
    out.push(p.planes[1][i].to_byte())
  }
  for i = 0; i < cw * ch; i = i + 1 {
    out.push(p.planes[2][i].to_byte())
  }
  Bytes::from_array(out)
}

///|
test "ffv1 rac symbol roundtrip" {
  let c = @dec.RangeCoder::make()
  let buf : Array[Byte] = Array::make(4096, b'\x00')
  c.init_encoder(buf, 0, 4096)
  c.build_rac_states(214748364, 256 - 8)
  let st : FixedArray[Int] = FixedArray::make(32, 128)
  let values : Array[Int] = [0, 1, 2, 3, 255, 256, 1000, -1, -5, -300, 65535]
  for v in values {
    @dec.put_symbol(c, st, 0, v, true)
  }
  let n = c.rac_terminate(0)
  let d = @dec.RangeCoder::make()
  d.init_decoder(buf, 0, n + 8)
  d.build_rac_states(214748364, 256 - 8)
  let st2 : FixedArray[Int] = FixedArray::make(32, 128)
  for v in values {
    assert_eq(@dec.ffv1_get_symbol(d, st2, true), v)
  }
}

///|
test "ffv1 rac state tables mirror" {
  let c = @dec.RangeCoder::make()
  c.build_rac_states(214748364, 256 - 8)
  for i = 1; i < 255; i = i + 1 {
    assert_eq(c.zero_state[i], 256 - c.one_state[256 - i])
  }
  assert_true(c.one_state[128] != 0)
}

///|
test "ffv1 yuv420p v3 rice roundtrip" {
  let enc = Ffv1Encoder::new("yuv420p", 64, 48)
  let ed = enc.extradata()
  assert_true(ed.length() > 4)
  let dec = @dec.Ffv1Decoder::new(64, 48, extradata=ed)
  let p0 = mk_yuv420_picture(64, 48, 0)
  let pkt = enc.encode_frame(p0, force_key=true)
  assert_eq(dec.error_count(), 0)
  let frames = dec.decode(pkt)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, "yuv420p")
  assert_eq(frames[0].width, 64)
  assert_eq(frames[0].height, 48)
  assert_true(frames[0].has_chroma)
  assert_eq(frames[0].log2_chroma_w, 1)
  assert_eq(frames[0].log2_chroma_h, 1)
  assert_eq(frames[0].data, pack_yuv420(p0))
  // Inter frame through the same context state.
  let p1 = mk_yuv420_picture(64, 48, 7)
  let pkt2 = enc.encode_frame(p1)
  let frames2 = dec.decode(pkt2)
  assert_eq(frames2.length(), 1)
  assert_eq(frames2[0].data, pack_yuv420(p1))
}

///|
test "ffv1 v4 integer video with multiple clipped slices and crc mode 2" {
  let enc = Ffv1Encoder::new(
    "yuv420p", 33, 25, version=4, ac=1, ec=2,
    num_h_slices=3, num_v_slices=2,
  )
  let dec = @dec.Ffv1Decoder::new(33, 25, extradata=enc.extradata())
  for phase in [0, 7, 11] {
    let picture = mk_yuv420_picture(33, 25, phase)
    let frames = dec.decode(enc.encode_frame(picture))
    assert_eq(dec.error_count(), 0)
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].data, pack_yuv420(picture))
  }
}

///|
test "ffv1 two-pass range coding emits learned states and decodes losslessly" {
  let pictures = [mk_yuv420_picture(32, 24, 0), mk_yuv420_picture(32, 24, 7)]
  for ac in [1, 2] {
    let pass1 = Ffv1Encoder::new("yuv420p", 32, 24, ac~, pass1=true)
    for picture in pictures {
      ignore(pass1.encode_frame(picture))
    }
    let stats = pass1.pass_stats().unwrap()
    let pass2 = Ffv1Encoder::new("yuv420p", 32, 24, ac~, stats_in=stats)
    let header = pass2.extradata()
    assert_true(header != pass1.extradata())
    let dec = @dec.Ffv1Decoder::new(32, 24, extradata=header)
    for picture in pictures {
      let frames = dec.decode(pass2.encode_frame(picture))
      assert_eq(dec.error_count(), 0)
      assert_eq(frames.length(), 1)
      assert_eq(frames[0].data, pack_yuv420(picture))
    }
  }
}

///|
test "ffv1 v4 floating-point remap preserves IEEE payloads" {
  let width = 16
  let height = 8
  let payloads = [0, 1, 0x1000, 0x7f80, 0xffff, 0x3f800000, 0x7fc00000, -1]
  for (pix_fmt, step, count) in [
    ("grayf16le", 2, 1), ("yaf16le", 2, 2), ("gbrpf16le", 2, 3),
    ("gbrapf16le", 2, 4), ("gbrpf32le", 4, 3), ("gbrapf32le", 4, 4),
  ] {
    let planes : Array[FixedArray[Int]] = []
    for p in 0..<count {
      planes.push(FixedArray::makei(width * height, fn(i) {
        payloads[(i + p * 3) % payloads.length()]
      }))
    }
    let bytes : Array[Byte] = []
    if pix_fmt == "yaf16le" {
      for i in 0..<(width * height) {
        for plane in planes {
          for byte in 0..<step {
            bytes.push((plane[i] >> (8 * byte)).to_byte())
          }
        }
      }
    } else {
      for plane in planes {
        for value in plane {
          for byte in 0..<step {
            bytes.push((value >> (8 * byte)).to_byte())
          }
        }
      }
    }
    let enc = Ffv1Encoder::new(pix_fmt, width, height, version=4)
    let dec = @dec.Ffv1Decoder::new(width, height, extradata=enc.extradata())
    let frames = dec.decode(enc.encode_frame({ pix_fmt, width, height, planes }))
    assert_eq(dec.error_count(), 0, msg=pix_fmt)
    assert_eq(frames.length(), 1, msg=pix_fmt)
    assert_eq(frames[0].pix_fmt, pix_fmt)
    assert_eq(frames[0].data, Bytes::from_array(bytes), msg=pix_fmt)
  }
}

///|
test "ffv1 v4 Bayer RGGB preserves a multi-slice mosaic" {
  let pix_fmt = "bayer_rggb16le"
  let width = 30
  let height = 20
  let mosaic = FixedArray::makei(width * height, fn(i) { (i * 1057) & 65535 })
  let bytes : Array[Byte] = []
  for value in mosaic {
    bytes.push(value.to_byte())
    bytes.push((value >> 8).to_byte())
  }
  let enc = Ffv1Encoder::new(pix_fmt, width, height, version=4, num_h_slices=2, num_v_slices=3)
  let dec = @dec.Ffv1Decoder::new(width, height, extradata=enc.extradata())
  let frames = dec.decode(enc.encode_frame({ pix_fmt, width, height, planes: [mosaic] }))
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, pix_fmt)
  assert_eq(frames[0].data, Bytes::from_array(bytes))
}

///|
test "ffv1 yuv422p v1 range roundtrip" {
  let enc = Ffv1Encoder::new(
    "yuv422p",
    48,
    32,
    version=1,
    ac=1,
    gop_size=1,
  )
  let dec = @dec.Ffv1Decoder::new(48, 32)
  let w = 48
  let h = 32
  let cw = w / 2
  let y : FixedArray[Int] = FixedArray::make(w * h, 0)
  let u : FixedArray[Int] = FixedArray::make(cw * h, 0)
  let v : FixedArray[Int] = FixedArray::make(cw * h, 0)
  for i = 0; i < w * h; i = i + 1 {
    y[i] = (i * 7) % 256
  }
  for i = 0; i < cw * h; i = i + 1 {
    u[i] = 128
    v[i] = (60 + i) % 256
  }
  let pict : Ffv1Picture = {
    pix_fmt: "yuv422p",
    width: w,
    height: h,
    planes: [y, u, v],
  }
  let pkt = enc.encode_frame(pict, force_key=true)
  let frames = dec.decode(pkt)
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, "yuv422p")
  assert_eq(frames[0].log2_chroma_w, 1)
  assert_eq(frames[0].data, pict_to_bytes(pict))
}

///|
test "ffv1 rgb32 v3 roundtrip with inter frame" {
  let enc = Ffv1Encoder::new("0rgb32", 40, 30, gop_size=2)
  let ed = enc.extradata()
  let dec = @dec.Ffv1Decoder::new(40, 30, extradata=ed)
  let w = 40
  let h = 30
  let mk_rgb = fn(phase : Int) -> Ffv1Picture {
    let p : FixedArray[Int] = FixedArray::make(w * h, 0)
    for j = 0; j < h; j = j + 1 {
      for i = 0; i < w; i = i + 1 {
        let r = (i * 6 + phase) % 256
        let g = (j * 8 + phase) % 256
        let b = (i + j * 2 + phase) % 256
        p[j * w + i] = b | (g << 8) | (r << 16)
      }
    }
    { pix_fmt: "0rgb32", width: w, height: h, planes: [p] }
  }
  let p0 = mk_rgb(0)
  let frames = dec.decode(enc.encode_frame(p0, force_key=true))
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, "0rgb32")
  assert_eq(frames[0].data, rgb32_bytes(p0))
  let p1 = mk_rgb(11)
  let frames2 = dec.decode(enc.encode_frame(p1))
  assert_eq(frames2.length(), 1)
  assert_eq(frames2[0].data, rgb32_bytes(p1))
}

///|
fn rgb32_bytes(p : Ffv1Picture) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < p.width * p.height; i = i + 1 {
    let v = p.planes[0][i]
    out.push((v & 0xFF).to_byte())
    out.push(((v >> 8) & 0xFF).to_byte())
    out.push(((v >> 16) & 0xFF).to_byte())
    out.push(((v >> 24) & 0xFF).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn pict_to_bytes(p : Ffv1Picture) -> Bytes {
  if p.pix_fmt.has_prefix("yuv") || p.pix_fmt.has_prefix("yuva") {
    if p.pix_fmt.contains("10le") || p.pix_fmt.contains("16le") {
      let out : Array[Byte] = []
      for plane in p.planes {
        for i = 0; i < plane.length(); i = i + 1 {
          let v = plane[i] & 0xFFFF
          out.push((v & 0xFF).to_byte())
          out.push(((v >> 8) & 0xFF).to_byte())
        }
      }
      return Bytes::from_array(out)
    }
    let out : Array[Byte] = []
    for plane in p.planes {
      for i = 0; i < plane.length(); i = i + 1 {
        out.push(plane[i].to_byte())
      }
    }
    return Bytes::from_array(out)
  }
  if p.pix_fmt.has_prefix("gbr") {
    let out : Array[Byte] = []
    for plane in p.planes {
      for i = 0; i < p.width * p.height; i = i + 1 {
        let v = plane[i] & 0xFFFF
        out.push((v & 0xFF).to_byte())
        out.push(((v >> 8) & 0xFF).to_byte())
      }
    }
    return Bytes::from_array(out)
  }
  Bytes::from_array([])
}

///|
test "ffv1 yuv422p10le v3 range roundtrip" {
  let enc = Ffv1Encoder::new(
    "yuv422p10le",
    32,
    24,
    ac=1,
    gop_size=1,
  )
  let ed = enc.extradata()
  let dec = @dec.Ffv1Decoder::new(32, 24, extradata=ed)
  let w = 32
  let h = 24
  let y : FixedArray[Int] = FixedArray::make(w * h, 0)
  let u : FixedArray[Int] = FixedArray::make((w / 2) * h, 0)
  let v : FixedArray[Int] = FixedArray::make((w / 2) * h, 0)
  for j = 0; j < h; j = j + 1 {
    for i = 0; i < w; i = i + 1 {
      y[j * w + i] = 64 + ((i * 13 + j * 5) % 832)
    }
    for i = 0; i < w / 2; i = i + 1 {
      u[j * (w / 2) + i] = 400 + ((i + j) % 200)
      v[j * (w / 2) + i] = 800 - ((i * 3 + j) % 300)
    }
  }
  let pict : Ffv1Picture = {
    pix_fmt: "yuv422p10le",
    width: w,
    height: h,
    planes: [y, u, v],
  }
  let pkt = enc.encode_frame(pict, force_key=true)
  let frames = dec.decode(pkt)
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, "yuv422p10le")
  assert_eq(frames[0].bit_depth, 10)
  assert_eq(frames[0].data, pict_to_bytes(pict))
}

///|
test "ffv1 gray8 v1 golomb roundtrip" {
  let enc = Ffv1Encoder::new("gray8", 32, 32, version=1, gop_size=1)
  let dec = @dec.Ffv1Decoder::new(32, 32)
  let g : FixedArray[Int] = FixedArray::make(32 * 32, 0)
  for i = 0; i < 32 * 32; i = i + 1 {
    g[i] = (i % 17) * 15
  }
  let pict : Ffv1Picture = { pix_fmt: "gray8", width: 32, height: 32, planes: [g] }
  let pkt = enc.encode_frame(pict, force_key=true)
  let frames = dec.decode(pkt)
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, "gray8")
  assert_eq(frames[0].has_chroma, false)
  let out : Array[Byte] = []
  for i = 0; i < 32 * 32; i = i + 1 {
    out.push(g[i].to_byte())
  }
  assert_eq(frames[0].data, Bytes::from_array(out))
}

///|
test "ffv1 v3 four slices roundtrip" {
  let enc = Ffv1Encoder::new(
    "yuv420p",
    64,
    48,
    gop_size=1,
    num_h_slices=2,
    num_v_slices=2,
  )
  let ed = enc.extradata()
  let dec = @dec.Ffv1Decoder::new(64, 48, extradata=ed)
  let p0 = mk_yuv420_picture(64, 48, 3)
  let frames = dec.decode(enc.encode_frame(p0, force_key=true))
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].data, pack_yuv420(p0))
}

///|
test "ffv1 damaged packet keeps going" {
  let enc = Ffv1Encoder::new("yuv420p", 64, 48)
  let ed = enc.extradata()
  let dec = @dec.Ffv1Decoder::new(64, 48, extradata=ed)
  let p0 = mk_yuv420_picture(64, 48, 0)
  let pkt = enc.encode_frame(p0, force_key=true)
  // Corrupt the middle of the slice payload; the frame must still come out
  // (possibly damaged) without crashing.
  let corrupted = pkt
  let mid = pkt.length() / 2
  let arr = @dec.bytes_to_byte_array(pkt)
  arr[mid] = (arr[mid].to_int() ^ 0xFF).to_byte()
  let _ = corrupted
  let frames = dec.decode(Bytes::from_array(arr))
  assert_eq(frames.length(), 1)
}

///|
test "ffv1 gbrp16le roundtrip" {
  let enc = Ffv1Encoder::new("gbrp16le", 24, 20, ac=1, gop_size=1)
  let ed = enc.extradata()
  let dec = @dec.Ffv1Decoder::new(24, 20, extradata=ed)
  let w = 24
  let h = 20
  let g : FixedArray[Int] = FixedArray::make(w * h, 0)
  let b : FixedArray[Int] = FixedArray::make(w * h, 0)
  let r : FixedArray[Int] = FixedArray::make(w * h, 0)
  for i = 0; i < w * h; i = i + 1 {
    g[i] = 1000 + (i % 1000)
    b[i] = 3000 + (i % 2000)
    r[i] = 60000 - (i % 1000)
  }
  let pict : Ffv1Picture = {
    pix_fmt: "gbrp16le",
    width: w,
    height: h,
    planes: [g, b, r],
  }
  let frames = dec.decode(enc.encode_frame(pict, force_key=true))
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pix_fmt, "gbrp16le")
  assert_eq(frames[0].data, pict_to_bytes(pict))
}

///|
test "ffv1 v0 inline 8-bit headers roundtrip with rice and range coders" {
  for ac in [0, 1, 2] {
    let enc = Ffv1Encoder::new("yuv420p", 64, 48, version=0, ac~, gop_size=12)
    // Version 0 has no global header; both key and inter frames are inline.
    let dec = @dec.Ffv1Decoder::new(64, 48)
    for phase in [0, 7, 19] {
      let picture = mk_yuv420_picture(64, 48, phase)
      let frames = dec.decode(enc.encode_frame(picture))
      assert_eq(dec.error_count(), 0)
      assert_eq(frames.length(), 1)
      assert_eq(frames[0].data, pack_yuv420(picture))
    }
  }
}

///|
test "ffv1 v2 single and multi-slice roundtrip with rice and range coders" {
  for ac in [0, 1, 2] {
    for (nh, nv) in [(1, 1), (2, 2), (3, 2)] {
      let enc = Ffv1Encoder::new(
        "yuv420p", 64, 48, version=2, ac~, gop_size=12,
        num_h_slices=nh, num_v_slices=nv,
      )
      let dec = @dec.Ffv1Decoder::new(64, 48, extradata=enc.extradata())
      for (phase, force_key) in [(0, true), (5, false), (13, true), (21, false)] {
        let picture = mk_yuv420_picture(64, 48, phase)
        let frames = dec.decode(enc.encode_frame(picture, force_key~))
        assert_eq(dec.error_count(), 0)
        assert_eq(frames.length(), 1)
        assert_eq(frames[0].data, pack_yuv420(picture))
      }
    }
  }
}
