// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): fftools/ffprobe.c
// (`probe_file`, `show_format`, `show_stream`, `show_chapters` and
// `show_packet` - the fields, their order and their defaults),
// libavutil/utils.c (`av_fourcc_make_string`), libavcodec/h264_parse.c
// (`ff_h264_get_profile`), libavcodec/profiles.c (the profile names) and
// libavformat/mov.c (the stream fields the MOV demuxer derives).
// Copyright (c) 2007-2010 Stefano Sabatini
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26: an ffprobe report
// of an opened `MediaFile`, as the section tree `restricted/ffprobe`
// renders. Fields the facade's demuxers do not carry are left out or
// printed as their ffprobe "unknown"/"N/A" value; MP4/MOV is the container
// with the fullest coverage.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// What to report about one file: which sections, and the two facts the
/// opened file cannot know (the byte size of the input, which `-show_format`
/// prints as `size`, and the probe score of `av_probe_input_format`).
pub(all) struct FfprobeRequest {
  /// The name to print as `format.filename`.
  filename : String
  /// Input size in bytes, -1 when unknown.
  size : Int64
  /// The demuxer's probe score.
  probe_score : Int32
  mut show_format : Bool
  mut show_streams : Bool
  mut show_chapters : Bool
  mut show_packets : Bool
  mut count_packets : Bool
  mut show_programs : Bool
  mut show_stream_groups : Bool
  mut show_frames : Bool
  mut count_frames : Bool
  /// `-select_streams`: "" for every stream, else a stream specifier
  /// (`v`, `a`, `s`, a stream number, or `v:N` / `a:N` for the Nth of a
  /// kind).
  mut select_streams : String
  /// `-show_data`: dump packet data and stream extradata.
  mut show_data : Bool
  /// `-data_dump_format`: "xxd" (the default) or "base64".
  mut data_dump_format : String
  /// `-show_data_hash`: the hash algorithm named with `data_hash`, "" for none.
  mut data_hash : String
  /// `-read_intervals`, resolved to absolute times.
  mut read_intervals : Array[FfprobeInterval]
  /// `-show_versions`: the program and library version sections.
  mut show_versions : Bool
}

///|
/// One `-read_intervals` entry: a start and an end in microseconds from the
/// start of the file; `frames` counts packets from the start instead of a
/// time when the end was given as `+#N`.
pub(all) struct FfprobeInterval {
  mut has_start : Bool
  mut start : Int64
  mut has_end : Bool
  mut end : Int64
  mut frames : Bool
}

///|
pub fn FfprobeInterval::new() -> FfprobeInterval {
  { has_start: false, start: 0L, has_end: false, end: 0L, frames: false }
}

///|
/// A request that shows nothing yet.
pub fn FfprobeRequest::new(
  filename~ : String,
  size~ : Int64 = -1L,
  probe_score~ : Int32 = 0,
) -> FfprobeRequest {
  {
    filename,
    size,
    probe_score,
    show_format: false,
    show_streams: false,
    show_chapters: false,
    show_packets: false,
    count_packets: false,
    show_programs: false,
    show_stream_groups: false,
    show_frames: false,
    count_frames: false,
    select_streams: "",
    show_data: false,
    data_dump_format: "xxd",
    data_hash: "",
    read_intervals: [],
    show_versions: false,
  }
}

///|
/// `AV_NOPTS_VALUE`.
const FFPROBE_NOPTS = -9223372036854775808L

///|
/// `AV_LEVEL_UNKNOWN`: `codecpar->level` when nothing set it.
const FFPROBE_LEVEL_UNKNOWN = -99

