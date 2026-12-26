///|
/// Raw MPEG-4 Part 2 Visual elementary stream (`.m4v`) decoder wiring for
/// the restricted package: splits the stream at packet-boundary start codes,
/// keeps the preceding VOS/VOL headers in the first packet, and feeds each
/// packet to the restricted MPEG-4 decoder (Simple/Advanced Simple 8-bit
/// 4:2:0 including quarter-pel and GMC sprites, plus Studio 10-bit 4:2:2
/// and 4:4:4 DCT and DPCM profiles).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mpeg4_is_vop_start(data : Bytes, i : Int) -> Bool {
  i + 4 <= data.length() &&
  data[i].to_int() == 0 &&
  data[i + 1].to_int() == 0 &&
  data[i + 2].to_int() == 1 &&
  data[i + 3].to_int() == 0xB6
}

///|
/// First 00 00 01 start code at or after `from` (-1 when none).
fn mpeg4_find_start_code(data : Bytes, from : Int) -> Int {
  let mut i = if from < 0 { 0 } else { from }
  while i + 3 <= data.length() {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      return i
    }
    i += 1
  }
  -1
}

///|
/// First VOP (00 00 01 B6) start code at or after `from` (-1 when none).
fn mpeg4_find_vop(data : Bytes, from : Int) -> Int {
  let mut i = if from < 0 { 0 } else { from }
  while i + 4 <= data.length() {
    if mpeg4_is_vop_start(data, i) {
      return i
    }
    i += 1
  }
  -1
}

///|
/// Split a raw MPEG-4 Part 2 stream into packet ranges like FFmpeg's
/// parser: a frame starts at the first start code after the previous VOP,
/// so VOS/VOL/user-data/GOP headers repeated before a VOP stay attached
/// to that VOP's packet.
fn mpeg4_packet_ranges(data : Bytes) -> Array[(Int, Int)] raise {
  let first_vop = mpeg4_find_vop(data, 0)
  guard first_vop >= 0 else {
    fail("restricted: MPEG-4 stream has no VOP start code")
  }
  let starts : Array[Int] = [0]
  let mut scan_from = first_vop + 4
  while scan_from < data.length() {
    let next_sc = mpeg4_find_packet_boundary(data, scan_from)
    if next_sc < 0 {
      break
    }
    starts.push(next_sc)
    scan_from = next_sc + 4
  }
  let ranges : Array[(Int, Int)] = []
  for k in 0..<starts.length() {
    let start = starts[k]
    let end = if k + 1 < starts.length() {
      starts[k + 1]
    } else {
      data.length()
    }
    guard start < end else {
      fail("restricted: malformed MPEG-4 packet boundaries")
    }
    ranges.push((start, end))
  }
  ranges
}

///|
/// Like FFmpeg's MPEG-4 video parser, slice start codes (0x1B7) and
/// extension start codes (0x1B8) inside a VOP do not start a new packet.
fn mpeg4_find_packet_boundary(data : Bytes, from : Int) -> Int {
  let mut i = if from < 0 { 0 } else { from }
  while i + 3 < data.length() {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      let code = data[i + 3].to_int()
      if code != 0xB7 && code != 0xB8 {
        return i
      }
    }
    i += 1
  }
  -1
}

