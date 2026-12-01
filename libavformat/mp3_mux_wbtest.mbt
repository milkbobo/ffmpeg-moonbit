///|
/// MP3 muxer against FFmpeg 9.0.3.
///
/// Fixtures come from `scripts/emit_mp3_mux_vectors.py`. The libmp3lame
/// sources were encoded with docker `linuxserver/ffmpeg:9.0.2`, the only
/// local image with libmp3lame:
///
///   ffmpeg -f lavfi -i sine=frequency=440:sample_rate=44100:duration=0.3 \
///     -ac 2 -c:a libmp3lame -b:a 128k -bitexact -map_metadata -1 cbr_src.mp3
///   ffmpeg -f lavfi -i sine=frequency=330:sample_rate=44100:duration=0.8 \
///     -f lavfi -i sine=frequency=1760:sample_rate=44100:duration=0.2 \
///     -filter_complex "[0][1]amix=inputs=2:duration=first,aformat=channel_layouts=stereo" \
///     -c:a libmp3lame -q:a 5 -bitexact -map_metadata -1 vbr_src.mp3
///   ffmpeg -f lavfi -i sine=frequency=440:sample_rate=22050:duration=0.25 \
///     -ac 1 -c:a libmp3lame -b:a 48k -bitexact -map_metadata -1 m2_src.mp3
///   ffmpeg -f lavfi -i sine=frequency=440:sample_rate=8000:duration=0.25 \
///     -ac 1 -c:a libmp3lame -b:a 24k -bitexact -map_metadata -1 m25_src.mp3
///
/// docker `ffmpeg-903-ref:n9.0.3` then remuxed each one:
///
///   ffmpeg -i cbr_src.mp3 -map 0:a -c copy -bitexact -map_metadata -1 cbr_ref.mp3
///
/// `id3v2enc.c`, `mp3enc.c` and `id3v1.c` are identical between n9.0.2 and
/// n9.0.3, so the tagged files were encoded by the 9.0.2 image in one pass:
///
///   ffmpeg -f lavfi -i sine=frequency=440:sample_rate=44100:duration=0.3 \
///     -i cover.png -map 0:a -map 1:v -ac 2 -c:a libmp3lame -b:a 128k -c:v copy \
///     -disposition:v attached_pic -id3v2_version 4 -bitexact -map_metadata -1 \
///     -metadata title=测试标题 -metadata artist=Artist -metadata album=Album \
///     -metadata track=3/12 -metadata genre=Jazz -metadata date=1999-05-06 \
///     -metadata comment=Note -metadata mood=happy -metadata Compilation=1 tags4_ref.mp3
///
/// (`tags3_ref.mp3` additionally uses `-id3v2_version 3`, `cover.jpg` and
/// `-metadata date="1999-05-06 12:00:00"`.) The ID3v1 trailer is the tail of
/// `ffmpeg -i cbr_src.mp3 -map 0:a -c copy -write_id3v1 1 -bitexact
/// -map_metadata -1 -metadata title=Title -metadata artist=Artist -metadata
/// album=Album -metadata track=7 -metadata genre=Jazz -metadata date=1999-05-06
/// -metadata comment=Comment id3v1_ref.mp3`.

///|
fn mp3_mux_fixture(data : Bytes) -> Bytes {
  @libavutil.av_base64_decode(data, 1 << 20).unwrap()
}

///|
/// Offset of the first differing byte, or -1.
fn mp3_mux_first_diff(a : Bytes, b : Bytes) -> Int32 {
  let mut i = 0
  while i < a.length() && i < b.length() && a[i] == b[i] {
    i += 1
  }
  if i == a.length() && i == b.length() {
    -1
  } else {
    i
  }
}

///|
/// Feed the audio frames of `source` to `mux`, carrying the gapless info of
/// its LAME tag the way FFmpeg's demuxer injects skip-samples side data.
fn mp3_mux_remux(source : Bytes, mux : Mp3Muxer) -> Bytes {
  let track = av_mp3_open(source).unwrap()
  let (head, tail) = mpeg_audio_gapless(source, track)
  let last = track.frames.length() - 1
  for i, frame in track.frames {
    let pos = frame.pos.to_int()
    mux
    .write_packet(
      source[pos:pos + frame.size].to_owned(),
      skip_samples=if i == 0 { head } else { -1 },
      discard_samples=if i == last { tail } else { -1 },
    )
    .unwrap()
  }
  mux.finish()
}

