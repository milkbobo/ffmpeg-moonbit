///|
/// FFmpeg `ffconcat` script demuxer. The parser follows `concatdec.c`'s
/// file/duration/inpoint/outpoint directives; resources are supplied through
/// the same IO-agnostic `MediaFetch` boundary as HLS and DASH.
/// Copyright (c) 2012 Nicolas George
///
/// Packets are materialized in script order. This keeps the in-memory facade
/// deterministic and makes seeking a binary search over the resulting table.

///|
priv struct ConcatEntry {
  uri : String
  duration_us : Int64?
  inpoint_us : Int64?
  outpoint_us : Int64?
}

///|
/// One virtual concatenated file. Stream metadata comes from the first input.
pub struct ConcatDemux {
  streams : Array[StreamInfo]
  rates : Array[Double]
  packets : Array[MediaPacket]
  duration_us : Int64?
  mut cursor : Int32
}

///|
pub fn ConcatDemux::streams(self : ConcatDemux) -> Array[StreamInfo] {
  self.streams
}

///|
pub fn ConcatDemux::duration_seconds(self : ConcatDemux) -> Double? {
  self.duration_us.map(us => us.to_double() / 1000000.0)
}

///|
pub fn ConcatDemux::next_packet(self : ConcatDemux) -> MediaPacket? {
  if self.cursor >= self.packets.length() {
    None
  } else {
    let packet = self.packets[self.cursor]
    self.cursor += 1
    Some(packet)
  }
}

///|
/// Seek to the first packet at or after a presentation time in seconds.
/// Packet order is decode order, so PTS need not be sorted for B-frame input.
pub fn ConcatDemux::seek(self : ConcatDemux, seconds : Double) -> Bool {
  if seconds.is_nan() || seconds < 0.0 {
    return false
  }
  let target = seconds * 1000000.0
  let mut index = 0
  while index < self.packets.length() {
    let packet = self.packets[index]
    let rate = self.rates[packet.stream_index.to_int()]
    if packet.pts.to_double() / rate * 1000000.0 >= target {
      break
    }
    index += 1
  }
  self.cursor = index
  true
}

///|
fn concat_text(data : Bytes) -> String {
  let chars : Array[Char] = []
  for byte in data {
    if byte == 0 {
      break
    }
    chars.push(byte.to_int().unsafe_to_char())
  }
  String::from_array(chars)
}

///|
fn concat_safe_filename(name : String) -> Bool {
  if name == "" {
    return false
  }
  let mut component_start = true
  for c in name {
    let code = c.to_int()
    let plain = (code >= 'a'.to_int() && code <= 'z'.to_int()) ||
      (code >= 'A'.to_int() && code <= 'Z'.to_int()) ||
      (code >= '0'.to_int() && code <= '9'.to_int()) ||
      code == '_'.to_int() ||
      code == '-'.to_int()
    if plain {
      component_start = false
    } else if c == '.' {
      if component_start {
        return false
      }
    } else if c == '/' {
      if component_start {
        return false
      }
      component_start = true
    } else {
      return false
    }
  }
  !component_start
}

///|
fn concat_duration_us(text : String) -> Int64? {
  let value = @string.parse_double(text) catch { _ => return None }
  if value.is_nan() ||
    value.is_inf() ||
    value < 0.0 ||
    value > 9223372036854.775807 {
    return None
  }
  Some((value * 1000000.0 + 0.5).to_int64())
}

///|
fn concat_unquote(text : String) -> String? {
  let value = text.trim(chars=" \t\r")
  if value.length() >= 2 &&
    value[0] == '\'' &&
    value[value.length() - 1] == '\'' {
    Some(value[1:value.length() - 1].to_owned())
  } else if value.contains("'") || value.contains(" ") || value.contains("\t") {
    None
  } else if value == "" {
    None
  } else {
    Some(value.to_owned())
  }
}

///|
fn concat_parse_script(data : Bytes) -> Result[Array[ConcatEntry], String] {
  let entries : Array[ConcatEntry] = []
  let mut version = false
  for raw_view in concat_text(data).split("\n") {
    let raw = raw_view.to_owned()
    let line = raw.trim(chars=" \t\r")
    if line == "" || line.has_prefix("#") {
      continue
    }
    let (keyword, rest) = match hls_split_once(line, ' ') {
      (left, right) => (left.to_owned(), right.to_owned())
    }
    match keyword {
      "ffconcat" => {
        if rest.trim(chars=" \t") != "version 1.0" {
          return Err("concat: invalid version")
        }
        version = true
      }
      "file" => {
        let name = match concat_unquote(rest) {
          Some(v) => v
          None => return Err("concat: invalid file directive")
        }
        if !concat_safe_filename(name) {
          return Err("concat: unsafe file name")
        }
        entries.push({
          uri: name,
          duration_us: None,
          inpoint_us: None,
          outpoint_us: None,
        })
      }
      "duration" | "inpoint" | "outpoint" => {
        if entries.length() == 0 {
          return Err("concat: \{keyword} without file")
        }
        let value = match
          concat_duration_us(rest.trim(chars=" \t").to_owned()) {
          Some(v) => v
          None => return Err("concat: invalid \{keyword}")
        }
        let index = entries.length() - 1
        let entry = entries[index]
        entries[index] = match keyword {
          "duration" => { ..entry, duration_us: Some(value), }
          "inpoint" => { ..entry, inpoint_us: Some(value), }
          _ => { ..entry, outpoint_us: Some(value), }
        }
      }
      _ => return Err("concat: unsupported directive '\{keyword}'")
    }
  }
  if !version {
    return Err("concat: missing version header")
  }
  if entries.length() == 0 {
    return Err("concat: no files to concat")
  }
  for entry in entries {
    match (entry.inpoint_us, entry.outpoint_us) {
      (Some(inpoint), Some(outpoint)) =>
        if inpoint > outpoint {
          return Err("concat: outpoint precedes inpoint")
        }
      _ => ()
    }
  }
  Ok(entries)
}

