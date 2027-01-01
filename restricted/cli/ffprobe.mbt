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
  let mut show_frames = false
  let mut count_frames = false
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
    } else if a is "-show_frames" {
      show_frames = true
    } else if a is "-count_frames" {
      count_frames = true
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
  show_frames = show_frames || selector.check(@ffprobe.Frames)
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
    show_frames ||
    count_packets ||
    count_frames ||
    prune
  )
  let sections : Array[@ffprobe.ProbeNode] = []
  // The frames: PCM and the four 4-bit ADPCM codecs in RIFF WAVE, FLAC
  // (native, Ogg, Matroska and MP4/MOV), ALAC (Matroska, MP4 and MOV),
  // Vorbis and WMA. The decoders of the
  // other codecs release frames on boundaries this build does not reproduce,
  // so it reports the frames unsupported for them.
  let frames : Array[(@ffprobe.ProbeNode, Int)] = []
  if show_frames || count_frames {
    // the one stream is the envelope's audio stream
    let audio = match streams {
      [Object(object), ..] =>
        match object.get("codec_type") {
          Some(String("audio")) => true
          _ => false
        }
      _ => false
    }
    let codec_of = fn(i : Int) -> String {
      match streams[i] {
        Object(object) =>
          match object.get("codec_name") {
            Some(String(name)) => name
            _ => ""
          }
        _ => ""
      }
    }
    // the envelope's stream whose frames this build reports (the WMA one)
    // when it is not the first: the envelope shows a WMV as its audio alone
    // while the packet index keeps the video too, so the two number the
    // streams differently
    let mut wma_codec = -1
    for i, _ in streams {
      let name = codec_of(i)
      if wma_codec < 0 && (name is "wmav1" || name is "wmav2") {
        wma_codec = i
      }
    }
    let codec = if wma_codec >= 0 { codec_of(wma_codec) } else { codec_of(0) }
    // 4-bit WAVE ADPCM: the header facts and the decoder's frame layout
    let adpcm_wav = if format_name is "wav" &&
      (codec is "adpcm_ms" ||
      codec is "adpcm_ima_wav" ||
      codec is "adpcm_swf" ||
      codec is "adpcm_yamaha") {
      @media.probe_adpcm_wav_info(bytes)
    } else {
      None
    }
    // PCM in Matroska or MP4/MOV (block align, sample format, unknown layout)
    let (container_pcm_align, container_pcm_fmt, container_pcm_unknown) =
      if format_name is "wav" || !codec.has_prefix("pcm_") {
        (0, "", false)
      } else {
        @media.probe_pcm_container_format(bytes)
      }
    // (sample format, layout; the sample count comes per packet below)
    let (fmt, layout) = if adpcm_wav is Some(info) {
      (
        @media.probe_adpcm_wav_sample_fmt(info.codec),
        ffprobe_channel_layout(ffprobe_wave_mask(bytes), "wav", 0),
      )
    } else if format_name is "wav" {
      let (_, wav_fmt) = @media.probe_pcm_format(bytes)
      (
        wav_fmt,
        ffprobe_channel_layout(ffprobe_wave_mask(bytes), "wav", 0),
      )
    } else if container_pcm_align > 0 {
      let channels = match streams {
        [Object(object), ..] =>
          match object.get("channels") {
            Some(Number(value, ..)) => value.to_int()
            _ => 0
          }
        _ => 0
      }
      (
        container_pcm_fmt,
        if container_pcm_unknown {
          "unknown"
        } else {
          ffprobe_channel_layout(-1, "", channels)
        },
      )
    } else if codec is "flac" {
      let (_, flac_fmt) = @media.probe_flac_format(bytes)
      // the default layout of the channel count
      let channels = match streams {
        [Object(object), ..] =>
          match object.get("channels") {
            Some(Number(value, ..)) => value.to_int()
            _ => 0
          }
        _ => 0
      }
      (flac_fmt, ffprobe_channel_layout(-1, "", channels))
    } else if codec is "alac" {
      let (_, alac_fmt) = @media.probe_alac_format(bytes)
      let channels = match streams {
        [Object(object), ..] =>
          match object.get("channels") {
            Some(Number(value, ..)) => value.to_int()
            _ => 0
          }
        _ => 0
      }
      (alac_fmt, ffprobe_alac_channel_layout(channels))
    } else if codec is "vorbis" {
      let (channels, vorbis_fmt) = @media.probe_vorbis_format(bytes)
      (vorbis_fmt, ffprobe_channel_layout(-1, "", channels))
    } else if codec is "wmav1" || codec is "wmav2" {
      // the layout of the channel count, as the stream section prints it
      let channels = match streams[wma_codec] {
        Object(object) =>
          match object.get("channels") {
            Some(Number(value, ..)) => value.to_int()
            _ => 0
          }
        _ => 0
      }
      // the stream section prints no layout for an ASF stream
      ("fltp", ffprobe_channel_layout(-1, "asf", channels))
    } else {
      ("", "")
    }
    let (wma_frame_len, wma_stream) = if codec is "wmav1" || codec is "wmav2" {
      @media.probe_wma_format(bytes)
    } else {
      (0, -1)
    }
    if fmt == "" || (!audio && wma_codec < 0) {
      fail(
        "ffprobe: \{input}: -show_frames and -count_frames are not supported for this input by this build",
      )
    }
    let (wav_align, _) = @media.probe_pcm_format(bytes)
    let align = if container_pcm_align > 0 {
      container_pcm_align
    } else {
      wav_align
    }
    if codec is "wmav1" || codec is "wmav2" {
      // The decoder holds two packets before its first frame and gives one
      // back at the flush: packet i's frame comes out at packet i+2 with
      // packet i+2's facts, and the flush adds one frame without a pts
      // carrying the last packet's facts. So a stream of n packets has n-1
      // frames, the last of them the flush's.
      let wma_packets = [for p in index.packets if p.stream_index == wma_stream => p]
      let wma_count = wma_packets.length()
      // the frames of the file are the WMA ones only when the file has no
      // other stream: a WMV's video frames this build cannot report, and
      // leaving them out silently would misreport the file
      let has_video = index.codec_types.exists(kind => kind == "video")
      if wma_count == 0 || has_video {
        fail(
          "ffprobe: \{input}: -show_frames and -count_frames are not supported for this input by this build",
        )
      }
      let last = wma_packets[wma_count - 1]
      for k in 0..<(wma_count - 1) {
        let (frame_pts, frame_pos, frame_size, frame_duration) = if
          k + 2 < wma_count {
          let p = wma_packets[k + 2]
          (p.pts, p.pos, p.size, p.duration)
        } else {
          (@media.PROBE_NOPTS, last.pos, last.size, last.duration)
        }
        frames.push(
          (
            ffprobe_frame_node(
              { ..wma_packets[k], pos: frame_pos, size: frame_size, dts: frame_pts },
              [streams[wma_codec]],
              index.time_bases[wma_stream],
              samples=wma_frame_len,
              fmt~,
              layout~,
              json=output_format is "json",
              xml=output_format is "xml",
              pts=frame_pts,
              duration=frame_duration,
            ),
            // the frame comes out when packet k+2 arrives; the flush's
            // frame after the last packet
            if k + 2 < wma_count { k + 2 } else { wma_count - 1 },
          ),
        )
      }
    } else if adpcm_wav is Some(info) {
      // The ADPCM decoders: MS and IMA WAV consume one `block_align` block
      // per call (a packet can hold several, each a frame of its own; only
      // the first frame of a packet keeps its timestamps), Yamaha and SWF
      // consume the whole packet in one call.
      for i, packet in index.packets {
        let base = packet.pos.to_int()
        if info.codec is "adpcm_ms" || info.codec is "adpcm_ima_wav" {
          let mut remaining = packet.size
          let mut offset = 0
          let mut first = true
          while remaining > 0 {
            let (consumed, samples) = @media.probe_adpcm_wav_frame(
              info.codec,
              bytes,
              base + offset,
              remaining,
              info.block_align,
              info.channels,
              info.bits,
            )
            if consumed <= 0 || samples <= 0 {
              break
            }
            let frame_packet = if first {
              packet
            } else {
              { ..packet, dts: @media.PROBE_NOPTS }
            }
            frames.push(
              (
                ffprobe_frame_node(
                  frame_packet,
                  [streams[packet.stream_index]],
                  index.time_bases[packet.stream_index],
                  samples~,
                  fmt~,
                  layout~,
                  json=output_format is "json",
                  xml=output_format is "xml",
                  pts=if first { packet.pts } else { @media.PROBE_NOPTS },
                  duration=packet.duration,
                ),
                i,
              ),
            )
            offset = offset + consumed
            remaining = remaining - consumed
            first = false
          }
        } else {
          let (_, samples) = @media.probe_adpcm_wav_frame(
            info.codec,
            bytes,
            base,
            packet.size,
            info.block_align,
            info.channels,
            info.bits,
          )
          frames.push(
            (
              ffprobe_frame_node(
                packet,
                [streams[packet.stream_index]],
                index.time_bases[packet.stream_index],
                samples~,
                fmt~,
                layout~,
                json=output_format is "json",
                xml=output_format is "xml",
                duration=packet.duration,
              ),
              i,
            ),
          )
        }
      }
    } else if codec is "flac" {
      // FLAC: the decoder releases one frame per packet, of the block size
      // the frame header states; its duration is the packet's (in the
      // stream's time base, which Matroska FLAC counts in milliseconds)
      let counts = @media.probe_flac_frame_samples(bytes)
      for i, packet in index.packets {
        let samples = match counts {
          Some(list) =>
            if i < list.length() {
              list[i]
            } else {
              packet.duration.to_int()
            }
          None => packet.duration.to_int()
        }
        frames.push(
          (
            ffprobe_frame_node(
              packet,
              [streams[packet.stream_index]],
              index.time_bases[packet.stream_index],
              samples~,
              fmt~,
              layout~,
              json=output_format is "json",
              xml=output_format is "xml",
              duration=packet.duration,
            ),
            i,
          ),
        )
      }
    } else if codec is "alac" {
      // ALAC: one frame per packet; the frame element header states its
      // sample count, and its duration is the packet's (Matroska leaves it
      // unstated, which the writers print as N/A)
      let counts = @media.probe_alac_frame_samples(bytes)
      for i, packet in index.packets {
        let samples = match counts {
          Some(list) =>
            if i < list.length() {
              list[i]
            } else {
              packet.duration.to_int()
            }
          None => packet.duration.to_int()
        }
        frames.push(
          (
            ffprobe_frame_node(
              packet,
              [streams[packet.stream_index]],
              index.time_bases[packet.stream_index],
              samples~,
              fmt~,
              layout~,
              json=output_format is "json",
              xml=output_format is "xml",
              duration=packet.duration,
            ),
            i,
          ),
        )
      }
    } else if container_pcm_align > 0 {
      // PCM in Matroska or MP4/MOV: one frame per packet, whose size holds
      // the samples and whose duration the container's time base states
      for i, packet in index.packets {
        let samples = packet.size / align
        frames.push(
          (
            ffprobe_frame_node(
              packet,
              [streams[packet.stream_index]],
              index.time_bases[packet.stream_index],
              samples~,
              fmt~,
              layout~,
              json=output_format is "json",
              xml=output_format is "xml",
              duration=packet.duration,
            ),
            i,
          ),
        )
      }
    } else {
      for i, packet in index.packets {
      // PCM: the samples its bytes hold; Vorbis: the block the packet codes,
      // which the packet index already read (`duration`). Vorbis's first
      // packet carries the headers and decodes to no frame; a block the page
      // granule trims away entirely makes no frame either
      if codec is "vorbis" && (i == 0 || packet.duration <= 0L) {
        continue
      }
      let samples = if codec is "vorbis" {
        packet.duration.to_int()
      } else {
        packet.size / align
      }
      frames.push(
        (
          ffprobe_frame_node(
            packet,
            [streams[packet.stream_index]],
            index.time_bases[packet.stream_index],
            samples~,
            fmt~,
            layout~,
            json=output_format is "json",
            xml=output_format is "xml",
          ),
          i,
        ),
      )
      }
    }
  }
  // Shown together, packets and frames go into one `packets_and_frames`
  // array, each packet followed by the frames decoded from it (one here)
  if show_packets && show_frames {
    let list = @ffprobe.ProbeNode::new(@ffprobe.PacketsAndFrames)
    for i, packet in index.packets {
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
      // the frames this packet decodes to (one at most here)
      for frame in frames {
        let (node, from) = frame
        if from == i {
          ignore(list.sub(node))
        }
      }
    }
    sections.push(list)
  } else {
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
    if show_frames {
      let list = @ffprobe.ProbeNode::new(@ffprobe.Frames)
      for frame in frames {
        let (node, _) = frame
        ignore(list.sub(node))
      }
      sections.push(list)
    }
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
            read_frames=if count_frames {
              frames.length().to_int64()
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
  read_frames~ : Int64 = 0L,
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
    ffprobe_fourcc_string(tag),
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
      read_frames~,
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
    "adpcm_ima_wav" => ("ADPCM IMA WAV", "", "s16p", 4)
    "adpcm_swf" => ("ADPCM Shockwave Flash", "", "s16", 4)
    "adpcm_yamaha" => ("ADPCM Yamaha", "", "s16", 4)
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
/// `nb_read_frames`: the count, or N/A when none was read (`-count_frames`).
fn ffprobe_read_frames(n : @ffprobe.ProbeNode, counted : Int64) -> Unit {
  if counted > 0L {
    n.str("nb_read_frames", counted.to_string())
  } else {
    n.na("nb_read_frames", "N/A")
  }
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
/// A labelled argument left at its default (not the no-timestamp value).
const PROBE_UNSET : Int64 = -9223372036854775806L

///|
/// One audio frame of the frames section (`show_frame`), in ffprobe's field
/// order. A decoder that releases one frame per packet keeps the packet's
/// timestamps (`compute_pkt_fields`); the frame duration is its sample count.
fn ffprobe_frame_node(
  packet : @media.ProbePacket,
  streams : Array[Json],
  time_base : (Int64, Int64),
  samples~ : Int,
  fmt~ : String,
  layout~ : String,
  json~ : Bool,
  xml~ : Bool,
  pts~ : Int64 = PROBE_UNSET,
  duration~ : Int64 = PROBE_UNSET,
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Frame)
  n.str("media_type", "audio")
  n.int("stream_index", packet.stream_index.to_int64())
  // every PCM frame is a key frame
  n.int("key_frame", 1L)
  let (num, den) = time_base
  let stamp = fn(key : String, v : Int64) -> Unit {
    if v != @media.PROBE_NOPTS && den > 0L {
      n.int(key, v)
      n.str(
        "\{key}_time",
        @ffprobe.probe_time(v.to_double() * num.to_double() / den.to_double()),
      )
    } else {
      n.na(key, "N/A")
      n.na("\{key}_time", "N/A")
    }
  }
  // ffprobe names the three timestamps pts, pkt_dts and
  // best_effort_timestamp
  // a decoder that delays its frames states the frame's own pts; else the
  // frame keeps its packet's
  let samples = samples.to_int64()
  let frame_pts = if pts == PROBE_UNSET { packet.pts } else { pts }
  stamp("pts", frame_pts)
  stamp("pkt_dts", packet.dts)
  stamp("best_effort_timestamp", frame_pts)
  // a delayed frame keeps its packet's duration in the packet's time base;
  // the others state their sample count
  let frame_duration = if duration != PROBE_UNSET {
    duration
  } else {
    samples
  }
  if frame_duration > 0L {
    n.int("duration", frame_duration)
    n.str(
      "duration_time",
      @ffprobe.probe_time(
        frame_duration.to_double() * num.to_double() / den.to_double(),
      ),
    )
  } else {
    n.na("duration", "N/A")
    n.na("duration_time", "N/A")
  }
  if packet.pos >= 0L {
    n.str("pkt_pos", packet.pos.to_string())
  } else {
    n.na("pkt_pos", "N/A")
  }
  n.str("pkt_size", packet.size.to_string())
  n.str("sample_fmt", fmt)
  n.int("nb_samples", samples)
  let channels = match streams[0] {
    Object(object) =>
      match object.get("channels") {
        Some(Number(value, ..)) => value.to_int()
        Some(String(value)) => @string.parse_int(value) catch { _ => 0 }
        _ => 0
      }
    _ => 0
  }
  n.int("channels", channels.to_int64())
  // the JSON and XML writers leave an unknown layout out
  if !((json || xml) && layout is "unknown") {
    n.str("channel_layout", layout)
  }
  n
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
  if packet.duration > 0L && den > 0L {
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
    // an empty dictionary reaches the demuxer too: it is side data, but
    // prints no tags section
    if !tags.is_empty() {
      let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.PacketTags))
      for tag in tags {
        let (key, value) = tag
        t.str(key, value)
      }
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
/// The channel layout ffprobe prints for an audio stream: the one of a WAVE
/// extensible mask, else the default of the channel count (RIFF WAVE without
/// a mask states none).
fn ffprobe_channel_layout(
  extensible : Int,
  format_name : String,
  channels : Int,
) -> String {
  if extensible >= 0 {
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
  } else if format_name is "wav" || format_name is "asf" {
    // RIFF WAVE without a mask and ASF state no layout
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
}

///|
/// The layout the ALAC decoder assigns to its channel count
/// (`ff_alac_ch_layouts`).
fn ffprobe_alac_channel_layout(channels : Int) -> String {
  match channels {
    1 => "mono"
    2 => "stereo"
    3 => "3.0"
    4 => "4.0"
    5 => "5.0"
    6 => "5.1"
    7 => "6.1(back)"
    8 => "7.1(wide)"
    _ => "unknown"
  }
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
  read_frames~ : Int64 = 0L,
  index_bit_rate~ : Int64 = 0L,
  index_extradata~ : Int = 0,
  json~ : Bool,
  xml~ : Bool,
) -> Unit {
  let layout = ffprobe_channel_layout(
    extensible, format_name, channels,
  )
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
  ffprobe_read_frames(n, read_frames)
  ffprobe_read_packets(n, counted)
  if codec is "flac" {
    // the STREAMINFO block
    n.int("extradata_size", 34L)
  } else if index_extradata > 0 {
    n.int("extradata_size", index_extradata.to_int64())
  }
}

///|
/// `av_fourcc_make_string`: a fourcc's bytes, the printable ones (digits,
/// letters and the punctuation `. -_` including space) as characters and the
/// others as `[decimal]`.
fn ffprobe_fourcc_string(code : Int) -> String {
  let sb = StringBuilder()
  let mut fourcc = code
  for _ in 0..<4 {
    let c = fourcc & 0xFF
    let printable = (c >= '0'.to_int() && c <= '9'.to_int()) ||
      (c >= 'a'.to_int() && c <= 'z'.to_int()) ||
      (c >= 'A'.to_int() && c <= 'Z'.to_int()) ||
      (c != 0 &&
      (c == '.'.to_int() ||
      c == ' '.to_int() ||
      c == '-'.to_int() ||
      c == '_'.to_int()))
    if printable {
      sb.write_char(Char::from_int(c))
    } else {
      sb <+ "[\{c}]"
    }
    fourcc = fourcc >> 8
  }
  sb.to_string()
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
