///|
/// In-memory tests for the Ogg audio container paths in `ogg_audio.mbt`.
/// They do not touch the filesystem: WAV inputs are produced with the
/// package's WAV writer, Ogg streams are round-tripped through the native
/// codecs, and outputs are checked with `@wav.pcm_wav_read`. Real-file
/// cross-checks against FFmpeg live in `scratch/agent-ogg/`.

///|
fn ogg_test_wav(
  samples : Bytes,
  channels : Int32,
  sample_rate : Int32,
  bits : Int32,
) -> Bytes raise {
  require(
    @wav_encoder.pcm_wav_write({
      channels,
      sample_rate,
      bits_per_sample: bits,
      samples: samples[:],
    }),
  )
}

///|
/// Interleaved s16 samples of the encoder test tone (440 Hz + 4400 Hz, right
/// channel phase-shifted by 0.31 rad) for `frames` frames.
fn ogg_test_tone16(frames : Int32) -> Array[Int] {
  let out : Array[Int] = []
  let mut done = 0
  while done < frames {
    let n = if frames - done < 1024 { frames - done } else { 1024 }
    for v in @audio_encode.vorbis_e2e_tone(n, 2, done) {
      out.push((v * 32768.0).round().to_int())
    }
    done += n
  }
  out
}

///|
fn ogg_test_pack_s16(samples : Array[Int]) -> Bytes {
  Bytes::makei(samples.length() * 2, i => {
    (samples[i / 2] >> (8 * (i % 2))).to_byte()
  })
}

///|
/// Unpack little-endian s16 bytes into signed integers.
fn ogg_test_unpack_s16(bytes : BytesView) -> Array[Int] {
  let out : Array[Int] = []
  for i in 0..<(bytes.length() / 2) {
    let v = bytes[i * 2].to_int() | (bytes[i * 2 + 1].to_int() << 8)
    out.push(v << 16 >> 16)
  }
  out
}

///|
/// Signal-to-noise ratio of one channel of `got` against `expect`, both
/// interleaved stereo s16.
fn ogg_test_channel_snr(got : Array[Int], expect : Array[Int], channel : Int) -> Double {
  let frames = expect.length() / 2
  let mut sig = 0.0
  let mut noise = 0.0
  for i in 0..<frames {
    let o = expect[i * 2 + channel]
    let d = got[i * 2 + channel] - o
    sig = sig + o.to_double() * o.to_double()
    noise = noise + d.to_double() * d.to_double()
  }
  if noise == 0.0 { 999.0 } else { sig / noise }
}

///|
test "Ogg FLAC round trip preserves 16-bit stereo PCM" {
  let frames = 5000
  let pcm = Bytes::makei(frames * 2 * 2, i => {
    let sample = i / 2
    let frame = sample / 2
    let channel = sample % 2
    let v = ((frame * (channel * 2 + 1) * 131 + channel * 977) % 40001) - 20000
    ((v >> (8 * (i % 2))) & 0xFF).to_byte()
  })
  let wav = ogg_test_wav(pcm, 2, 44100, 16)
  let ogg = wav_to_ogg_flac(wav)
  assert_true(ogg.has_prefix(b"OggS"))
  let stream = require(@format_decode.av_ogg_flac_open(ogg))
  assert_eq(stream.headers.length(), 1) // VORBIS_COMMENT metadata block
  assert_eq(stream.total_samples, 5000L)
  assert_eq(stream.bits, 16)
  assert_eq(stream.channels, 2)
  assert_eq(stream.sample_rate, 44100)
  let back = require(@wav.pcm_wav_read(ogg_flac_to_wav(ogg)))
  assert_eq(back.bits_per_sample, 16)
  assert_eq(back.channels, 2)
  assert_eq(back.sample_rate, 44100)
  // FLAC is lossless: the round-tripped PCM must be byte-identical.
  assert_true(back.samples.to_owned() == pcm)
}

