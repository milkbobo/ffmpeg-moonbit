///|
/// Raw video container helpers: Y4M (`yuv4mpegpipe`) holds planar pictures,
/// IVF (`ivf`) holds coded packets, image2pipe streams split concatenated
/// PNG/MJPEG/DPX pictures, and Ogg/Theora logical streams can be remuxed
/// through the restricted Ogg/Theora writer. These functions work at the
/// container level only: no pixel format conversion and no codec decoding
/// happens (and no codec encoding for Theora).

///|
/// Decode a YUV4MPEG2 stream into metadata and the planar picture payloads, in
/// the order they appear in the file. Each frame holds the pictures of the
/// reported `pixel_format` at `width` x `height`, that is
/// `y4m_frame_bytes(width, height, pixel_format)` bytes. A trailing partial
/// picture is dropped, as `yuv4_read_packet` does.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn y4m_decode(data : Bytes) -> (Json, Array[Bytes]) raise {
  let stream = require(@format_decode.av_y4m_open(data))
  let frames = stream.frames()
  let info : Json = {
    "format": "y4m",
    "width": stream.width(),
    "height": stream.height(),
    "pixel_format": stream.pix_fmt(),
    "frame_rate_num": stream.frame_rate_num,
    "frame_rate_den": stream.frame_rate_den,
    "frame_count": frames.length(),
    "duration_seconds": stream.duration_seconds(),
  }
  (info, frames)
}

///|
/// The planar picture size in bytes of `pixel_format` at `width` x `height`,
/// as the Y4M demuxer and muxer count it: one `step`-byte luma sample per
/// pixel, the two chroma planes subsampled by the format, and an alpha plane
/// as large as the luma for `yuva444p`.
pub fn y4m_frame_bytes(width : Int32, height : Int32, pixel_format : String) -> Int32 raise {
  guard width > 0 && height > 0 else { fail("restricted: invalid Y4M dimensions") }
  let fmt = match @format_shared.av_raw_pix_fmt(pixel_format) {
    Some(fmt) => fmt
    None => fail("restricted: unknown pixel format \{pixel_format}")
  }
  // Packed formats have no color space token in `yuv4mpegpipe`.
  guard fmt.planar else {
    fail("restricted: Y4M needs a planar pixel format, \{pixel_format} is packed")
  }
  guard width.to_int64() * height.to_int64() <= 0x7fffffffL else {
    fail("restricted: Y4M picture is too large")
  }
  let size = @format_shared.av_raw_frame_size(fmt, width, height)
  guard size <= 0x7fffffffL else { fail("restricted: Y4M picture is too large") }
  size.to_int()
}

///|
/// Write a YUV4MPEG2 stream from planar pictures. `pixel_format` is an FFmpeg
/// name the muxer can carry (`yuv420p`, `yuv422p`, `yuv444p`, `yuv411p`,
/// `yuva444p`, `gray`, and the 9 to 16 bit little-endian variants of those);
/// `frames` holds one picture per entry as laid out by `y4m_frame_bytes`.
/// `frame_rate_num` and `frame_rate_den` are the `F` ratio, reduced to the
/// smallest terms on writing.
pub fn y4m_encode(
  width : Int32,
  height : Int32,
  pixel_format : String,
  frames : Array[Bytes],
  frame_rate_num : Int32,
  frame_rate_den : Int32,
) -> Bytes raise {
  guard frame_rate_num > 0 && frame_rate_den > 0 else {
    fail("restricted: Y4M frame rate must be a positive ratio")
  }
  let frame_bytes = y4m_frame_bytes(width, height, pixel_format)
  for index, frame in frames {
    guard frame.length() == frame_bytes else {
      fail(
        "restricted: Y4M frame \{index} is \{frame.length()} bytes, expected \{frame_bytes} for \{pixel_format} at \{width}x\{height}",
      )
    }
  }
  require(
    @format_encode.av_y4m_write(
      width,
      height,
      pixel_format,
      frames,
      frame_rate_num=frame_rate_num,
      frame_rate_den=frame_rate_den,
    ),
  )
}

///|
/// Write a Y4M stream from a concatenated raw picture stream: `data` holds
/// whole pictures of `y4m_frame_bytes(width, height, pixel_format)` bytes each,
/// as the `rawvideo` demuxer reads them. The split is done without copying, and
/// the result is the same as `y4m_encode` over the separated frames.
pub fn y4m_encode_concat(
  data : Bytes,
  pixel_format : String,
  width : Int32,
  height : Int32,
  frame_rate_num : Int32,
  frame_rate_den : Int32,
) -> Bytes raise {
  let frame_bytes = y4m_frame_bytes(width, height, pixel_format)
  guard data.length() > 0 && data.length() % frame_bytes == 0 else {
    fail(
      "restricted: raw picture stream of \{data.length()} bytes is not a whole number of \{frame_bytes}-byte frames",
    )
  }
  let frames : Array[Bytes] = []
  let count = data.length() / frame_bytes
  for i in 0..<count {
    frames.push(data[i * frame_bytes:(i + 1) * frame_bytes].to_owned())
  }
  y4m_encode(width, height, pixel_format, frames, frame_rate_num, frame_rate_den)
}

///|
/// Read an IVF file into metadata and its coded packets. `pts` is in the stream
/// time base (`time_base_num`/`time_base_den`); the packets are returned
/// unchanged, so a codec decoder still has to run to get pictures.
pub fn ivf_decode(data : Bytes) -> (Json, Array[Bytes]) raise {
  let stream = require(@format_decode.av_ivf_open(data))
  let frames : Array[Bytes] = []
  let pts : Array[Json] = []
  for packet in stream.packets {
    frames.push(packet.data)
    pts.push(Json::number(packet.pts.to_double()))
  }
  let duration : Double? = stream.duration_seconds()
  let info : Json = {
    "format": "ivf",
    "fourcc": stream.fourcc,
    "codec": stream.codec,
    "width": stream.width,
    "height": stream.height,
    "time_base_num": stream.time_base_num,
    "time_base_den": stream.time_base_den,
    // The packets actually read; `header_frame_count` is the value the writer
    // left in the header, `-1` when it was left open (`0xFFFFFFFF`).
    "frame_count": frames.length(),
    "header_frame_count": stream.frame_count,
    "pts": Json::array(pts),
    "duration_seconds": match duration {
      Some(value) => Json::number(value)
      None => Json::null()
    },
  }
  (info, frames)
}

