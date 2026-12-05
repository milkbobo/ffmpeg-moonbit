///|
/// IVF muxer and demuxer against FFmpeg 9.0.3. The reference files were made with
///   -f lavfi -i testsrc2=size=64x48:rate=2:duration=2.5,format=yuv420p
///   -c:v libaom-av1 -cpu-used 8 -crf 30 -b:v 0 -g 5 -f ivf      (av1)
///   -c:v libvpx-vp9 -cpu-used 8 -crf 30 -b:v 0 -g 5 -f ivf      (vp9)
/// and, with testsrc2=size=161x91:rate=30:duration=0.3 -r 30000/1001, the VP9
/// command again (odd: odd picture size, 30000/1001 time base). Frame MD5s are
/// FFmpeg's `-vf format=yuv420p -f framemd5` of each file.

///|
let ivf_ref_av1_b64 = b"REtJRgAAIABBVjAxQAAwAAIAAAABAAAABQAAAAAAAACgAQAAAAAAAAAAAAASAAoKAAAAAq/3m18gCDKPAxQAJ6AAAILroNtxwP6QTV7mQOTruPx6rczsU8hKUVoQq9E1nDNl864KGVjuMgQySjZSXPdqUXI2Cp4JGm8sBskWq3i93ZQ31oqvc1Z5JE5NRjZh0ybfwAOME/ToI37eB2NFBzCQJ14kT0yL7Sdn86KbOg5rwermAwMXO4PdGz2GwN1eYNprquiKPdzr/OfQ7Hce8lDTNfurr3lbf1v3K9u4WPmFGqKbErPEOBt8EXfmrkobHuly/qq3bkK4QUnxK3WX1EiULa1hf3hvajZ8FBbn4x+GUYAgxEr48Jz4JRbDq/TYSzqK9+kmxzf31+wy0y5cw7fiMUK12m5QxspolYFdj/bMHvtLP5Jf52yluuf8Ipv7pKP/s5u1VA8TIA1qbqo8C/bLpmIoSShrbjCm39RxDhZAgS5P5pxev4+kc9EzBXPt4yI7atAzY8w6DO5BK48LJb707xWFuWcARKMkd8RQLIq6U9bwTMSv+sYzYlj5OHTcxALYOsVsaNXbUTEqwT49tcJ1d9tJSCc8R+jJ6NwAAAABAAAAAAAAABIAMk8hAnAgAAARruAQQQIJLrqAAN05Ubn98RjcJ3LJ1Rh2wjS2QOkBGji8ilRayaBMISsaxBb2jWIuP8JdDX7ZSMmpseRSq6eD17h5MomcQQNwMmIpAXBAABARrEAQQQAJLriAAN1u5UHmRN/j1eDtXtIEg+6T61fIWq/ZKHv1yIRxwxwLFOKpM6caRL4sH9qh1O7U91NlhwL3CSRBaZkVKUKeRkg36Oj+1cTrOoUxD4RQVHoGbDIjMgHhAABAo13AIIIAElwTgADcZZzeQCPcGcOLreV7XbXqbrAFAAAAAgAAAAAAAAASABoBqDAAAAADAAAAAAAAABIAMiwyAyIEwACjXgAgggASAXUA2wLuf/e6Ut5Cons9dK3MdbaHBjrFYcISn860QBUAAAAEAAAAAAAAABIAMhEyBAAImACjXgAgggASAAEAkQ=="

let ivf_ref_vp9_b64 = b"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"

let ivf_ref_odd_b64 = b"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"

let ivf_ref_av1_md5 : Array[String] = ["ae80ef11794ef435414e6abf3d9778f7", "635d33d612ab9a8159d6918a2d27b6ab", "d4e416127e94fabd9fb486f6df90af7a", "a566c50c11be7b91d43cbc5855f633c2", "c6a45c3a86c3cbffd32b3abaecde5b44"]

