// Moved to the restricted format_encode package on 2026-12-08.
///|
/// Minimal FLV writer with one H.264 or HEVC video track, an optional AAC-LC,
/// MP3 or Enhanced FLV Opus audio track and an `onMetaData` script tag. Video
/// packets are given
/// in the length-prefixed (AVCC) layout; use `flv_annexb_to_avcc` for Annex B
/// input.
///
/// Deviation from FFmpeg: the Enhanced FLV `colorInfo` tag is written with an
/// empty `colorConfig`, so HDR and colour description metadata is not carried.
/// Copyright (c) 2003 The FFmpeg Project
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub(all) struct FlvAvMuxer {
  hevc : Bool
  /// "h264" (legacy AVC tags), "hevc", "vp9" or "av1" (Enhanced FLV).
  video_codec : String
  width : Int32
  height : Int32
  /// Decoder configuration (avcC or hvcC) written as the sequence header.
  extradata : Bytes
  video_bit_rate : Int64
  audio_bit_rate : Int64
  /// Average frame rate; (0, 1) omits the `framerate` metadata entry.
  frame_rate_num : Int32
  frame_rate_den : Int32
  /// 0 when the file has no audio track.
  sample_rate : Int32
  channels : Int32
  /// AudioSpecificConfig of the AAC-LC track.
  aac_asc : Bytes
  /// OpusHead of the Enhanced FLV Opus track.
  opus_head : Bytes
  /// "aac" (sound format 10), "mp3" (sound format 2) or "opus" (Enhanced
  /// FLV fourCC "Opus").
  audio_codec : String
  tags : Array[(String, String)]
  /// Duration known before the first packet, e.g. from an input file. It is
  /// written first and replaced by the measured duration in `finish`.
  initial_duration : Double
  out : Array[Byte]
  mut duration_offset : Int
  mut filesize_offset : Int
  /// Largest `pts + duration` over all packets, in milliseconds counted from
  /// the first packet's DTS.
  mut duration_ms : Int64
  /// DTS of the first packet; `-0x7fffffffffffffffL` until the first packet.
  mut first_dts : Int64
  /// HEVC only: the `colorInfo` tag still has to be written.
  mut color_info_pending : Bool
  mut last_video_dts : Int64
}

///|
/// Create the writer and emit the file header, `onMetaData` and the sequence
/// headers, as FFmpeg does in `flv_write_header`. `video_codec` selects
/// "h264" (default), "hevc", "vp9" or "av1"; `hevc=true` keeps the older
/// spelling of "hevc". VP9 and AV1 use Enhanced FLV video tags whose
/// sequence header carries the vpcC/av1C payload. A positive `sample_rate`
/// adds an audio track: AAC-LC described by `aac_asc` (default), raw MP3
/// frames when `audio_codec` is "mp3", or Enhanced FLV Opus described by
/// `opus_head` when `audio_codec` is "opus".
pub fn flv_av_muxer_new(
  width : Int32,
  height : Int32,
  extradata : Bytes,
  video_bit_rate~ : Int64 = 0L,
  hevc~ : Bool = false,
  video_codec~ : String = "",
  frame_rate~ : (Int32, Int32) = (0, 1),
  sample_rate~ : Int32 = 0,
  channels~ : Int32 = 2,
  aac_asc~ : Bytes = b"",
  opus_head~ : Bytes = b"",
  audio_codec~ : String = "aac",
  audio_bit_rate~ : Int64 = 0L,
  initial_duration~ : Double = 0.0,
  tags~ : Array[(String, String)] = [],
) -> Result[FlvAvMuxer, String] {
  let has_audio = sample_rate > 0
  let audio_ok = audio_codec == "aac" ||
    audio_codec == "mp3" ||
    audio_codec == "opus"
  let codec = if video_codec != "" {
    video_codec
  } else if hevc {
    "hevc"
  } else {
    "h264"
  }
  let video_ok = codec == "h264" ||
    codec == "hevc" ||
    codec == "vp9" ||
    codec == "av1"
  let min_extra = match codec {
    "hevc" => 23
    "vp9" | "av1" => 4
    _ => 7
  }
  let is_hevc = codec == "hevc"
  if width <= 0 ||
    height <= 0 ||
    !video_ok ||
    extradata.length() < min_extra ||
    video_bit_rate < 0L ||
    audio_bit_rate < 0L ||
    frame_rate.0 < 0 ||
    frame_rate.1 <= 0 ||
    sample_rate < 0 ||
    (
      has_audio &&
      (!audio_ok ||
        (audio_codec == "aac" && aac_asc.is_empty()) ||
        (audio_codec == "opus" &&
          (opus_head.length() < 19 ||
            opus_head[0:8].to_owned() != b"OpusHead" ||
            opus_head[8].to_int() != 1 ||
            opus_head[9].to_int() != channels)) ||
        (channels != 1 && channels != 2))
    ) {
    return Err("EINVAL: invalid FLV parameters")
  }
  let muxer : FlvAvMuxer = {
    hevc: is_hevc,
    video_codec: codec,
    width,
    height,
    extradata,
    video_bit_rate,
    audio_bit_rate,
    frame_rate_num: frame_rate.0,
    frame_rate_den: frame_rate.1,
    sample_rate,
    channels: if has_audio { channels } else { 2 },
    aac_asc,
    opus_head: if has_audio { opus_head } else { b"" },
    audio_codec: if has_audio { audio_codec } else { "aac" },
    tags,
    initial_duration,
    out: [],
    duration_offset: 0,
    filesize_offset: 0,
    duration_ms: 0L,
    first_dts: -0x7fffffffffffffffL,
    color_info_pending: is_hevc,
    last_video_dts: 0L,
  }
  for byte in b"FLV\x01" {
    muxer.out.push(byte)
  }
  muxer.out.push(if has_audio { 5 } else { 1 })
  aiff_mux_u32be(muxer.out, 9U)
  aiff_mux_u32be(muxer.out, 0U)
  match muxer.write_metadata() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  match muxer.write_sequence_headers() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  Ok(muxer)
}