///|
fn dump_packets_ogg(data : Bytes) -> Json raise {
  match @format_decode.av_ogg_vorbis_open(data) {
    Ok(demux) => {
      let packets : Array[Json] = []
      for index, packet in demux.packets {
        packets.push({
          "index": index,
          "pts": packet.pts.to_string(),
          "size": packet.data.length(),
        })
      }
      return {
        "format": "ogg",
        "codec": "vorbis",
        "time_base_num": 1,
        "time_base_den": demux.sample_rate,
        "packets": Json::array(packets),
      }
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_speex_open(data) {
    Ok(demux) => {
      let packets : Array[Json] = []
      for index, packet in demux.packets {
        packets.push({
          "index": index,
          "pts": packet.pts.to_string(),
          "size": packet.data.length(),
        })
      }
      return {
        "format": "ogg",
        "codec": "speex",
        "time_base_num": 1,
        "time_base_den": demux.rate,
        "packets": Json::array(packets),
      }
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_theora_open(data) {
    Ok(demux) => {
      let packets : Array[Json] = []
      for index, packet in demux.packets {
        packets.push({
          "index": index,
          "pts": packet.pts.to_string(),
          "size": packet.data.length(),
        })
      }
      let (num, den) = if demux.fps_num > 0 && demux.fps_den > 0 {
        (demux.fps_den, demux.fps_num)
      } else {
        (1, 1)
      }
      return {
        "format": "ogg",
        "codec": "theora",
        "time_base_num": num,
        "time_base_den": den,
        "packets": Json::array(packets),
      }
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_flac_open(data) {
    Ok(demux) => {
      let packets : Array[Json] = []
      for index, frame in demux.frames {
        packets.push({
          "index": index,
          "pts": frame.pts.to_string(),
          "size": frame.data.length(),
        })
      }
      return {
        "format": "ogg",
        "codec": "flac",
        "time_base_num": 1,
        "time_base_den": demux.sample_rate,
        "packets": Json::array(packets),
      }
    }
    Err(_) => ()
  }
  fail("restricted: invalid Ogg stream")
}

///|
fn mxf_packet_list(
  demux : @format_decode.MxfDemux,
  stream : @format_decode.MxfStream,
) -> Array[Json] {
  let packets : Array[Json] = []
  for packet in demux.packets {
    if packet.stream_index == stream.index {
      packets.push({
        "index": packets.length(),
        "pts": packet.pts.to_string(),
        "size": packet.size,
      })
    }
  }
  packets
}

///|
fn mxf_codec_type(stream : @format_decode.MxfStream) -> String {
  if stream.media_type.equal(@format_shared.MediaType::Video) {
    "video"
  } else {
    "audio"
  }
}

///|
fn mxf_stream_packets_json(
  demux : @format_decode.MxfDemux,
  stream : @format_decode.MxfStream,
) -> Json {
  {
    "index": stream.index,
    "codec_type": mxf_codec_type(stream),
    "codec": stream.codec,
    "time_base_num": stream.time_base_num,
    "time_base_den": stream.time_base_den,
    "packets": Json::array(mxf_packet_list(demux, stream)),
  }
}

///|
/// Packet metadata of an MXF OP1a file. `format` is `"mxf"`, which reports the
/// first stream at the top level plus every stream in `streams`, or `"mxf:N"`,
/// which reports stream `N` (its `index` in the stream table) as a single
/// stream object.
fn dump_packets_mxf(data : Bytes, format : String) -> Json raise {
  let demux = require(@format_decode.av_mxf_open(data))
  guard !demux.streams.is_empty() else {
    fail("restricted: MXF file has no streams")
  }
  if format == "mxf" {
    let first = demux.streams[0]
    let streams : Array[Json] = []
    for stream in demux.streams {
      streams.push(mxf_stream_packets_json(demux, stream))
    }
    return {
      "format": "mxf",
      "stream_index": first.index,
      "codec_type": mxf_codec_type(first),
      "codec": first.codec,
      "time_base_num": first.time_base_num,
      "time_base_den": first.time_base_den,
      "packets": Json::array(mxf_packet_list(demux, first)),
      "streams": Json::array(streams),
    }
  }
  let text = format[4:].to_owned()
  let index : Int32 = @string.from_str(text) catch {
    _ => fail("restricted: MXF stream index must be a number: \{text}")
  }
  let mut chosen : @format_decode.MxfStream? = None
  for stream in demux.streams {
    if stream.index == index {
      chosen = Some(stream)
    }
  }
  guard chosen is Some(stream) else {
    fail("restricted: MXF file has no stream \{index}")
  }
  {
    "format": "mxf",
    "stream_index": stream.index,
    "codec_type": mxf_codec_type(stream),
    "codec": stream.codec,
    "time_base_num": stream.time_base_num,
    "time_base_den": stream.time_base_den,
    "packets": Json::array(mxf_packet_list(demux, stream)),
  }
}
///|
priv struct MkvDumpTrack {
  track_number : Int
  track_type : Int
  codec : String
  default_duration_ns : Int64
  packets : Array[Json]
}

///|
priv struct MkvDumpCluster {
  start : Int
  stop : Int
}

///|
fn mkv_dump_uint64(data : Bytes, start : Int, end : Int) -> Int64 raise {
  guard end > start && end - start <= 8 else {
    fail("restricted: invalid Matroska uint size")
  }
  let mut value = 0L
  for i = start; i < end; i = i + 1 {
    value = (value << 8) | data[i].to_int().to_int64()
  }
  guard value >= 0L else { fail("restricted: Matroska uint overflows") }
  value
}

///|
fn mkv_dump_signed_vint(
  data : Bytes,
  pos : Int,
  end : Int,
) -> (Int64, Int) raise {
  guard pos < end else { fail("restricted: truncated Matroska vint") }
  let b = data[pos].to_int()
  guard b != 0 else { fail("restricted: invalid Matroska vint") }
  let mut len = 1
  let mut mask = 0x80
  while len <= 8 && (b & mask) == 0 {
    len += 1
    mask = mask >> 1
  }
  guard len <= 8 && pos + len <= end else {
    fail("restricted: truncated Matroska vint")
  }
  let mut unum = (b & (mask - 1)).to_int64()
  for i = 1; i < len; i = i + 1 {
    unum = (unum << 8) | data[pos + i].to_int().to_int64()
  }
  let bias = (1L << (7 * len - 1)) - 1L
  (unum - bias, pos + len)
}

///|
fn mkv_dump_track_type_name(track_type : Int) -> String {
  match track_type {
    1 => "video"
    2 => "audio"
    3 => "complex"
    16 => "logo"
    17 => "subtitle"
    18 => "buttons"
    32 => "control"
    33 => "metadata"
    _ => "other"
  }
}

///|
fn mkv_dump_gcd(a : Int64, b : Int64) -> Int64 {
  let mut a = a
  let mut b = b
  while b != 0L {
    let t = a % b
    a = b
    b = t
  }
  a
}

///|
fn mkv_dump_push_packet(
  track : MkvDumpTrack,
  have_pts : Bool,
  pts : Int64,
  size : Int,
) -> Unit {
  let pts_json : Json = if have_pts {
    Json::string(pts.to_string())
  } else {
    Json::null()
  }
  track.packets.push({
    "index": track.packets.length(),
    "pts": pts_json,
    "size": size,
  })
}

///|
fn mkv_dump_parse_info(
  data : Bytes,
  start : Int,
  end : Int,
  current : Int64,
) -> Int64 raise {
  let mut scale = current
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else { fail("restricted: unknown-size Matroska Info element") }
    let e = ds + size.to_int()
    if id == 0x2AD7B1U {
      let value = mkv_dump_uint64(data, ds, e)
      guard value > 0L && value <= 0x7fffffffL else {
        fail("restricted: invalid Matroska timestamp scale")
      }
      scale = value
    }
    p = e
  }
  scale
}

///|
fn mkv_dump_parse_track_entry(
  data : Bytes,
  start : Int,
  end : Int,
  tracks : Array[MkvDumpTrack],
) -> Unit raise {
  let mut track_number = 0
  let mut track_type = 0
  let mut codec = ""
  let mut default_duration = 0L
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska TrackEntry field")
    }
    let e = ds + size.to_int()
    if id == 0xD7U {
      track_number = mkv_read_uint(data, ds, e)
    } else if id == 0x83U {
      track_type = mkv_read_uint(data, ds, e)
    } else if id == 0x86U {
      codec = mkv_read_string(data, ds, e)
    } else if id == 0x23E383U {
      default_duration = mkv_dump_uint64(data, ds, e)
    }
    p = e
  }
  guard track_number > 0 && codec != "" else {
    fail("restricted: invalid Matroska track entry")
  }
  tracks.push({
    track_number,
    track_type,
    codec,
    default_duration_ns: default_duration,
    packets: [],
  })
}

///|
fn mkv_dump_parse_tracks(
  data : Bytes,
  start : Int,
  end : Int,
  tracks : Array[MkvDumpTrack],
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska Tracks element")
    }
    let e = ds + size.to_int()
    if id == 0xAEU {
      mkv_dump_parse_track_entry(data, ds, e, tracks)
    }
    p = e
  }
}

///|
fn mkv_dump_unknown_cluster_end(
  data : Bytes,
  start : Int,
  end : Int,
) -> Int raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    if mkv_is_segment_child(id) {
      return p
    }
    guard !unknown else {
      fail("restricted: unknown-size Matroska Cluster child")
    }
    p = ds + size.to_int()
  }
  p
}

