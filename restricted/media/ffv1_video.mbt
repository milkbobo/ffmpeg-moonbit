/// FFV1 encode route: Y4M planar pictures in, a Matroska `V_FFV1` track out.
/// The FFV1 encoder and decoder live in `restricted/video_{de,en}code/ffv1`;
/// the container writer is the shared minimal Matroska video writer.

///|
pub(all) struct Ffv1MkvOptions {
  /// FFV1 version 1, 3 (default), or 4.
  version : Int
  /// 0 = Golomb/Rice (default), 1 = default range table, 2 = custom range table.
  ac : Int
  /// Frames between forced keyframes; 1 makes an all-intra stream.
  gop_size : Int
}

///|
/// Split one planar Y4M picture into the FFV1 encoder's sample planes.
fn ffv1_planes_from_picture(
  pix_fmt : String,
  width : Int,
  height : Int,
  picture : Bytes,
) -> Array[FixedArray[Int]] raise {
  let fmt = match @format_shared.av_raw_pix_fmt(pix_fmt) {
    Some(fmt) => fmt
    None => fail("restricted: unknown pixel format \{pix_fmt}")
  }
  let y_size = width * height
  let cw = dec_ceil_rshift(width, fmt.log2_chroma_w.to_int())
  let ch = dec_ceil_rshift(height, fmt.log2_chroma_h.to_int())
  let c_size = cw * ch
  let planes : Array[FixedArray[Int]] = []
  // The Y4M picture layout matches the decoder's packed planes: one
  // `step`-byte sample per pixel, planes one after the other.
  let step = fmt.step.to_int()
  let has_chroma = fmt.planes >= 3
  if pix_fmt == "ya8" {
    // Interleaved y+a pairs.
    let y : FixedArray[Int] = FixedArray::make(y_size, 0)
    let a : FixedArray[Int] = FixedArray::make(y_size, 0)
    for i = 0; i < y_size; i = i + 1 {
      y[i] = picture[2 * i].to_int()
      a[i] = picture[2 * i + 1].to_int()
    }
    planes.push(y)
    planes.push(a)
    return planes
  }
  let read_plane = fn(offset : Int, n : Int) -> FixedArray[Int] {
    let p : FixedArray[Int] = FixedArray::make(n, 0)
    if step == 1 {
      for i = 0; i < n; i = i + 1 {
        p[i] = picture[offset + i].to_int()
      }
    } else {
      for i = 0; i < n; i = i + 1 {
        p[i] = picture[offset + 2 * i].to_int() |
          (picture[offset + 2 * i + 1].to_int() << 8)
      }
    }
    p
  }
  planes.push(read_plane(0, y_size))
  let mut offset = y_size * step
  if has_chroma {
    planes.push(read_plane(offset, c_size))
    offset = offset + c_size * step
    planes.push(read_plane(offset, c_size))
    offset = offset + c_size * step
  }
  if pix_fmt.has_prefix("yuva") {
    planes.push(read_plane(offset, y_size))
  }
  planes
}

