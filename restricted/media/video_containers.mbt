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