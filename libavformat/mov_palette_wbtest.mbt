///|
/// White-box tests for QuickTime sample-description palettes and legacy
/// video depth/palette plumbing (2026-12-16).

///|
fn mov_palette_test_entry(
  format : Bytes,
  width : UInt32,
  height : UInt32,
  depth : UInt32,
  color_table_id : UInt32,
  table : Array[Byte],
) -> Array[Byte] {
  let entry_body = cat([
    be16(0),
    be16(0),
    be32(0),
    be32(0),
    be32(0),
    be16(width),
    be16(height),
    be32(0),
    be32(0),
    be32(0),
    be16(1),
    [b'\x00'],
    zbytes(31),
    be16(depth),
    be16(color_table_id),
    table,
  ])
  cat([
    be32((entry_body.length() + 16).reinterpret_as_uint()),
    format.to_array(),
    zbytes(6),
    be16(1),
    entry_body,
  ])
}

///|
/// A small MOV with one 4x1 QuickTime Animation sample entry whose depth is
/// 8 and whose inline colour table defines red and blue.
fn mov_palette_test_movie() -> Bytes {
  let table = cat([
    be32(0), // seed
    be16(0), // flags
    be16(1), // last index
    be16(0),
    be16(0xFF00),
    be16(0),
    be16(0), // red
    be16(1),
    be16(0),
    be16(0),
    be16(0xFF00), // blue
  ])
  let entry = mov_palette_test_entry(b"rle ", 4, 1, 8, 0, table)
  let moov = box(
    b"moov",
    cat([
      mvhd_box(600, 600),
      build_trak(
        tkhd_box(1, 600, 0, 0),
        mdhd_box(600, 600),
        hdlr_box(b"vide"),
        build_stbl(
          stsd_box(entry),
          stts_box([(1, 600)]),
          [],
          stsc_box([(1, 1, 1)]),
          stsz_box(13, 1),
          stco_box([100]),
          [],
        ),
        [],
      ),
    ]),
  )
  Bytes::from_array(cat([ftyp_box(b"qt  "), moov, box(b"mdat", zbytes(16))]))
}

///|
test "mov palette: ff_get_qtpalette inline, default and greyscale paths" {
  let inline = cat([
    zbytes(86),
    be32(0),
    be16(0),
    be16(1),
    be16(0),
    be16(0xFF00),
    be16(0),
    be16(0),
    be16(1),
    be16(0),
    be16(0),
    be16(0xFF00),
  ])
  let r = AvioContext::init_read_context(Bytes::from_array(inline))
  ignore(r.avio_skip(86L))
  let (bits, pal) = mov_read_qtpalette(8, 0, "qtrle", r)
  assert_eq(bits, 8)
  match pal {
    Some(p) => {
      assert_eq(p.length(), 768)
      assert_eq(p[0].to_int(), 0xFF)
      assert_eq(p[1].to_int(), 0)
      assert_eq(p[2].to_int(), 0)
      assert_eq(p[3].to_int(), 0)
      assert_eq(p[4].to_int(), 0)
      assert_eq(p[5].to_int(), 0xFF)
    }
    None => fail("expected inline palette")
  }
  // Non-zero table id selects the default Macintosh palette.
  let r2 = AvioContext::init_read_context(Bytes::make(86, b'\x00'))
  ignore(r2.avio_skip(86L))
  let (bits4, pal4) = mov_read_qtpalette(4, 1, "rle ", r2)
  assert_eq(bits4, 4)
  match pal4 {
    Some(p) => {
      assert_eq(p[0].to_int(), 0xFF)
      assert_eq(p[1].to_int(), 0xFF)
      assert_eq(p[2].to_int(), 0xFF)
      assert_eq(p[3].to_int(), 0xFC)
      assert_eq(p[4].to_int(), 0xF3)
      assert_eq(p[5].to_int(), 0x05)
    }
    None => fail("expected default palette")
  }
  // Greyscale bit with a default table computes a ramp.
  let r3 = AvioContext::init_read_context(Bytes::make(86, b'\x00'))
  ignore(r3.avio_skip(86L))
  let (bits8, pal8) = mov_read_qtpalette(8 | 0x20, 1, "smc ", r3)
  assert_eq(bits8, 8)
  match pal8 {
    Some(p) => {
      assert_eq(p[0].to_int(), 255)
      assert_eq(p[3].to_int(), 254)
    }
    None => fail("expected greyscale palette")
  }
  // Cinepak grey keeps the raw depth and no palette.
  let r4 = AvioContext::init_read_context(Bytes::make(86, b'\x00'))
  ignore(r4.avio_skip(86L))
  let (bits_c, pal_c) = mov_read_qtpalette(0x28, 1, "cinepak", r4)
  assert_eq(bits_c, 0x28)
  assert_true(pal_c is None)
  // 24-bit depth is not palettized.
  let r5 = AvioContext::init_read_context(Bytes::make(86, b'\x00'))
  ignore(r5.avio_skip(86L))
  let (bits24, pal24) = mov_read_qtpalette(24, 0xFFFF, "qtrle", r5)
  assert_eq(bits24, 24)
  assert_true(pal24 is None)
}

