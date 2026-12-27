// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): fftools/ffprobe.c
// (`show_packet`, `show_format`, `show_chapters`), libavformat/mov.c (the
// stream fields `mov_read_stts` and `mov_build_index` derive: frame rates,
// frame count, bit rate, start time), libavformat/demux.c
// (`fill_information`, the format bit rate) and libavcodec/h264_slice.c
// and hevc_ps.c (the stream parameters exported from an SPS).
// Copyright (c) 2007-2010 Stefano Sabatini
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `show_packet`. `MediaPacket` carries the presentation timestamp and the
/// keyframe flag; the decode timestamp, duration and file position are
/// known to the MP4/MOV demuxer and left out for the other containers.
fn MediaFile::ffprobe_packet(
  self : MediaFile,
  pkt : MediaPacket,
  show_data~ : Bool = false,
  data_dump_format~ : String = "xxd",
  data_hash~ : String = "",
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Packet)
  let index = pkt.stream_index.to_int()
  let streams = self.ffprobe_streams()
  if index < streams.length() {
    n.str("codec_type", ffprobe_media_type(streams[index].media_type))
  }
  n.int("stream_index", pkt.stream_index.to_int64())
  let (tb, dts, duration, pos) = match self.source {
    Mov(movie, _) if index < movie.tracks.length() =>
      ffprobe_mov_packet_timing(movie.tracks[index], self.cursor[index])
    Mov(movie, _) =>
      ((1L, 90000L), FFPROBE_NOPTS, FFPROBE_NOPTS, movie.cover_offset)
    Ts(demux, _) =>
      {
      // the PES the facade last handed out: its first packet's offset, the
      // time to the next PES of the stream (the parsers' frame duration)
      // and its stream id
      let pes = self.ts_last_packet(demux)
      let duration = if pes < 0 {
        0L
      } else {
        ffprobe_ts_packet_duration(
          demux,
          pes,
          index,
          self.streams[index].codec_id,
          self.streams[index].sample_rate.to_int(),
        )
      }
      (ffprobe_generic_time_base(self, index), pkt.pts, duration, if pes < 0 ||
        // only the first audio frame a PES is cut into has a position
        (self.cursor.length() > 1 &&
          self.cursor[1] > 1 &&
          pkt.data.length() != demux.packets[pes].payload.length()) {
        -1L
      } else {
        demux.packets[pes].pos
      })
      }
    _ => (ffprobe_generic_time_base(self, index), pkt.pts, FFPROBE_NOPTS, -1L)
  }
  ffprobe_packet_time(n, "pts", pkt.pts, tb)
  ffprobe_packet_time(n, "dts", dts, tb)
  ffprobe_packet_duration(n, duration, tb)
  n.str("size", pkt.data.length().to_string())
  if pos >= 0L {
    n.str("pos", pos.to_string())
  } else {
    n.na("pos", "N/A")
  }
  let key = if pkt.keyframe { 'K' } else { '_' }
  let discard = match self.source {
    Mov(movie, _) if index < movie.tracks.length() =>
      pkt.pts != FFPROBE_NOPTS &&
      movie.tracks[index].start_time > FFPROBE_NOPTS / 2 &&
      pkt.pts < movie.tracks[index].start_time
    _ => false
  }
  n.str("flags", "\{key}\{if discard { 'D' } else { '_' }}_")
  if show_data {
    n.str("data", ffprobe_data_dump(pkt.data, format=data_dump_format))
  }
  if data_hash != "" {
    n.str("data_hash", data_hash)
  }
  match self.source {
    Mov(movie, _) if index < movie.tracks.length() =>
      ffprobe_packet_side_data(n, movie.tracks[index], self.cursor[index], pkt)
    Ts(demux, _) => {
      let pes = self.ts_last_packet(demux)
      if pes >= 0 {
        let list = @ffprobe.ProbeNode::new(@ffprobe.PacketSideDataList)
        let side = @ffprobe.ProbeNode::new(@ffprobe.PacketSideData)
        side.type_name = "MPEGTS Stream ID"
        side.str("side_data_type", "MPEGTS Stream ID")
        side.int("id", demux.packets[pes].stream_id.to_int64())
        list.items.push(side)
        n.items.push(list)
      }
    }
    _ => ()
  }
  n
}

///|
/// The index in a TS demuxer's PES table of the packet last returned
/// (`playback_ts_next` leaves it in `cursor[3]`), -1 when there is none.
fn MediaFile::ts_last_packet(self : MediaFile, demux : TsDemux) -> Int {
  if self.cursor.length() < 4 {
    return -1
  }
  let index = self.cursor[3]
  if index >= 0 && index < demux.packets.length() {
    index
  } else {
    -1
  }
}

///|
/// `compute_frame_duration` for a TS stream: an audio frame lasts its
/// codec's samples (1024 for AAC, 1152 for MPEG audio, 1536 for AC-3); a
/// video packet lasts until the stream's next packet with a timestamp.
fn ffprobe_ts_packet_duration(
  demux : TsDemux,
  pes : Int,
  index : Int,
  codec : String,
  sample_rate : Int,
) -> Int64 {
  let samples = match codec {
    "aac" => 1024L
    "mp3" => 1152L
    "mp2" => 1152L
    "ac3" => 1536L
    _ => 0L
  }
  if samples > 0L && sample_rate > 0 {
    return 90000L * samples / sample_rate.to_int64()
  }
  let p = demux.packets[pes]
  if p.pts == FFPROBE_NOPTS {
    return 0L
  }
  let mut previous = FFPROBE_NOPTS
  for i = pes + 1; i < demux.packets.length(); i = i + 1 {
    let next = demux.packets[i]
    if next.stream_index == p.stream_index && next.pts != FFPROBE_NOPTS {
      previous = next.pts - p.pts
      break
    }
  }
  // the last packet of a stream lasts as long as the one before it
  if previous == FFPROBE_NOPTS {
    for i = pes - 1; i >= 0; i = i - 1 {
      let before = demux.packets[i]
      if before.stream_index == p.stream_index &&
        before.pts != FFPROBE_NOPTS &&
        p.pts - before.pts > 0L {
        previous = p.pts - before.pts
        break
      }
    }
  }
  if previous > 0L {
    previous
  } else {
    0L
  }
}