///|
/// Encode a Y4M stream into a single-track Matroska document with a `V_FFV1`
/// video track. Version 3 streams carry the FFV1 global header as the track's
/// CodecPrivate; version 1 streams code everything in band.
pub fn ffv1_y4m_to_mkv(
  y4m_data : Bytes,
  options? : Ffv1MkvOptions,
  two_pass? : Bool = false,
) -> Bytes raise {
  let version = match options {
    Some(o) => o.version
    None => 3
  }
  let ac = match options {
    Some(o) => o.ac
    None => 0
  }
  let gop_size = match options {
    Some(o) => o.gop_size
    None => 12
  }
  guard gop_size >= 0 else { fail("restricted: FFV1 GOP size must be nonnegative") }
  let stream = match @format_decode.av_y4m_open(y4m_data) {
    Ok(s) => s
    Err(_) => fail("restricted: Y4M parse failed")
  }
  let w = stream.width.to_int()
  let h = stream.height.to_int()
  guard !stream.frames.is_empty() else { fail("restricted: Y4M stream has no frames") }
  guard stream.frame_rate_num > 0 && stream.frame_rate_den > 0 else {
    fail("restricted: invalid Y4M frame rate")
  }
  let frame_duration_ns = 1000000000L * stream.frame_rate_den.to_int64() /
    stream.frame_rate_num.to_int64()
  let first = @ffv1enc.Ffv1Encoder::new(
    stream.pix_fmt,
    w,
    h,
    version=version,
    ac=ac,
    gop_size=gop_size,
    pass1=two_pass,
  )
  let enc = if two_pass {
    for frame in stream.frames {
      ignore(first.encode_frame(ffv1_y4m_picture(stream.pix_fmt, w, h, frame)))
    }
    @ffv1enc.Ffv1Encoder::new(
      stream.pix_fmt, w, h, version~, ac~, gop_size~,
      stats_in=first.pass_stats().unwrap(),
    )
  } else {
    first
  }
  let events : Array[@format_encode.MkvVideoEvent] = []
  let mut frame_index = 0
  for picture in stream.frames {
    let pkt = enc.encode_frame(ffv1_y4m_picture(stream.pix_fmt, w, h, picture))
    events.push({
      pts_ms: (frame_index.to_int64() * 1000L * stream.frame_rate_den.to_int64()) /
        stream.frame_rate_num.to_int64(),
      data: pkt,
      keyframe: gop_size == 0 || frame_index % gop_size == 0,
    })
    frame_index += 1
  }
  let codec_private = if version > 1 { enc.extradata() } else { Bytes::from_array([]) }
  @format_encode.mkv_video_document(
    "V_FFV1",
    codec_private,
    w,
    h,
    events,
    default_duration_ns=frame_duration_ns.reinterpret_as_uint64(),
  )
}

///|
fn ffv1_y4m_picture(
  pix_fmt : String,
  width : Int,
  height : Int,
  frame : Bytes,
) -> @ffv1enc.Ffv1Picture raise {
  { pix_fmt, width, height, planes: ffv1_planes_from_picture(pix_fmt, width, height, frame) }
}

///|
/// Decode the first native FFV1 video track in a Matroska file.
pub fn ffv1_mkv_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let track = mkv_video_track_info(data, codec_id="V_FFV1")
  guard track.track_number > 0 && track.width > 0 && track.height > 0 else {
    fail("restricted: Matroska file has no valid FFV1 video track")
  }
  let packets = mkv_video_collect_packets(data, track.track_number, 1_000_000)
  guard !packets.is_empty() else { fail("restricted: FFV1 track has no frames") }
  let decoder = if track.codec_private.is_empty() {
    @ffv1dec.Ffv1Decoder::new(track.width, track.height)
  } else {
    @ffv1dec.Ffv1Decoder::new(track.width, track.height, extradata=track.codec_private)
  }
  let frames : Array[Bytes] = []
  let mut pixel_format = ""
  let mut bit_depth = 0
  for packet in packets {
    let decoded = decoder.decode(packet)
    guard decoder.error_count() == 0 && decoded.length() == 1 else {
      fail("restricted: invalid or unsupported FFV1 packet")
    }
    let frame = decoded[0]
    if frames.is_empty() {
      pixel_format = frame.pix_fmt
      bit_depth = frame.bit_depth
    } else {
      guard frame.pix_fmt == pixel_format && frame.bit_depth == bit_depth else {
        fail("restricted: FFV1 stream changes pixel format")
      }
    }
    frames.push(frame.data)
  }
  let info : Json = {
    "format": "matroska,webm",
    "codec": "ffv1",
    "width": track.width,
    "height": track.height,
    "pixel_format": pixel_format,
    "bit_depth": bit_depth,
    "frame_count": frames.length(),
  }
  (info, frames)
}

///|
fn dec_ceil_rshift(v : Int, shift : Int) -> Int {
  (v + (1 << shift) - 1) >> shift
}
