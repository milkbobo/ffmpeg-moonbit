///|
/// Shared MPEG-TS DVB Opus access-unit parsing for the stream-copy remuxers.
/// Each PES payload starts with the DVB Opus control header; the payload is
/// the raw Opus packet. Leading `start_trim` samples become pre-skip and
/// trailing `end_trim` samples become the trailing discard.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct TsOpusRemuxPlan {
  channels : Int32
  /// OpusHead with the accumulated pre-skip patched into bytes 10..11.
  head : Bytes
  pre_skip : Int32
  discard : Int32
  total_samples : Int64
  packets : Array[Bytes]
  samples : Array[Int32]
}

///|
fn ts_opus_remux_head(code : Int32, pre_skip : Int32) -> Bytes? {
  match ts_opus_head(code) {
    Some(head) => {
      if head.length() < 12 {
        return None
      }
      let out = head.to_array()
      out[10] = (pre_skip & 0xFF).to_byte()
      out[11] = ((pre_skip >> 8) & 0xFF).to_byte()
      Some(Bytes::from_array(out))
    }
    None => None
  }
}

///|
/// Parse the DVB Opus units of one MPEG-TS audio stream and split the
/// per-access-unit trims into Matroska/MP4 style pre-skip and trailing
/// discard. Trims on middle access units (splice edits) are rejected
/// because the target containers trim only the stream boundaries.
fn ts_opus_remux_plan(
  stream : TsStream,
  audio_packets : Array[TsPacket],
) -> Result[TsOpusRemuxPlan, String] {
  let code = match stream.opus_channel_config {
    Some(v) => v
    None => return Err("remux: TS Opus stream has no DVB channel configuration")
  }
  let head0 = match ts_opus_head(code) {
    Some(v) => v
    None => return Err("remux: invalid TS Opus channel configuration")
  }
  let parsed_head = match @libavcodec.opus_parse_head(head0) {
    Ok(v) => v
    Err(_) => return Err("remux: invalid TS OpusHead")
  }
  if parsed_head.channels < 1 || parsed_head.channels > 2 {
    return Err("remux: MPEG-TS Opus supports only mono or stereo audio")
  }
  if audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let packets : Array[Bytes] = []
  let samples : Array[Int32] = []
  let trim_starts : Array[Int32] = []
  let trim_ends : Array[Int32] = []
  let mut total = 0L
  for packet in audio_packets {
    let control = match ts_opus_control(packet.payload[:]) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid MPEG-TS Opus payload: \{e}")
    }
    if control.payload_end > packet.payload.length() {
      return Err("remux: invalid MPEG-TS Opus payload: truncated")
    }
    let raw = packet.payload[control.payload_start:control.payload_end].to_owned()
    let parsed = match @opus_shared.opus_parse_packet(raw) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    let n = parsed.total_samples()
    if control.trim_start + control.trim_end > n {
      return Err("remux: MPEG-TS Opus trim exceeds packet duration")
    }
    packets.push(raw)
    samples.push(n)
    trim_starts.push(control.trim_start)
    trim_ends.push(control.trim_end)
    total += n.to_int64()
  }
  let count = packets.length()
  let mut pre_skip = 0
  let mut lead = 0
  while lead < count && trim_starts[lead] > 0 {
    pre_skip += trim_starts[lead]
    lead += 1
  }
  let mut discard = 0
  let mut trail = count - 1
  while trail >= 0 && trim_ends[trail] > 0 {
    discard += trim_ends[trail]
    trail -= 1
  }
  for i in 0..<count {
    if (i >= lead && trim_starts[i] > 0) ||
      (i <= trail && trim_ends[i] > 0) {
      return Err("remux: MPEG-TS Opus has a mid-stream trim")
    }
  }
  if pre_skip > 65535 {
    return Err("remux: MPEG-TS Opus pre-skip exceeds 65535 samples")
  }
  let valid = total - pre_skip.to_int64() - discard.to_int64()
  if valid <= 0L {
    return Err("remux: MPEG-TS Opus stream has no presentation samples")
  }
  let head = match ts_opus_remux_head(code, pre_skip) {
    Some(v) => v
    None => return Err("remux: invalid TS Opus channel configuration")
  }
  Ok({
    channels: parsed_head.channels,
    head,
    pre_skip,
    discard,
    total_samples: total,
    packets,
    samples,
  })
}
