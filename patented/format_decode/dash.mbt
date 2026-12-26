// Moved to patented/format_decode on 2026-12-08.
///|
/// MoonBit port of the DASH MPD layer from FFmpeg 9.0.3
/// `libavformat/dashdec.c` (`parse_manifest`, `parse_manifest_adaptationset`,
/// `parse_manifest_representation`, `get_*_segment_list`, template expansion)
/// on top of the package's minimal XML parser.
/// Copyright (c) 2017 samsamsam@o2.pl based on HLS demux
/// Copyright (c) 2017 Steven Liu
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// Scope: static/dynamic MPD metadata, Period/AdaptationSet/Representation
/// inheritance, BaseURL chains, SegmentTemplate with `$Number$`/`$Time$`/
/// `$RepresentationID$`/`$Bandwidth$` substitution, SegmentTimeline (including
/// `r="-1"`), and duration-driven segment enumeration. The C's HTTP layer and
/// lazy per-representation download contexts stay at the platform boundary.
/// Open timeline repeats use presentationTimeOffset + Period duration as the
/// media-time bound; S@t and $Time$ retain their original media timestamps.
/// Omitted Period starts/durations are derived from adjacent known boundaries
/// and the MPD end; explicitly declared values are preserved.
///
/// SegmentList initialization/media ranges and SegmentBase `indexRange`
/// (parsed from the representation's `sidx` by segment_io.mbt) are consumed by
/// segment_io.mbt. SegmentList timelines supply per-URL times and durations;
/// a final open repeat can be bounded by the number of available SegmentURLs.
/// Out of scope: xlink remote elements, UTCTiming clock
/// synchronisation, multi-period overlap checks, and DRM (`ContentProtection`).

///|
pub(all) struct DashSegment {
  number : Int64
  /// Segment start in the representation's timescale.
  time : Int64
  duration : Int64
  uri : String
  /// SegmentList@mediaRange (inclusive start-end); empty for whole resources.
  media_range : String
}

///|
pub(all) struct DashRepresentation {
  id : String
  bandwidth : Int64
  codecs : String
  /// FFmpeg codec name derived from `codecs` ("h264", "aac", ...).
  codec : String
  mime_type : String
  width : Int32
  height : Int32
  frame_rate : String
  audio_sampling_rate : Int32
  sar : String
  /// Effective base URL (MPD/Period/AdaptationSet/Representation BaseURLs).
  base_url : String
  timescale : Int64
  start_number : Int64
  initialization : String
  initialization_range : String
  media_template : String
  /// SegmentTemplate@media absent: a single-file Representation.
  index_range : String
  segments : Array[DashSegment]
}

///|
pub(all) struct DashAdaptationSet {
  id : String
  content_type : String
  mime_type : String
  codecs : String
  lang : String
  width : Int32
  height : Int32
  frame_rate : String
  representations : Array[DashRepresentation]
}

///|
pub(all) struct DashPeriod {
  id : String
  start : Double
  duration : Double
  adaptation_sets : Array[DashAdaptationSet]
}

///|
pub(all) struct DashMpd {
  /// "static" or "dynamic".
  type_ : String
  profiles : String
  media_presentation_duration : Double
  min_buffer_time : Double
  base_url : String
  periods : Array[DashPeriod]
}

///|
/// ISO 8601 duration ("PT2.6S", "PT1H2M3.5S", "P1DT2H"). Years and months use
/// the 365/30-day approximation FFmpeg's `av_parse_time` does not need here.
pub fn dash_parse_duration(text : String) -> Double {
  let s = text.trim(chars=" \t\r\n")
  if s.length() == 0 || s[0].to_int() != 'P'.to_int() {
    return 0.0
  }
  let mut total = 0.0
  let mut number = StringBuilder()
  let mut is_time = false
  for c in s {
    let ch = c
    if ch == 'T' {
      is_time = true
    } else if (ch >= '0' && ch <= '9') || ch == '.' {
      number.write_char(ch)
    } else {
      let v = @string.parse_double(number.to_string()) catch { _ => 0.0 }
      number = StringBuilder()
      let scale = if ch == 'Y' {
        365.0 * 86400.0
      } else if ch == 'M' && !is_time {
        30.0 * 86400.0
      } else if ch == 'D' {
        86400.0
      } else if ch == 'H' {
        3600.0
      } else if ch == 'M' {
        60.0
      } else if ch == 'S' {
        1.0
      } else {
        0.0
      }
      total = total + v * scale
    }
  }
  total
}

