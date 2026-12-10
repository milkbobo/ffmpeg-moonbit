///|
/// Keyframe rules used by the container readers: the MXF essence rule (first
/// VCL NAL unit) and the TS payload rule (IDR / IRAP NAL units). The VP9 and
/// AV1 branches are covered end to end in `libavformat/codec_headers_wbtest.mbt`,
/// where the real WebM packets live.

///|
test "ts keyframe: H.264 keys on an IDR slice" {
  // AUD, SPS, PPS then an IDR slice (nal_unit_type 5).
  let idr : Bytes = b"\x00\x00\x00\x01\x09\xf0\x00\x00\x00\x01\x67\x42\x00\x1e\x00\x00\x00\x01\x68\xce\x3c\x80\x00\x00\x00\x01\x65\x88\x84\x00\x0a"
  assert_true(ts_h264_is_idr(idr))
  assert_true(ts_video_keyframe("h264", idr))
  // Same access unit with a non-IDR slice (nal_unit_type 1).
  let p : Bytes = b"\x00\x00\x00\x01\x09\xf0\x00\x00\x00\x01\x41\x9a\x00"
  assert_false(ts_h264_is_idr(p))
  assert_false(ts_video_keyframe("h264", p))
  assert_false(ts_video_keyframe("h264", b""))
}

///|
test "ts keyframe: HEVC keys on an IRAP NAL unit" {
  // IDR_W_RADL (19): (19 << 1) = 0x26.
  let idr : Bytes = b"\x00\x00\x01\x26\x01\xaf\x08"
  assert_true(ts_hevc_is_irap(idr))
  assert_true(ts_video_keyframe("hevc", idr))
  // TRAIL_R (1): (1 << 1) = 0x02.
  let trail : Bytes = b"\x00\x00\x01\x02\x01\xd0\x09"
  assert_false(ts_hevc_is_irap(trail))
  assert_false(ts_video_keyframe("hevc", trail))
}

///|
test "ts keyframe: codecs without a payload rule are not key frames" {
  assert_false(ts_video_keyframe("mpeg2video", b"\x00\x00\x01\x00\x00"))
  assert_false(ts_video_keyframe("", b"\x00\x00\x01\x00\x00"))
}

///|
test "mxf essence: H.264 and HEVC are classified by the first VCL NAL" {
  // Parameter sets first, then an IDR slice: key frame.
  let h264_idr : Bytes = b"\x00\x00\x00\x01\x67\x42\x00\x1e\x00\x00\x00\x01\x68\xce\x3c\x80\x00\x00\x00\x01\x65\x88\x84"
  assert_true(mxf_essence_keyframe(h264_idr, "h264"))
  // Parameter sets first, then a non-IDR slice: not a key frame.
  let h264_p : Bytes = b"\x00\x00\x00\x01\x67\x42\x00\x1e\x00\x00\x00\x01\x41\x9a\x00"
  assert_false(mxf_essence_keyframe(h264_p, "h264"))
  // HEVC IDR_W_RADL (19) versus TRAIL_R (1).
  assert_true(mxf_essence_keyframe(b"\x00\x00\x01\x26\x01\xaf", "hevc"))
  assert_false(mxf_essence_keyframe(b"\x00\x00\x01\x02\x01\xd0", "hevc"))
}

///|
test "mxf essence: other codecs count as key frames" {
  assert_true(mxf_essence_keyframe(b"\xff\xd8\xff\xe0", "jpeg"))
  assert_true(mxf_essence_keyframe(b"\x89PNG\r\n\x1a\n", "png"))
  assert_true(mxf_essence_keyframe(b"", "s302m"))
  // A coded stream without a VCL NAL unit is not a key frame.
  assert_false(
    mxf_essence_keyframe(b"\x00\x00\x00\x01\x67\x42\x00\x1e", "h264"),
  )
}

///|
test "mxf essence: a long non-VCL prefix does not hide the first slice" {
  let prefix : Bytes = b"\x00\x00\x01\x06\x80"
  let prefix_len = prefix.length() * 13
  let h264_idr = b"\x00\x00\x01\x65\x88\x84"
  let h264_trail = b"\x00\x00\x01\x41\x9a"
  let make_essence = fn(vcl : Bytes) -> Bytes {
    Bytes::makei(prefix_len + vcl.length(), i => {
      if i < prefix_len {
        prefix[i % prefix.length()]
      } else {
        vcl[i - prefix_len]
      }
    })
  }
  assert_true(mxf_essence_keyframe(make_essence(h264_idr), "h264"))
  assert_false(mxf_essence_keyframe(make_essence(h264_trail), "h264"))
}