///|
/// `mov_read_packet` and `ff_read_packet`: the first audio packet of a
/// MOV track carries the leading samples the edit list cuts, and the last
/// one the trailing samples, as `AV_PKT_DATA_SKIP_SAMPLES` side data.
fn ffprobe_packet_side_data(
  n : @ffprobe.ProbeNode,
  track : Mp4Track,
  cursor : Int32,
  pkt : MediaPacket,
) -> Unit {
  let i = cursor - 1
  if i < 0 ||
    i >= track.samples.length() ||
    !(track.media_type is Mp4MediaType::Audio) ||
    track.timescale == 0U ||
    track.sample_rate == 0U {
    return
  }
  let rate = track.sample_rate.to_int64()
  let timescale = track.timescale.to_int64()
  let samples = fn(ts : Int64) -> Int64 { (ts * rate + timescale / 2) / timescale }
  let skip = if i == 0 { track.skip_samples.to_int64() } else { 0L }
  let mut discard_padding = 0L
  if i == track.samples.length() - 1 {
    // the presentation ends where the edit list stops: past it the decoder
    // drops what the last frame still holds
    let sample_duration = track.samples[i].duration.to_int64()
    let pts = samples(pkt.pts)
    let duration = samples(
      if track.duration.reinterpret_as_int64() < pkt.pts {
        0L
      } else {
        let left = track.duration.reinterpret_as_int64() - pkt.pts
        if sample_duration < left {
          sample_duration
        } else {
          left
        }
      },
    )
    let first_discard_sample = pts + duration
    let last_discard_sample = samples(track.duration.reinterpret_as_int64())
    let frame = if track.frame_length.to_int64() > samples(sample_duration) {
      track.frame_length.to_int64()
    } else {
      samples(sample_duration)
    }
    if frame > 0L &&
      pts + frame >= first_discard_sample &&
      pts < last_discard_sample {
      discard_padding = pts + frame - first_discard_sample
      if discard_padding > frame {
        discard_padding = frame
      }
    }
  }
  if skip <= 0L && discard_padding <= 0L {
    return
  }
  let list = @ffprobe.ProbeNode::new(@ffprobe.PacketSideDataList)
  let side = @ffprobe.ProbeNode::new(@ffprobe.PacketSideData)
  side.type_name = "Skip Samples"
  side.str("side_data_type", "Skip Samples")
  side.int("skip_samples", skip)
  side.int("discard_padding", discard_padding)
  side.int("skip_reason", 0L)
  side.int("discard_reason", 0L)
  list.items.push(side)
  n.items.push(list)
}

///|
/// The decode timestamp, duration and position of the packet just
/// delivered for a MOV track, with its time base.
fn ffprobe_mov_packet_timing(
  track : Mp4Track,
  cursor : Int32,
) -> ((Int64, Int64), Int64, Int64, Int64) {
  let i = cursor - 1
  if i < 0 || i >= track.samples.length() {
    return (ffprobe_reduce(1L, track.timescale.to_int64()), FFPROBE_NOPTS, FFPROBE_NOPTS, -1L)
  }
  let sample = track.samples[i]
  let dts = sample.dts
  // the duration is the gap to the next sample in decode order
  let duration = if i + 1 < track.samples.length() {
    track.samples[i + 1].dts - dts
  } else {
    sample.dts + sample.duration.to_int64() - dts
  }
  (ffprobe_reduce(1L, track.timescale.to_int64()), dts, duration, sample.offset)
}

///|
/// `print_ts` and `print_time` of one timestamp.
fn ffprobe_packet_time(
  n : @ffprobe.ProbeNode,
  key : String,
  ts : Int64,
  tb : (Int64, Int64),
) -> Unit {
  if ts == FFPROBE_NOPTS {
    n.na(key, "N/A")
    n.na("\{key}_time", "N/A")
  } else {
    n.int(key, ts)
    n.str("\{key}_time", ffprobe_time_of(ts, tb))
  }
}

///|
/// `print_duration_ts` and `print_duration_time`: a zero duration is "N/A".
fn ffprobe_packet_duration(
  n : @ffprobe.ProbeNode,
  duration : Int64,
  tb : (Int64, Int64),
) -> Unit {
  if duration == FFPROBE_NOPTS || duration == 0L {
    n.na("duration", "N/A")
    n.na("duration_time", "N/A")
  } else {
    n.int("duration", duration)
    n.str("duration_time", ffprobe_time_of(duration, tb))
  }
}

///|
/// A stream's time base as a reduced fraction, from the tick rate
/// `MediaFile::stream_time_base` reports.
fn ffprobe_generic_time_base(self : MediaFile, index : Int) -> (Int64, Int64) {
  match self.stream_timebase(index) {
    Some((ticks, _)) if ticks >= 1.0 && ticks == (ticks.to_int()).to_double() =>
      ffprobe_reduce(1L, ticks.to_int64())
    Some((ticks, _)) =>
      ffprobe_reduce(1000000L, (ticks * 1000000.0).to_int64())
    None => (0L, 1L)
  }
}

///|
/// The MOV demuxer's part of a stream description.
fn ffprobe_params_mov(
  movie : Mp4Movie,
  _data : Bytes,
  index : Int,
  info : StreamInfo,
  p : FfprobeParams,
) -> Unit {
  if index >= movie.tracks.length() {
    // the attached-picture stream made from `covr`: a single frame on the
    // 1/90000 time base, lasting the whole presentation
    ffprobe_params_mjpeg(p)
    p.default = false
    p.attached_pic = true
    p.sar = (1L, 1L)
    p.id = "0x0"
    p.bits_per_raw_sample = 8
    p.time_base = (1L, 90000L)
    p.r_frame_rate = (90000L, 1L)
    p.start_pts = 0L
    if movie.timescale > 0U && movie.duration > 0UL {
      p.duration_ts = movie.duration.reinterpret_as_int64() * 90000L / movie.timescale.to_int64()
    }
    return
  }
  let track = movie.tracks[index]
  // QuickTime marks every enabled track default
  p.default = true
  if track.codec.length() == 4 {
    p.codec_tag = ffprobe_mktag(track.codec)
  }
  p.sar = (1L, 1L)
  p.has_b_frames = track.video_delay
  if track.timescale > 0U {
    p.time_base = ffprobe_reduce(1L, track.timescale.to_int64())
  }
  p.id = "0x\{track.track_id.to_string(radix=16)}"
  p.start_pts = if track.start_time > FFPROBE_NOPTS / 2 {
    track.start_time
  } else {
    0L
  }
  p.duration_ts = track.duration.reinterpret_as_int64()
  // `mov_read_stts`: the entry counts give the frame number of every
  // stream; a constant first duration sets a video stream's base frame
  // rate, and every entry together its average (`mov_build_index`).
  let stts = track.stts
  let mut frames = 0L
  let mut duration = 0L
  for entry in stts {
    frames = frames + entry.count.to_int64()
    duration = duration + entry.count.to_int64() * entry.duration.to_int64()
  }
  if frames > 0L {
    p.nb_frames = frames
  } else if track.sample_count > 0 {
    p.nb_frames = track.sample_count.to_int64()
  }
  if stts.length() > 0 && info.media_type is MediaType::Video {
    let mut constant = true
    for entry in stts[1:] {
      if entry.duration != stts[0].duration {
        constant = false
      }
    }
    if constant && stts[0].duration > 0U {
      p.r_frame_rate = ffprobe_reduce(
        track.timescale.to_int64(),
        stts[0].duration.to_int64(),
      )
    }
    if duration > 0L && frames > 0L {
      p.avg_frame_rate = ffprobe_reduce(track.timescale.to_int64() * frames, duration)
    }
  }
  // `mov_build_index`: the bit rate is the sample bytes over the media
  // duration, before any edit list shortens the stream
  if track.stream_bit_rate > 0U {
    p.bit_rate = track.stream_bit_rate.to_int64()
  }
  // a PCM track indexed by the old chunk path has no sample table: its
  // rate is the sample rate times the sample size
  if p.bit_rate == 0L &&
    track.bit_rate == 0U &&
    info.codec_id.has_prefix("pcm") &&
    track.sample_rate > 0U {
    p.bit_rate = track.sample_rate.to_int64() *
      track.bits_per_sample.to_int64() *
      track.channels.to_int64()
  }
  if info.media_type is MediaType::Audio {
    p.initial_padding = track.skip_samples
  }
  // `mov_read_mdhd` sets the language tag only for a code that names one
  let language = mov_language_iso639(track.language_code)
  if language != "" {
    p.tags.push(("language", language))
  }
  if track.handler_name != "" {
    p.tags.push(("handler_name", track.handler_name))
  }
  // a QuickTime file's sample entry names its vendor
  if !movie.isom {
    p.tags.push(("vendor_id", ffprobe_fourcc_string(track.vendor)))
  }
  // the video sample entry's compressor name
  if track.encoder != "" {
    p.tags.push(("encoder", track.encoder))
  }
}

