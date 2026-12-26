///|
/// Minimal RealMedia (`.rm`/`.RMF`) video demuxer for the restricted package:
/// locates the `VIDO` video stream in `MDPR`, reads the RealVideo codec
/// fourcc, dimensions and extradata, walks the `DATA` packet records with
/// the same sync scanner as the ATRAC3 path and reassembles video frames
/// using FFmpeg's `rm_assemble_video_frame` slice layout. Frames are decoded
/// with the restricted RV10/RV20 decoder.
/// Copyright (c) 2000, 2001 Fabrice Bellard

///|
priv struct RmVideoInfo {
  stream_number : Int
  codec : String
  width : Int
  height : Int
  extra : Bytes
  packets_start : Int
  duration_ms : Int
  fps_fixed : Int
}

///|
priv struct RmVideoAssembler {
  mut slices : Int
  mut videobufsize : Int
  mut video_buf : Array[Byte]?
  mut videobufpos : Int
  mut curpic_num : Int
  mut cur_slice : Int
}

///|
fn rm_video_wl32(buf : Array[Byte], off : Int, value : Int) -> Unit {
  buf[off] = (value & 0xFF).to_byte()
  buf[off + 1] = ((value >> 8) & 0xFF).to_byte()
  buf[off + 2] = ((value >> 16) & 0xFF).to_byte()
  buf[off + 3] = ((value >> 24) & 0xFF).to_byte()
}

///|
/// `get_num` from FFmpeg `rmdec.c`: a 14-bit length when the high bits are
/// `01`, otherwise a 30-bit length formed from two 16-bit words.
fn rm_video_get_num(
  payload : Bytes,
  p : Int,
) -> (Int, Int) raise {
  guard p + 2 <= payload.length() else {
    fail("restricted: truncated RealMedia video packet")
  }
  let raw = (payload[p].to_int() << 8) | payload[p + 1].to_int()
  let n = raw & 0x7FFF
  if n >= 0x4000 {
    (n - 0x4000, 2)
  } else {
    guard p + 4 <= payload.length() else {
      fail("restricted: truncated RealMedia video packet")
    }
    let low = (payload[p + 2].to_int() << 8) | payload[p + 3].to_int()
    ((n << 16) | low, 4)
  }
}

