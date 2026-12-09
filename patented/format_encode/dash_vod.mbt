// DASH VOD package assembly moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/dashenc.c.
// Copyright (c) 2014 Martin Storsjo and (c) 2018 Akamai Technologies, Inc.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
priv struct DashVodStream {
  timescale : Int32
  timeline : Array[DashTimelineSegment]
  mut time : Int64
  mut bytes : Int64
}

///|
fn DashVodStream::append(
  self : DashVodStream,
  duration : Int64,
  media : Bytes,
) -> Unit {
  self.timeline.push(DashTimelineSegment::new(duration, start=self.time))
  self.time += duration
  self.bytes += media.length().to_int64()
}

///|
fn DashVodStream::seconds(self : DashVodStream) -> Double {
  self.time.to_double() / self.timescale.to_double()
}

///|
fn DashVodStream::bandwidth(self : DashVodStream) -> Int64 {
  let seconds = self.seconds()
  if seconds <= 0.0 {
    1L
  } else {
    (self.bytes.to_double() * 8.0 / seconds).to_int64().max(1L)
  }
}

///|
/// Collects pairs of muxed fMP4 segments and writes a static DASH presentation.
pub struct DashVodWriter {
  priv files : Array[(String, Bytes)]
  priv video : DashVodStream
  priv audio : DashVodStream
}

///|
pub fn dash_vod_writer_new(
  video_init : Bytes,
  audio_init : Bytes,
  video_timescale~ : Int32,
  audio_timescale~ : Int32,
) -> DashVodWriter {
  {
    files: [("init-stream0.m4s", video_init), ("init-stream1.m4s", audio_init)],
    video: { timescale: video_timescale, timeline: [], time: 0L, bytes: 0L },
    audio: { timescale: audio_timescale, timeline: [], time: 0L, bytes: 0L },
  }
}

///|
fn dash_prepend_sidx(
  media : Bytes,
  stream : DashVodStream,
  duration : Int64,
) -> Result[Bytes, String] {
  if media.length() < 8 {
    return Err("dash: truncated fMP4 segment")
  }
  let styp_size = (media[0].to_int() << 24) |
    (media[1].to_int() << 16) |
    (media[2].to_int() << 8) |
    media[3].to_int()
  if styp_size <= 0 || styp_size >= media.length() {
    return Err("dash: invalid fMP4 styp size")
  }
  let sidx = match
    fmp4_sidx(1, stream.timescale, stream.time, [
      Fmp4SidxRef::new(media.length() - styp_size, duration),
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out : Array[Byte] = []
  for byte in media[:styp_size] {
    out.push(byte)
  }
  for byte in sidx {
    out.push(byte)
  }
  for byte in media[styp_size:] {
    out.push(byte)
  }
  Ok(Bytes::from_array(out))
}

///|
/// Index both fragments before adding them to the DASH presentation.
pub fn DashVodWriter::write_segment(
  self : DashVodWriter,
  video : Bytes,
  video_duration : Int64,
  audio : Bytes,
  audio_duration : Int64,
) -> Result[Unit, String] {
  let video = match dash_prepend_sidx(video, self.video, video_duration) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let audio = match dash_prepend_sidx(audio, self.audio, audio_duration) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sequence = self.video.timeline.length() + 1
  self.files.push(("chunk-stream0-\{sequence}.m4s", video))
  self.files.push(("chunk-stream1-\{sequence}.m4s", audio))
  self.video.append(video_duration, video)
  self.audio.append(audio_duration, audio)
  Ok(())
}

///|
fn dash_hex2(value : Int32) -> String {
  let digits = "0123456789ABCDEF"
  let sb = StringBuilder()
  sb.write_char(digits.get_char((value >> 4) & 15).unwrap())
  sb.write_char(digits.get_char(value & 15).unwrap())
  sb.to_string()
}

///|
fn dash_h264_codec(avcc : Bytes) -> String {
  if avcc.length() < 8 || (avcc[5].to_int() & 0x1F) == 0 {
    return "avc1"
  }
  let len = (avcc[6].to_int() << 8) | avcc[7].to_int()
  if len < 4 || 8 + len > avcc.length() {
    return "avc1"
  }
  "avc1." +
  dash_hex2(avcc[9].to_int()) +
  dash_hex2(avcc[10].to_int()) +
  dash_hex2(avcc[11].to_int())
}

///|
/// Generate the MPD and return the packaged files in output order.
pub fn DashVodWriter::finish(
  self : DashVodWriter,
  mpd_uri : String,
  duration : Double?,
  video_codec~ : String,
  video_extradata~ : Bytes,
  video_width~ : Int32,
  video_height~ : Int32,
  video_language~ : String,
  audio_codec~ : String,
  audio_rate~ : Int32,
  audio_language~ : String,
  encrypted~ : Bool,
) -> Array[(String, Bytes)] {
  let protection = if encrypted { "cenc" } else { "" }
  let video = DashTimelineAdaptation::new(
    "video",
    "video/mp4",
    if video_codec == "hevc" { "hvc1.1.6.L93.B0" } else { dash_h264_codec(video_extradata) },
    "0",
    self.video.bandwidth(),
    self.video.timescale.to_int64(),
    1L,
    "init-stream0.m4s",
    "chunk-stream0-$Number$.m4s",
    self.video.timeline,
    width=video_width,
    height=video_height,
    lang=video_language,
    content_protection=protection,
  )
  let audio = DashTimelineAdaptation::new(
    "audio",
    "audio/mp4",
    match audio_codec {
      "opus" => "opus"
      "ac3" => "ac-3"
      "eac3" => "ec-3"
      _ => "mp4a.40.2"
    },
    "1",
    self.audio.bandwidth(),
    self.audio.timescale.to_int64(),
    1L,
    "init-stream1.m4s",
    "chunk-stream1-$Number$.m4s",
    self.audio.timeline,
    sample_rate=audio_rate,
    lang=audio_language,
    content_protection=protection,
  )
  let mpd = dash_write_timeline_mpd(
    [video, audio],
    media_duration_seconds=duration.unwrap_or(self.video.seconds().max(self.audio.seconds())),
  )
  let files = self.files.copy()
  files.push((mpd_uri, @utf8.encode(mpd)))
  files
}
