///|
/// AVI audio demuxer and playback tests against FFmpeg 9.0.3.
///
/// Fixtures come from `scripts/emit_avi_vectors.py`. docker
/// `ffmpeg-903-ref:n9.0.3` produced the 6 `.avi` files and decoded reference
/// PCM with `-bitexact -map_metadata -1` (except `avi_pcm_av.avi`, which
/// carries `-metadata title=AviTitle -metadata artist=AviArtist`).

///|
fn avi_wb_fixture(data : Bytes) -> Bytes {
  @libavutil.av_base64_decode(data, 1 << 20).unwrap()
}

///|
fn avi_wb_s16le_pcm(audio : DecodedAudio) -> Bytes raise {
  let wav = audio.to_wav_s16()
  let demux = av_wav_open(wav).unwrap()
  let start = demux.data_offset.to_int()
  let end = start + demux.data_size.to_int()
  wav[start:end].to_owned()
}

///|
fn avi_wb_md5_hex(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let chars : Array[Char] = []
  for b in digest {
    let v = b.to_int()
    chars.push(hex[(v >> 4) & 0xF].to_int().unsafe_to_char())
    chars.push(hex[v & 0xF].to_int().unsafe_to_char())
  }
  String::from_array(chars[:])
}

///|
fn avi_wb_max_s16_diff(a : Bytes, b : Bytes) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let count = n / 2
  let mut worst = 0
  for i in 0..<count {
    let off = i * 2
    let mut s1 = a[off].to_int() | (a[off + 1].to_int() << 8)
    let mut s2 = b[off].to_int() | (b[off + 1].to_int() << 8)
    if s1 >= 32768 {
      s1 = s1 - 65536
    }
    if s2 >= 32768 {
      s2 = s2 - 65536
    }
    let d = if s1 >= s2 { s1 - s2 } else { s2 - s1 }
    if d > worst {
      worst = d
    }
  }
  worst
}

///|
fn avi_wb_wav_pcm(wav : Bytes) -> Bytes {
  let demux = av_wav_open(wav).unwrap()
  let start = demux.data_offset.to_int()
  let end = start + demux.data_size.to_int()
  wav[start:end].to_owned()
}

///|
test "AVI probe, headers, tags and packets match FFmpeg 9.0.3 ffprobe" {
  let av_bytes = avi_wb_fixture(avi_demux_pcm_av())
  let (fmt, score) = av_probe_input_format(ProbeData::new(av_bytes))
  assert_true(fmt is Some(Avi))
  assert_eq(score, probe_score_max)

  let av = av_avi_open(av_bytes).unwrap()
  assert_eq(av.tracks.length(), 2)
  assert_true(av.tracks[0].stream_type == AviStreamType::Video)
  assert_eq(av.tracks[0].codec, "mjpeg")
  assert_eq(av.tracks[0].width, 16)
  assert_eq(av.tracks[0].height, 16)
  assert_true(av.tracks[1].stream_type == AviStreamType::Audio)
  assert_eq(av.tracks[1].codec, "pcm_s16le")
  assert_eq(av.tracks[1].scale, 1U)
  assert_eq(av.tracks[1].rate, 22050U)
  assert_true(av.tags.contains(("title", "AviTitle")))
  assert_true(av.tags.contains(("artist", "AviArtist")))
  // Matches `ffprobe -show_packets` on avi_pcm_av.avi.
  assert_eq(av.packets.length(), 4)
  assert_eq(
    av.packets.map(p => (p.stream_index, p.pos, p.size, p.dts, p.duration)),
    [
      (0, 10004L, 207, 0L, 1),
      (1, 10220L, 4096, 0L, 1024),
      (1, 14324L, 4096, 1024L, 1024),
      (1, 18428L, 628, 2048L, 157),
    ],
  )

  let ima = av_avi_open(avi_wb_fixture(avi_demux_ima())).unwrap()
  assert_eq(ima.tracks.length(), 1)
  assert_eq(ima.tracks[0].codec, "adpcm_ima_wav")
  assert_eq(ima.packets.map(p => (p.pos, p.size, p.dts)), [
    (5632L, 1024, 0L),
    (6664L, 1024, 1L),
  ])

  let mp2 = av_avi_open(avi_wb_fixture(avi_demux_mp2())).unwrap()
  assert_eq(mp2.tracks[0].codec, "mp2")
  assert_eq(mp2.packets.length(), 5)
  assert_eq(mp2.packets[0].pos, 5652L)
  assert_eq(mp2.packets[0].size, 384)
  assert_eq(mp2.packets[4].dts, 4L)

  let ac3 = av_avi_open(avi_wb_fixture(avi_demux_ac3())).unwrap()
  assert_eq(ac3.tracks[0].codec, "ac3")
  assert_eq(ac3.packets.length(), 4)
  assert_eq(ac3.packets[0].pos, 5630L)
  assert_eq(ac3.packets[0].size, 768)

  let wma = av_avi_open(avi_wb_fixture(avi_demux_wma2())).unwrap()
  assert_eq(wma.tracks[0].codec, "wmav2")
  assert_eq(wma.packets.length(), 3)
  assert_eq(wma.packets.map(p => (p.pos, p.size, p.dts)), [
    (5640L, 371, 0L),
    (6020L, 371, 1L),
    (6400L, 371, 2L),
  ])

  let mp3 = av_avi_open(avi_wb_fixture(avi_demux_mp3())).unwrap()
  assert_eq(mp3.tracks[0].codec, "mp3")
  assert_eq(mp3.packets.length(), 6)
  assert_eq(mp3.packets[0].pos, 5642L)
  assert_eq(mp3.packets[0].size, 418)
}

