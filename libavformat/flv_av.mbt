///|
/// Video track of an FLV file.
pub struct FlvVideoStream {
  /// "h264", "hevc", "av1" or "vp9".
  codec : String
  /// Width and height from `onMetaData`; 0 when the file does not declare them.
  width : Int32
  height : Int32
  /// Decoder configuration as stored in the file (avcC, hvcC, av1C or vpcC).
  extradata : Bytes
  /// `framerate` from `onMetaData`; (0, 1) when absent.
  frame_rate_num : Int32
  frame_rate_den : Int32
  /// `videodatarate` from `onMetaData` in bits per second.
  bit_rate : Int64
}

///|
/// One demuxed packet in file order. Video packets keep the length-prefixed
/// layout of the file. `stream` is 0 for video and 1 for audio; timestamps are
/// milliseconds.
pub struct FlvPacket {
  stream : Int32
  pts : Int64
  dts : Int64
  keyframe : Bool
  data : Bytes
}

///|
/// An in-memory FLV file with at most one video and one audio track.
pub struct FlvFile {
  video : FlvVideoStream?
  /// Audio track parameters; `None` when the file has no audio.
  audio : FlvAudioDemux?
  /// Remaining entries of the `onMetaData` script tag as text.
  metadata : Array[(String, String)]
  /// Duration in seconds from `onMetaData`; 0 when absent.
  duration : Double
  packets : Array[FlvPacket]
}

///|
/// Values of the `onMetaData` script tag that describe the video track.
priv struct FlvMetaState {
  mut width : Int32
  mut height : Int32
  mut frame_rate : @libavutil.AVRational
  mut video_bit_rate : Int64
  mut duration : Double
  metadata : Array[(String, String)]
}

///|
fn flv_meta_initial() -> FlvMetaState {
  {
    width: 0,
    height: 0,
    frame_rate: @libavutil.av_make_q(0, 1),
    video_bit_rate: 0L,
    duration: 0.0,
    metadata: [],
  }
}

///|
/// Read a 16-bit or 32-bit length prefix followed by that many bytes of text.
fn flv_amf_string(
  data : Bytes,
  pos : Int32,
  end : Int32,
  long : Bool,
) -> Result[(Int32, String), String] {
  let width = if long { 4 } else { 2 }
  if pos + width > end {
    return Err("flv: truncated metadata")
  }
  let mut length = 0
  for i = 0; i < width; i = i + 1 {
    length = (length << 8) | data[pos + i].to_int()
  }
  let start = pos + width
  if length < 0 || start + length > end {
    return Err("flv: truncated metadata")
  }
  Ok((start + length, @utf8.decode_lossy(data[start:start + length])))
}

///|
fn flv_amf_number(data : Bytes, pos : Int32) -> Double {
  let mut bits = 0UL
  for i = 0; i < 8; i = i + 1 {
    bits = (bits << 8) | data[pos + i].to_uint64()
  }
  bits.reinterpret_as_double()
}

///|
fn flv_amf_skip(
  data : Bytes,
  pos : Int32,
  end : Int32,
  depth : Int32,
) -> Result[Int32, String] {
  if depth > 16 || pos >= end {
    return Err("flv: truncated metadata")
  }
  let kind = data[pos].to_int()
  let pos = pos + 1
  let fixed = fn(pos : Int32, count : Int32) -> Result[Int32, String] {
    if pos + count > end {
      Err("flv: truncated metadata")
    } else {
      Ok(pos + count)
    }
  }
  match kind {
    // Number, and the one-byte or empty types.
    0 => fixed(pos, 8)
    1 | 5 | 6 | 13 => fixed(pos, 1)
    2 =>
      match flv_amf_string(data, pos, end, false) {
        Ok(v) => Ok(v.0)
        Err(e) => Err(e)
      }
    12 =>
      match flv_amf_string(data, pos, end, true) {
        Ok(v) => Ok(v.0)
        Err(e) => Err(e)
      }
    3 => flv_amf_members(data, pos, end, depth)
    8 =>
      match fixed(pos, 4) {
        Ok(pos) => flv_amf_members(data, pos, end, depth)
        Err(e) => Err(e)
      }
    11 => fixed(pos, 10)
    10 =>
      // Strict array: 32-bit element count, then that many values.
      if pos + 4 > end {
        Err("flv: truncated metadata")
      } else {
        let count = flv_u32be(data, pos).reinterpret_as_int()
        let mut pos = pos + 4
        for _ in 0..<count {
          if pos >= end {
            return Err("flv: truncated metadata")
          }
          pos = match flv_amf_skip(data, pos, end, depth + 1) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
        }
        Ok(pos)
      }
    _ => Err("flv: unsupported AMF type \{kind}")
  }
}

