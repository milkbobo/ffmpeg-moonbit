// Moved to the restricted format_encode package on 2026-12-08.

///|
///
/// Copyright (c) 2013 Matthew Heaney
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn st_pad(out : StringBuilder, value : Int64, width : Int) -> Unit {
  let text = value.to_string()
  for _i in text.length()..<width {
    out.write_char('0')
  }
  out.write_string(text)
}

///|
/// `webvtt_write_time`
fn vtt_write_time(out : StringBuilder, millisec : Int64) -> Unit {
  let sec = millisec / 1000L
  let millisec = millisec - 1000L * sec
  let min = sec / 60L
  let sec = sec - 60L * min
  let hour = min / 60L
  let min = min - 60L * hour
  if hour > 0 {
    st_pad(out, hour, 2)
    out.write_char(':')
  }
  st_pad(out, min, 2)
  out.write_char(':')
  st_pad(out, sec, 2)
  out.write_char('.')
  st_pad(out, millisec, 3)
}

///|
fn srt_write_time(out : StringBuilder, ms : Int64) -> Unit {
  st_pad(out, ms / 3600000L, 2)
  out.write_char(':')
  st_pad(out, (ms / 60000L) % 60L, 2)
  out.write_char(':')
  st_pad(out, (ms / 1000L) % 60L, 2)
  out.write_char(',')
  st_pad(out, ms % 1000L, 3)
}

///|
/// `srt_write_packet`: one SRT event per cue, numbered from 1. The output is
/// UTF-8 text with `\n` line breaks. A cue without a start time or with a
/// negative duration is left out, as in FFmpeg.
pub fn av_srt_write(cues : Array[TextCue]) -> String {
  let out = StringBuilder()
  let mut index = 1
  for cue in cues {
    if cue.pts < 0 || cue.duration < 0 {
      continue
    }
    out.write_string(index.to_string())
    out.write_char('\n')
    srt_write_time(out, cue.pts)
    out.write_string(" --> ")
    srt_write_time(out, cue.pts + cue.duration)
    if cue.position is Some((x1, x2, y1, y2)) {
      out.write_string("  X1:")
      st_pad(out, x1.to_int64(), 3)
      out.write_string(" X2:")
      st_pad(out, x2.to_int64(), 3)
      out.write_string(" Y1:")
      st_pad(out, y1.to_int64(), 3)
      out.write_string(" Y2:")
      st_pad(out, y2.to_int64(), 3)
    }
    out.write_char('\n')
    out.write_string(cue.text)
    out.write_string("\n\n")
    index = index + 1
  }
  out.to_string()
}

///|
/// `webvtt_write_header` and `webvtt_write_packet`: `WEBVTT` and one cue per
/// blank line, with the cue identifier and settings.
pub fn av_webvtt_write(cues : Array[TextCue]) -> String {
  let out = StringBuilder()
  out.write_string("WEBVTT\n")
  for cue in cues {
    out.write_char('\n')
    if cue.id != "" {
      out.write_string(cue.id)
      out.write_char('\n')
    }
    vtt_write_time(out, cue.pts)
    out.write_string(" --> ")
    vtt_write_time(out, cue.pts + cue.duration)
    if cue.settings != "" {
      out.write_char(' ')
      out.write_string(cue.settings)
    }
    out.write_char('\n')
    out.write_string(cue.text)
    out.write_char('\n')
  }
  out.to_string()
}
