///|
test "frames: PCM format of the fmt chunk" {
  // WAVE_FORMAT_PCM, 16 bits, block align 4: stereo
  let wav : Array[Byte] = []
  for c in "RIFF" {
    wav.push(c.to_int().to_byte())
  }
  for _ in 0..<4 {
    wav.push(0)
  }
  for c in "WAVEfmt " {
    wav.push(c.to_int().to_byte())
  }
  let u32 = fn(value : Int32) -> Array[Byte] {
    [
      (value & 0xFF).to_byte(),
      ((value >> 8) & 0xFF).to_byte(),
      ((value >> 16) & 0xFF).to_byte(),
      ((value >> 24) & 0xFF).to_byte(),
    ]
  }
  wav.append(u32(16))
  wav.append([1, 0, 2, 0])
  wav.append(u32(44100))
  wav.append(u32(176400))
  wav.append([4, 0, 16, 0])
  // the format tag sits at byte 20, the bits per sample at byte 34
  let with_tag = fn(tag : Int32, bits : Int32) -> Bytes {
    let copy = wav.copy()
    copy[20] = (tag & 0xFF).to_byte()
    copy[21] = ((tag >> 8) & 0xFF).to_byte()
    copy[34] = bits.to_byte()
    Bytes::from_array(copy)
  }
  assert_eq(probe_pcm_format(with_tag(1, 16)), (4, "s16"))
  // 8-bit PCM is unsigned; 24 and 32 bits decode to s32
  assert_eq(probe_pcm_format(with_tag(1, 8)), (4, "u8"))
  assert_eq(probe_pcm_format(with_tag(1, 24)), (4, "s32"))
  // WAVE_FORMAT_IEEE_FLOAT (3)
  assert_eq(probe_pcm_format(with_tag(3, 32)), (4, "flt"))
  // a format tag this index does not read (ADPCM)
  assert_eq(probe_pcm_format(with_tag(2, 4)), (4, ""))
}

///|
test "frames: WAVE extensible states its format in the sub-format GUID" {
  // WAVE_FORMAT_EXTENSIBLE (0xFFFE), a 40-byte fmt chunk whose sub-format
  // GUID starts with the PCM tag
  let wav : Array[Byte] = []
  for c in "RIFF" {
    wav.push(c.to_int().to_byte())
  }
  for _ in 0..<4 {
    wav.push(0)
  }
  for c in "WAVEfmt " {
    wav.push(c.to_int().to_byte())
  }
  let u16 = fn(value : Int32) -> Array[Byte] {
    [(value & 0xFF).to_byte(), ((value >> 8) & 0xFF).to_byte()]
  }
  let u32 = fn(value : Int32) -> Array[Byte] {
    [
      (value & 0xFF).to_byte(),
      ((value >> 8) & 0xFF).to_byte(),
      ((value >> 16) & 0xFF).to_byte(),
      ((value >> 24) & 0xFF).to_byte(),
    ]
  }
  wav.append(u32(40))
  wav.append(u16(0xFFFE))
  wav.append(u16(6))
  wav.append(u32(44100))
  wav.append(u32(529200))
  wav.append(u16(12))
  wav.append(u16(16))
  wav.append(u16(22))
  wav.append(u16(16))
  wav.append(u32(0x3F))
  wav.append([1, 0, 0, 0])
  wav.append([0, 0, 16, 0])
  wav.append([0x80, 0, 0, 0xAA, 0, 0x38, 0x9B, 0x71])
  let bytes = Bytes::from_array(wav)
  assert_eq(probe_pcm_format(bytes), (12, "s16"))
}

///|
test "frames: an input that is not PCM WAVE" {
  assert_eq(probe_pcm_format(b""), (0, ""))
  assert_eq(probe_pcm_format(b"RIFFxxxxWAVEjunk"), (0, ""))
  assert_eq(probe_pcm_format(b"fLaC"), (0, ""))
}