///|
test "Ogg FLAC round trip keeps 8-bit mono and 24-bit stereo depth" {
  // 8-bit WAV is unsigned; FLAC stores it as signed 8-bit and the decode
  // path re-applies the 128 bias, so the exact bytes must come back.
  let mono8 = Bytes::makei(1000, i => ((i * 37 + 11) % 256).to_byte())
  let wav8 = ogg_test_wav(mono8, 1, 8000, 8)
  let ogg8 = wav_to_ogg_flac(wav8)
  let stream8 = require(@format_decode.av_ogg_flac_open(ogg8))
  assert_eq(stream8.bits, 8)
  assert_eq(stream8.channels, 1)
  assert_eq(stream8.sample_rate, 8000)
  let back8 = require(@wav.pcm_wav_read(ogg_flac_to_wav(ogg8)))
  assert_eq(back8.bits_per_sample, 8)
  assert_eq(back8.channels, 1)
  assert_eq(back8.sample_rate, 8000)
  assert_true(back8.samples.to_owned() == mono8)
  // 24-bit stereo: sign-extended little-endian samples in 3 bytes.
  let stereo24 = Bytes::makei(3000 * 2 * 3, i => {
    let sample = i / 3
    let frame = sample / 2
    let value = ((frame * 7919 + sample * 104729 + 1234567) % 16777216) - 8388608
    ((value >> (8 * (i % 3))) & 0xFF).to_byte()
  })
  let wav24 = ogg_test_wav(stereo24, 2, 48000, 24)
  let ogg24 = wav_to_ogg_flac(wav24)
  let stream24 = require(@format_decode.av_ogg_flac_open(ogg24))
  assert_eq(stream24.bits, 24)
  assert_eq(stream24.channels, 2)
  assert_eq(stream24.sample_rate, 48000)
  let back24 = require(@wav.pcm_wav_read(ogg_flac_to_wav(ogg24)))
  assert_eq(back24.bits_per_sample, 24)
  assert_eq(back24.channels, 2)
  assert_eq(back24.sample_rate, 48000)
  assert_true(back24.samples.to_owned() == stereo24)
}

///|
test "Ogg Vorbis encode: block-aligned tone round trip" {
  let frames = 6144 // six 1024-sample encoder blocks
  let input = ogg_test_tone16(frames)
  let wav = ogg_test_wav(ogg_test_pack_s16(input), 2, 44100, 16)
  let ogg = wav_to_ogg_vorbis(wav)
  assert_true(ogg.has_prefix(b"OggS"))
  let stream = require(@format_decode.av_ogg_vorbis_open(ogg))
  assert_eq(stream.channels, 2)
  assert_eq(stream.sample_rate, 44100)
  assert_eq(stream.total_samples, 6144L)
  assert_eq(stream.packets.length(), 7) // one packet per block + flush
  let decoded = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(ogg)))
  assert_eq(decoded.bits_per_sample, 16)
  assert_eq(decoded.channels, 2)
  assert_eq(decoded.sample_rate, 44100)
  let got = ogg_test_unpack_s16(decoded.samples)
  assert_eq(got.length(), frames * 2)
  // Quality gate: the existing encoder test tone reconstructs well above
  // 20 dB (power ratio > 100) on both channels.
  let snr0 = ogg_test_channel_snr(got, input, 0)
  let snr1 = ogg_test_channel_snr(got, input, 1)
  assert_true(snr0 > 100.0)
  assert_true(snr1 > 100.0)
}

///|
test "Ogg Vorbis encode: unaligned tail and 24-bit input keep the real length" {
  // 2500 frames: two full blocks plus a 452-sample partial block that the
  // encoder pads with zeros; the presentation granule must stay 2500 so the
  // decoded length is the real input length, not the padded block total.
  let frames = 2500
  let input = ogg_test_tone16(frames)
  let wav = ogg_test_wav(ogg_test_pack_s16(input), 2, 44100, 16)
  let ogg = wav_to_ogg_vorbis(wav)
  let stream = require(@format_decode.av_ogg_vorbis_open(ogg))
  assert_eq(stream.total_samples, 2500L)
  assert_eq(stream.packets.length(), 4) // 3 blocks + flush
  let decoded = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(ogg)))
  let got = ogg_test_unpack_s16(decoded.samples)
  assert_eq(got.length(), frames * 2)
  assert_true(ogg_test_channel_snr(got, input, 0) > 100.0)
  assert_true(ogg_test_channel_snr(got, input, 1) > 100.0)
  // 24-bit stereo input: 24-bit full scale (2^23) maps onto the same [-1, 1)
  // range; after decoding to s16 the tone must still match within 20 dB SNR.
  let tone = @audio_encode.vorbis_e2e_tone(frames, 2, 0)
  let pcm24 = Bytes::makei(frames * 2 * 3, i => {
    let v = tone[i / 3]
    let s = (v * 8388608.0).round().to_int().clamp(
      min=-8388608,
      max=8388607,
    )
    ((s >> (8 * (i % 3))) & 0xFF).to_byte()
  })
  let expect16 : Array[Int] = []
  for v in tone {
    expect16.push((v * 32768.0).round().to_int())
  }
  let wav24 = ogg_test_wav(pcm24, 2, 44100, 24)
  let ogg24 = wav_to_ogg_vorbis(wav24)
  let stream24 = require(@format_decode.av_ogg_vorbis_open(ogg24))
  assert_eq(stream24.total_samples, 2500L)
  let decoded24 = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(ogg24)))
  let got24 = ogg_test_unpack_s16(decoded24.samples)
  assert_eq(got24.length(), frames * 2)
  assert_true(ogg_test_channel_snr(got24, expect16, 0) > 100.0)
  assert_true(ogg_test_channel_snr(got24, expect16, 1) > 100.0)
}