///|
/// The ffprobe report, as the top-level sections in print order: packets
/// (read once when `-show_packets` or `-count_packets` is on), streams,
/// chapters, format. A section that is off is left out. The tree is not yet
/// cut down to `-show_entries`; `@ffprobe.probe_render` does that.
pub fn MediaFile::ffprobe(
  self : MediaFile,
  request~ : FfprobeRequest,
) -> Array[@ffprobe.ProbeNode] raise MediaError {
  let streams = self.ffprobe_streams()
  let selected = Array::makei(streams.length(), fn(i) {
    ffprobe_stream_selected(streams, i, request.select_streams)
  })
  let out : Array[@ffprobe.ProbeNode] = []
  // the file is read once, however much of it is asked for: the packets
  // tell the stream timing and may carry the parameter sets
  let read = self.ffprobe_read(
    streams,
    selected,
    show_packets=request.show_packets,
    show_frames=request.show_frames || request.count_frames,
    list_frames=request.show_frames,
    show_data=request.show_data,
    data_dump_format=request.data_dump_format,
    data_hash=request.data_hash,
    intervals=request.read_intervals,
    out,
  )
  // `-show_versions`: the program and library version sections sit between
  // the packets and the streams of the report
  if request.show_versions {
    let versions = ffprobe_versions()
    let mut at = out.length()
    for i, node in out {
      if node.section is (@ffprobe.Streams | @ffprobe.Chapters | @ffprobe.Format) &&
        at == out.length() {
        at = i
      }
    }
    for i, node in versions {
      out.insert(at + i, node)
    }
  }
  let counts = read.packets
  let frame_counts = read.frames
  if request.show_programs {
    let section = self.ffprobe_programs(
      streams,
      selected,
      counts~,
      frame_counts~,
      request.count_packets || request.show_packets,
      read~,
      show_data=request.show_data,
      data_dump_format=request.data_dump_format,
    )
    // a file without programs shows the empty section
    out.push(section)
  }
  if request.show_stream_groups {
    // this port reports no stream groups; the section is still present
    out.push(@ffprobe.ProbeNode::new(@ffprobe.StreamGroups))
  }
  if request.show_streams {
    let section = @ffprobe.ProbeNode::new(@ffprobe.Streams)
    for i, info in streams {
      if selected[i] {
        ignore(
          section.sub(
            self.ffprobe_stream(
              i,
              info,
              // the packets count only when they were asked for
              if request.count_packets || request.show_packets { counts[i] } else { 0L },
              read_frames=frame_counts[i],
              probe=read.probes[i],
              samples=read.samples[i],
              timed=read.timed,
              show_data=request.show_data,
              data_dump_format=request.data_dump_format,
              start_from_packets=ffprobe_start_from_packets(self, streams[i]),
              duration_from_packets=read.duration_from_packets,
              audio_rate_from_packets=read.audio_rate_from_packets,
              avi_rate_from_index=self.source is Avi(_, _),
            ),
          ),
        )
      }
    }
    out.push(section)
  }
  if request.show_chapters {
    let section = @ffprobe.ProbeNode::new(@ffprobe.Chapters)
    self.ffprobe_chapters(section)
    out.push(section)
  }
  if request.show_format {
    out.push(self.ffprobe_format(request, read~))
  }
  out
}

///|
/// The stream table ffprobe reports: the facade's, plus the `covr` artwork
/// of an MP4 file as the attached-picture stream FFmpeg exposes last.
fn MediaFile::ffprobe_streams(self : MediaFile) -> Array[StreamInfo] {
  let streams = self.streams().copy()
  match self.source {
    Mov(movie, _) =>
      match movie.cover {
        Some((bytes, mime)) => {
          let codec = if mime is "image/png" { "png" } else { "mjpeg" }
          let (width, height) = ffprobe_image_size(codec, bytes)
          streams.push({
            index: streams.length(),
            media_type: MediaType::Video,
            codec_id: codec,
            sample_rate: 0,
            channels: 0,
            width,
            height,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          })
        }
        None => ()
      }
    _ => ()
  }
  streams
}

///|
/// `avformat_match_stream_specifier` for the forms ffprobe users write:
/// a stream number, a media-type letter, or a media-type letter with an
/// ordinal (`v:1` is the second video stream).
fn ffprobe_stream_selected(
  streams : Array[StreamInfo],
  index : Int,
  spec : String,
) -> Bool {
  if spec is "" {
    return true
  }
  let (kind, ordinal) = match spec.split_once(":") {
    Some((k, n)) => (k.to_owned(), n.to_owned())
    None => (spec, "")
  }
  let info = streams[index]
  let kind_ok = match kind {
    "v" => info.media_type is MediaType::Video
    "a" => info.media_type is MediaType::Audio
    "s" => info.media_type is MediaType::Subtitle
    _ => false
  }
  let by_number = (try @string.parse_int(kind) catch { _ => -1 }) == index
  if ordinal is "" {
    return kind_ok || by_number
  }
  if !kind_ok {
    return false
  }
  let mut nth = 0
  for i in 0..<index {
    if streams[i].media_type == info.media_type {
      nth = nth + 1
    }
  }
  (try @string.parse_int(ordinal) catch { _ => -1 }) == nth
}

///|
/// `av_get_media_type_string`.
fn ffprobe_media_type(kind : MediaType) -> String {
  match kind {
    MediaType::Audio => "audio"
    MediaType::Video => "video"
    MediaType::Subtitle => "subtitle"
  }
}

///|
/// `av_get_sample_fmt_name` for the formats the port's codecs use.
fn ffprobe_sample_fmt(codec : String) -> String {
  match codec {
    "pcm_u8" => "u8"
    "pcm_s8" => "s8"
    "pcm_s16le" | "pcm_s16be" => "s16"
    "pcm_s24le" | "pcm_s32le" | "pcm_s24be" | "pcm_s32be" => "s32"
    "pcm_f32le" | "pcm_f32be" => "flt"
    "pcm_f64le" | "pcm_f64be" => "dbl"
    "flac" | "alac" | "wavpack" | "ape" | "shorten" | "tta" | "tak" => "s16"
    "opus" => "flt"
    // every ADPCM decoder hands out signed 16-bit samples
    _ if codec.has_prefix("adpcm") => "s16"
    "aac" | "mp1" | "mp2" | "mp3" | "vorbis" | "ac3" | "eac3" | "dts" |
    "amrnb" | "amrwb" | "speex" => "fltp"
    _ => ""
  }
}

