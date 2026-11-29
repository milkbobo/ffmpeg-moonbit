///|
/// Vivo v2 demux regression. The `.viv` fixture is built from the Siren
/// payload of the FATE `msnsiren2.wav` sample:
///
///   python3 .scratch/wmavoice/build_vivo.py \
///     .scratch/siren/siren_payload.bin .scratch/siren/test.viv 40
///   # siren_payload.bin = the WAV data chunk (8160 bytes = 204 x 40)
///   ffprobe -select_streams a:0 -show_packets \
///     -show_entries packet=pts,duration,pos,size -of csv=p=0 \
///     .scratch/siren/test.viv
///
/// ffprobe's 204 audio packets: pts 0..64960 (step 320), pos 83..8406
/// (step 41), size 40, duration 320. The concatenated payload hashes to
/// a4bf96e2cb10b78e2f8b06272eea986a, matching the source WAV data chunk.
///
/// NOTE: FFmpeg cannot fully decode this payload with its `siren` decoder
/// (74/204 frames report "Invalid data") because the source is MSN Siren;
/// the decoder-level regression lives in the existing siren wbtests. This
/// test pins the container layer only.

///|
fn vivo_md5(data : Bytes) -> String {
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
let vivo_v2_fixture_b64 : Bytes = b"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" +
  b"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"

///|
test "vivo: probe and stream metadata" {
  let data = @libavutil.av_base64_decode(vivo_v2_fixture_b64, 1 << 20).unwrap()
  inspect(data.length(), content="8446")
  assert_eq(data.length(), 8446, msg="vivo fixture size")
  assert_eq(data[0].to_int(), 0, msg="vivo first byte")
  assert_eq(data[1].to_int(), 80, msg="vivo coded length")
  assert_eq(data[2:15] == b"Version:Vivo/"[:], true, msg="vivo signature")
  assert_eq(probe_vivo(ProbeData::new(data)) > 0, true, msg="vivo probe")
  let demux = match av_vivo_open(data) {
    Ok(d) => d
    Err(_) => fail("vivo open failed")
  }
  assert_eq(demux.version, 2, msg="vivo version")
  assert_eq(demux.sample_rate, 16000, msg="vivo sample rate")
  assert_eq(demux.track.codec, "siren", msg="vivo codec")
  assert_eq(demux.track.channels, 1, msg="vivo channels")
  assert_eq(demux.track.frame_size, 320, msg="vivo frame size")
  assert_eq(demux.track.frames.length(), 204, msg="vivo frame count")
  assert_eq(demux.track.total_samples, 65280L, msg="vivo total samples")
}

///|
test "vivo: packets match ffprobe pos/size/pts/duration" {
  let data = @libavutil.av_base64_decode(vivo_v2_fixture_b64, 1 << 20).unwrap()
  let demux = match av_vivo_open(data) {
    Ok(d) => d
    Err(_) => fail("vivo open failed")
  }
  let frames = demux.track.frames
  assert_eq(frames.length(), 204, msg="packet count")
  for i in 0..<frames.length() {
    let f = frames[i]
    assert_eq(f.pos, (83 + 41 * i).to_int64(), msg="packet {i} pos")
    assert_eq(f.size, 40, msg="packet {i} size")
    assert_eq(f.pts, (320 * i).to_int64(), msg="packet {i} pts")
    assert_eq(f.duration, 320, msg="packet {i} duration")
    assert_eq(f.is_keyframe, true, msg="packet {i} keyframe")
  }
}

///|
/// The container feeds the right codec: decoding the (MSN Siren) payload as
/// Vivo's `siren` reaches the Siren decoder and fails there, not in the demuxer.
/// A genuine Siren v2 stream is required for PCM-level comparison; FFmpeg has
/// no Siren encoder and no VIVO FATE sample, so this projection is the
/// strongest end-to-end assertion available for this container slice.
test "vivo: decode-audio reaches the siren decoder" {
  let data = @libavutil.av_base64_decode(vivo_v2_fixture_b64, 1 << 20).unwrap()
  let result = try {
    let audio = decode_audio_file(data, filename="test.viv")
    "decoded: {audio.codec_id()}"
  } catch {
    e => e.message()
  }
  // The payload came from an MSN Siren WAV, so the Siren decoder rejects it.
  // What matters is that the error originates in the decoder, i.e. the VIVO
  // demuxer selected and fed the `siren` codec successfully.
  assert_eq(
    result.contains("siren"),
    true,
    msg="decode path reached the siren decoder, got: {result}",
  )
}

///|
test "vivo: MediaFile facade and demuxed payload md5" {
  let data = @libavutil.av_base64_decode(vivo_v2_fixture_b64, 1 << 20).unwrap()
  let media = MediaFile::open(data, filename="test.viv")
  assert_eq(media.format_name(), "vivo", msg="format name")
  assert_eq(media.streams().length(), 1, msg="stream count")
  let stream = media.streams()[0]
  assert_eq(stream.codec_id, "siren", msg="stream codec")
  assert_eq(stream.sample_rate, 16000, msg="stream rate")
  assert_eq(stream.channels, 1, msg="stream channels")

  let demux = match av_vivo_open(data) {
    Ok(d) => d
    Err(_) => fail("vivo open failed")
  }
  let payload : Array[Byte] = []
  for f in demux.track.frames {
    let start = f.pos.to_int()
    for k in 0..<f.size {
      payload.push(data[start + k])
    }
  }
  assert_eq(
    vivo_md5(Bytes::from_array(payload)),
    "a4bf96e2cb10b78e2f8b06272eea986a",
    msg="demuxed payload md5",
  )
}
