///|
/// WMA Lossless FATE fixtures through the ASF/WAV demuxers and unified
/// playback API. PCM is compared byte-for-byte with FFmpeg 9.0.3.

///|
fn wmalossless_pcm_bytes(audio : DecodedAudio, bits : Int32) -> Bytes {
  let rows = audio.samples()
  let channels = rows.length()
  let scale = if bits <= 16 { 32768.0 } else { 2147483648.0 }
  let width = if bits <= 16 { 2 } else { 3 }
  let bytes : Array[Byte] = []
  for i in 0..<rows[0].length() {
    for ch in 0..<channels {
      let scaled = (rows[ch][i] * scale).to_int()
      let value = if bits <= 16 { scaled } else { scaled >> 8 }
      for k in 0..<width {
        bytes.push(((value >> (k * 8)) & 0xFF).to_byte())
      }
    }
  }
  Bytes::from_array(bytes)
}

///|
fn wmalossless_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
test "wmalossless: container packet payloads match FFmpeg" {
  let expected_hashes = [
    "97de58a623cacd705915e8bcc291aab8", "5f5ad5371511a1114e118dbbc5d2ee0e", "8981df3be376acfa333de06fa81789bf",
    "7047b7a2980e074bd195b9362ef9120e", "5f5ad5371511a1114e118dbbc5d2ee0e",
  ]
  let expected_counts = [79, 6, 2, 5, 6]
  for index in 0..<wmalossless_fixtures.length() {
    let (name, _, _, _, encoded, _, _, _) = wmalossless_fixtures[index]
    let data = @libavutil.av_base64_decode(encoded, 4 << 20).unwrap()
    let media = MediaFile::open(data)
    let bytes : Array[Byte] = []
    let mut count = 0
    while media.next_packet() is Some(packet) {
      for byte in packet.data {
        bytes.push(byte)
      }
      count += 1
    }
    assert_eq(count, expected_counts[index], msg="\{name}: packet count")
    assert_eq(
      wmalossless_md5(Bytes::from_array(bytes)),
      expected_hashes[index],
      msg="\{name}: packet MD5",
    )
  }
}

///|
fn wmalossless_drain_packet(
  dec : @libavcodec.WmaLosslessDecoder,
  data : Bytes,
) -> Array[@libavcodec.WmallAudio] {
  let frames : Array[@libavcodec.WmallAudio] = []
  let mut pos = 0
  while pos < data.length() {
    let (used, frame) = dec.decode_packet(data[pos:].to_owned()).unwrap()
    let mut produced = false
    match frame {
      Some(audio) => {
        produced = true
        frames.push(audio)
      }
      None => ()
    }
    if used == 0 && produced {
      continue
    }
    if used <= 0 {
      break
    }
    pos += used
  }
  frames
}

///|
test "wmalossless: flush resets the reservoir write position" {
  let (_, _, _, _, encoded, _, _, _) = wmalossless_fixtures[0]
  let data = @libavutil.av_base64_decode(encoded, 4 << 20).unwrap()
  let media = MediaFile::open(data)
  let track = match media.source {
    AsfAudio(demux) => demux.tracks[0]
    _ => fail("expected ASF")
  }
  let packet = media.next_packet().unwrap().data
  let fresh = @libavcodec.wmalossless_decoder_new(
    track.extradata,
    track.sample_rate,
    track.channels,
    track.block_align,
  ).unwrap()
  let reset = @libavcodec.wmalossless_decoder_new(
    track.extradata,
    track.sample_rate,
    track.channels,
    track.block_align,
  ).unwrap()
  ignore(wmalossless_drain_packet(reset, packet))
  ignore(reset.flush().unwrap())
  let expected = wmalossless_drain_packet(fresh, packet)
  let actual = wmalossless_drain_packet(reset, packet)
  assert_eq(actual.length(), expected.length())
  for i in 0..<expected.length() {
    assert_eq(actual[i].samples, expected[i].samples, msg="frame \{i}")
  }
}

///|
test "wmalossless: FATE streams decode byte-exact through ASF and WAV" {
  for
    (name, rate, channels, bits, encoded, expected, prefix_b64, expected_samples
    ) in wmalossless_fixtures {
    let data = @libavutil.av_base64_decode(encoded, 4 << 20).unwrap()
    let audio = decode_audio_file(data) catch {
      error => fail("\{name}: \{error.message()}")
    }
    let format = if name.has_suffix("-wav") { "wav" } else { "asf" }
    assert_eq(audio.format_name(), format, msg="\{name}: format")
    assert_eq(audio.codec_id(), "wmalossless", msg="\{name}: codec")
    assert_eq(audio.sample_rate(), rate, msg="\{name}: rate")
    assert_eq(audio.channels(), channels, msg="\{name}: channels")
    assert_eq(audio.read_error(), "", msg="\{name}: read error")
    let pcm = wmalossless_pcm_bytes(audio, bits)
    let prefix = @libavutil.av_base64_decode(prefix_b64, 4096).unwrap()
    for i in 0..<prefix.length().min(pcm.length()) {
      assert_eq(pcm[i], prefix[i], msg="\{name}: PCM prefix byte \{i}")
    }
    let decoded_samples = if name == "luckynight-partial" {
      expected_samples + 2048
    } else {
      expected_samples
    }
    assert_eq(
      audio.samples()[0].length(),
      decoded_samples,
      msg="\{name}: sample count",
    )
    let width = if bits <= 16 { 2 } else { 3 }
    let reference_len = expected_samples * channels * width
    assert_eq(
      wmalossless_md5(pcm[:reference_len].to_owned()),
      expected,
      msg="\{name}: PCM MD5",
    )
    let expected_s16 = match name {
      "luckynight-partial" => "ab45f262b22030e908cb03f2cc8e89b5"
      "Mega_Weird_Audio_Test_24bit" => "c9050fc315243d7c7be9f257d3d06c64"
      "g2_24bit" => "a971538d9344b728ae1ea4537b392633"
      _ => "d69a8cb774f433441789274d8141d669"
    }
    let wave = audio.to_wav_s16()
    let wav = av_wav_open(wave).unwrap()
    let start = wav.data_offset.to_int()
    let end = (wav.data_offset + wav.data_size).to_int()
    let pcm16 = wave[start:end].to_owned()
    let reference_len16 = expected_samples * channels * 2
    let actual_s16 = wmalossless_md5(pcm16[:reference_len16].to_owned())
    assert_eq(actual_s16, expected_s16, msg="\{name}: s16 WAV MD5")
  }
}