///|
/// `MKTAG`: the four bytes of a sample-entry fourcc, first byte lowest.
fn ffprobe_mktag(fourcc : String) -> UInt32 {
  let mut tag = 0U
  for i in 0..<4 {
    let byte = fourcc.get_char(i).unwrap().to_int().reinterpret_as_uint() & 0xFFU
    tag = tag | (byte << (8 * i))
  }
  tag
}

///|
/// `wav_read_header`: the `wFormatTag` is the codec tag, the channel layout
/// comes from the file's channel mask alone, and the stream lasts the
/// data size's worth of PCM samples.
fn ffprobe_params_wav(demux : WavDemux, p : FfprobeParams) -> Unit {
  p.codec_tag = demux.format.format_tag.reinterpret_as_uint()
  let mask = demux.format.channel_mask
  let mut channels = 0
  let mut bits = mask
  while bits != 0U {
    if (bits & 1U) != 0U {
      channels = channels + 1
    }
    bits = bits >> 1
  }
  p.channel_layout = if mask != 0U {
    ffprobe_channel_layout(channels)
  } else {
    ""
  }
  // `nAvgBytesPerSec`
  if demux.format.byte_rate > 0 {
    p.bit_rate = demux.format.byte_rate.to_int64() * 8L
  }
  if demux.sample_count > 0L {
    p.duration_ts = demux.sample_count
  }
}

///|
/// `flac_read_header`: the STREAMINFO `total_samples` is the stream
/// duration, in samples, and the stream starts at zero.
fn ffprobe_params_flac(flac : FlacDemux, p : FfprobeParams) -> Unit {
  p.start_pts = 0L
  p.bits_per_raw_sample = flac.bits
  if flac.total_samples > 0L {
    p.duration_ts = flac.total_samples
  }
}

///|
/// `avi_read_header`: the stream handler fourcc is the codec tag; a video
/// stream's `rate`/`scale` is its frame rate and `dwLength` its frame count
/// and duration. Audio streams keep the facade's defaults, the channel
/// layout comes from the format's mask alone.
fn ffprobe_params_avi(demux : AviDemux, index : Int, p : FfprobeParams) -> Unit {
  if index >= demux.tracks.length() {
    return
  }
  let track = demux.tracks[index]
  p.codec_tag = track.codec_tag
  if track.stream_type is AviStreamType::Video {
    if track.rate > 0U && track.scale > 0U {
      p.r_frame_rate = ffprobe_reduce(track.rate.to_int64(), track.scale.to_int64())
      p.avg_frame_rate = p.r_frame_rate
    }
    p.start_pts = 0L
    if track.nb_frames > 0U {
      p.duration_ts = track.nb_frames.to_int64()
      p.nb_frames = track.nb_frames.to_int64()
    }
  } else if track.stream_type is AviStreamType::Audio {
    p.channel_layout = ""
    p.start_pts = 0L
    if track.nb_frames > 0U {
      p.nb_frames = track.nb_frames.to_int64()
    }
    match track.audio {
      Some(format) => {
        if format.byte_rate > 0 {
          p.bit_rate = format.byte_rate.to_int64() * 8L
        }
        if format.channel_mask != 0U {
          p.channel_layout = ffprobe_channel_layout(format.channels)
        }
      }
      _ => ()
    }
  }
  for tag in track.tags {
    p.tags.push(tag)
  }
}

///|
/// `mpegts_set_stream_info`: the PMT stream type is the codec tag and the
/// elementary PID the stream id.
fn ffprobe_params_ts(demux : TsDemux, index : Int, p : FfprobeParams) -> Unit {
  if index >= demux.streams.length() {
    return
  }
  let stream = demux.streams[index]
  p.codec_tag = stream.stream_type.reinterpret_as_uint()
  p.id = "0x\{stream.pid.to_string(radix=16)}"
  // an ISO 639 language descriptor
  if stream.language != "" {
    p.tags.push(("language", stream.language))
  }
}

///|
/// `ff_mpeg4_video_profiles` (`avcodec_profile_name`).
let ffprobe_mpeg4_profiles : Array[(Int, String)] = [
  (0, "Simple Profile"),
  (1, "Simple Scalable Profile"),
  (2, "Core Profile"),
  (3, "Main Profile"),
  (4, "N-bit Profile"),
  (5, "Scalable Texture Profile"),
  (6, "Simple Face Animation Profile"),
  (7, "Basic Animated Texture Profile"),
  (8, "Hybrid Profile"),
  (9, "Advanced Real Time Simple Profile"),
  (10, "Advanced Coding Efficiency Profile"),
  (11, "Advanced Core Profile"),
  (12, "Advanced Scalable Texture Profile"),
  (14, "Simple Studio Profile"),
]

///|
/// The MPEG-4 decoder's export of its headers (`export_stream_params`):
/// the VOS profile and level, the VOL picture size, aspect ratio and the
/// codec's private options.
fn ffprobe_params_mpeg4(info : StreamInfo, p : FfprobeParams) -> Unit {
  let decoder = @mpeg4.Mpeg4Decoder::new()
  match info.extradata {
    Some(bytes) => decoder.parse_extradata(bytes)
    None => ()
  }
  let vol = decoder.vol_info()
  for entry in ffprobe_mpeg4_profiles {
    let (code, name) = entry
    if code == vol.profile {
      p.profile = Some(name)
    }
  }
  if vol.profile != -99 && p.profile is None {
    p.profile = Some(vol.profile.to_string())
  }
  p.level = vol.level
  if vol.width > 0 {
    p.pix_fmt = "yuv420p"
    p.width = vol.width
    p.height = vol.height
    p.coded_width = vol.mb_width * 16
    p.coded_height = vol.mb_height * 16
    p.chroma_location = "left"
    if vol.sar_num > 0 {
      p.sar = (vol.sar_num.to_int64(), vol.sar_den.to_int64())
    }
  }
  p.private_options = [
    ("quarter_sample", vol.quarter_sample.to_string()),
    ("divx_packed", vol.divx_packed.to_string()),
  ]
}

///|
/// What an MJPEG stream reports without looking at the picture: the
/// decoder's full-range 4:2:0 defaults and the Huffman baseline profile.
fn ffprobe_params_mjpeg(p : FfprobeParams) -> Unit {
  p.progressive = true
  p.pix_fmt = "yuvj420p"
  p.color_range = "pc"
  p.color_space = "bt470bg"
  p.chroma_location = "center"
  if p.profile is None {
    p.profile = Some("Baseline")
  }
}