///|
fn concat_rate(media : MediaFile, index : Int32) -> Double {
  match media.stream_timebase(index) {
    Some((rate, _)) if rate > 0.0 => rate
    _ => 1000000.0
  }
}

///|
fn concat_rescale(ticks : Int64, rate : Double) -> Int64 {
  let integer_rate = rate.to_int64()
  if integer_rate > 0L && integer_rate.to_double() == rate {
    @libavutil.av_rescale(ticks, 1000000L, integer_rate)
  } else {
    (ticks.to_double() * 1000000.0 / rate + 0.5).to_int64()
  }
}

///|
fn concat_ticks(us : Int64, rate : Double) -> Int64 {
  let integer_rate = rate.to_int64()
  if integer_rate > 0L && integer_rate.to_double() == rate {
    @libavutil.av_rescale(us, integer_rate, 1000000L)
  } else {
    (us.to_double() * rate / 1000000.0 + 0.5).to_int64()
  }
}

///|
/// Open an ffconcat script. `fetch` resolves each file URI; the default map
/// adapter is suitable for downloaded bundles, while custom callbacks can use
/// filesystem or network IO.
pub fn av_concat_open(
  data : Bytes,
  filename~ : String,
  fetch~ : MediaFetch,
) -> Result[ConcatDemux, String] {
  let entries = match concat_parse_script(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut streams : Array[StreamInfo] = []
  let rates : Array[Double] = []
  let packets : Array[MediaPacket] = []
  let mut start_us = 0L
  let mut duration_us = 0L
  for entry in entries {
    let uri = hls_resolve_uri(filename, entry.uri)
    let bytes = match fetch(uri, 0L, -1L) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let media = try
      MediaFile::open(bytes, filename=uri, fetch=Some(fetch))
    catch {
      e => return Err(e.message())
    } noraise {
      value => value
    }
    if media.format_name() == "concat" {
      return Err("concat: nested concat scripts are not supported")
    }
    if streams.length() == 0 {
      streams = media.streams()
      let mut i = 0
      while i < streams.length() {
        rates.push(concat_rate(media, i))
        i += 1
      }
    } else if streams.length() != media.streams().length() {
      return Err("concat: stream count changed at '\{uri}'")
    } else {
      let mut i = 0
      while i < streams.length() {
        let a = streams[i]
        let b = media.streams()[i]
        if a.codec_id != b.codec_id ||
          a.media_type != b.media_type ||
          a.sample_rate != b.sample_rate ||
          a.channels != b.channels ||
          a.width != b.width ||
          a.height != b.height {
          return Err("concat: stream parameters changed at '\{uri}'")
        }
        i += 1
      }
    }
    let inpoint = match entry.inpoint_us {
      Some(v) => v
      None => 0L
    }
    let outpoint = entry.outpoint_us
    let file_duration = match entry.duration_us {
      Some(v) => v
      None =>
        match outpoint {
          Some(v) => v - inpoint
          None =>
            match media.duration_seconds() {
              Some(v) => (v * 1000000.0).to_int64()
              None => 0L
            }
        }
    }
    while true {
      let next = try media.next_packet() catch {
        e => return Err(e.message())
      } noraise {
        value => value
      }
      let packet = match next {
        Some(v) => v
        None => break
      }
      let rate = rates[packet.stream_index.to_int()]
      let local_us = concat_rescale(packet.pts, rate)
      if local_us < inpoint {
        continue
      }
      if outpoint is Some(end) && local_us >= end {
        continue
      }
      packets.push({
        ..packet,
        pts: packet.pts + concat_ticks(start_us - inpoint, rate),
      })
    }
    if file_duration < 0L || start_us > 9223372036854775807L - file_duration {
      return Err("concat: duration overflow")
    }
    start_us += file_duration
    duration_us = start_us
  }
  Ok({ streams, rates, packets, duration_us: Some(duration_us), cursor: 0, })
}