///|
test "frames: FLAC sample formats and inputs that are not FLAC" {
  assert_eq(probe_flac_sample_fmt(8), "s16")
  assert_eq(probe_flac_sample_fmt(16), "s16")
  assert_eq(probe_flac_sample_fmt(24), "s32")
  assert_eq(probe_flac_sample_fmt(32), "s32")
  // a truncated marker opens no stream
  assert_eq(probe_flac_format(b"fLaC"), (0, ""))
  assert_eq(probe_flac_format(b"OggS"), (0, ""))
  assert_eq(probe_flac_format(b"RIFFxxxxWAVE"), (0, ""))
}

///|
test "frames: FLAC blocksize and format inside Matroska, MP4 and MOV" {
  let pcm : Array[Int32] = Array::makei(
    4096,
    i => ((i * 97) % 12000) - 6000,
  )
  let wav = acw_wav_from_samples(pcm, 16, 8000, 1)
  let flac = wav_to_flac(wav)
  assert_eq(probe_flac_format(flac), (16, "s16"))
  assert_eq(probe_flac_frame_samples(flac), Some([4096]))
  let mkv = wav_to_mkv_flac(wav)
  assert_eq(probe_flac_format(mkv), (16, "s16"))
  assert_eq(probe_flac_frame_samples(mkv), Some([4096]))
  guard probe_packets(mkv) is Some(mkv_index) else {
    fail("no Matroska FLAC packet index")
  }
  assert_eq(mkv_index.packets[0].duration, 512)
  let mov = flac_to_mov(flac)
  assert_eq(probe_flac_format(mov), (16, "s16"))
  assert_eq(probe_flac_frame_samples(mov), Some([4096]))
  guard probe_packets(mov) is Some(mov_index) else {
    fail("no MP4 FLAC packet index")
  }
  assert_eq(mov_index.packets[0].duration, 4096)
  // 24-bit FLAC frames report s32 and keep their uncommon block size
  let pcm24 : Array[Int32] = Array::makei(
    1800,
    i => ((i * 53) % 100000) - 50000,
  )
  let wav24 = acw_wav_from_samples(pcm24, 24, 44100, 1)
  let flac24 = wav_to_flac(wav24)
  assert_eq(probe_flac_format(flac24), (24, "s32"))
  let mkv24 = flac_to_mkv(flac24)
  assert_eq(probe_flac_format(mkv24), (24, "s32"))
  assert_eq(probe_flac_frame_samples(mkv24), Some([1800]))
  let mov24 = flac_to_mov(flac24)
  assert_eq(probe_flac_format(mov24), (24, "s32"))
  assert_eq(probe_flac_frame_samples(mov24), Some([1800]))
  // a non-FLAC or truncated input has no FLAC frame sample counts
  assert_eq(probe_flac_frame_samples(b"junk"), None)
  assert_eq(probe_flac_format(b"junk"), (0, ""))
}

