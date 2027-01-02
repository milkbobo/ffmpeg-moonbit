// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c (the
// `options` table and `main`): the ffprobe command line on top of the
// facade's `MediaFile::ffprobe` report and the `restricted/ffprobe`
// formatters.
// Copyright (c) 2007-2010 Stefano Sabatini
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The command line options this build of the ffprobe tool reads.
priv struct ProbeOptions {
  mut show_format : Bool
  mut show_streams : Bool
  mut show_chapters : Bool
  mut show_packets : Bool
  mut show_programs : Bool
  mut show_stream_groups : Bool
  mut count_packets : Bool
  mut show_frames : Bool
  mut count_frames : Bool
  mut output_format : String
  mut select_streams : String
  mut print_filename : String
  mut g726_bits : Int32
  mut output_file : String
  mut show_versions : Bool
  mut show_error : Bool
  mut show_data : Bool
  mut data_dump_format : String
  mut data_hash : String
  mut list_sections : Bool
  /// `-hwaccels`: accepted; this port has no hardware acceleration.
  mut hwaccels : Bool
  /// The name of a list option (`-formats`, `-pix_fmts`...): the list to
  /// print.
  mut format_list : String
  entries : Array[String]
  intervals : Array[String]
  inputs : Array[String]
}

///|
fn probe_new_options() -> ProbeOptions {
  {
    show_format: false,
    show_streams: false,
    show_chapters: false,
    show_packets: false,
    show_programs: false,
    show_stream_groups: false,
    count_packets: false,
    show_frames: false,
    count_frames: false,
    output_format: "",
    select_streams: "",
    print_filename: "",
    g726_bits: 4,
    output_file: "",
    show_versions: false,
    show_error: false,
    show_data: false,
    data_dump_format: "xxd",
    data_hash: "",
    list_sections: false,
    hwaccels: false,
    format_list: "",
    entries: [],
    intervals: [],
    inputs: [],
  }
}

///|
fn probe_usage() -> Unit {
  println("Simple multimedia streams analyzer")
  println("usage: probe [OPTIONS] INPUT_FILE [<INPUT_FILE>...]")
  println("")
  println("Main options:")
  println("  -show_format      show format/container info")
  println("  -show_streams     show streams info")
  println("  -show_programs    show programs info")
  println("  -show_stream_groups  show stream groups info")
  println("  -show_chapters    show chapters info")
  println("  -show_packets     show packets info")
  println("  -count_packets    count the number of packets per stream")
  println("  -show_frames      show frames info")
  println("  -count_frames     count the number of frames per stream")
  println("  -show_entries <entry_list>  show a set of specified entries")
  println("  -select_streams <stream_specifier>  select the specified streams")
  println("  -of / -print_format <format>  output format (default, compact, csv,")
  println("                                flat, ini, json, xml)")
  println("  -print_filename <name>  override the printed input filename")
  println("  -i <input_file>   read specified file")
  println("  -o <output_file>  write to output file instead of stdout")
  println("  -sections         print the sections structure and exit")
  println("  -show_log L       log level of the decoders (they keep no log here)")
  println("  -hwaccels         (no hardware acceleration in this build)")
  println("  -formats          list the formats this build handles (also -demuxers,")
  println("                    -muxers, -codecs, -decoders, -encoders, -filters, -bsfs,")
  println("                    -protocols, -devices; each lists only what this build")
  println("                    implements")
  println("                    -sample_fmts, -layouts)")
  println("  -show_versions    show program and library versions")
  println("  -show_error       show error info about an input file")
  println("  -show_data        show packets data")
  println("  -data_dump_format xxd (default) or base64")
  println("  -show_data_hash <algorithm>  show packets data hash")
  println("  -read_intervals <start%end,...>  read only the specified intervals")
  println("  -v / -loglevel <loglevel>  set logging level")
  println("  -g726-bits 2..5   codeword width of a raw G.726 input")
}