///|
/// Skip the key/value members of an AMF0 object or ECMA array, ending at the
/// empty key followed by the object-end marker.
fn flv_amf_members(
  data : Bytes,
  pos : Int32,
  end : Int32,
  depth : Int32,
) -> Result[Int32, String] {
  let mut pos = pos
  while pos < end - 2 {
    let (next, key) = match flv_amf_string(data, pos, end, false) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if key.is_empty() {
      if next < end && data[next].to_int() == 9 {
        return Ok(next + 1)
      }
      return Err("flv: missing AMF object end")
    }
    pos = match flv_amf_skip(data, next, end, depth + 1) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  Err("flv: missing AMF object end")
}

///|
/// Keys of `onMetaData` that describe the streams and are not copied as tags.
fn flv_meta_reserved(key : String) -> Bool {
  key == "duration" ||
  key == "filesize" ||
  key == "width" ||
  key == "height" ||
  key == "videodatarate" ||
  key == "framerate" ||
  key == "videocodecid" ||
  key == "audiodatarate" ||
  key == "audiosamplerate" ||
  key == "audiosamplesize" ||
  key == "stereo" ||
  key == "audiocodecid" ||
  key == "datastream"
}

///|
/// Format a number the way FFmpeg stores metadata values (`%.f`).
fn flv_meta_number(value : Double) -> String {
  let rounded = if value < 0.0 {
    -(-value + 0.5).floor()
  } else {
    (value + 0.5).floor()
  }
  rounded.to_int64().to_string()
}

///|
/// Decode the `onMetaData` script tag body. Returns `None` when the tag is
/// too short or is not an object we can read.
fn flv_read_metadata(
  data : Bytes,
  body : Int32,
  end : Int32,
) -> Result[FlvMetaState?, String] {
  if end - body <= 14 || data[body].to_int() != 2 {
    return Ok(None)
  }
  let (pos, name) = match flv_amf_string(data, body + 1, end, false) {
    Ok(v) => v
    Err(_) => return Ok(None)
  }
  if name != "onMetaData" &&
    name != "onCuePoint" &&
    name != "|RtmpSampleAccess" {
    return Ok(None)
  }
  if pos >= end {
    return Err("flv: truncated metadata")
  }
  let kind = data[pos].to_int()
  let mut pos = pos + 1
  if kind == 8 {
    pos += 4
  } else if kind != 3 {
    return Ok(None)
  }
  let state = flv_meta_initial()
  // Members are consumed here so their values can be read; a value that is
  // not a number, boolean or string is skipped as a whole.
  while pos < end - 2 {
    let (next, key) = match flv_amf_string(data, pos, end, false) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if key.is_empty() {
      if next < end && data[next].to_int() == 9 {
        return Ok(Some(state))
      }
      return Err("flv: missing AMF object end")
    }
    if next >= end {
      return Err("flv: truncated metadata")
    }
    let value_type = data[next].to_int()
    let mut number : Double? = None
    let mut text : String? = None
    if value_type == 0 {
      if next + 9 > end {
        return Err("flv: truncated metadata")
      }
      number = Some(flv_amf_number(data, next + 1))
      pos = next + 9
    } else if value_type == 1 {
      if next + 2 > end {
        return Err("flv: truncated metadata")
      }
      number = Some(data[next + 1].to_int().to_double())
      pos = next + 2
    } else if value_type == 2 {
      let (after, value) = match flv_amf_string(data, next + 1, end, false) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      text = Some(value)
      pos = after
    } else {
      pos = match flv_amf_skip(data, next, end, 2) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
    match number {
      Some(value) if key == "duration" => state.duration = value.max(0.0)
      Some(value) if key == "videodatarate" && value >= 0.0 =>
        state.video_bit_rate = (value * 1024.0).to_int64()
      Some(value) if key == "framerate" =>
        state.frame_rate = @libavutil.av_d2q(value, 1000)
      Some(value) if key == "width" => state.width = value.to_int()
      Some(value) if key == "height" => state.height = value.to_int()
      _ => ()
    }
    if flv_meta_reserved(key) {
      continue
    }
    if number is Some(value) {
      let text = if value_type == 1 {
        if value != 0.0 { "true" } else { "false" }
      } else {
        flv_meta_number(value)
      }
      state.metadata.push((key, text))
    } else if text is Some(value) {
      state.metadata.push((key, value))
    }
  }
  Err("flv: missing AMF object end")
}

///|
/// Header of a video tag that carries coded data.
priv struct FlvVideoHead {
  /// "h264", "hevc", "av1" or "vp9".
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
fn flv_video_head(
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
  } else if (enhanced && fourcc == b"hvc1") ||
    (!enhanced && legacy_id == 12) {
    "hevc"
  } else if enhanced && fourcc == b"av01" {
    "av1"
  } else if enhanced && fourcc == b"vp09" {
    "vp9"
  } else {
    return Err("flv: unsupported video codec")
  }
  let keyframe = (flags & 0x70) == 0x10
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
/// Open legacy or Enhanced FLV with a video track and at most one audio track.
/// Video packets keep the file's length-prefixed layout and are meant to be
/// decoded with `FlvVideoStream::extradata`.
///
/// ```mbt check
/// test {
///   assert_true(@libavformat.av_flv_open(b"FLV") is Err("flv: invalid header"))
/// }
/// ```
pub fn av_flv_open(data : Bytes) -> Result[FlvFile, String] {
  guard flv_header_end(data) is Some(header_end) else {
    return Err("flv: invalid header")
  }
  let audio = match av_flv_audio_open(data) {
    Ok(v) => Some(v)
    Err(e) if e == "flv: no audio packets" => None
    Err(e) => return Err(e)
  }
  let audio_packets : Array[FlvAudioPacket] = match audio {
    Some(track) => track.packets
    None => []
  }
  let packets : Array[FlvPacket] = []
  let mut audio_index = 0
  let mut meta = flv_meta_initial()
  let mut video : FlvVideoStream? = None
  let mut pos = header_end + 4
  while pos + 11 <= data.length() {
    let tag = data[pos].to_int() & 31
    let size = flv_u24be(data, pos + 1)
    let dts = flv_u24be(data, pos + 4).to_int64() |
      (data[pos + 7].to_int64() << 24)
    let body = pos + 11
    if size < 0 || size > data.length() - body {
      break
    }
    let end = body + size
    let next = end + 4
    if next > data.length() {
      break
    }
    // Audio and video packets are merged in file order.
    while audio_index < audio_packets.length() &&
      audio_packets[audio_index].pos < body {
      let packet = audio_packets[audio_index]
      audio_index += 1
      packets.push({
        stream: 1,
        pts: packet.pts,
        dts: packet.pts,
        keyframe: true,
        data: data[packet.pos:packet.pos + packet.size].to_owned(),
      })
    }
    pos = next
    if tag == 18 {
      match flv_read_metadata(data, body, end) {
        Ok(Some(state)) => meta = state
        Ok(None) => ()
        Err(e) => return Err(e)
      }
      continue
    }
    if tag != 9 || size == 0 {
      continue
    }
    let head = match flv_video_head(data, body, end) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let head = match head {
      Some(v) => v
      None => continue
    }
    if video is Some(stream) && stream.codec != head.codec {
      return Err("flv: video codec changed midstream")
    }
    let mut payload = head.pos
    let mut pts = dts
    if head.has_cts {
      // Legacy H.264/HEVC tags carry a composition time before every payload,
      // sequence headers included.
      if end - payload < 3 {
        return Err("flv: truncated video tag")
      }
      // Composition time offset is a signed 24-bit value.
      let cts = (flv_u24be(data, payload) << 8) >> 8
      pts = dts + cts.to_int64()
      payload += 3
    }
    if head.pkt_type == 0 {
      // Later sequence headers only refresh in-band parameter sets.
      if video is None {
        video = Some(
          {
            codec: head.codec,
            width: 0,
            height: 0,
            extradata: data[payload:end].to_owned(),
            frame_rate_num: 0,
            frame_rate_den: 1,
            bit_rate: 0L,
          },
        )
      }
      continue
    }
    if payload >= end {
      continue
    }
    packets.push({
      stream: 0,
      pts,
      dts,
      keyframe: head.keyframe,
      data: data[payload:end].to_owned(),
    })
  }
  // The last audio tag has no later tag to trigger its flush.
  while audio_index < audio_packets.length() {
    let packet = audio_packets[audio_index]
    audio_index += 1
    packets.push({
      stream: 1,
      pts: packet.pts,
      dts: packet.pts,
      keyframe: true,
      data: data[packet.pos:packet.pos + packet.size].to_owned(),
    })
  }
  guard video is Some(stream) else { return Err("flv: no video track") }
  // Metadata may follow the first video tag, so the track description is
  // completed here.
  let duration = if meta.duration > 0.0 {
    meta.duration
  } else if packets.is_empty() {
    0.0
  } else {
    packets[packets.length() - 1].dts.to_double() / 1000.0
  }
  let video = {
    ..stream,
    width: meta.width,
    height: meta.height,
    frame_rate_num: meta.frame_rate.num,
    frame_rate_den: meta.frame_rate.den,
    bit_rate: meta.video_bit_rate,
  }
  Ok({ video: Some(video), audio, metadata: meta.metadata, duration, packets })
}