///|
test "frames: ALAC sample counts and formats in MKV, MP4 and MOV" {
  let pcm : Array[Int32] = Array::makei(
    4096,
    i => ((i * 97) % 12000) - 6000,
  )
  let wav = acw_wav_from_samples(pcm, 16, 8000, 1)
  let m4a = wav_to_m4a_alac(wav)
  assert_eq(probe_alac_format(m4a), (16, "s16p"))
  assert_eq(probe_alac_frame_samples(m4a), Some([4096]))
  guard probe_packets(m4a) is Some(m4a_index) else {
    fail("no M4A ALAC packet index")
  }
  assert_eq(m4a_index.packets[0].duration, 4096)
  let mov = wav_to_mov_alac(wav)
  assert_eq(probe_alac_format(mov), (16, "s16p"))
  assert_eq(probe_alac_frame_samples(mov), Some([4096]))
  let mkv = wav_to_mkv_alac(wav)
  assert_eq(probe_alac_format(mkv), (16, "s16p"))
  assert_eq(probe_alac_frame_samples(mkv), Some([4096]))
  // 24-bit ALAC decodes to s32p and keeps the packet's exact sample count
  let pcm24 : Array[Int32] = Array::makei(
    3600,
    i => ((i * 53) % 100000) - 50000,
  )
  let wav24 = acw_wav_from_samples(pcm24, 24, 44100, 2)
  let m4a24 = wav_to_m4a_alac(wav24)
  assert_eq(probe_alac_format(m4a24), (24, "s32p"))
  assert_eq(probe_alac_frame_samples(m4a24), Some([1800]))
  let mov24 = wav_to_mov_alac(wav24)
  assert_eq(probe_alac_format(mov24), (24, "s32p"))
  assert_eq(probe_alac_frame_samples(mov24), Some([1800]))
  let mkv24 = wav_to_mkv_alac(wav24)
  assert_eq(probe_alac_format(mkv24), (24, "s32p"))
  assert_eq(probe_alac_frame_samples(mkv24), Some([1800]))
  assert_eq(probe_alac_format(b"junk"), (0, ""))
  assert_eq(probe_alac_frame_samples(b"junk"), None)
}

///|
test "frames: PCM formats and packet durations in MKV and MOV" {
  let pcm : Array[Int32] = Array::makei(
    2048,
    i => ((i * 97) % 12000) - 6000,
  )
  let wav = acw_wav_from_samples(pcm, 16, 8000, 1)
  let mkv = wav_to_mkv_pcm(wav)
  assert_eq(probe_pcm_container_format(mkv), (2, "s16", true))
  guard probe_packets(mkv) is Some(mkv_index) else {
    fail("no Matroska PCM packet index")
  }
  assert_eq(mkv_index.packets.length(), 2)
  assert_eq(mkv_index.packets[0].duration, 128)
  assert_eq(mkv_index.packets[1].duration, 128)
  let mov = wav_to_mov_pcm(wav)
  assert_eq(probe_pcm_container_format(mov), (2, "s16", false))
  // 24-bit integer PCM reports s32 with a 3-byte sample width
  let wav24 = acw_wav_from_samples(pcm, 24, 8000, 1)
  let mkv24 = wav_to_mkv_pcm(wav24)
  assert_eq(probe_pcm_container_format(mkv24), (3, "s32", true))
  let mov24 = wav_to_mov_pcm(wav24)
  assert_eq(probe_pcm_container_format(mov24), (3, "s32", false))
  // 32-bit float mono reports flt with 4 bytes per frame
  let f32bytes = Bytes::from_array(Array::makei(2048 * 4, _ => b'\x00'))
  let wavf = acw_float_wav_from_bits(f32bytes, false, 8000, 1)
  let mkvf = wav_to_mkv_pcm(wavf)
  assert_eq(probe_pcm_container_format(mkvf), (4, "flt", true))
  let movf = wav_to_mov_pcm(wavf)
  assert_eq(probe_pcm_container_format(movf), (4, "flt", false))
  // a non-PCM input states no container PCM format
  assert_eq(probe_pcm_container_format(b"junk"), (0, "", false))
}

///|
test "restricted ffmpeg audio conversion roundtrips common formats" {
  let pcm : Array[Int32] = Array::makei(
    4096,
    i => ((i * 97) % 12000) - 6000,
  )
  let wav = acw_wav_from_samples(pcm, 16, 44100, 2)
  let flac = audio_convert(wav, "flac", "")
  assert_eq(flac[0:4], b"fLaC"[:])
  let flac_wav = audio_convert(flac, "wav", "pcm_s16le")
  assert_eq(flac_wav[0:4], b"RIFF"[:])
  assert_eq(flac_wav[8:12], b"WAVE"[:])
  let mp3 = audio_convert(wav, "mp3", "")
  let mp3_wav = audio_decode_to_wav(mp3)
  assert_eq(mp3_wav[0:4], b"RIFF"[:])
  let ogg = audio_convert(wav, "ogg", "vorbis")
  let ogg_wav = audio_decode_to_wav(ogg)
  assert_eq(ogg_wav[0:4], b"RIFF"[:])
  let m4a = audio_convert(wav, "m4a", "alac")
  let m4a_wav = audio_decode_to_wav(m4a)
  assert_eq(m4a_wav[0:4], b"RIFF"[:])
  let mka = audio_convert(wav, "matroska", "flac")
  let mka_wav = audio_decode_to_wav(mka)
  assert_eq(mka_wav[0:4], b"RIFF"[:])
  assert_eq(audio_default_codec("flac"), "flac")
  assert_eq(audio_default_codec("unknown"), "")
}

