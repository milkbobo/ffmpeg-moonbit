///|
fn xwma_oma_test_md5_hex(data : Bytes) -> String {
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
fn xwma_oma_test_wav_pcm(wav : Bytes) -> Bytes {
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
fn xwma_oma_find_tag(tags : Array[(String, String)], key : String) -> String? {
  for kv in tags {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
fn xwma_test_le16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn xwma_test_le32(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn xwma_test_str(out : Array[Byte], s : String) -> Unit {
  for ch in s {
    out.push(ch.to_int().to_byte())
  }
}

///|
fn xwma_test_build_synthetic(
  tag : Int32,
  ch : Int32,
  sr : Int32,
  bit_rate : Int32,
  block_align : Int32,
  bits : Int32,
  payload_len : Int32,
) -> Bytes {
  let body : Array[Byte] = []
  xwma_test_str(body, "XWMA")
  xwma_test_str(body, "fmt ")
  xwma_test_le32(body, 18)
  xwma_test_le16(body, tag)
  xwma_test_le16(body, ch)
  xwma_test_le32(body, sr)
  xwma_test_le32(body, bit_rate / 8)
  xwma_test_le16(body, block_align)
  xwma_test_le16(body, bits)
  xwma_test_le16(body, 0) // cbSize = 0
  xwma_test_str(body, "dpds")
  xwma_test_le32(body, 4)
  xwma_test_le32(body, 4096)
  xwma_test_str(body, "data")
  xwma_test_le32(body, payload_len)
  for _ in 0..<payload_len {
    body.push(b'\x00')
  }
  let out : Array[Byte] = []
  xwma_test_str(out, "RIFF")
  xwma_test_le32(out, body.length())
  for b in body {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "xwma demux and decode real FFmpeg 9.0.3 WMAv2 stream" {
  let data = xwma_vec_wmav2_stereo()
  assert_true(@libavformat.av_xwma_probe(data))
  let (fmt, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(data),
  )
  assert_true(fmt is Some(Xwma))
  assert_eq(score, @libavformat.probe_score_max)

  let demux = @libavformat.av_xwma_open(data).unwrap()
  assert_eq(demux.codec, "wmav2")
  assert_eq(demux.sample_rate, 44100)
  assert_eq(demux.channels, 2)
  assert_eq(demux.bit_rate, 64000)
  assert_eq(demux.block_align, 371)
  assert_eq(demux.dpds.length(), 5)
  assert_eq(demux.duration, 10240L)
  assert_eq(demux.packets.length(), 5)
  assert_eq(demux.packets[0].pts, 0L)
  assert_eq(demux.packets[1].pts, 2048L)

  let dec = @libavformat.decode_audio_file(data)
  assert_eq(dec.format_name, "xwma")
  assert_eq(dec.codec_id, "wmav2")
  assert_eq(dec.sample_rate, 44100)
  assert_eq(dec.channels, 2)
  // FFmpeg 9.0.3 produces 32768 bytes = 8192 stereo s16 samples
  assert_eq(dec.samples[0].length(), 8192)
  // Verify non-silent decoded 440 Hz tone energy
  let mut energy = 0.0
  for s in dec.samples[0] {
    energy = energy + s * s
  }
  assert_true(energy > 10.0)
}

///|
test "xwma bitrate normalization, synthetic extradata, and error rejection" {
  // 1ch 44100 Hz fake 96000 bps -> normalized to 48000 bps; empty extradata -> 6B [0,0,0,0,31,0]
  let w2 = xwma_test_build_synthetic(0x0161, 1, 44100, 96000, 2230, 16, 2230)
  let d2 = @libavformat.av_xwma_open(w2).unwrap()
  assert_eq(d2.codec, "wmav2")
  assert_eq(d2.bit_rate, 48000)
  assert_eq(d2.extradata.length(), 6)
  assert_eq(d2.extradata[4], b'\x1F')

  // 2ch 22050 Hz fake 48000 bps -> normalized to 32000 bps
  let w2s = xwma_test_build_synthetic(0x0161, 2, 22050, 48000, 2230, 16, 2230)
  let d2s = @libavformat.av_xwma_open(w2s).unwrap()
  assert_eq(d2s.bit_rate, 32000)

  // WMAPro empty extradata -> 18B with [0]=bits, [14]=224
  let wp = xwma_test_build_synthetic(0x0162, 6, 48000, 192000, 2230, 16, 2230)
  let dp = @libavformat.av_xwma_open(wp).unwrap()
  assert_eq(dp.codec, "wmapro")
  assert_eq(dp.extradata.length(), 18)
  assert_eq(dp.extradata[0], b'\x10')
  assert_eq(dp.extradata[14], b'\xE0')

  // Invalid signature rejected
  assert_true(@libavformat.av_xwma_open(b"RIFF\x04\x00\x00\x00WAVE") is Err(_))
}

///|
test "oma demux, decode, and mux roundtrip against FFmpeg 9.0.3 (MP3, AAC, LPCM)" {
  // 1. OMA MP3
  let mp3_oma = oma_vec_mp3_stereo()
  let (fmt1, sc1) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(mp3_oma),
  )
  assert_true(fmt1 is Some(Oma))
  assert_eq(sc1, @libavformat.probe_score_max)
  let d_mp3 = @libavformat.av_oma_open(mp3_oma).unwrap()
  assert_eq(d_mp3.codec, "mp3")
  assert_eq(d_mp3.sample_rate, 44100)
  assert_eq(d_mp3.channels, 2)
  assert_eq(xwma_oma_find_tag(d_mp3.tags, "title"), Some("OMA MP3 Ref"))
  assert_eq(xwma_oma_find_tag(d_mp3.tags, "artist"), Some("FFmpeg"))
  let dec_mp3 = @libavformat.decode_audio_file(mp3_oma)
  assert_eq(dec_mp3.format_name, "oma")
  assert_eq(dec_mp3.codec_id, "mp3")
  assert_eq(dec_mp3.sample_rate, 44100)
  assert_eq(dec_mp3.channels, 2)
  assert_eq(dec_mp3.samples[0].length(), 6912)
  // Remux OMA MP3 payload and compare byte-for-byte with reference
  let mp3_payload = mp3_oma[d_mp3.content_start.to_int():].to_owned()
  let remux_mp3 = @libavformat.av_oma_mux(
    "mp3",
    44100,
    2,
    mp3_payload,
    tags=[("title", "OMA MP3 Ref"), ("artist", "FFmpeg")],
  ).unwrap()
  assert_eq(remux_mp3.length(), mp3_oma.length())
  assert_eq(xwma_oma_test_md5_hex(remux_mp3), xwma_oma_test_md5_hex(mp3_oma))

  // 2. OMA AAC (ADTS)
  let aac_oma = oma_vec_aac_mono()
  let (fmt2, sc2) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(aac_oma),
  )
  assert_true(fmt2 is Some(Oma))
  assert_eq(sc2, @libavformat.probe_score_max)
  let d_aac = @libavformat.av_oma_open(aac_oma).unwrap()
  assert_eq(d_aac.codec, "aac")
  assert_eq(d_aac.sample_rate, 44100)
  assert_eq(d_aac.channels, 1)
  assert_eq(xwma_oma_find_tag(d_aac.tags, "title"), Some("OMA AAC Ref"))
  let dec_aac = @libavformat.decode_audio_file(aac_oma)
  assert_eq(dec_aac.format_name, "oma")
  assert_eq(dec_aac.codec_id, "aac")
  assert_eq(dec_aac.samples[0].length(), 6144)

  // 3. OMA LPCM (pcm_s16be 44.1 kHz stereo): exact MD5 match with FFmpeg 9.0.3
  let lpcm_oma = oma_vec_lpcm_stereo()
  let d_lpcm = @libavformat.av_oma_open(lpcm_oma).unwrap()
  assert_eq(d_lpcm.codec, "pcm_s16be")
  assert_eq(d_lpcm.sample_rate, 44100)
  assert_eq(d_lpcm.channels, 2)
  let dec_lpcm = @libavformat.decode_audio_file(lpcm_oma)
  assert_eq(dec_lpcm.samples[0].length(), 512)
  assert_eq(
    xwma_oma_test_md5_hex(xwma_oma_test_wav_pcm(dec_lpcm.to_wav_s16())),
    "1c1d8fb25e6db7cade4c73ea99b087f7",
  )
  // Export back via to_oma_lpcm and match reference container byte-for-byte
  let exported_lpcm = dec_lpcm.to_oma_lpcm(tags=[("title", "OMA LPCM Ref")])
  assert_eq(exported_lpcm.length(), lpcm_oma.length())
  assert_eq(
    xwma_oma_test_md5_hex(exported_lpcm),
    xwma_oma_test_md5_hex(lpcm_oma),
  )
}

///|
test "oma mux/demux ATRAC3 and ATRAC3+ headers and reject encrypted files" {
  // ATRAC3 44.1 kHz stereo, block_align=384, joint stereo (WAV 14B extradata)
  let ed14 : Array[Byte] = Array::make(14, b'\x00')
  ed14[0] = b'\x01'
  ed14[6] = b'\x01'
  let a3_payload = Bytes::make(384 * 2, b'\x55')
  let a3_oma = @libavformat.av_oma_mux(
    "atrac3",
    44100,
    2,
    a3_payload,
    block_align=384,
    extradata=Bytes::from_array(ed14),
  ).unwrap()
  let d_a3 = @libavformat.av_oma_open(a3_oma).unwrap()
  assert_eq(d_a3.codec, "atrac3")
  assert_eq(d_a3.sample_rate, 44100)
  assert_eq(d_a3.channels, 2)
  assert_eq(d_a3.block_align, 384)
  assert_eq(d_a3.extradata.length(), 14)
  assert_eq(d_a3.extradata[6], b'\x01')
  assert_eq(d_a3.packets.length(), 2)

  // ATRAC3+ 48 kHz 5.1 (6ch), block_align=744
  let a3p_payload = Bytes::make(744, b'\xAA')
  let a3p_oma = @libavformat.av_oma_mux(
    "atrac3p",
    48000,
    6,
    a3p_payload,
    block_align=744,
  ).unwrap()
  let d_a3p = @libavformat.av_oma_open(a3p_oma).unwrap()
  assert_eq(d_a3p.codec, "atrac3p")
  assert_eq(d_a3p.sample_rate, 48000)
  assert_eq(d_a3p.channels, 6)
  assert_eq(d_a3p.block_align, 744)
  assert_eq(d_a3p.packets.length(), 1)

  // Encrypted OMA (eid = 0x0001 instead of 0xFFFF / 0xFF80) must fail
  let enc : Array[Byte] = []
  for b in a3_oma {
    enc.push(b)
  }
  // EA3 header begins at offset 10 (after empty 10-byte ea3 tag); eid is at +6,+7
  enc[16] = b'\x00'
  enc[17] = b'\x01'
  assert_true(@libavformat.av_oma_open(Bytes::from_array(enc)) is Err(_))
}
