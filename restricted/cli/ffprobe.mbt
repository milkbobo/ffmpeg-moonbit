// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c (the
// `-show_format` / `-show_streams` sections): the ffprobe output formats
// on top of the restricted media probe envelope.
// Copyright (c) 2007-2010 Stefano Sabatini
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `restricted ffprobe INPUT [-of FORMAT] [-show_entries SPEC]
/// [-show_format] [-show_streams] [-show_packets] [-count_packets]`: the
/// format, stream and packet sections of INPUT in any ffprobe writer
/// (default, compact, csv, flat, ini, json, xml). With no `-show_*` option
/// the format and stream sections are shown.
fn cli_ffprobe(args : Array[String]) -> Unit raise {
  let opts = args
  let mut input = ""
  let mut output_format = "default"
  let mut show_format = false
  let mut show_streams = false
  let mut show_packets = false
  let mut count_packets = false
  let mut show_chapters = false
  let entries : Array[String] = []
  let mut i = 0
  while i < opts.length() {
    let a = opts[i]
    i = i + 1
    let take = fn() -> String raise {
      if i >= opts.length() {
        fail("ffprobe: Argument '\{a}' requires a parameter")
      }
      let v = opts[i]
      i = i + 1
      v
    }
    if a is "-of" || a is "-print_format" {
      output_format = take()
    } else if a is "-show_format" {
      show_format = true
    } else if a is "-show_streams" {
      show_streams = true
    } else if a is "-show_packets" {
      show_packets = true
    } else if a is "-count_packets" {
      count_packets = true
    } else if a is "-show_chapters" {
      show_chapters = true
    } else if a is "-show_entries" {
      entries.push(take())
    } else if a is "-v" || a is "-loglevel" {
      let _ = take()
    } else if a is "-pretty" {
      ()
    } else if a.length() > 1 && a[0] == '-' {
      fail("ffprobe: Unrecognized option '\{a}'")
    } else if input is "" {
      input = a
    } else {
      fail("ffprobe: You have to specify one input file.")
    }
  }
  if input is "" {
    fail("ffprobe: You have to specify one input file.")
  }
  let (format, format_args) = match
    @ffprobe.probe_parse_output_format(output_format) {
    Ok(pair) => pair
    Err(e) => fail(e)
  }
  let selector = @ffprobe.ProbeSelector::new()
  let prune = entries.length() > 0
  for spec in entries {
    match selector.show_entries(spec) {
      Ok(_) => ()
      Err(e) => fail(e)
    }
  }
  if prune && selector.check(@ffprobe.Frames) {
    fail("ffprobe: -show_frames is not supported by this build")
  }
  show_chapters = show_chapters || selector.check(@ffprobe.Chapters)
  show_packets = show_packets || selector.check(@ffprobe.Packets)
  let bytes = @fs.read_file_to_bytes(input)
  let envelope = match @media.probe_media(bytes) {
    Some(envelope) => envelope
    None => fail("ffprobe: \{input}: Invalid data found when processing input")
  }
  let invalid = fn() -> (Json, Array[Json]) raise {
    fail("ffprobe: \{input}: Invalid data found when processing input")
  }
  let (fmt, streams) = match envelope {
    Object(report) =>
      match report.get("probe") {
        Some(Object(probe)) =>
          match (probe.get("format"), probe.get("streams")) {
            (Some(fmt), Some(Array(streams))) => (fmt, streams)
            _ => invalid()
          }
        _ => invalid()
      }
    _ => invalid()
  }
  let format_name = match fmt {
    Object(object) =>
      match object.get("format_name") {
        Some(String(name)) =>
          // the envelope names an Ogg stream by its codec too
          if name.has_prefix("ogg") {
            "ogg"
          } else {
            name
          }
        _ => ""
      }
    _ => ""
  }
  let duration = match fmt {
    Object(object) =>
      match object.get("duration") {
        Some(Number(seconds, ..)) => seconds
        _ => 0.0
      }
    _ => 0.0
  }
  // the packets, when asked for: only containers with a packet index
  // (`probe_packets`) can report them
  let found = @media.probe_packets(bytes)
  if show_chapters &&
    (found is None || found.unwrap().chapters is None) {
    fail(
      "ffprobe: \{input}: -show_chapters is not supported for this input by this build",
    )
  }
  if (show_packets || count_packets) && found is None {
    fail(
      "ffprobe: \{input}: -show_packets and -count_packets are not supported for this input by this build",
    )
  }
  // the stream section also takes header-stated facts from the index
  let index = match found {
    Some(index) => index
    None =>
      @media.ProbePackets::{
        time_bases: [],
        packets: [],
        bit_rates: [],
        extradata_sizes: [],
        codec_types: [],
        chapters: None,
      }
  }
  let show_all = !(
    show_format ||
    show_streams ||
    show_packets ||
    show_chapters ||
    prune
  )
  let sections : Array[@ffprobe.ProbeNode] = []
  if show_packets {
    let list = @ffprobe.ProbeNode::new(@ffprobe.Packets)
    for packet in index.packets {
      ignore(
        list.sub(
          ffprobe_packet_node(
            packet,
            streams,
            index.time_bases[packet.stream_index],
            index~,
            tags=ffprobe_tag_pairs(fmt),
          ),
        ),
      )
    }
    sections.push(list)
  }
  if show_all ||
    show_streams ||
    (prune && selector.check(@ffprobe.Streams)) {
    let section = @ffprobe.ProbeNode::new(@ffprobe.Streams)
    for i, stream in streams {
      ignore(
        section.sub(
          ffprobe_stream_node(
            stream,
            bytes,
            format_name,
            duration,
            read_packets=if count_packets {
              ffprobe_stream_packet_count(index.packets, i)
            } else {
              0L
            },
            fmt~,
            index~,
            position=i,
            json=output_format is "json",
            xml=output_format is "xml",
          ),
        ),
      )
    }
    sections.push(section)
  }
  // the chapters, after the streams as upstream prints them
  // the default writer prints nothing for a file without chapters; the
  // others print the empty section
  if show_chapters &&
    (index.chapters.unwrap().chapters.length() > 0 ||
      output_format is "json" ||
      output_format is "xml" ||
      output_format is "ini") {
    let chapters = index.chapters.unwrap()
    let (num, den) = chapters.time_base
    let list = @ffprobe.ProbeNode::new(@ffprobe.Chapters)
    for chapter in chapters.chapters {
      let c = list.sub(@ffprobe.ProbeNode::new(@ffprobe.Chapter))
      c.int("id", chapter.id)
      c.str("time_base", "\{num}/\{den}")
      c.int("start", chapter.start)
      c.str(
        "start_time",
        @ffprobe.probe_time(chapter.start.to_double() * num.to_double() / den.to_double()),
      )
      c.int("end", chapter.end)
      c.str(
        "end_time",
        @ffprobe.probe_time(chapter.end.to_double() * num.to_double() / den.to_double()),
      )
      let t = c.sub(@ffprobe.ProbeNode::new(@ffprobe.ChapterTags))
      for tag in chapter.tags {
        let (key, value) = tag
        t.str(key, value)
      }
    }
    sections.push(list)
  }
  if show_all ||
    show_format ||
    (prune && selector.check(@ffprobe.Format)) {
    sections.push(
      ffprobe_format_node(input, bytes, fmt, format_name, streams.length()),
    )
  }
  match @ffprobe.probe_render(sections, format~, args=format_args, selector~, prune~) {
    Ok(text) => {
      // a report with nothing in it prints nothing at all
      let out = text[:text.length() - 1].to_owned()
      if out != "" {
        println(out)
      }
    }
    Err(e) => fail(e)
  }
}