///|
fn mkv_dump_block(
  data : Bytes,
  start : Int,
  end : Int,
  tracks : Array[MkvDumpTrack],
  cluster_time : Int64,
  time_scale : Int64,
  block_duration : Int64,
) -> Unit raise {
  let (track_no, p1) = mkv_read_uint_vint(data, start, end)
  guard p1 + 3 <= end else { fail("restricted: truncated Matroska block") }
  let raw_time = (data[p1].to_int() << 8) | data[p1 + 1].to_int()
  let rel = if raw_time >= 0x8000 { raw_time - 0x10000 } else { raw_time }
  let flags = data[p1 + 2].to_int()
  let lacing = (flags >> 1) & 3
  let mut pos = p1 + 3
  let sizes : Array[Int] = []
  if lacing == 0 {
    sizes.push(end - pos)
  } else {
    guard pos < end else { fail("restricted: truncated Matroska lace count") }
    let count = data[pos].to_int() + 1
    pos += 1
    let first_count = count - 1
    if lacing == 1 {
      let mut total = 0
      for _ in 0..<first_count {
        let mut size = 0
        let mut done = false
        while !done {
          guard pos < end else { fail("restricted: truncated Xiph lacing") }
          let b = data[pos].to_int()
          pos += 1
          size += b
          if b < 255 {
            done = true
          }
        }
        sizes.push(size)
        total += size
      }
      guard pos <= end && total <= end - pos else {
        fail("restricted: Xiph lacing exceeds block")
      }
      sizes.push(end - pos - total)
    } else if lacing == 2 {
      let remaining = end - pos
      guard remaining >= 0 && remaining % count == 0 else {
        fail("restricted: invalid fixed-size lacing")
      }
      let size = remaining / count
      for _ in 0..<count {
        sizes.push(size)
      }
    } else if count == 1 {
      sizes.push(end - pos)
    } else {
      let (first_size, next) = mkv_read_uint_vint(data, pos, end)
      pos = next
      let mut total = first_size
      sizes.push(first_size)
      let mut previous = first_size.to_int64()
      for _ in 1..<first_count {
        let (diff, next_pos) = mkv_dump_signed_vint(data, pos, end)
        pos = next_pos
        let size64 = previous + diff
        guard size64 >= 0L && size64 <= 0x7fffffffL else {
          fail("restricted: invalid EBML lacing size")
        }
        let size = size64.to_int()
        sizes.push(size)
        total += size
        previous = size64
      }
      guard pos <= end && total <= end - pos else {
        fail("restricted: EBML lacing exceeds block")
      }
      sizes.push(end - pos - total)
    }
  }
  let mut track : MkvDumpTrack? = None
  for cand in tracks {
    if cand.track_number == track_no {
      track = Some(cand)
    }
  }
  guard track is Some(track) else { return }
  let laces = sizes.length()
  let mut duration = block_duration
  if duration == 0L &&
    track.default_duration_ns > 0L &&
    time_scale > 0L &&
    laces > 0 {
    duration = track.default_duration_ns * laces.to_int64() / time_scale
  }
  let mut pts = cluster_time + rel.to_int64()
  let mut have_pts = true
  for index, size in sizes {
    mkv_dump_push_packet(track, have_pts, pts, size)
    let lace_duration = duration * (index + 1).to_int64() / laces.to_int64() -
      duration * index.to_int64() / laces.to_int64()
    if have_pts {
      if lace_duration != 0L {
        pts = pts + lace_duration
      } else if laces > 1 {
        have_pts = false
      }
    }
  }
}

///|
fn mkv_dump_parse_cluster(
  data : Bytes,
  start : Int,
  end : Int,
  tracks : Array[MkvDumpTrack],
  time_scale : Int64,
) -> Unit raise {
  let mut cluster_time = 0L
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska Cluster child")
    }
    let e = ds + size.to_int()
    if id == 0xE7U {
      cluster_time = mkv_dump_uint64(data, ds, e)
    } else if id == 0xA3U {
      mkv_dump_block(data, ds, e, tracks, cluster_time, time_scale, 0L)
    } else if id == 0xA0U {
      let mut block_start = -1
      let mut block_end = -1
      let mut block_duration = 0L
      let mut q = ds
      while q < e {
        let (fid, fds, fsize, funknown) = mkv_read_header(data, q, e)
        guard !funknown else {
          fail("restricted: unknown-size Matroska BlockGroup field")
        }
        let fe = fds + fsize.to_int()
        if fid == 0xA1U {
          block_start = fds
          block_end = fe
        } else if fid == 0x9BU {
          block_duration = mkv_dump_uint64(data, fds, fe)
        }
        q = fe
      }
      if block_start >= 0 {
        mkv_dump_block(
          data,
          block_start,
          block_end,
          tracks,
          cluster_time,
          time_scale,
          block_duration,
        )
      }
    }
    p = e
  }
}