///|
/// `av_get_bits_per_sample`.
fn ffprobe_bits_per_sample(codec : String) -> Int32 {
  match codec {
    "pcm_u8" | "pcm_s8" => 8
    "pcm_s16le" | "pcm_s16be" => 16
    "pcm_s24le" | "pcm_s24be" => 24
    "pcm_s32le" | "pcm_s32be" | "pcm_f32le" | "pcm_f32be" => 32
    "pcm_f64le" | "pcm_f64be" => 64
    "adpcm_im_qt" | "adpcm_ms" | "adpcm_ima_wav" | "adpcm_yamaha" => 4
    _ => 0
  }
}

///|
/// `av_channel_layout_describe` of `av_channel_layout_default`: the native
/// layout ffprobe prints for a channel count.
fn ffprobe_channel_layout(channels : Int32) -> String {
  match channels {
    1 => "mono"
    2 => "stereo"
    3 => "3.0"
    4 => "4.0"
    5 => "5.0"
    6 => "5.1"
    7 => "6.1"
    8 => "7.1"
    _ => ""
  }
}

///|
/// One stream's `show_stream` fields, in ffprobe's order. The container
/// specifics come from `ffprobe_params`; everything else is the facade's
/// stream table.
fn MediaFile::ffprobe_stream(
  self : MediaFile,
  index : Int,
  info : StreamInfo,
  read_packets : Int64,
  read_frames~ : Int64 = 0L,
  probe~ : FfprobeProbe,
  samples~ : Array[Bytes],
  timed~ : Bool,
  start_from_packets~ : Bool = true,
  duration_from_packets~ : Bool = false,
  audio_rate_from_packets~ : Bool = false,
  avi_rate_from_index~ : Bool = false,
  show_data~ : Bool = false,
  data_dump_format~ : String = "xxd",
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Stream)
  let p = ffprobe_default_params()
  // the parameter sets found in the packets stand in for private data
  let info = ffprobe_probed_info(info, samples)
  if info.codec_id == "av1" && samples.length() > 0 {
    p.av1_obu = Some(samples[0])
  }
  self.ffprobe_params(index, info, p)
  if info.codec_id == "vp9" {
    ffprobe_params_vp9(info, p, samples)
  }
  if info.codec_id == "mpeg4" {
    ffprobe_params_mpeg4(info, p)
  }
  ffprobe_apply_probe(
    p,
    info,
    ffprobe_stream_ticks(self, index),
    probe,
    timed~,
    duration_from_packets~,
    start_from_packets~,
    audio_rate_from_packets~,
    avi_rate_from_index~,
  )
  n.int("index", index.to_int64())
  let long_name = ffprobe_codec_long_name(info.codec_id)
  n.str("codec_name", info.codec_id)
  if long_name is "unknown" {
    n.na("codec_long_name", "unknown")
  } else {
    n.str("codec_long_name", long_name)
  }
  match p.profile {
    Some(name) => n.str("profile", name)
    None => n.na("profile", "unknown")
  }
  n.str("codec_type", ffprobe_media_type(info.media_type))
  n.str("codec_tag_string", ffprobe_fourcc_string(p.codec_tag))
  n.str("codec_tag", ffprobe_hex_tag(p.codec_tag))
  if p.mime_codec != "" {
    n.str("mime_codec_string", p.mime_codec)
  }
  if info.media_type is MediaType::Video {
    n.int(
      "width",
      if p.width > 0 { p.width.to_int64() } else { info.width.to_int64() },
    )
    n.int(
      "height",
      if p.height > 0 { p.height.to_int64() } else { info.height.to_int64() },
    )
    // decoding the frames tells the coded size behind the cropping
    let analyzed = read_frames > 0L
    n.int(
      "coded_width",
      if analyzed && p.coded_width > 0 {
        p.coded_width.to_int64()
      } else if p.width > 0 {
        p.width.to_int64()
      } else {
        info.width.to_int64()
      },
    )
    n.int(
      "coded_height",
      if analyzed && p.coded_height > 0 {
        p.coded_height.to_int64()
      } else if p.height > 0 {
        p.height.to_int64()
      } else {
        info.height.to_int64()
      },
    )
    n.int("has_b_frames", p.has_b_frames.to_int64())
    let dar = ffprobe_display_aspect_ratio(info.width, info.height, p.sar)
    if p.sar.0 > 0L {
      n.str("sample_aspect_ratio", ffprobe_ratio(p.sar, sep=':'))
      n.str("display_aspect_ratio", ffprobe_ratio(dar, sep=':'))
    } else {
      n.na("sample_aspect_ratio", "N/A")
      n.na("display_aspect_ratio", "N/A")
    }
    if p.pix_fmt is "" {
      n.na("pix_fmt", "unknown")
    } else {
      n.str("pix_fmt", p.pix_fmt)
    }
    n.int("level", p.level.to_int64())
    n.na_or_str("color_range", p.color_range)
    n.na_or_str("color_space", p.color_space)
    n.na_or_str("color_transfer", p.color_trc)
    n.na_or_str("color_primaries", p.color_primaries)
    n.na_or_str("chroma_location", p.chroma_location)
    if analyzed {
      // a still-image decoder leaves the field order unset; `unknown` is
      // an optional value
      if p.progressive &&
        !(info.codec_id is ("mjpeg" | "png" | "webp" | "bmp" | "gif")) {
        n.str("field_order", "progressive")
      } else {
        n.na("field_order", "unknown")
      }
    } else {
      n.na_or_str("field_order", p.field_order)
    }
    if analyzed {
      // `avcodec_send_packet` opens the decoder: one reference for an
      // intra-only codec, else the sequence's count
      n.int(
        "refs",
        if p.refs > 0 { p.refs.to_int64() } else { 1L },
      )
    }
    if p.is_avc != "" {
      n.str("is_avc", p.is_avc)
      n.str("nal_length_size", p.nal_length_size.to_string())
    }
    for option in p.private_options {
      let (name, value) = option
      n.str(name, value)
    }
  } else if info.media_type is MediaType::Audio {
    if p.sample_fmt is "" {
      n.na("sample_fmt", "unknown")
    } else {
      n.str("sample_fmt", p.sample_fmt)
    }
    n.str("sample_rate", info.sample_rate.to_string())
    n.int("channels", info.channels.to_int64())
    if p.channel_layout is "" {
      n.na("channel_layout", "unknown")
    } else {
      n.str("channel_layout", p.channel_layout)
    }
    n.int("bits_per_sample", p.bits_per_sample.to_int64())
    n.int("initial_padding", p.initial_padding.to_int64())
  }
  // `print_private_data`: the MPEG-TS demuxer's exported options
  match self.source {
    Ts(demux, _) => {
      n.int("ts_id", demux.ts_id.to_int64())
      n.int("ts_packetsize", demux.packet_size.to_int64())
    }
    _ => ()
  }
  if p.id is "" {
    n.na("id", "N/A")
  } else {
    n.str("id", p.id)
  }
  n.str("r_frame_rate", ffprobe_ratio(p.r_frame_rate, sep='/'))
  n.str("avg_frame_rate", ffprobe_ratio(p.avg_frame_rate, sep='/'))
  n.str("time_base", ffprobe_ratio(p.time_base, sep='/'))
  if p.start_pts == FFPROBE_NOPTS {
    n.na("start_pts", "N/A")
    n.na("start_time", "N/A")
  } else {
    n.int("start_pts", p.start_pts)
    n.str("start_time", ffprobe_time_of(p.start_pts, p.time_base))
  }
  if p.duration_ts == 0L {
    n.na("duration_ts", "N/A")
    n.na("duration", "N/A")
  } else {
    n.int("duration_ts", p.duration_ts)
    n.str("duration", ffprobe_time_of(p.duration_ts, p.time_base))
  }
  if p.bit_rate > 0L {
    n.str("bit_rate", p.bit_rate.to_string())
  } else {
    n.na("bit_rate", "N/A")
  }
  n.na("max_bit_rate", "N/A")
  if p.bits_per_raw_sample > 0 {
    n.str("bits_per_raw_sample", p.bits_per_raw_sample.to_string())
  } else {
    n.na("bits_per_raw_sample", "N/A")
  }
  if p.nb_frames > 0L {
    n.str("nb_frames", p.nb_frames.to_string())
  } else {
    n.na("nb_frames", "N/A")
  }
  if read_frames > 0L {
    n.str("nb_read_frames", read_frames.to_string())
  } else {
    n.na("nb_read_frames", "N/A")
  }
  if read_packets > 0L {
    n.str("nb_read_packets", read_packets.to_string())
  } else {
    n.na("nb_read_packets", "N/A")
  }
  // ADTS headers are no codec private data
  let real_extradata = match info.extradata {
    Some(bytes) =>
      bytes.length() > 0 &&
      !(self.source is RawAdts(_, _, _)) &&
      !(info.codec_id == "aac" && bytes.length() <= 2)
    None => false
  }
  if real_extradata {
    let bytes = info.extradata.unwrap()
    if show_data {
      n.str("extradata", ffprobe_data_dump(bytes, format=data_dump_format))
    }
    n.int("extradata_size", bytes.length().to_int64())
  }
  let d = n.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamDisposition))
  ffprobe_disposition(d, default=p.default, attached_pic=p.attached_pic)
  if p.tags.length() > 0 {
    let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamTags))
    for tag in p.tags {
      t.str(tag.0, tag.1)
    }
  }
  n
}