///|
/// One stream of the probe report: the envelope's fields, then what ffprobe
/// derives for an audio stream from the codec, the sample rate, the channel
/// count and the container (`avcodec_parameters` defaults of `ffprobe`).
/// `read_packets` are the packets counted for this stream (`-count_packets`).
fn ffprobe_stream_node(
  stream : Json,
  bytes : Bytes,
  format_name : String,
  duration : Double,
  read_packets~ : Int64 = 0L,
  fmt~ : Json,
  index~ : @media.ProbePackets,
  position~ : Int,
  json~ : Bool = false,
  xml~ : Bool = false,
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Stream)
  let object = match stream {
    Object(object) => object
    _ => Map([])
  }
  let text = fn(key : String) -> String {
    match object.get(key) {
      Some(String(value)) => value
      _ => ""
    }
  }
  let number = fn(key : String) -> Int {
    match object.get(key) {
      Some(Number(value, ..)) => value.to_int()
      Some(String(value)) => @string.parse_int(value) catch { _ => 0 }
      _ => 0
    }
  }
  let codec = text("codec_name")
  let kind = text("codec_type")
  match object.get("index") {
    Some(value) => ffprobe_add_value(n, "index", value)
    None => n.int("index", 0L)
  }
  n.str("codec_name", codec)
  let (long, mime, sample_fmt, bits) = ffprobe_audio_codec(codec)
  if kind is "audio" && long != "" {
    n.str("codec_long_name", long)
  }
  // the JSON and XML writers print no profile line for a codec without one
  if !(json || xml) {
    n.str("profile", "unknown")
  }
  n.str("codec_type", kind)
  // the RIFF format tag of a WAVE file's first stream
  // WAVE_FORMAT_EXTENSIBLE carries a PCM tag in its subformat
  let extensible = ffprobe_wave_mask(bytes)
  let tag = if extensible >= 0 {
    1
  } else if format_name is "wav" {
    ffprobe_wave_tag(bytes)
  } else {
    0
  }
  n.str(
    "codec_tag_string",
    "[\{tag & 0xFF}][\{(tag >> 8) & 0xFF}][0][0]",
  )
  n.str(
    "codec_tag",
    "0x\{ffprobe_hex2((tag >> 8) & 0xFF)}\{ffprobe_hex2(tag & 0xFF)}",
  )
  if mime != "" {
    n.str("mime_codec_string", mime)
  }
  if kind is "audio" && sample_fmt != "" {
    n.str("sample_fmt", sample_fmt)
  }
  if kind is "video" {
    for key in ["width", "height", "coded_width", "coded_height", "pix_fmt"] {
      match object.get(key) {
        Some(value) => ffprobe_add_value(n, key, value)
        None => ()
      }
    }
    ffprobe_video_fields(n)
  }
  let rate = number("sample_rate")
  let channels = number("channels")
  // the JSON writer quotes the rate like upstream's ffprobe does
  match object.get("sample_rate") {
    Some(String(value)) => n.str("sample_rate", value)
    Some(Number(value, ..)) => n.str("sample_rate", value.to_string())
    _ => ()
  }
  match object.get("channels") {
    Some(value) => ffprobe_add_value(n, "channels", value)
    None => ()
  }
  // the packets of this stream, when they were counted
  let counted = read_packets
  if kind is "audio" {
    ffprobe_audio_fields(
      n,
      codec,
      bits,
      format_name,
      duration,
      rate,
      channels,
      extensible,
      counted~,
      index_bit_rate=ffprobe_index_value(index, position, bit_rate=true),
      index_extradata=ffprobe_index_value(index, position, bit_rate=false).to_int(),
      json~,
      xml~,
    )
  }
  match object.get("tags") {
    Some(Object(tags)) => {
      let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamTags))
      for key, tag in tags {
        ffprobe_add_value(t, key, tag)
      }
    }
    _ => ()
  }
  ffprobe_disposition(n)
  // Ogg Vorbis comments are stream metadata (`ogg_read_header`); the
  // envelope files them under the format
  if format_name is "ogg" {
    for tag in ffprobe_format_tags(fmt) {
      let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamTags))
      for key, value in tag {
        ffprobe_add_value(t, key, value)
      }
    }
  }
  n
}

