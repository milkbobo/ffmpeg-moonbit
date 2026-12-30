///|
/// Legacy video decoders wired to frames: H.263 and H.261. Each takes a raw
/// codec elementary stream (FFmpeg writes compatible streams with
/// `-c:v h263 -f rawvideo out.h263` and `-c:v h261 out.h261`) and returns one
/// decoded frame as planar pixels plus a JSON descriptor. The stream is split
/// per picture with the same start-code tests FFmpeg's parsers use, and the
/// stateful decoders are fed one picture at a time; all frames up to the
/// requested index are decoded on every call.
///
/// Ogg Theora frames are decoded by `decode_ogg_theora_frame`; raw DV, FLV1,
/// raw MPEG-4 Part 2 (.m4v), Beam Software SIFF VBV1, LXF DV/MJPEG and
/// Westwood VQA live in `dv_video.mbt`, `flv_video.mbt`, `mpeg4_video.mbt`,
/// `siff_video.mbt`, `lxf_video.mbt` and `wsvqa_video.mbt` (MPEG-4 quarter-pel,
/// 1/3-point GMC and Studio profile DPCM are decoded by the restricted decoder).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn video_pict_type_name(pict_type : Int32) -> String {
  match pict_type {
    1 => "I"
    2 => "P"
    3 => "B"
    4 => "S"
    5 => "SI"
    6 => "SP"
    7 => "N"
    _ => "unknown"
  }
}

///|
/// Split a raw ES at three-byte picture start codes accepted by `is_psc`.
/// Data before the first marker is dropped.
fn video_split_pictures(
  data : Bytes,
  is_psc : (Int32, Int32, Int32) -> Bool,
) -> Array[Bytes] {
  let cuts : Array[Int] = []
  let mut i = 0
  while i + 3 <= data.length() {
    if is_psc(data[i].to_int(), data[i + 1].to_int(), data[i + 2].to_int()) {
      cuts.push(i)
      i += 3
    } else {
      i += 1
    }
  }
  let pics : Array[Bytes] = []
  for k in 0..<cuts.length() {
    let end = if k + 1 < cuts.length() { cuts[k + 1] } else { data.length() }
    pics.push(data[cuts[k]:end].to_owned())
  }
  pics
}

///|
/// Decode one H.263 frame from a raw H.263 bitstream (22-bit picture start
/// codes `00 00 80`, as written by FFmpeg's h263 encoder). The info reports
/// `picture_type` (I/P), `keyframe`, `droppable` and the total frame count.
/// Inter frames reference earlier pictures, so frames before `index` are
/// decoded first.
pub fn h263_decode_frame(data : Bytes, index : Int) -> (Json, Bytes) raise {
  guard index >= 0 else { fail("restricted: frame index must be nonnegative") }
  let frames = h263_decode_all(data)
  guard index < frames.length() else {
    fail(
      "restricted: H.263 frame index \{index} beyond \{frames.length()} frames",
    )
  }
  let frame = frames[index]
  let info : Json = {
    "format": "h263",
    "width": frame.width,
    "height": frame.height,
    "pixel_format": frame.pix_fmt,
    "picture_type": video_pict_type_name(frame.pict_type),
    "keyframe": frame.keyframe,
    "droppable": frame.droppable,
    "frame_index": index,
    "frame_count": frames.length(),
  }
  (info, frame.data)
}

///|
fn h263_decode_all(data : Bytes) -> Array[@h263.H263Frame] raise {
  let decoder = @h263.H263Decoder::new()
  let frames : Array[@h263.H263Frame] = []
  for pic in video_split_pictures(data, (a, b, c) => a == 0 && b == 0 && c == 0x80) {
    frames.append(decoder.decode(pic))
    guard decoder.error_count() == 0 else {
      fail("restricted: H.263 decoding produced \{decoder.error_count()} errors")
    }
  }
  frames.append(decoder.flush())
  frames
}

///|
/// Decode every frame of a raw H.263 elementary stream in one pass. Returns
/// the summary (`format`, `width`, `height`, `pixel_format`, `frame_count`)
/// and the packed planar frames.
pub fn h263_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let frames = h263_decode_all(data)
  guard !frames.is_empty() else {
    fail("restricted: H.263 stream has no frames")
  }
  let first = frames[0]
  let out : Array[Bytes] = []
  for frame in frames {
    out.push(frame.data)
  }
  let info : Json = {
    "format": "h263",
    "width": first.width,
    "height": first.height,
    "pixel_format": first.pix_fmt,
    "frame_count": frames.length(),
  }
  (info, out)
}