///|
/// The container-derived part of a stream description, before any
/// container fills it in: ffprobe's defaults for a bare `AVStream`.
priv struct FfprobeParams {
  mut profile : String?
  mut codec_tag : UInt32
  mut has_b_frames : Int32
  mut sar : (Int64, Int64)
  mut pix_fmt : String
  mut level : Int32
  /// True when the picture is progressive (`frame_mbs_only_flag`).
  mut progressive : Bool
  /// The coded picture size in macroblocks (`AVCodecContext::coded_width`), 0 when unknown.
  mut coded_width : Int32
  mut coded_height : Int32
  /// The picture size the bitstream describes (`AVCodecContext::width`), 0 when unknown.
  mut width : Int32
  mut height : Int32
  /// The reference frame count of the sequence (`AVCodecContext::refs`), 0 when unknown.
  mut refs : Int32
  mut color_range : String
  mut color_space : String
  mut color_trc : String
  mut color_primaries : String
  mut chroma_location : String
  mut field_order : String
  mut is_avc : String
  mut private_options : Array[(String, String)]
  mut nal_length_size : Int32
  mut sample_fmt : String
  mut channel_layout : String
  mut bits_per_sample : Int32
  mut initial_padding : Int32
  mut id : String
  /// `mime_codec_string`, "" when the container or codec has none.
  mut mime_codec : String
  /// The first packet of an AV1 stream, where its sequence header may be.
  mut av1_obu : Bytes?
  mut r_frame_rate : (Int64, Int64)
  mut avg_frame_rate : (Int64, Int64)
  mut time_base : (Int64, Int64)
  mut start_pts : Int64
  mut duration_ts : Int64
  mut bit_rate : Int64
  mut bits_per_raw_sample : Int32
  mut nb_frames : Int64
  mut default : Bool
  mut attached_pic : Bool
  tags : Array[(String, String)]
}