let ivf_ref_vp9_md5 : Array[String] = ["c4466089b3af0fa88c3c3a49621317ab", "08938c50445c28aea2ea235a0e511422", "b85917b53a6b7b0e8a648eb2064d2611", "d6eb2f1164254763d57d9e853e46cfa4", "0fe1ade7d0dfac4f7ebf11c90822a7de"]

let ivf_ref_odd_md5 : Array[String] = ["d919058360b594300c94e8376bc923ea", "3fb16caaec3a2cc081f015a08532efd5", "61ade5328812ba7d638b6d00972c17fb", "aa75ea0f56ad7c3b87994bf848883772", "7cb65627841636359b5f696b897e286c", "4e9aa2fa3a5f5adc6cfe5eef93779a8a", "137159ad603dac854ef22dda7a356a8a", "eed0ce87df7b1aea153abb545c801898", "fefa6db6e36e824b9eb2b7131344e878"]


///|
fn ivf_ref(name : String) -> Bytes raise {
  let b64 = match name {
    "av1" => ivf_ref_av1_b64
    "vp9" => ivf_ref_vp9_b64
    "odd" => ivf_ref_odd_b64
    _ => fail("no such reference: \{name}")
  }
  @libavutil.av_base64_decode(b64, 65536).unwrap()
}