///|
/// Decode one H.261 frame from a raw H.261 bitstream. The 20-bit picture
/// start code appears byte-aligned as `00 01 0X` (group block start codes are
/// `00 01 GX` with a nonzero top nibble in this encoder's output); group
/// headers stay inside their picture slice. QCIF and CIF sizes only.
pub fn h261_decode_frame(data : Bytes, index : Int) -> (Json, Bytes) raise {
  guard index >= 0 else { fail("restricted: frame index must be nonnegative") }
  let frames = h261_decode_all(data)
  guard index < frames.length() else {
    fail("restricted: H.261 frame index \{index} beyond \{frames.length()} frames")
  }
  let frame = frames[index]
  let info : Json = {
    "format": "h261",
    "width": frame.width,
    "height": frame.height,
    "pixel_format": frame.pix_fmt,
    "picture_type": video_pict_type_name(frame.pict_type),
    "keyframe": frame.keyframe,
    "frame_index": index,
    "frame_count": frames.length(),
  }
  (info, frame.data)
}

///|
fn h261_decode_all(data : Bytes) -> Array[@h261.H261Frame] raise {
  let decoder = @h261.H261Decoder::new()
  let frames : Array[@h261.H261Frame] = []
  for pic in video_split_pictures(data, (a, b, c) => a == 0 && b == 1 && (c & 0xF0) == 0x00) {
    frames.append(decoder.decode(pic))
    guard decoder.error_count() == 0 else {
      fail("restricted: H.261 decoding produced \{decoder.error_count()} errors")
    }
  }
  frames.append(decoder.flush())
  frames
}

///|
/// Encode packed 8-bit yuv420p frames as raw H.261 pictures (QCIF 176x144 or
/// CIF 352x288). `qscale` is the 1..=31 GQUANT value. `gop` (default 1)
/// selects the I-picture interval. Optional motion search selects integer-pixel
/// prediction for P pictures; `loop_filter` filters their predictions and
/// `skip_unchanged` omits macroblocks that reconstruct as their previous reference.
/// A positive `bitrate` enables approximate frame-level control; `fps` and
/// `fps_den` specify the input frame rate used for temporal references.
/// Returns the
/// summary (`format`, `width`, `height`, `pixel_format`, `picture_type`,
/// `frame_count`, `qscale`, `gop`) and the concatenated elementary-stream
/// packets.
pub fn h261_encode_frames(
  width : Int,
  height : Int,
  qscale : Int,
  data : Bytes,
  gop~ : Int = 1,
  motion_search~ : Bool = false,
  motion_range~ : Int = 4,
  loop_filter~ : Bool = false,
  skip_unchanged~ : Bool = false,
  bitrate~ : Int = 0,
  fps~ : Int = 30,
  fps_den~ : Int = 1,
) -> (Json, Bytes) raise {
  let enc = @h261enc.H261Encoder::new(width, height)
  enc.set_quantiser_scale(qscale)
  enc.set_gop_size(gop)
  enc.set_motion_search(motion_search)
  enc.set_motion_range(motion_range)
  enc.set_loop_filter(loop_filter)
  enc.set_skip_unchanged(skip_unchanged)
  if bitrate != 0 { enc.set_bitrate_ratio(bitrate, fps, fps_den) } else { enc.set_frame_rate_ratio(fps, fps_den) }
  let ysize = width * height
  let csize = (width / 2) * (height / 2)
  let fsize = ysize + csize * 2
  guard data.length() > 0 && data.length() % fsize == 0 else {
    fail("restricted: H.261 encoder input is not a whole number of yuv420p frames")
  }
  let packed : Array[Byte] = []
  let nframes = data.length() / fsize
  for f in 0..<nframes {
    let off = f * fsize
    let y = data[off:off + ysize].to_owned()
    let u = data[off + ysize:off + ysize + csize].to_owned()
    let v = data[off + ysize + csize:off + fsize].to_owned()
    let packet = enc.encode_frame(y, u, v)
    for b in packet {
      packed.push(b)
    }
  }
  let info : Json = {
    "format": "h261",
    "width": width,
    "height": height,
    "pixel_format": "yuv420p",
    "picture_type": if gop == 1 { "I" } else { "I/P" },
    "frame_count": nframes,
    "qscale": qscale,
    "gop": gop,
  }
  (info, Bytes::from_array(packed))
}

///|
/// Decode every frame of a raw H.261 elementary stream in one pass. Returns
/// the summary (`format`, `width`, `height`, `pixel_format`, `frame_count`)
/// and the packed planar frames.
pub fn h261_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let frames = h261_decode_all(data)
  guard !frames.is_empty() else {
    fail("restricted: H.261 stream has no frames")
  }
  let first = frames[0]
  let out : Array[Bytes] = []
  for frame in frames {
    out.push(frame.data)
  }
  let info : Json = {
    "format": "h261",
    "width": first.width,
    "height": first.height,
    "pixel_format": first.pix_fmt,
    "frame_count": frames.length(),
  }
  (info, out)
}