///|
/// The ffprobe command line:
///
///   moon run cmd/probe -- [options] <input> [<input>...]
///
/// With no `-show_*` option the report holds the format and the streams,
/// like ffprobe. Every input is reported in turn; a file that cannot be
/// opened is reported on stderr and makes the exit fail.
fn main raise {
  let args = @env.args()
  let opts = match probe_parse(args) {
    Ok(o) => o
    Err(e) => {
      eprintln("probe: \{e}")
      probe_usage()
      fail("probe: invalid argument")
    }
  }
  if opts.format_list != "" {
    let which = opts.format_list
    let list = if which is "formats" || which is "demuxers" || which is "muxers" {
      @avf.ffprobe_format_list(which)
    } else if which is "codecs" ||
      which is "decoders" ||
      which is "encoders" {
      @avf.ffprobe_codec_list(which)
    } else if which is "filters" {
      @avf.ffprobe_filter_list()
    } else if which is "protocols" || which is "devices" || which is "bsfs" {
      @avf.ffprobe_small_list(which)
    } else {
      @avf.ffprobe_table_list(opts.format_list)
    }
    println(list[:list.length() - 1].to_owned())
    return
  }
  if opts.list_sections {
    let list = @ffprobe.probe_sections_list()
    println(list[:list.length() - 1].to_owned())
  }
  if opts.hwaccels {
    return
  }
  if opts.inputs.length() == 0 {
    probe_usage()
    return
  }
  // the output file is opened before anything is read, like ffprobe
  if opts.output_file != "" &&
    !probe_output_writable(opts.output_file) {
    let reason = if @fs.path_exists(probe_dirname(opts.output_file)) {
      "Permission denied"
    } else {
      "No such file or directory"
    }
    fail(
      "Failed to open output '\{opts.output_file}' with error: \{reason}",
    )
  }
  if !probe_hash_known(opts.data_hash) {
    eprintln(
      "Unknown hash algorithm '\{opts.data_hash}'\nKnown algorithms: \{@avf.ffprobe_hash_names().join(" ")}",
    )
    fail("Unknown hash algorithm '\{opts.data_hash}'")
  }
  let intervals = match probe_parse_intervals(opts.intervals) {
    Ok(list) => list
    Err(msg) => {
      eprintln("probe: \{msg}")
      fail("\{msg}")
    }
  }
  let mut failed = 0
  let report = StringBuilder()
  for path in opts.inputs {
    match probe_one(path, opts, intervals) {
      Ok((text, show_error)) =>
        if show_error {
          println(text[:text.length() - 1].to_owned())
          failed = failed + 1
        } else {
          report.write_string(text)
        }
      Err(msg) => {
        eprintln("probe: \{path}: \{msg}")
        failed = failed + 1
      }
    }
  }
  if opts.output_file != "" {
    @fs.write_bytes_to_file(opts.output_file, probe_utf8(report.to_string()))
  } else {
    if report.to_string().length() > 0 {
      let text = report.to_string()
      println(text[:text.length() - 1].to_owned())
    }
  }
  if failed > 0 {
    fail("\{failed} file(s) failed to probe")
  }
}

///|
/// A file can be created or written at `path` (it is truncated, as the
/// redirect of ffprobe's output would).
fn probe_output_writable(path : String) -> Bool {
  try {
    @fs.write_bytes_to_file(path, b"")
    true
  } catch {
    _ => false
  }
}

///|
/// The directory part of a path, "" for a bare name.
fn probe_dirname(path : String) -> String {
  let mut cut = -1
  for i, c in path {
    if c == '/' || c == '\\' {
      cut = i
    }
  }
  if cut < 0 {
    ""
  } else {
    path[:cut].to_owned()
  }
}

///|
fn probe_hash_known(algo : String) -> Bool {
  algo == "" || @avf.ffprobe_hash_names().contains(algo)
}