///|
test "mov palette: sample entry depth and palette reach StreamInfo" {
  let data = mov_palette_test_movie()
  let movie = av_mov_open(data).unwrap()
  let track = movie.tracks[0]
  assert_eq(track.bits_per_sample.reinterpret_as_int(), 8)
  match track.palette {
    Some(p) => {
      assert_eq(p[0].to_int(), 0xFF)
      assert_eq(p[5].to_int(), 0xFF)
    }
    None => fail("expected track palette")
  }
  let mf = MediaFile::open(data)
  let info = mf.streams()[0]
  assert_eq(info.codec_id, "qtrle")
  assert_eq(info.bits_per_coded_sample, 8)
  match info.palette {
    Some(p) => {
      assert_eq(p[0].to_int(), 0xFF)
      assert_eq(p[1].to_int(), 0)
      assert_eq(p[2].to_int(), 0)
      assert_eq(p[5].to_int(), 0xFF)
    }
    None => fail("expected StreamInfo palette")
  }
}

///|
test "legacy facade: palette and depth decode through VideoDecoder" {
  let mutable_palette = Array::make(768, b'\x00')
  mutable_palette[2 * 3] = 10
  mutable_palette[2 * 3 + 1] = 20
  mutable_palette[2 * 3 + 2] = 30
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "msrle",
    sample_rate: 0,
    channels: 0,
    width: 4,
    height: 2,
    extradata: None,
    bits_per_coded_sample: 8,
    palette: Some(Bytes::from_array(mutable_palette)),
  })
  let frames = dec.decode({
    stream_index: 0,
    data: Bytes::from_array([4, 1, 0, 0, 4, 2, 0, 0, 0, 1]),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  let pixels = frames[0].pixel_bytes()
  assert_eq(pixels[0].to_int(), 10)
  assert_eq(pixels[1].to_int(), 20)
  assert_eq(pixels[2].to_int(), 30)
}

///|
test "avi palette: extra bytes palette with BottomUp marker" {
  let extra = Array::make(1024, b'\x00')
  // RGBQUAD is B, G, R, A.
  extra[2 * 4] = 30
  extra[2 * 4 + 1] = 20
  extra[2 * 4 + 2] = 10
  extra[2 * 4 + 3] = 0
  let base = avi_palette_from_extradata(Bytes::from_array(extra), 8)
  match base {
    Some(p) => {
      assert_eq(p[2 * 3].to_int(), 10)
      assert_eq(p[2 * 3 + 1].to_int(), 20)
      assert_eq(p[2 * 3 + 2].to_int(), 30)
    }
    None => fail("expected AVI palette")
  }
  let with_marker = extra.copy()
  for b in b"BottomUp\x00" {
    with_marker.push(b)
  }
  let marked = avi_palette_from_extradata(Bytes::from_array(with_marker), 8)
  match marked {
    Some(p) => {
      assert_eq(p[2 * 3].to_int(), 10)
      assert_eq(p[2 * 3 + 2].to_int(), 30)
    }
    None => fail("expected AVI palette with BottomUp marker")
  }
}

///|
test "matroska vfw: H.263 and H.261 fourccs map to decoders" {
  assert_eq(matroska_vfw_codec(0x33363248U), "h263") // H263
  assert_eq(matroska_vfw_codec(0x33363258U), "h263") // X263
  assert_eq(matroska_vfw_codec(0x33363254U), "h263") // T263
  assert_eq(matroska_vfw_codec(0x3336324CU), "h263") // L263
  assert_eq(matroska_vfw_codec(0x4B315856U), "h263") // VX1K
  assert_eq(matroska_vfw_codec(0x6F47795AU), "h263") // ZyGo
  assert_eq(matroska_vfw_codec(0x3336324DU), "h263") // M263
  assert_eq(matroska_vfw_codec(0x6D76736CU), "h263") // lsvm
  assert_eq(matroska_vfw_codec(0x33363255U), "h263") // U263
  assert_eq(matroska_vfw_codec(0x34534D56U), "h263") // VSM4
  assert_eq(matroska_vfw_codec(0x31363248U), "h261") // H261
  // RIFF numeric/alias tags and QuickTime fallback tags.
  assert_eq(matroska_vfw_codec(1U), "msrle")
  assert_eq(matroska_vfw_codec(2U), "msrle")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"cvid", 0)), "cinepak")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"rle ", 0)), "qtrle")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"rpza", 0)), "rpza")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"smc ", 0)), "smc")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"TSCC", 0)), "camtasia")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"8bps", 0)), "8bps")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"S263", 0)), "flv1")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"h263", 0)), "h263")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"mjpg", 0)), "mjpeg")
}