///|
/// Parse `.RMF` header chunks (PROP/MDPR/DATA) and locate the first
/// supported RealVideo video stream (`RV10`, `RV20` or `RVTR`).
fn rm_parse_video_header(data : Bytes) -> RmVideoInfo raise {
  guard data.length() >= 8 && data[0:4] == b".RMF"[:] else {
    fail("restricted: expected a RealMedia .RMF file")
  }
  let tag_size = rm_u32be(data, 4)
  guard tag_size >= 8 && tag_size <= data.length() else {
    fail("restricted: invalid RealMedia file header size")
  }
  let mut pos = tag_size
  let mut data_off = 0
  let mut info : RmVideoInfo? = None
  let mut saw_video = false
  let mut duration_ms = 0
  let mut max_stream_duration_ms = 0
  let mut data_chunk_start = -1
  let mut data_ver = 0
  while pos + 10 <= data.length() {
    let chunk_start = pos
    let tag = rm_u32le(data, pos)
    let size = rm_u32be(data, pos + 4)
    let ver = rm_u16(data, pos + 8)
    if size < 10 || (ver != 0 && ver != 2) {
      fail("restricted: invalid RealMedia chunk header")
    }
    pos += 10
    if tag == rm_tag("PROP") {
      guard chunk_start + size <= data.length() && pos + 40 <= chunk_start + size else {
        fail("restricted: truncated RealMedia PROP chunk")
      }
      pos += 20
      duration_ms = rm_u32be(data, pos)
      pos += 4 // duration
      pos += 4 // preroll
      if ver == 0 {
        pos += 4 // index offset
      } else {
        pos += 8
      }
      data_off = rm_u32be(data, pos)
      pos += 4
      pos += 2 // number of streams
      pos += 2 // flags
      if pos < chunk_start + size {
        pos = chunk_start + size
      }
    } else if tag == rm_tag("CONT") {
      guard chunk_start + size <= data.length() else {
        fail("restricted: truncated RealMedia CONT chunk")
      }
      pos = chunk_start + size
    } else if tag == rm_tag("MDPR") {
      guard chunk_start + size <= data.length() &&
        pos + 26 <= chunk_start + size else {
        fail("restricted: truncated RealMedia MDPR chunk")
      }
      let bound = chunk_start + size
      let stream_number = rm_u16(data, pos)
      let stream_duration = rm_u32be(data, pos + 26)
      if stream_duration > max_stream_duration_ms {
        max_stream_duration_ms = stream_duration
      }
      pos += 30 // stream number + bitrate/times/duration fields
      pos = rm_str8(data, pos) // title
      pos = rm_str8(data, pos) // mime type
      guard pos + 4 <= bound else {
        fail("restricted: truncated RealMedia MDPR codec data")
      }
      let codec_size = rm_u32be(data, pos)
      pos += 4
      guard codec_size >= 0 && pos + codec_size <= bound else {
        fail("restricted: invalid RealMedia MDPR codec data size")
      }
      if codec_size >= 26 && pos + 26 <= bound &&
        data[pos + 4:pos + 8] == b"VIDO"[:] {
        saw_video = true
        if info is None {
          let fourcc = data[pos + 8:pos + 12]
          let codec = if fourcc == b"RV10"[:] {
            "rv10"
          } else if fourcc == b"RV20"[:] || fourcc == b"RVTR"[:] {
            "rv20"
          } else if fourcc == b"RV30"[:] {
            "rv30"
          } else if fourcc == b"RV40"[:] {
            "rv40"
          } else {
            ""
          }
          if codec != "" {
            let width = rm_u16(data, pos + 12)
            let height = rm_u16(data, pos + 14)
            let fps_fixed = rm_u32be(data, pos + 22)
            let extra = data[pos + 26:pos + codec_size].to_owned()
            if codec == "rv10" || codec == "rv20" {
              guard extra.length() >= 8 else {
                fail("restricted: truncated RealMedia RealVideo extradata")
              }
            } else if codec == "rv30" {
              guard extra.length() >= 2 else {
                fail("restricted: truncated RealMedia RealVideo extradata")
              }
            }
            guard width > 0 && height > 0 else {
              fail("restricted: RealMedia video stream has invalid dimensions")
            }
            info = Some({
              stream_number,
              codec,
              width,
              height,
              extra,
              packets_start: 0,
              duration_ms,
              fps_fixed,
            })
          }
        }
      }
      pos = bound
    } else if tag == rm_tag("DATA") {
      data_chunk_start = chunk_start
      data_ver = ver
      break
    } else {
      guard chunk_start + size <= data.length() else {
        fail("restricted: truncated RealMedia chunk")
      }
      pos = chunk_start + size
    }
  }
  guard data_chunk_start >= 0 else {
    fail("restricted: RealMedia file has no DATA chunk")
  }
  let track = match info {
    Some(value) => value
    None =>
      if saw_video {
        fail("restricted: unsupported RealMedia RealVideo codec")
      } else {
        fail("restricted: RealMedia file has no RealVideo stream")
      }
  }
  let mut p = pos
  guard p + 8 <= data.length() else {
    fail("restricted: truncated RealMedia DATA header")
  }
  p += 4 // number of packets
  let header = if data_ver == 0 { 18 } else { 30 }
  if data_ver == 2 {
    p += 12
  }
  p += 4 // next data header
  if data_off == 0 {
    data_off = p - header
  }
  let packets_start = data_off + header
  guard packets_start >= 0 && packets_start <= data.length() else {
    fail("restricted: invalid RealMedia DATA packet offset")
  }
  {
    ..track,
    packets_start,
    duration_ms: if max_stream_duration_ms > 0 {
      max_stream_duration_ms
    } else {
      track.duration_ms
    },
  }
}

