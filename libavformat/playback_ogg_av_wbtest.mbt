///|
/// White-box tests for multiplexed Ogg files: one Theora video logical stream
/// plus one audio logical stream in the same physical Ogg file (2026-12-16).

///|
fn ogg_av_test_pages(data : Bytes) -> Array[Bytes] raise {
  let pages : Array[Bytes] = []
  let mut pos = 0
  while pos + 27 <= data.length() {
    assert_eq(data[pos:pos + 4].to_owned(), b"OggS")
    let nseg = data[pos + 26].to_int()
    let mut payload = 0
    for i in 0..<nseg {
      payload += data[pos + 27 + i].to_int()
    }
    let end = pos + 27 + nseg + payload
    pages.push(data[pos:end].to_owned())
    pos = end
  }
  pages
}

///|
/// Interleave two single-stream Ogg files page by page: the BOS pages of
/// both streams come first, then their following pages alternate. Each page
/// keeps its serial, sequence number and CRC, so the result is a valid
/// multiplexed Ogg file.
fn ogg_av_test_multiplex(first : Bytes, second : Bytes) -> Bytes raise {
  let a = ogg_av_test_pages(first)
  let b = ogg_av_test_pages(second)
  let out : Array[Byte] = []
  let mut i = 0
  while i < a.length() || i < b.length() {
    if i < a.length() {
      for byte in a[i] {
        out.push(byte)
      }
    }
    if i < b.length() {
      for byte in b[i] {
        out.push(byte)
      }
    }
    i += 1
  }
  Bytes::from_array(out)
}

///|
/// An Ogg/Theora file with `frames` frames (keyframe at 0), as the muxer
/// writes it.
fn ogg_av_test_theora_file(frames : Int, serial : Int) -> Bytes raise {
  let mux = ogg_theora_muxer_new(
    ogg_theora_mux_test_extradata(6),
    serial=serial,
  ).unwrap()
  let key = theora_pb_keyframe()
  for i in 0..<frames {
    let keyframe = i == 0
    let packet = if keyframe {
      key
    } else {
      Bytes::from_array([b'\x01', i.to_byte()])
    }
    mux.write_packet(packet, i.to_int64(), keyframe)
  }
  mux.finish()
}

///|
/// A one-second stereo 8 kHz Ogg/Vorbis file.
fn ogg_av_test_vorbis_file() -> Bytes raise {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  decode_audio_file(wav.finish()).to_ogg_vorbis()
}

///|
/// A 20-packet mono Ogg/Opus file.
fn ogg_av_test_opus_file() -> Bytes raise {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=48000,
    serial=0x3333,
  ).unwrap()
  for _ in 0..<20 {
    mux.write_packet(packet).unwrap()
  }
  mux.finish()
}

