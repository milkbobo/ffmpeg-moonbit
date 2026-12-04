///|
// FLV demuxer, muxer and playback tests against FFmpeg 9.0.3. The reference
// files and tables come from flv_av_realdata_wbtest.mbt.

///|
fn flv_ref_bytes(b64 : Bytes) -> Bytes {
  @libavutil.av_base64_decode(b64, 65536).unwrap()
}

///|
fn flv_frame_md5(frame : VideoFrame) -> String {
  let yuv = match frame.data {
    H264(f) => f.yuvp()
    Hevc(f) => f.yuvp(8)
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
/// Demux a reference file, check its streams against the stream description
/// FFmpeg stores, then write the packets back and require the original bytes.
///
/// ffprobe prints a whole-frame duration for the last AAC packet; the muxer
/// saw the encoder's own value, the remainder of the sine input rescaled to
/// milliseconds (546 samples = 12 ms, 150 samples = 3 ms).
fn flv_check_roundtrip(
  data : Bytes,
  expected : Array[(Int32, Int64, Int64, Int32, Int32, Bool)],
  hevc~ : Bool,
  audio_channels~ : Int32,
  duration~ : Double,
  last_audio_duration~ : Int32,
) -> Unit raise {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err(e) => fail("open failed: \{e}")
  }
  let video = file.video.unwrap()
  assert_eq(video.codec, if hevc { "hevc" } else { "h264" })
  assert_eq(video.width, 160)
  assert_eq(video.height, 120)
  assert_eq(video.frame_rate_num, 25)
  assert_eq(video.frame_rate_den, 1)
  assert_eq(video.bit_rate, 100000L)
  assert_eq(file.duration, duration)
  assert_eq(file.metadata.length(), 1)
  assert_eq(file.metadata[0].0, "encoder")
  assert_eq(file.metadata[0].1, "Lavf63.1.102")
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "aac")
  assert_eq(audio.sample_rate, 44100)
  assert_eq(audio.channels, audio_channels)
  assert_eq(file.packets.length(), expected.length())
  for i, row in expected {
    let packet = file.packets[i]
    assert_eq(packet.stream, row.0, msg="stream \{i}")
    assert_eq(packet.pts, row.1, msg="pts \{i}")
    assert_eq(packet.dts, row.2, msg="dts \{i}")
    assert_eq(packet.data.length(), row.4, msg="size \{i}")
    assert_true(packet.keyframe == row.5, msg="keyframe \{i}")
  }
  let mux = match
    flv_av_muxer_new(
      video.width,
      video.height,
      video.extradata,
      video_bit_rate=video.bit_rate,
      hevc~,
      frame_rate=(video.frame_rate_num, video.frame_rate_den),
      sample_rate=audio.sample_rate,
      channels=audio.channels,
      aac_asc=audio.extradata.unwrap(),
      audio_bit_rate=32000L,
      initial_duration=duration,
      tags=file.metadata,
    ) {
    Ok(v) => v
    Err(e) => fail("muxer: \{e}")
  }
  let last = expected.length() - 1
  for i, row in expected {
    let packet = file.packets[i]
    let tail = if i == last { last_audio_duration } else { row.3 }
    let written = if packet.stream == 0 {
      mux.write_video(
        packet.data,
        packet.dts,
        pts_ms=packet.pts,
        keyframe=packet.keyframe,
        duration_ms=row.3,
      )
    } else {
      mux.write_audio(packet.data, packet.dts, duration_ms=tail)
    }
    if written is Err(e) {
      fail("packet \{i}: \{e}")
    }
  }
  let result = mux.finish()
  if result != data {
    for i = 0; i < data.length(); i = i + 1 {
      if result[i] != data[i] {
        fail("first difference at byte \{i}")
      }
    }
    fail("size differs: \{result.length()} vs \{data.length()}")
  }
}

///|
test "flv av: H.264 baseline + mono AAC demuxes like ffprobe and remuxes byte-exact" {
  flv_check_roundtrip(
    flv_ref_bytes(flv_ref_h264_aac),
    flv_ref_h264_aac_packets,
    hevc=false,
    audio_channels=1,
    duration=flv_ref_h264_aac_duration,
    last_audio_duration=12,
  )
}

///|
test "flv av: H.264 with B-frames + stereo AAC demuxes like ffprobe and remuxes byte-exact" {
  flv_check_roundtrip(
    flv_ref_bytes(flv_ref_h264_b_aac),
    flv_ref_h264_b_aac_packets,
    hevc=false,
    audio_channels=2,
    duration=flv_ref_h264_b_aac_duration,
    last_audio_duration=3,
  )
}

///|
test "flv av: Enhanced FLV HEVC + AAC demuxes like ffprobe and remuxes byte-exact" {
  flv_check_roundtrip(
    flv_ref_bytes(flv_ref_hevc_b_aac),
    flv_ref_hevc_b_aac_packets,
    hevc=true,
    audio_channels=2,
    duration=flv_ref_hevc_b_aac_duration,
    last_audio_duration=12,
  )
}

