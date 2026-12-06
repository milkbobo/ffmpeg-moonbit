///|
fn dds_test_u32(data : Array[Byte], offset : Int32, value : Int32) -> Unit {
  for i in 0..<4 {
    data[offset + i] = (value >> (8 * i)).to_byte()
  }
}

///|
fn dds_test_file(
  width : Int32,
  height : Int32,
  fourcc : Bytes,
  dxgi : Int32,
  raw : (Int32, Int32, Int32, Int32, Int32),
  payload_size : Int32,
) -> Bytes {
  let offset = if dxgi != 0 { 148 } else { 128 }
  let data = Array::make(offset + payload_size, (0 : Byte))
  for i, byte in b"DDS " {
    data[i] = byte
  }
  dds_test_u32(data, 4, 124)
  dds_test_u32(data, 8, if fourcc.length() == 4 { 0x81007 } else { 0x100f })
  dds_test_u32(data, 12, height)
  dds_test_u32(data, 16, width)
  dds_test_u32(
    data,
    20,
    if fourcc.length() == 4 {
      payload_size
    } else {
      width * raw.0 / 8
    },
  )
  dds_test_u32(data, 76, 32)
  dds_test_u32(data, 80, if fourcc.length() == 4 { 4 } else { 0x40 })
  for i, byte in fourcc {
    data[84 + i] = byte
  }
  let (bits, r, g, b, a) = raw
  dds_test_u32(data, 88, bits)
  dds_test_u32(data, 92, r)
  dds_test_u32(data, 96, g)
  dds_test_u32(data, 100, b)
  dds_test_u32(data, 104, a)
  dds_test_u32(data, 108, 0x1000)
  if dxgi != 0 {
    dds_test_u32(data, 128, dxgi)
    dds_test_u32(data, 132, 3)
    dds_test_u32(data, 140, 1)
  }
  for i in 0..<payload_size {
    data[offset + i] = (i * 169 + i * i * 23 + 37).to_byte()
  }
  Bytes::from_array(data)
}

///|
fn dds_test_cases() -> Array[(String, Bytes, String)] {
  let cases = []
  for
    entry in [
      ("dxt1", b"DXT1", 0, 8),
      ("dxt2", b"DXT2", 0, 16),
      ("dxt3", b"DXT3", 0, 16),
      ("dxt4", b"DXT4", 0, 16),
      ("dxt5", b"DXT5", 0, 16),
      ("ati1", b"ATI1", 0, 8),
      ("ati2", b"ATI2", 0, 16),
      ("bc4s", b"BC4S", 0, 8),
      ("bc5u", b"BC5U", 0, 16),
      ("bc5s", b"BC5S", 0, 16),
      ("dx_bc1", b"DX10", 72, 8),
      ("dx_bc2", b"DX10", 74, 16),
      ("dx_bc3", b"DX10", 77, 16),
      ("dx_bc4u", b"DX10", 80, 8),
      ("dx_bc4s", b"DX10", 81, 8),
      ("dx_bc5u", b"DX10", 83, 16),
      ("dx_bc5s", b"DX10", 84, 16),
    ] {
    let (name, tag, dxgi, block_size) = entry
    let file = dds_test_file(7, 5, tag, dxgi, (0, 0, 0, 0, 0), block_size * 4)
    cases.push((name, file, "rgba"))
  }
  for
    entry in [
      ("gray", (8, 0xff, 0, 0, 0)),
      ("ya8", (16, 0xff, 0, 0, 0xff00)),
      ("gray16le", (16, 0xffff, 0, 0, 0)),
      ("rgb555le", (16, 0x7c00, 0x3e0, 0x1f, 0)),
      ("rgb565le", (16, 0xf800, 0x7e0, 0x1f, 0)),
      ("bgr24", (24, 0xff0000, 0xff00, 0xff, 0)),
      ("bgr0", (32, 0xff0000, 0xff00, 0xff, 0)),
      ("rgb0", (32, 0xff, 0xff00, 0xff0000, 0)),
      ("bgra", (32, 0xff0000, 0xff00, 0xff, 0xff000000)),
      ("rgba", (32, 0xff, 0xff00, 0xff0000, 0xff000000)),
    ] {
    let (name, masks) = entry
    let file = dds_test_file(7, 5, b"", 0, masks, 35 * (masks.0 / 8))
    cases.push((name, file, name))
  }
  cases
}

