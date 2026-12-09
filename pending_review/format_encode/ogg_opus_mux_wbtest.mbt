///|
/// White-box test: `serialize` is private, so the backward-EOS construction
/// lives next to the muxer. The demuxer under test comes from the read-side
/// pending-review package (test-only import).

///|
test "Ogg Opus trim removes surplus packets and rejects backward EOS timing" {
  let mux = ogg_opus_muxer_new(channels=1, pre_skip=120).unwrap()
  for _ in 0..<3 {
    mux.write_packet(b"\xf8").unwrap()
  }
  let file = mux.finish_trimmed(1000L).unwrap()
  let track = @format_decode.av_ogg_opus_open(file).unwrap()
  assert_eq(track.packets.length(), 2)
  assert_eq(track.packets[1].granule, 1120L)
  assert_eq(track.packets[1].duration, 160)
  assert_eq(track.end_trim, 800)
  assert_true(mux.finish_trimmed(2761L) is Err(_))
  assert_true(mux.finish_trimmed(0L) is Err(_))
  assert_true(ogg_opus_muxer_new(pre_skip=65536) is Err(_))
  let bad = mux.serialize(2, Some(959L))
  assert_true(
    @format_decode.av_ogg_opus_open(bad)
    is Err("ogg: invalid final Opus granule"),
  )
}
