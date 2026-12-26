///|
/// MP4 and Matroska (MKV) still-image and subtitle muxers. Images are
/// encoded as a timed still track (one PNG or MJPEG frame per image) and
/// subtitles as a text track (`tx3g` in MP4, WebVTT-style cues in MKV).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn still_mp4_codec_name(codec : String) -> String raise {
  match codec {
    "png" | "apng" => "png"
    "mjpeg" | "jpeg" => "mjpeg"
    _ => fail("restricted: still MP4 supports png or mjpeg, not \{codec}")
  }
}

///|
/// Mux PNG or MJPEG frames into an MP4 still-video track. `frames` holds one
/// image per entry; `frame_duration` is the per-image duration in
/// milliseconds. The container timescale is 1000, so each frame carries a
/// one-second-scaled duration matching the requested milliseconds.
pub fn still_unpack_frames(data : Bytes) -> Array[Bytes] raise {
  // Length-prefixed packing: [u32 LE length][image bytes] repeated.
  let frames : Array[Bytes] = []
  let mut pos = 0
  while pos + 4 <= data.length() {
    let n = data[pos].to_int() |
      (data[pos + 1].to_int() << 8) |
      (data[pos + 2].to_int() << 16) |
      (data[pos + 3].to_int() << 24)
    guard n >= 0 && pos + 4 + n <= data.length() else {
      fail("restricted: still frame packing is truncated")
    }
    frames.push(data[pos + 4:pos + 4 + n].to_owned())
    pos += 4 + n
  }
  guard pos == data.length() && frames.length() > 0 else {
    fail("restricted: still frame packing is not consumable")
  }
  frames
}

///|
pub fn images_to_mp4(
  codec : String,
  width : Int,
  height : Int,
  packed : Bytes,
  frame_duration_ms : Int,
) -> Bytes raise {
  let frames = still_unpack_frames(packed)
  guard frames.length() > 0 else {
    fail("restricted: still MP4 needs at least one frame")
  }
  guard frame_duration_ms > 0 else {
    fail("restricted: still MP4 frame duration must be positive")
  }
  let name = still_mp4_codec_name(codec)
  let muxer = if name == "png" {
    require(@format_encode.mp4_png_muxer_new(width, height))
  } else {
    require(@format_encode.mp4_mjpeg_muxer_new(width, height))
  }
  for frame in frames {
    require(muxer.write_packet(frame, duration=frame_duration_ms))
  }
  muxer.finish()
}

///|
/// Mux PNG or MJPEG frames into a Matroska still-video track. Images are
/// written with a 100 ms tick between frames; use `frame_duration_ms` to
/// select a different per-frame duration (minimum 1).
pub fn images_to_mkv(
  codec : String,
  width : Int,
  height : Int,
  packed : Bytes,
  frame_duration_ms : Int,
) -> Bytes raise {
  let frames = still_unpack_frames(packed)
  guard frames.length() > 0 else {
    fail("restricted: still MKV needs at least one frame")
  }
  guard frame_duration_ms > 0 else {
    fail("restricted: still MKV frame duration must be positive")
  }
  let name = still_mp4_codec_name(codec)
  let muxer = if name == "png" {
    require(@format_encode.mkv_png_muxer_new(width, height))
  } else {
    require(@format_encode.mkv_mjpeg_muxer_new(width, height))
  }
  for i, frame in frames {
    require(muxer.write_packet(frame, (i * frame_duration_ms).to_int64(), frame_duration_ms))
  }
  muxer.finish()
}

///|
/// Mux subtitles into an MP4 `tx3g` text track. `data` is an SRT or WebVTT
/// file; cues are parsed, converted to milliseconds and written. Cues must
/// be non-overlapping, non-empty and in order (the muxer validates all of
/// these); `language` is a three-letter ISO 639-2 code (default "eng").
pub fn subtitles_to_mp4(
  data : Bytes,
  from : String,
  language : String,
) -> Bytes raise {
  let cues = match from {
    "srt" => require(@format_decode.av_srt_parse(data))
    "vtt" => require(@format_decode.av_webvtt_parse(data))
    _ => fail("restricted: input subtitle format must be srt or vtt")
  }
  guard cues.length() > 0 else {
    fail("restricted: subtitle input has no cues")
  }
  let muxer = @format_encode.mp4_subtitle_muxer_new(language=language)
  for cue in cues {
    require(muxer.write_cue(cue.pts, cue.pts + cue.duration, cue.text))
  }
  require(muxer.finish())
}

///|
/// Mux subtitles into a Matroska subtitle track (WebVTT-style cues). The
/// input is an SRT or WebVTT file; `language` is an RFC 5646 code (default
/// "und") and `name` an optional track name.
pub fn subtitles_to_mkv(
  data : Bytes,
  from : String,
  language : String,
) -> Bytes raise {
  let cues = match from {
    "srt" => require(@format_decode.av_srt_parse(data))
    "vtt" => require(@format_decode.av_webvtt_parse(data))
    _ => fail("restricted: input subtitle format must be srt or vtt")
  }
  guard cues.length() > 0 else {
    fail("restricted: subtitle input has no cues")
  }
  let muxer = @format_encode.mkv_subtitle_muxer_new(language=language)
  for cue in cues {
    require(muxer.write_cue(cue.pts, cue.pts + cue.duration, cue.text))
  }
  muxer.finish()
}