///|
/// What ffprobe derives for a codec: its long name, its RFC 6381 codec
/// string, the sample format of its decoder and its bits per coded sample.
fn ffprobe_audio_codec(codec : String) -> (String, String, String, Int) {
  match codec {
    "flac" => ("FLAC (Free Lossless Audio Codec)", "flac", "s16", 0)
    "vorbis" => ("Vorbis", "vorbis", "fltp", 0)
    "opus" => ("Opus", "opus", "flt", 0)
    "mp3" => ("MP3 (MPEG audio layer 3)", "mp4a.40.34", "fltp", 0)
    "mp2" => ("MP2 (MPEG audio layer 2)", "mp4a.40.33", "fltp", 0)
    "mp1" => ("MP1 (MPEG audio layer 1)", "", "fltp", 0)
    "alac" => ("ALAC (Apple Lossless Audio Codec)", "", "", 0)
    "adpcm_ms" => ("ADPCM Microsoft", "", "s16", 4)
    "wavpack" => ("WavPack", "", "", 0)
    "tta" => ("TTA (True Audio)", "", "", 0)
    "pcm_s16le" => ("PCM signed 16-bit little-endian", "", "s16", 16)
    "pcm_s16be" => ("PCM signed 16-bit big-endian", "", "s16", 16)
    "pcm_s24le" => ("PCM signed 24-bit little-endian", "", "s32", 24)
    "pcm_s24be" => ("PCM signed 24-bit big-endian", "", "s32", 24)
    "pcm_s32le" => ("PCM signed 32-bit little-endian", "", "s32", 32)
    "pcm_s32be" => ("PCM signed 32-bit big-endian", "", "s32", 32)
    "pcm_u8" => ("PCM unsigned 8-bit", "", "u8", 8)
    "pcm_s8" => ("PCM signed 8-bit", "", "s8", 8)
    "pcm_f32le" => ("PCM 32-bit floating-point little-endian", "", "flt", 32)
    "pcm_f64le" => ("PCM 64-bit floating-point little-endian", "", "dbl", 64)
    _ => ("", "", "", 0)
  }
}