///|
/// The empty ID3v2.4 tag FFmpeg writes for a file without metadata.
fn mp3_mux_empty_id3v2() -> Bytes {
  Bytes::from_array([
    b'I', b'D', b'3', b'\x04', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x0a',
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  ])
}

///|
/// `Xing`/`Info`, the frame count and the bytes field of a muxed file.
fn mp3_mux_info_fields(file : Bytes) -> (String, Int64, Int32, Int32) {
  let track = av_mp3_open(file).unwrap()
  let start = track.frames[0].pos.to_int()
  let header = @libavcodec.avpriv_mpegaudio_decode_header(
    rb32(file, start - track.info_frame_size),
  ).unwrap()
  let tag = start - track.info_frame_size + 4 + xing_offset(header)
  let name = String::from_array([
    file[tag].to_char(),
    file[tag + 1].to_char(),
    file[tag + 2].to_char(),
    file[tag + 3].to_char(),
  ])
  (
    name,
    rb32(file, tag + 8).reinterpret_as_int().to_int64(),
    rb32(file, tag + 12).reinterpret_as_int(),
    rb32(file, tag + 148).reinterpret_as_int(),
  )
}

///|
test "MP3 muxer reproduces FFmpeg 9.0.3 remuxes of libmp3lame streams" {
  for
    (source_b64, xing_b64, name) in [
      (mp3_mux_cbr_src, mp3_mux_cbr_xing, "Info"),
      (mp3_mux_vbr_src, mp3_mux_vbr_xing, "Xing"),
      (mp3_mux_m2_src, mp3_mux_m2_xing, "Info"),
      (mp3_mux_m25_src, mp3_mux_m25_xing, "Info"),
    ] {
    let source = mp3_mux_fixture(source_b64)
    let track = av_mp3_open(source).unwrap()
    let mux = Mp3Muxer::new(
      sample_rate=track.sample_rate,
      channels=track.channels,
      bit_rate=track.bit_rate,
    ).unwrap()
    let out = mp3_mux_remux(source, mux)
    let audio_start = track.frames[0].pos.to_int()
    let expected = mp3_mux_empty_id3v2() +
      mp3_mux_fixture(xing_b64) +
      source[audio_start:].to_owned()
    assert_eq(mp3_mux_first_diff(out, expected), -1)
    let (tag, frames, bytes, music_length) = mp3_mux_info_fields(out)
    assert_eq(tag, name)
    assert_eq(frames, track.frames.length().to_int64())
    assert_eq(bytes, out.length() - mp3_mux_empty_id3v2().length())
    assert_eq(music_length, bytes)
    // The LAME tag carries the same delay and padding as the source.
    let reread = av_mp3_open(out).unwrap()
    assert_eq(
      mpeg_audio_gapless(out, reread),
      mpeg_audio_gapless(source, track),
    )
  }
}

///|
test "MP3 muxer TOC survives the bag table shrinking like FFmpeg" {
  let cbr = mp3_mux_fixture(mp3_mux_cbr_src)
  let vbr = mp3_mux_fixture(mp3_mux_vbr_src)
  let a = av_mp3_open(cbr).unwrap()
  let b = av_mp3_open(vbr).unwrap()
  let mux = Mp3Muxer::new(sample_rate=44100, channels=2, bit_rate=96000).unwrap()
  let audio : Array[Byte] = []
  for i in 0..<1234 {
    let (source, track) = if i % 3 == 0 { (vbr, b) } else { (cbr, a) }
    let frame = track.frames[i % track.frames.length()]
    let pos = frame.pos.to_int()
    let packet = source[pos:pos + frame.size].to_owned()
    for byte in packet {
      audio.push(byte)
    }
    mux
    .write_packet(
      packet,
      skip_samples=if i == 0 { 1105 } else { -1 },
      discard_samples=if i == 1233 { 641 } else { -1 },
    )
    .unwrap()
  }
  let out = mux.finish()
  let expected = mp3_mux_empty_id3v2() +
    mp3_mux_fixture(mp3_mux_long_xing) +
    Bytes::from_array(audio)
  assert_eq(mp3_mux_first_diff(out, expected), -1)
  let (tag, frames, bytes, _) = mp3_mux_info_fields(out)
  assert_eq(tag, "Xing")
  assert_eq(frames, 1234)
  assert_eq(bytes, out.length() - mp3_mux_empty_id3v2().length())
}

