///|
/// White-box test for the Ogg/Theora demuxer and playback path (2026-12-16).

///|
fn ogg_theora_test_page(
  header_type : Int,
  granule : Int64,
  serial : Int,
  seq : Int,
  packets : Array[Bytes],
) -> Array[Byte] {
  let lace : Array[Byte] = []
  let payload : Array[Byte] = []
  for pkt in packets {
    let mut off = 0
    let mut rem = pkt.length()
    while rem >= 255 {
      lace.push(b'\xff')
      for j in 0..<255 {
        payload.push(pkt[off + j])
      }
      off += 255
      rem -= 255
    }
    lace.push(rem.to_byte())
    for j in 0..<rem {
      payload.push(pkt[off + j])
    }
  }
  let out : Array[Byte] = [
    b'O', b'g', b'g', b'S', b'\x00', header_type.to_byte(),
  ]
  for i in 0..<8 {
    out.push(((granule >> (i * 8)) & 0xFFL).to_byte())
  }
  for i in 0..<4 {
    out.push(((serial >> (i * 8)) & 0xFF).to_byte())
  }
  for i in 0..<4 {
    out.push(((seq >> (i * 8)) & 0xFF).to_byte())
  }
  for _ in 0..<4 {
    out.push(b'\x00')
  }
  out.push(lace.length().to_byte())
  for b in lace {
    out.push(b)
  }
  for b in payload {
    out.push(b)
  }
  let mut crc : UInt = 0U
  for b in out {
    crc = crc ^ (b.to_uint() << 24)
    for _ in 0..<8 {
      crc = if (crc & 0x80000000U) != 0 {
        (crc << 1) ^ 0x04C11DB7U
      } else {
        crc << 1
      }
    }
  }
  out[22] = (crc & 0xFFU).to_byte()
  out[23] = ((crc >> 8) & 0xFFU).to_byte()
  out[24] = ((crc >> 16) & 0xFFU).to_byte()
  out[25] = ((crc >> 24) & 0xFFU).to_byte()
  out
}

///|
fn ogg_theora_test_file() -> Bytes raise {
  let xiph = theora_pb_extradata()
  assert_eq(xiph[0].to_int(), 2)
  let h0_len = xiph[1].to_int()
  let h1_len = xiph[2].to_int()
  let start = 3
  let h0 = xiph[start:start + h0_len].to_owned()
  let h1 = xiph[start + h0_len:start + h0_len + h1_len].to_owned()
  let h2 = xiph[start + h0_len + h1_len:].to_owned()
  let key = theora_pb_keyframe()
  let out : Array[Byte] = []
  for part in [
    ogg_theora_test_page(2, 0L, 0x1234, 0, [h0]),
    ogg_theora_test_page(0, 0L, 0x1234, 1, [h1, h2]),
    ogg_theora_test_page(4, 0L, 0x1234, 2, [key]),
  ] {
    for b in part {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
test "ogg theora: demux, stream info and facade decode" {
  let file = ogg_theora_test_file()
  let demux = av_ogg_theora_open(file).unwrap()
  assert_eq(demux.width, 32)
  assert_eq(demux.height, 32)
  assert_eq(demux.fps_num, 30000)
  assert_eq(demux.fps_den, 1000)
  assert_eq(demux.packets.length(), 1)
  assert_eq(demux.packets[0].pts, 0L)
  assert_true(demux.packets[0].keyframe)
  assert_eq(demux.total_frames, 1L)

  let mf = MediaFile::open(file)
  assert_eq(mf.format_name(), "ogg")
  let streams = mf.streams()
  assert_eq(streams.length(), 1)
  assert_eq(streams[0].codec_id, "theora")
  assert_eq(streams[0].width, 32)
  assert_eq(streams[0].height, 32)
  let dec = VideoDecoder::open(streams[0])
  let packet = mf.next_packet().unwrap()
  assert_eq(packet.stream_index, 0)
  assert_eq(packet.pts, 0L)
  assert_true(packet.keyframe)
  assert_eq(packet.data, theora_pb_keyframe())
  let frames = dec.decode(packet)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 32)
  assert_eq(frames[0].height(), 32)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  assert_eq(frames[0].pixel_bytes().length(), 1536)
  assert_true(mf.next_packet() is None)
  assert_eq(mf.stream_timebase(0), Some((30.0, 0.0)))
}