///|
/// The stream kind the packet index read from the container's stream
/// headers, "" when it states none.
fn ffprobe_index_codec_type(index : @media.ProbePackets, stream : Int) -> String {
  if stream < 0 || stream >= index.codec_types.length() {
    ""
  } else {
    index.codec_types[stream]
  }
}

///|
/// The bit rate (or the extradata size) the packet index states for stream
/// `index`, 0 when none.
fn ffprobe_index_value(
  index : @media.ProbePackets,
  stream : Int,
  bit_rate~ : Bool,
) -> Int64 {
  if stream < 0 || stream >= index.bit_rates.length() {
    return 0L
  }
  if bit_rate {
    index.bit_rates[stream]
  } else {
    index.extradata_sizes[stream].to_int64()
  }
}

///|
/// The packets of stream `index` (`-count_packets`).
fn ffprobe_stream_packet_count(
  packets : Array[@media.ProbePacket],
  index : Int,
) -> Int64 {
  let mut counted = 0
  for packet in packets {
    if packet.stream_index == index {
      counted = counted + 1
    }
  }
  counted.to_int64()
}

///|
/// `nb_read_packets`: the count, or N/A when none was read (`-count_packets`).
fn ffprobe_read_packets(n : @ffprobe.ProbeNode, counted : Int64) -> Unit {
  if counted > 0L {
    n.str("nb_read_packets", counted.to_string())
  } else {
    n.na("nb_read_packets", "N/A")
  }
}

///|
/// One packet (`show_packet`), its times in the stream's time base.
fn ffprobe_packet_node(
  packet : @media.ProbePacket,
  streams : Array[Json],
  time_base : (Int64, Int64),
  index~ : @media.ProbePackets,
  tags~ : Array[(String, String)] = [],
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Packet)
  let kind = ffprobe_index_codec_type(index, packet.stream_index)
  if kind != "" {
    n.str("codec_type", kind)
  } else if packet.stream_index < streams.length() {
    match streams[packet.stream_index] {
      Object(object) =>
        match object.get("codec_type") {
          Some(String(kind)) => n.str("codec_type", kind)
          _ => ()
        }
      _ => ()
    }
  }
  n.int("stream_index", packet.stream_index.to_int64())
  ffprobe_packet_time(n, "pts", packet.pts, time_base)
  ffprobe_packet_time(n, "dts", packet.dts, time_base)
  let (num, den) = time_base
  if packet.duration >= 0L && den > 0L {
    n.int("duration", packet.duration)
    n.str(
      "duration_time",
      @ffprobe.probe_time(
        packet.duration.to_double() * num.to_double() / den.to_double(),
      ),
    )
  } else {
    n.na("duration", "N/A")
    n.na("duration_time", "N/A")
  }
  n.str("size", packet.size.to_string())
  if packet.pos >= 0L {
    n.str("pos", packet.pos.to_string())
  } else {
    n.na("pos", "N/A")
  }
  n.str(
    "flags",
    "\{if packet.keyframe { 'K' } else { '_' }}\{if packet.discard { 'D' } else { '_' }}_",
  )
  if packet.strings_metadata {
    let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.PacketTags))
    for tag in tags {
      let (key, value) = tag
      t.str(key, value)
    }
    let list = n.sub(@ffprobe.ProbeNode::new(@ffprobe.PacketSideDataList))
    let side = list.sub(@ffprobe.ProbeNode::new(@ffprobe.PacketSideData))
    side.type_name = "Strings Metadata"
    side.str("side_data_type", "Strings Metadata")
  }
  if packet.discard_padding > 0L || packet.skip_samples > 0L {
    let list = n.sub(@ffprobe.ProbeNode::new(@ffprobe.PacketSideDataList))
    let side = list.sub(@ffprobe.ProbeNode::new(@ffprobe.PacketSideData))
    side.type_name = "Skip Samples"
    side.str("side_data_type", "Skip Samples")
    side.int("skip_samples", packet.skip_samples)
    side.int("discard_padding", packet.discard_padding)
    side.int("skip_reason", 0L)
    side.int("discard_reason", 0L)
  }
  n
}