///|
/// `rm_assemble_video_frame` from FFmpeg `rmdec.c`: append one assembled
/// frame packet (9-byte slice table + slices, as expected by the restricted
/// RealVideo decoder) and its keyframe flag when a record completes a frame.
fn rm_assemble_video_packet(
  asm : RmVideoAssembler,
  payload : Bytes,
  flags : Int,
  frames : Array[(Bytes, Bool)],
) -> Int raise {
  guard payload.length() >= 1 else {
    fail("restricted: empty RealMedia video record")
  }
  let mut p = 0
  let hdr = payload[p].to_int()
  p += 1
  let mut len = payload.length() - 1
  let kind = hdr >> 6
  let mut seq_no = 0
  let mut len2 = 0
  let mut pos_field = 0
  let mut pic_num = 0
  if kind != 3 {
    guard p + 1 <= payload.length() else {
      fail("restricted: truncated RealMedia video packet")
    }
    seq_no = payload[p].to_int()
    p += 1
    len -= 1
  }
  if kind != 1 {
    let (first_len, used1) = rm_video_get_num(payload, p)
    p += used1
    len -= used1
    len2 = first_len
    let (second_len, used2) = rm_video_get_num(payload, p)
    p += used2
    len -= used2
    pos_field = second_len
    guard p + 1 <= payload.length() else {
      fail("restricted: truncated RealMedia video packet")
    }
    pic_num = payload[p].to_int()
    p += 1
    len -= 1
  }
  if len < 0 {
    return 0
  }
  let key = (flags & 2) != 0
  if (kind & 1) != 0 {
    let mut take = len
    if kind == 3 {
      take = len2
    }
    if take < 0 || take > len || p + take > payload.length() {
      return len
    }
    let frame = Array::make(take + 9, b'\x00')
    frame[1] = b'\x01'
    for i in 0..<take {
      frame[9 + i] = payload[p + i]
    }
    frames.push((Bytes::from_array(frame), key))
    return len - take
  }
  if (seq_no & 0x7F) == 1 || asm.curpic_num != pic_num {
    asm.slices = ((hdr & 0x3F) << 1) + 1
    asm.videobufsize = len2 + 8 * asm.slices + 1
    asm.video_buf = Some(Array::make(asm.videobufsize, b'\x00'))
    asm.videobufpos = 8 * asm.slices + 1
    asm.cur_slice = 0
    asm.curpic_num = pic_num
  }
  let mut take = len
  if kind == 2 {
    take = if len < pos_field { len } else { pos_field }
  }
  asm.cur_slice += 1
  if asm.cur_slice > asm.slices {
    return len
  }
  let buf = match asm.video_buf {
    Some(b) => b
    None => return len
  }
  rm_video_wl32(buf, 8 * asm.cur_slice - 7, 1)
  rm_video_wl32(
    buf,
    8 * asm.cur_slice - 3,
    asm.videobufpos - 8 * asm.slices - 1,
  )
  if asm.videobufpos + take > asm.videobufsize ||
    p + take > payload.length() {
    return len
  }
  for i in 0..<take {
    buf[asm.videobufpos + i] = payload[p + i]
  }
  asm.videobufpos += take
  let rem = len - take
  if kind == 2 || asm.videobufpos == asm.videobufsize {
    buf[0] = (asm.cur_slice - 1).to_byte()
    let payload_len = asm.videobufpos - 1 - 8 * asm.slices
    if payload_len < 0 {
      return rem
    }
    let out = Array::make(
      1 + 8 * asm.cur_slice + payload_len,
      b'\x00',
    )
    for i in 0..<(1 + 8 * asm.cur_slice) {
      out[i] = buf[i]
    }
    for i in 0..<payload_len {
      out[1 + 8 * asm.cur_slice + i] = buf[1 + 8 * asm.slices + i]
    }
    asm.video_buf = None
    asm.slices = 0
    frames.push((Bytes::from_array(out), key))
  }
  rem
}