///|
fn mkv_dump_parse_track_number(text : String) -> Int raise {
  guard text.length() > 0 else {
    fail("restricted: Matroska track number must be a number: \{text}")
  }
  let mut number = 0
  for c in text {
    let code = c.to_int()
    guard code >= '0'.to_int() && code <= '9'.to_int() else {
      fail("restricted: Matroska track number must be a number: \{text}")
    }
    number = number * 10 + (code - '0'.to_int())
    guard number <= 0x7fffffff else {
      fail("restricted: Matroska track number out of range")
    }
  }
  number
}

///|
fn mkv_dump_track_json(
  track : MkvDumpTrack,
  time_base_num : Int,
  time_base_den : Int,
) -> Json {
  {
    "track_number": track.track_number,
    "codec_type": mkv_dump_track_type_name(track.track_type),
    "codec": track.codec,
    "time_base_num": time_base_num,
    "time_base_den": time_base_den,
    "packets": Json::array(track.packets),
  }
}

///|
/// Packet metadata of a Matroska file. `format` is `"mkv"` (first track at
/// the top level plus every track in `tracks`) or `"mkv:N"` (track number `N`
/// only). The time base is `TimestampScale / 1e9` reduced; packet `pts` is a
/// decimal string in those units, or `null` for a laced frame that follows a
/// block with no duration.
fn dump_packets_mkv(data : Bytes, format : String) -> Json raise {
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else { fail("restricted: unknown-size Matroska element") }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else { fail("restricted: Matroska file has no Segment") }
  let mut time_scale = 1_000_000L
  let tracks : Array[MkvDumpTrack] = []
  let clusters : Array[MkvDumpCluster] = []
  let mut p = seg_start
  while p < seg_end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, seg_end)
    if id == 0x1549A966U {
      guard !unknown else { fail("restricted: unknown-size Matroska Info") }
      let e = ds + size.to_int()
      time_scale = mkv_dump_parse_info(data, ds, e, time_scale)
      p = e
    } else if id == 0x1654AE6BU {
      guard !unknown else { fail("restricted: unknown-size Matroska Tracks") }
      let e = ds + size.to_int()
      mkv_dump_parse_tracks(data, ds, e, tracks)
      p = e
    } else if id == 0x1F43B675U {
      if unknown {
        let stop = mkv_dump_unknown_cluster_end(data, ds, seg_end)
        clusters.push({ start: ds, stop })
        p = stop
      } else {
        let e = ds + size.to_int()
        clusters.push({ start: ds, stop: e })
        p = e
      }
    } else {
      guard !unknown else {
        fail("restricted: unsupported unknown-size Matroska element")
      }
      p = ds + size.to_int()
    }
  }
  guard !tracks.is_empty() else { fail("restricted: Matroska file has no tracks") }
  for span in clusters {
    mkv_dump_parse_cluster(data, span.start, span.stop, tracks, time_scale)
  }
  let g = mkv_dump_gcd(time_scale, 1_000_000_000L)
  let time_base_num = (time_scale / g).to_int()
  let time_base_den = (1_000_000_000L / g).to_int()
  if format == "mkv" {
    let first = tracks[0]
    let track_jsons : Array[Json] = []
    for track in tracks {
      track_jsons.push(mkv_dump_track_json(track, time_base_num, time_base_den))
    }
    return {
      "format": "mkv",
      "track_number": first.track_number,
      "codec_type": mkv_dump_track_type_name(first.track_type),
      "codec": first.codec,
      "time_base_num": time_base_num,
      "time_base_den": time_base_den,
      "packets": Json::array(first.packets),
      "tracks": Json::array(track_jsons),
    }
  }
  let text = format[4:].to_owned()
  let number = mkv_dump_parse_track_number(text)
  let mut chosen : MkvDumpTrack? = None
  for track in tracks {
    if track.track_number == number {
      chosen = Some(track)
    }
  }
  guard chosen is Some(track) else {
    fail("restricted: Matroska file has no track \{number}")
  }
  {
    "format": "mkv",
    "track_number": track.track_number,
    "codec_type": mkv_dump_track_type_name(track.track_type),
    "codec": track.codec,
    "time_base_num": time_base_num,
    "time_base_den": time_base_den,
    "packets": Json::array(track.packets),
  }
}


///|
pub fn dump_packets(data : Bytes, format : String) -> Json raise {
  if format.has_prefix("mxf:") {
    return dump_packets_mxf(data, format)
  }
  if format.has_prefix("mkv:") {
    return dump_packets_mkv(data, format)
  }
  match format {
    "ivf" => {
      let stream = require(@format_decode.av_ivf_open(data))
      let packets : Array[Json] = []
      for index, packet in stream.packets {
        packets.push({
          "index": index,
          "pts": packet.pts.to_string(),
          "size": packet.data.length(),
        })
      }
      {
        "format": format,
        "codec": stream.codec,
        "time_base_num": stream.time_base_num,
        "time_base_den": stream.time_base_den,
        "packets": Json::array(packets),
      }
    }
    "webm" => {
      let stream = require(@format_decode.av_ivf_open(webm_to_ivf(data)))
      let packets : Array[Json] = []
      for index, packet in stream.packets {
        packets.push({
          "index": index,
          "pts": packet.pts.to_string(),
          "size": packet.data.length(),
        })
      }
      {
        "format": format,
        "codec": stream.codec,
        "time_base_num": stream.time_base_num,
        "time_base_den": stream.time_base_den,
        "packets": Json::array(packets),
      }
    }
    "ogg" => dump_packets_ogg(data)
    "mxf" => dump_packets_mxf(data, format)
   "mkv" => dump_packets_mkv(data, format)
    other => fail("restricted: unsupported packet dump format \{other}")
  }
}

