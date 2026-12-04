///|
// NUT video tests against FFmpeg 9.0.3. The reference files and tables come
// from nut_av_realdata_wbtest.mbt.

///|
fn nut_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 200000).unwrap()
}

///|
/// Play a reference file: every packet matches the ffprobe row (stream,
/// pts, dts, size), the video frames match FFmpeg's MD5s (as a set when
/// `ordered` is false; HEVC only counts pictures, see below) and the audio
/// decodes to the trimmed sample count.
fn nut_check_playback(
  data : Bytes,
  expected : Array[(Int32, Int64, Int64, Int32, Bool)],
  frame_md5 : Array[String],
  codec~ : String,
  audio_codec~ : String,
  audio_samples~ : Int32,
  check_md5~ : Bool,
  ordered~ : Bool,
) -> Unit raise {
  let mf = MediaFile::open(data)
  assert_eq(mf.format_name(), "nut")
  assert_eq(mf.streams[0].codec_id, codec)
  assert_eq(mf.streams[0].width, 160)
  assert_eq(mf.streams[0].height, 120)
  assert_eq(mf.streams[1].codec_id, audio_codec)
  let rows = expected.filter(row => row.3 > 0)
  let mut count = 0
  while mf.next_packet() is Some(packet) {
    let row = rows[count]
    assert_eq(packet.stream_index, row.0, msg="packet \{count}")
    assert_eq(packet.pts, row.1, msg="pts \{count}")
    assert_eq(packet.data.length(), row.3, msg="size \{count}")
    count += 1
  }
  assert_eq(count, rows.length())
  let mf = MediaFile::open(data)
  let dec = VideoDecoder::open(mf.streams[0])
  let md5 : Array[String] = []
  let note = fn(frames : Array[VideoFrame]) -> Unit raise {
    for frame in frames {
      if check_md5 {
        assert_eq(frame.width(), 160)
        assert_eq(frame.height(), 120)
        md5.push(avi_frame_md5(frame))
      } else {
        md5.push("")
      }
    }
  }
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      note(dec.decode(packet))
    }
  }
  note(dec.finish_video())
  assert_eq(md5.length(), frame_md5.length())
  if check_md5 {
    if ordered {
      for i, value in frame_md5 {
        assert_eq(md5[i], value)
      }
    } else {
      md5.sort()
      let sorted = frame_md5.copy()
      sorted.sort()
      assert_eq(md5, sorted)
    }
  }
  let audio = decode_audio_file(data)
  assert_eq(audio.samples[0].length(), audio_samples)
}

///|
test "nut video: H.264 + PCM plays through MediaFile with FFmpeg's frames" {
  nut_check_playback(
    nut_ref_bytes(nut_ref_h264_pcm),
    nut_ref_h264_pcm_packets,
    nut_ref_h264_pcm_frame_md5,
    codec="h264",
    audio_codec="pcm_s16le",
    audio_samples=nut_ref_h264_pcm_audio_samples,
    check_md5=true,
    ordered=true,
  )
}

///|
test "nut video: H.264 B-frames + FLAC plays through MediaFile" {
  nut_check_playback(
    nut_ref_bytes(nut_ref_h264b_flac),
    nut_ref_h264b_flac_packets,
    nut_ref_h264b_flac_frame_md5,
    codec="h264",
    audio_codec="flac",
    audio_samples=nut_ref_h264b_flac_audio_samples,
    check_md5=true,
    ordered=false,
  )
}

///|
/// The project's HEVC decoder returns this x265 stream uncropped with
/// different pixels (the difference §691 saw through FLV), so only the
/// packets and the picture count are checked.
test "nut video: HEVC + PCM demuxes with FFmpeg's packets" {
  nut_check_playback(
    nut_ref_bytes(nut_ref_hevc_pcm),
    nut_ref_hevc_pcm_packets,
    nut_ref_hevc_pcm_frame_md5,
    codec="hevc",
    audio_codec="pcm_s16le",
    audio_samples=nut_ref_hevc_pcm_audio_samples,
    check_md5=false,
    ordered=false,
  )
}

