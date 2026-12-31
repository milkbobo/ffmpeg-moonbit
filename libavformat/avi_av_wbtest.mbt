///|
// AVI video tests against FFmpeg 9.0.3. The reference files and tables come
// from avi_av_realdata_wbtest.mbt.

///|
fn avi_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 200000).unwrap()
}

///|
/// Take the video packets of an opened file and compare them with the
/// ffprobe rows of stream 0: size, keyframe flag and order.
fn avi_check_video_packets(
  mf : MediaFile,
  expected : Array[(Int32, Int32, Bool, Int64)],
) -> Array[Bytes] raise {
  let rows = expected.filter(row => row.0 == 0)
  let video : Array[Bytes] = []
  let mut index = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      let row = rows[index]
      assert_eq(packet.data.length(), row.1, msg="video packet \{index}")
      assert_true(packet.keyframe == row.2, msg="keyframe \{index}")
      video.push(packet.data)
      index += 1
    }
  }
  assert_eq(video.length(), rows.length())
  video
}

///|
fn avi_frame_md5(frame : VideoFrame) -> String {
  // MJPEG decodes to planar Y, Cb and Cr already in the yuv420p layout.
  let yuv = match frame.data {
    H264(f) => f.yuvp()
    Raw(f) => f.data
    Mjpeg(f) => Bytes::from_array(
      Array::makei(
        f.planes[0].length() +
        f.planes[1].length() +
        f.planes[2].length(),
        fn(i) {
          if i < f.planes[0].length() {
            f.planes[0][i]
          } else if i < f.planes[0].length() + f.planes[1].length() {
            f.planes[1][i - f.planes[0].length()]
          } else {
            f.planes[2][i - f.planes[0].length() - f.planes[1].length()]
          }
        },
      ),
    )
    _ => abort("unexpected frame")
  }
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, yuv, yuv.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
/// Play a reference file: packets match ffprobe, the video frames match
/// FFmpeg's MD5s and the audio decodes to the trimmed sample count.
///
/// AVI carries no presentation timestamps, so the decoded H.264 frames of a
/// B-frame stream can only be compared as a set.
fn avi_check_playback(
  data : Bytes,
  expected : Array[(Int32, Int32, Bool, Int64)],
  frame_md5 : Array[String],
  codec~ : String,
  audio_samples~ : Int32,
  ordered~ : Bool,
) -> Unit raise {
  let mf = MediaFile::open(data)
  assert_eq(mf.format_name(), "avi")
  assert_eq(mf.streams[0].codec_id, codec)
  assert_eq(mf.streams[0].width, 160)
  assert_eq(mf.streams[0].height, 120)
  ignore(avi_check_video_packets(mf, expected))
  let mf = MediaFile::open(data)
  let dec = VideoDecoder::open(mf.streams[0])
  let md5 : Array[String] = []
  let note = fn(frames : Array[VideoFrame]) -> Unit raise {
    for frame in frames {
      assert_eq(frame.width(), 160)
      assert_eq(frame.height(), 120)
      md5.push(avi_frame_md5(frame))
    }
  }
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      note(dec.decode(packet))
    }
  }
  note(dec.finish_video())
  assert_eq(md5.length(), frame_md5.length())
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
  let audio = decode_audio_file(data)
  assert_eq(audio.samples[0].length(), audio_samples)
}

///|
test "avi video: MJPEG + PCM plays through MediaFile with FFmpeg's frames" {
  avi_check_playback(
    avi_ref_bytes(avi_ref_mjpeg_pcm),
    avi_ref_mjpeg_pcm_packets,
    avi_ref_mjpeg_pcm_frame_md5,
    codec="mjpeg",
    audio_samples=2000,
    ordered=true,
  )
}

///|
test "avi video: H.264 Annex B without extradata plays through MediaFile" {
  avi_check_playback(
    avi_ref_bytes(avi_ref_h264_pcm),
    avi_ref_h264_pcm_packets,
    avi_ref_h264_pcm_frame_md5,
    codec="h264",
    audio_samples=2000,
    ordered=true,
  )
}