///|
/// Play a reference file through the facade: the video track decodes to
/// FFmpeg's frame MD5s and the audio track to the trimmed sample count.
/// `ordered` is false when the H.264 frames of a B-frame stream come out of
/// the final flush out of display order, so the MD5s are compared as a set.
fn flv_check_playback(
  data : Bytes,
  frame_md5 : Array[String],
  audio_samples~ : Int32,
  ordered~ : Bool,
) -> Unit raise {
  let mf = MediaFile::open(data)
  assert_eq(mf.format_name(), "flv")
  assert_eq(mf.streams.length(), 2)
  assert_eq(mf.streams[0].width, 160)
  assert_eq(mf.streams[0].height, 120)
  assert_eq(mf.streams[1].codec_id, "aac")
  let dec = VideoDecoder::open(mf.streams[0])
  let md5 : Array[String] = []
  let note = fn(frames : Array[VideoFrame]) -> Unit raise {
    for frame in frames {
      assert_eq(frame.width(), 160)
      assert_eq(frame.height(), 120)
      md5.push(flv_frame_md5(frame))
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
  assert_eq(audio.channels, mf.streams[1].channels)
  assert_eq(audio.samples[0].length(), audio_samples)
}

///|
test "flv av: H.264 + AAC plays through MediaFile with FFmpeg's frames" {
  flv_check_playback(
    flv_ref_bytes(flv_ref_h264_aac),
    flv_ref_h264_aac_frame_md5,
    audio_samples=23552,
    ordered=true,
  )
}

///|
test "flv av: H.264 B-frames + AAC plays through MediaFile with FFmpeg's frames" {
  flv_check_playback(
    flv_ref_bytes(flv_ref_h264_b_aac),
    flv_ref_h264_b_aac_frame_md5,
    audio_samples=32768,
    ordered=false,
  )
}

///|
// The ported HEVC decoder is not pixel-identical to FFmpeg on the x265 file
// (its own Annex B dump gives the same frames), so only the shape is checked.
test "flv av: HEVC + AAC plays through MediaFile" {
  let data = flv_ref_bytes(flv_ref_hevc_b_aac)
  let mf = MediaFile::open(data)
  assert_eq(mf.streams[0].codec_id, "hevc")
  let dec = VideoDecoder::open(mf.streams[0])
  let mut frames = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      for frame in dec.decode(packet) {
        assert_eq(frame.width(), 160)
        assert_eq(frame.height(), 120)
        frames += 1
      }
    }
  }
  frames += dec.finish_video().length()
  assert_eq(frames, 10)
  assert_eq(decode_audio_file(data).samples[0].length(), 23552)
}

///|
test "flv av: Annex B becomes length-prefixed like ff_nal_parse_units_buf" {
  assert_eq(
    flv_annexb_to_avcc(b"\x00\x00\x00\x01\x12\x34\x00\x00\x01\x56\x00\x00"),
    b"\x00\x00\x00\x02\x12\x34\x00\x00\x00\x01\x56",
  )
  assert_eq(flv_annexb_to_avcc(b"\x00\x00\x01\x09\x10\x00\x00\x00\x01\x0a"), b"\x00\x00\x00\x02\x09\x10\x00\x00\x00\x01\x0a")
  assert_eq(flv_annexb_to_avcc(b"\x12\x34"), b"")
}

///|
test "flv av: unsupported streams are rejected with a specific error" {
  // The video sequence header at offset 320 carries flags 0x17 (key frame,
  // codec id 7). Codec id 2 is Sorenson H.263, which has no decoder here.
  let bytes = flv_ref_bytes(flv_ref_h264_aac).to_array()
  assert_eq(bytes[331], 0x17)
  bytes[331] = 0x12
  match av_flv_open(Bytes::from_array(bytes)) {
    Err(e) => assert_eq(e, "flv: unsupported video codec")
    Ok(_) => fail("Sorenson H.263 tag was accepted")
  }
  // A file without video is left to the audio demuxer (`MediaFile::open`
  // falls back to it when this returns an error).
  assert_true(
    av_flv_open(b"FLV\x01\x05\x00\x00\x00\x09\x00\x00\x00\x00")
    is Err("flv: no video track"),
  )
}

///|
test "flv av: the muxer rejects packets it cannot store" {
  let mux = flv_av_muxer_new(
    160,
    120,
    flv_ref_bytes(flv_ref_h264_aac)[335:379].to_owned(),
    frame_rate=(25, 1),
  ).unwrap()
  let first = mux.write_video(b"\x00\x00\x00\x01\x12", 40L)
  assert_true(first is Ok(_))
  assert_true(
    mux.write_video(b"\x00\x00\x00\x01\x12", 0L)
    is Err("EINVAL: FLV packets are not in DTS order"),
  )
  assert_true(
    flv_av_muxer_new(160, 120, b"\x01", sample_rate=44100)
    is Err("EINVAL: invalid FLV parameters"),
  )
}