///|
/// A timestamp and its seconds, or N/A for both (`-1` is unknown).
fn ffprobe_packet_time(
  n : @ffprobe.ProbeNode,
  key : String,
  stamp : Int64,
  time_base : (Int64, Int64),
) -> Unit {
  let (num, den) = time_base
  if stamp != @media.PROBE_NOPTS && den > 0L {
    n.int(key, stamp)
    n.str(
      "\{key}_time",
      @ffprobe.probe_time(stamp.to_double() * num.to_double() / den.to_double()),
    )
  } else {
    n.na(key, "N/A")
    n.na("\{key}_time", "N/A")
  }
}

///|
/// The video stream fields ffprobe prints for a stream the envelope only
/// knows the geometry and the pixel format of.
fn ffprobe_video_fields(n : @ffprobe.ProbeNode) -> Unit {
  n.int("level", -99L)
  n.str("color_range", "unknown")
  n.str("color_space", "unknown")
  n.str("color_transfer", "unknown")
  n.str("color_primaries", "unknown")
  n.str("chroma_location", "unspecified")
  n.str("field_order", "unknown")
  n.na("refs", "N/A")
  n.na("id", "N/A")
  n.str("r_frame_rate", "0/0")
  n.str("avg_frame_rate", "0/0")
  n.na("time_base", "N/A")
  n.na("start_pts", "N/A")
  n.na("start_time", "N/A")
  n.na("duration_ts", "N/A")
  n.na("duration", "N/A")
  n.na("bit_rate", "N/A")
  n.na("max_bit_rate", "N/A")
  n.na("bits_per_raw_sample", "N/A")
  n.na("nb_frames", "N/A")
  n.na("nb_read_frames", "N/A")
  n.na("nb_read_packets", "N/A")
}