///|
pub fn remux(data : Bytes, route : String) -> Bytes raise {
  match route {
    "ivf-to-webm" => ivf_to_webm(data)
    "webm-to-ivf" => webm_to_ivf(data)
    "ogg-vorbis" => ogg_vorbis_remux(data, None)
    "ogg-speex" => ogg_speex_remux(data, None)
    "ogg-theora" => ogg_theora_remux(data, None)
    "mpeg-to-lxf" => mpeg_to_lxf(data)
    "mjpeg-to-lxf" => mjpeg_to_lxf(data)
    "dv-to-lxf" => dv_to_lxf(data)
    "mpeg-to-mkv" => mpeg_to_mkv(data)
    "mpeg4-to-mkv" => mpeg4_to_mkv(data)
    "mkv-to-m4v" => mkv_to_m4v(data)
    "mkv-to-mjpeg" => mkv_to_mjpeg(data)
    "mkv-to-png" => mkv_to_png(data)
    "flac-to-ogg-flac" => flac_to_ogg_flac(data)
    "flac-to-mov" => flac_to_mov(data)
    "flac-to-mkv" => flac_to_mkv(data)
    "ogg-flac-to-flac" => ogg_flac_to_flac(data)
    "ogg-flac-to-mkv" => ogg_flac_to_mkv(data)
    "ogg-flac-to-mov" => ogg_flac_to_mov(data)
    "mkv-flac-to-flac" => mkv_flac_to_flac(data)
    "mkv-flac-to-ogg-flac" => mkv_flac_to_ogg_flac(data)
    "mkv-flac-to-mov" => mkv_flac_to_mov(data)
    "mov-flac-to-flac" => mov_flac_to_flac(data)
    "mov-flac-to-mkv" => mov_flac_to_mkv(data)
    "mov-flac-to-ogg-flac" => mov_flac_to_ogg_flac(data)
    "mkv-vorbis-to-ogg" => mkv_vorbis_to_ogg(data)
    "mkv-wavpack-to-wavpack" => mkv_wavpack_to_wavpack(data)
    "mkv-tta-to-tta" => mkv_tta_to_tta(data)
    "mkv-mpeg-audio-to-raw" => mkv_mpeg_audio_to_raw(data)
    "mkv-speex-to-ogg" => mkv_speex_to_ogg(data)
    "mkv-alac-to-caf" => mkv_alac_to_caf(data)
    "mkv-alac-to-m4a" => mkv_alac_to_m4a(data)
    "mp4-alac-to-caf" => mp4_alac_to_caf(data)
    "mp4-alac-to-m4a" => mp4_alac_to_m4a(data)
    "mp4-alac-to-mkv" => mp4_alac_to_mkv(data)
    "caf-alac-to-m4a" => caf_alac_to_m4a(data)
    "caf-alac-to-mkv" => caf_alac_to_mkv(data)
    "mov-ima4-to-caf" => mov_ima4_to_caf(data)
    "mov-ima4-to-aiff" => mov_ima4_to_aiff(data)
    "caf-ima4-to-mov" => caf_ima4_to_mov(data)
    "caf-ima4-to-aiff" => caf_ima4_to_aiff(data)
    "aiff-ima4-to-caf" => aiff_ima4_to_caf(data)
    "aiff-ima4-to-mov" => aiff_ima4_to_mov(data)
    "mov-pcm-to-caf" => mov_pcm_to_caf(data)
    "mov-pcm-to-aiff" => mov_pcm_to_aiff(data)
    "mov-pcm-to-mkv" => mov_pcm_to_mkv(data)
    "mov-mp3-to-raw" => mov_mp3_to_raw(data)
    "mov-gsm-to-raw" => mov_gsm_to_raw(data)
    "mkv-pcm-to-caf" => mkv_pcm_to_caf(data)
    "mkv-pcm-to-mov" => mkv_pcm_to_mov(data)
    "mkv-pcm-to-aiff" => mkv_pcm_to_aiff(data)
    "caf-pcm-to-mov" => caf_pcm_to_mov(data)
    "caf-pcm-to-aiff" => caf_pcm_to_aiff(data)
    "caf-pcm-to-mkv" => caf_pcm_to_mkv(data)
    "aiff-pcm-to-caf" => aiff_pcm_to_caf(data)
    "aiff-pcm-to-mov" => aiff_pcm_to_mov(data)
    "aiff-pcm-to-mkv" => aiff_pcm_to_mkv(data)
    "wav-to-lxf" => wav_to_lxf(data)
    other => fail("restricted: unsupported remux route \{other}")
  }
}

///|
/// The codec name the IVF muxer takes, from a codec name or a fourcc. The
/// comparison ignores case, so `"av1"`, `"AV1"`, `"AV01"` and `"av01"` all name
/// AV1, and the `codec` or `fourcc` of `ivf_decode` can be fed back here.
fn ivf_codec(name : String) -> String raise {
  let lowered = StringBuilder()
  for c in name {
    let code = c.to_int()
    if code >= 'A'.to_int() && code <= 'Z'.to_int() {
      lowered.write_char((code + 32).unsafe_to_char())
    } else {
      lowered.write_char(c)
    }
  }
  match lowered.to_string() {
    "vp8" | "vp80" => "vp8"
    "vp9" | "vp90" => "vp9"
    "av1" | "av01" => "av1"
    other => fail("restricted: IVF holds VP8, VP9 or AV1, not \{other}")
  }
}

///|
/// Write an IVF file from coded packets. `fourcc` selects the codec and the
/// four character code of the header (see `ivf_codec`); `frames` holds
/// `(packet, pts)` pairs, `pts` in the time base `time_base_num`/
/// `time_base_den`, and is written as `int64`. The frame count of the header is
/// the number of packets.
pub fn ivf_encode(
  fourcc : String,
  width : Int32,
  height : Int32,
  frames : Array[(Bytes, Int64)],
  time_base_num : Int32,
  time_base_den : Int32,
) -> Bytes raise {
  guard !frames.is_empty() else { fail("restricted: IVF needs at least one packet") }
  let muxer = require(
    @format_encode.ivf_muxer_new(
      ivf_codec(fourcc),
      width,
      height,
      time_base_num=time_base_num,
      time_base_den=time_base_den,
    ),
  )
  for (packet, pts) in frames {
    require(muxer.write_packet(packet, pts=pts))
  }
  muxer.finish()
}

///|
fn ivf_le32(data : Bytes, pos : Int32) -> Int32 {
  data[pos].to_int() |
  (data[pos + 1].to_int() << 8) |
  (data[pos + 2].to_int() << 16) |
  (data[pos + 3].to_int() << 24)
}

///|
/// Write an IVF file from length-prefixed packets. This is the shape the
/// JavaScript bridge and the command line can build without a tuple array:
/// `packed` is a sequence of packets, each stored as a 4-byte little-endian
/// length followed by that many coded bytes, and `pts_csv` is a comma separated
/// list of the presentation timestamps, one per packet.
pub fn ivf_encode_packed(
  fourcc : String,
  width : Int32,
  height : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
  pts_csv : String,
  packed : Bytes,
) -> Bytes raise {
  let pts : Array[Int64] = []
  for part in pts_csv.split(",") {
    guard !part.is_empty() else {
      fail("restricted: empty IVF timestamp in \{pts_csv}")
    }
    pts.push(@string.parse_int64(part))
  }
  let frames : Array[(Bytes, Int64)] = []
  let mut pos = 0
  while pos + 4 <= packed.length() {
    let size = ivf_le32(packed, pos)
    guard size >= 0 && pos + 4 + size <= packed.length() else {
      fail("restricted: truncated length-prefixed IVF packet")
    }
    guard frames.length() < pts.length() else {
      fail("restricted: IVF has \{pts.length()} timestamps for more packets")
    }
    frames.push((packed[pos + 4:pos + 4 + size].to_owned(), pts[frames.length()]))
    pos = pos + 4 + size
  }
  guard pos == packed.length() else { fail("restricted: trailing bytes in packed IVF input") }
  guard frames.length() == pts.length() else {
    fail("restricted: \{pts.length()} timestamps for \{frames.length()} IVF packets")
  }
  ivf_encode(fourcc, width, height, frames, time_base_num, time_base_den)
}