///|
fn ffprobe_default_params() -> FfprobeParams {
  {
    profile: None,
    codec_tag: 0U,
    has_b_frames: 0,
    sar: (0L, 0L),
    pix_fmt: "",
    level: FFPROBE_LEVEL_UNKNOWN,
    progressive: false,
    coded_width: 0,
    coded_height: 0,
    width: 0,
    height: 0,
    refs: 0,
    color_range: "",
    color_space: "",
    color_trc: "",
    color_primaries: "",
    chroma_location: "",
    field_order: "",
    is_avc: "",
    private_options: [],
    nal_length_size: 0,
    sample_fmt: "",
    channel_layout: "",
    bits_per_sample: 0,
    initial_padding: 0,
    id: "",
    mime_codec: "",
    av1_obu: None,
    r_frame_rate: (0L, 0L),
    avg_frame_rate: (0L, 0L),
    time_base: (0L, 1L),
    start_pts: FFPROBE_NOPTS,
    duration_ts: 0L,
    bit_rate: 0L,
    bits_per_raw_sample: 0,
    nb_frames: 0L,
    default: false,
    attached_pic: false,
    tags: [],
  }
}

///|
/// `print_dispositions`, the subset the port tracks.
fn ffprobe_disposition(
  d : @ffprobe.ProbeNode,
  default~ : Bool,
  attached_pic~ : Bool,
) -> Unit {
  d.int("default", if default { 1L } else { 0L })
  for key in [
      "dub", "original", "comment", "lyrics", "karaoke", "forced", "hearing_impaired",
      "visual_impaired", "clean_effects",
    ] {
    d.int(key, 0L)
  }
  d.int("attached_pic", if attached_pic { 1L } else { 0L })
  for key in [
      "timed_thumbnails", "non_diegetic", "captions", "descriptions", "metadata",
      "dependent", "still_image", "multilayer",
    ] {
    d.int(key, 0L)
  }
}

