///|
test "restricted browser WAV path preserves the wire format" {
  let payload = b"\x80\xff\x34\x12"
  let input = @wav_encode.pcm_wav_write({
    channels: 1,
    sample_rate: 8000,
    bits_per_sample: 16,
    samples: payload[:],
  }).unwrap()
  let data = media_string(input)
  assert_true(ff_probe(data).contains("pcm_s16le"))
  let output = ff_decode_audio(data, 0)
  assert_true(output.contains(media_string(payload)))
  assert_true(ff_decode_audio(data, 48000).contains("UNSUPPORTED_OPERATION"))
}

///|
test "restricted browser probes and decodes QOI" {
  let payload = b"\x0c\x22\x38"
  let response = ff_encode_image(media_string(payload), "qoi", "rgb24", 1, 1, 85, "", 72, "", 1, "")
  guard @json.parse(response) is Object(fields) &&
    fields.get("data") is Some(String(image)) else {
    fail("missing encoded QOI")
  }
  assert_true(ff_probe(image).contains("\"codec_name\":\"qoi\""))
  assert_true(ff_decode(image).contains(media_string(payload)))
}

///|
test "restricted export preserves PCM across FLAC round trips" {
  for bits in [8, 16, 24, 32] {
    let payload = Bytes::makei(4 * (bits / 8), i => ((i * 47) & 255).to_byte())
    let wav = @media.encode_wav(2, 8000, bits, payload)
    let flac = @media.wav_to_flac(wav)
    assert_true(flac.has_prefix(b"fLaC"))
    assert_eq(@media.flac_to_wav(flac), wav)
  }
}

///|
test "restricted file tools convert subtitle text and bound zlib expansion" {
  let srt = b"1\n00:00:00,000 --> 00:00:01,000\nhello\n"
  let caption = @media.convert_subtitles(srt, "srt", "vtt")
  assert_true(caption.has_prefix(b"WEBVTT"))
  assert_true(@media.convert_subtitles(caption, "vtt", "srt").has_prefix(
    b"1\n00:00:00,000 --> 00:00:01,000\nhello",
  ))
  let compressed = @media.zlib_compress(srt)
  assert_eq(@media.zlib_decompress(compressed, 200), srt)
  assert_true(ff_zlib_decompress(media_string(compressed), 2).contains(
    "ZLIB_ERROR",
  ))
}

///|
test "restricted export round-trips PCM through Wave64, AIFF, AU and Ogg FLAC" {
  let payload = Bytes::makei(2 * 2 * 160, i => ((i * 37 + 11) & 255).to_byte())
  let wav = @media.encode_wav(2, 8000, 16, payload)
  let w64 = @media.wav_to_w64(wav)
  assert_true(w64.has_prefix(b"riff"))
  let (_, w64pcm) = @media.decode(@media.w64_to_wav(w64))
  assert_eq(w64pcm.to_owned(), payload)
  let aiff = @media.wav_to_aiff(wav)
  assert_true(aiff.has_prefix(b"FORM"))
  let (_, aiffpcm) = @media.decode(@media.aiff_to_wav(aiff))
  assert_eq(aiffpcm.to_owned(), payload)
  let au = @media.wav_to_au(wav)
  assert_true(au.has_prefix(b".snd"))
  let (_, aupcm) = @media.decode(@media.au_to_wav(au))
  assert_eq(aupcm.to_owned(), payload)
  let oga = @media.wav_to_ogg_flac(wav)
  assert_true(oga.has_prefix(b"OggS"))
  assert_eq(@media.ogg_flac_to_wav(oga), wav)
}

///|
test "restricted export round-trips APNG and GIF animations" {
  let f0 = Bytes::makei(2 * 2 * 4, i => ((i * 13 + 5) & 255).to_byte())
  let f1 = Bytes::makei(2 * 2 * 4, i => ((i * 29 + 7) & 255).to_byte())
  let apng = @media.encode_apng(2, 2, "rgba", [f0, f1], [(1, 10), (2, 10)], 0)
  let (ainfo, aframes) = @media.decode_animation(apng)
  assert_eq(aframes.length(), 2)
  assert_eq(aframes[0], f0)
  assert_eq(aframes[1], f1)
  assert_true(ainfo.stringify().contains("\"loop_count\":0"))
  let gif = @media.encode_gif(2, 2, [f0, f1], [10, 20], 3)
  assert_true(gif.has_prefix(b"GIF89a"))
  let (ginfo, gframes) = @media.decode_animation(gif)
  assert_eq(gframes.length(), 2)
  assert_eq(gframes[0].length(), 16)
  assert_true(ginfo.stringify().contains("\"loop_count\":3"))
}

///|
test "restricted export round-trips Y4M frames and IVF packets" {
  let f0 = Bytes::makei(12, i => (i * 7 + 1).to_byte())
  let f1 = Bytes::makei(12, i => (i * 11 + 3).to_byte())
  let y4m = @media.y4m_encode(4, 2, "yuv420p", [f0, f1], 10, 1)
  let (yinfo, yframes) = @media.y4m_decode(y4m)
  assert_eq(yframes.length(), 2)
  assert_eq(yframes[0], f0)
  assert_eq(yframes[1], f1)
  assert_true(yinfo.stringify().contains("\"frame_count\":2"))
  let ivf = @media.ivf_encode(
    "vp8",
    4,
    2,
    [(b"packet0", 0L), (b"packet1", 1L)],
    1,
    10,
  )
  assert_true(ivf.has_prefix(b"DKIF"))
  let (iinfo, packets) = @media.ivf_decode(ivf)
  assert_eq(packets.length(), 2)
  assert_eq(packets[0], b"packet0")
  assert_eq(packets[1], b"packet1")
  assert_true(iinfo.stringify().contains("\"codec\":\"vp8\""))
}

///|
test "restricted export round-trips stereo Vorbis" {
  let payload = Bytes::makei(2 * 2 * 2048, i => ((i * 23) & 255).to_byte())
  let wav = @media.encode_wav(2, 44100, 16, payload)
  let ogg = @media.wav_to_ogg_vorbis(wav)
  assert_true(ogg.has_prefix(b"OggS"))
  let decoded = @media.ogg_vorbis_to_wav(ogg)
  assert_eq(decoded.length(), wav.length())
  let ogg_low = @media.wav_to_ogg_vorbis(wav, quality=1)
  let ogg_high = @media.wav_to_ogg_vorbis(wav, quality=10)
  assert_true(ogg_low.has_prefix(b"OggS"))
  assert_true(ogg_high.has_prefix(b"OggS"))
  assert_true(ogg_low != ogg_high)
  assert_eq(@media.ogg_vorbis_to_wav(ogg_low).length(), wav.length())
  assert_eq(@media.ogg_vorbis_to_wav(ogg_high).length(), wav.length())
}