///|
test "ogg a/v: Theora + Vorbis streams, merged packets and facade decode" {
  let video_file = ogg_av_test_theora_file(5, 0x1111)
  let audio_file = ogg_av_test_vorbis_file()
  let muxed = ogg_av_test_multiplex(video_file, audio_file)
  let mf = MediaFile::open(muxed)
  assert_eq(mf.format_name(), "ogg")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_true(streams[0].media_type is MediaType::Video)
  assert_eq(streams[0].codec_id, "theora")
  assert_eq(streams[0].width, 32)
  assert_eq(streams[0].height, 32)
  assert_true(streams[1].media_type is MediaType::Audio)
  assert_eq(streams[1].codec_id, "vorbis")
  assert_eq(streams[1].sample_rate, 8000)
  assert_eq(streams[1].channels, 2)
  assert_eq(mf.stream_timebase(0), Some((30.0, 0.0)))
  assert_eq(mf.stream_timebase(1), Some((8000.0, 0.0)))
  assert_eq(mf.start_time_seconds(), Some(0.0))
  assert_eq(mf.duration_seconds(), Some(1.0))

  let packets : Array[MediaPacket] = []
  while mf.next_packet() is Some(p) {
    packets.push(p)
  }
  let mut video_count = 0
  let mut audio_count = 0
  for i, p in packets {
    let time = if p.stream_index == 0 {
      video_count += 1
      p.pts.to_double() / 30.0
    } else {
      audio_count += 1
      p.pts.to_double() / 8000.0
    }
    if i > 0 {
      let prev = packets[i - 1]
      let prev_time = if prev.stream_index == 0 {
        prev.pts.to_double() / 30.0
      } else {
        prev.pts.to_double() / 8000.0
      }
      assert_true(time >= prev_time - 1.0e-9)
    }
  }
  assert_eq(video_count, 5)
  assert_true(audio_count > 0)
  assert_eq(packets[0].stream_index, 0)
  assert_eq(packets[0].pts, 0L)
  assert_true(packets[0].keyframe)

  // The video keyframe decodes through the facade.
  let dec = VideoDecoder::open(streams[0])
  let frames = dec.decode(packets[0])
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 32)
  assert_eq(frames[0].height(), 32)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  assert_eq(frames[0].pixel_bytes().length(), 1536)

  // Audio decoding ignores the video packets and applies the Vorbis tail
  // trim exactly like the single-stream file.
  let audio = decode_audio_file(muxed)
  let single = decode_audio_file(audio_file)
  assert_eq(audio.codec_id(), "vorbis")
  assert_eq(audio.channels(), 2)
  assert_eq(audio.sample_rate(), 8000)
  assert_true(audio.samples()[0].length() > 0)
  assert_eq(audio.samples()[0].length(), single.samples()[0].length())

  // Seeking: the video cursor picks the preceding Theora keyframe, the
  // audio cursor picks the preceding audio packet.
  let mf2 = MediaFile::open(muxed)
  assert_true(mf2.seek(0.1))
  let after_seek = mf2.next_packet().unwrap()
  assert_eq(after_seek.stream_index, 0)
  assert_true(after_seek.keyframe)
  assert_true(mf2.seek_audio(0.5))
  let after_audio = mf2.next_packet().unwrap()
  assert_eq(after_audio.stream_index, 1)
  assert_true(after_audio.pts <= 4000L)
  assert_true(!mf2.seek_audio(-1.0))
}

///|
test "ogg a/v: Theora + Opus with audio BOS first keeps stream indices" {
  let video_file = ogg_av_test_theora_file(1, 0x2222)
  let audio_file = ogg_av_test_opus_file()
  // The audio stream's BOS page comes first, so audio is stream 0.
  let muxed = ogg_av_test_multiplex(audio_file, video_file)
  let mf = MediaFile::open(muxed)
  assert_eq(mf.format_name(), "ogg")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_true(streams[0].media_type is MediaType::Audio)
  assert_eq(streams[0].codec_id, "opus")
  assert_eq(streams[0].sample_rate, 48000)
  assert_eq(streams[0].channels, 1)
  assert_true(streams[1].media_type is MediaType::Video)
  assert_eq(streams[1].codec_id, "theora")
  assert_eq(streams[1].width, 32)
  assert_eq(streams[1].height, 32)
  assert_eq(mf.stream_timebase(0), Some((48000.0, 0.0)))
  assert_eq(mf.stream_timebase(1), Some((30.0, 0.0)))
  let single_media = MediaFile::open(audio_file)
  assert_eq(mf.duration_seconds(), single_media.duration_seconds())

  let mut video_count = 0
  let mut audio_count = 0
  while mf.next_packet() is Some(p) {
    if p.stream_index == 0 {
      audio_count += 1
    } else {
      video_count += 1
    }
  }
  assert_eq(video_count, 1)
  assert_eq(audio_count, 20)

  // Opus pre-skip and end trim survive the multiplexed path.
  let audio = decode_audio_file(muxed)
  let single = decode_audio_file(audio_file)
  assert_eq(audio.codec_id(), "opus")
  assert_eq(audio.channels(), 1)
  assert_eq(audio.sample_rate(), 48000)
  assert_true(audio.samples()[0].length() > 0)
  assert_eq(audio.samples()[0].length(), single.samples()[0].length())

  let mf2 = MediaFile::open(muxed)
  assert_true(mf2.seek_audio(0.05))
  let selected = mf2.next_packet().unwrap()
  assert_eq(selected.stream_index, 0)
  assert_eq(selected.pts, 1608L)
  assert_eq(mf2.next_packet().unwrap().pts, 2568L)
  assert_true(!mf2.seek_audio(-1.0))
}