///|
/// Collect assembled RealMedia video frame packets by scanning `DATA`
/// records from the first packet offset (same record/sync layout as the
/// ATRAC3 path). Truncated trailing records stop the scan.
fn rm_collect_video_frames(
  data : Bytes,
  info : RmVideoInfo,
) -> Array[(Bytes, Bool)] raise {
  let frames : Array[(Bytes, Bool)] = []
  let asm : RmVideoAssembler = {
    slices: 0,
    videobufsize: 0,
    video_buf: None,
    videobufpos: 0,
    curpic_num: -1,
    cur_slice: 0,
  }
  let mut pos = info.packets_start
  while pos < data.length() {
    let mut state : UInt = 0xFFFFFFFFU
    let mut len = -1
    while pos < data.length() {
      state = (state << 8) + data[pos].to_uint()
      pos += 1
      if state <= 0xFFFFU && state > 12U {
        len = (state - 12U).reinterpret_as_int()
        break
      }
    }
    if len < 0 || pos + 8 > data.length() {
      break
    }
    let stream_number = rm_u16(data, pos)
    pos += 2
    pos += 4 // timestamp
    pos += 1 // mlti
    let flags = data[pos].to_int()
    pos += 1
    guard len >= 0 && pos + len <= data.length() else {
      break
    }
    let payload = data[pos:pos + len].to_owned()
    pos += len
    if stream_number == info.stream_number {
      let mut slice = payload
      let mut rem = rm_assemble_video_packet(asm, slice, flags, frames)
      while rem > 0 && rem < slice.length() {
        let consumed = slice.length() - rem
        slice = slice[consumed:].to_owned()
        rem = rm_assemble_video_packet(asm, slice, flags, frames)
      }
    }
  }
  frames
}

///|
/// Decode every video frame of the RealVideo stream in a RealMedia `.rm`
/// file (RV10, RV20, RV30 or RV40 with the standard slice table layout).
/// Returns the summary (`format`, `codec`, `width`, `height`,
/// `pixel_format`, `frame_count`) and packed planar yuv420p frames.
pub fn realmedia_video_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let track = rm_parse_video_header(data)
  let packets = rm_collect_video_frames(data, track)
  guard !packets.is_empty() else {
    fail("restricted: RealMedia video stream has no frames")
  }
  let frames : Array[Bytes] = []
  if track.codec == "rv10" || track.codec == "rv20" {
    let decoder = if track.codec == "rv10" {
      @realvideo.RvDecoder::new_rv10(track.width, track.height, track.extra)
    } else {
      @realvideo.RvDecoder::new_rv20(track.width, track.height, track.extra)
    }
    guard decoder.error_count() == 0 else {
      fail("restricted: invalid RealMedia RealVideo header")
    }
    for (packet, _key) in packets {
      for frame in decoder.decode(packet) {
        frames.push(frame.data)
      }
    }
    for frame in decoder.flush() {
      frames.push(frame.data)
    }
  } else {
    let decoder = if track.codec == "rv30" {
      @realvideo.Rv34Decoder::new_rv30(track.width, track.height, track.extra)
    } else {
      @realvideo.Rv34Decoder::new_rv40(track.width, track.height, track.extra)
    }
    guard decoder.error_count() == 0 else {
      fail("restricted: invalid RealMedia RealVideo header")
    }
    for (packet, _key) in packets {
      for frame in decoder.decode(packet) {
        frames.push(frame.data)
      }
    }
    for frame in decoder.flush() {
      frames.push(frame.data)
    }
  }
  guard !frames.is_empty() else {
    fail("restricted: RealMedia video stream has no decoded frames")
  }
  let info : Json = {
    "format": "rm",
    "codec": track.codec,
    "width": track.width,
    "height": track.height,
    "pixel_format": "yuv420p",
    "frame_count": frames.length(),
  }
  (info, frames)
}
