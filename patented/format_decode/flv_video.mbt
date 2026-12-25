// Legacy and Enhanced FLV video tag parsing, moved from libavformat on 2026-12-09.
// FFmpeg n9.0.3 libavformat/flvdec.c, copyright (c) 2003 The FFmpeg Project.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Header of a video tag that carries coded data.
pub struct FlvVideoHead {
  /// "h264", "hevc", "av1", "vp9", "flv1", "flashsv" or "flashsv2".
  codec : String
  /// 0 sequence start, 1 coded frames, 2 sequence end, 3 coded frames without
  /// composition time.
  pkt_type : Int32
  /// Position of the first payload byte.
  pos : Int32
  keyframe : Bool
  /// The composition time offset is present and must be read.
  has_cts : Bool
}

///|
pub fn flv_video_head(
  data : Bytes,
  body : Int32,
  end : Int32,
) -> Result[FlvVideoHead?, String] {
  let flags = data[body].to_int()
  let enhanced = (flags & 0x80) != 0
  let pkt_type = if enhanced { flags & 0x0f } else { 0 }
  let mut pos = body + 1
  if (flags & 0x70) == 0x50 {
    // Video info/command frames carry no coded picture.
    return Ok(None)
  }
  if pkt_type == 7 {
    return Err("flv: ModEx video packets are not supported")
  }
  if pkt_type == 6 {
    return Err("flv: multitrack video is not supported")
  }
  if enhanced {
    if pos + 4 > end {
      return Err("flv: truncated video tag")
    }
    pos += 4
  }
  let fourcc = data[body + 1:body + 5]
  let legacy_id = flags & 0x0f
  let codec = if (enhanced && fourcc == b"avc1") ||
    (!enhanced && legacy_id == 7) {
    "h264"
  } else if (enhanced && fourcc == b"hvc1") || (!enhanced && legacy_id == 12) {
    "hevc"
  } else if enhanced && fourcc == b"av01" {
    "av1"
  } else if enhanced && fourcc == b"vp09" {
    "vp9"
  } else if !enhanced && legacy_id == 2 {
    "flv1"
  } else if !enhanced && legacy_id == 3 {
    "flashsv"
  } else if !enhanced && legacy_id == 6 {
    "flashsv2"
  } else {
    return Err("flv: unsupported video codec")
  }
  let keyframe = (flags & 0x70) == 0x10
  if codec == "flv1" || codec == "flashsv" || codec == "flashsv2" {
    return Ok(Some({ codec, pkt_type: 1, pos: body + 1, keyframe, has_cts: false }))
  }
  let h26x_like = codec == "h264" || codec == "hevc"
  if !enhanced {
    if pos >= end {
      return Err("flv: truncated video tag")
    }
    return Ok(
      Some({
        codec,
        pkt_type: data[pos].to_int(),
        pos: pos + 1,
        keyframe,
        has_cts: h26x_like,
      }),
    )
  }
  Ok(
    Some({
      codec,
      pkt_type,
      pos,
      keyframe,
      has_cts: h26x_like && pkt_type == 1,
    }),
  )
}

///|
/// Legacy H.264/HEVC video tags carry a signed 24-bit composition time offset
/// before every payload, sequence headers included
/// (`flvdec.c: flv_read_packet`). Returns the offset and the payload
/// position after it.
pub fn flv_video_cts(
  data : Bytes,
  pos : Int32,
  end : Int32,
) -> Result[(Int32, Int32), String] {
  if end - pos < 3 {
    return Err("flv: truncated video tag")
  }
  let raw = (data[pos].to_int() << 16) |
    (data[pos + 1].to_int() << 8) |
    data[pos + 2].to_int()
  Ok(((raw << 8) >> 8, pos + 3))
}