///|
/// `parse_read_intervals`: each `START%END` (times in seconds or
/// `HH:MM:SS[.m...]`, a leading `+` relative to the previous interval's
/// end, `+#N` for N packets), resolved to absolute microseconds.
fn probe_parse_intervals(
  specs : Array[String],
) -> Result[Array[@avf.FfprobeInterval], String] {
  let out : Array[@avf.FfprobeInterval] = []
  let mut cur_ts = 0L
  for spec in specs {
    let parts = probe_split(spec, '%')
    if spec == "" {
      return Err("Invalid empty interval specification")
    }
    let interval = @avf.FfprobeInterval::new()
    let start = parts[0]
    if start != "" {
      interval.has_start = true
      let (text, offset) = if start[0] == '+' {
        (start[1:].to_owned(), true)
      } else {
        (start, false)
      }
      match probe_parse_time(text) {
        Ok(us) =>
          interval.start = if offset { cur_ts + us } else { us }
        Err(_) =>
          return Err("Invalid interval start specification '\{text}'")
      }
    }
    if parts.length() > 1 && parts[1] != "" {
      interval.has_end = true
      let (text, offset) = if parts[1][0] == '+' {
        (parts[1][1:].to_owned(), true)
      } else {
        (parts[1], false)
      }
      let base = if interval.has_start { interval.start } else { 0L }
      if offset && text.length() > 0 && text[0] == '#' {
        interval.frames = true
        match probe_digits(text[1:].to_owned()) {
          Ok(count) =>
            if count < 0L {
              return Err(
                "Invalid or negative value '\{text[1:].to_owned()}' for duration number of frames",
              )
            } else {
              interval.end = count
            }
          Err(_) =>
            return Err(
              "Invalid or negative value '\{text[1:].to_owned()}' for duration number of frames",
            )
        }
      } else {
        match probe_parse_time(text) {
          Ok(us) => interval.end = if offset { base + us } else { us }
          Err(_) =>
            return Err("Invalid interval end/duration specification '\{text}'")
        }
      }
    }
    if interval.has_end && !interval.frames {
      cur_ts = interval.end
    }
    out.push(interval)
  }
  Ok(out)
}

///|
/// A string cut at every `sep` character (the parts in order).
fn probe_split(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let mut current = StringBuilder()
  for c in s {
    if c == sep {
      out.push(current.to_string())
      current = StringBuilder()
    } else {
      current.write_char(c)
    }
  }
  out.push(current.to_string())
  out
}