///|
/// Rewrite an Ogg/Theora logical stream through the restricted Ogg/Theora
/// muxer: the three Theora headers become fresh BOS/comment/setup pages and
/// every video packet is written in order with its frame number and keyframe
/// flag. `tags` replaces the comment header's Vorbis comments; `None` keeps
/// the input stream's tags. Audio logical streams in the input are dropped.
pub fn ogg_theora_remux(
  data : Bytes,
  tags : Array[(String, String)]?,
) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_theora_open(data))
  let use_tags = match tags {
    Some(value) => value
    None => stream.tags
  }
  let mux = require(
    @format_encode.ogg_theora_muxer_new(
      stream.extradata,
      serial=stream.serial,
      tags=use_tags,
    ),
  )
  for packet in stream.packets {
    guard packet.pts >= 0L else {
      fail("restricted: Theora packet has no granule timestamp")
    }
    mux.write_packet(packet.data, packet.pts, packet.keyframe)
  }
  mux.finish()
}


///|
/// Split an image2pipe stream (concatenated PNG, MJPEG or DPX pictures) into
/// individual image payloads. `codec` may be `"png"`, `"mjpeg"` or `"dpx"`;
/// `""` or `"auto"` sniffs the first picture with `av_image2_sniff`.
pub fn image2_split(data : Bytes, codec : String) -> (Json, Array[Bytes]) raise {
  let chosen = if codec == "" || codec == "auto" {
    @format_decode.av_image2_sniff(data)
  } else {
    codec
  }
  guard chosen == "png" || chosen == "mjpeg" || chosen == "dpx" else {
    fail("restricted: image2pipe needs png, mjpeg or dpx (got '\{chosen}')")
  }
  let frames = require(@format_decode.av_image2_split(data, chosen))
  guard !frames.is_empty() else {
    fail("restricted: image2pipe stream has no images")
  }
  let info : Json = {
    "format": "image2pipe",
    "codec": chosen,
    "frame_count": frames.length(),
  }
  (info, frames)
}
///|
priv struct Vp9FrameHeader {
  bit_depth : Int
  subsampling_x : Int
  subsampling_y : Int
  color_space : Int
  keyframe : Bool
}

///|
fn vp9_bits_at(data : Bytes, bitpos : Int, n : Int) -> Int {
  let mut v = 0
  for i in 0..<n {
    let b = (bitpos + i) / 8
    let byte = if b < data.length() { data[b].to_int() } else { 0 }
    let bit = (byte >> (7 - ((bitpos + i) % 8))) & 1
    v = (v << 1) | bit
  }
  v
}

///|
/// Parse the VP9 uncompressed frame header far enough to recover profile,
/// bit depth, chroma subsampling and whether the frame is a keyframe.
fn vp9_frame_header(data : Bytes) -> Vp9FrameHeader? {
  if data.length() < 2 {
    return None
  }
  let total_bits = data.length() * 8
  if vp9_bits_at(data, 0, 2) != 2 {
    return None
  }
  let low = vp9_bits_at(data, 2, 1)
  let high = vp9_bits_at(data, 3, 1)
  let profile = (high << 1) | low
  let mut pos = 4
  if profile == 3 {
    if pos + 1 > total_bits {
      return None
    }
    pos += 1
  }
  if pos + 1 > total_bits {
    return None
  }
  let show_existing = vp9_bits_at(data, pos, 1)
  pos += 1
  if show_existing != 0 {
    return Some({
      bit_depth: 8,
      subsampling_x: 1,
      subsampling_y: 1,
      color_space: 0,
      keyframe: false,
    })
  }
  if pos + 3 > total_bits {
    return None
  }
  let frame_type = vp9_bits_at(data, pos, 1)
  pos += 1
  pos += 2 // show_frame, error_resilient_mode
  if frame_type != 0 {
    return Some({
      bit_depth: 8,
      subsampling_x: 1,
      subsampling_y: 1,
      color_space: 0,
      keyframe: false,
    })
  }
  if pos + 24 > total_bits {
    return None
  }
  let sync = vp9_bits_at(data, pos, 24)
  pos += 24
  if sync != 0x498342 {
    return None
  }
  let mut bit_depth = 8
  if profile >= 2 {
    if pos + 1 > total_bits {
      return None
    }
    let ten = vp9_bits_at(data, pos, 1)
    pos += 1
    bit_depth = if ten != 0 { 12 } else { 10 }
  }
  if pos + 3 > total_bits {
    return None
  }
  let color_space = vp9_bits_at(data, pos, 3)
  pos += 3
  let mut ssx = 1
  let mut ssy = 1
  if color_space != 7 {
    if pos + 1 > total_bits {
      return None
    }
    pos += 1 // color_range
    if profile == 1 || profile == 3 {
      if pos + 3 > total_bits {
        return None
      }
      ssx = vp9_bits_at(data, pos, 1)
      pos += 1
      ssy = vp9_bits_at(data, pos, 1)
      pos += 1
      pos += 1 // reserved_zero
    }
  } else if profile == 1 || profile == 3 {
    if pos + 1 > total_bits {
      return None
    }
    ssx = 0
    ssy = 0
    pos += 1
  }
  Some({
    bit_depth,
    subsampling_x: ssx,
    subsampling_y: ssy,
    color_space,
    keyframe: true,
  })
}

///|
fn vp9_pix_fmt(h : Vp9FrameHeader) -> String {
  if h.color_space == 7 {
    if h.bit_depth == 8 {
      return "gbrp"
    }
    return "gbrp\{h.bit_depth}le"
  }
  let base = if h.subsampling_x == 1 && h.subsampling_y == 1 {
    "yuv420p"
  } else if h.subsampling_x == 1 && h.subsampling_y == 0 {
    "yuv422p"
  } else if h.subsampling_x == 0 && h.subsampling_y == 0 {
    "yuv444p"
  } else {
    "yuv440p"
  }
  if h.bit_depth == 8 {
    base
  } else {
    base + h.bit_depth.to_string() + "le"
  }
}