///|
/// Fill the container-derived fields of stream `index`.
fn MediaFile::ffprobe_params(
  self : MediaFile,
  index : Int,
  info : StreamInfo,
  p : FfprobeParams,
) -> Unit {
  // the defaults every container shares; the facade has no tick rate for a
  // stream it does not own (the attached-picture stream of an MP4 file)
  if index < self.streams().length() {
    p.time_base = ffprobe_generic_time_base(self, index)
  }
  if info.media_type is MediaType::Audio {
    p.sample_fmt = ffprobe_sample_fmt(info.codec_id)
    p.channel_layout = ffprobe_channel_layout(info.channels)
    p.bits_per_sample = ffprobe_bits_per_sample(info.codec_id)
  }
  match self.source {
    Mov(movie, data) => ffprobe_params_mov(movie, data, index, info, p)
    Wav(demux, _) => ffprobe_params_wav(demux, p)
    NativeFlac(flac, _) => ffprobe_params_flac(flac, p)
    Avi(demux, _) => ffprobe_params_avi(demux, index, p)
    Ts(demux, _) => ffprobe_params_ts(demux, index, p)
    // `adts_read_header`: a fixed 1/28224000 tick
    RawAdts(_, _, _) => p.time_base = (1L, 28224000L)
    // `onMetaData`: the data rates, the first tag's time the stream's start
    Flv(file) =>
      if info.media_type is MediaType::Video {
        match file.video {
          Some(video) => p.bit_rate = video.bit_rate
          None => ()
        }
      } else if info.media_type is MediaType::Audio {
        p.bit_rate = file.audio_bit_rate
      }
    // the track's name and the tags aimed at it; the codec delay is the
    // audio's initial padding, the default flag its disposition
    Mkv(header) =>
      if index < header.tracks.length() {
        let track = header.tracks[index]
        if track.name is Some(name) {
          p.tags.push(("HANDLER_NAME", name))
        }
        for tag in header.track_tags {
          let (uid, key, value) = tag
          if uid == track.uid {
            p.tags.push((key, value))
          }
        }
        p.default = track.flag_default != 0UL
        // `FlagInterlaced`: 0 undetermined, 1 interlaced, 2 progressive
        if track.video.interlaced == 2UL {
          p.field_order = "progressive"
        }
        if track.video.color_range == 1UL {
          p.color_range = "tv"
        } else if track.video.color_range == 2UL {
          p.color_range = "pc"
        }
        // the delayed audio stream is reported from the presentation start
        if info.media_type is MediaType::Audio && track.codec_delay > 0UL {
          p.start_pts = 0L
        }
        if info.media_type is MediaType::Audio && info.sample_rate > 0 {
          p.initial_padding = mkv_audio_padding_samples(
            track.codec_delay.min(0x7fffffffffffffffUL).reinterpret_as_int64(),
            info.sample_rate,
          )
        }
      }
    // the Ogg Vorbis comment header is the stream's metadata
    // the STREAMINFO of the first Ogg packet, as in a native FLAC file
    OggFlac(demux) => {
      p.start_pts = 0L
      p.bits_per_raw_sample = demux.bits
      if demux.total_samples > 0L {
        p.duration_ts = demux.total_samples
      }
      ffprobe_add_tags(p, demux.tags)
    }
    OggVorbis(demux) => ffprobe_add_tags(p, demux.tags)
    OggOpus(demux) => ffprobe_add_tags(p, demux.tags)
    _ => ()
  }
  // the bitstream parameters of the codec's private data
  ffprobe_params_bitstream(info, p)
  // `av_guess_sample_aspect_ratio`: a video stream without a sample
  // aspect ratio is shown as square pixels
  if info.media_type is MediaType::Video && p.sar.0 <= 0L {
    p.sar = (1L, 1L)
  }
}

///|
/// `av_reduce(num, den, max)` as a reduced pair.
fn ffprobe_reduce(num : Int64, den : Int64) -> (Int64, Int64) {
  if den == 0L {
    return (num, 0L)
  }
  let (n, d, _) = @libavutil.av_reduce(num, den, 0x7FFFFFFFL)
  (n.to_int64(), d.to_int64())
}

///|
/// `av_guess_sample_aspect_ratio` reduced like `show_stream` does.
fn ffprobe_display_aspect_ratio(
  width : Int32,
  height : Int32,
  sar : (Int64, Int64),
) -> (Int64, Int64) {
  if height == 0 || sar.1 <= 0L {
    return (0L, 1L)
  }
  ffprobe_reduce(width.to_int64() * sar.0, height.to_int64() * sar.1)
}

///|
/// A reduced rational printed with ffprobe's separator.
fn ffprobe_ratio(r : (Int64, Int64), sep~ : Char) -> String {
  @ffprobe.probe_rational(r.0, r.1, sep~)
}

///|
/// `av_rescale_q(ts, tb, AV_TIME_BASE_Q)` as the seconds `print_time`
/// prints: `av_q2d(tb) * ts` through C `%f`.
fn ffprobe_time_of(ts : Int64, tb : (Int64, Int64)) -> String {
  @ffprobe.probe_time((1.0 / tb.1.to_double()) * ts.to_double())
}

///|
/// `print_fmt("codec_tag", "0x%04x", tag)`.
fn ffprobe_hex_tag(tag : UInt32) -> String {
  let digits = tag.to_string(radix=16)
  if digits.length() < 4 {
    "0x\{"0000"[digits.length():].to_owned()}\{digits}"
  } else {
    "0x\{digits}"
  }
}

///|
/// `av_fourcc_make_string`.
fn ffprobe_fourcc_string(tag : UInt32) -> String {
  let out = StringBuilder()
  let mut v = tag
  for _ in 0..<4 {
    let c = (v & 0xFFU).reinterpret_as_int()
    let printable = (c >= 48 && c <= 57) ||
      (c >= 97 && c <= 122) ||
      (c >= 65 && c <= 90) ||
      (c != 0 && (c == 46 || c == 32 || c == 45 || c == 95))
    if printable {
      out.write_char(c.to_char().unwrap())
    } else {
      out.write_string("[\{c}]")
    }
    v = v >> 8
  }
  out.to_string()
}