///|
/// FFmpeg 9.0.3 native rawvideo MD5s for the deterministic fixtures above.
test "dds: FFmpeg pixel parity through the playback facade" {
  let expected = {
    "dxt1": "b0f38c5807fcac91f4cef9a779a58e80",
    "dxt2": "4c7108d20a5b5ed510be5918244adf0b",
    "dxt3": "5960128697d5506f5473ea40e73c0270",
    "dxt4": "9ca884ff30caeaa8a4d53183dcde8bf9",
    "dxt5": "a40808e2c9c097c263a72ddd28ce704d",
    "ati1": "8d3ff4978f6085c39a65dd6bafa440de",
    "ati2": "49a97b6fd76c4519048ef9d11d6fada3",
    "bc4s": "0988de6fbeb7f121a9b1cf1ab50e59b3",
    "bc5u": "b5d3db94d3e7f561778c000748c62f5e",
    "bc5s": "ab9f559f85e0de88eb74994b71a710c1",
    "dx_bc1": "b0f38c5807fcac91f4cef9a779a58e80",
    "dx_bc2": "5960128697d5506f5473ea40e73c0270",
    "dx_bc3": "a40808e2c9c097c263a72ddd28ce704d",
    "dx_bc4u": "8d3ff4978f6085c39a65dd6bafa440de",
    "dx_bc4s": "0988de6fbeb7f121a9b1cf1ab50e59b3",
    "dx_bc5u": "b5d3db94d3e7f561778c000748c62f5e",
    "dx_bc5s": "ab9f559f85e0de88eb74994b71a710c1",
    "gray": "c3df3afa790563a6f097b29ed4eac11f",
    "ya8": "66b03544aa72ceb4d54382ff90f27fc9",
    "gray16le": "66b03544aa72ceb4d54382ff90f27fc9",
    "rgb555le": "66b03544aa72ceb4d54382ff90f27fc9",
    "rgb565le": "66b03544aa72ceb4d54382ff90f27fc9",
    "bgr24": "bde0267fa529cf0a923d42a7609e15e9",
    "bgr0": "062ac456a516ed79c84e700d656e5e56",
    "rgb0": "062ac456a516ed79c84e700d656e5e56",
    "bgra": "062ac456a516ed79c84e700d656e5e56",
    "rgba": "062ac456a516ed79c84e700d656e5e56",
  }
  for entry in dds_test_cases() {
    let (name, bytes, pix_fmt) = entry
    assert_eq(av_dds_probe(bytes), probe_score_max - 1, msg=name)
    let media = MediaFile::open(bytes)
    assert_eq(media.format_name, "dds_pipe", msg=name)
    assert_eq(media.streams.length(), 1, msg=name)
    assert_eq(media.streams[0].codec_id, "dds", msg=name)
    let decoder = VideoDecoder::open(media.streams[0])
    let frames = decoder.decode(media.next_packet().unwrap())
    assert_eq(frames.length(), 1, msg=name)
    let frame = frames[0]
    assert_eq(frame.width(), 7, msg=name)
    assert_eq(frame.height(), 5, msg=name)
    assert_eq(frame.image_pixel_format(), Some(pix_fmt), msg=name)
    assert_eq(sr_md5(frame.pixel_bytes()), expected[name], msg=name)
    assert_true(media.next_packet() is None, msg=name)
  }
}

///|
test "dds: truncated headers and surfaces fail before decoding" {
  let dx10 = dds_test_file(7, 5, b"DX10", 77, (0, 0, 0, 0, 0), 64)
  for length in [0, 4, 16, 127, 128, 147, 148, dx10.length() - 1] {
    assert_true(@libavcodec.av_dds_decode(dx10[:length]) is Err(_))
  }
  let raw = dds_test_file(2, 2, b"", 0, (24, 0xff0000, 0xff00, 0xff, 0), 11)
  assert_true(@libavcodec.av_dds_decode(raw) is Err(_))
  let huge = dds_test_file(65536, 65536, b"DXT1", 0, (0, 0, 0, 0, 0), 0)
  assert_true(@libavcodec.av_dds_decode(huge) is Err(_))
  let bad_width = dds_test_file(0, 7, b"DXT1", 0, (0, 0, 0, 0, 0), 16)
  assert_true(@libavcodec.av_dds_decode(bad_width) is Err(_))
  let bc7 = dds_test_file(4, 4, b"DX10", 98, (0, 0, 0, 0, 0), 16)
  assert_true(@libavcodec.av_dds_decode(bc7) is Err(_))
  let cut = dx10[:dx10.length() - 1].to_owned()
  let rejected = try {
    ignore(MediaFile::open(cut))
    false
  } catch {
    DemuxError(_) => true
    _ => false
  }
  assert_true(rejected)
}

///|
test "dds: BC1 transparent selector and odd dimensions" {
  let header = dds_test_file(3, 1, b"DXT1", 0, (0, 0, 0, 0, 0), 8)
  // Black and white endpoints, selectors 3, 2, 1, 0. The fourth pixel is cropped.
  let data = header[:128].to_owned() + b"\x00\x00\xff\xff\x1b\x00\x00\x00"
  let image = @libavcodec.av_dds_decode(data).unwrap()
  assert_eq(image.data(), b"\x00\x00\x00\x00\x7f\x7f\x7f\xff\xff\xff\xff\xff")
}