///|
test "matroska quicktime: V_QUICKTIME sample description resolves codec and palette" {
  let table = cat([
    be32(0), // seed
    be16(0), // flags
    be16(1), // last index
    be16(0),
    be16(0xFF00),
    be16(0),
    be16(0), // red
    be16(1),
    be16(0),
    be16(0),
    be16(0xFF00), // blue
  ])
  let entry = mov_palette_test_entry(b"rle ", 4, 1, 8, 0, table)
  let track = new_mkv_track()
  track.track_type = mkv_track_type_video
  track.codec_id = Some("V_QUICKTIME")
  track.codec_priv = Some(Bytes::from_array(entry))
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("qtrle"))
  assert_eq(t.bits_per_coded_sample, 8)
  match t.palette {
    Some(p) => {
      assert_eq(p[0].to_int(), 0xFF)
      assert_eq(p[5].to_int(), 0xFF)
    }
    None => fail("expected V_QUICKTIME palette")
  }
  let params = mkv_track_codec_parameters(t)
  assert_eq(params.codec, "qtrle")

  // Noncompliant private data starts with the fourcc: normalization
  // prepends the big-endian size.
  let track2 = new_mkv_track()
  track2.track_type = mkv_track_type_video
  track2.codec_id = Some("V_QUICKTIME")
  track2.codec_priv = Some(Bytes::from_array(entry[4:].to_owned()))
  let mh2 = new_matroska_header()
  mh2.tracks.push(track2)
  matroska_fixup_codec_priv(mh2)
  let t2 = mh2.tracks[0]
  assert_eq(t2.codec_id, Some("qtrle"))
  assert_eq(t2.bits_per_coded_sample, 8)
  match t2.codec_priv {
    Some(cp) => {
      assert_eq(cp.length(), entry.length())
      assert_eq(cp[0].to_int(), 0)
      assert_eq(cp[3].to_int(), entry.length() & 0xFF)
    }
    None => fail("expected normalized codec private")
  }

  // Default Macintosh palette via a non-zero color table id.
  let entry4 = mov_palette_test_entry(b"smc ", 4, 4, 4, 1, [])
  let track3 = new_mkv_track()
  track3.track_type = mkv_track_type_video
  track3.codec_id = Some("V_QUICKTIME")
  track3.codec_priv = Some(Bytes::from_array(entry4))
  let mh3 = new_matroska_header()
  mh3.tracks.push(track3)
  matroska_fixup_codec_priv(mh3)
  let t3 = mh3.tracks[0]
  assert_eq(t3.codec_id, Some("smc"))
  assert_eq(t3.bits_per_coded_sample, 4)
  match t3.palette {
    Some(p) => {
      assert_eq(p[0].to_int(), 0xFF)
      assert_eq(p[3].to_int(), 0xFC)
      assert_eq(p[4].to_int(), 0xF3)
    }
    None => fail("expected default V_QUICKTIME palette")
  }
}