///|
/// Width and height of a JPEG or PNG picture, read from its header.
fn ffprobe_image_size(codec : String, bytes : Bytes) -> (Int32, Int32) {
  if codec is "png" && bytes.length() >= 24 {
    (
      (((bytes[16].to_int() << 24) | (bytes[17].to_int() << 16)) |
      (bytes[18].to_int() << 8) |
      bytes[19].to_int()),
      (((bytes[20].to_int() << 24) | (bytes[21].to_int() << 16)) |
      (bytes[22].to_int() << 8) |
      bytes[23].to_int()),
    )
  } else if codec is "mjpeg" {
    img2_jpeg_size(bytes)
  } else {
    (0, 0)
  }
}

///|
/// Two lower-case hex digits, `%02x`.
fn ffprobe_hex2(value : Int32) -> String {
  let digits = value.reinterpret_as_uint().to_string(radix=16)
  if digits.length() < 2 { "0\{digits}" } else { digits }
}

///|
/// `show_programs`: the programs of the file, each with its streams
/// (only the MPEG-TS demuxer builds programs).
fn MediaFile::ffprobe_programs(
  self : MediaFile,
  streams : Array[StreamInfo],
  selected : Array[Bool],
  counts~ : Array[Int64],
  frame_counts~ : Array[Int64],
  count_packets : Bool,
  read~ : FfprobeReadResult,
  show_data~ : Bool = false,
  data_dump_format~ : String = "xxd",
) -> @ffprobe.ProbeNode {
  let section = @ffprobe.ProbeNode::new(@ffprobe.Programs)
  match self.source {
    Ts(demux, _) =>
      for _, program in demux.programs {
        let n = section.sub(@ffprobe.ProbeNode::new(@ffprobe.Program))
        n.int("program_id", program.program_number.to_int64())
        n.int("program_num", program.program_number.to_int64())
        n.int("nb_streams", program.stream_indices.length().to_int64())
        n.int("pmt_pid", program.pmt_pid.to_int64())
        n.int("pcr_pid", program.pcr_pid.to_int64())
        if program.service_name != "" || program.service_provider != "" {
          let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.ProgramTags))
          if program.service_name != "" {
            t.str("service_name", program.service_name)
          }
          if program.service_provider != "" {
            t.str("service_provider", program.service_provider)
          }
        }
        let list = n.sub(@ffprobe.ProbeNode::new(@ffprobe.ProgramStreams))
        for index in program.stream_indices {
          let index = index.to_int()
          if index < streams.length() && selected[index] {
            ignore(
              list.sub(
                self.ffprobe_stream(
                  index,
                  streams[index],
                  if count_packets { counts[index] } else { 0L },
                  read_frames=frame_counts[index],
                  probe=read.probes[index],
                  samples=read.samples[index],
                  timed=read.timed,
                  show_data~,
                  data_dump_format~,
                  start_from_packets=ffprobe_start_from_packets(self, streams[index]),
                  duration_from_packets=read.duration_from_packets,
                  audio_rate_from_packets=read.audio_rate_from_packets,
                  avi_rate_from_index=self.source is Avi(_, _),
                ),
              ),
            )
          }
        }
      }
    _ => ()
  }
  section
}

///|
/// The stream description with the parameter sets extracted from its
/// packets as its codec private data, when the container gave none.
fn ffprobe_probed_info(info : StreamInfo, samples : Array[Bytes]) -> StreamInfo {
  if samples.length() == 0 || ffprobe_is_config(info.extradata) {
    return info
  }
  match ffprobe_extract_extradata(info.codec_id, samples) {
    Some(extradata) => { ..info, extradata: Some(extradata) }
    None => info
  }
}

///|
/// Whether an extradata blob is a parameter-set configuration record
/// (`avcC`/`hvcC`, or Annex B parameter sets), not data a demuxer kept
/// from its input.
fn ffprobe_is_config(extradata : Bytes?) -> Bool {
  guard extradata is Some(data) && data.length() >= 4 else { return false }
  data[0].to_int() == 1 ||
  (data[0].to_int() == 0 && data[1].to_int() == 0 && data[2].to_int() == 1)
}

///|
/// The facade's tick rate of a stream, ticks per second.
fn ffprobe_stream_ticks(self : MediaFile, index : Int) -> Double {
  // no tick rate for a stream the facade does not own (an attached picture)
  if index >= self.streams().length() {
    return 0.0
  }
  let tb = ffprobe_generic_time_base(self, index)
  if tb.0 > 0L {
    tb.1.to_double() / tb.0.to_double()
  } else {
    0.0
  }
}

///|
/// Container metadata as stream tags.
fn ffprobe_add_tags(p : FfprobeParams, tags : Array[(String, String)]) -> Unit {
  for tag in tags {
    p.tags.push(tag)
  }
}

