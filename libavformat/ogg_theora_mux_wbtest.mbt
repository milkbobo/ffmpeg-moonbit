///|
/// White-box tests for the Ogg/Theora muxer, its page layout and the demux
/// round trip (2026-12-16).

///|
/// Split `theora_pb_extradata`'s Xiph-laced headers and patch the
/// identification header's granule shift (`KFGSHIFT`) so the Theora granules
/// exercise the non-zero half of the granule position.
fn ogg_theora_mux_test_headers(
  gpshift : Int,
) -> (Bytes, Bytes, Bytes) raise {
  let xiph = theora_pb_extradata()
  assert_eq(xiph[0].to_int(), 2)
  let mut off = 1
  let lens : Array[Int] = []
  for _ in 0..<2 {
    let mut len = 0
    while xiph[off].to_int() == 0xff {
      len += 255
      off += 1
    }
    len += xiph[off].to_int()
    off += 1
    lens.push(len)
  }
  let h0_bytes = xiph[off:off + lens[0]].to_array()
  h0_bytes[40] = ((h0_bytes[40].to_int() & 0xFC) | ((gpshift >> 3) & 3))
    .to_byte()
  h0_bytes[41] = ((h0_bytes[41].to_int() & 0x1F) | ((gpshift & 7) << 5))
    .to_byte()
  let setup = xiph[off + lens[0] + lens[1]:].to_owned()
  (Bytes::from_array(h0_bytes), b"\x81theora", setup)
}