///|
/// Check the DTS order and record the running duration of one packet. Like
/// FFmpeg, the duration counts from the first packet, so timestamps are taken
/// relative to the first packet's DTS.
fn FlvAvMuxer::account(
  self : FlvAvMuxer,
  dts : Int64,
  pts : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if self.first_dts == -0x7fffffffffffffffL {
    self.first_dts = dts
  }
  if dts < self.first_dts {
    return Err("EINVAL: FLV packets are not in DTS order")
  }
  self.duration_ms = self.duration_ms.max(
    pts - self.first_dts + duration_ms.to_int64(),
  )
  Ok(())
}

///|
/// Write one H.264 or HEVC access unit in length-prefixed layout. `pts_ms`
/// defaults to `dts_ms`; the difference is stored as the composition time.
pub fn FlvAvMuxer::write_video(
  self : FlvAvMuxer,
  packet : Bytes,
  dts_ms : Int64,
  pts_ms~ : Int64 = -0x7fffffffffffffffL,
  keyframe~ : Bool = false,
  duration_ms~ : Int32 = 0,
) -> Result[Unit, String] {
  let pts = if pts_ms == -0x7fffffffffffffffL { dts_ms } else { pts_ms }
  if packet.is_empty() ||
    duration_ms < 0 ||
    packet.length() >= 0xffffff - 5 ||
    pts - dts_ms < -8388608L ||
    pts - dts_ms > 8388607L {
    return Err("EINVAL: invalid FLV video packet")
  }
  match self.account(dts_ms, pts, duration_ms) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  self.last_video_dts = self.last_video_dts.max(dts_ms)
  if self.color_info_pending {
    self.color_info_pending = false
    match flv_mux_tag(self.out, 9, dts_ms, flv_hevc_color_info) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  }
  let body : Array[Byte] = []
  let frame_type = if keyframe { 0x10 } else { 0x20 }
  if self.video_codec == "hevc" {
    // CodedFramesX omits the composition time when DTS equals PTS.
    let coded_frames = pts != dts_ms
    body.push((0x80 | (if coded_frames { 1 } else { 3 }) | frame_type).to_byte())
    for byte in b"hvc1" {
      body.push(byte)
    }
    if coded_frames {
      flv_mux_u24(body, (pts - dts_ms).to_int())
    }
  } else if self.video_codec == "h264" {
    body.push((7 | frame_type).to_byte())
    body.push(1) // AVC NALU
    flv_mux_u24(body, (pts - dts_ms).to_int())
  } else {
    // Enhanced FLV CodedFrames has no composition time for VP9/AV1.
    body.push((0x80 | 1 | frame_type).to_byte())
    let fourcc = if self.video_codec == "av1" { b"av01" } else { b"vp09" }
    for byte in fourcc {
      body.push(byte)
    }
  }
  for byte in packet {
    body.push(byte)
  }
  flv_mux_tag(self.out, 9, dts_ms, Bytes::from_array(body))
}