///|
/// `-show_versions`: what this program is and which FFmpeg libraries it
/// ports (the versions are those of the FFmpeg n9.0.3 release).
pub fn ffprobe_versions() -> Array[@ffprobe.ProbeNode] {
  let program = @ffprobe.ProbeNode::new(@ffprobe.ProgramVersion)
  program.str("version", "9.0.3")
  program.str("copyright", "Copyright (c) 2007-2026 the FFmpeg developers")
  program.str("compiler_ident", "MoonBit")
  program.str("configuration", "MoonBit port of FFmpeg n9.0.3")
  let libraries = @ffprobe.ProbeNode::new(@ffprobe.LibraryVersions)
  for entry in [
    ("libavutil", 61, "Lavu"),
    ("libavcodec", 63, "Lavc"),
    ("libavformat", 63, "Lavf"),
    ("libavfilter", 12, "Lavfi"),
    ("libswscale", 10, "SwS"),
    ("libswresample", 7, "SwR"),
  ] {
    let (name, major, prefix) = entry
    let library = libraries.sub(@ffprobe.ProbeNode::new(@ffprobe.LibraryVersion))
    library.str("name", name)
    library.int("major", major.to_int64())
    library.int("minor", 1L)
    library.int("micro", 103L)
    library.int(
      "version",
      (major << 16 | 1 << 8 | 103).to_int64(),
    )
    library.str(
      "ident",
      "\{prefix}\{major}.1.103",
    )
  }
  [program, libraries]
}

///|
/// `-show_error`: why an input could not be opened, with FFmpeg's error
/// code (`AVERROR_EOF` for a missing file, `AVERROR_INVALIDDATA` for a file
/// the demuxers reject).
pub fn ffprobe_error(
  code : Int,
  message : String,
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Error)
  n.int("code", code.to_int64())
  n.str("string", message)
  n
}

///|
///|
/// A data dump for `-show_data`: the hex dump (`print_data_xxd`) or, for
/// `-data_dump_format base64`, the data as Base64 between newlines.
pub fn ffprobe_data_dump(
  data : Bytes,
  format~ : String = "xxd",
) -> String {
  if format is "base64" {
    // `ff_data_to_base64` breaks the text every 80 characters
    let text = @libavutil.av_base64_encode(data)
    let out = StringBuilder()
    out.write_char('\n')
    for i = 0; i < text.length(); i = i + 80 {
      out.write_string(text[i:i + 80].to_owned())
      out.write_char('\n')
    }
    out.to_string()
  } else {
    @ffprobe.probe_data_dump(data)
  }
}

///|
/// The hash algorithms `-show_data_hash` names.
pub fn ffprobe_hash_names() -> Array[String] {
  ["CRC32", "MD5", "SHA160", "SHA224", "SHA256"]
}

///|
/// `<ALGO>:<hex>` of a packet's data for `-show_data_hash`; an algorithm
/// this port does not have is an error.
pub fn ffprobe_data_hash(
  algo : String,
  data : Bytes,
) -> Result[String, String] {
  let hex = fn(digest : FixedArray[Byte]) -> String {
    let out = StringBuilder()
    for b in digest {
      let digits = b.to_int().to_string(radix=16)
      if digits.length() < 2 {
        out.write_char('0')
      }
      out.write_string(digits)
    }
    out.to_string()
  }
  if algo is "CRC32" {
    // the reflected CRC-32 of AV_CRC_32_IEEE
    let mut crc = 0xFFFFFFFFU
    for b in data {
      crc = crc ^ b.to_int().reinterpret_as_uint()
      for _ in 0..<8 {
        crc = if (crc & 1U) != 0U { (crc >> 1) ^ 0xEDB88320U } else { crc >> 1 }
      }
    }
    let value = (crc ^ 0xFFFFFFFFU).to_int64() & 0xFFFFFFFFL
    let digits = value.to_string(radix=16)
    Ok("CRC32:\{"00000000"[digits.length():].to_owned()}\{digits}")
  } else if algo is "MD5" {
    let digest = FixedArray::makei(16, fn(_) { b"\x00"[0] })
    @libavutil.av_md5_sum(digest, data, data.length())
    Ok("MD5:\{hex(digest)}")
  } else if algo is "SHA160" {
    ffprobe_sha_hex(hex, data, 160, "SHA160")
  } else if algo is "SHA224" {
    ffprobe_sha_hex(hex, data, 224, "SHA224")
  } else if algo is "SHA256" {
    ffprobe_sha_hex(hex, data, 256, "SHA256")
  } else {
    Err("Unknown hash algorithm '\{algo}'")
  }
}

///|
fn ffprobe_sha_hex(
  hex : (FixedArray[Byte]) -> String,
  data : Bytes,
  bits : Int,
  name : String,
) -> Result[String, String] {
  let digest = FixedArray::makei(32, fn(_) { b"\x00"[0] })
  match @libavutil.av_sha_sum(digest, data, data.length(), bits) {
    Ok(_) => Ok("\{name}:\{hex(digest)}")
    Err(e) => Err(e)
  }
}