///|
fn ivf_frame_md5(frame : VideoFrame) -> String {
  let yuv = frame.yuv_bytes()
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
fn ivf_ref_md5(name : String) -> Array[String] {
  match name {
    "av1" => ivf_ref_av1_md5
    "vp9" => ivf_ref_vp9_md5
    _ => ivf_ref_odd_md5
  }
}

///|
/// The frames of a reference file, as (payload, pts) in file order.
fn ivf_ref_frames(data : Bytes) -> Array[(Bytes, Int64)] {
  let demux = av_ivf_open(data).unwrap()
  let frames : Array[(Bytes, Int64)] = []
  for p in demux.packets {
    frames.push((p.data, p.pts))
  }
  frames
}

///|
/// Mux the reference frames and compare with the reference file itself.
fn ivf_check_mux(
  name : String,
  codec : String,
  width : Int32,
  height : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
) -> Unit raise {
  let data = ivf_ref(name)
  let mux = ivf_muxer_new(
    codec,
    width,
    height,
    time_base_num~,
    time_base_den~,
  )
  .unwrap()
  for frame in ivf_ref_frames(data) {
    mux.write_packet(frame.0, pts=frame.1).unwrap()
  }
  assert_eq(mux.finish(), data)
}

///|
test "ivf: muxed AV1 file equals FFmpeg's" {
  ivf_check_mux("av1", "av1", 64, 48, 1, 2)
}

///|
test "ivf: muxed AV1 file adds the temporal delimiter like FFmpeg's filter" {
  let data = ivf_ref("av1")
  let mux = ivf_muxer_new("av1", 64, 48, time_base_num=1, time_base_den=2)
    .unwrap()
  for frame in ivf_ref_frames(data) {
    // every reference frame starts with the temporal delimiter OBU
    assert_eq(frame.0[0], b'\x12')
    mux.write_packet(frame.0[2:].to_owned(), pts=frame.1).unwrap()
  }
  assert_eq(mux.finish(), data)
}

///|
test "ivf: muxed VP9 files equal FFmpeg's" {
  ivf_check_mux("vp9", "vp9", 64, 48, 1, 2)
  ivf_check_mux("odd", "vp9", 160, 90, 1001, 30000)
}

///|
test "ivf: muxer rejects unsupported input" {
  assert_true(ivf_muxer_new("h264", 64, 48) is Err(_))
  assert_true(ivf_muxer_new("vp9", 0, 48) is Err(_))
  assert_true(ivf_muxer_new("vp9", 64, 48, time_base_den=0) is Err(_))
  let mux = ivf_muxer_new("vp9", 64, 48).unwrap()
  assert_true(mux.write_packet(b"", pts=0L) is Err(_))
  // the frame count of the header is the number of frames written
  let two = ivf_muxer_new("vp8", 64, 48, time_base_num=1, time_base_den=25)
    .unwrap()
  two.write_packet(b"\x82\x49\x83\x42\x00", pts=0L).unwrap()
  two.write_packet(b"\x82\x49\x83\x42\x01", pts=1L).unwrap()
  let bytes = two.finish()
  assert_eq(bytes.length(), 32 + 2 * (12 + 5))
  assert_eq(bytes[8:12], b"VP80")
  // time base 1/25, then the frame count
  assert_eq(bytes[16:24], b"\x19\x00\x00\x00\x01\x00\x00\x00")
  assert_eq(bytes[24:28], b"\x02\x00\x00\x00")
}

///|
/// Demux a reference file and play it through `MediaFile`.
fn ivf_check_playback(
  name : String,
  codec : String,
  width : Int32,
  height : Int32,
  rate : Double,
  frames : Int32,
) -> Unit raise {
  let data = ivf_ref(name)
  assert_eq(av_ivf_probe(data), probe_score_max - 2)
  assert_eq(av_ivf_probe(data[4:].to_owned()), 0)
  let demux = av_ivf_open(data).unwrap()
  assert_eq(demux.fourcc, if codec == "av1" { "AV01" } else { "VP90" })
  assert_eq(demux.codec, codec)
  assert_eq(demux.width, width)
  assert_eq(demux.height, height)
  assert_eq(demux.frame_count, frames)
  assert_eq(demux.packets.length(), frames)
  assert_eq(demux.duration_seconds(), Some(frames.to_double() / rate))
  let mut keyframes = 0
  // running position of the frame being checked in the file
  let mut start = 32
  for i, p in demux.packets {
    assert_eq(p.pts, i.to_int64())
    assert_eq(p.data.length() > 0, true)
    // the frame header: size, then the 64-bit PTS
    let size = data[start].to_int() |
      (data[start + 1].to_int() << 8) |
      (data[start + 2].to_int() << 16) |
      (data[start + 3].to_int() << 24)
    assert_eq(p.data, data[start + 12:start + 12 + size].to_owned())
    start = start + 12 + size
    if ivf_is_keyframe(p.data, codec) {
      assert_eq(i % 5, 0)
      keyframes = keyframes + 1
    }
  }
  assert_eq(keyframes, (frames + 4) / 5)
  assert_true(av_ivf_open(data[0:data.length() - 3].to_owned()) is Err(_))
  assert_true(av_ivf_open(b"DKIF") is Err(_))
  let mf = MediaFile::open(data)
  assert_eq(mf.format_name, "ivf")
  assert_eq(mf.streams.length(), 1)
  assert_true(mf.streams[0].media_type == Video)
  assert_eq(mf.streams[0].codec_id, codec)
  assert_eq(mf.streams[0].width, width)
  assert_eq(mf.streams[0].height, height)
  assert_eq(MediaFile::open(data).duration_seconds(), Some(frames.to_double() / rate))
  let dec = VideoDecoder::open(mf.streams[0])
  let md5 : Array[String] = []
  while mf.next_packet() is Some(packet) {
    assert_eq(packet.stream_index, 0)
    for frame in dec.decode(packet) {
      assert_eq(frame.width(), width)
      assert_eq(frame.height(), height)
      md5.push(ivf_frame_md5(frame))
    }
  }
  for frame in dec.finish_video() {
    md5.push(ivf_frame_md5(frame))
  }
  assert_eq(md5, ivf_ref_md5(name))
}

///|
test "ivf: FFmpeg's AV1 file demuxes and plays to FFmpeg's frames" {
  ivf_check_playback("av1", "av1", 64, 48, 2.0, 5)
}

///|
test "ivf: FFmpeg's VP9 files demux and play to FFmpeg's frames" {
  ivf_check_playback("vp9", "vp9", 64, 48, 2.0, 5)
  ivf_check_playback("odd", "vp9", 160, 90, 30000.0 / 1001.0, 9)
}
