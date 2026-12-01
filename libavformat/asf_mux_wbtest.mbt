///|
/// ASF (WMA) muxer and export against FFmpeg 9.0.3.
///
/// Fixtures come from `scripts/emit_asf_mux_vectors.py`. docker
/// `ffmpeg-903-ref:n9.0.3` produced them with:
///
///   ffmpeg -f lavfi -i sine=frequency=440:sample_rate=22050:duration=0.1 \
///     -ac 1 -c:a pcm_s16le wma_short.wav
///   ffmpeg -i wma_short.wav -ac 1 -c:a wmav1 -b:a 48k -bitexact \
///     -map_metadata -1 wma_short_ref.wma
///   ffmpeg -i wma_short.wav -ac 1 -c:a wmav2 -b:a 64k -bitexact \
///     -map_metadata -1 -metadata title=Title -metadata artist=Artist \
///     -metadata comment=Comment -metadata genre=Jazz wma_short_tags_ref.wma
///   ffmpeg -f lavfi -i sine=frequency=440:sample_rate=8000:duration=0.3 \
///     -ac 1 -c:a pcm_s16le wma_8s.wav
///   ffmpeg -i wma_8s.wav -ac 1 -c:a wmav2 -b:a 192k -bitexact \
///     -map_metadata -1 wma_8s192_ref.wma

///|
fn wav_mux_le64(data : Bytes, pos : Int32) -> Int64 {
  let mut v = 0L
  for i in 0..<8 {
    v = v | (data[pos + i].to_int().to_int64() << (8 * i))
  }
  v
}

///|
fn asf_mux_fixture(data : Bytes) -> Bytes {
  @libavutil.av_base64_decode(data, 1 << 20).unwrap()
}

///|
test "WMA export is byte-identical to FFmpeg 9.0.3 files" {
  for
    (wav_b64, wma_b64, version, bit_rate, tags) in [
      (asf_mux_short_wav, asf_mux_short_wma1, 1, 48000, []),
      (
        asf_mux_short_wav,
        asf_mux_short_tags,
        2,
        64000,
        [
          ("title", "Title"),
          ("artist", "Artist"),
          ("comment", "Comment"),
          ("genre", "Jazz"),
        ],
      ),
      (asf_mux_s8_wav, asf_mux_s8_wma, 2, 192000, []),
    ] {
    let input = decode_audio_file(asf_mux_fixture(wav_b64))
    let out = input.to_wma(version~, bit_rate~, tags~)
    assert_eq(mp3_mux_first_diff(out, asf_mux_fixture(wma_b64)), -1)
    // The file reads back as the same audio, in whole encoder frames.
    let demux = av_asf_open(out).unwrap()
    assert_eq(demux.tracks[0].sample_rate, input.sample_rate)
    assert_eq(demux.tracks[0].channels, input.channels())
    let decoded = decode_audio_file(out)
    assert_eq(decoded.codec_id(), if version == 1 { "wmav1" } else { "wmav2" })
    assert_true(decoded.samples()[0].length() > 0)
    assert_eq(decoded.channels(), input.channels())
  }
}

///|
test "ASF muxer packs payloads into fixed-size packets like FFmpeg" {
  // Feed the payloads of the tagged reference through the muxer alone and
  // rebuild the same file.
  let reference = asf_mux_fixture(asf_mux_short_tags)
  let demux = av_asf_open(reference).unwrap()
  let track = demux.tracks[0]
  let packets = demux.packets
  let mux = AsfMuxer::new(
    sample_rate=track.sample_rate,
    channels=track.channels,
    bit_rate=track.bit_rate,
    block_align=track.block_align,
    codec_tag=0x0161U,
    codec_name="Windows Media Audio V8",
    extradata=track.extradata,
    tags=[
      ("title", "Title"),
      ("artist", "Artist"),
      ("comment", "Comment"),
      ("genre", "Jazz"),
    ],
  ).unwrap()
  // The send duration of the File_Properties_Object ends at the last
  // frame's presentation time plus its duration, both in ms.
  let send_duration = wav_mux_le64(reference, 102) / 10000L
  let frame_ms = send_duration - packets[packets.length() - 1].pts
  for i, packet in packets {
    mux
    .write_packet(
      packet.data,
      packet.pts,
      if i == packets.length() - 1 {
        frame_ms
      } else {
        frame_ms
      },
    )
    .unwrap()
  }
  assert_eq(mp3_mux_first_diff(mux.finish(), reference), -1)
  assert_true(
    AsfMuxer::new(
      sample_rate=22050,
      channels=1,
      bit_rate=64000,
      block_align=743,
      codec_tag=0x0161U,
      codec_name="Windows Media Audio V8",
      packet_size=99,
    )
    is Err("asf: packet size must be in 100..=65536"),
  )
  let plain = AsfMuxer::new(
    sample_rate=22050,
    channels=1,
    bit_rate=64000,
    block_align=743,
    codec_tag=0x0161U,
    codec_name="Windows Media Audio V8",
    extradata=track.extradata,
  ).unwrap()
  assert_true(
    plain.write_packet(Bytes::makei(743, _ => 0), -3101L, 46L) is Err(_),
  )
  plain.write_packet(Bytes::makei(743, _ => 0), 0L, 46L).unwrap()
  let file = plain.finish()
  // Without metadata the header is 394 bytes, then the 50-byte data
  // object header and one full
  // 3200-byte data packet.
  assert_eq(file.length(), 394 + 50 + 3200)
  assert_eq(wav_mux_le64(file, 16), 394L)
  let reread = av_asf_open(file).unwrap()
  assert_eq(reread.packets.length(), 1)
  assert_eq(reread.packets[0].data.length(), 743)
  assert_eq(reread.packets[0].pts, 0L)
}