///|
test "AVI audio playback matches FFmpeg 9.0.3 PCM across 6 codecs" {
  // Byte-identical S16LE outputs checked by full-buffer MD5.
  for
    (fixture, codec, rate, ch, frames, expected_md5) in [
      (
        avi_demux_pcm_av(),
        "pcm_s16le",
        22050,
        2,
        2205,
        "476250e8dfe902ad52082879f7083de5",
      ),
      (
        avi_demux_ima(),
        "adpcm_ima_wav",
        22050,
        1,
        4082,
        "58c1f4fb6b23e1540caeb44de1355583",
      ),
      (
        avi_demux_mp2(),
        "mp2",
        48000,
        2,
        5760,
        "eef2f5cee2a0acd075d905872f455cfb",
      ),
      (
        avi_demux_wma2(),
        "wmav2",
        22050,
        1,
        2048,
        "9bfe5832663a4b5837be28b013cd0e2d",
      ),
    ] {
    let decoded = decode_audio_file(avi_wb_fixture(fixture))
    assert_eq(decoded.codec_id(), codec)
    assert_eq(decoded.sample_rate, rate)
    assert_eq(decoded.channels(), ch)
    assert_eq(decoded.samples()[0].length(), frames)
    assert_eq(avi_wb_md5_hex(avi_wb_s16le_pcm(decoded)), expected_md5)
  }

  // Float-decoder codecs: exact length and max error <= 1 LSB.
  for
    (fixture, ref_wav_b64, codec, rate, ch, frames) in [
      (avi_demux_ac3(), avi_demux_ac3_ref_wav(), "ac3", 48000, 2, 6144),
      (avi_demux_mp3(), avi_demux_mp3_ref_wav(), "mp3", 22050, 2, 3456),
    ] {
    let decoded = decode_audio_file(avi_wb_fixture(fixture))
    assert_eq(decoded.codec_id(), codec)
    assert_eq(decoded.sample_rate, rate)
    assert_eq(decoded.channels(), ch)
    assert_eq(decoded.samples()[0].length(), frames)
    let got = avi_wb_s16le_pcm(decoded)
    let want = avi_wb_wav_pcm(avi_wb_fixture(ref_wav_b64))
    assert_eq(got.length(), want.length())
    assert_true(avi_wb_max_s16_diff(got, want) <= 1)
  }
}