///|
test "Ogg audio helpers reject invalid input" {
  let junk = b"not an ogg stream"
  try ogg_flac_to_wav(junk) catch { _ => () } noraise {
    _ => fail("ogg_flac_to_wav accepted junk")
  }
  try ogg_speex_to_wav(junk) catch { _ => () } noraise {
    _ => fail("ogg_speex_to_wav accepted junk")
  }
  try wav_to_ogg_flac(junk) catch { _ => () } noraise {
    _ => fail("wav_to_ogg_flac accepted junk")
  }
  try wav_to_ogg_vorbis(junk) catch { _ => () } noraise {
    _ => fail("wav_to_ogg_vorbis accepted junk")
  }
  // The native Vorbis encoder is stereo-only: a valid mono WAV is rejected.
  let mono = ogg_test_wav(Bytes::make(64 * 2, 0), 1, 44100, 16)
  try wav_to_ogg_vorbis(mono) catch { _ => () } noraise {
    _ => fail("wav_to_ogg_vorbis accepted a mono WAV")
  }
}


///|
test "Ogg Vorbis remux preserves packets and can replace tags" {
  let frames = 3000
  let input = ogg_test_tone16(frames)
  let wav = ogg_test_wav(ogg_test_pack_s16(input), 2, 44100, 16)
  let ogg = wav_to_ogg_vorbis(wav)
  let stream = require(@format_decode.av_ogg_vorbis_open(ogg))
  let remux = ogg_vorbis_remux(ogg, None)
  let back = require(@format_decode.av_ogg_vorbis_open(remux))
  assert_eq(back.channels, 2)
  assert_eq(back.sample_rate, 44100)
  assert_eq(back.total_samples, 3000L)
  assert_eq(back.packets.length(), stream.packets.length())
  for i, packet in stream.packets {
    assert_eq(back.packets[i].data, packet.data)
  }
  assert_eq(back.id_header, stream.id_header)
  assert_eq(back.comment_header, stream.comment_header)
  assert_eq(back.setup_header, stream.setup_header)
  let decoded = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(ogg)))
  let decoded_back = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(remux)))
  assert_eq(decoded_back.samples.to_owned(), decoded.samples.to_owned())
  let tagged = ogg_vorbis_remux(ogg, Some([("TITLE", "Clip"), ("ARTIST", "Band")]))
  let tagged_stream = require(@format_decode.av_ogg_vorbis_open(tagged))
  assert_eq(tagged_stream.tags.length(), 2)
  assert_eq(tagged_stream.tags[0].0, "TITLE")
  assert_eq(tagged_stream.tags[0].1, "Clip")
  assert_eq(tagged_stream.tags[1].0, "ARTIST")
  assert_eq(tagged_stream.tags[1].1, "Band")
  let tagged_pcm = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(tagged)))
  assert_eq(tagged_pcm.samples.to_owned(), decoded.samples.to_owned())
  let cleared = ogg_vorbis_remux(ogg, Some([]))
  assert_eq(require(@format_decode.av_ogg_vorbis_open(cleared)).tags.length(), 0)
  try ogg_vorbis_remux(b"junk", None) catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Ogg Vorbis input to be rejected")
  }
}

