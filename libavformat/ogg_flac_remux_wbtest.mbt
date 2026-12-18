///|
/// Audio-only FLAC remux into Ogg FLAC and Ogg FLAC into Matroska tests.

///|
test "remux: Ogg FLAC to Ogg FLAC keeps streaminfo, headers, frames and PCM" {
  let data = @libavutil.av_base64_decode(ogg_flac_b64, 1000000).unwrap()
  let source = av_ogg_flac_open(data).unwrap()
  let source_pcm = decode_audio_file(data)
  let direct = av_ogg_flac_remux(data).unwrap()
  for format in ["ogg", "oga"] {
    let out = av_remux_to(data, output_format=format).unwrap()
    assert_eq(out, direct, msg=format)
    let demux = av_ogg_flac_open(out).unwrap()
    assert_eq(demux.sample_rate, source.sample_rate, msg=format)
    assert_eq(demux.channels, source.channels, msg=format)
    assert_eq(demux.bits, source.bits, msg=format)
    assert_eq(demux.total_samples, source.total_samples, msg=format)
    assert_eq(demux.streaminfo, source.streaminfo, msg=format)
    assert_eq(demux.headers, source.headers, msg=format)
    assert_eq(demux.tags, source.tags, msg=format)
    assert_eq(demux.frames.length(), source.frames.length(), msg=format)
    for i, frame in source.frames {
      assert_eq(demux.frames[i].data, frame.data, msg="frame \{i}")
      assert_eq(demux.frames[i].pts, frame.pts, msg="pts \{i}")
    }
    let decoded = decode_audio_file(out)
    assert_eq(decoded.codec_id(), "flac")
    ogg_mkv_test_audio_equal(source_pcm, decoded)
  }
}

///|
test "remux: Ogg FLAC to Matroska and back keeps headers, frames and PCM" {
  let data = @libavutil.av_base64_decode(ogg_flac_b64, 1000000).unwrap()
  let source = av_ogg_flac_open(data).unwrap()
  let source_pcm = decode_audio_file(data)
  let mkv = av_remux_to(data, output_format="matroska").unwrap()
  assert_eq(mkv, av_ogg_to_matroska(data).unwrap())
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_FLAC"))
  let private = mh.tracks[0].codec_priv.unwrap()
  assert_eq(private[0:4].to_owned(), b"fLaC")
  assert_eq(private[8:42].to_owned(), source.streaminfo)
  assert_eq(mh.packets.length(), source.frames.length())
  for i, frame in source.frames {
    assert_eq(mh.packets[i].data, frame.data, msg="mkv frame \{i}")
  }
  let mkv_pcm = decode_audio_file(mkv)
  assert_eq(mkv_pcm.codec_id(), "flac")
  ogg_mkv_test_audio_equal(source_pcm, mkv_pcm)
  let direct = av_matroska_to_ogg_flac(mkv).unwrap()
  let out = av_remux_to(mkv, output_format="ogg").unwrap()
  assert_eq(out, direct)
  let demux = av_ogg_flac_open(out).unwrap()
  assert_eq(demux.streaminfo, source.streaminfo)
  assert_eq(demux.headers, source.headers)
  assert_eq(demux.total_samples, source.total_samples)
  assert_eq(demux.frames.length(), source.frames.length())
  for i, frame in source.frames {
    assert_eq(demux.frames[i].data, frame.data, msg="ogg frame \{i}")
  }
  ogg_mkv_test_audio_equal(source_pcm, decode_audio_file(out))

  let wav = wav_muxer_new(48000, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let wav_audio = decode_audio_file(wav.finish())
  let bare_mkv = wav_audio.to_mkv_flac()
  let bare_pcm = decode_audio_file(bare_mkv)
  let bare_out = av_remux_to(bare_mkv, output_format="ogg").unwrap()
  let bare = av_ogg_flac_open(bare_out).unwrap()
  assert_eq(bare.headers.length(), 0)
  assert_eq(bare.total_samples, 4096L)
  ogg_mkv_test_audio_equal(bare_pcm, decode_audio_file(bare_out))
}

///|
test "remux: Ogg FLAC output rejects non-FLAC and unsupported input" {
  let flac = @libavutil.av_base64_decode(ogg_flac_b64, 1000000).unwrap()
  let vorbis = ogg_mkv_test_vorbis_file()
  assert_eq(
    av_ogg_flac_remux(vorbis),
    Err("remux: Ogg FLAC output supports only FLAC audio"),
  )
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let aac_mkv = source.to_mkv_aac()
  assert_eq(
    av_matroska_to_ogg_flac(aac_mkv),
    Err("remux: Ogg FLAC output supports only FLAC audio, found A_AAC"),
  )
  assert_eq(
    av_remux_to(aac_mkv, output_format="ogg"),
    Err(
      "remux: Ogg output supports only Opus, Vorbis and FLAC audio, found A_AAC",
    ),
  )
  assert_eq(
    av_ogg_to_webm(flac),
    Err("remux: WebM output supports only Opus and Vorbis audio, found flac"),
  )
  assert_eq(
    av_ogg_to_mp4(flac),
    Err("remux: MP4 output supports Ogg Opus input only"),
  )
  assert_eq(
    av_ogg_to_mpegts(flac),
    Err("remux: MPEG-TS output supports Ogg Opus input only"),
  )
  assert_eq(
    av_ogg_to_flv(flac),
    Err("remux: FLV output supports Ogg Opus input only"),
  )
}

///|
test "remux: native FLAC copies metadata spanning Ogg pages" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(5000, i => (i % 73 - 36) * 400)[:])
  let audio = decode_audio_file(wav.finish())
  let native = audio.to_flac(
    bits=16,
    tags=[("TITLE", "Ogg continuation")],
    padding=65021,
    write_seektable=true,
  )
  let (source, headers) = @format_decode.av_flac_open_with_metadata(native).unwrap()
  assert_true(headers.any(header => header.length() == 65025))
  let out = av_remux_to(native, output_format="oga").unwrap()
  let ogg = av_ogg_flac_open(out).unwrap()
  assert_eq(ogg.headers, [headers[1], headers[0], headers[2]])
  assert_eq(ogg.tags, [("TITLE", "Ogg continuation")])
  assert_eq(ogg.streaminfo, source.streaminfo)
  assert_eq(ogg.total_samples, 5000L)
  for i, frame in source.frames {
    let start = frame.pos.to_int()
    assert_eq(ogg.frames[i].data, native[start:start + frame.size].to_owned())
  }
  assert_eq(audio.samples(), decode_audio_file(out).samples())
  assert_true(av_remux_to(out, output_format="OpUs") is Err(_))
  let mkv = av_remux_to(out, output_format="matroska").unwrap()
  assert_true(av_remux_to(mkv, output_format="opus") is Err(_))
}

///|
test "remux: Matroska FLAC rejects discard padding before the final packet" {
  let data = @libavutil.av_base64_decode(ogg_flac_b64, 1000000).unwrap()
  let mkv = av_ogg_to_matroska(data).unwrap()
  let source = av_matroska_open(mkv).unwrap()
  assert_true(source.packets.length() > 1)
  source.packets[0] = { ..source.packets[0], discard_padding: 1000000L, }
  assert_eq(
    matroska_to_ogg_flac(source),
    Err("remux: Ogg FLAC output cannot preserve Matroska DiscardPadding"),
  )
}