///|
/// Decode every frame of a raw MPEG-4 Part 2 elementary stream (`.m4v`)
/// in one pass. Returns the summary (`format`, `codec`, `width`, `height`,
/// `pixel_format`, `frame_count`) and packed planar frames (`yuv420p`,
/// or 16-bit little-endian planar `yuv422p10le`/`yuv444p10le` for Studio).
///
/// Packets are split like FFmpeg's MPEG-4 video parser: a frame starts at
/// the first start code after the previous VOP, so VOS/VOL/user-data/GOP
/// headers repeated before a VOP stay attached to that VOP's packet.
pub fn mpeg4_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let ranges = mpeg4_packet_ranges(data)
  let decoder = @mpeg4.Mpeg4Decoder::new()
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""

  fn mpeg4_append(
    decoded : Array[@mpeg4.Mpeg4Frame],
    frames : Array[Bytes],
    width : Int32,
    height : Int32,
    pix_fmt : String,
  ) -> (Int32, Int32, String) raise {
    let mut w = width
    let mut h = height
    let mut fmt = pix_fmt
    for frame in decoded {
      if frames.is_empty() {
        w = frame.width
        h = frame.height
        fmt = frame.pix_fmt
      } else {
        guard frame.width == w && frame.height == h else {
          fail("restricted: MPEG-4 stream changes dimensions")
        }
      }
      frames.push(frame.data)
    }
    (w, h, fmt)
  }

  for range in ranges {
    let (start, end) = range
    let packet = data[start:end].to_owned()
    let decoded = decoder.decode(packet)
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MPEG-4 decoding produced \{decoder.error_count()} errors",
      )
    }
    let (w, h, fmt) = mpeg4_append(decoded, frames, width, height, pix_fmt)
    width = w
    height = h
    pix_fmt = fmt
  }
  let flushed = decoder.flush()
  guard decoder.error_count() == 0 else {
    fail(
      "restricted: MPEG-4 decoding produced \{decoder.error_count()} errors",
    )
  }
  let (w, h, fmt) = mpeg4_append(flushed, frames, width, height, pix_fmt)
  width = w
  height = h
  pix_fmt = fmt
  guard !frames.is_empty() else {
    fail("restricted: MPEG-4 stream has no decoded frames")
  }
  let info : Json = {
    "format": "m4v",
    "codec": "mpeg4",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "frame_count": frames.length(),
  }
  (info, frames)
}

///|
/// Wrap a raw MPEG-4 Part 2 elementary stream (`.m4v`) in a Matroska
/// document with one `V_MPEG4/ISO/ASP` video track, copying the VOP
/// packets in decode order with VOP header timestamps in milliseconds.
/// The VOS/VOL headers before the first VOP become the track CodecPrivate.
pub fn mpeg4_to_mkv(data : Bytes) -> Bytes raise {
  let first_vop = mpeg4_find_vop(data, 0)
  guard first_vop > 0 else {
    fail("restricted: MPEG-4 stream has no header before VOP")
  }
  let ranges = mpeg4_packet_ranges(data)
  let decoder = @mpeg4.Mpeg4Decoder::new()
  let (width, height, res, period) = decoder.probe_stream(data)
  guard width > 0 && height > 0 && res > 0 && period > 0 else {
    fail("restricted: MPEG-4 stream header is invalid or has no frame rate")
  }
  let events : Array[@format_encode.MkvVideoEvent] = []
  let mut max_pts = 0L
  let mut pending : Array[Byte] = []
  for range in ranges {
    let (start, end) = range
    let packet = data[start:end].to_owned()
    let vop = mpeg4_find_vop(packet, 0)
    if vop < 0 {
      // VOS/VOL/user-data/GOP packets between VOPs belong to the next VOP.
      for b in packet {
        pending.push(b)
      }
      continue
    }
    let merged : Array[Byte] = []
    for b in pending {
      merged.push(b)
    }
    pending = []
    for i in 0..<packet.length() {
      merged.push(packet[i])
    }
    let packet : Bytes = Bytes::from_array(merged)
    let (time, pict_type) = decoder.read_vop_timing(packet)
    guard time >= 0L && pict_type >= 1 && pict_type <= 4 else {
      fail("restricted: invalid MPEG-4 VOP header")
    }
    let pts_ms = time * 1000L / res.to_int64()
    if pts_ms > max_pts {
      max_pts = pts_ms
    }
    events.push({ pts_ms, data: packet, keyframe: pict_type == 1 })
  }
  guard !events.is_empty() else {
    fail("restricted: MPEG-4 stream has no VOPs")
  }
  let frame_ns = period.to_int64() * 1000000000L / res.to_int64()
  let frame_ms = (period.to_int64() * 1000L + res.to_int64() - 1L) /
    res.to_int64()
  let duration_ms = (max_pts + frame_ms).to_double()
  let private = data[:first_vop].to_owned()
  @format_encode.mkv_video_document(
    "V_MPEG4/ISO/ASP",
    private,
    width,
    height,
    events,
    default_duration_ns=frame_ns.reinterpret_as_uint64(),
    duration_ms~,
  )
}