///|
/// The audio stream fields after the channel count.
fn ffprobe_audio_fields(
  n : @ffprobe.ProbeNode,
  codec : String,
  bits : Int,
  format_name : String,
  duration : Double,
  rate : Int,
  channels : Int,
  extensible : Int,
  counted~ : Int64,
  index_bit_rate~ : Int64 = 0L,
  index_extradata~ : Int = 0,
  json~ : Bool,
  xml~ : Bool,
) -> Unit {
  // the layout of the extensible mask, else the default
  let layout = if extensible >= 0 {
    match extensible {
      0x4 => "mono"
      0x3 => "stereo"
      0x7 => "3.0"
      0x33 => "4.0"
      0x37 => "5.0"
      0x3F => "5.1"
      0x63F => "7.1"
      _ => "unknown"
    }
  } else if format_name is "wav" {
    "unknown"
  } else {
    match channels {
      1 => "mono"
      2 => "stereo"
      3 => "3.0"
      4 => "4.0"
      5 => "5.0"
      6 => "5.1"
      7 => "6.1"
      8 => "7.1"
      _ => "unknown"
    }
  }
  // the JSON and XML writers leave an unknown layout out
  if !((json || xml) && layout is "unknown") {
    n.str("channel_layout", layout)
  }
  n.int("bits_per_sample", bits.to_int64())
  n.int("initial_padding", 0L)
  n.na("id", "N/A")
  n.str("r_frame_rate", "0/0")
  n.str("avg_frame_rate", "0/0")
  if rate > 0 {
    n.str("time_base", "1/\{rate}")
  }
  // RIFF WAVE keeps no start time; the other audio containers start at 0
  if format_name is "wav" {
    n.na("start_pts", "N/A")
    n.na("start_time", "N/A")
  } else {
    n.int("start_pts", 0L)
    n.str("start_time", @ffprobe.probe_time(0.0))
  }
  if duration > 0.0 && rate > 0 {
    n.int("duration_ts", (duration * rate.to_double()).to_int64())
    n.str("duration", @ffprobe.probe_time(duration))
  }
  if codec.has_prefix("pcm_") && rate > 0 && bits > 0 {
    n.str("bit_rate", (rate * channels * bits).to_string())
  } else if index_bit_rate > 0L {
    n.str("bit_rate", index_bit_rate.to_string())
  } else {
    n.na("bit_rate", "N/A")
  }
  n.na("max_bit_rate", "N/A")
  if codec is "flac" {
    // a 16-bit STREAMINFO block unless the file says otherwise
    // quoted like upstream's JSON writer does
    n.str("bits_per_raw_sample", "16")
  } else if codec.has_prefix("pcm_") && bits > 16 {
    // a PCM width past 16 bits is also the decoder's raw sample size
    n.str("bits_per_raw_sample", bits.to_string())
  } else {
    n.na("bits_per_raw_sample", "N/A")
  }
  n.na("nb_frames", "N/A")
  n.na("nb_read_frames", "N/A")
  ffprobe_read_packets(n, counted)
  if codec is "flac" {
    // the STREAMINFO block
    n.int("extradata_size", 34L)
  } else if index_extradata > 0 {
    n.int("extradata_size", index_extradata.to_int64())
  }
}

///|
/// Two hex digits.
fn ffprobe_hex2(value : Int) -> String {
  let digits = value.to_string(radix=16)
  if digits.length() < 2 { "0\{digits}" } else { digits }
}

///|
/// The `wFormatTag` of the first `fmt ` chunk of a RIFF WAVE file.
fn ffprobe_wave_tag(bytes : Bytes) -> Int {
  let n = bytes.length()
  let fourcc = fn(at : Int, text : String) -> Bool {
    if at + 4 > n {
      return false
    }
    for i = 0; i < 4; i = i + 1 {
      if bytes[at + i].to_int() != text[i].to_int() {
        return false
      }
    }
    true
  }
  if !fourcc(0, "RIFF") || !fourcc(8, "WAVE") {
    return 0
  }
  let mut at = 12
  while at + 8 <= n {
    let size = bytes[at + 4].to_int() |
      (bytes[at + 5].to_int() << 8) |
      (bytes[at + 6].to_int() << 16) |
      (bytes[at + 7].to_int() << 24)
    if fourcc(at, "fmt ") && at + 10 <= n {
      return bytes[at + 8].to_int() | (bytes[at + 9].to_int() << 8)
    }
    at = at + 8 + size + (size & 1)
  }
  0
}

///|
/// The `dwChannelMask` of a WAVE_FORMAT_EXTENSIBLE `fmt ` chunk, -1 when the
/// file is not one.
fn ffprobe_wave_mask(bytes : Bytes) -> Int {
  let n = bytes.length()
  if n < 12 ||
    ffprobe_wave_tag(bytes) != 0xFFFE ||
    !(bytes[0].to_int() == 'R'.to_int() && bytes[8].to_int() == 'W'.to_int()) {
    return -1
  }
  let mut at = 12
  while at + 8 <= n {
    let size = bytes[at + 4].to_int() |
      (bytes[at + 5].to_int() << 8) |
      (bytes[at + 6].to_int() << 16) |
      (bytes[at + 7].to_int() << 24)
    if bytes[at].to_int() == 'f'.to_int() &&
      bytes[at + 1].to_int() == 'm'.to_int() &&
      bytes[at + 2].to_int() == 't'.to_int() &&
      bytes[at + 3].to_int() == ' '.to_int() &&
      at + 32 <= n {
      return bytes[at + 28].to_int() |
      (bytes[at + 29].to_int() << 8) |
      (bytes[at + 30].to_int() << 16) |
      (bytes[at + 31].to_int() << 24)
    }
    at = at + 8 + size + (size & 1)
  }
  -1
}

