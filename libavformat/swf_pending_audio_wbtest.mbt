///|
test "SWF Nellymoser extraction is available only through the pending adapter" {
  let swf = b"FWS\x06\x1a\x00\x00\x00\x08\x00\x00\x08\x01\x00\x44\x0b\x00\x6a\x00\x01\xc2\x04\x11\x22\x00\x00"
  assert_true(
    @format_decode.av_swf_open(swf) is Err("swf: unsupported audio codec"),
  )
  let track = av_swf_open(swf).unwrap()
  assert_eq(track.codec, "nellymoser")
  assert_eq(track.packets.length(), 1)
  assert_eq(track.packets[0].data, b"\x11\x22")
}
