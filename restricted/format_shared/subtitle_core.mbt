// Moved to the restricted format_shared package on 2026-12-08.
///|
/// SRT (SubRip) and WebVTT subtitles: the demuxers of `srtdec.c` and
/// `webvttdec.c` (one cue per event, sorted by time, duplicates dropped) and
/// the muxers of `srtenc.c` and `webvttenc.c`. Times are milliseconds.
/// Copyright (c) 2010 Aurelien Jacobs <aurel@gnuage.org>
/// Copyright (c) 2015 Clément Bœsch <u pkh me>
/// Copyright (c) 2012 Nicolas George <nicolas.george@normalesup.org>
/// Copyright (c) 2012 Clément Bœsch
/// Copyright (c) 2013 Matthew Heaney
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One subtitle event. `text` holds the lines joined by `\n`, without a
/// trailing line break. `id` and `settings` are the WebVTT cue identifier and
/// cue settings; `position` is the SRT `X1: X2: Y1: Y2:` rectangle.
pub(all) struct TextCue {
  pts : Int64
  duration : Int64
  text : String
  id : String
  settings : String
  position : (Int32, Int32, Int32, Int32)?
  /// Where the event started in the file, in bytes.
  file_pos : Int64
}

///|
/// A cue to write: `start_ms` and `end_ms` in milliseconds.
pub fn text_cue_new(
  start_ms : Int64,
  end_ms : Int64,
  text : String,
  id~ : String = "",
  settings~ : String = "",
  position~ : (Int32, Int32, Int32, Int32)? = None,
) -> TextCue {
  { pts: start_ms, duration: end_ms - start_ms, text, id, settings, position, file_pos: 0L }
}

///|
pub fn TextCue::start_ms(self : TextCue) -> Int64 {
  self.pts
}

///|
pub fn TextCue::end_ms(self : TextCue) -> Int64 {
  self.pts + self.duration
}

///|
pub fn TextCue::text(self : TextCue) -> String {
  self.text
}

///|
pub fn TextCue::id(self : TextCue) -> String {
  self.id
}

///|
pub fn TextCue::settings(self : TextCue) -> String {
  self.settings
}

///|
/// The SRT `X1: X2: Y1: Y2:` rectangle as (x1, x2, y1, y2).
pub fn TextCue::position(self : TextCue) -> (Int32, Int32, Int32, Int32)? {
  self.position
}
