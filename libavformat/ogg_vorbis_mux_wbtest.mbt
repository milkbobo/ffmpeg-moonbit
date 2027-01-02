///|
test "Ogg Vorbis export preserves the presentation count at block boundaries" {
  for count in [1, 1024, 1025, 5203] {
    let wav = wav_muxer_new(32000, 2, 16).unwrap()
    wav.write_samples(Array::makei(count * 2, i => (i % 73 - 36) * 400)[:])
    let input = decode_audio_file(wav.finish())
    let file = input.to_ogg_vorbis()
    let track = av_ogg_vorbis_open(file).unwrap()
    assert_eq(track.total_samples, count.to_int64())
    assert_eq(track.packets[0].granule, 0L)
    assert_eq(track.packets.length(), (count - 1) / 1024 + 2)
    assert_eq(track.comment_header[track.comment_header.length() - 1], 1)
    let decoded = decode_audio_file(file)
    assert_eq(decoded.codec_id(), "vorbis")
    assert_eq(decoded.sample_rate(), 32000)
    assert_eq(decoded.samples()[0].length(), count)
    assert_eq(decoded.samples()[1].length(), count)
  }
}

///|
test "Ogg Vorbis packet timestamps follow mode block sizes and page granules" {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  let file = decode_audio_file(wav.finish()).to_ogg_vorbis()
  let track = av_ogg_vorbis_open(file).unwrap()
  // Nine packets: a priming packet on a zero-granule page, seven 1024-sample
  // packets on single-packet pages, and an EOS packet capped to the 8000
  // sample closing granule.
  assert_eq(track.packets.length(), 9)
  assert_eq(track.packets[0].granule, 0L)
  assert_eq(track.packets[0].pts, -1024L)
  assert_eq(track.packets[0].duration, 1024)
  assert_eq(track.packets[1].granule, 1024L)
  assert_eq(track.packets[1].pts, 0L)
  assert_eq(track.packets[2].pts, 1024L)
  assert_eq(track.packets[7].pts, 6144L)
  assert_eq(track.packets[8].granule, 8000L)
  assert_eq(track.packets[8].pts, 7168L)
  assert_eq(track.packets[8].duration, 832)
  assert_eq(track.packets[8].end_trim, 192)
  assert_eq(track.packets[1].end_trim, 0)
  let audio = decode_audio_file(file)
  assert_eq(audio.samples()[0].length(), 8000)
}

///|
test "Ogg Vorbis multi-packet page walks timestamps back from the granule" {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(2560 * 2, i => (i % 73 - 36) * 400)[:])
  let file = decode_audio_file(wav.finish()).to_ogg_vorbis()
  let source = av_ogg_vorbis_open(file).unwrap()
  assert_eq(source.packets.length(), 4)
  let out : Array[Byte] = []
  @format_encode.ogg_write_page(out, source.serial, 0, 2, 0L, source.id_header)
  @format_encode.ogg_write_page(
    out,
    source.serial,
    1,
    0,
    0L,
    source.comment_header,
  )
  @format_encode.ogg_write_page(
    out,
    source.serial,
    2,
    0,
    0L,
    source.setup_header,
  )
  @format_encode.ogg_write_page(
    out,
    source.serial,
    3,
    0,
    0L,
    source.packets[0].data,
  )
  @format_encode.ogg_write_page_multi(
    out,
    source.serial,
    4,
    0,
    2048L,
    [source.packets[1].data, source.packets[2].data],
  )
  @format_encode.ogg_write_page(
    out,
    source.serial,
    5,
    4,
    2560L,
    source.packets[3].data,
  )
  let rebuilt = Bytes::from_array(out)
  let track = av_ogg_vorbis_open(rebuilt).unwrap()
  assert_eq(track.packets.length(), 4)
  assert_eq(track.total_samples, 2560L)
  // The zero-granule priming page cannot anchor its packet.
  assert_eq(track.packets[0].pts, -1024L)
  assert_eq(track.packets[0].duration, 1024)
  // Two 1024-sample packets end at granule 2048, so their starts walk back.
  assert_eq(track.packets[1].granule, 2048L)
  assert_eq(track.packets[1].pts, 0L)
  assert_eq(track.packets[2].granule, 2048L)
  assert_eq(track.packets[2].pts, 1024L)
  assert_eq(track.packets[1].duration, 1024)
  assert_eq(track.packets[2].duration, 1024)
  // The EOS packet continues from 2048 and is capped at the closing granule.
  assert_eq(track.packets[3].granule, 2560L)
  assert_eq(track.packets[3].pts, 2048L)
  assert_eq(track.packets[3].duration, 512)
  assert_eq(track.packets[3].end_trim, 512)
  let audio = decode_audio_file(rebuilt)
  assert_eq(audio.samples()[0].length(), 2560)
}

///|
test "Ogg Vorbis rejects a backward granule on the final page" {
  let file = av_ogg_encode_vorbis(
    [Array::make(1, 0.0), Array::make(1, 0.0)],
    48000,
  ).unwrap()
  let track = av_ogg_vorbis_open(file).unwrap()
  let cut = track.packets[0].pos.to_int()
  let out = file[:cut].to_owned().to_array()
  @format_encode.ogg_write_page(out, track.serial, 3, 0, 1024L, track.packets[0].data)
  @format_encode.ogg_write_page(out, track.serial, 4, 4, 512L, track.packets[1].data)
  assert_true(
    av_ogg_vorbis_open(Bytes::from_array(out))
    is Err("ogg: invalid final Vorbis granule"),
  )
}