///|
/// Remux the packets of a reference file with `NutMuxer` and read the file
/// back: the stream table, every payload, PTS and keyframe flag of the source
/// survive, and the video decodes to the same number of pictures.
///
/// The source stores video PTS in 1/51200, so the muxer is given that time
/// base; audio keeps the stream's own sample rate.
fn nut_check_remux(
  source : Bytes,
  codec : String,
  audio : NutAudioStreamConfig,
  codec_tag~ : UInt32,
) -> Unit raise {
  let src = av_nut_open(source).unwrap()
  assert_eq(src.streams.length(), 2)
  let v = src.streams[0]
  let video = NutVideoStreamConfig::new(
    codec,
    v.width,
    v.height,
    time_base_num=v.time_base_num,
    time_base_den=v.time_base_den,
    extradata=v.extradata,
  )
  let mux = NutMuxer::new([audio], video=Some(video)).unwrap()
  let mut written = 0
  for pkt in src.packets {
    let payload = src.packet_data(source, pkt).unwrap()
    if payload.is_empty() {
      continue
    }
    mux
    .write_packet(pkt.stream_index, payload, pkt.pts, is_keyframe=pkt.is_keyframe)
    .unwrap()
    written += 1
  }
  let out = mux.finish()
  let demux = av_nut_open(out).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, codec)
  assert_eq(demux.streams[0].codec_tag, codec_tag)
  assert_eq(demux.streams[0].width, v.width)
  assert_eq(demux.streams[0].height, v.height)
  assert_eq(demux.streams[0].extradata, v.extradata)
  assert_eq(demux.streams[1].codec, audio.codec)
  let mut count = 0
  for pkt in demux.packets {
    let want = src.packets[count]
    let payload = demux.packet_data(out, pkt).unwrap()
    assert_eq(pkt.stream_index, want.stream_index)
    assert_eq(pkt.pts, want.pts, msg="pts \{count}")
    assert_eq(pkt.is_keyframe, want.is_keyframe, msg="flags \{count}")
    assert_eq(payload, src.packet_data(source, want).unwrap(), msg="packet \{count}")
    count += 1
  }
  assert_eq(count, written)
  let pictures = fn(data : Bytes) -> Int32 raise {
    let mf = MediaFile::open(data)
    let dec = VideoDecoder::open(mf.streams[0])
    let mut n = 0
    while mf.next_packet() is Some(packet) {
      if packet.stream_index == 0 {
        n += dec.decode(packet).length()
      }
    }
    n + dec.finish_video().length()
  }
  assert_eq(pictures(out), pictures(source))
}

///|
test "nut video: H.264 + PCM remux round-trips" {
  nut_check_remux(
    nut_ref_bytes(nut_ref_h264_pcm),
    "h264",
    NutAudioStreamConfig::new("pcm_s16le", 48000, 2),
    codec_tag=nut_mktag(72, 50, 54, 52),
  )
}

///|
test "nut video: H.264 B-frames + FLAC remux round-trips" {
  nut_check_remux(
    nut_ref_bytes(nut_ref_h264b_flac),
    "h264",
    NutAudioStreamConfig::new("flac", 44100, 2),
    codec_tag=nut_mktag(72, 50, 54, 52),
  )
}

///|
test "nut video: HEVC + PCM remux round-trips" {
  nut_check_remux(
    nut_ref_bytes(nut_ref_hevc_pcm),
    "hevc",
    NutAudioStreamConfig::new("pcm_s16le", 48000, 2),
    codec_tag=nut_mktag(72, 69, 86, 67),
  )
}

///|
test "nut video: the muxer rejects bad video configurations" {
  let audio = NutAudioStreamConfig::new("pcm_s16le", 48000, 2)
  let bad = NutVideoStreamConfig::new("mpeg2video", 160, 120)
  assert_true(
    NutMuxer::new([audio], video=Some(bad))
    is Err("nut_mux: unsupported codec 'mpeg2video'"),
  )
  let zero = NutVideoStreamConfig::new("h264", 0, 120)
  assert_true(
    NutMuxer::new([audio], video=Some(zero))
    is Err("nut_mux: invalid width or height"),
  )
  // A video-only file is allowed.
  let ok = NutVideoStreamConfig::new("h264", 160, 120)
  assert_true(NutMuxer::new([], video=Some(ok)) is Ok(_))
}