///|
test "matroska vfw: fixup carries depth and resolved codec name" {
  let cp = Array::make(40, b'\x00')
  cp[14] = b'\x08'
  cp[15] = b'\x00'
  let comp = b"mrle"
  for i in 0..<4 {
    cp[16 + i] = comp[i]
  }
  let track = new_mkv_track()
  track.track_type = mkv_track_type_video
  track.codec_id = Some("V_MS/VFW/FOURCC")
  track.codec_priv = Some(Bytes::from_array(cp))
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("msrle"))
  assert_eq(t.bits_per_coded_sample, 8)
  assert_true(t.codec_priv is None)
  let params = mkv_track_codec_parameters(t)
  assert_eq(params.codec, "msrle")
}

///|
test "matroska vfw: BITMAPINFOHEADER is stripped into decoder extradata" {
  let avcc = @libavutil.av_base64_decode(cp_avcc_b64, 1024).unwrap()
  let cp = Array::make(40, b'\x00')
  cp[0] = b'\x28'
  cp[14] = b'\x18'
  let tag = b"avc1"
  for i in 0..<4 {
    cp[16 + i] = tag[i]
  }
  for b in avcc {
    cp.push(b)
  }
  let track = new_mkv_track()
  track.track_type = mkv_track_type_video
  track.codec_id = Some("V_MS/VFW/FOURCC")
  track.codec_priv = Some(Bytes::from_array(cp))
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("h264"))
  assert_eq(t.bits_per_coded_sample, 24)
  match t.codec_priv {
    Some(extra) => assert_eq(extra, avcc)
    None => fail("expected stripped extradata")
  }
  let params = mkv_track_codec_parameters(t)
  assert_eq(params.codec, "h264")
  ignore(
    VideoDecoder::open({
      index: 0,
      media_type: MediaType::Video,
      codec_id: params.codec,
      sample_rate: 0,
      channels: 0,
      width: 64,
      height: 48,
      extradata: t.codec_priv,
      bits_per_coded_sample: t.bits_per_coded_sample,
      palette: t.palette,
    }),
  )
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"avc1", 0)), "h264")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"XVID", 0)), "mpeg4")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"mpg2", 0)), "mpeg2video")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"VP31", 0)), "vp3")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"theo", 0)), "theora")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"dvsd", 0)), "dvvideo")
  assert_eq(matroska_vfw_codec(matroska_fourcc_value(b"AV01", 0)), "av1")
  assert_eq(matroska_vfw_codec(4U), "mpeg4")
  assert_eq(matroska_vfw_codec(0x10000001U), "mpeg1video")
  assert_eq(matroska_vfw_codec(0x10000002U), "mpeg2video")

  let cp2 = Array::make(40, b'\x00')
  cp2[14] = b'\x18'
  let tag2 = b"XVID"
  for i in 0..<4 {
    cp2[16 + i] = tag2[i]
  }
  let track2 = new_mkv_track()
  track2.track_type = mkv_track_type_video
  track2.codec_id = Some("V_MS/VFW/FOURCC")
  track2.codec_priv = Some(Bytes::from_array(cp2))
  let mh2 = new_matroska_header()
  mh2.tracks.push(track2)
  matroska_fixup_codec_priv(mh2)
  let t2 = mh2.tracks[0]
  assert_eq(t2.codec_id, Some("mpeg4"))
  assert_true(t2.codec_priv is None)
}
///|
/// QuickTime AudioSampleEntry (36 bytes): size, fourcc, reserved, dref id,
/// version/revision/vendor, channels, sample size, compression id, packet size,
/// 16.16 sample rate.
fn matroska_qt_audio_entry(
  fourcc : Bytes,
  channels : UInt32,
  sample_size : UInt32,
) -> Array[Byte] {
  let body = cat([
    be16(0),
    be16(0),
    be32(0),
    be16(channels),
    be16(sample_size),
    be16(0),
    be16(0),
    be32(44100 << 16),
  ])
  cat([
    be32((body.length() + 16).reinterpret_as_uint()),
    fourcc.to_array(),
    zbytes(6),
    be16(1),
    body,
  ])
}

