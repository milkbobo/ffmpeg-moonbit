// Moved to pending_review/format_decode on 2026-12-08.
///|
/// Native TAK demuxer: metadata, frame synchronization and indexing.

///|
///
/// Copyright (c) 2012 Paul B Mahol
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub struct TakTrack {
  info : @pending_audio_decode.TakStreamInfo
  extradata : Bytes
  frames : Array[RawAudioFrame]
  total_samples : Int64
  data_end : Int64
}

///|
fn tak_demux_rl24(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16)
}

///|
fn tak_demux_le64(data : Bytes, off : Int32) -> UInt64 {
  let mut value = 0UL
  for i in 0..<8 {
    value = value | (data[off + i].to_uint64() << (i * 8))
  }
  value
}

///|
fn tak_demux_copy_info(
  info : @pending_audio_decode.TakStreamInfo,
) -> @pending_audio_decode.TakStreamInfo {
  info.copy()
}

///|
/// Index a native TAK file. Frame boundaries require a valid frame-header
/// CRC; payload CRC is checked by the decoder when `verify_crc` is enabled.
///
/// # Example
/// ```mbt check
/// test {
///   assert_true(@format_decode.av_tak_open(b"") is Err(_))
/// }
/// ```
pub fn av_tak_open(
  data : Bytes,
  verify_crc~ : Bool = false,
) -> Result[TakTrack, String] {
  let has_container = data.length() >= 4 && data[:4].to_owned() == b"tBaK"
  let mut pos = if has_container { 4 } else { 0 }
  let mut info : @pending_audio_decode.TakStreamInfo? = None
  let mut extradata : Bytes = b""
  let mut last_frame_end : Int64? = None
  let mut metadata_end = if has_container { -1 } else { 0 }
  if has_container {
    while pos + 4 <= data.length() {
      let kind = data[pos].to_int() & 0x7F
      let size = tak_demux_rl24(data, pos + 1)
      pos += 4
      if kind == 0 {
        metadata_end = pos
        break
      }
      if size < 3 || size > data.length() - pos {
        return Err("tak: truncated metadata block")
      }
      let payload_size = size - 3
      let payload = data[pos:pos + payload_size].to_owned()
      if verify_crc && !@pending_audio_decode.tak_crc_valid(data[pos:pos + size]) {
        return Err("tak: metadata CRC mismatch")
      }
      if kind == 1 {
        if info is Some(_) {
          return Err("tak: duplicate stream info")
        }
        let parsed = match @pending_audio_decode.tak_parse_streaminfo(payload[:]) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
        if parsed.codec != 2 ||
          parsed.data_type != 0 ||
          parsed.channels < 1 ||
          parsed.channels > 2 ||
          parsed.bps != 16 {
          return Err("tak: unsupported stream format")
        }
        info = Some(parsed)
        extradata = payload
      } else if kind == 7 {
        if size != 11 {
          return Err("tak: invalid last-frame metadata")
        }
        let value = tak_demux_le64(payload, 0)
        let frame_pos = (value & 0xFFFFFFFFFFUL).reinterpret_as_int64()
        let frame_size = (value >> 40).reinterpret_as_int64()
        if frame_pos < 0L ||
          frame_size < 0L ||
          frame_pos > 0x7fffffffffffffffL - frame_size {
          return Err("tak: invalid last-frame position")
        }
        last_frame_end = Some(frame_pos + frame_size)
      } else if kind == 6 {
        if size != 19 {
          return Err("tak: invalid MD5 metadata")
        }
      }
      pos += size
    }
    if metadata_end < 0 {
      return Err("tak: missing metadata terminator")
    }
  }
  let mut stream = info
  let data_end = match last_frame_end {
    Some(value) => value + metadata_end.to_int64()
    None => data.length().to_int64()
  }
  if data_end < metadata_end.to_int64() || data_end > data.length().to_int64() {
    return Err("tak: invalid data end")
  }
  let limit = data_end.to_int()
  let starts : Array[Int32] = []
  let mut cursor = metadata_end
  while cursor + 1 < limit {
    if data[cursor] == b'\xFF' && data[cursor + 1] == b'\xA0' {
      let base = match stream {
        Some(value) => value.copy()
        None => @pending_audio_decode.TakStreamInfo::empty()
      }
      let candidate = base
      let header_size = match
        @pending_audio_decode.tak_parse_frame_header(data[cursor:limit], candidate) {
        Ok(value) => value
        Err(_) => {
          cursor += 1
          continue
        }
      }
      if cursor + header_size <= limit &&
        @pending_audio_decode.tak_crc_valid(data[cursor:cursor + header_size]) {
        match stream {
          None =>
            if (candidate.flags & 2) != 0 &&
              candidate.codec == 2 &&
              candidate.data_type == 0 &&
              candidate.channels >= 1 &&
              candidate.channels <= 2 &&
              candidate.bps == 16 &&
              candidate.sample_rate > 0 &&
              candidate.frame_samples > 0 {
              stream = Some(candidate)
              starts.push(cursor)
            }
          Some(current) => {
            if current.sample_rate != candidate.sample_rate ||
              current.channels != candidate.channels ||
              current.bps != candidate.bps {
              return Err("tak: changing stream parameters is not supported")
            }
            starts.push(cursor)
          }
        }
      }
    }
    cursor += 1
  }
  guard !starts.is_empty() else { return Err("tak: no valid frames") }
  let stream = match stream {
    Some(value) => value
    None => return Err("tak: missing stream info")
  }
  let frames : Array[RawAudioFrame] = []
  let mut pts = 0L
  for i, start in starts {
    let end = if i + 1 < starts.length() { starts[i + 1] } else { limit }
    let frame_info = tak_demux_copy_info(stream)
    let header_size = match
      @pending_audio_decode.tak_parse_frame_header(data[start:end], frame_info) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    if end - start < header_size + 3 {
      return Err("tak: truncated frame")
    }
    let duration = if frame_info.last_frame_samples != 0 {
      frame_info.last_frame_samples
    } else {
      frame_info.frame_samples
    }
    if duration <= 0 || duration > 16384 {
      return Err("tak: invalid frame duration")
    }
    frames.push({
      pos: start.to_int64(),
      size: end - start,
      pts,
      duration,
      is_keyframe: (frame_info.flags & 2) != 0,
    })
    pts += duration.to_int64()
  }
  let total = if stream.samples > 0L { stream.samples } else { pts }
  if pts != total {
    return Err("tak: frame sample count mismatch")
  }
  Ok({ info: stream, extradata, frames, total_samples: total, data_end, })
}

///|
pub fn probe_tak(pd : ProbeData) -> Int32 {
  if pd.buf.length() >= 4 && pd.buf[:4].to_owned() == b"tBaK" {
    probe_score_extension
  } else {
    0
  }
}
