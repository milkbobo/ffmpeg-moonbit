// DVB Opus MPEG-TS control-header parsing, moved from libavformat
// (playback_ts_opus.mbt) on 2026-12-09. Covers the transport-only control
// header (sync 0x7FE0, Xiph lacing, optional trims and control extension)
// and the OpusHead synthesis for DVB channel configurations 0-8, following
// FFmpeg 9.0.3 `libavformat/mpegts.c`. The TS packet handling and the audio
// track indexing stay in the facade.
// Copyright (c) 2002-2003 Fabrice Bellard
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Big-endian u16 read, matching `ts_rb16` in `patented/format_decode`;
/// inlined because this pending-review package must not depend on the
/// patented package (the reverse dependency already exists).
fn ts_opus_rb16(data : BytesView, off : Int32) -> Int32 {
  (data[off].to_int() << 8) | data[off + 1].to_int()
}

///|
/// Synthesize OpusHead from DVB Opus configurations 0–8
/// (mpegts.c's opus_stream_cnt and opus_channel_map).
pub fn ts_opus_head(code : Int32) -> Bytes? {
  if code < 0 || code > 8 {
    return None
  }
  let channels = if code == 0 { 2 } else { code }
  let family = if code == 0 { 255 } else if code > 2 { 1 } else { 0 }
  let head = b"OpusHead\x01".to_array()
  head.push(channels.to_byte())
  head.append(b"\x00\x00\x80\xbb\x00\x00\x00\x00".to_array())
  head.push(family.to_byte())
  if family != 0 {
    let coupled = [1, 0, 1, 1, 2, 2, 2, 3, 3][code]
    let mapping = [
        b"\x00", b"\x00\x01", b"\x00\x02\x01", b"\x00\x01\x02\x03", b"\x00\x04\x01\x02\x03",
        b"\x00\x04\x01\x02\x03\x05", b"\x00\x04\x01\x02\x03\x05\x06", b"\x00\x06\x01\x02\x03\x04\x05\x07",
      ][channels - 1]
    head.push((channels - coupled).to_byte())
    head.push(coupled.to_byte())
    head.append(mapping.to_array())
  }
  Some(Bytes::from_array(head))
}

///|
pub struct TsOpusControl {
  payload_start : Int32
  payload_end : Int32
  trim_start : Int32
  trim_end : Int32
}

///|
/// Parse the transport-only control header, including the Xiph-laced
/// payload length, optional trims and optional control extension.
pub fn ts_opus_control(data : BytesView) -> Result[TsOpusControl, String] {
  if data.length() < 3 || (ts_opus_rb16(data, 0) & 0xFFE0) != 0x7FE0 {
    return Err("mpegts: invalid Opus control header")
  }
  let flags = data[1].to_int()
  let mut pos = 2
  let mut size = 0
  while pos < data.length() {
    let value = data[pos].to_int()
    pos += 1
    if value > data.length() - pos - size {
      return Err("mpegts: truncated Opus payload")
    }
    size += value
    if value < 255 {
      break
    }
  }
  let mut trim_start = 0
  let mut trim_end = 0
  if (flags & 0x10) != 0 {
    if data.length() - pos < 2 {
      return Err("mpegts: truncated Opus start trim")
    }
    trim_start = ts_opus_rb16(data, pos)
    pos += 2
  }
  if (flags & 0x08) != 0 {
    if data.length() - pos < 2 {
      return Err("mpegts: truncated Opus end trim")
    }
    trim_end = ts_opus_rb16(data, pos)
    pos += 2
  }
  if (flags & 0x04) != 0 {
    if pos >= data.length() {
      return Err("mpegts: truncated Opus control extension")
    }
    let length = data[pos].to_int()
    pos += 1
    if length > data.length() - pos {
      return Err("mpegts: truncated Opus control extension")
    }
    pos += length
  }
  if size == 0 || size > data.length() - pos {
    return Err("mpegts: truncated or empty Opus payload")
  }
  Ok({ payload_start: pos, payload_end: pos + size, trim_start, trim_end, })
}

///|
/// Index DVB Opus units without depending on the TS playback layer.
pub fn ts_opus_index(es : Bytes, extra : Bytes) -> Result[Array[(Int32, Int32, Int32)], String] {
  let head = match @opus_shared.opus_parse_head(extra) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let frames : Array[(Int32, Int32, Int32)] = []
  let mut pos = 0
  while pos < es.length() {
    let control = match ts_opus_control(es[pos:]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let end = pos + control.payload_end
    let payload = es[pos + control.payload_start:end].to_owned()
    let samples = match head.parse_packet(payload) {
      Ok(v) => v[0].packet.total_samples
      Err(e) => return Err("mpegts: " + e)
    }
    if control.trim_start + control.trim_end > samples {
      return Err("mpegts: Opus trim exceeds packet duration")
    }
    // Keep the control header with this packet so the decoder can apply
    // the trim to the exact frame, including trims at splice boundaries.
    frames.push((pos, end, samples))
    pos = end
  }
  Ok(frames)
}