///|
/// The stream parameters the codec's private data carries.
fn ffprobe_params_bitstream(
  info : StreamInfo,
  p : FfprobeParams,
  samples~ : Array[Bytes] = [],
) -> Unit {
  match info.codec_id {
    "h264" =>
      match info.extradata {
        Some(extradata) => {
          let sets = @libavcodec.new_h264_param_sets()
          match @libavcodec.ff_h264_decode_extradata(extradata, sets) {
            Ok(parsed) => ffprobe_params_h264(parsed, sets, p)
            Err(_) => ()
          }
        }
        None => ()
      }
    "hevc" =>
      match info.extradata {
        Some(extradata) => {
          let sets = @libavcodec.new_hevc_param_sets()
          match @libavcodec.ff_hevc_decode_extradata(extradata, sets, false) {
            Ok(_) => ffprobe_params_hevc(sets, p)
            Err(_) => ()
          }
        }
        None => ()
      }
    "mjpeg" => ffprobe_params_mjpeg(p)
    "aac" => ffprobe_params_aac(info, p)
    _ => ()
  }
  p.mime_codec = ffprobe_mime_codec(info, p)
}

///|
/// What the first VP9 key frame's header tells: the profile, the pixel
/// format and the colour description, then the codec string again.
fn ffprobe_params_vp9(info : StreamInfo, p : FfprobeParams, samples : Array[Bytes]) -> Unit {
  for data in samples {
    match ffprobe_vp9_header(data) {
      None => ()
      Some((profile, bit_depth, sub_x, sub_y, rgb, full_range, color_space)) =>
        // `vp9_decode_frame`: the frame's profile, pixel format and colour
        // description
        {
          p.profile = Some("Profile \{profile}")
          p.pix_fmt = if rgb {
            "gbrp"
          } else if profile >= 2 {
            let chroma = if sub_x == 1 && sub_y == 1 {
              "420"
            } else if sub_x == 1 {
              "422"
            } else {
              "444"
            }
            "yuv\{chroma}p\{bit_depth}le"
          } else {
            "yuv420p"
          }
          p.color_range = if full_range || rgb { "pc" } else { "tv" }
          p.color_space = match color_space {
            0 | 7 => "rgb"
            1 => "bt709"
            2 => "unknown"
            _ => p.color_space
          }
          break
        }
    }
  }
  p.mime_codec = ffprobe_mime_codec(info, p)
}
///|
/// The profile, bit depth, chroma subsampling, RGB flag, full-range flag and
/// colour space of a VP9 key frame's uncompressed header; `None` for any
/// other frame.
fn ffprobe_vp9_header(data : Bytes) -> Option[(Int, Int, Int, Int, Bool, Bool, Int)] {
  let bits : Array[Int] = []
  for i = 0; i < 16 && i < data.length(); i = i + 1 {
    let byte = data[i].to_int()
    for b = 7; b >= 0; b = b - 1 {
      bits.push((byte >> b) & 1)
    }
  }
  let mut at = 0
  let take = fn(n : Int) -> Int {
    let mut value = 0
    for _ in 0..<n {
      if at < bits.length() {
        value = value * 2 + bits[at]
      }
      at = at + 1
    }
    value
  }
  // frame_marker, profile_low_bit, profile_high_bit, reserved bit of profile 3
  if take(2) != 2 {
    return None
  }
  let mut profile = take(1) | (take(1) << 1)
  if profile == 3 {
    profile = profile + take(1)
  }
  // show_existing_frame
  if take(1) != 0 {
    return None
  }
  // frame_type: a key frame only
  if take(1) != 0 {
    return None
  }
  // show_frame, error_resilient_mode
  ignore(take(1))
  ignore(take(1))
  if take(24) != 0x498342 {
    return None
  }
  let mut bit_depth = 8
  if profile >= 2 {
    bit_depth = 10 + take(1) * 2
  }
  let color_space = take(3)
  if color_space == 7 {
    return Some((profile, bit_depth, 0, 0, true, false, color_space))
  }
  let full_range = take(1) != 0
  let mut sub_x = 1
  let mut sub_y = 1
  if profile == 1 || profile == 3 {
    sub_x = take(1)
    sub_y = take(1)
  }
  Some((profile, bit_depth, sub_x, sub_y, false, full_range, color_space))
}

///|
/// `ff_make_codec_str` (libavformat/codecstring.c): the RFC 6381 codec
/// string of a stream, "" when the codec has none.  VP9, AV1 and HEVC need
/// configuration-record parsers this port leaves out, so they print none.
fn ffprobe_mime_codec(info : StreamInfo, p : FfprobeParams) -> String {
  let extradata = info.extradata
  match info.codec_id {
    "vp8" => "vp8"
    "vorbis" => "vorbis"
    "opus" => "opus"
    "flac" => "flac"
    "mp2" => "mp4a.40.33"
    "mp3" => "mp4a.40.34"
    "ac3" => "ac-3"
    "eac3" => "ec-3"
    "mpeg4" => "mp4v.20"
    "aac" =>
      // the AudioSpecificConfig object type; 2 (AAC-LC) when there is none
      match extradata {
        Some(data) if data.length() >= 2 => {
          let aot = data[0].to_int() >> 3
          if aot == 31 {
            "mp4a.40.\{((((data[0].to_int() << 8) | data[1].to_int()) >> 5) & 0x3F) + 32}"
          } else {
            "mp4a.40.\{aot}"
          }
        }
        _ =>
          match p.profile {
            Some("Main") => "mp4a.40.3"
            Some("SSR") => "mp4a.40.4"
            Some("LTP") => "mp4a.40.5"
            _ => "mp4a.40.2"
          }
      }
    "h264" =>
      // profile, constraint flags and level follow the SPS NAL header in
      // Annex B data, or the version byte of an `avcC` record
      match extradata {
        Some(data) if data.length() >= 4 => {
          let at = if data.length() >= 5 &&
            data[0].to_int() == 0 &&
            data[1].to_int() == 0 &&
            data[2].to_int() == 0 &&
            data[3].to_int() == 1 &&
            (data[4].to_int() & 0x1F) == 7 {
            5
          } else if data[0].to_int() == 0 &&
            data[1].to_int() == 0 &&
            data[2].to_int() == 1 &&
            (data[3].to_int() & 0x1F) == 7 {
            4
          } else if data[0].to_int() == 1 {
            1
          } else {
            0
          }
          if at > 0 && at + 3 <= data.length() {
            "avc1.\{ffprobe_hex2(data[at].to_int())}\{ffprobe_hex2(data[at + 1].to_int())}\{ffprobe_hex2(data[at + 2].to_int())}"
          } else {
            ""
          }
        }
        _ => ""
      }
    "vp9" => ffprobe_vp9_codec(p)
    "hevc" => ffprobe_hevc_codec(info, p)
    "av1" =>
      match ffprobe_av1_seq_params(info, p.av1_obu) {
        None => ""
        Some(s) =>
          "av01.\{s.profile}.\{ffprobe_pad2(s.level)}.\{if s.tier != 0 { "H" } else { "M" }}.\{ffprobe_pad2(s.bit_depth)}" +
          (if s.color_description_present {
            ".\{s.monochrome}.\{s.sub_x}\{s.sub_y}\{s.sample_position}.\{ffprobe_pad2(s.color_primaries)}.\{ffprobe_pad2(s.transfer)}.\{ffprobe_pad2(s.matrix)}.\{s.range}"
          } else {
            ""
          })
      }
    _ => ""
  }
}

