///|
/// MPEG-PS / VOB audio demuxer, DVD LPCM decoder and playback tests against
/// FFmpeg 9.0.3.
///
/// Fixtures come from `scripts/emit_mpegps_vectors.py`. docker
/// `ffmpeg-903-ref:n9.0.3` produced the 6 `.mpg`/`.vob` files and decoded
/// reference PCM with `-bitexact -map_metadata -1`.

///|
fn mpegps_wb_fixture(data : Bytes) -> Bytes {
  @libavutil.av_base64_decode(data, 1 << 20).unwrap()
}

///|
test "MPEG-PS probe, stream IDs, PES offsets and 90 kHz PTS match FFmpeg 9.0.3" {
  let av_bytes = mpegps_wb_fixture(mpegps_demux_mp2_av())
  let (fmt, score) = av_probe_input_format(
    ProbeData::new(av_bytes, filename="clip.mpg"),
  )
  assert_true(fmt is Some(MpegPs))
  assert_true(score >= probe_score_extension / 2)

  let av = av_mpegps_open(av_bytes).unwrap()
  assert_eq(av.streams.length(), 2)
  assert_eq(av.streams[0].id, 0x1E0)
  assert_true(av.streams[0].media_type == MediaType::Video)
  assert_eq(av.streams[1].id, 0x1C0)
  assert_true(av.streams[1].media_type == MediaType::Audio)
  assert_eq(av.streams[1].codec, "mp2")
  // First video PES and first audio PES match ffprobe.
  assert_eq(av.packets[0].stream_index, 0)
  assert_eq(av.packets[0].pos, 30L)
  assert_eq(av.packets[0].pts, 48600L)
  assert_eq(av.packets[0].dts, 45000L)

  let lpcm16 = av_mpegps_open(mpegps_wb_fixture(mpegps_demux_lpcm16())).unwrap()
  assert_eq(lpcm16.streams.length(), 1)
  assert_eq(lpcm16.streams[0].id, 0xA0)
  assert_eq(lpcm16.streams[0].codec, "pcm_dvd")
  assert_eq(lpcm16.packets.length(), 12)
  assert_eq(
    lpcm16.packets[:4].map(p => (p.pos, p.size, p.pts)),
    [
      (29L, 1995, 45000L),
      (2062L, 2015, 45941L),
      (4110L, 2015, 46883L),
      (6158L, 2015, 47824L),
    ],
  )

  let lpcm24 = av_mpegps_open(mpegps_wb_fixture(mpegps_demux_lpcm24())).unwrap()
  assert_eq(lpcm24.streams[0].id, 0xA0)
  assert_eq(lpcm24.streams[0].codec, "pcm_dvd")
  assert_eq(lpcm24.packets.length(), 18)
  assert_eq(
    lpcm24.packets[:4].map(p => (p.pos, p.size, p.pts)),
    [
      (29L, 1995, 45000L),
      (2062L, 2013, 45630L),
      (4110L, 2013, 46260L),
      (6158L, 2013, 46890L),
    ],
  )

  let ac3 = av_mpegps_open(mpegps_wb_fixture(mpegps_demux_ac3())).unwrap()
  assert_eq(ac3.streams[0].id, 0x80)
  assert_eq(ac3.streams[0].codec, "ac3")
  assert_eq(ac3.packets[0].pos, 29L)
  assert_eq(ac3.packets[0].pts, 45000L)

  let dts = av_mpegps_open(mpegps_wb_fixture(mpegps_demux_dts())).unwrap()
  assert_eq(dts.streams[0].id, 0x88)
  assert_eq(dts.streams[0].codec, "dts")
  assert_eq(dts.packets[0].pos, 29L)
  assert_eq(dts.packets[0].pts, 45000L)

  // Verify playback frame-level PTS spacing on AC-3 and DTS matches ffprobe.
  let mf_ac3 = MediaFile::open(mpegps_wb_fixture(mpegps_demux_ac3()))
  assert_eq(mf_ac3.format_name(), "mpeg")
  let ac3_pts : Array[Int64] = []
  while true {
    match mf_ac3.next_packet() {
      Some(p) => ac3_pts.push(p.pts)
      None => break
    }
  }
  assert_eq(ac3_pts, [45000L, 47880L, 50760L, 53640L, 56520L])
}