///|
test "avi video: H.264 B-frames + MP3 plays through MediaFile" {
  avi_check_playback(
    avi_ref_bytes(avi_ref_h264b_mp3),
    avi_ref_h264b_mp3_packets,
    avi_ref_h264b_mp3_frame_md5,
    codec="h264",
    audio_samples=14976,
    ordered=false,
  )
}

///|
/// Remux the reference packets with `AviMuxer` and read the file back: the
/// stream table, the chunk payloads and the index match the source.
fn avi_check_remux(
  source : Bytes,
  expected : Array[(Int32, Int32, Bool, Int64)],
  video_tag : String,
  audio : AviAudioStreamConfig,
  rate~ : (Int32, Int32),
) -> Unit raise {
  let mf = MediaFile::open(source)
  let video = avi_check_video_packets(mf, expected)
  let src = av_avi_open(source).unwrap()
  let audio_chunks : Array[Bytes] = []
  for packet in src.packets {
    if packet.stream_index == 1 {
      audio_chunks.push(src.packet_data(source, packet).unwrap())
    }
  }
  let cfg = AviVideoStreamConfig::new(avi_mux_tag(video_tag), 160, 120, frame_rate=rate)
  let mux = AviMuxer::new([audio], video=Some(cfg)).unwrap()
  let mut vi = 0
  let mut ai = 0
  for packet in src.packets {
    if packet.stream_index == 0 {
      mux.write_packet(0, video[vi], is_keyframe=packet.is_keyframe).unwrap()
      vi += 1
    } else {
      mux.write_packet(1, audio_chunks[ai]).unwrap()
      ai += 1
    }
  }
  let out = mux.finish()
  let demux = match av_avi_open(out) {
    Ok(v) => v
    Err(e) => fail("open failed: \{e}")
  }
  assert_eq(demux.tracks.length(), 2)
  assert_true(demux.tracks[0].stream_type == Video)
  assert_eq(avi_fourcc_str(demux.tracks[0].codec_tag), video_tag)
  assert_eq(demux.tracks[0].width, 160)
  assert_eq(demux.tracks[0].height, 120)
  assert_eq(demux.tracks[0].scale, rate.0.reinterpret_as_uint())
  assert_eq(demux.tracks[0].rate, rate.1.reinterpret_as_uint())
  assert_eq(demux.tracks[0].nb_frames, video.length().reinterpret_as_uint())
  assert_true(demux.tracks[1].stream_type == Audio)
  assert_eq(demux.packets.length(), src.packets.length())
  let mut count = 0
  for i, packet in demux.packets {
    let want = src.packets[i]
    assert_eq(packet.stream_index, want.stream_index)
    assert_eq(packet.is_keyframe, want.is_keyframe)
    assert_eq(
      demux.packet_data(out, packet).unwrap(),
      src.packet_data(source, want).unwrap(),
      msg="packet \{i}"
    )
    count += 1
  }
  assert_eq(count, video.length() + audio_chunks.length())
  // The remuxed file decodes to the same frames.
  let mf = MediaFile::open(out)
  let dec = VideoDecoder::open(mf.streams[0])
  let mut frames = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      frames += dec.decode(packet).length()
    }
  }
  frames += dec.finish_video().length()
  assert_eq(frames, video.length())
}

///|
test "avi video: MJPEG + PCM remux round-trips" {
  avi_check_remux(
    avi_ref_bytes(avi_ref_mjpeg_pcm),
    avi_ref_mjpeg_pcm_packets,
    "MJPG",
    AviAudioStreamConfig::new("pcm_u8", 8000, 2, bits_per_sample=8),
    rate=(1, 25),
  )
}

///|
test "avi video: H.264 + PCM remux round-trips" {
  avi_check_remux(
    avi_ref_bytes(avi_ref_h264_pcm),
    avi_ref_h264_pcm_packets,
    "H264",
    AviAudioStreamConfig::new("pcm_u8", 8000, 1, bits_per_sample=8),
    rate=(1, 25),
  )
}