///|
fn avi_wb_push_u16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn avi_wb_push_u32(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn avi_wb_push_u64(out : Array[Byte], v : Int64) -> Unit {
  for i in 0..<8 {
    out.push(((v >> (8 * i)) & 0xFFL).to_int().to_byte())
  }
}

///|
fn avi_wb_push_tag(out : Array[Byte], s : String) -> Unit {
  for i in 0..<4 {
    out.push(s[i].to_int().to_byte())
  }
}

///|
fn avi_wb_chunk(id : String, body : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  avi_wb_push_tag(out, id)
  avi_wb_push_u32(out, body.length())
  for b in body {
    out.push(b)
  }
  if (body.length() & 1) != 0 {
    out.push(b'\x00')
  }
  out
}

///|
fn avi_wb_list(kind : String, body : Array[Byte]) -> Array[Byte] {
  let inner : Array[Byte] = []
  avi_wb_push_tag(inner, kind)
  for b in body {
    inner.push(b)
  }
  avi_wb_chunk("LIST", inner)
}

///|
test "AVI handles non-interleaved flag, OpenDML indx, and multi-frame chunks" {
  // Build a minimal non-interleaved PCM AVI with an OpenDML standard `indx`
  // inside `strl` and verify both `non_interleaved` reading and OpenDML index.
  let avih : Array[Byte] = []
  avi_wb_push_u32(avih, 0) // frame_period
  avi_wb_push_u32(avih, 16000) // max_bytes_per_sec
  avi_wb_push_u32(avih, 0)
  avi_wb_push_u32(avih, 0x20) // AVIF_MUSTUSEINDEX -> non_interleaved
  for _ in 0..<10 {
    avi_wb_push_u32(avih, 0)
  }
  let strh : Array[Byte] = []
  avi_wb_push_tag(strh, "auds")
  avi_wb_push_u32(strh, 0) // handler
  avi_wb_push_u32(strh, 0) // flags
  avi_wb_push_u32(strh, 0) // priority/lang
  avi_wb_push_u32(strh, 0) // initial_frames
  avi_wb_push_u32(strh, 1) // scale
  avi_wb_push_u32(strh, 8000) // rate
  avi_wb_push_u32(strh, 0) // start
  avi_wb_push_u32(strh, 8) // nb_frames
  avi_wb_push_u32(strh, 16) // bufsize
  avi_wb_push_u32(strh, 0) // quality
  avi_wb_push_u32(strh, 2) // sample_size = 2 bytes/sample (mono s16le)
  avi_wb_push_u32(strh, 0)
  avi_wb_push_u32(strh, 0)

  let strf : Array[Byte] = []
  avi_wb_push_u16(strf, 1) // PCM
  avi_wb_push_u16(strf, 1) // mono
  avi_wb_push_u32(strf, 8000) // sample_rate
  avi_wb_push_u32(strf, 16000) // byte_rate
  avi_wb_push_u16(strf, 2) // block_align
  avi_wb_push_u16(strf, 16) // bits_per_sample

  // Standard ODML index (index_type=1) with 2 entries of 8 bytes each.
  // First compute the exact payload offsets once hdrl + movi header are laid out.
  let indx_placeholder : Array[Byte] = Array::make(24 + 16, b'\x00')
  let strl_pre = avi_wb_list(
    "strl",
    avi_wb_chunk("strh", strh) +
    avi_wb_chunk("strf", strf) +
    avi_wb_chunk("indx", indx_placeholder),
  )
  let hdrl_pre = avi_wb_list("hdrl", avi_wb_chunk("avih", avih) + strl_pre)
  // RIFF(12) + hdrl + "LIST"(4) + size(4) + "movi"(4)
  let first_chunk_pos = (12 + hdrl_pre.length() + 12).to_int64()
  let first_payload = first_chunk_pos + 8L
  let second_payload = first_chunk_pos + 16L + 8L

  let indx : Array[Byte] = []
  avi_wb_push_u16(indx, 2) // longs_per_entry
  indx.push(b'\x00') // index_sub_type
  indx.push(b'\x01') // index_type = AVI_INDEX_OF_CHUNKS
  avi_wb_push_u32(indx, 2) // entries_in_use
  avi_wb_push_tag(indx, "00wb")
  avi_wb_push_u64(indx, first_payload) // base
  avi_wb_push_u32(indx, 0) // reserved
  // Entry 0: offset 0, size 8
  avi_wb_push_u32(indx, 0)
  avi_wb_push_u32(indx, 8)
  // Entry 1: offset (second_payload - first_payload), size 8
  avi_wb_push_u32(indx, (second_payload - first_payload).to_int())
  avi_wb_push_u32(indx, 8)

  let strl = avi_wb_list(
    "strl",
    avi_wb_chunk("strh", strh) +
    avi_wb_chunk("strf", strf) +
    avi_wb_chunk("indx", indx),
  )
  let hdrl = avi_wb_list("hdrl", avi_wb_chunk("avih", avih) + strl)
  let pcm1 : Array[Byte] = [
    b'\x01', b'\x00', b'\x02', b'\x00', b'\x03', b'\x00', b'\x04', b'\x00',
  ]
  let pcm2 : Array[Byte] = [
    b'\x05', b'\x00', b'\x06', b'\x00', b'\x07', b'\x00', b'\x08', b'\x00',
  ]
  let movi = avi_wb_list(
    "movi",
    avi_wb_chunk("00wb", pcm1) + avi_wb_chunk("00wb", pcm2),
  )
  let file : Array[Byte] = []
  avi_wb_push_tag(file, "RIFF")
  avi_wb_push_u32(file, 4 + hdrl.length() + movi.length())
  avi_wb_push_tag(file, "AVI ")
  for b in hdrl {
    file.push(b)
  }
  for b in movi {
    file.push(b)
  }
  let bytes = Bytes::from_array(file)
  let demux = av_avi_open(bytes).unwrap()
  assert_true(demux.non_interleaved)
  assert_eq(demux.packets.length(), 2)
  assert_eq(demux.packets[0].pos, first_payload)
  assert_eq(demux.packets[0].dts, 0L)
  assert_eq(demux.packets[1].pos, second_payload)
  assert_eq(demux.packets[1].dts, 4L)
  let decoded = decode_audio_file(bytes)
  assert_eq(decoded.samples()[0].length(), 8)
  assert_eq(avi_wb_s16le_pcm(decoded), Bytes::from_array(pcm1 + pcm2))
}