///|
/// `AV1SequenceParameters` of the sequence header.
priv struct FfprobeAv1Seq {
  profile : Int
  mut level : Int
  mut tier : Int
  mut bit_depth : Int
  mut monochrome : Int
  mut color_description_present : Bool
  mut color_primaries : Int
  mut transfer : Int
  mut matrix : Int
  mut range : Int
  mut sub_x : Int
  mut sub_y : Int
  mut sample_position : Int
}

///|
/// A MSB-first bit reader over a byte span.
priv struct FfprobeAv1Bits {
  data : Bytes
  mut at : Int
}

///|
fn FfprobeAv1Bits::take(self : FfprobeAv1Bits, n : Int) -> Int {
  let mut value = 0
  for _ in 0..<n {
    let bit = if self.at < self.data.length() * 8 &&
      self.at >= 0 {
      (self.data[self.at / 8].to_int() >> (7 - self.at % 8)) & 1
    } else {
      0
    }
    value = value * 2 + bit
    self.at = self.at + 1
  }
  value
}

///|
/// `ff_av1_parse_seq_header`: the sequence parameters of an `av1C` record
/// (`extradata[0] & 0x80`) or of the first sequence header OBU of the
/// stream's private data or first packets.
fn ffprobe_av1_seq_params(info : StreamInfo, obu : Bytes?) -> FfprobeAv1Seq? {
  let mut seq : FfprobeAv1Seq? = None
  let from_av1c = info.extradata is Some(data) &&
    data.length() >= 4 &&
    (data[0].to_int() & 0x80) != 0
  if from_av1c {
    let data = info.extradata.unwrap()
    if (data[0].to_int() & 0x7F) != 1 {
      return None
    }
    let bits : FfprobeAv1Bits = { data: data[:4].to_owned(), at: 8 }
    let s : FfprobeAv1Seq = {
      profile: bits.take(3),
      level: bits.take(5),
      tier: bits.take(1),
      bit_depth: 8 + bits.take(1) * 2 + bits.take(1) * 2,
      monochrome: bits.take(1),
      color_description_present: false,
      color_primaries: 2,
      transfer: 2,
      matrix: 2,
      range: 0,
      sub_x: bits.take(1),
      sub_y: bits.take(1),
      sample_position: bits.take(2),
    }
    // the record's OBUs refine the four-byte summary
    match ffprobe_av1_obus(data[4:].to_owned()) {
      Some(parsed) => seq = Some(parsed)
      None => seq = Some(s)
    }
  }
  if seq is None {
    match obu {
      Some(bytes) => seq = ffprobe_av1_obus(bytes)
      None => ()
    }
  }
  seq
}

///|
/// The sequence header of an OBU stream (`ff_av1_packet_split` looking for
/// `AV1_OBU_SEQUENCE_HEADER`).
fn ffprobe_av1_obus(data : Bytes) -> FfprobeAv1Seq? {
  let mut at = 0
  let n = data.length()
  while at < n {
    let head = data[at].to_int()
    let kind = (head >> 3) & 0xF
    if (head & 0x80) != 0 || (head & 0x01) != 0 {
      return None
    }
    let mut pos = at + 1
    if (head & 0x04) != 0 {
      pos = pos + 1
    }
    let mut size = 0
    if (head & 0x02) != 0 {
      // leb128
      let mut shift = 0
      let mut done = false
      while pos < n && !done {
        let b = data[pos].to_int()
        pos = pos + 1
        size = size | ((b & 0x7F) << shift)
        if (b & 0x80) == 0 {
          done = true
        }
        shift = shift + 7
        if shift > 56 {
          return None
        }
      }
      if !done {
        return None
      }
    } else {
      size = n - pos
    }
    if kind == 1 {
      // a sequence header has trailing bits
      return ffprobe_av1_seq_header(data[pos:pos + size].to_owned())
    }
    at = pos + size
  }
  None
}

///|
/// `parse_sequence_header` over an OBU payload with trailing bits.
fn ffprobe_av1_seq_header(payload : Bytes) -> FfprobeAv1Seq? {
  let n = payload.length()
  if n == 0 {
    return None
  }
  // `get_obu_bit_length`: up to the trailing one bit
  let last = payload[n - 1].to_int()
  let mut marker = -1
  for b = 7; b >= 0; b = b - 1 {
    if ((last >> b) & 1) == 1 {
      marker = b
      break
    }
  }
  if marker < 0 {
    return None
  }
  let total = (n - 1) * 8 + marker
  let bits : FfprobeAv1Bits = { data: payload, at: 0 }
  let profile = bits.take(3)
  ignore(bits.take(1))
  let reduced = bits.take(1)
  let seq : FfprobeAv1Seq = {
    profile,
    level: 0,
    tier: 0,
    bit_depth: 8,
    monochrome: 0,
    color_description_present: false,
    color_primaries: 2,
    transfer: 2,
    matrix: 2,
    range: 0,
    sub_x: 0,
    sub_y: 0,
    sample_position: 0,
  }
  if reduced != 0 {
    seq.level = bits.take(5)
  } else {
    let mut decoder_model_bits = 0
    let mut decoder_model = false
    if bits.take(1) != 0 {
      ignore(bits.take(32))
      ignore(bits.take(32))
      if bits.take(1) != 0 {
        ignore(ffprobe_av1_uvlc(bits))
      }
      decoder_model = bits.take(1) != 0
      if decoder_model {
        decoder_model_bits = bits.take(5) + 1
        ignore(bits.take(32))
        ignore(bits.take(10))
      }
    }
    let delay_present = bits.take(1)
    let count = bits.take(5)
    for i = 0; i <= count; i = i + 1 {
      ignore(bits.take(12))
      let idx = bits.take(5)
      let tier = if idx > 7 { bits.take(1) } else { 0 }
      if decoder_model && bits.take(1) != 0 {
        ignore(bits.take(decoder_model_bits))
        ignore(bits.take(decoder_model_bits))
        ignore(bits.take(1))
      }
      if delay_present != 0 && bits.take(1) != 0 {
        ignore(bits.take(4))
      }
      if i == 0 {
        seq.level = idx
        seq.tier = tier
      }
    }
  }
  let width_bits = bits.take(4) + 1
  let height_bits = bits.take(4) + 1
  ignore(bits.take(width_bits))
  ignore(bits.take(height_bits))
  if reduced == 0 && bits.take(1) != 0 {
    ignore(bits.take(7))
  }
  ignore(bits.take(3))
  if reduced == 0 {
    ignore(bits.take(4))
    let order_hint = bits.take(1)
    if order_hint != 0 {
      ignore(bits.take(2))
    }
    let screen = if bits.take(1) != 0 { 2 } else { bits.take(1) }
    if screen != 0 && bits.take(1) == 0 {
      ignore(bits.take(1))
    }
    if order_hint != 0 {
      ignore(bits.take(3))
    }
  }
  ignore(bits.take(3))
  // `parse_color_config`
  let high = bits.take(1)
  let twelve = if profile == 2 && high != 0 { bits.take(1) } else { 0 }
  seq.bit_depth = 8 + high * 2 + twelve * 2
  seq.monochrome = if profile == 1 { 0 } else { bits.take(1) }
  seq.color_description_present = bits.take(1) != 0
  if seq.color_description_present {
    seq.color_primaries = bits.take(8)
    seq.transfer = bits.take(8)
    seq.matrix = bits.take(8)
  }
  if seq.monochrome != 0 {
    seq.range = bits.take(1)
    seq.sub_x = 1
    seq.sub_y = 1
  } else if seq.color_primaries == 1 &&
    seq.transfer == 13 &&
    seq.matrix == 0 {
    seq.sub_x = 0
    seq.sub_y = 0
  } else {
    seq.range = bits.take(1)
    if profile == 0 {
      seq.sub_x = 1
      seq.sub_y = 1
    } else if profile == 1 {
      seq.sub_x = 0
      seq.sub_y = 0
    } else if twelve != 0 {
      seq.sub_x = bits.take(1)
      seq.sub_y = if seq.sub_x != 0 { bits.take(1) } else { 0 }
    } else {
      seq.sub_x = 1
      seq.sub_y = 0
    }
    if seq.sub_x != 0 && seq.sub_y != 0 {
      seq.sample_position = bits.take(2)
    }
  }
  ignore(bits.take(1))
  ignore(bits.take(1))
  // `get_bits_left(&gb)` must be zero
  if bits.at != total {
    return None
  }
  Some(seq)
}