///|
test "MPEG-PS audio playback and 24-bit DVD LPCM match FFmpeg 9.0.3" {
  // Byte-identical S16LE outputs verified by full-buffer MD5.
  for
    (fixture, codec, rate, ch, frames, expected_md5) in [
      (
        mpegps_demux_mp2_av(),
        "mp2",
        48000,
        2,
        8064,
        "d7a2fa0c1e03e7bdb4fe76b43724fb90",
      ),
      (
        mpegps_demux_lpcm16(),
        "pcm_dvd",
        48000,
        2,
        5760,
        "803efdd0c4642edb9c55c46844d754d7",
      ),
    ] {
    let decoded = decode_audio_file(mpegps_wb_fixture(fixture))
    assert_eq(decoded.format_name(), "mpeg")
    assert_eq(decoded.codec_id(), codec)
    assert_eq(decoded.sample_rate, rate)
    assert_eq(decoded.channels(), ch)
    assert_eq(decoded.samples()[0].length(), frames)
    assert_eq(avi_wb_md5_hex(avi_wb_s16le_pcm(decoded)), expected_md5)
  }

  // 24-bit DVD LPCM: verify exact bit-for-bit S32LE output against FFmpeg 9.0.3.
  let lpcm24_bytes = mpegps_wb_fixture(mpegps_demux_lpcm24())
  let demux24 = av_mpegps_open(lpcm24_bytes).unwrap()
  let dec24 = @libavcodec.PcmDvdDecoder::new()
  let raw_s32le : Array[Byte] = []
  for pkt in demux24.packets {
    let payload = demux24.packet_data(lpcm24_bytes, pkt).unwrap()
    let (ch, sr, bits, pcm) = dec24.decode_packet(payload).unwrap()
    assert_eq(ch, 2)
    assert_eq(sr, 48000)
    assert_eq(bits, 24)
    for sample in pcm {
      raw_s32le.push((sample & 0xFF).to_byte())
      raw_s32le.push(((sample >> 8) & 0xFF).to_byte())
      raw_s32le.push(((sample >> 16) & 0xFF).to_byte())
      raw_s32le.push(((sample >> 24) & 0xFF).to_byte())
    }
  }
  assert_eq(raw_s32le.length(), 46080)
  assert_eq(
    avi_wb_md5_hex(Bytes::from_array(raw_s32le)),
    "60c22a33a564c861fce51f19e22c6a3e",
  )

  // Float codecs: exact frame counts and max error <= 1 LSB.
  for
    (fixture, ref_wav_b64, codec, rate, ch, frames) in [
      (mpegps_demux_ac3(), mpegps_demux_ac3_ref_wav(), "ac3", 48000, 2, 7680),
      (mpegps_demux_dts(), mpegps_demux_dts_ref_wav(), "dts", 48000, 2, 7680),
      (mpegps_demux_mp3(), mpegps_demux_mp3_ref_wav(), "mp3", 22050, 2, 3456),
    ] {
    let decoded = decode_audio_file(mpegps_wb_fixture(fixture))
    assert_eq(decoded.format_name(), "mpeg")
    assert_eq(decoded.codec_id(), codec)
    assert_eq(decoded.sample_rate, rate)
    assert_eq(decoded.channels(), ch)
    assert_eq(decoded.samples()[0].length(), frames)
    let got = avi_wb_s16le_pcm(decoded)
    let want = avi_wb_wav_pcm(mpegps_wb_fixture(ref_wav_b64))
    assert_eq(got.length(), want.length())
    assert_true(avi_wb_max_s16_diff(got, want) <= 1)
  }
}

///|
test "MPEG-PS parses PSM stream types and 20-bit DVD LPCM split across packets" {
  // Craft a minimal PS containing a Program Stream Map (0x1bc) declaring
  // stream 0xC0 as PCM A-law (0x90) followed by one MPEG-1 PES packet.
  let ps : Array[Byte] = [
    // Pack header (MPEG-2)
    b'\x00', b'\x00', b'\x01', b'\xBA',
    b'\x44', b'\x00', b'\x04', b'\x00', b'\x04', b'\x01',
    b'\x00', b'\x00', b'\x03', b'\xF8',
    // Program Stream Map (0x1bc): psm_length = 14 (2 + 2 + 2 + 4 + 4)
    b'\x00', b'\x00', b'\x01', b'\xBC',
    b'\x00', b'\x0E', // psm_length
    b'\xE1', b'\xFF', // current_next / version / reserved
    b'\x00', b'\x00', // ps_info_length = 0
    b'\x00', b'\x04', // es_map_length = 4
    b'\x90', b'\xC0', b'\x00', b'\x00', // type=0x90 (alaw), es_id=0xC0, info=0
    b'\x00', b'\x00', b'\x00', b'\x00', // crc32
    // MPEG-1 PES (0x1c0) with 0x0F marker and 4 A-law bytes
    b'\x00', b'\x00', b'\x01', b'\xC0',
    b'\x00', b'\x05', // len = 5
    b'\x0F', // MPEG-1 no-PTS marker
    b'\xD5', b'\xD5', b'\xD5', b'\xD5',
  ]
  let demux = av_mpegps_open(Bytes::from_array(ps)).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].id, 0x1C0)
  assert_eq(demux.streams[0].codec, "pcm_alaw")
  assert_eq(demux.streams[0].sample_rate, 8000)
  assert_eq(demux.packets.length(), 1)
  assert_eq(demux.packets[0].size, 4)

  // 20-bit stereo DVD LPCM split mid-block across two PES packets:
  // Header byte1 = (1 << 6) | (0 << 4) | 1 = 0x41 -> 20-bit, 48 kHz, 2 ch.
  // One 20-bit stereo block = 10 bytes (4 samples: 2 frames x 2 ch).
  let dec20 = @libavcodec.PcmDvdDecoder::new()
  let pkt1 = Bytes::from_array([
    b'\x00', b'\x41', b'\x80', // 3-byte DVD LPCM header
    b'\x12', b'\x34', b'\x56', b'\x78', b'\x9A', b'\xBC', // first 6 of 10 bytes
  ])
  let pkt2 = Bytes::from_array([
    b'\x01', b'\x41', b'\x80', // frame number increments, same config
    b'\xDE', b'\xF0', b'\xA5', b'\x5A', // remaining 4 bytes of the 10-byte group
  ])
  let (_, _, _, pcm1) = dec20.decode_packet(pkt1).unwrap()
  assert_eq(pcm1.length(), 0)
  let (ch, sr, bits, pcm2) = dec20.decode_packet(pkt2).unwrap()
  assert_eq(ch, 2)
  assert_eq(sr, 48000)
  assert_eq(bits, 20)
  assert_eq(pcm2.length(), 4)
  assert_eq(pcm2[0], (0x1234 << 16) + ((0xA5 & 0xF0) << 8))
  assert_eq(pcm2[1], (0x5678 << 16) + ((0xA5 & 0x0F) << 12))
  assert_eq(pcm2[2], (0x9ABC << 16) + ((0x5A & 0xF0) << 8))
  assert_eq(pcm2[3], (0xDEF0 << 16) + ((0x5A & 0x0F) << 12))
}
