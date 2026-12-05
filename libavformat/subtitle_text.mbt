///|
/// SRT (SubRip) and WebVTT subtitles: the demuxers of `srtdec.c` and
/// `webvttdec.c` (one cue per event, sorted by time, duplicates dropped) and
/// the muxers of `srtenc.c` and `webvttenc.c`. Times are milliseconds.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One subtitle event. `text` holds the lines joined by `\n`, without a
/// trailing line break. `id` and `settings` are the WebVTT cue identifier and
/// cue settings; `position` is the SRT `X1: X2: Y1: Y2:` rectangle.
pub struct TextCue {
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

///|
///|
fn st_eol(c : Int) -> Bool {
  c == 13 || c == 10
}

///|
fn st_space(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13 || c == 11 || c == 12
}

///|
fn st_skip_bom(data : Bytes) -> Int {
  if data.length() >= 3 &&
    data[0] == 0xef &&
    data[1] == 0xbb &&
    data[2] == 0xbf {
    3
  } else {
    0
  }
}

///|
/// `ff_subtitles_read_line`: the next line without its end, `None` at the end
/// of the file. A line ends at `\r` or `\n`; the `\r` of a `\r\n` pair and
/// any `\r` right before a `\n` belong to the line end.
fn st_read_line(data : Bytes, from : Int) -> (Bytes?, Int) {
  let n = data.length()
  if from >= n {
    return (None, from)
  }
  let mut pos = from
  while pos < n && !st_eol(data[pos].to_int()) {
    pos = pos + 1
  }
  let text = data[from:pos].to_owned()
  while pos < n && data[pos] == b'\r' {
    pos = pos + 1
  }
  if pos < n && data[pos] == b'\n' {
    pos = pos + 1
  }
  (Some(text), pos)
}

///|
/// `ff_subtitles_read_chunk`: the text up to a blank line, with its inner
/// line breaks kept and the final ones left out. `None` at the end of the
/// file.
fn st_read_chunk(data : Bytes, from : Int) -> (Bytes?, Int) {
  let n = data.length()
  if from >= n {
    return (None, from)
  }
  let out : Array[Byte] = []
  let eol : Array[Byte] = []
  let mut last_was_cr = false
  // line breaks seen so far; `\r\n` counts once
  let mut nb_eol = 0
  let mut pos = from
  while pos < n {
    let c = data[pos]
    pos = pos + 1
    if out.length() == 0 && st_eol(c.to_int()) {
      continue
    }
    if st_eol(c.to_int()) {
      if c == b'\n' || last_was_cr {
        nb_eol = nb_eol + 1
      }
      if nb_eol == 2 {
        return (Some(Bytes::from_array(out)), pos)
      }
      eol.push(c)
      last_was_cr = c == b'\r'
      continue
    }
    // one line break followed by text: it belongs to the chunk
    for b in eol {
      out.push(b)
    }
    eol.clear()
    nb_eol = 0
    last_was_cr = false
    out.push(c)
  }
  (Some(Bytes::from_array(out)), pos)
}

///|
/// `sscanf`'s `%d` at `from`: skip blanks, an optional sign, then digits.
/// Returns the value and the position after it.
fn st_scan_int(data : Bytes, from : Int) -> (Int64, Int)? {
  let n = data.length()
  let mut i = from
  while i < n && st_space(data[i].to_int()) {
    i = i + 1
  }
  let mut negative = false
  if i < n && (data[i] == b'-' || data[i] == b'+') {
    negative = data[i] == b'-'
    i = i + 1
  }
  if i >= n || data[i] < b'0' || data[i] > b'9' {
    return None
  }
  let mut value = 0L
  while i < n && data[i] >= b'0' && data[i] <= b'9' {
    value = value * 10L + (data[i].to_int() - 48).to_int64()
    i = i + 1
  }
  Some((if negative { -value } else { value }, i))
}

///|
fn st_scan_char(data : Bytes, from : Int, c : Char) -> Int? {
  if from < data.length() && data[from].to_int() == c.to_int() {
    Some(from + 1)
  } else {
    None
  }
}

///|
/// A literal of the scan format at `from`, or `None`.
fn st_scan_text(data : Bytes, from : Int, text : String) -> Int? {
  let mut at = from
  for c in text {
    match st_scan_char(data, at, c) {
      Some(next) => at = next
      None => return None
    }
  }
  Some(at)
}

///|
fn st_scan_blanks(data : Bytes, from : Int) -> Int {
  let mut at = from
  while at < data.length() && st_space(data[at].to_int()) {
    at = at + 1
  }
  at
}

///|
/// `strtol(line, &end, 10) >= 0 && end != line`: the line starts with a
/// number that is not negative.
fn st_is_number(line : Bytes) -> Bool {
  match st_scan_int(line, 0) {
    Some((value, _)) => value >= 0
    None => false
  }
}

///|
/// The whole line is one non-negative number (`!*pline` after `strtol`).
fn st_is_whole_number(line : Bytes) -> Bool {
  match st_scan_int(line, 0) {
    Some((value, next)) => value >= 0 && next == line.length()
    None => false
  }
}

///|
fn st_to_i32(value : Int64) -> Int32 {
  let narrowed : Int32 = value.to_int()
  narrowed
}

///|
/// `get_event_info` of the SRT demuxer: (start, end, position) of a timing
/// line such as `00:00:01,000 --> 00:00:02,500  X1:0 X2:10 Y1:0 Y2:10`.
fn srt_event_info(line : Bytes) -> (Int64, Int64, (Int32, Int32, Int32, Int32)?)? {
  let fields : Array[Int64] = []
  let mut at = 0
  for k in 0..<8 {
    // an `int` in the C format
    let (value, next) = match st_scan_int(line, at) {
      Some(v) => v
      None => return None
    }
    if value > 0x7FFFFFFFL || value < -0x80000000L {
      return None
    }
    fields.push(value)
    at = next
    if k == 7 {
      break
    }
    let next = if k == 2 || k == 6 {
      // `%*1[,.]`: one comma or period
      if at < line.length() && (line[at] == b',' || line[at] == b'.') {
        Some(at + 1)
      } else {
        None
      }
    } else if k == 3 {
      // ` --> `: blanks, the arrow, blanks
      match st_scan_text(line, st_scan_blanks(line, at), "-->") {
        Some(a) => Some(st_scan_blanks(line, a))
        None => None
      }
    } else {
      st_scan_char(line, at, ':')
    }
    at = match next {
      Some(a) => a
      None => return None
    }
  }
  let start = (fields[0] * 3600L + fields[1] * 60L + fields[2]) * 1000L +
    fields[3]
  let end = (fields[4] * 3600L + fields[5] * 60L + fields[6]) * 1000L +
    fields[7]
  // the optional position: `%*[ ]X1:%d X2:%d Y1:%d Y2:%d`
  let labels = ["X1:", "X2:", "Y1:", "Y2:"]
  let rect : Array[Int64] = []
  let mut at = st_scan_blanks(line, at)
  let mut ok = true
  for label in labels {
    match st_scan_text(line, at, label) {
      Some(a) =>
        match st_scan_int(line, a) {
          Some((value, next)) => {
            rect.push(value)
            // a blank in the format matches any amount of whitespace
            at = st_scan_blanks(line, next)
          }
          None => {
            ok = false
            break
          }
        }
      None => {
        ok = false
        break
      }
    }
  }
  let position = if ok && rect[0] != -1L {
    Some(
      (
        st_to_i32(rect[0]),
        st_to_i32(rect[1]),
        st_to_i32(rect[2]),
        st_to_i32(rect[3]),
      ),
    )
  } else {
    None
  }
  Some((start, end, position))
}

///|
fn st_bytes(data : Bytes) -> String {
  mkv_utf8_to_string_bytes(data)
}

///|
fn st_join(lines : Array[String]) -> String {
  let out = StringBuilder()
  for i, line in lines {
    if i > 0 {
      out.write_char('\n')
    }
    out.write_string(line)
  }
  out.to_string()
}

///|
/// `add_event`: close the current event, adding the cached line first when
/// asked to.
fn srt_flush(
  cues : Array[TextCue],
  lines : Array[String],
  cache : Bytes?,
  append_cache : Bool,
  info : (Int64, Int64, (Int32, Int32, Int32, Int32)?, Int64),
) -> Unit {
  if append_cache && cache is Some(text) && text.length() > 0 {
    lines.push(st_bytes(text))
  }
  // trim the trailing line breaks
  while lines.length() > 0 && lines[lines.length() - 1] == "" {
    let _ = lines.pop()
  }
  if lines.length() > 0 {
    cues.push({
      pts: info.0,
      duration: info.1 - info.0,
      text: st_join(lines),
      id: "",
      settings: "",
      position: info.2,
      file_pos: info.3,
    })
    lines.clear()
  }
}

///|
/// Sort by time (then file position) and drop neighbouring events with the
/// same time, duration and text: `ff_subtitles_queue_finalize`.
fn st_finalize(cues : Array[TextCue]) -> Array[TextCue] {
  let sorted = cues.copy()
  sorted.sort_by(fn(a, b) {
    if a.pts != b.pts {
      if a.pts < b.pts {
        -1
      } else {
        1
      }
    } else if a.file_pos != b.file_pos {
      if a.file_pos < b.file_pos {
        -1
      } else {
        1
      }
    } else {
      0
    }
  })
  let out : Array[TextCue] = []
  for cue in sorted {
    if out.length() > 0 {
      let last = out[out.length() - 1]
      if last.pts == cue.pts &&
        last.duration == cue.duration &&
        last.text == cue.text {
        continue
      }
    }
    out.push(cue)
  }
  out
}

///|
/// The events of an SRT file (`srt_read_header`). The text is read as UTF-8
/// with a byte order mark dropped; UTF-16 files are not converted.
pub fn av_srt_parse(data : Bytes) -> Result[Array[TextCue], String] {
  let cues : Array[TextCue] = []
  let lines : Array[String] = []
  // a line that looks like the number of the next event, until known
  let mut cache : Bytes? = None
  let mut info : (Int64, Int64, (Int32, Int32, Int32, Int32)?, Int64)? = None
  let mut pos = st_skip_bom(data)
  let mut running = true
  while running {
    let (line, next) = st_read_line(data, pos)
    pos = next
    match line {
      None => running = false
      Some(raw) =>
        if raw.length() == 0 {
          continue
        } else {
          match srt_event_info(raw) {
            Some((start_ms, end_ms, position)) => {
              if info is Some(previous) {
                // the cached line is an event number when it is only a number
                let only_number = match cache {
                  Some(text) => st_is_whole_number(text)
                  None => false
                }
                srt_flush(
                  cues,
                  lines,
                  cache,
                  lines.length() == 0 && !only_number,
                  previous,
                )
                cache = None
              }
              info = Some((start_ms, end_ms, position, pos.to_int64()))
            }
            None =>
              if info is None {
                continue
              } else {
                if cache is Some(cached) {
                  // a cached line followed by text was part of the payload
                  lines.push(st_bytes(cached))
                  cache = None
                }
                if st_is_number(raw) {
                  cache = Some(raw)
                } else {
                  lines.push(st_bytes(raw))
                }
              }
          }
        }
    }
  }
  match info {
    Some(last) => srt_flush(cues, lines, cache, true, last)
    None => ()
  }
  Ok(st_finalize(cues))
}

///|
/// `srt_probe`: the first non-empty line is a number and the second one an
/// SRT timing line.
pub fn av_srt_probe(data : Bytes) -> Int32 {
  let mut pos = st_skip_bom(data)
  while pos < data.length() && st_eol(data[pos].to_int()) {
    pos = pos + 1
  }
  let (first, next) = st_read_line(data, pos)
  pos = next
  match first {
    None => return 0
    Some(line) => if !st_is_number(line) { return 0 }
  }
  let (second, _) = st_read_line(data, pos)
  match second {
    None => 0
    Some(line) =>
      match srt_event_info(line) {
        Some(_) => probe_score_max
        None => 0
      }
  }
}

///|
/// `read_ts` of the WebVTT demuxer: `HH:MM:SS.mmm`, else `MM:SS.mmm`, in
/// milliseconds, and the position after it.
fn vtt_scan_time(chunk : Bytes, from : Int) -> (Int64, Int)? {
  // `%u:%u:%u.%u`
  let four = fn(from : Int) -> (Int64, Int)? {
    let mut at = from
    let fields : Array[Int64] = []
    for k in 0..<3 {
      let (value, next) = match st_scan_int(chunk, at) {
        Some(v) => v
        None => return None
      }
      fields.push(value)
      at = match st_scan_char(chunk, next, if k == 2 { '.' } else { ':' }) {
        Some(a) => a
        None => return None
      }
    }
    let (ms, next) = match st_scan_int(chunk, at) {
      Some(v) => v
      None => return None
    }
    Some(((fields[0] * 3600L + fields[1] * 60L + fields[2]) * 1000L + ms, next))
  }
  // `%u:%u.%u`
  let three = fn(from : Int) -> (Int64, Int)? {
    let (minutes, next) = match st_scan_int(chunk, from) {
      Some(v) => v
      None => return None
    }
    let next = match st_scan_char(chunk, next, ':') {
      Some(a) => a
      None => return None
    }
    let (seconds, next) = match st_scan_int(chunk, next) {
      Some(v) => v
      None => return None
    }
    let next = match st_scan_char(chunk, next, '.') {
      Some(a) => a
      None => return None
    }
    let (ms, next) = match st_scan_int(chunk, next) {
      Some(v) => v
      None => return None
    }
    Some(((minutes * 60L + seconds) * 1000L + ms, next))
  }
  match four(from) {
    Some(v) => Some(v)
    None => three(from)
  }
}

///|
fn vtt_skip_eol(chunk : Bytes, at : Int) -> Int {
  let mut at = at
  if at < chunk.length() && chunk[at] == b'\r' {
    at = at + 1
  }
  if at < chunk.length() && chunk[at] == b'\n' {
    at = at + 1
  }
  at
}

///|
/// The first `-->` at or after `from`.
fn vtt_find_arrow(chunk : Bytes, from : Int) -> Int? {
  let mut i = from
  while i + 2 < chunk.length() {
    if chunk[i] == b'-' && chunk[i + 1] == b'-' && chunk[i + 2] == b'>' {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
/// `webvtt_probe`
pub fn av_webvtt_probe(data : Bytes) -> Int32 {
  let at = st_skip_bom(data)
  if data.length() >= at + 6 &&
    data[at:at + 6].to_owned() == b"WEBVTT" &&
    (data.length() == at + 6 ||
    data[at + 6] == b'\n' ||
    data[at + 6] == b'\r' ||
    data[at + 6] == b'\t' ||
    data[at + 6] == b' ') {
    return probe_score_max
  }
  0
}

///|
/// The cues of a WebVTT file (`webvtt_read_header`). The header, `STYLE`,
/// `REGION` and `NOTE` blocks are skipped. The text is read as UTF-8 with a
/// byte order mark dropped; UTF-16 files are not converted.
pub fn av_webvtt_parse(data : Bytes) -> Result[Array[TextCue], String] {
  let cues : Array[TextCue] = []
  let mut pos = 0
  let mut running = true
  while running {
    let (chunk, next) = st_read_chunk(data, pos)
    pos = next
    match chunk {
      None => running = false
      Some(chunk) =>
        if chunk.length() == 0 {
          break
        } else if chunk.has_prefix(b"\xef\xbb\xbfWEBVTT") ||
          chunk.has_prefix(b"WEBVTT") ||
          chunk.has_prefix(b"STYLE") ||
          chunk.has_prefix(b"REGION") ||
          chunk.has_prefix(b"NOTE") {
          // the header and the non-cue blocks
          continue
        } else {
          // the first line is an identifier when it holds no arrow
          let mut first_end = 0
          while first_end < chunk.length() &&
            chunk[first_end] != b'\n' &&
            chunk[first_end] != b'\r' {
            first_end = first_end + 1
          }
          let arrow_in_first = match vtt_find_arrow(chunk, 0) {
            Some(i) => i < first_end
            None => false
          }
          let mut at = 0
          let mut identifier = ""
          if !arrow_in_first {
            identifier = st_bytes(chunk[0:first_end].to_owned())
            at = vtt_skip_eol(chunk, first_end)
          }
          match vtt_cue(chunk, at, identifier, pos.to_int64()) {
            Some(cue) => cues.push(cue)
            None => break
          }
        }
    }
  }
  Ok(st_finalize(cues))
}

///|
/// One cue of a chunk whose timing line starts at `at`: its times, the cue
/// settings and the text. `None` ends the file, as a timing line that cannot
/// be read does in FFmpeg.
fn vtt_cue(
  chunk : Bytes,
  at : Int,
  identifier : String,
  file_pos : Int64,
) -> TextCue? {
  let (ts_start, _) = match vtt_scan_time(chunk, at) {
    Some(v) => v
    None => return None
  }
  let arrow = match vtt_find_arrow(chunk, at) {
    Some(i) => i
    None => return None
  }
  // `do p++; while (*p == ' ' || *p == '\t')`
  let mut p = arrow + 3
  while p < chunk.length() && (chunk[p] == b' ' || chunk[p] == b'\t') {
    p = p + 1
  }
  let (ts_end, _) = match vtt_scan_time(chunk, p) {
    Some(v) => v
    None => return None
  }
  // the cue settings: the rest of the timing line after the end time
  while p < chunk.length() &&
    chunk[p] != b'\n' &&
    chunk[p] != b'\r' &&
    chunk[p] != b'\t' &&
    chunk[p] != b' ' {
    p = p + 1
  }
  while p < chunk.length() && (chunk[p] == b'\t' || chunk[p] == b' ') {
    p = p + 1
  }
  let mut settings_end = p
  while settings_end < chunk.length() &&
    chunk[settings_end] != b'\r' &&
    chunk[settings_end] != b'\n' {
    settings_end = settings_end + 1
  }
  let settings = st_bytes(chunk[p:settings_end].to_owned())
  let text = st_bytes(chunk[vtt_skip_eol(chunk, settings_end):].to_owned())
  Some({
    pts: ts_start,
    duration: ts_end - ts_start,
    text,
    id: identifier,
    settings,
    position: None,
    file_pos,
  })
}

///|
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