///|
/// The value of a decimal digit string.
fn probe_digits(text : String) -> Result[Int64, Unit] {
  if text == "" {
    return Err(())
  }
  let mut value = 0L
  for c in text {
    if c < '0' || c > '9' {
      return Err(())
    }
    value = value * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  Ok(value)
}

///|
/// `av_parse_time` for a duration: `[-][HH:]MM:SS[.m...]` or `[-]S+[.m...]`
/// in microseconds.
fn probe_parse_time(text : String) -> Result[Int64, Unit] {
  let mut s = text
  let mut sign = 1L
  if s.length() > 0 && (s[0] == '-' || s[0] == '+') {
    if s[0] == '-' {
      sign = -1L
    }
    s = s[1:].to_owned()
  }
  if s == "" {
    return Err(())
  }
  let (whole, fraction) = match probe_split(s, '.') {
    [w] => (w, "")
    [w, f] => (w, f)
    _ => return Err(())
  }
  let fields = probe_split(whole, ':')
  if fields.length() > 3 || fields.length() == 0 {
    return Err(())
  }
  let mut seconds = 0L
  for field in fields {
    if field == "" {
      return Err(())
    }
    for c in field {
      if c < '0' || c > '9' {
        return Err(())
      }
    }
    match probe_digits(field) {
      Ok(v) => seconds = seconds * 60L + v
      Err(_) => return Err(())
    }
  }
  let mut micros = 0L
  if fraction != "" {
    let mut digits = fraction
    if digits.length() > 6 {
      digits = digits[:6].to_owned()
    }
    for c in digits {
      if c < '0' || c > '9' {
        return Err(())
      }
    }
    while digits.length() < 6 {
      digits = digits + "0"
    }
    match probe_digits(digits) {
      Ok(v) => micros = v
      Err(_) => return Err(())
    }
  }
  Ok(sign * (seconds * 1000000L + micros))
}

///|
/// The option table. A malformed option fails with ffprobe's wording.
fn probe_parse(args : Array[String]) -> Result[ProbeOptions, String] {
  let opts = probe_new_options()
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    i = i + 1
    let take = fn() -> Result[String, String] {
      if i >= args.length() {
        Err("Argument '\{a}' requires a parameter")
      } else {
        let v = args[i]
        i = i + 1
        Ok(v)
      }
    }
    if a is "-h" || a is "-help" || a is "--help" || a is "-?" {
      probe_usage()
      return Ok(opts)
    } else if a is "-show_format" {
      opts.show_format = true
    } else if a is "-show_streams" {
      opts.show_streams = true
    } else if a is "-show_chapters" {
      opts.show_chapters = true
    } else if a is "-show_packets" {
      opts.show_packets = true
    } else if a is "-show_programs" {
      opts.show_programs = true
    } else if a is "-show_stream_groups" {
      opts.show_stream_groups = true
    } else if a is "-count_packets" {
      opts.count_packets = true
    } else if a is "-count_frames" {
      opts.count_frames = true
    } else if a is "-show_frames" || (a.length() > 11 &&
      a[:11] == "-show_frames" &&
      a[11] == '=' &&
      a[12:] != "0") {
      opts.show_frames = true
    } else if a is "-show_versions" {
      opts.show_versions = true
    } else if a is "-show_error" {
      opts.show_error = true
    } else if a is "-codecs" ||
      a is "-decoders" ||
      a is "-encoders" ||
      a is "-filters" ||
      a is "-protocols" ||
      a is "-devices" ||
      a is "-bsfs" ||
      a is "-pix_fmts" ||
      a is "-sample_fmts" ||
      a is "-layouts" ||
      a is "-formats" ||
      a is "-demuxers" ||
      a is "-muxers" {
      opts.format_list = a[1:].to_owned()
    } else if a is "-show_log" {
      // the level must be a number; nothing is logged either way
      match take() {
        Ok(v) if probe_digits(v) is Ok(_) => ()
        Ok(v) => return Err("Expected number for show_log but found: \{v}")
        Err(e) => return Err(e)
      }
    } else if a is "-hwaccels" {
      opts.hwaccels = true
    } else if a is "-sections" {
      opts.list_sections = true
    } else if a is "-show_data" || a is "-show_data=1" {
      opts.show_data = true
    } else if a is "-show_data=0" {
      ()
    } else if a is "-data_dump_format" {
      match take() {
        Ok(v) =>
          if v is "xxd" || v is "base64" {
            opts.data_dump_format = v
          } else {
            return Err("Unknown data dump format with name '\{v}'")
          }
        Err(e) => return Err(e)
      }
    } else if a is "-show_data_hash" {
      match take() {
        Ok(v) => opts.data_hash = v
        Err(e) => return Err(e)
      }
    } else if a is "-read_intervals" {
      match take() {
        Ok(v) => opts.intervals.push(v)
        Err(e) => return Err(e)
      }
    } else if a is "-o" || a is "-output_file" {
      match take() {
        Ok(v) => opts.output_file = v
        Err(e) => return Err(e)
      }
    } else if a is "-show_entries" {
      match take() {
        Ok(v) => opts.entries.push(v)
        Err(e) => return Err(e)
      }
    } else if a is "-of" || a is "-print_format" || a is "-output_format" {
      match take() {
        Ok(v) => opts.output_format = v
        Err(e) => return Err(e)
      }
    } else if a is "-select_streams" {
      match take() {
        Ok(v) => opts.select_streams = v
        Err(e) => return Err(e)
      }
    } else if a is "-print_filename" {
      match take() {
        Ok(v) => opts.print_filename = v
        Err(e) => return Err(e)
      }
    } else if a is "-g726-bits" || a is "--g726-bits" {
      match take() {
        Ok(v) =>
          opts.g726_bits = try @string.parse_int(v) catch {
            _ => return Err("probe: --g726-bits expects a number")
          }
        Err(e) => return Err(e)
      }
    } else if a is "-v" || a is "-loglevel" {
      match take() {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if a is "-i" {
      match take() {
        Ok(v) => opts.inputs.push(v)
        Err(e) => return Err(e)
      }
    } else if a is "-pretty" || a is "-unit" || a is "-prefix" ||
      a is "-byte_binary_prefix" || a is "-sexagesimal" {
      ()
    } else if a.length() > 1 && a[0] == '-' {
      return Err("Unrecognized option '\{a}'")
    } else {
      opts.inputs.push(a)
    }
  }
  Ok(opts)
}

///|
/// Report one file: open it, build the requested sections and render them.
fn probe_one(
  path : String,
  opts : ProbeOptions,
  intervals : Array[@avf.FfprobeInterval],
) -> Result[(String, Bool), String] raise {
  // without -show_entries every section the report holds is shown in full
  let selector = @ffprobe.ProbeSelector::new()
  let prune = opts.entries.length() > 0
  for spec in opts.entries {
    match selector.show_entries(spec) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let (format, format_args) = match
    @ffprobe.probe_parse_output_format(
      if opts.output_format is "" { "default" } else { opts.output_format },
    ) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let data = try @fs.read_file_to_bytes(path) catch {
    _ => return probe_open_error(path, opts, -2, "No such file or directory")
  }
  let fetch = @avf.media_fetch_local(path, full => {
    try @fs.read_file_to_bytes(full) |> Ok catch {
      _ => Err("cannot read \{full}")
    }
  })
  let mf = @avf.MediaFile::open(data, filename=path, g726_bits=opts.g726_bits, fetch=Some(fetch)) catch {
    e =>
      return probe_open_error(
        path,
        opts,
        -1094995529,
        e.message(),
      )
  }
  let pd = @avf.ProbeData::new(data, filename=path)
  let (_, score) = @avf.av_probe_input_format(pd)
  let request = @avf.FfprobeRequest::new(
    filename=if opts.print_filename is "" { path } else { opts.print_filename },
    size=data.length().to_int64(),
    probe_score=score,
  )
  request.select_streams = opts.select_streams
  request.count_packets = opts.count_packets
  request.show_format = opts.show_format || selector.check(@ffprobe.Format)
  request.show_streams = opts.show_streams || selector.check(@ffprobe.Streams)
  request.show_programs = opts.show_programs || selector.check(@ffprobe.Programs)
  request.show_stream_groups = opts.show_stream_groups ||
    selector.check(@ffprobe.StreamGroups)
  request.show_chapters = opts.show_chapters || selector.check(@ffprobe.Chapters)
  request.show_packets = opts.show_packets || selector.check(@ffprobe.Packets)
  request.show_frames = opts.show_frames || selector.check(@ffprobe.Frames)
  request.count_frames = opts.count_frames
  request.show_versions = opts.show_versions ||
    selector.check(@ffprobe.ProgramVersion) ||
    selector.check(@ffprobe.LibraryVersions)
  request.show_data = opts.show_data
  request.data_dump_format = opts.data_dump_format
  request.data_hash = opts.data_hash
  request.read_intervals = intervals
  let items = mf.ffprobe(request~) catch { e => return Err(e.message()) }
  let sections : Array[@ffprobe.ProbeNode] = []
  for item in items {
    sections.push(item)
  }
  match @ffprobe.probe_render(sections, format~, args=format_args, selector~, prune~) {
    Ok(text) => Ok((text, false))
    Err(e) => Err(e)
  }
}

///|
/// An input that cannot be opened: with `-show_error` its `[ERROR]` section
/// is the report instead of a message.
fn probe_open_error(
  path : String,
  opts : ProbeOptions,
  code : Int,
  message : String,
) -> Result[(String, Bool), String] raise {
  if !opts.show_error {
    return Err(message)
  }
  let sections = [@avf.ffprobe_error(code, message)]
  let (format, format_args) = match
    @ffprobe.probe_parse_output_format(
      if opts.output_format is "" { "default" } else { opts.output_format },
    ) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  match @ffprobe.probe_render(sections, format~, args=format_args, prune=false) {
    Ok(text) => Ok((text, true))
    Err(e) => Err(e)
  }
}

///|
/// A string's UTF-8 bytes (`to_bytes` gives UTF-16 on the wasm target).
fn probe_utf8(text : String) -> Bytes {
  let out : Array[Byte] = []
  for c in text {
    let v = c.to_int()
    if v < 0x80 {
      out.push(v.to_byte())
    } else if v < 0x800 {
      out.push((0xC0 | (v >> 6)).to_byte())
      out.push((0x80 | (v & 0x3F)).to_byte())
    } else if v < 0x10000 {
      out.push((0xE0 | (v >> 12)).to_byte())
      out.push((0x80 | ((v >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (v & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (v >> 18)).to_byte())
      out.push((0x80 | ((v >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((v >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (v & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}