///|
/// `uvlc`: a value with `leading_zeros` leading zeroes and that many value
/// bits.
fn ffprobe_av1_uvlc(bits : FfprobeAv1Bits) -> Int {
  let mut zeros = 0
  while zeros < 32 && bits.take(1) == 0 {
    zeros = zeros + 1
  }
  bits.take(zeros)
}

///|
/// `set_vp9_codec_str` with `ff_isom_get_vpcc_features`: the profile (the
/// stream's, or from the bit depth and chroma format), the level from the
/// picture size and frame rate, and the bit depth.
fn ffprobe_vp9_codec(p : FfprobeParams) -> String {
  // The digits before an endian suffix or at the end of the pixel format
  // name (`yuv420p10le` -> 10); the digits of `yuv420p` are its chroma.
  let mut bit_depth = 0
  let name = p.pix_fmt
  let mut at = name.length()
  while at > 0 && !(name[at - 1] >= '0' && name[at - 1] <= '9') {
    at = at - 1
  }
  let suffix = name[at:].to_owned()
  if suffix is "" || suffix is "le" || suffix is "be" {
    let end = at
    while at > 0 && name[at - 1] >= '0' && name[at - 1] <= '9' {
      at = at - 1
    }
    if end > at {
      bit_depth = @string.parse_int(name[at:end].to_owned()) catch { _ => 0 }
    }
  }
  let mut profile = match p.profile {
    Some("Profile 0") => 0
    Some("Profile 1") => 1
    Some("Profile 2") => 2
    Some("Profile 3") => 3
    _ => -1
  }
  if profile < 0 && bit_depth > 0 {
    let subsampled420 = p.pix_fmt.has_prefix("yuv420") || p.pix_fmt.has_prefix("gray")
    profile = if bit_depth == 8 {
      if subsampled420 { 0 } else { 1 }
    } else if subsampled420 {
      2
    } else {
      3
    }
  }
  if profile < 0 || bit_depth <= 0 {
    return "vp9"
  }
  let picture_size = p.width.to_int64() * p.height.to_int64()
  let sample_rate = if p.r_frame_rate.1 == 0L {
    0L
  } else {
    picture_size * p.r_frame_rate.0 / p.r_frame_rate.1
  }
  // `get_vp9_level`: the first level whose sample rate and picture size fit
  let levels = [
    (829440L, 36864L, 10),
    (2764800L, 73728L, 11),
    (4608000L, 122880L, 20),
    (9216000L, 245760L, 21),
    (20736000L, 552960L, 30),
    (36864000L, 983040L, 31),
    (83558400L, 2228224L, 40),
    (160432128L, 2228224L, 41),
    (311951360L, 8912896L, 50),
    (588251136L, 8912896L, 51),
    (1176502272L, 8912896L, 52),
    (1176502272L, 35651584L, 60),
    (2353004544L, 35651584L, 61),
    (4706009088L, 35651584L, 62),
  ]
  let mut level = if picture_size <= 0L { 10 } else { 0 }
  for row in levels {
    let (rate, size, value) = row
    if sample_rate <= rate && picture_size <= size {
      level = value
      break
    }
  }
  // the container's level wins over the estimate (`par->level`)
  let level = if p.level >= 0 { p.level } else { level }
  "vp09.\{ffprobe_pad2(profile)}.\{ffprobe_pad2(level)}.\{ffprobe_pad2(bit_depth)}"
}

///|
/// Two decimal digits.
fn ffprobe_pad2(value : Int) -> String {
  if value < 10 { "0\{value}" } else { value.to_string() }
}

///|
/// The HEVC codec string of 3GPP TS 26.244: the profile, the reversed
/// profile compatibility flags, the tier, the level and the constraint
/// bytes of the first SPS in Annex B private data, under the `hvc1` tag.
fn ffprobe_hevc_codec(info : StreamInfo, p : FfprobeParams) -> String {
  let data = match info.extradata {
    Some(v) => v
    None => return ""
  }
  if p.codec_tag != 0x68766331U {
    return ""
  }
  let n = data.length()
  let mut at = -1
  for i = 0; i + 19 < n; i = i + 1 {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 0 &&
      data[i + 3].to_int() == 1 &&
      (data[i + 4].to_int() & 0x7E) == 0x42 {
      at = i + 6
      break
    }
  }
  if at < 0 {
    return ""
  }
  // `ff_nal_unit_extract_rbsp`: drop the emulation prevention bytes
  let rbsp : Array[Int] = []
  let zeros = [0, 0]
  let mut i = at
  while i < n && rbsp.length() < 13 {
    if data[i].to_int() == 3 &&
      i + 1 < n &&
      zeros[0] == 0 &&
      zeros[1] == 0 &&
      data[i + 1].to_int() <= 3 {
      i = i + 1
      continue
    }
    rbsp.push(data[i].to_int())
    zeros[0] = zeros[1]
    zeros[1] = data[i].to_int()
    i = i + 1
  }
  if rbsp.length() < 13 {
    return ""
  }
  let tier = if (rbsp[1] & 0x20) == 0 { "L" } else { "H" }
  let profile = rbsp[1] & 0x1F
  // the compatibility flags are read in reverse bit order
  let flags = (rbsp[2] << 24) | (rbsp[3] << 16) | (rbsp[4] << 8) | rbsp[5]
  let mut reversed = 0
  for bit = 0; bit < 32; bit = bit + 1 {
    if ((flags >> bit) & 1) == 1 {
      reversed = reversed | (1 << (31 - bit))
    }
  }
  let high = rbsp[7] >> 4
  let constraints = if high != 0 {
    "\{ffprobe_hex2(rbsp[6])}.\{high.to_string(radix=16)}"
  } else {
    ffprobe_hex2(rbsp[6])
  }
  "hvc1.\{profile}.\{reversed.to_string(radix=16)}.\{tier}\{rbsp[12]}.\{constraints}"
}