///|
test "MP3 muxer writes ID3v2.4 and ID3v2.3 metadata and cover art like FFmpeg" {
  let source = mp3_mux_fixture(mp3_mux_cbr_src)
  let track = av_mp3_open(source).unwrap()
  let audio_start = track.frames[0].pos.to_int()
  let tags : Array[(String, String)] = [
    ("title", "测试标题"),
    ("artist", "Artist"),
    ("album", "Album"),
    ("track", "3/12"),
    ("genre", "Jazz"),
    ("date", "1999-05-06"),
    ("comment", "Note"),
    ("mood", "happy"),
    ("Compilation", "1"),
  ]
  for
    (version, prefix_b64, date, mime, cover_b64) in [
      (4, mp3_mux_tags4_prefix, "1999-05-06", "image/png", mp3_mux_cover_png),
      (
        3, mp3_mux_tags3_prefix, "1999-05-06 12:00:00", "image/jpeg", mp3_mux_cover_jpg,
      ),
    ] {
    let mux = Mp3Muxer::new(
      sample_rate=track.sample_rate,
      channels=track.channels,
      bit_rate=track.bit_rate,
      id3v2_version=version,
      // The 9.0.2 reference file for ID3v2.3 was written without the
      // `Compilation` tag.
      tags=tags
        .filter(pair => version == 4 || pair.0 != "Compilation")
        .map(pair => if pair.0 == "date" { (pair.0, date) } else { pair }),
      cover=Some((mime, mp3_mux_fixture(cover_b64))),
      cover_type=0,
      encoder="Lavf lame",
    ).unwrap()
    let out = mp3_mux_remux(source, mux)
    let expected = mp3_mux_fixture(prefix_b64) + source[audio_start:].to_owned()
    assert_eq(mp3_mux_first_diff(out, expected), -1)
  }
}

///|
test "MP3 muxer writes the ID3v1 trailer like FFmpeg" {
  let source = mp3_mux_fixture(mp3_mux_cbr_src)
  let track = av_mp3_open(source).unwrap()
  let tags : Array[(String, String)] = [
    ("title", "Title"),
    ("artist", "Artist"),
    ("album", "Album"),
    ("track", "7"),
    ("genre", "Jazz"),
    ("date", "1999-05-06"),
    ("comment", "Comment"),
  ]
  let mux = Mp3Muxer::new(
    sample_rate=track.sample_rate,
    channels=track.channels,
    bit_rate=track.bit_rate,
    write_id3v1=true,
    tags~,
  ).unwrap()
  // The audio data is identical to the plain remux; only the trailer differs.
  let plain = Mp3Muxer::new(
    sample_rate=track.sample_rate,
    channels=track.channels,
    bit_rate=track.bit_rate,
    id3v2_version=0,
  ).unwrap()
  let out = mp3_mux_remux(source, mux)
  let reference = mp3_mux_remux(source, plain)
  assert_true(out.length() > reference.length() + 128)
  assert_eq(
    mp3_mux_first_diff(
      out[out.length() - 128 - reference.length():out.length() - 128].to_owned(),
      reference,
    ),
    -1,
  )
  assert_eq(
    mp3_mux_first_diff(
      out[out.length() - 128:].to_owned(),
      mp3_mux_fixture(mp3_mux_id3v1),
    ),
    -1,
  )
  // Unknown genres stay 0xFF and long fields are cut to 30 bytes.
  let other = Mp3Muxer::new(
    sample_rate=track.sample_rate,
    channels=track.channels,
    bit_rate=track.bit_rate,
    id3v2_version=0,
    write_id3v1=true,
    tags=[
      ("title", "0123456789012345678901234567890123456789"),
      ("genre", "NotAGenre"),
    ],
  ).unwrap()
  let tail = mp3_mux_remux(source, other)[reference.length():].to_owned()
  assert_eq(
    mp3_mux_first_diff(
      tail[3:34].to_owned(),
      b"012345678901234567890123456789\x00",
    ),
    -1,
  )
  assert_eq(tail[127], 0xFF)
}