///|
test "flac_to_ogg_flac stream-copies frames and metadata" {
  let frames = 3000
  let input = ogg_test_tone16(frames)
  let wav = ogg_test_wav(ogg_test_pack_s16(input), 2, 44100, 16)
  let flac = wav_to_flac(wav)
  let tagged = flac_set_tags(flac, [("TITLE", "Song"), ("ARTIST", "Band")])
  let ogg = flac_to_ogg_flac(tagged)
  assert_true(ogg.has_prefix(b"OggS"))
  let stream = require(@format_decode.av_ogg_flac_open(ogg))
  assert_eq(stream.channels, 2)
  assert_eq(stream.sample_rate, 44100)
  assert_eq(stream.total_samples, 3000L)
  let mut title = ""
  let mut artist = ""
  for pair in stream.tags {
    match pair.0 {
      "TITLE" => title = pair.1
      "ARTIST" => artist = pair.1
      _ => ()
    }
  }
  assert_eq(title, "Song")
  assert_eq(artist, "Band")
  let orig = require(@wav.pcm_wav_read(wav))
  let decoded = require(@wav.pcm_wav_read(ogg_flac_to_wav(ogg)))
  assert_eq(decoded.samples.to_owned(), orig.samples.to_owned())
  // A bare FLAC without metadata blocks still gets a comment block.
  let bare = flac_set_tags(flac, [])
  let ogg2 = flac_to_ogg_flac(bare)
  assert_eq(require(@format_decode.av_ogg_flac_open(ogg2)).tags.length(), 0)
  let decoded2 = require(@wav.pcm_wav_read(ogg_flac_to_wav(ogg2)))
  assert_eq(decoded2.samples.to_owned(), orig.samples.to_owned())
  try flac_to_ogg_flac(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed FLAC input to be rejected")
  }
}
///|
test "Matroska Vorbis track extraction to Ogg Vorbis" {
  let frames = 3000
  let input = ogg_test_tone16(frames)
  let wav = ogg_test_wav(ogg_test_pack_s16(input), 2, 44100, 16)
  let ogg = wav_to_ogg_vorbis(wav)
  let mkv = vorbis_to_mkv(ogg)
  let back = mkv_vorbis_to_ogg(mkv)
  let src = require(@format_decode.av_ogg_vorbis_open(ogg))
  let out = require(@format_decode.av_ogg_vorbis_open(back))
  assert_eq(out.channels, 2)
  assert_eq(out.sample_rate, 44100)
  assert_eq(out.packets.length(), src.packets.length())
  for i, packet in src.packets {
    assert_eq(out.packets[i].data, packet.data)
  }
  assert_eq(out.id_header, src.id_header)
  assert_eq(out.comment_header, src.comment_header)
  assert_eq(out.setup_header, src.setup_header)
  // Matroska carries no Ogg granule, so the extracted granule is the sum of
  // the parser's raw packet durations; the decoded PCM matches the untrimmed
  // Matroska track below.
  let raw = require(
    @format_decode.ogg_vorbis_packet_durations(
      src.id_header,
      src.setup_header,
      src.packets.map(packet => packet.data),
    ),
  )
  let mut raw_total = 0L
  for duration in raw {
    raw_total += duration.to_int64()
  }
  assert_eq(out.total_samples, raw_total)
  assert_eq(ogg_vorbis_to_wav(back), mkv_vorbis_to_wav(mkv))
  let wrong = wav_to_mkv_flac(wav)
  try mkv_vorbis_to_ogg(wrong) catch {
    _ => ()
  } noraise {
    _ => fail("expected FLAC MKV to be rejected by MKV Vorbis extraction")
  }
  try mkv_vorbis_to_ogg(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Matroska input to be rejected")
  }
}

///|
test "Ogg Vorbis encode: quality option changes bitstream but keeps length" {
  let frames = 4096
  let input = ogg_test_tone16(frames)
  let wav = ogg_test_wav(ogg_test_pack_s16(input), 2, 44100, 16)
  let default = wav_to_ogg_vorbis(wav)
  let q8 = wav_to_ogg_vorbis(wav, quality=8)
  assert_true(default == q8)
  let low = wav_to_ogg_vorbis(wav, quality=1)
  let high = wav_to_ogg_vorbis(wav, quality=10)
  assert_true(low != high)
  let stream_low = require(@format_decode.av_ogg_vorbis_open(low))
  let stream_high = require(@format_decode.av_ogg_vorbis_open(high))
  assert_eq(stream_low.total_samples, frames.to_int64())
  assert_eq(stream_high.total_samples, frames.to_int64())
  let decoded_low = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(low)))
  let decoded_high = require(@wav.pcm_wav_read(ogg_vorbis_to_wav(high)))
  assert_eq(ogg_test_unpack_s16(decoded_low.samples).length(), frames * 2)
  assert_eq(ogg_test_unpack_s16(decoded_high.samples).length(), frames * 2)
  try wav_to_ogg_vorbis(wav, quality=0) catch { _ => () } noraise {
    _ => fail("wav_to_ogg_vorbis accepted quality 0")
  }
  try wav_to_ogg_vorbis(wav, quality=11) catch { _ => () } noraise {
    _ => fail("wav_to_ogg_vorbis accepted quality 11")
  }
}