///|
/// Every disposition flag of a stream the envelope says nothing about.
fn ffprobe_disposition(n : @ffprobe.ProbeNode) -> Unit {
  let d = n.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamDisposition))
  for key in ffprobe_disposition_keys {
    d.int(key, 0L)
  }
}

///|
/// The disposition flags, in ffprobe's order.
let ffprobe_disposition_keys : Array[String] = [
  "default", "dub", "original", "comment", "lyrics", "karaoke", "forced",
  "hearing_impaired", "visual_impaired", "clean_effects", "attached_pic",
  "timed_thumbnails", "non_diegetic", "captions", "descriptions", "metadata",
  "dependent", "still_image", "multilayer",
]

///|
/// The format section: the envelope's format fields around the file name,
/// size and bit rate.
fn ffprobe_format_node(
  input : String,
  bytes : Bytes,
  info : Json,
  format_name : String,
  streams : Int,
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Format)
  n.str("filename", input)
  let object = match info {
    Object(object) => object
    _ => Map([])
  }
  match object.get("nb_streams") {
    Some(value) => ffprobe_add_value(n, "nb_streams", value)
    None => n.int("nb_streams", streams.to_int64())
  }
  n.int("nb_programs", 0L)
  n.int("nb_stream_groups", 0L)
  n.str("format_name", format_name)
  match ffprobe_format_long_name(format_name) {
    "" => ()
    long => n.str("format_long_name", long)
  }
  let duration = match object.get("duration") {
    Some(Number(seconds, ..)) => seconds
    _ => 0.0
  }
  // RIFF WAVE keeps no start time
  if duration > 0.0 && format_name is "wav" {
    n.na("start_time", "N/A")
    n.str("duration", @ffprobe.probe_time(duration))
  } else if duration > 0.0 {
    n.str("start_time", @ffprobe.probe_time(0.0))
    n.str("duration", @ffprobe.probe_time(duration))
  } else {
    n.na("start_time", "N/A")
    n.na("duration", "N/A")
  }
  n.str("size", bytes.length().to_string())
  if duration > 0.0 {
    n.str(
      "bit_rate",
      (bytes.length().to_double() * 8.0 / duration).to_int64().to_string(),
    )
  } else {
    n.na("bit_rate", "N/A")
  }
  // the probe score of the container: RIFF WAVE scores below the maximum
  n.int("probe_score", if format_name is "wav" { 99L } else { 100L })
  if !(format_name is "ogg") {
    for tag in ffprobe_format_tags(info) {
      let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.FormatTags))
      for key, value in tag {
        ffprobe_add_value(t, key, value)
      }
    }
  }
  n
}

///|
/// The format tags of the envelope as (key, value) pairs.
fn ffprobe_tag_pairs(info : Json) -> Array[(String, String)] {
  let pairs : Array[(String, String)] = []
  for tags in ffprobe_format_tags(info) {
    for key, value in tags {
      match value {
        String(text) => pairs.push((key, text))
        _ => ()
      }
    }
  }
  pairs
}

///|
/// The format tags of the envelope, as (key, value) objects.
fn ffprobe_format_tags(info : Json) -> Array[Map[String, Json]] {
  match info {
    Object(object) =>
      match object.get("tags") {
        Some(Object(tags)) => [tags]
        _ => []
      }
    _ => []
  }
}

///|
/// `AVInputFormat.long_name` of a container the probe names.
fn ffprobe_format_long_name(format_name : String) -> String {
  match format_name {
    "wav" => "WAV / WAVE (Waveform Audio)"
    "flac" => "raw FLAC"
    "ogg" => "Ogg"
    "aiff" => "Audio IFF"
    "au" => "Sun AU"
    "mp3" => "MP3 (MPEG audio layer 3)"
    "matroska,webm" => "Matroska / WebM"
    "image2" => "image2 sequence"
    "png_pipe" => "piped png sequence"
    _ => ""
  }
}

///|
/// One JSON value as a report field: text as it is, a number without a
/// fraction as an integer.
fn ffprobe_add_value(n : @ffprobe.ProbeNode, key : String, value : Json) -> Unit {
  match value {
    String(text) => n.str(key, text)
    Number(number, ..) =>
      if number == (number.to_int()).to_double() {
        n.int(key, number.to_int64())
      } else {
        n.str(key, number.to_string())
      }
    _ => ()
  }
}