///|
/// 16-bit big-endian length layout, as `oggparsetheora.c` builds it.
fn ogg_theora_mux_test_extradata(gpshift : Int) -> Bytes raise {
  let (h0, h1, h2) = ogg_theora_mux_test_headers(gpshift)
  let out : Array[Byte] = []
  for h in [h0, h1, h2] {
    out.push(((h.length() >> 8) & 0xFF).to_byte())
    out.push((h.length() & 0xFF).to_byte())
    for b in h {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
/// Page headers: `(flags, granule, serial, seq)`.
fn ogg_theora_mux_test_pages(
  data : Bytes,
) -> Array[(Int, Int64, Int, Int)] raise {
  let pages : Array[(Int, Int64, Int, Int)] = []
  let mut pos = 0
  while pos + 27 <= data.length() {
    assert_eq(data[pos:pos + 4].to_owned(), b"OggS")
    let flags = data[pos + 5].to_int()
    let mut granule = 0L
    for i in 0..<8 {
      granule = granule |
        (data[pos + 6 + i].to_int().to_int64() << (8 * i))
    }
    let mut serial = 0
    for i in 0..<4 {
      serial = serial | (data[pos + 14 + i].to_int() << (8 * i))
    }
    let mut seq = 0
    for i in 0..<4 {
      seq = seq | (data[pos + 18 + i].to_int() << (8 * i))
    }
    let nseg = data[pos + 26].to_int()
    let mut payload = 0
    for i in 0..<nseg {
      payload += data[pos + 27 + i].to_int()
    }
    pages.push((flags, granule, serial, seq))
    pos = pos + 27 + nseg + payload
  }
  pages
}

///|
test "ogg theora mux: headers, granules and facade round trip" {
  let extra = ogg_theora_mux_test_extradata(6)
  let mux = ogg_theora_muxer_new(
    extra,
    serial=0x1234,
    tags=[("ARTIST", "moonbit"), ("TITLE", "theora mux")],
  ).unwrap()
  let key = theora_pb_keyframe()
  let p1 : Bytes = b"\x01\x02\x03"
  let p2 : Bytes = b"\x01\x02\x04"
  mux.write_packet(key, 0L, true)
  mux.write_packet(p1, 1L, false)
  mux.write_packet(p2, 2L, false)
  mux.write_packet(key, 3L, true)
  let file = mux.finish()

  let demux = av_ogg_theora_open(file).unwrap()
  assert_eq(demux.width, 32)
  assert_eq(demux.height, 32)
  assert_eq(demux.fps_num, 30000)
  assert_eq(demux.fps_den, 1000)
  assert_eq(demux.packets.length(), 4)
  assert_eq(demux.packets[0].pts, 0L)
  assert_true(demux.packets[0].keyframe)
  assert_eq(demux.packets[0].data, key)
  assert_eq(demux.packets[1].pts, 1L)
  assert_true(!demux.packets[1].keyframe)
  assert_eq(demux.packets[1].data, p1)
  assert_eq(demux.packets[2].pts, 2L)
  assert_true(!demux.packets[2].keyframe)
  assert_eq(demux.packets[2].data, p2)
  assert_eq(demux.packets[3].pts, 3L)
  assert_true(demux.packets[3].keyframe)
  assert_eq(demux.packets[3].data, key)
  assert_eq(demux.total_frames, 4L)
  let mut artist = false
  let mut title = false
  for pair in demux.tags {
    if pair.0 == "ARTIST" && pair.1 == "moonbit" {
      artist = true
    }
    if pair.0 == "TITLE" && pair.1 == "theora mux" {
      title = true
    }
  }
  assert_true(artist)
  assert_true(title)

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
  assert_eq(packet.data, key)
  let frames = dec.decode(packet)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 32)
  assert_eq(frames[0].height(), 32)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  assert_eq(frames[0].pixel_bytes().length(), 1536)
  assert_eq(mf.stream_timebase(0), Some((30.0, 0.0)))
}

///|
test "ogg theora mux: page flags, keyframe flush and granules" {
  let mux = ogg_theora_muxer_new(
    ogg_theora_mux_test_extradata(6),
    serial=0x1234,
  ).unwrap()
  let key = theora_pb_keyframe()
  mux.write_packet(key, 0L, true)
  mux.write_packet(b"\x01\x02\x03", 1L, false)
  mux.write_packet(b"\x01\x02\x04", 2L, false)
  mux.write_packet(key, 3L, true)
  let file = mux.finish()
  // BOS ident, comment+setup, the first keyframe, the two P frames, and the
  // last keyframe on an EOS page.
  let pages = ogg_theora_mux_test_pages(file)
  assert_eq(pages.length(), 5)
  assert_eq(pages[0].0, 2)
  assert_eq(pages[0].1, 0L)
  assert_eq(pages[0].2, 0x1234)
  assert_eq(pages[0].3, 0)
  assert_eq(pages[1].0, 0)
  assert_eq(pages[1].1, 0L)
  assert_eq(pages[1].2, 0x1234)
  assert_eq(pages[1].3, 1)
  assert_eq(pages[2].0, 0)
  assert_eq(pages[2].1, 64L)
  assert_eq(pages[2].2, 0x1234)
  assert_eq(pages[2].3, 2)
  assert_eq(pages[3].0, 0)
  assert_eq(pages[3].1, 66L)
  assert_eq(pages[3].2, 0x1234)
  assert_eq(pages[3].3, 3)
  assert_eq(pages[4].0, 4)
  assert_eq(pages[4].1, 256L)
  assert_eq(pages[4].2, 0x1234)
  assert_eq(pages[4].3, 4)
}

///|
test "ogg theora mux: one-second pages and long stream round trip" {
  let mux = ogg_theora_muxer_new(
    ogg_theora_mux_test_extradata(6),
    serial=0x4321,
  ).unwrap()
  let count = 40
  for i in 0..<count {
    let packet = if i == 0 {
      theora_pb_keyframe()
    } else {
      Bytes::from_array([b'\x01', i.to_byte()])
    }
    mux.write_packet(packet, i.to_int64(), i == 0)
  }
  let file = mux.finish()
  let demux = av_ogg_theora_open(file).unwrap()
  assert_eq(demux.packets.length(), count)
  for i in 0..<count {
    assert_eq(demux.packets[i].pts, i.to_int64())
    assert_eq(demux.packets[i].keyframe, i == 0)
    if i > 0 {
      assert_eq(demux.packets[i].data, Bytes::from_array([b'\x01', i.to_byte()]))
    }
  }
  assert_eq(demux.total_frames, count.to_int64())
  // keyframe page, one 31-frame page, the final EOS page: 5 pages total.
  let pages = ogg_theora_mux_test_pages(file)
  assert_eq(pages.length(), 5)
  assert_eq(pages[4].0, 4)
  assert_eq(pages[4].1, 64L | 39L)
}

///|
test "ogg theora mux: rejects corrupt extradata" {
  let bad = ogg_theora_muxer_new(b"not theora")
  assert_true(bad is Err(_))
  let laced = ogg_theora_muxer_new(theora_pb_extradata())
  assert_true(laced is Ok(_))
}
///|
test "ogg theora seek: keyframe selection and start time" {
  let mux = ogg_theora_muxer_new(
    ogg_theora_mux_test_extradata(6),
    serial=0x2233,
  ).unwrap()
  let key = theora_pb_keyframe()
  // 90 frames at 30 fps with keyframes at 0, 30 and 60 (0 s, 1 s, 2 s).
  for i in 0..<90 {
    let keyframe = i % 30 == 0
    let packet = if keyframe {
      key
    } else {
      Bytes::from_array([b'\x01', i.to_byte()])
    }
    mux.write_packet(packet, i.to_int64(), keyframe)
  }
  let file = mux.finish()
  let mf = MediaFile::open(file)
  assert_eq(mf.format_name(), "ogg")
  assert_eq(mf.start_time_seconds(), Some(0.0))
  assert_true(mf.seek(0.5))
  let p0 = mf.next_packet().unwrap()
  assert_eq(p0.pts, 0L)
  assert_true(p0.keyframe)
  assert_eq(mf.next_packet().unwrap().pts, 1L)
  // Exactly on the second keyframe (30 frames at 30 fps).
  assert_true(mf.seek(1.0))
  let p1 = mf.next_packet().unwrap()
  assert_eq(p1.pts, 30L)
  assert_true(p1.keyframe)
  assert_eq(mf.next_packet().unwrap().pts, 31L)
  // Between keyframes picks the earlier one.
  assert_true(mf.seek(1.99))
  let p2 = mf.next_packet().unwrap()
  assert_eq(p2.pts, 30L)
  assert_true(p2.keyframe)
  assert_true(mf.seek(2.0))
  let p3 = mf.next_packet().unwrap()
  assert_eq(p3.pts, 60L)
  assert_true(p3.keyframe)
  // Past the end clamps to the last keyframe; negative targets fail.
  assert_true(mf.seek(10.0))
  let p4 = mf.next_packet().unwrap()
  assert_eq(p4.pts, 60L)
  assert_true(p4.keyframe)
  assert_true(!mf.seek(-1.0))
}