///|
/// Stream-copy an IVF file (VP8 or VP9) into a WebM document with one video
/// track (`V_VP8`/`V_VP9`), preserving packets, PTS-derived millisecond
/// timestamps and keyframe flags.
pub fn ivf_to_webm(data : Bytes) -> Bytes raise {
  let stream = require(@format_decode.av_ivf_open(data))
  guard stream.codec == "vp8" || stream.codec == "vp9" else {
    fail("restricted: IVF to WebM supports VP8 or VP9")
  }
  guard !stream.packets.is_empty() else {
    fail("restricted: IVF file has no packets")
  }
  guard stream.width > 0 && stream.height > 0 else {
    fail("restricted: IVF dimensions are invalid")
  }
  guard stream.time_base_num > 0 && stream.time_base_den > 0 else {
    fail("restricted: IVF time base is invalid")
  }
  let codec_id = if stream.codec == "vp9" { "V_VP9" } else { "V_VP8" }
  let events : Array[@format_encode.MkvVideoEvent] = []
  let mut max_pts = 0L
  for packet in stream.packets {
    guard packet.pts >= 0L else {
      fail("restricted: negative IVF timestamp")
    }
    let pts_ms = packet.pts * stream.time_base_num.to_int64() * 1000L /
      stream.time_base_den.to_int64()
    if pts_ms > max_pts {
      max_pts = pts_ms
    }
    let keyframe = if stream.codec == "vp9" {
      match vp9_frame_header(packet.data) {
        Some(h) => h.keyframe
        None => false
      }
    } else {
      packet.data.length() > 0 && (packet.data[0].to_int() & 1) == 0
    }
    events.push({ pts_ms, data: packet.data, keyframe })
  }
  let frame_ns = 1000000000L * stream.time_base_num.to_int64() /
    stream.time_base_den.to_int64()
  let frame_ms = (stream.time_base_num.to_int64() * 1000L +
    stream.time_base_den.to_int64() - 1L) /
    stream.time_base_den.to_int64()
  let duration_ms = (max_pts + frame_ms).to_double()
  @format_encode.mkv_video_document(
    codec_id,
    b"",
    stream.width.to_int(),
    stream.height.to_int(),
    events,
    default_duration_ns=frame_ns.reinterpret_as_uint64(),
    duration_ms~,
    doctype="webm",
  )
}

///|
fn video_gcd(a : Int64, b : Int64) -> Int64 {
  let mut x = a
  let mut y = b
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x < 0L {
    -x
  } else {
    x
  }
}

///|
/// Extract the first VP8/VP9 video track of a Matroska/WebM file into an
/// IVF file. Packets are copied in block order; timestamps are converted
/// using the segment TimestampScale and the track DefaultDuration (falling
/// back to the timestamp scale when PTS are not exact multiples).
pub fn webm_to_ivf(data : Bytes) -> Bytes raise {
  let track = mkv_video_track_info(data)
  guard (track.codec_id == "V_VP8" || track.codec_id == "V_VP9") &&
    track.track_number > 0 else {
    fail("restricted: Matroska file has no VP8/VP9 video track")
  }
  guard track.width > 0 && track.height > 0 else {
    fail("restricted: Matroska video dimensions are invalid")
  }
  let timed = mkv_video_collect_timed_packets(
    data,
    track.track_number,
    1_000_000,
  )
  guard !timed.is_empty() else {
    fail("restricted: Matroska VP8/VP9 track has no frames")
  }
  let scale_ns = mkv_timestamp_scale(data)
  guard scale_ns > 0L else {
    fail("restricted: invalid Matroska timestamp scale")
  }
  let dur = track.default_duration_ns
  let mut use_dur = dur > 0L
  if use_dur {
    for item in timed {
      let raw = item.0
      guard raw >= 0L else { fail("restricted: negative Matroska timestamp") }
      if raw * scale_ns % dur != 0L {
        use_dur = false
        break
      }
    }
  }
  let tb_ns = if use_dur { dur } else { scale_ns }
  let g = video_gcd(tb_ns, 1000000000L)
  let tb_num = tb_ns / g
  let tb_den = 1000000000L / g
  guard tb_num > 0L && tb_num <= 0x7fffffffL && tb_den > 0L &&
    tb_den <= 0x7fffffffL else {
    fail("restricted: IVF time base out of range")
  }
  let frames : Array[(Bytes, Int64)] = []
  for item in timed {
    let raw = item.0
    let payload = item.1
    guard raw >= 0L else { fail("restricted: negative Matroska timestamp") }
    let ticks = if use_dur { raw * scale_ns / dur } else { raw }
    frames.push((payload, ticks))
  }
  let fourcc = if track.codec_id == "V_VP9" { "VP90" } else { "VP80" }
  ivf_encode(
    fourcc,
    track.width,
    track.height,
    frames,
    tb_num.to_int(),
    tb_den.to_int(),
  )
}

///|
/// The video container kind of a file from its leading bytes.
fn video_container_kind(data : Bytes) -> String {
  let n = data.length()
  if probe_is_mkv(data) {
    return "mkv"
  }
  if n >= 12 && data[0:4] == b"RIFF"[:] && data[8:12] == b"AVI "[:] {
    return "avi"
  }
  if n >= 4 && data[0:4] == b"OggS"[:] {
    return "ogv"
  }
  if n >= 4 && data[0:4] == b"FLV\x01"[:] {
    return "flv"
  }
  if n >= 4 && data[0:4] == b"DKIF"[:] {
    return "ivf"
  }
  if n >= 8 && restricted_audio_is_mp4_mov(data) {
    return "mov"
  }
  if n >= 16 &&
    data[0] == b'\x30' &&
    data[1] == b'\x26' &&
    data[2] == b'\xb2' &&
    data[3] == b'\x75' {
    return "asf"
  }
  if n >= 4 && data[0] == b'.' && data[1] == b'R' && data[2] == b'M' &&
    data[3] == b'F' {
    return "rm"
  }
  if n >= 2 && data[0] == b'\xff' && data[1] == b'\xd8' {
    return "mjpeg"
  }
  if n >= 4 && data[0] == b'\x1f' && data[1] == b'\x07' {
    return "dv"
  }
  if n >= 4 && data[0] == b'\x00' && data[1] == b'\x00' &&
    data[2] == b'\x01' {
    let code = data[3].to_int()
    if code == 0xB3 || code == 0xBA {
      return "mpeg"
    }
    return "mpeg4"
  }
  ""
}

///|
/// Decode the first supported video stream of `data` into raw frames, trying
/// the container's decoder types (Matroska tries H.264/MPEG-4/MJPEG first,
/// then FFV1). A helper for the restricted `ffplay` frame export.
pub fn video_decode_frames(
  data : Bytes,
) -> (Json, Array[Bytes]) raise {
  match video_container_kind(data) {
    "mkv" =>
      mkv_decode_frames(data) catch {
        _ => ffv1_mkv_decode_frames(data)
      }
    "mov" => mov_decode_frames(data)
    "avi" => avi_decode_frames(data)
    "ogv" => decode_ogg_theora_frames(data)
    "flv" => flv_decode_frames(data)
    "dv" => dv_decode_frames(data)
    "mjpeg" => mjpeg_decode_frames(data)
    "mpeg4" => mpeg4_decode_frames(data)
    "rm" => realmedia_video_decode_frames(data)
    "asf" => wmv_decode_frames(data)
    _ => fail("restricted: no supported video decoder for input")
  }
}

///|
/// Copy/repack a video elementary stream or container into another video
/// container with the restricted tree's muxers. This is the video side of
/// the restricted `ffmpeg` command (`-c:v copy`).
pub fn video_convert(
  data : Bytes,
  format : String,
  codec : String,
) -> Bytes raise {
  video_convert_filtered(data, format, codec, "")
}