///|
/// Decode every frame of the first MPEG-4 Part 2, MJPEG or PNG video track
/// of a Matroska/WebM file in one pass. Blocks are fed in decode order to
/// the restricted decoder; the MPEG-4 track CodecPrivate is carried in the
/// first block or before it, matching FFmpeg's Matroska muxer.
pub fn mkv_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let track = mkv_video_track_info(data)
  let is_mpeg4 = track.codec_id.has_prefix("V_MPEG4/ISO/")
  let is_mjpeg = track.codec_id == "V_MJPEG"
  let is_png = mkv_video_is_png(track)
  guard (is_mpeg4 || is_mjpeg || is_png) && track.track_number > 0 else {
    fail("restricted: Matroska file has no supported video track")
  }
  let packets = mkv_video_collect_packets(data, track.track_number, 1_000_000)
  guard !packets.is_empty() else {
    fail("restricted: Matroska video track has no frames")
  }
  if is_mjpeg {
    let decoder = @image.MjpegDecoder::new()
    let frames : Array[Bytes] = []
    let mut width : Int32 = 0
    let mut height : Int32 = 0
    let mut pix_fmt = ""
    for packet in packets {
      let image = require(decoder.decode(packet))
      if frames.is_empty() {
        width = image.width
        height = image.height
        pix_fmt = image.pix_fmt
      } else {
        guard image.width == width && image.height == height else {
          fail("restricted: Matroska MJPEG stream changes dimensions")
        }
        guard image.pix_fmt == pix_fmt else {
          fail("restricted: Matroska MJPEG stream changes pixel format")
        }
      }
      let bytes : Array[Byte] = []
      for plane in image.planes {
        bytes.append(plane.to_array())
      }
      frames.push(Bytes::from_array(bytes))
    }
    guard !frames.is_empty() else {
      fail("restricted: Matroska MJPEG stream has no decoded frames")
    }
    let info : Json = {
      "format": "matroska,webm",
      "codec": "mjpeg",
      "width": width,
      "height": height,
      "pixel_format": pix_fmt,
      "frame_count": frames.length(),
    }
    return (info, frames)
  }
  if is_png {
    let frames : Array[Bytes] = []
    let mut width = 0
    let mut height = 0
    let mut pix_fmt = ""
    for packet in packets {
      let (frame_info, pixels) = decode(packet)
      guard frame_info is {
        "width": Number(fw, ..),
        "height": Number(fh, ..),
        "pixel_format": String(fpf),
        ..
      } else {
        fail("restricted: Matroska PNG frame has no image info")
      }
      let w = fw.to_int()
      let h = fh.to_int()
      if frames.is_empty() {
        width = w
        height = h
        pix_fmt = fpf
      } else {
        guard w == width && h == height else {
          fail("restricted: Matroska PNG stream changes dimensions")
        }
        guard fpf == pix_fmt else {
          fail("restricted: Matroska PNG stream changes pixel format")
        }
      }
      frames.push(pixels.to_owned())
    }
    guard !frames.is_empty() else {
      fail("restricted: Matroska PNG stream has no decoded frames")
    }
    let info : Json = {
      "format": "matroska,webm",
      "codec": "png",
      "width": width,
      "height": height,
      "pixel_format": pix_fmt,
      "frame_count": frames.length(),
    }
    return (info, frames)
  }
  let decoder = @mpeg4.Mpeg4Decoder::new()
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""
  for packet in packets {
    let decoded = decoder.decode(packet)
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: Matroska MPEG-4 decoding produced \{decoder.error_count()} errors",
      )
    }
    for frame in decoded {
      if frames.is_empty() {
        width = frame.width
        height = frame.height
        pix_fmt = frame.pix_fmt
      } else {
        guard frame.width == width && frame.height == height else {
          fail("restricted: Matroska MPEG-4 stream changes dimensions")
        }
      }
      frames.push(frame.data)
    }
  }
  let flushed = decoder.flush()
  guard decoder.error_count() == 0 else {
    fail(
      "restricted: Matroska MPEG-4 decoding produced \{decoder.error_count()} errors",
    )
  }
  for frame in flushed {
    if frames.is_empty() {
      width = frame.width
      height = frame.height
      pix_fmt = frame.pix_fmt
    } else {
      guard frame.width == width && frame.height == height else {
        fail("restricted: Matroska MPEG-4 stream changes dimensions")
      }
    }
    frames.push(frame.data)
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska MPEG-4 stream has no decoded frames")
  }
  let info : Json = {
    "format": "matroska,webm",
    "codec": "mpeg4",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "frame_count": frames.length(),
  }
  (info, frames)
}