///|
/// `export_stream_params` of the H.264 decoder: profile, level, pixel
/// format, the VUI colour description, the default chroma location,
/// progressive field order and the AVC length-prefix information.
fn ffprobe_params_h264(
  parsed : @video_shared.H264ExtradataInfo,
  sets : @video_shared.H264ParamSets,
  p : FfprobeParams,
) -> Unit {
  p.is_avc = if parsed.is_avc { "true" } else { "false" }
  p.nal_length_size = parsed.nal_length_size
  let sps = match sets.sps_list.get(0) {
    Some(Some(first)) => first
    _ => return
  }
  // `ff_h264_get_profile`
  let profile = match sps.profile_idc {
    66 =>
      if (sps.constraint_set_flags & 2) != 0 {
        578
      } else {
        66
      }
    110 | 122 | 244 =>
      if (sps.constraint_set_flags & 8) != 0 {
        sps.profile_idc | 256
      } else {
        sps.profile_idc
      }
    other => other
  }
  p.profile = match profile {
    66 => Some("Baseline")
    578 => Some("Constrained Baseline")
    77 => Some("Main")
    88 => Some("Extended")
    100 => Some("High")
    110 => Some("High 10")
    366 => Some("High 10 Intra")
    122 => Some("High 4:2:2")
    378 => Some("High 4:2:2 Intra")
    244 => Some("High 4:4:4 Predictive")
    500 => Some("High 4:4:4 Intra")
    44 => Some("High 4:4:4")
    138 => Some("CAVLC 4:4:4")
    118 => Some("Multiview High")
    128 => Some("Stereo High")
    _ => None
  }
  p.level = sps.level_idc
  p.progressive = sps.frame_mbs_only_flag != 0
  p.coded_width = sps.mb_width * 16
  // the cropped picture size (`init_dimensions`): the SPS reader stores
  // the crop offsets already in pixels
  p.width = sps.mb_width * 16 - sps.crop_left - sps.crop_right
  p.height = sps.mb_height * (2 - sps.frame_mbs_only_flag) * 16 -
    sps.crop_top -
    sps.crop_bottom
  p.coded_height = sps.mb_height * (2 - sps.frame_mbs_only_flag) * 16
  p.refs = sps.ref_frame_count
  let depth = sps.bit_depth_luma
  p.bits_per_raw_sample = depth
  let vui = sps.vui
  let jpeg = vui.video_signal_type_present_flag != 0 && vui.video_full_range_flag != 0
  if vui.video_signal_type_present_flag != 0 {
    p.color_range = if jpeg { "pc" } else { "tv" }
  }
  if vui.colour_description_present_flag != 0 {
    p.color_primaries = ffprobe_color_primaries_name(vui.colour_primaries)
    p.color_trc = ffprobe_color_trc_name(vui.transfer_characteristics)
    p.color_space = ffprobe_color_space_name(vui.matrix_coeffs)
  }
  p.pix_fmt = ffprobe_h264_pix_fmt(sps.chroma_format_idc, depth, jpeg~)
  p.chroma_location = if vui.chroma_loc_info_present_flag != 0 {
    ffprobe_chroma_location_name(vui.chroma_location)
  } else if sps.chroma_format_idc == 1 {
    "left"
  } else {
    ""
  }
  p.field_order = if sps.frame_mbs_only_flag != 0 {
    "progressive"
  } else if sps.mb_aff != 0 {
    "tt"
  } else {
    ""
  }
}

///|
/// `get_pixel_format` of the H.264 decoder, little-endian forms.
fn ffprobe_h264_pix_fmt(
  chroma_format_idc : Int32,
  depth : Int32,
  jpeg~ : Bool,
) -> String {
  let suffix = if jpeg { "j" } else { "" }
  match chroma_format_idc {
    3 =>
      match depth {
        8 => "yuv\{suffix}444p"
        9 => "yuv444p9le"
        10 => "yuv444p10le"
        12 => "yuv444p12le"
        14 => "yuv444p14le"
        _ => ""
      }
    2 =>
      match depth {
        8 => "yuv\{suffix}422p"
        10 => "yuv422p10le"
        12 => "yuv422p12le"
        _ => ""
      }
    1 =>
      match depth {
        8 => "yuv\{suffix}420p"
        9 => "yuv420p9le"
        10 => "yuv420p10le"
        12 => "yuv420p12le"
        14 => "yuv420p14le"
        _ => ""
      }
    0 =>
      match depth {
        8 => "gray"
        9 => "gray9le"
        10 => "gray10le"
        12 => "gray12le"
        14 => "gray14le"
        _ => ""
      }
    _ => ""
  }
}

///|
/// `export_stream_params` of the HEVC decoder: profile, level, pixel
/// format and the 4:2:0 chroma location and field order defaults.
fn ffprobe_params_hevc(
  sets : @video_shared.HevcParamSets,
  p : FfprobeParams,
) -> Unit {
  let sps = match sets.sps_list.get(0) {
    Some(Some(first)) => first
    _ => return
  }
  p.profile = match sps.ptl.general_ptl.profile_idc {
    1 => Some("Main")
    2 => Some("Main 10")
    3 => Some("Main Still Picture")
    4 => Some("Rext")
    5 => Some("Multiview Main")
    6 => Some("Scc")
    _ => None
  }
  p.level = sps.ptl.general_ptl.level_idc
  p.bits_per_raw_sample = sps.bit_depth
  p.pix_fmt = sps.pix_fmt
  if sps.chroma_format_idc == 1 {
    p.chroma_location = "left"
  }
  p.field_order = "progressive"
}

///|
/// `av_color_primaries_name`.
fn ffprobe_color_primaries_name(value : Int32) -> String {
  match value {
    1 => "bt709"
    4 => "bt470m"
    5 => "bt470bg"
    6 => "smpte170m"
    7 => "smpte240m"
    8 => "film"
    9 => "bt2020"
    10 => "smpte428"
    11 => "smpte431"
    12 => "smpte432"
    22 => "ebu3213"
    _ => ""
  }
}

///|
/// `av_color_transfer_name`.
fn ffprobe_color_trc_name(value : Int32) -> String {
  match value {
    1 => "bt709"
    4 => "gamma22"
    5 => "gamma28"
    6 => "smpte170m"
    7 => "smpte240m"
    8 => "linear"
    9 => "log100"
    10 => "log316"
    11 => "iec61966-2-4"
    12 => "bt1361e"
    13 => "iec61966-2-1"
    14 => "bt2020-10"
    15 => "bt2020-12"
    16 => "smpte2084"
    17 => "smpte428"
    18 => "arib-std-b67"
    _ => ""
  }
}

///|
/// `av_color_space_name`.
fn ffprobe_color_space_name(value : Int32) -> String {
  match value {
    0 => "gb-r"
    1 => "bt709"
    4 => "fcc"
    5 => "bt470bg"
    6 => "smpte170m"
    7 => "smpte240m"
    8 => "ycgco"
    9 => "bt2020nc"
    10 => "bt2020c"
    11 => "smpte2085"
    12 => "chroma-derived-nc"
    13 => "chroma-derived-c"
    14 => "ictcp"
    _ => ""
  }
}

