///|
fn flac_mux_test_md5_hex(data : Bytes) -> String {
  let dst : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(dst, data, data.length())
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for i in 0..<16 {
    let b = dst[i].to_int()
    sb.write_char(hex[(b >> 4) & 0x0F].to_int().unsafe_to_char())
    sb.write_char(hex[b & 0x0F].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn flac_mux_test_wav_pcm(wav : Bytes) -> Bytes {
  let mut pos = 12
  while pos + 8 <= wav.length() {
    let sz = wav[pos + 4].to_int() |
      (wav[pos + 5].to_int() << 8) |
      (wav[pos + 6].to_int() << 16) |
      (wav[pos + 7].to_int() << 24)
    if wav[pos] == b'd' &&
      wav[pos + 1] == b'a' &&
      wav[pos + 2] == b't' &&
      wav[pos + 3] == b'a' {
      return wav[pos + 8:pos + 8 + sz].to_owned()
    }
    pos = pos + 8 + sz + (sz & 1)
  }
  b""
}

///|
fn flac_mux_test_find_tag(
  tags : Array[(String, String)],
  key : String,
) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
/// Minimal valid 1x1 RGB PNG for attached-pic FLAC tests.
fn flac_mux_test_png_1x1() -> Bytes {
  b"\x89PNG\r\n\x1A\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xDE\x00\x00\x00\x0CIDATx\x9Cc\xF8\xCF\xC0\x00\x00\x03\x01\x01\x00\x18\xDD\x8D\xB0\x00\x00\x00\x00IEND\xAEB`\x82"
}

///|
fn flac_mux_test_make_audio(
  sample_rate : Int32,
  channels : Int32,
  frames : Int32,
) -> @libavformat.DecodedAudio raise @libavformat.MediaError {
  let wav = @libavformat.wav_muxer_new(sample_rate, channels, 16).unwrap()
  let pcm : Array[Int32] = []
  for i = 0; i < frames; i = i + 1 {
    let t = i.to_double() / sample_rate.to_double()
    let l = (@math.sin(2.0 * 3.141592653589793 * 440.0 * t) * 16000.0).to_int()
    pcm.push(l)
    if channels == 2 {
      let r = (@math.sin(2.0 * 3.141592653589793 * 660.0 * t) * 12000.0).to_int()
      pcm.push(r)
    }
  }
  wav.write_samples(pcm[:])
  @libavformat.decode_audio_file(wav.finish())
}

///|
test "flac muxer roundtrip with Vorbis comments, PICTURE cover, SEEKTABLE, and PADDING" {
  let src = flac_mux_test_make_audio(44100, 2, 5000)
  let png = flac_mux_test_png_1x1()
  let cover = @libavformat.FlacPicture::new(
    "image/png",
    png,
    picture_type=3,
    description="Front Cover",
    width=1,
    height=1,
    depth=24,
  )
  let flac_bytes = src.to_flac(
    bits=16,
    tags=[
      ("title", "FLAC Container Test"),
      ("artist", "MoonBit"),
      ("album_artist", "Various"),
      ("track", "2"),
      ("comment", "Lossless check"),
    ],
    pictures=[cover],
    write_seektable=true,
    padding=64,
  )

  // Probe & demux
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(flac_bytes),
  )
  assert_true(fmt is Some(Flac))
  assert_eq(score, @libavformat.probe_score_max)
  let demux = @libavformat.av_flac_open(flac_bytes).unwrap()
  assert_eq(demux.sample_rate, 44100)
  assert_eq(demux.channels, 2)
  assert_eq(demux.bits, 16)
  assert_eq(demux.total_samples, 5000L)
  assert_true(demux.frames.length() >= 2)

  // Verify metadata block types present: 0 (STREAMINFO), 3 (SEEKTABLE), 6 (PICTURE), 4 (VORBIS_COMMENT), 1 (PADDING)
  let kinds : Array[Int32] = []
  let mut pos = 4
  while pos + 4 <= flac_bytes.length() {
    let hdr = flac_bytes[pos].to_int()
    let last = (hdr & 0x80) != 0
    let kind = hdr & 0x7F
    let len = (flac_bytes[pos + 1].to_int() << 16) |
      (flac_bytes[pos + 2].to_int() << 8) |
      flac_bytes[pos + 3].to_int()
    kinds.push(kind)
    pos = pos + 4 + len
    if last {
      break
    }
  }
  assert_eq(kinds, [0, 3, 6, 4, 1])

  // Verify Vorbis comments roundtrip (with FFmpeg key normalization)
  let tags = @libavformat.flac_read_tags(flac_bytes).unwrap()
  assert_eq(
    flac_mux_test_find_tag(tags, "title"),
    Some("FLAC Container Test"),
  )
  assert_eq(flac_mux_test_find_tag(tags, "artist"), Some("MoonBit"))
  assert_eq(flac_mux_test_find_tag(tags, "album_artist"), Some("Various"))
  assert_eq(flac_mux_test_find_tag(tags, "track"), Some("2"))
  assert_eq(flac_mux_test_find_tag(tags, "comment"), Some("Lossless check"))

  // Verify PICTURE metadata block and MediaFile::cover()
  let pics = @libavformat.av_flac_read_pictures(flac_bytes).unwrap()
  assert_eq(pics.length(), 1)
  assert_eq(pics[0].picture_type, 3)
  assert_eq(pics[0].mime, "image/png")
  assert_eq(pics[0].description, "Front Cover")
  assert_eq(pics[0].width, 1)
  assert_eq(pics[0].height, 1)
  assert_eq(pics[0].depth, 24)
  assert_eq(pics[0].data, png)
  let mf = @libavformat.MediaFile::open(flac_bytes)
  let mc = mf.cover().unwrap()
  assert_eq(mc.mime(), "image/png")
  assert_eq(mc.data(), png)

  // Lossless PCM MD5 match
  let dec = @libavformat.decode_audio_file(flac_bytes)
  assert_eq(dec.samples[0].length(), 5000)
  assert_eq(
    flac_mux_test_md5_hex(flac_mux_test_wav_pcm(dec.to_wav_s16())),
    flac_mux_test_md5_hex(flac_mux_test_wav_pcm(src.to_wav_s16())),
  )
}

///|
test "flac muxer streaminfo update, channel mask tag, raw mode, and validation" {
  let src = flac_mux_test_make_audio(48000, 1, 1024)
  let base_flac = src.to_flac(bits=16)
  let demux = @libavformat.av_flac_open(base_flac).unwrap()

  // Custom channel mask emits WAVEFORMATEXTENSIBLE_CHANNEL_MASK
  let mux = @libavformat.flac_muxer_new(
    demux.streaminfo,
    channel_mask=0x10U,
  ).unwrap()
  for f in demux.frames {
    let start = f.pos.to_int()
    mux.write_packet(base_flac[start:start + f.size].to_owned()).unwrap()
  }
  assert_true(mux.update_streaminfo(demux.streaminfo) is Ok(_))
  let out = mux.finish()
  let tags = @libavformat.flac_read_tags(out).unwrap()
  assert_eq(
    flac_mux_test_find_tag(tags, "WAVEFORMATEXTENSIBLE_CHANNEL_MASK"),
    Some("0x10"),
  )

  // Raw mode (`write_header=false`) emits frames without `fLaC` marker
  let raw_mux = @libavformat.flac_muxer_new(
    demux.streaminfo,
    write_header=false,
  ).unwrap()
  let png = flac_mux_test_png_1x1()
  assert_true(
    raw_mux.add_picture(@libavformat.FlacPicture::new("image/png", png))
    is Err(_),
  )
  let f0 = demux.frames[0]
  let f0_bytes = base_flac[f0.pos.to_int():f0.pos.to_int() + f0.size].to_owned()
  raw_mux.write_packet(f0_bytes).unwrap()
  assert_eq(raw_mux.finish(), f0_bytes)

  // Validation checks matching FFmpeg flacenc.c
  let v_mux = @libavformat.flac_muxer_new(demux.streaminfo).unwrap()
  assert_true(
    v_mux.add_picture(@libavformat.FlacPicture::new("image/gif", png)) is Err(_),
  )
  assert_true(
    v_mux.add_picture(
      @libavformat.FlacPicture::new(
        "image/png",
        png,
        picture_type=1,
        width=16,
        height=16,
      ),
    )
    is Err(_),
  )
  assert_true(
    v_mux.add_picture(
      @libavformat.FlacPicture::new(
        "image/png",
        png,
        picture_type=1,
        width=32,
        height=32,
      ),
    )
    is Ok(_),
  )
  assert_true(
    v_mux.add_picture(
      @libavformat.FlacPicture::new(
        "image/png",
        png,
        picture_type=1,
        width=32,
        height=32,
      ),
    )
    is Err(_),
  )
}