///|
/// True when the packet starts with a VOL header (0x20..0x2F) before any
/// VOP (0xB6) or GOP (0xB3) start code.
fn mkv_m4v_starts_with_headers(packet : Bytes) -> Bool {
  let mut i = 0
  while i + 4 <= packet.length() {
    if packet[i].to_int() == 0 && packet[i + 1].to_int() == 0 &&
      packet[i + 2].to_int() == 1 {
      let code = packet[i + 3].to_int()
      if code >= 0x20 && code <= 0x2F {
        return true
      }
      if code == 0xB6 || code == 0xB3 {
        return false
      }
      i += 4
      continue
    }
    i += 1
  }
  false
}

///|
/// Extract the first MPEG-4 Part 2 video track of a Matroska/WebM file into
/// a raw `.m4v` elementary stream. Packets are concatenated in decode order;
/// the track CodecPrivate (VOS/VOL headers) is prepended when the first
/// block does not already carry a VOL header.
pub fn mkv_to_m4v(data : Bytes) -> Bytes raise {
  let track = mkv_video_track_info(data)
  guard track.codec_id.has_prefix("V_MPEG4/ISO/") && track.track_number > 0 else {
    fail("restricted: Matroska file has no MPEG-4 video track")
  }
  let packets = mkv_video_collect_packets(data, track.track_number, 1_000_000)
  guard !packets.is_empty() else {
    fail("restricted: Matroska MPEG-4 track has no frames")
  }
  let out : Array[Byte] = []
  if !mkv_m4v_starts_with_headers(packets[0]) {
    guard track.codec_private.length() > 0 else {
      fail("restricted: Matroska MPEG-4 track has no VOL header")
    }
    for b in track.codec_private {
      out.push(b)
    }
  }
  for packet in packets {
    for b in packet {
      out.push(b)
    }
  }
  let bytes = Bytes::from_array(out)
  let _ranges = mpeg4_packet_ranges(bytes)
  bytes
}



///|
/// Extract the first PNG still-image video track (`V_MS/VFW/FOURCC` with
/// MPNG) of a Matroska/WebM file as a concatenated PNG stream; every block
/// must start with the PNG signature.
pub fn mkv_to_png(data : Bytes) -> Bytes raise {
  let track = mkv_video_track_info(data)
  guard mkv_video_is_png(track) && track.track_number > 0 else {
    fail("restricted: Matroska file has no PNG video track")
  }
  let packets = mkv_video_collect_packets(data, track.track_number, 1_000_000)
  guard !packets.is_empty() else {
    fail("restricted: Matroska PNG track has no frames")
  }
  let out : Array[Byte] = []
  for packet in packets {
    guard packet.length() >= 8 &&
      packet[0:8] == b"\x89PNG\r\n\x1a\n"[:] else {
      fail("restricted: Matroska PNG block is not a PNG picture")
    }
    for b in packet {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
/// Wrap a concatenated PNG image stream in a Matroska document with one
/// `V_MS/VFW/FOURCC` MPNG video track, splitting pictures like the image2
/// parser and spacing them `frame_duration_ms` apart. Dimensions come from
/// decoding the first PNG.
pub fn png_to_mkv(data : Bytes, frame_duration_ms : Int32) -> Bytes raise {
  guard frame_duration_ms > 0 else {
    fail("restricted: PNG frame duration must be positive")
  }
  let frames = require(@format_decode.av_image2_split(data, "png"))
  guard !frames.is_empty() else {
    fail("restricted: PNG stream has no frames")
  }
  let (info, _pixels) = decode(frames[0])
  guard info is {
    "width": Number(w, ..),
    "height": Number(h, ..),
    ..
  } else {
    fail("restricted: PNG stream header is invalid")
  }
  let packed : Array[Byte] = []
  for frame in frames {
    let n = frame.length()
    packed.push((n & 0xff).to_byte())
    packed.push(((n >> 8) & 0xff).to_byte())
    packed.push(((n >> 16) & 0xff).to_byte())
    packed.push(((n >> 24) & 0xff).to_byte())
    for b in frame {
      packed.push(b)
    }
  }
  images_to_mkv(
    "png",
    w.to_int(),
    h.to_int(),
    Bytes::from_array(packed),
    frame_duration_ms.to_int(),
  )
}