///|
fn dash_time_scale(value : Double, timescale : Int64) -> Int64 {
  if value <= 0.0 || timescale <= 0L {
    0L
  } else {
    (value * timescale.to_double()).to_int64()
  }
}

///|
/// Substitute `$RepresentationID$`, `$Number[%0Nd]$`, `$Time$`, `$Bandwidth$`
/// and `$$` in a SegmentTemplate URL. */
pub fn dash_fill_template(
  template : String,
  representation_id : String,
  bandwidth : Int64,
  number : Int64,
  time : Int64,
) -> String {
  if !template.contains("$") {
    return template
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < template.length() {
    if template[i].to_int() == '$'.to_int() {
      // Find the closing '$' of this token.
      let mut j = i + 1
      while j < template.length() && template[j].to_int() != '$'.to_int() {
        j = j + 1
      }
      if j >= template.length() {
        sb.write_string(template[i:].to_owned())
        break
      }
      let token = template[i + 1:j].to_owned()
      if token == "" {
        sb.write_char('$')
      } else {
        let (name, fmt) = match token.find("%") {
          Some(k) => (token[0:k].to_owned(), token[k:].to_owned())
          None => (token, "")
        }
        let value = match name {
          "RepresentationID" => representation_id
          "Bandwidth" => bandwidth.to_string()
          "Number" => dash_format_number(number, fmt)
          "Time" => dash_format_number(time, fmt)
          _ => ""
        }
        sb.write_string(value)
      }
      i = j + 1
    } else {
      sb.write_char(template[i].to_int().unsafe_to_char())
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn dash_format_number(value : Int64, fmt : String) -> String {
  if fmt == "" {
    return value.to_string()
  }
  let mut width = 0
  for c in fmt {
    if c >= '0' && c <= '9' {
      width = width * 10 + (c.to_int() - '0'.to_int())
    }
  }
  let s = value.abs().to_string()
  let mut out = ""
  if width > s.length() {
    for _ in 0..<(width - s.length()) {
      out = out + "0"
    }
  }
  if value < 0L {
    "-" + out + s
  } else {
    out + s
  }
}

///|
fn dash_codec_name(codecs : String) -> String {
  let first = match codecs.find(",") {
    Some(i) => codecs[0:i].to_owned()
    None => codecs
  }
  let base = match first.find(".") {
    Some(i) => first[0:i].to_owned()
    None => first
  }
  match base {
    "avc1" | "avc3" | "avc2" | "avc4" => "h264"
    "hvc1" | "hev1" | "dvh1" | "dvhe" => "hevc"
    "av01" => "av1"
    "vp08" => "vp8"
    "vp09" => "vp9"
    "mp4a" => "aac"
    "mp3" => "mp3"
    "Opus" | "opus" => "opus"
    "ac-3" => "ac3"
    "ec-3" => "eac3"
    "flac" => "flac"
    "stpp" => "mov_text"
    "wvtt" => "webvtt"
    _ => ""
  }
}

///|
fn dash_trim_text(node : XmlNode) -> String {
  node.text.trim(chars=" \t\r\n").to_owned()
}

///|
fn dash_child_base_url(node : XmlNode) -> String {
  match node.child("BaseURL") {
    Some(b) => dash_trim_text(b)
    None => ""
  }
}

///|
fn dash_join_base(base : String, node : XmlNode) -> String {
  let sub = dash_child_base_url(node)
  if sub == "" {
    base
  } else {
    hls_resolve_uri(base, sub)
  }
}

///|
/// Merge addressing attributes and child groups from the nearest scope first.
/// A local SegmentTimeline or SegmentURL list replaces the inherited group;
/// omitted attributes/children retain their parent values.
fn dash_segment_node(
  period : XmlNode,
  adapt : XmlNode,
  rep : XmlNode,
  name : String,
) -> XmlNode? {
  let attributes : Array[(String, String)] = []
  let children : Array[XmlNode] = []
  let seen_attributes : Map[String, Bool] = Map([])
  let seen_children : Map[String, Bool] = Map([])
  let mut found = false
  for node in [rep, adapt, period] {
    if node.child(name) is Some(child) {
      found = true
      for (key, value) in child.attributes {
        let attribute_name = xml_local_name(key)
        if !seen_attributes.contains(attribute_name) {
          attributes.push((key, value))
          seen_attributes[attribute_name] = true
        }
      }
      for item in child.children {
        if !seen_children.contains(xml_local_name(item.name)) {
          children.push(item)
        }
      }
      // Mark only after this scope so all sibling SegmentURL entries survive.
      for item in child.children {
        seen_children[xml_local_name(item.name)] = true
      }
    }
  }
  if found {
    Some({ name, attributes, children, text: "", })
  } else {
    None
  }
}

///|
pub fn dash_segments_from_timeline(
  timeline : XmlNode,
  start_number : Int64,
  period_end : Int64,
  media : String,
  rep_id : String,
  bandwidth : Int64,
  base : String,
  expected_count~ : Int32? = None,
) -> Result[Array[DashSegment], String] {
  let out : Array[DashSegment] = []
  let s_nodes = timeline.children_named("S")
  let mut current_time = 0L
  let mut number = start_number
  let mut i = 0
  while i < s_nodes.length() {
    let s = s_nodes[i]
    let t = match s.attr("t") {
      Some(v) => @string.parse_int64(v) catch { _ => current_time }
      None => current_time
    }
    let d = match s.attr("d") {
      Some(v) => @string.parse_int64(v) catch { _ => 0L }
      None => 0L
    }
    let r = match s.attr("r") {
      Some(v) => @string.parse_int64(v) catch { _ => 0L }
      None => 0L
    }
    if d <= 0L {
      i = i + 1
      continue
    }
    if t < 0L || number < 0L {
      return Err("dash: negative timeline time or sequence number")
    }
    let mut repeats = r
    if r < 0L {
      // Repeat until the next S@t or the end of the period.
      let next_t = if i + 1 < s_nodes.length() {
        match s_nodes[i + 1].attr("t") {
          Some(v) => @string.parse_int64(v) catch { _ => 0L }
          None => 0L
        }
      } else {
        0L
      }
      let end = if next_t > t {
        next_t
      } else if period_end > t {
        period_end
      } else {
        t
      }
      // ceil((end-t)/d)-1, without overflowing by adding d first.
      repeats = if end > t {
        (end - t - 1L) / d
      } else {
        match expected_count {
          Some(count) => (count - out.length()).to_int64() - 1L
          None => 0L
        }
      }
    }
    if expected_count is Some(count) &&
      (repeats < 0L || repeats >= (count - out.length()).to_int64()) {
      return Err("dash: SegmentTimeline does not match SegmentURL count")
    }
    let max_value = 9223372036854775807L
    // MAX_TIMELINE_SEGMENTS (1 << 24) over all the entries, so that a huge
    // `r` attribute is rejected before the segment list is built
    if repeats + 1L > 16777216L - out.length().to_int64() {
      return Err("dash: timeline has too many segments")
    }
    if repeats > max_value - number || repeats + 1L > (max_value - t) / d {
      return Err("dash: timeline time or sequence number overflow")
    }
    for k in 0..<=repeats.to_int() {
      let seg_time = t + d * k.to_int64()
      let uri = dash_fill_template(media, rep_id, bandwidth, number, seg_time)
      out.push({
        number,
        time: seg_time,
        duration: d,
        uri: hls_resolve_uri(base, uri),
        media_range: "",
      })
      if number < max_value {
        number += 1L
      } else if i + 1 < s_nodes.length() {
        return Err("dash: timeline time or sequence number overflow")
      }
    }
    current_time = t + d * (repeats + 1L)
    i = i + 1
  }
  if expected_count is Some(count) && out.length() != count {
    return Err("dash: SegmentTimeline does not match SegmentURL count")
  }
  Ok(out)
}

///|
fn dash_period_media_end(
  node : XmlNode,
  duration : Double,
  timescale : Int64,
) -> Int64 {
  let ticks = dash_time_scale(duration, timescale)
  let offset = @string.parse_int64(node.attr_or("presentationTimeOffset", "0")) catch {
    _ => 0L
  }
  let offset = if offset < 0L { 0L } else { offset }
  if ticks <= 0L {
    0L
  } else if offset > 9223372036854775807L - ticks {
    9223372036854775807L
  } else {
    offset + ticks
  }
}

///|
fn dash_parse_representation(
  rep : XmlNode,
  adapt : XmlNode,
  period : XmlNode,
  period_duration : Double,
  base : String,
) -> Result[DashRepresentation, String] {
  let id = rep.attr_or("id", "")
  let bandwidth = match rep.attr("bandwidth") {
    Some(v) => @string.parse_int64(v) catch { _ => 0L }
    None => 0L
  }
  let codecs = rep.attr_or("codecs", adapt.attr_or("codecs", ""))
  let mime_type = rep.attr_or("mimeType", adapt.attr_or("mimeType", ""))
  let width = match rep.attr("width") {
    Some(v) => @string.parse_int(v) catch { _ => 0 }
    None =>
      match adapt.attr("maxWidth") {
        Some(v) => @string.parse_int(v) catch { _ => 0 }
        None =>
          match adapt.attr("width") {
            Some(v) => @string.parse_int(v) catch { _ => 0 }
            None => 0
          }
      }
  }
  let height = match rep.attr("height") {
    Some(v) => @string.parse_int(v) catch { _ => 0 }
    None =>
      match adapt.attr("maxHeight") {
        Some(v) => @string.parse_int(v) catch { _ => 0 }
        None =>
          match adapt.attr("height") {
            Some(v) => @string.parse_int(v) catch { _ => 0 }
            None => 0
          }
      }
  }
  let frame_rate = rep.attr_or("frameRate", adapt.attr_or("frameRate", ""))
  let sampling_rate = match rep.attr("audioSamplingRate") {
    Some(v) => @string.parse_int(v) catch { _ => 0 }
    None => 0
  }
  let sar = rep.attr_or("sar", "")
  let rep_base = dash_join_base(base, rep)
  let mut timescale = 1L
  let mut start_number = 1L
  let mut initialization = ""
  let mut media_template = ""
  let mut index_range = ""
  let mut initialization_range = ""
  let mut segments : Array[DashSegment] = []
  match dash_segment_node(period, adapt, rep, "SegmentTemplate") {
    Some(tmpl) => {
      timescale = match tmpl.attr("timescale") {
        Some(v) => @string.parse_int64(v) catch { _ => 1L }
        None => 1L
      }
      if timescale < 1L {
        timescale = 1L
      }
      start_number = match tmpl.attr("startNumber") {
        Some(v) => @string.parse_int64(v) catch { _ => 1L }
        None => 1L
      }
      initialization = tmpl.attr_or("initialization", "")
      media_template = tmpl.attr_or("media", "")
      index_range = tmpl.attr_or("indexRange", "")
      if initialization != "" {
        initialization = hls_resolve_uri(
          rep_base,
          dash_fill_template(initialization, id, bandwidth, start_number, 0L),
        )
      }
      if media_template != "" {
        // Period duration is presentation time; S@t and $Time$ use media time.
        // An unknown duration must remain unbounded rather than end at PTO.
        let period_end = dash_period_media_end(tmpl, period_duration, timescale)
        match tmpl.child("SegmentTimeline") {
          Some(tl) =>
            segments = match
              dash_segments_from_timeline(
                tl, start_number, period_end, media_template, id, bandwidth, rep_base,
              ) {
              Ok(value) => value
              Err(e) => return Err(e)
            }
          None => {
            let seg_duration = match tmpl.attr("duration") {
              Some(v) => @string.parse_int64(v) catch { _ => 0L }
              None => 0L
            }
            if seg_duration > 0L && period_duration > 0.0 {
              let total = dash_time_scale(period_duration, timescale)
              let count = if total > 0L {
                1L + (total - 1L) / seg_duration
              } else {
                0L
              }
              if count > 2147483647L {
                return Err("dash: template has too many segments")
              }
              if start_number < 0L ||
                (
                  count > 0L &&
                  start_number > 9223372036854775807L - (count - 1L)
                ) {
                return Err("dash: template sequence number overflow")
              }
              for k in 0..<count.to_int() {
                let number = start_number + k.to_int64()
                let time = seg_duration * k.to_int64()
                let uri = dash_fill_template(
                  media_template, id, bandwidth, number, time,
                )
                segments.push({
                  number,
                  time,
                  duration: seg_duration,
                  uri: hls_resolve_uri(rep_base, uri),
                  media_range: "",
                })
              }
            }
          }
        }
      }
    }
    None => {
      // SegmentBase / SegmentList style: expose the BaseURL as a single URI.
      match dash_segment_node(period, adapt, rep, "SegmentBase") {
        Some(sb) => {
          index_range = sb.attr_or("indexRange", "")
          match sb.child("Initialization") {
            Some(init) => {
              initialization_range = init.attr_or("range", "")
              let src = init.attr_or("sourceURL", "")
              if src != "" {
                initialization = hls_resolve_uri(rep_base, src)
              } else if initialization_range != "" {
                initialization = rep_base
              }
            }
            None => ()
          }
        }
        None => ()
      }
      match dash_segment_node(period, adapt, rep, "SegmentList") {
        Some(sl) => {
          timescale = @string.parse_int64(sl.attr_or("timescale", "1")) catch {
            _ => 1L
          }
          if timescale < 1L {
            timescale = 1L
          }
          start_number = @string.parse_int64(sl.attr_or("startNumber", "1")) catch {
            _ => 1L
          }
          initialization_range = match sl.child("Initialization") {
            Some(init) => init.attr_or("range", "")
            None => ""
          }
          initialization = match sl.child("Initialization") {
            Some(init) =>
              hls_resolve_uri(rep_base, init.attr_or("sourceURL", ""))
            None => ""
          }
          let dur = match sl.attr("duration") {
            Some(v) => @string.parse_int64(v) catch { _ => 0L }
            None => 0L
          }
          if dur < 0L || start_number < 0L {
            return Err("dash: negative SegmentList duration or sequence number")
          }
          let urls = sl.children_named("SegmentURL")
          let timing = match sl.child("SegmentTimeline") {
            Some(timeline) if urls.length() > 0 =>
              match
                dash_segments_from_timeline(
                  timeline,
                  start_number,
                  dash_period_media_end(sl, period_duration, timescale),
                  "",
                  id,
                  bandwidth,
                  rep_base,
                  expected_count=Some(urls.length()),
                ) {
                Ok(value) => Some(value)
                Err(e) => return Err(e)
              }
            _ => None
          }
          for index, su in urls {
            let (segment_time, segment_duration) = match timing {
              Some(items) => (items[index].time, items[index].duration)
              None => {
                if dur > 0L && index.to_int64() > 9223372036854775807L / dur {
                  return Err(
                    "dash: SegmentList time or sequence number overflow",
                  )
                }
                (dur * index.to_int64(), dur)
              }
            }
            let index = index.to_int64()
            if index > 9223372036854775807L - start_number {
              return Err("dash: SegmentList time or sequence number overflow")
            }
            segments.push({
              number: start_number + index,
              time: segment_time,
              duration: segment_duration,
              uri: hls_resolve_uri(rep_base, su.attr_or("media", "")),
              media_range: su.attr_or("mediaRange", ""),
            })
          }
        }
        None => ()
      }
      if media_template == "" &&
        segments.length() == 0 &&
        index_range == "" &&
        dash_segment_node(period, adapt, rep, "SegmentList") is None {
        // A single-file Representation: BaseURL itself is the media URL.
        segments.push({
          number: 0L,
          time: 0L,
          duration: dash_time_scale(period_duration, 1L),
          uri: rep_base,
          media_range: "",
        })
      }
    }
  }
  Ok({
    id,
    bandwidth,
    codecs,
    codec: dash_codec_name(codecs),
    mime_type,
    width,
    height,
    frame_rate,
    audio_sampling_rate: sampling_rate,
    sar,
    base_url: rep_base,
    timescale,
    start_number,
    initialization,
    initialization_range,
    media_template,
    index_range,
    segments,
  })
}

///|
fn dash_period_timing(
  nodes : Array[XmlNode],
  total : Double,
) -> Array[(Double, Double)] {
  let starts : Array[Double?] = [
    for node in nodes => {
      match node.attr("start") {
        Some(value) => Some(dash_parse_duration(value))
        None => None
      }
    }
  ]
  let durations : Array[Double?] = [
    for node in nodes => {
      match node.attr("duration") {
        Some(value) => Some(dash_parse_duration(value))
        None => None
      }
    }
  ]
  if nodes.length() == 0 {
    return []
  }
  if starts[0] is None {
    starts[0] = Some(0.0)
  }
  starts.push(if total > 0.0 { Some(total) } else { None })
  // Known durations propagate starts in either direction. The MPD end is a
  // final boundary, allowing a trailing duration to resolve its missing start.
  for i in 0..<nodes.length() {
    if starts[i + 1] is None {
      match (starts[i], durations[i]) {
        (Some(start), Some(duration)) => starts[i + 1] = Some(start + duration)
        _ => ()
      }
    }
  }
  for step in 0..<nodes.length() {
    let i = nodes.length() - step - 1
    if starts[i] is None {
      match (starts[i + 1], durations[i]) {
        (Some(end), Some(duration)) if end >= duration =>
          starts[i] = Some(end - duration)
        _ => ()
      }
    }
  }
  let result : Array[(Double, Double)] = []
  for i in 0..<nodes.length() {
    let duration = match durations[i] {
      Some(value) => value
      None =>
        match (starts[i], starts[i + 1]) {
          (Some(start), Some(end)) if end >= start => end - start
          _ => 0.0
        }
    }
    result.push((starts[i].unwrap_or(0.0), duration))
  }
  result
}

///|
/// Parse an MPD document. `base_uri` is the MPD's own URL (used to resolve
/// relative BaseURLs/templates; "" keeps them relative).
/// Unrepresentable segment counts, timestamps or sequence numbers return Err
/// instead of wrapping during eager segment enumeration.
pub fn av_dash_parse(
  text : String,
  base_uri~ : String = "",
) -> Result[DashMpd, String] {
  let root = match xml_parse(text) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if xml_local_name(root.name) != "MPD" {
    return Err("EINVAL: not an MPD document")
  }
  let mpd_base = dash_join_base(base_uri, root)
  let duration = dash_parse_duration(
    root.attr_or("mediaPresentationDuration", ""),
  )
  let min_buffer = dash_parse_duration(root.attr_or("minBufferTime", ""))
  let mpd : DashMpd = {
    type_: root.attr_or("type", "static"),
    profiles: root.attr_or("profiles", ""),
    media_presentation_duration: duration,
    min_buffer_time: min_buffer,
    base_url: mpd_base,
    periods: [],
  }
  let period_nodes = root.children_named("Period")
  let timing = dash_period_timing(period_nodes, duration)
  for period_index, period_node in period_nodes {
    let (period_start, period_dur) = timing[period_index]
    let period_base = dash_join_base(mpd_base, period_node)
    let period : DashPeriod = {
      id: period_node.attr_or("id", ""),
      start: period_start,
      duration: period_dur,
      adaptation_sets: [],
    }
    for adapt_node in period_node.children_named("AdaptationSet") {
      let adapt_base = dash_join_base(period_base, adapt_node)
      let adapt : DashAdaptationSet = {
        id: adapt_node.attr_or("id", ""),
        content_type: adapt_node.attr_or("contentType", ""),
        mime_type: adapt_node.attr_or("mimeType", ""),
        codecs: adapt_node.attr_or("codecs", ""),
        lang: adapt_node.attr_or("lang", ""),
        width: match adapt_node.attr("maxWidth") {
          Some(v) => @string.parse_int(v) catch { _ => 0 }
          None =>
            match adapt_node.attr("width") {
              Some(v) => @string.parse_int(v) catch { _ => 0 }
              None => 0
            }
        },
        height: match adapt_node.attr("maxHeight") {
          Some(v) => @string.parse_int(v) catch { _ => 0 }
          None =>
            match adapt_node.attr("height") {
              Some(v) => @string.parse_int(v) catch { _ => 0 }
              None => 0
            }
        },
        frame_rate: adapt_node.attr_or("frameRate", ""),
        representations: [],
      }
      for rep_node in adapt_node.children_named("Representation") {
        adapt.representations.push(
          match
            dash_parse_representation(
              rep_node, adapt_node, period_node, period_dur, adapt_base,
            ) {
            Ok(value) => value
            Err(e) => return Err(e)
          },
        )
      }
      period.adaptation_sets.push(adapt)
    }
    mpd.periods.push(period)
  }
  Ok(mpd)
}