///|
/// Write one raw AAC access unit, one MP3 frame or one raw Opus packet.
pub fn FlvAvMuxer::write_audio(
  self : FlvAvMuxer,
  packet : Bytes,
  dts_ms : Int64,
  duration_ms~ : Int32 = 0,
) -> Result[Unit, String] {
  let header_len = if self.audio_codec == "opus" { 5 } else { 2 }
  if self.sample_rate <= 0 ||
    packet.is_empty() ||
    duration_ms < 0 ||
    packet.length() > 0xffffff - header_len {
    return Err("EINVAL: invalid FLV audio packet")
  }
  match self.account(dts_ms, dts_ms, duration_ms) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let body : Array[Byte] = []
  if self.audio_codec == "mp3" {
    let rate_code = if self.sample_rate >= 44100 {
      3
    } else if self.sample_rate >= 22050 {
      2
    } else if self.sample_rate >= 11025 {
      1
    } else {
      0
    }
    body.push(
      (
        0x20 |
        (rate_code << 2) |
        0x02 |
        (if self.channels == 2 { 1 } else { 0 })
      ).to_byte(),
    )
  } else if self.audio_codec == "opus" {
    body.push(b'\x91') // FLV_CODECID_EX_HEADER | AudioPacketTypeCodedFrames
    for byte in b"Opus" {
      body.push(byte)
    }
  } else {
    for byte in b"\xaf\x01" {
      body.push(byte)
    }
  }
  for byte in packet {
    body.push(byte)
  }
  flv_mux_tag(self.out, 8, dts_ms, Bytes::from_array(body))
}

///|
/// Append the H.264 end-of-sequence tag and fill in `duration` and `filesize`.
pub fn FlvAvMuxer::finish(self : FlvAvMuxer) -> Bytes {
  if self.video_codec == "h264" {
    // The end tag fails only on size limits already checked per packet.
    ignore(flv_mux_tag(self.out, 9, self.last_video_dts, b"\x17\x02\x00\x00\x00"))
  }
  let mut bits = (self.duration_ms.to_double() / 1000.0).reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    self.out[self.duration_offset + i] = ((bits >> 56) & 0xFFUL).to_byte()
    bits = bits << 8
  }
  let mut bits = self.out.length().to_double().reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    self.out[self.filesize_offset + 7 - i] = (bits & 0xFFUL).to_byte()
    bits = bits >> 8
  }
  Bytes::from_array(self.out)
}

///|
/// First position in `[start, end)` holding a 3- or 4-byte start code, or
/// `end` when there is none.
fn flv_find_startcode(data : Bytes, start : Int32, end : Int32) -> Int32 {
  for i = start; i + 3 <= end; i = i + 1 {
    if data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 1 {
      return if i > start && data[i - 1] == 0 { i - 1 } else { i }
    }
  }
  end
}

///|
/// Convert an Annex B access unit to the 4-byte length-prefixed layout FLV
/// stores, like FFmpeg's `ff_nal_parse_units_buf`. Trailing zero bytes of each
/// NAL unit are dropped.
pub fn flv_annexb_to_avcc(data : Bytes) -> Bytes {
  let end = data.length()
  let out : Array[Byte] = []
  let mut start = flv_find_startcode(data, 0, end)
  while true {
    // Skip the start code: its leading zeros and the 0x01 byte.
    while start < end && data[start] == 0 {
      start += 1
    }
    if start >= end {
      break
    }
    start += 1
    if start >= end {
      break
    }
    let next = flv_find_startcode(data, start, end)
    let mut size = next - start
    while size > 0 && data[start + size - 1] == 0 {
      size -= 1
    }
    aiff_mux_u32be(out, size.reinterpret_as_uint())
    for i = 0; i < size; i = i + 1 {
      out.push(data[start + i])
    }
    start = next
  }
  Bytes::from_array(out)
}