///|
test "MP3 muxer options drop the ID3v2 tag and the Xing frame" {
  let source = mp3_mux_fixture(mp3_mux_cbr_src)
  let track = av_mp3_open(source).unwrap()
  for
    (version, xing, id3v2_size, info_size) in [
      (0, true, 0, 417),
      (4, false, 20, 0),
      (0, false, 0, 0),
    ] {
    let mux = Mp3Muxer::new(
      sample_rate=track.sample_rate,
      channels=track.channels,
      bit_rate=track.bit_rate,
      id3v2_version=version,
      write_xing=xing,
    ).unwrap()
    let out = mp3_mux_remux(source, mux)
    let reread = av_mp3_open(out).unwrap()
    assert_eq(reread.id3v2_size, id3v2_size)
    assert_eq(reread.info_frame_size, info_size)
    assert_eq(reread.frames.length(), track.frames.length())
    assert_eq(
      mp3_mux_first_diff(
        out[out.length() - (source.length() - track.frames[0].pos.to_int()):].to_owned(),
        source[track.frames[0].pos.to_int():].to_owned(),
      ),
      -1,
    )
  }
  assert_true(
    Mp3Muxer::new(
      sample_rate=44100,
      channels=2,
      bit_rate=128000,
      id3v2_version=2,
    )
    is Err("mp3: ID3v2 version must be 0, 3 or 4"),
  )
  assert_true(
    Mp3Muxer::new(
      sample_rate=44100,
      channels=2,
      bit_rate=128000,
      id3v2_version=0,
      cover=Some(("image/png", b"\x89PNG")),
    )
    is Err("mp3: attached pictures require an ID3v2 header"),
  )
}

///|
test "MP3 export records the encoder delay and plays back sample-aligned" {
  for
    (rate, channels, frames, block) in [
      (44100, 2, 5003, 1152),
      (22050, 1, 1500, 576),
      (8000, 2, 1152, 576),
    ] {
    let wav = wav_muxer_new(rate, channels, 16).unwrap()
    let burst = frames - 300
    wav.write_samples(
      Array::makei(frames * channels, i => {
        let n = i / channels - burst + i % channels * 17
        if n >= 0 && n < 256 {
          let phase = n * (n + 140) / 32 % 64
          (16 - (phase - 32).abs()) * n.min(255 - n) * 12
        } else {
          0
        }
      })[:],
    )
    let input = decode_audio_file(wav.finish())
    let encoded = input.to_mp3()
    let track = av_mp3_open(encoded).unwrap()
    assert_eq(track.id3v2_size, 20)
    assert_eq(track.frame_size, block)
    assert_eq(track.frames.length(), (frames + 1057 + block - 1) / block)
    let (head, tail) = mpeg_audio_gapless(encoded, track)
    assert_eq(head, 1057)
    assert_eq(tail, track.frames.length() * block - 1057 - frames)
    let (tag, _, _, _) = mp3_mux_info_fields(encoded)
    assert_eq(tag, "Info")
    let decoded = decode_audio_file(encoded)
    assert_eq(decoded.codec_id(), "mp3")
    assert_eq(decoded.channels(), channels)
    assert_eq(decoded.sample_rate(), rate)
    for channel, plane in decoded.samples() {
      assert_eq(plane.length(), frames)
      let reference = input.samples()[channel]
      let mut best = 0.0
      let mut best_lag = 0
      for lag in -160..<=160 {
        let mut score = 0.0
        for i in (burst - 17)..<(burst + 256) {
          let j = i + lag
          if j >= 0 && j < frames {
            score += reference[i] * plane[j]
          }
        }
        if score > best {
          best = score
          best_lag = lag
        }
      }
      let mut reference_energy = 0.0
      for i in (burst - 17)..<(burst + 256) {
        reference_energy += reference[i] * reference[i]
      }
      assert_true(best > 0.5 * reference_energy)
      assert_eq(best_lag, 0)
    }
  }
}

///|
test "MP2 export writes bare Layer II frames that play back" {
  for (rate, channels, frames) in [(24000, 1, 1152), (44100, 2, 5203)] {
    let wav = wav_muxer_new(rate, channels, 16).unwrap()
    let impulse = frames - 32
    wav.write_samples(
      Array::makei(frames * channels, i => {
        if i / channels == impulse {
          24000
        } else {
          0
        }
      })[:],
    )
    let input = decode_audio_file(wav.finish())
    let encoded = input.to_mp2()
    // FFmpeg's MP2 muxer adds nothing: the file starts with a frame header.
    assert_eq(encoded[0], 0xFF)
    let track = av_mp3_open(encoded).unwrap()
    assert_eq(track.id3v2_size, 0)
    assert_eq(track.info_frame_size, 0)
    assert_eq(track.codec, "mp2")
    assert_eq(track.frames.length(), (frames + 481 + 1151) / 1152)
    let decoded = decode_audio_file(encoded)
    assert_eq(decoded.codec_id(), "mp2")
    for plane in decoded.samples() {
      assert_eq(plane.length(), track.total_samples.to_int())
      let mut peak = 0
      for i in 1..<plane.length() {
        if plane[i].abs() > plane[peak].abs() {
          peak = i
        }
      }
      assert_eq(peak, impulse + 481)
    }
  }
}