///|
test "matroska quicktime: A_QUICKTIME audio sample description resolves PCM" {
  let entry = matroska_qt_audio_entry(b"twos", 2, 16)
  let track = new_mkv_track()
  track.track_type = mkv_track_type_audio
  track.codec_id = Some("A_QUICKTIME")
  track.codec_priv = Some(Bytes::from_array(entry))
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("pcm_s16be"))
  assert_eq(mkv_track_codec_parameters(t).codec, "pcm_s16be")

  // Noncompliant private data starts with the fourcc: normalization
  // prepends the big-endian size.
  let track2 = new_mkv_track()
  track2.track_type = mkv_track_type_audio
  track2.codec_id = Some("A_QUICKTIME")
  track2.codec_priv = Some(Bytes::from_array(entry[4:].to_owned()))
  let mh2 = new_matroska_header()
  mh2.tracks.push(track2)
  matroska_fixup_codec_priv(mh2)
  let t2 = mh2.tracks[0]
  assert_eq(t2.codec_id, Some("pcm_s16be"))
  match t2.codec_priv {
    Some(cp) => {
      assert_eq(cp.length(), entry.length())
      assert_eq(cp[0].to_int(), 0)
      assert_eq(cp[3].to_int(), entry.length() & 0xFF)
    }
    None => fail("expected normalized audio codec private")
  }

  // Zero fourcc falls back to raw / twos from the sample size.
  let zero8 = matroska_qt_audio_entry(b"\x00\x00\x00\x00", 1, 8)
  let track3 = new_mkv_track()
  track3.track_type = mkv_track_type_audio
  track3.codec_id = Some("A_QUICKTIME")
  track3.codec_priv = Some(Bytes::from_array(zero8))
  let mh3 = new_matroska_header()
  mh3.tracks.push(track3)
  matroska_fixup_codec_priv(mh3)
  assert_eq(mh3.tracks[0].codec_id, Some("pcm_u8"))

  // 8-bit twos/sowt is signed PCM.
  let sowt8 = matroska_qt_audio_entry(b"sowt", 2, 8)
  let track4 = new_mkv_track()
  track4.track_type = mkv_track_type_audio
  track4.codec_id = Some("A_QUICKTIME")
  track4.codec_priv = Some(Bytes::from_array(sowt8))
  let mh4 = new_matroska_header()
  mh4.tracks.push(track4)
  matroska_fixup_codec_priv(mh4)
  assert_eq(mh4.tracks[0].codec_id, Some("pcm_s8"))

  let alaw = matroska_qt_audio_entry(b"alaw", 1, 8)
  let track5 = new_mkv_track()
  track5.track_type = mkv_track_type_audio
  track5.codec_id = Some("A_QUICKTIME")
  track5.codec_priv = Some(Bytes::from_array(alaw))
  let mh5 = new_matroska_header()
  mh5.tracks.push(track5)
  matroska_fixup_codec_priv(mh5)
  assert_eq(mh5.tracks[0].codec_id, Some("pcm_alaw"))
}
///|
test "matroska acm: A_MS/ACM parses WAVEFORMATEX codec, channels and extradata" {
  // WAVE_FORMAT_PCM, stereo, 44.1 kHz, 16-bit, block_align 4, cbSize 0.
  let pcm : Array[Byte] = [
    1, 0, 2, 0, 0x44, 0xAC, 0, 0, 0x10, 0xB1, 0x02, 0, 4, 0, 16, 0, 0, 0,
  ]
  let track = new_mkv_track()
  track.track_type = mkv_track_type_audio
  track.codec_id = Some("A_MS/ACM")
  track.codec_priv = Some(Bytes::from_array(pcm))
  track.audio.samplerate = 48000.0
  track.audio.channels = 1UL
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("pcm_s16le"))
  assert_eq(t.bits_per_coded_sample, 16)
  assert_eq(t.audio.channels, 2UL)
  assert_true(t.codec_priv is None)
  let params = mkv_track_codec_parameters(t)
  assert_eq(params.codec, "pcm_s16le")
  assert_eq(params.channels, 2)
  assert_eq(params.sample_rate, 48000)

  // A cbSize payload becomes the stream extradata.
  let pcm_extra : Array[Byte] = [
    1, 0, 1, 0, 0x44, 0xAC, 0, 0, 0x88, 0x58, 0x01, 0, 2, 0, 16, 0, 2, 0,
    0xAA, 0xBB,
  ]
  let track2 = new_mkv_track()
  track2.track_type = mkv_track_type_audio
  track2.codec_id = Some("A_MS/ACM")
  track2.codec_priv = Some(Bytes::from_array(pcm_extra))
  let mh2 = new_matroska_header()
  mh2.tracks.push(track2)
  matroska_fixup_codec_priv(mh2)
  let t2 = mh2.tracks[0]
  assert_eq(t2.codec_id, Some("pcm_s16le"))
  match t2.codec_priv {
    Some(cp) => {
      assert_eq(cp.length(), 2)
      assert_eq(cp[0].to_int(), 0xAA)
      assert_eq(cp[1].to_int(), 0xBB)
    }
    None => fail("expected cbSize extradata")
  }

  // Without cbSize, bytes after the 18-byte header are extradata.
  let pcm_trail : Array[Byte] = [
    1, 0, 1, 0, 0x44, 0xAC, 0, 0, 0x88, 0x58, 0x01, 0, 2, 0, 16, 0, 0, 0,
    0xCC, 0xDD,
  ]
  let track3 = new_mkv_track()
  track3.track_type = mkv_track_type_audio
  track3.codec_id = Some("A_MS/ACM")
  track3.codec_priv = Some(Bytes::from_array(pcm_trail))
  let mh3 = new_matroska_header()
  mh3.tracks.push(track3)
  matroska_fixup_codec_priv(mh3)
  let t3 = mh3.tracks[0]
  assert_eq(t3.codec_id, Some("pcm_s16le"))
  match t3.codec_priv {
    Some(cp) => {
      assert_eq(cp.length(), 2)
      assert_eq(cp[0].to_int(), 0xCC)
      assert_eq(cp[1].to_int(), 0xDD)
    }
    None => fail("expected trailing bytes extradata")
  }
}
///|
test "matroska acm: ADPCM block_align reaches the decoder" {
  // WAVE_FORMAT_ADPCM, mono, 22.05 kHz, block_align 256, 4-bit.
  let acm : Array[Byte] = [
    2, 0, 1, 0, 0x22, 0x56, 0, 0, 0x00, 0x10, 0, 0, 0x00, 0x01, 4, 0, 0, 0,
  ]
  let track = new_mkv_track()
  track.track_type = mkv_track_type_audio
  track.codec_id = Some("A_MS/ACM")
  track.codec_priv = Some(Bytes::from_array(acm))
  track.audio.samplerate = 22050.0
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("adpcm_ms"))
  assert_eq(t.block_align, 256)
  assert_eq(t.bits_per_coded_sample, 4)
  let params = mkv_track_codec_parameters(t)
  assert_eq(params.codec, "adpcm_ms")
  let info : StreamInfo = {
    index: 0,
    media_type: MediaType::Audio,
    codec_id: params.codec,
    sample_rate: params.sample_rate,
    channels: params.channels,
    width: 0,
    height: 0,
    extradata: t.codec_priv,
    bits_per_coded_sample: t.bits_per_coded_sample,
    palette: t.palette,
  }
  let mf : MediaFile = {
    format_name: "matroska",
    streams: [info],
    source: Mkv(mh),
    cursor: [0],
  }
  let dec = mf.audio_decoder(0)
  ignore(dec)
}
///|
test "matroska h264: VfW track without extradata seeds from first Annex B packet" {
  let mh = new_matroska_header()
  let annexb = Bytes::from_array([
    0, 0, 0, 1, 0x67, 0x42, 0, 0x1F, 0, 0, 0, 1, 0x68, 0xCE,
  ])
  mh.packets.push(MkvPacket::{
    stream_index: 0,
    data: annexb,
    pts: 0L,
    duration: 0UL,
    pos: 0L,
    is_keyframe: true,
    discard_padding: 0L,
  })
  match playback_mkv_h264_seed(mh, 0) {
    Some(seed) => assert_eq(seed, annexb)
    None => fail("expected Annex B seed")
  }
  let mh2 = new_matroska_header()
  mh2.packets.push(MkvPacket::{
    stream_index: 0,
    data: Bytes::from_array([1, 2, 3, 4, 5]),
    pts: 0L,
    duration: 0UL,
    pos: 0L,
    is_keyframe: true,
    discard_padding: 0L,
  })
  assert_true(playback_mkv_h264_seed(mh2, 0) is None)
}
///|
test "matroska acm: G.726 and WMA WAVEFORMATEX fields reach decoders" {
  // G.726 at 32 kbps / 8 kHz = 4 bits per sample.
  let g726 : Array[Byte] = [
    0x45, 0x00, 1, 0, 0x40, 0x1F, 0, 0, 0xA0, 0x0F, 0, 0, 1, 0, 4, 0, 0, 0,
  ]
  let track = new_mkv_track()
  track.track_type = mkv_track_type_audio
  track.codec_id = Some("A_MS/ACM")
  track.codec_priv = Some(Bytes::from_array(g726))
  track.audio.samplerate = 8000.0
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("adpcm_g726"))
  assert_eq(t.bits_per_coded_sample, 4)
  assert_eq(t.block_align, 1)
  assert_eq(t.bit_rate, 32000)
  let info : StreamInfo = {
    index: 0,
    media_type: MediaType::Audio,
    codec_id: mkv_track_codec_parameters(t).codec,
    sample_rate: 8000,
    channels: 1,
    width: 0,
    height: 0,
    extradata: t.codec_priv,
    bits_per_coded_sample: t.bits_per_coded_sample,
    palette: t.palette,
  }
  let mf : MediaFile = {
    format_name: "matroska",
    streams: [info],
    source: Mkv(mh),
    cursor: [0],
  }
  ignore(mf.audio_decoder(0))

  // WMA v2: bit_rate/block_align/extradata flags are kept for the decoder.
  let wma : Array[Byte] = [
    0x61, 0x01, 2, 0, 0x44, 0xAC, 0, 0, 0x80, 0x3E, 0, 0, 0x00, 0x08, 16, 0, 10,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  ]
  let track2 = new_mkv_track()
  track2.track_type = mkv_track_type_audio
  track2.codec_id = Some("A_MS/ACM")
  track2.codec_priv = Some(Bytes::from_array(wma))
  track2.audio.samplerate = 44100.0
  let mh2 = new_matroska_header()
  mh2.tracks.push(track2)
  matroska_fixup_codec_priv(mh2)
  let t2 = mh2.tracks[0]
  assert_eq(t2.codec_id, Some("wmav2"))
  assert_eq(t2.block_align, 2048)
  assert_eq(t2.bit_rate, 128000)
  assert_eq(t2.bits_per_coded_sample, 16)
  let params2 = mkv_track_codec_parameters(t2)
  assert_eq(params2.codec, "wmav2")
  assert_eq(params2.channels, 2)
  let info2 : StreamInfo = {
    index: 0,
    media_type: MediaType::Audio,
    codec_id: params2.codec,
    sample_rate: params2.sample_rate,
    channels: params2.channels,
    width: 0,
    height: 0,
    extradata: t2.codec_priv,
    bits_per_coded_sample: t2.bits_per_coded_sample,
    palette: t2.palette,
  }
  let mf2 : MediaFile = {
    format_name: "matroska",
    streams: [info2],
    source: Mkv(mh2),
    cursor: [0],
  }
  ignore(mf2.audio_decoder(0))
}
///|
test "matroska acm: ATRAC3 and G.723.1 WAVEFORMATEX tracks open decoders" {
  // ATRAC3: 14-byte codec data with factor 1 and block_align 96.
  let at3 = Array::make(32, b'\x00')
  at3[0] = b'\x70'
  at3[1] = b'\x02'
  at3[2] = b'\x01'
  at3[4] = b'\x44'
  at3[5] = b'\xAC'
  at3[12] = b'\x60'
  at3[16] = b'\x0E'
  at3[18 + 10] = b'\x01'
  let track = new_mkv_track()
  track.track_type = mkv_track_type_audio
  track.codec_id = Some("A_MS/ACM")
  track.codec_priv = Some(Bytes::from_array(at3))
  track.audio.samplerate = 44100.0
  let mh = new_matroska_header()
  mh.tracks.push(track)
  matroska_fixup_codec_priv(mh)
  let t = mh.tracks[0]
  assert_eq(t.codec_id, Some("atrac3"))
  assert_eq(t.block_align, 96)
  let params = mkv_track_codec_parameters(t)
  assert_eq(params.codec, "atrac3")
  let info : StreamInfo = {
    index: 0,
    media_type: MediaType::Audio,
    codec_id: params.codec,
    sample_rate: params.sample_rate,
    channels: params.channels,
    width: 0,
    height: 0,
    extradata: t.codec_priv,
    bits_per_coded_sample: t.bits_per_coded_sample,
    palette: t.palette,
  }
  let mf : MediaFile = {
    format_name: "matroska",
    streams: [info],
    source: Mkv(mh),
    cursor: [0],
  }
  ignore(mf.audio_decoder(0))

  // G.723.1: 8 kHz mono with 24-byte frames.
  let g723 = Array::make(18, b'\x00')
  g723[0] = b'\x42'
  g723[2] = b'\x01'
  g723[4] = b'\x40'
  g723[5] = b'\x1F'
  g723[12] = b'\x18'
  g723[14] = b'\x01'
  let track2 = new_mkv_track()
  track2.track_type = mkv_track_type_audio
  track2.codec_id = Some("A_MS/ACM")
  track2.codec_priv = Some(Bytes::from_array(g723))
  track2.audio.samplerate = 8000.0
  let mh2 = new_matroska_header()
  mh2.tracks.push(track2)
  matroska_fixup_codec_priv(mh2)
  let t2 = mh2.tracks[0]
  assert_eq(t2.codec_id, Some("g723_1"))
  let params2 = mkv_track_codec_parameters(t2)
  assert_eq(params2.codec, "g723_1")
  let info2 : StreamInfo = {
    index: 0,
    media_type: MediaType::Audio,
    codec_id: params2.codec,
    sample_rate: params2.sample_rate,
    channels: params2.channels,
    width: 0,
    height: 0,
    extradata: t2.codec_priv,
    bits_per_coded_sample: t2.bits_per_coded_sample,
    palette: t2.palette,
  }
  let mf2 : MediaFile = {
    format_name: "matroska",
    streams: [info2],
    source: Mkv(mh2),
    cursor: [0],
  }
  ignore(mf2.audio_decoder(0))
}