///|
/// `av_chroma_location_name`.
fn ffprobe_chroma_location_name(value : Int32) -> String {
  match value {
    1 => "left"
    2 => "center"
    3 => "topleft"
    4 => "top"
    5 => "bottomleft"
    6 => "bottom"
    _ => ""
  }
}

///|
/// The MPEG-4 AudioSpecificConfig: the object type names the profile.
fn ffprobe_params_aac(info : StreamInfo, p : FfprobeParams) -> Unit {
  p.profile = match info.extradata {
    Some(extradata) if extradata.length() >= 1 =>
      match (extradata[0].to_int() >> 3) & 0x1F {
        1 => Some("Main")
        2 => Some("LC")
        3 => Some("SSR")
        4 => Some("LTP")
        5 => Some("HE-AAC")
        23 => Some("LD")
        29 => Some("HE-AACv2")
        39 => Some("ELD")
        42 => Some("xHE-AAC")
        _ => None
      }
    _ => None
  }
}

///|
/// `show_chapters`. The MOV demuxer reads Nero `chpl` chapters, each with a
/// start and a title; a chapter ends where the next one starts.
fn MediaFile::ffprobe_chapters(self : MediaFile, section : @ffprobe.ProbeNode) -> Unit {
  match self.source {
    Mov(movie, _) =>
      for i, chapter in movie.chapters {
        let n = section.sub(@ffprobe.ProbeNode::new(@ffprobe.Chapter))
        n.int("id", i.to_int64())
        n.str("time_base", "1/10000000")
        n.int("start", chapter.start_100ns)
        n.str("start_time", ffprobe_time_of(chapter.start_100ns, (1L, 10000000L)))
        let end = match movie.chapters.get(i + 1) {
          Some(next) => next.start_100ns
          None =>
            if movie.timescale > 0U {
              movie.duration.reinterpret_as_int64() * 10000000L / movie.timescale.to_int64()
            } else {
              0L
            }
        }
        n.int("end", end)
        n.str("end_time", ffprobe_time_of(end, (1L, 10000000L)))
        let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.ChapterTags))
        t.str("title", chapter.title)
      }
    _ => ()
  }
}

///|
/// `show_format`.
fn MediaFile::ffprobe_format(
  self : MediaFile,
  request : FfprobeRequest,
  read~ : FfprobeReadResult,
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Format)
  n.str("filename", request.filename)
  n.int("nb_streams", self.ffprobe_streams().length().to_int64())
  // the programs the demuxer built (MPEG-TS)
  n.int(
    "nb_programs",
    match self.source {
      Ts(demux, _) => demux.programs.length().to_int64()
      _ => 0L
    },
  )
  n.int("nb_stream_groups", 0L)
  n.str("format_name", self.format_name())
  let long_name = ffprobe_format_long_name(self.format_name())
  if long_name is "unknown" {
    n.na("format_long_name", "unknown")
  } else {
    n.str("format_long_name", long_name)
  }
  let mut duration_us = match self.duration_seconds() {
    Some(seconds) => Some((seconds * 1000000.0).to_int64())
    None => None
  }
  let mut end_us : Int64? = None
  // the format starts with its earliest stream (`update_stream_timings`)
  let mut start_us : Int64? = None
  let streams = self.ffprobe_streams()
  for i, _ in streams {
    let p = ffprobe_default_params()
    let info = ffprobe_probed_info(streams[i], read.samples[i])
    self.ffprobe_params(i, info, p)
    ffprobe_apply_probe(
      p,
      info,
      ffprobe_stream_ticks(self, i),
      read.probes[i],
      timed=read.timed,
      start_from_packets=ffprobe_start_from_packets(self, streams[i]),
    )
    if p.start_pts != FFPROBE_NOPTS && p.time_base.0 > 0L {
      let us = @libavutil.av_rescale(p.start_pts * p.time_base.0, 1000000L, p.time_base.1)
      start_us = Some(match start_us {
        Some(best) if best <= us => best
        _ => us
      })
    }
    // `fill_information`: the format ends with its last stream
    if p.duration_ts > 0L &&
      p.time_base.0 > 0L &&
      p.start_pts != FFPROBE_NOPTS {
      let us = @libavutil.av_rescale(
        (p.start_pts + p.duration_ts) * p.time_base.0,
        1000000L,
        p.time_base.1,
      )
      end_us = Some(match end_us {
        Some(best) if best >= us => best
        _ => us
      })
    }
  }
  // the MPEG-TS demuxer indexes nothing: its timings come from the packets
  match (start_us, end_us) {
    (Some(start), Some(end)) if end > start && self.source is Ts(_, _) => {
      duration_us = Some(end - start)
    }
    _ => ()
  }
  match start_us {
    Some(us) => n.str("start_time", ffprobe_time_of(us, (1L, 1000000L)))
    None => n.na("start_time", "N/A")
  }
  match duration_us {
    Some(us) => n.str("duration", ffprobe_time_of(us, (1L, 1000000L)))
    None => n.na("duration", "N/A")
  }
  if request.size >= 0L {
    n.str("size", request.size.to_string())
  } else {
    n.na("size", "N/A")
  }
  // `fill_information`: bytes over duration
  match (duration_us, request.size) {
    (Some(us), size) if us > 0L && size > 0L =>
      n.str("bit_rate", (size * 8L * 1000000L / us).to_string())
    _ => n.na("bit_rate", "N/A")
  }
  n.int("probe_score", request.probe_score.to_int64())
  let tags = self.ffprobe_format_tags()
  if tags.length() > 0 {
    let t = n.sub(@ffprobe.ProbeNode::new(@ffprobe.FormatTags))
    for tag in tags {
      t.str(tag.0, tag.1)
    }
  }
  n
}

///|
/// The container's file-level metadata as ffprobe tag keys.
fn MediaFile::ffprobe_format_tags(self : MediaFile) -> Array[(String, String)] {
  let tags : Array[(String, String)] = []
  match self.source {
    Mov(movie, _) => {
      if movie.major_brand != "" {
        tags.push(("major_brand", movie.major_brand))
        tags.push((
          "minor_version",
          movie.minor_version.to_int64().to_string(),
        ))
      }
      if movie.compatible_brands != "" {
        tags.push(("compatible_brands", movie.compatible_brands))
      }
      for tag in movie.metadata {
        tags.push(tag)
      }
    }
    Wav(_, data) =>
      match @format_shared.wav_read_tags(data) {
        Ok(list) => for tag in list {
          tags.push(tag)
        }
        Err(_) => ()
      }
    NativeFlac(_, data) =>
      match @format_shared.flac_read_tags(data) {
        Ok(list) => for tag in list {
          tags.push(tag)
        }
        Err(_) => ()
      }
    Avi(demux, _) => ffprobe_add_tags_format(tags, demux.tags)
    Mkv(header) => ffprobe_add_tags_format(tags, header.metadata)
    Flv(file) => ffprobe_add_tags_format(tags, file.metadata)
    _ => ()
  }
  tags
}

///|
fn ffprobe_add_tags_format(
  tags : Array[(String, String)],
  more : Array[(String, String)],
) -> Unit {
  for tag in more {
    tags.push(tag)
  }
}
