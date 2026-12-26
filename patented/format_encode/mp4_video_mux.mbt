// Moved to patented/format_encode on 2026-12-08.
///|
/// Minimal in-memory H.264-in-MP4 writer.  The caller supplies an `avcC`
/// record and length-prefixed access units; the writer emits one video track
/// with `avc1`/`avcC` and the non-fragmented sample tables used by the MOV
/// demuxer.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2003 Thomas Raivio
/// Copyright (c) 2004 Gildas Bazin <gbazin at videolan dot org>
/// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>

///|
pub(all) struct Mp4H264Muxer {
  width : Int32
  height : Int32
  timescale : Int32
  avcc : Bytes
  packets : Array[Bytes]
  durations : Array[Int32]
  keyframes : Array[Bool]
  /// Presentation offsets (PTS - DTS) per sample; empty ctts when all zero.
  cts : Array[Int32]
  language : Int32
}

///|
pub fn mp4_h264_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  timescale~ : Int32 = 90000,
  language~ : String = "und",
) -> Result[Mp4H264Muxer, String] {
  if width <= 0 || height <= 0 || timescale <= 0 || avcc.length() < 7 {
    return Err("EINVAL: invalid H.264 MP4 stream parameters")
  }
  Ok({
    width,
    height,
    timescale,
    language: mp4_language_code(language),
    avcc,
    packets: [],
    durations: [],
    keyframes: [],
    cts: [],
  })
}

///|
/// Append one length-prefixed H.264 access unit.
pub fn Mp4H264Muxer::write_packet(
  self : Mp4H264Muxer,
  packet : Bytes,
  duration~ : Int32 = 3000,
  keyframe~ : Bool = false,
  cts~ : Int32 = 0,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration <= 0 {
    return Err("EINVAL: empty H.264 packet or duration")
  }
  self.packets.push(packet)
  self.durations.push(duration)
  self.keyframes.push(keyframe)
  self.cts.push(cts)
  Ok(())
}

///|
pub fn mp4_h264_entry(width : Int32, height : Int32, avcc : Bytes) -> Array[Byte] {
  mp4_visual_entry(width, height, "avc1", "avcC", avcc)
}

///|
pub fn mp4_hevc_entry(width : Int32, height : Int32, hvcc : Bytes) -> Array[Byte] {
  mp4_visual_entry(width, height, "hvc1", "hvcC", hvcc)
}

///|
pub fn mp4_av1_entry(width : Int32, height : Int32, av1c : Bytes) -> Array[Byte] {
  mp4_visual_entry(width, height, "av01", "av1C", av1c)
}

///|
pub fn mp4_vp9_entry(width : Int32, height : Int32, vpcc : Bytes) -> Array[Byte] {
  mp4_visual_entry(width, height, "vp09", "vpcC", vpcc)
}

///|
pub fn Mp4H264Muxer::video_entry(self : Mp4H264Muxer) -> Array[Byte] {
  mp4_h264_entry(self.width, self.height, self.avcc)
}

///|
pub fn Mp4H264Muxer::finish(self : Mp4H264Muxer) -> Bytes {
  mp4_video_document(
    self.width,
    self.height,
    self.timescale,
    self.video_entry(),
    self.packets,
    self.durations,
    self.keyframes,
    self.cts,
    self.language,
  )
}