///|
fn video_info_int(info : Json, key : String) -> Int32 raise {
  match info {
    Object(fields) =>
      match fields.get(key) {
        Some(Number(value, ..)) => value.to_int()
        _ => fail("restricted: video info is missing \{key}")
      }
    _ => fail("restricted: video info is not an object")
  }
}

///|
fn video_info_string(info : Json, key : String) -> String raise {
  match info {
    Object(fields) =>
      match fields.get(key) {
        Some(String(value)) => value
        _ => fail("restricted: video info is missing \{key}")
      }
    _ => fail("restricted: video info is not an object")
  }
}

///|
/// Convert a decoded picture to a pixel format accepted by the JPEG encoder:
/// full-range planar YUV (`yuvj*`) or `rgb24`/`gray` pass through, while
/// limited-range planar YUV (`yuv420p`, `yuv422p`, `yuv444p`) is remapped to
/// full range.
fn mjpeg_encoder_input(
  pixel_format : String,
  width : Int32,
  height : Int32,
  data : Bytes,
) -> (String, Bytes) raise {
  match pixel_format {
    "gray" | "rgb24" | "yuvj420p" | "yuvj422p" | "yuvj444p" =>
      (pixel_format, data)
    "yuv420p" | "yuv422p" | "yuv444p" => {
      let out_fmt = if pixel_format == "yuv420p" {
        "yuvj420p"
      } else if pixel_format == "yuv422p" {
        "yuvj422p"
      } else {
        "yuvj444p"
      }
      let luma = width * height
      let out = Bytes::makei(data.length(), i => {
        let value = data[i].to_int()
        let scaled = if i < luma {
          ((value - 16) * 255 + 109) / 219
        } else {
          ((value - 128) * 255 + 112) / 224 + 128
        }
        let clamped = if scaled < 0 {
          0
        } else if scaled > 255 {
          255
        } else {
          scaled
        }
        clamped.to_byte()
      })
      (out_fmt, out)
    }
    _ =>
      fail("restricted: MJPEG encoder does not support pixel format \{pixel_format}")
  }
}

///|
/// Decode every video frame, apply an optional `-vf` filter chain, and encode
/// the pictures as a concatenated MJPEG stream. Returns the stream plus the
/// encoded picture dimensions.
pub fn video_to_mjpeg_stream(
  data : Bytes,
  filter : String,
  max_frames~ : Int32 = 0,
) -> (Bytes, Int32, Int32) raise {
  let (info, frames) = video_decode_frames(data)
  guard !frames.is_empty() else {
    fail("restricted: video contains no frames")
  }
  let src_width = video_info_int(info, "width")
  let src_height = video_info_int(info, "height")
  let src_pix_fmt = video_info_string(info, "pixel_format")
  let mut out_width = 0
  let mut out_height = 0
  let mut out_pix_fmt = ""
  let out : Array[Byte] = []
  let frame_count = if max_frames > 0 && max_frames < frames.length() {
    max_frames
  } else {
    frames.length()
  }
  for idx in 0..<frame_count {
    let frame = frames[idx]
    let (frame_width, frame_height, frame_pix_fmt, frame_bytes) = if filter == "" {
      (src_width, src_height, src_pix_fmt, frame)
    } else {
      let (filtered_info, filtered_bytes) = filter_video_frame(
        frame, src_width, src_height, src_pix_fmt, filter,
      )
      (
        video_info_int(filtered_info, "width"),
        video_info_int(filtered_info, "height"),
        video_info_string(filtered_info, "pixel_format"),
        filtered_bytes,
      )
    }
    if out_width == 0 {
      out_width = frame_width
      out_height = frame_height
      out_pix_fmt = frame_pix_fmt
    } else if frame_width != out_width ||
      frame_height != out_height ||
      frame_pix_fmt != out_pix_fmt {
      fail("restricted: video filter produced inconsistent frame format")
    }
    let (encode_fmt, encode_bytes) = mjpeg_encoder_input(
      frame_pix_fmt, frame_width, frame_height, frame_bytes,
    )
    let jpeg = encode_image(
      "jpeg", encode_fmt, frame_width, frame_height, encode_bytes, quality=80,
    )
    out.append(jpeg.to_array())
  }
  (Bytes::from_array(out), out_width, out_height)
}

///|
/// Convert a video input to another container/codec. `-c:v copy` keeps the
/// source bitstream; `-c:v mjpeg` decodes frames, optionally applies `-vf`,
/// and re-encodes them as JPEG pictures.
pub fn video_convert_filtered(
  data : Bytes,
  format : String,
  codec : String,
  filter : String,
  frame_ms~ : Int32 = 40,
  max_frames~ : Int32 = 0,
) -> Bytes raise {
  if frame_ms <= 0 {
    fail("restricted: frame rate must be positive")
  }
  if codec == "mjpeg" || codec == "jpeg" {
    let (raw, width, height) = video_to_mjpeg_stream(
      data, filter, max_frames=max_frames,
    )
    return match format {
      "mjpeg" | "mjpg" => raw
      "avi" => mjpeg_to_avi(raw, frame_ms)
      "matroska" | "mkv" => mjpeg_to_mkv(raw, frame_ms)
      "mp4" => images_to_mp4("mjpeg", width, height, raw, frame_ms)
      _ =>
        fail(
          "restricted: MJPEG re-encoding does not support output format \{format}",
        )
    }
  }
  if codec != "" && codec != "copy" {
    fail(
      "restricted: video codec \{codec} is not supported (use -c:v copy or -c:v mjpeg)",
    )
  }
  if filter != "" {
    fail("restricted: video filter requires -c:v mjpeg")
  }
  if max_frames > 0 || frame_ms != 40 {
    fail("restricted: -frames:v and -r require -c:v mjpeg")
  }
  let target = match format {
    "mkv" | "matroska" => "matroska"
    "m4v" | "mp4" => "m4v"
    other => other
  }
  let source = video_container_kind(data)
  match (source, target) {
    ("mkv", "mjpeg") => mkv_to_mjpeg(data)
    ("mkv", "m4v") => mkv_to_m4v(data)
    ("mkv", "png") => mkv_to_png(data)
    ("mkv", "ivf") | ("mkv", "webm") => webm_to_ivf(data)
    ("ivf", "webm") => ivf_to_webm(data)
    ("mpeg", "matroska") => mpeg_to_mkv(data)
    ("mpeg", "avi") => mpeg_to_avi(data)
    ("mpeg", "lxf") => mpeg_to_lxf(data)
    ("mpeg4", "matroska") => mpeg4_to_mkv(data)
    ("mpeg4", "avi") => mpeg4_to_avi(data)
    ("mjpeg", "matroska") => mjpeg_to_mkv(data, 40)
    ("mjpeg", "avi") => mjpeg_to_avi(data, 40)
    ("mjpeg", "lxf") => mjpeg_to_lxf(data)
    ("dv", "avi") => dv_to_avi(data)
    ("dv", "lxf") => dv_to_lxf(data)
    _ =>
      fail(
        "restricted: video conversion from \{source} to \{target} is not supported",
      )
  }
}
