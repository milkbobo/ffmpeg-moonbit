// FFV1 encode-route tests: Y4M planar pictures into a Matroska V_FFV1 track.

///|
test "ffv1 y4m to mkv: v3 roundtrip through the package decoder" {
  let w = 24
  let h = 16
  let nf = 3
  // Build a Y4M stream: yuv420p gradient with a moving phase.
  let frames : Array[Bytes] = []
  for f = 0; f < nf; f = f + 1 {
    let y : Array[Byte] = []
    let cw = w / 2
    let ch = h / 2
    for j = 0; j < h; j = j + 1 {
      for i = 0; i < w; i = i + 1 {
        y.push(((i * 5 + j * 3 + f * 7) % 256).to_byte())
      }
    }
    let u : Array[Byte] = []
    let v : Array[Byte] = []
    for j = 0; j < ch; j = j + 1 {
      for i = 0; i < cw; i = i + 1 {
        u.push(((128 + i + f) % 256).to_byte())
        v.push(((90 + j + f) % 256).to_byte())
      }
    }
    let picture : Array[Byte] = y
    for b in u {
      picture.push(b)
    }
    for b in v {
      picture.push(b)
    }
    frames.push(Bytes::from_array(picture))
  }
  let header = "YUV4MPEG2 W" + w.to_string() + " H" + h.to_string() +
    " F25:1 Ip A1:1 C420jpeg\n"
  let all : Array[Byte] = []
  for i = 0; i < header.length(); i = i + 1 {
    all.push(header[i].to_int().to_byte())
  }
  for f = 0; f < nf; f = f + 1 {
    all.push(b'F')
    all.push(b'R')
    all.push(b'A')
    all.push(b'M')
    all.push(b'E')
    all.push(b'\n')
    for b in frames[f] {
      all.push(b)
    }
  }
  let mkv = ffv1_y4m_to_mkv(
    Bytes::from_array(all),
    options={ version: 3, ac: 0, gop_size: 2 },
  )
  let track = mkv_video_track_info(mkv, codec_id="V_FFV1")
  assert_false(track.codec_private.is_empty())
  assert_eq(track.default_duration_ns, 40000000L)
  let (info, decoded) = ffv1_mkv_decode_frames(mkv)
  assert_eq(info, {
    "format": "matroska,webm",
    "codec": "ffv1",
    "width": w,
    "height": h,
    "pixel_format": "yuv420p",
    "bit_depth": 8,
    "frame_count": nf,
  })
  assert_eq(decoded, frames)
}

///|
test "ffv1 y4m to mkv: v1 stream has no codec private" {
  let w = 16
  let h = 8
  let header = "YUV4MPEG2 W" + w.to_string() + " H" + h.to_string() +
    " F25:1 Ip A1:1 C420jpeg\n"
  let picture : Array[Byte] = []
  for j = 0; j < h; j = j + 1 {
    for i = 0; i < w; i = i + 1 {
      picture.push(((i * 11 + j) % 256).to_byte())
    }
  }
  for i = 0; i < w / 2 * (h / 2); i = i + 1 {
    picture.push(b'\x80')
    picture.push(b'\x80')
  }
  let all : Array[Byte] = []
  for i = 0; i < header.length(); i = i + 1 {
    all.push(header[i].to_int().to_byte())
  }
  let frame_tag : Array[Byte] = [b'F', b'R', b'A', b'M', b'E', b'\n']
  for i = 0; i < frame_tag.length(); i = i + 1 {
    all.push(frame_tag[i])
  }
  for i = 0; i < picture.length(); i = i + 1 {
    all.push(picture[i])
  }
  let mkv = ffv1_y4m_to_mkv(
    Bytes::from_array(all),
    options={ version: 1, ac: 0, gop_size: 0 },
  )
  let track = mkv_video_track_info(mkv, codec_id="V_FFV1")
  assert_true(track.codec_private.is_empty())
  let (_, frames) = ffv1_mkv_decode_frames(mkv)
  assert_eq(frames, [Bytes::from_array(picture)])
}

///|
test "ffv1 y4m to mkv: 10-bit chroma starts at byte offsets" {
  let picture : Array[Byte] = []
  for i in 0..<768 {
    let sample = (i * 11) % 1024
    picture.push((sample & 0xff).to_byte())
    picture.push((sample >> 8).to_byte())
  }
  let frame = Bytes::from_array(picture)
  let y4m = y4m_encode(24, 16, "yuv422p10le", [frame], 30000, 1001)
  let (_, decoded) = ffv1_mkv_decode_frames(ffv1_y4m_to_mkv(y4m))
  assert_eq(decoded, [frame])
}

///|
test "ffv1 raw to mkv preserves float sample bits and Bayer mosaics" {
  let w = 16
  let h = 8
  for (pix_fmt, pixel_bytes) in [
    ("grayf16le", 2), ("yaf16le", 4), ("gbrpf16le", 6),
    ("gbrapf16le", 8), ("gbrpf32le", 12), ("gbrapf32le", 16),
    ("bayer_rggb16le", 2),
  ] {
    let frame_size = w * h * pixel_bytes
    let raw = Bytes::makei(frame_size * 2, i => (i * 11 + i / 256).to_byte())
    let mkv = ffv1_raw_to_mkv(raw, pix_fmt, w, h, 25, 1)
    let (info, frames) = ffv1_mkv_decode_frames(mkv)
    assert_true(info is { "pixel_format": String(actual), .. } && actual == pix_fmt)
    assert_eq(frames, [raw[:frame_size].to_owned(), raw[frame_size:].to_owned()])
  }
}

///|
test "ffv1 raw to mkv rejects partial pictures and invalid Bayer dimensions" {
  let partial = Bytes::make(255, 0)
  assert_true((try Ok(ffv1_raw_to_mkv(partial, "grayf16le", 16, 8, 25, 1)) catch { e => Err(e) }) is Err(_))
  let odd = Bytes::make(240, 0)
  assert_true((try Ok(ffv1_raw_to_mkv(odd, "bayer_rggb16le", 15, 8, 25, 1)) catch { e => Err(e) }) is Err(_))
}