///|
test "restricted ffplay video container dispatch and copy errors" {
  assert_eq(video_container_kind(b"junk"), "")
  assert_eq(
    video_container_kind(b"\x00\x00\x01\xb3\x14\x00\x00\x00\x00\x00\x01"),
    "mpeg",
  )
  assert_eq(
    video_container_kind(b"\x00\x00\x01\xb6\x14\x00\x00\x00\x00\x00\x01"),
    "mpeg4",
  )
  assert_eq(video_container_kind(b"\xff\xd8\xff\xe0"), "mjpeg")
  let unsupported = (
    video_convert(b"junk", "matroska", "copy") catch {
      _ => b"failed"
    }
  )
  assert_eq(unsupported, b"failed")
  let reencode = (
    video_convert(b"junk", "matroska", "mpeg4") catch {
      _ => b"rejected"
    }
  )
  assert_eq(reencode, b"rejected")
}

///|
test "restricted ffmpeg audio filter and MJPEG re-encode paths" {
  let pcm : Array[Int32] = Array::makei(
    2048,
    i => ((i * 97) % 12000) - 6000,
  )
  let wav = acw_wav_from_samples(pcm, 16, 44100, 2)
  let filtered = audio_convert_filtered(wav, "wav", "pcm_s16le", "volume=0.5")
  assert_eq(filtered[0:4], b"RIFF"[:])
  assert_eq(filtered[8:12], b"WAVE"[:])
  let flac = audio_convert_filtered(wav, "flac", "", "volume=0.5")
  assert_eq(flac[0:4], b"fLaC"[:])
  let rgb = Bytes::make(8 * 4 * 3, b'\x80')
  let jpeg = encode_image("jpeg", "rgb24", 8, 4, rgb) catch {
    _ => b""
  }
  assert_true(jpeg.length() > 0)
  let avi = mjpeg_to_avi(jpeg, 40)
  let mkv = video_convert_filtered(avi, "matroska", "mjpeg", "") catch {
    _ => b""
  }
  assert_true(mkv.length() > 4)
  assert_eq(mkv[0:4], b"\x1a\x45\xdf\xa3"[:])
  let transposed = video_to_mjpeg_stream(avi, "transpose=1") catch {
    _ => (b"", 0, 0)
  }
  assert_true(transposed.0.length() > 0)
  assert_eq(transposed.1, 4)
  assert_eq(transposed.2, 8)
  let trimmed = audio_convert_filtered(
    wav,
    "wav",
    "pcm_s16le",
    "",
    start=0.0,
    duration=0.01,
    sample_rate=22050,
  )
  assert_eq(trimmed[0:4], b"RIFF"[:])
  let mp3_cbr = audio_convert_filtered(wav, "mp3", "", "", bit_rate=128000)
  assert_true(mp3_cbr.length() > 0)
  let mp3_vbr = audio_convert_filtered(wav, "mp3", "", "", quality=5)
  assert_true(mp3_vbr.length() > 0)
  let one_frame = video_convert_filtered(
    avi, "avi", "mjpeg", "", frame_ms=100, max_frames=1,
  ) catch {
    _ => b""
  }
  assert_true(one_frame.length() > 0)
}
