// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c
// (`show_frame`, `show_frames`): the frame section, decoded from the
// packets of the selected streams.
// Copyright (c) 2007-2010 Stefano Sabatini
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Read the file once and report what was asked for: the packet section
/// (`-show_packets`) and the frame section (`-show_frames`), in demux
/// order. Returns the packets and the frames read per stream.
fn MediaFile::ffprobe_read(
  self : MediaFile,
  streams : Array[StreamInfo],
  selected : Array[Bool],
  show_packets~ : Bool,
  show_frames~ : Bool,
  list_frames~ : Bool = true,
  show_data~ : Bool = false,
  data_dump_format~ : String = "xxd",
  data_hash~ : String = "",
  intervals~ : Array[FfprobeInterval] = [],
  out : Array[@ffprobe.ProbeNode],
) -> FfprobeReadResult raise MediaError {
  let result : FfprobeReadResult = {
    packets: Array::makei(streams.length(), fn(_) { 0L }),
    frames: Array::makei(streams.length(), fn(_) { 0L }),
    probes: Array::makei(streams.length(), fn(_) { ffprobe_new_probe() }),
    samples: Array::makei(streams.length(), fn(_) { [] }),
    extract: Array::makei(streams.length(), fn(_) { false }),
    timed: false,
    duration_from_packets: false,
    audio_rate_from_packets: false,
 }
  result.timed = ffprobe_timed_container(self)
  result.duration_from_packets = self.source is Ts(_, _)
  result.audio_rate_from_packets =
    self.source is Ts(_, _) || self.source is RawAdts(_, _, _)
  // a stream without codec private data may show its parameter sets in
  // its packets: keep the first ones
  for i, info in streams {
    result.extract[i] = !ffprobe_is_config(info.extradata) &&
      (info.codec_id == "h264" ||
      info.codec_id == "hevc" ||
      (info.codec_id == "mpeg4" && info.extradata is None) ||
      (info.codec_id == "vp9" && info.extradata is None) ||
      info.codec_id == "av1")
  }
  let counts = result.packets
  let frames = result.frames
  let packets = @ffprobe.ProbeNode::new(@ffprobe.Packets)
  let section = @ffprobe.ProbeNode::new(@ffprobe.Frames)
  // shown together, each packet is followed by the frames decoded from
  // it, in one `packets_and_frames` array
  let both = show_packets && show_frames
  let combined = @ffprobe.ProbeNode::new(@ffprobe.PacketsAndFrames)
  let packets_out = if both { combined } else { packets }
  let frames_out = if both { combined } else { section }
  // the per-stream parameters and decoders the frames are reported with
  let params = Array::makei(streams.length(), fn(i) {
    let p = ffprobe_default_params()
    self.ffprobe_params(i, streams[i], p)
    p
  })
  let videos : Array[VideoDecoder?] = Array::makei(streams.length(), fn(_) {
    None
  })
  let audios : Array[AudioDecoder?] = Array::makei(streams.length(), fn(_) {
    None
  })
  if show_frames {
    for i, info in streams {
      if selected[i] {
        match info.media_type {
          MediaType::Video =>
            videos[i] = Some(try VideoDecoder::open(info) catch {
              e => raise DecodeError("stream \{i}: \{e.message()}")
            })
          MediaType::Audio =>
            audios[i] = Some(try AudioDecoder::open(info) catch {
              e => raise DecodeError("stream \{i}: \{e.message()}")
            })
          _ => ()
        }
      }
    }
  }
  // `read_frame_internal` queues the attached picture of a stream ahead
  // of the demuxed packets; it is one frame of its own
  match self.source {
    Mov(movie, _) if movie.cover is Some((_, _)) => {
      let si = movie.tracks.length()
      if si < selected.length() && selected[si] {
        let (data, _) = movie.cover.unwrap()
        let (picture, _, _) =
          ffprobe_picture_type(streams[si], { stream_index: si, data, pts: FFPROBE_NOPTS, keyframe: true })
        let pkt : MediaPacket = {
          stream_index: si,
          data,
          pts: FFPROBE_NOPTS,
          keyframe: true,
        }
        counts[si] = 1L
        if show_packets {
          ignore(
            packets_out.sub(
              self.ffprobe_packet(
                pkt,
                show_data~,
                data_dump_format~,
                data_hash=ffprobe_packet_hash(pkt, data_hash),
              ),
            ),
          )
        }
        if show_frames {
          frames[si] = 1L
          ignore(
            frames_out.sub(
              self.ffprobe_frame(
                si,
                streams[si],
                params[si],
                pkt,
                picture,
                true,
                false,
                ((1L, 90000L), FFPROBE_NOPTS, FFPROBE_NOPTS, movie.cover_offset, false),
              ),
            ),
          )
        }
      }
    }
    _ => ()
  }
  let intervals : FfprobeIntervalReader = { intervals, index: 0, count: 0L }
  let mut more = true
  while more {
    match self.next_packet() {
      Some(pkt) => {
        let si = pkt.stream_index.to_int()
        if si < counts.length() && selected[si] {
          // `-read_intervals`: outside the intervals the packet is dropped
          // (1 shown, 0 dropped, -1 past the last interval)
          let action = ffprobe_interval_step(
            intervals,
            pkt.pts,
            ffprobe_generic_time_base(self, si),
          )
          if action <= 0 {
            if action < 0 {
              more = false
            }
            continue
          }
          counts[si] = counts[si] + 1L
          if pkt.pts != FFPROBE_NOPTS {
            let ticks = ffprobe_generic_time_base(self, si)
            if ticks.0 > 0L && ticks.1 > 0L {
              result.probes[si].add(pkt.pts, pkt.data.length())
            }
            if result.extract[si] && result.samples[si].length() < 64 {
              result.samples[si].push(pkt.data)
            }
          }
          if show_packets {
            ignore(
              packets_out.sub(
                self.ffprobe_packet(
                  pkt,
                show_data~,
                data_dump_format~,
                data_hash=ffprobe_packet_hash(pkt, data_hash),
                ),
              ),
            )
          }
          // a packet the edit list cuts before the first kept sample is
          // dropped before it reaches a decoder
          let timing = self.ffprobe_packet_timing(si, pkt)
          if show_frames && !timing.4 {
            match streams[si].media_type {
              MediaType::Video =>
                match videos[si] {
                  Some(decoder) => {
                    let decoded = try decoder.decode(pkt) catch {
                      e => raise DecodeError("stream \{si}: \{e.message()}")
                    }
                    let (picture, intra, user_data) =
                      ffprobe_picture_type(streams[si], pkt)
                    for _ in decoded {
                      frames[si] = frames[si] + 1L
                      ignore(
                        frames_out.sub(
                          self.ffprobe_frame(
                            si,
                            streams[si],
                            params[si],
                            pkt,
                            picture,
                            pkt.keyframe || intra,
                            user_data,
                            timing,
                          ),
                        ),
                      )
                    }
                  }
                  None => ()
                }
              MediaType::Audio =>
                match audios[si] {
                  Some(decoder) => {
                    let decoded = try decoder.decode(pkt) catch {
                      e => raise DecodeError("stream \{si}: \{e.message()}")
                    }
                    if decoded is Some(frame) {
                      frames[si] = frames[si] + 1L
                      let pts = match frame.pts {
                        Some(pts) => pts
                        None => pkt.pts
                      }
                      ignore(
                        frames_out.sub(
                          self.ffprobe_audio_frame(
                            si,
                            streams[si],
                            params[si],
                            frame,
                            pkt,
                            pts,
                            timing,
                          ),
                        ),
                      )
                    }
                  }
                  None => ()
                }
              _ => ()
            }
          }
        }
      }
      None => more = false
    }
  }
  if show_packets && !both {
    out.push(packets)
  }
  if both {
    out.push(combined)
  } else {
    if list_frames {
      out.push(section)
    }
  }
  result
}

///|
/// Whether the container stamps its packets with a timeline (`st->start_time`
/// and `st->duration` come from the packets); raw streams and still
/// images do not.
fn ffprobe_timed_container(self : MediaFile) -> Bool {
  match self.source {
    Ts(_, _) | Mkv(_) | Flv(_) | FlvAudio(_, _) | MpegPs(_, _) | AsfAudio(_) | OggVorbis(_)
    | OggOpus(_)
    | OggFlac(_) => true
    _ => false
  }
}

///|
/// Matroska stamps audio packets before the stream's start (the codec's
/// initial samples): only a video stream's first packet is its start.
fn ffprobe_start_from_packets(self : MediaFile, info : StreamInfo) -> Bool {
  match self.source {
    Mkv(_) => info.media_type is MediaType::Video
    _ => true
  }
}

///|
/// The timing of the packet just delivered for stream `index`: its time
/// base, decode timestamp, duration, file position, and whether the edit
/// list discards it.
fn MediaFile::ffprobe_packet_timing(
  self : MediaFile,
  index : Int,
  pkt : MediaPacket,
) -> ((Int64, Int64), Int64, Int64, Int64, Bool) {
  let (tb, dts, duration, pos) = match self.source {
    Mov(movie, _) if index < movie.tracks.length() =>
      ffprobe_mov_packet_timing(movie.tracks[index], self.cursor[index])
    _ => (ffprobe_generic_time_base(self, index), pkt.pts, FFPROBE_NOPTS, -1L)
  }
  let discard = match self.source {
    Mov(movie, _) if index < movie.tracks.length() =>
      pkt.pts != FFPROBE_NOPTS &&
      movie.tracks[index].start_time > FFPROBE_NOPTS / 2 &&
      pkt.pts < movie.tracks[index].start_time
    _ => false
  }
  (tb, dts, duration, pos, discard)
}

///|
/// `show_frame` for a video frame: the packet's timing, the picture
/// geometry and the colour description of the stream. `timing` is the
/// packet's time base, decode timestamp, duration and position.
fn MediaFile::ffprobe_frame(
  self : MediaFile,
  index : Int,
  info : StreamInfo,
  p : FfprobeParams,
  pkt : MediaPacket,
  pict : Char?,
  key : Bool,
  user_data : Bool,
  timing : ((Int64, Int64), Int64, Int64, Int64, Bool),
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Frame)
  let tb = timing.0
  n.str("media_type", "video")
  n.int("stream_index", index.to_int64())
  n.int("key_frame", if key { 1L } else { 0L })
  ffprobe_packet_time(n, "pts", pkt.pts, tb)
  ffprobe_packet_time(n, "pkt_dts", timing.1, tb)
  ffprobe_packet_time(n, "best_effort_timestamp", pkt.pts, tb)
  ffprobe_packet_duration(n, timing.2, tb)
  if timing.3 >= 0L {
    n.str("pkt_pos", timing.3.to_string())
  } else {
    n.na("pkt_pos", "N/A")
  }
  n.str("pkt_size", pkt.data.length().to_string())
  n.int("width", info.width.to_int64())
  n.int("height", info.height.to_int64())
  n.int("crop_top", 0L)
  n.int("crop_bottom", 0L)
  n.int("crop_left", 0L)
  n.int("crop_right", 0L)
  n.str("pix_fmt", if p.pix_fmt is "" { "unknown" } else { p.pix_fmt })
  if p.sar.0 > 0L {
    n.str("sample_aspect_ratio", ffprobe_ratio(p.sar, sep=':'))
  } else {
    n.na("sample_aspect_ratio", "N/A")
  }
  match pict {
    Some(c) => n.str("pict_type", c.to_string())
    None => n.na("pict_type", "N/A")
  }
  if p.progressive {
    n.int("interlaced_frame", 0L)
    n.int("top_field_first", 0L)
  }
  n.int("lossless", 0L)
  n.int("repeat_pict", 0L)
  // a colour description the stream does not carry reads "unknown", an
  // optional value the json and xml writers leave out
  n.na_or_str("color_range", p.color_range)
  n.na_or_str("color_space", p.color_space)
  n.na_or_str("color_primaries", p.color_primaries)
  n.na_or_str("color_transfer", p.color_trc)
  n.na_or_str("chroma_location", p.chroma_location)
  n.na("alpha_mode", "unspecified")
  if user_data {
    // `AV_FRAME_DATA_SEI_UNREGISTERED`: one entry per message
    let list = n.sub(@ffprobe.ProbeNode::new(@ffprobe.FrameSideDataList))
    let side = list.sub(@ffprobe.ProbeNode::new(@ffprobe.FrameSideData))
    side.type_name = "H.26[45] User Data Unregistered SEI message"
    side.str("side_data_type", "H.26[45] User Data Unregistered SEI message")
  }
  n
}

///|
/// The slice type (P, B or I) of the first slice in an H.264/HEVC access
/// unit, and whether that unit starts an intra picture (IDR / IRAP):
/// the NAL unit types and the first Exp-Golomb codes of the slice header.
/// Other codecs report none.
fn ffprobe_picture_type(info : StreamInfo, pkt : MediaPacket) -> (Char?, Bool, Bool) {
  let hevc = info.codec_id == "hevc"
  if !(hevc || info.codec_id == "h264") {
    // still-image codecs hold one intra picture per packet
    let intra = match info.codec_id {
      "mjpeg" | "png" | "webp" | "bmp" | "gif" => true
      _ => false
    }
    return (if intra { Some('I') } else { None }, false, false)
  }
  // (type, offset, length) of every NAL unit
  let units : Array[(Int, Int, Int)] = []
  // `avcC`/`hvcC`: length-prefixed NAL units; else Annex B start codes
  match info.extradata {
    Some(config) if config.length() >= 5 && config[0].to_int() == 1 => {
      let size = (config[4].to_int() & 3) + 1
      let mut at = 0
      while at + size <= pkt.data.length() {
        let mut len = 0
        for i = 0; i < size; i = i + 1 {
          len = (len << 8) | pkt.data[at + i].to_int()
        }
        at = at + size
        if len <= 0 || at + len > pkt.data.length() {
          break
        }
        units.push((ffprobe_nal_type(pkt.data, at, hevc), at, len))
        at = at + len
      }
    }
    _ => {
      let mut at = 0
      let mut start = -1
      while at + 2 < pkt.data.length() {
        if pkt.data[at].to_int() == 0 &&
          pkt.data[at + 1].to_int() == 0 &&
          pkt.data[at + 2].to_int() == 1 {
          if start >= 0 {
            units.push((ffprobe_nal_type(pkt.data, start, hevc), start, at - start))
          }
          start = at + 3
          at = at + 3
        } else {
          at = at + 1
        }
      }
      if start >= 0 {
        units.push((ffprobe_nal_type(pkt.data, start, hevc), start, pkt.data.length() - start))
      }
    }
  }
  let mut intra = false
  let mut pict : Char? = None
  let mut user_data = false
  // the SEI NAL unit kinds
  let sei = if hevc { kind => kind == 39 || kind == 40 } else { kind => kind == 6 }
  for unit in units {
    let (kind, begin, _) = unit
    if sei(kind) && ffprobe_has_user_data_sei(pkt.data, begin, hevc) {
      user_data = true
    }
    if hevc {
      // trail / TSA / STSA / RADL / RASL (0..9) and the IRAP kinds (16..23)
      if kind >= 16 && kind <= 23 {
        intra = true
      }
      if (kind <= 9 || (kind >= 16 && kind <= 21)) && pict is None {
        // slice segment header: first_slice_segment_in_pic_flag, then for
        // an IRAP no_output_of_prior_pics_flag, slice_pic_parameter_set_id,
        // and (an independent slice segment) slice_type: 0 B, 1 P, 2 I
        let bits : FfprobeBits = { data: pkt.data, pos: (begin + 2) * 8 }
        let _ = bits.bit()
        if kind >= 16 && kind <= 23 {
          let _ = bits.bit()
        }
        let _ = bits.ue()
        match bits.ue() {
          0 => pict = Some('B')
          1 => pict = Some('P')
          2 => pict = Some('I')
          _ => ()
        }
      }
    } else if kind >= 1 && kind <= 5 {
      if kind == 5 {
        intra = true
      }
      // slice header: first_mb_in_slice, slice_type: 0 P, 1 B, 2 I
      if pict is None {
        let bits : FfprobeBits = { data: pkt.data, pos: (begin + 1) * 8 }
        let _ = bits.ue()
        match bits.ue() % 5 {
          0 => pict = Some('P')
          1 => pict = Some('B')
          2 => pict = Some('I')
          _ => ()
        }
      }
    }
  }
  (pict, intra, user_data)
}

///|
/// Whether an SEI NAL unit at `at` holds a user data unregistered
/// message (payload type 5): `sei_message()`'s payload type and size
/// are the non-continuation bytes before each payload.
fn ffprobe_has_user_data_sei(data : Bytes, at : Int, hevc : Bool) -> Bool {
  // the NAL unit header: one byte, two for HEVC
  let mut p = at + (if hevc { 2 } else { 1 })
  while p < data.length() {
    let mut payload_type = 0
    while p < data.length() && data[p].to_int() == 255 {
      payload_type = payload_type + 255
      p = p + 1
    }
    if p >= data.length() {
      return false
    }
    payload_type = payload_type + data[p].to_int()
    p = p + 1
    let mut payload_size = 0
    while p < data.length() && data[p].to_int() == 255 {
      payload_size = payload_size + 255
      p = p + 1
    }
    if p >= data.length() {
      return false
    }
    payload_size = payload_size + data[p].to_int()
    p = p + 1
    if payload_type == 5 {
      return true
    }
    p = p + payload_size
  }
  false
}

///|
/// The NAL unit type at `at`: H.264 bits 4..0 of the first byte, HEVC
/// bits 6..1 of the first byte.
fn ffprobe_nal_type(data : Bytes, at : Int, hevc : Bool) -> Int {
  if at >= data.length() {
    return -1
  }
  if hevc {
    (data[at].to_int() >> 1) & 0x3F
  } else {
    data[at].to_int() & 0x1F
  }
}

///|
/// A bit position in a byte buffer, for the first codes of a NAL header.
priv struct FfprobeBits {
  data : Bytes
  mut pos : Int
}

///|
fn FfprobeBits::bit(self : FfprobeBits) -> Int {
  let b = (self.data[self.pos >> 3].to_int() >> (7 - (self.pos & 7))) & 1
  self.pos = self.pos + 1
  b
}

///|
/// `ue(v)`, read as 0 past 32 leading zeros.
fn FfprobeBits::ue(self : FfprobeBits) -> Int {
  let mut zeros = 0
  while zeros < 32 && self.bit() == 0 {
    zeros = zeros + 1
  }
  if zeros >= 32 {
    return 0
  }
  let mut value = 0
  for _ in 0..<zeros {
    value = (value << 1) | self.bit()
  }
  (1 << zeros) - 1 + value
}

///|
/// `show_frame` for an audio frame: the packet's timing and the sample
/// description of the stream; the frame lasts its samples.
fn MediaFile::ffprobe_audio_frame(
  self : MediaFile,
  index : Int,
  info : StreamInfo,
  p : FfprobeParams,
  frame : AudioFrame,
  pkt : MediaPacket,
  pts : Int64,
  timing : ((Int64, Int64), Int64, Int64, Int64, Bool),
) -> @ffprobe.ProbeNode {
  let n = @ffprobe.ProbeNode::new(@ffprobe.Frame)
  // frames count samples
  let tb = (1L, info.sample_rate.to_int64())
  n.str("media_type", "audio")
  n.int("stream_index", index.to_int64())
  n.int("key_frame", 1L)
  ffprobe_packet_time(n, "pts", pts, tb)
  ffprobe_packet_time(n, "pkt_dts", timing.1, tb)
  ffprobe_packet_time(n, "best_effort_timestamp", pts, tb)
  // the last frame holds what the container's duration leaves it
  let samples = if timing.2 > 0L && p.time_base.1 == tb.1 && p.time_base.0 == tb.0 {
    if frame.nb_samples.to_int64() < timing.2 { frame.nb_samples.to_int64() } else { timing.2 }
  } else {
    frame.nb_samples.to_int64()
  }
  ffprobe_packet_duration(n, samples, tb)
  if timing.3 >= 0L {
    n.str("pkt_pos", timing.3.to_string())
  } else {
    n.na("pkt_pos", "N/A")
  }
  n.str("pkt_size", pkt.data.length().to_string())
  n.str(
    "sample_fmt",
    if p.sample_fmt is "" { "unknown" } else { p.sample_fmt },
  )
  n.int("nb_samples", samples)
  n.int("channels", info.channels.to_int64())
  if p.channel_layout is "" {
    n.na("channel_layout", "unknown")
  } else {
    n.str("channel_layout", p.channel_layout)
  }
  n
}

///|
/// What reading the file once collected besides the sections to print:
/// the packets and the frames read per stream, the packet statistics
/// (`FfprobeProbe`), the first packets of the streams that may carry
/// their parameter sets, and whether the container has a timeline.
priv struct FfprobeReadResult {
  packets : Array[Int64]
  frames : Array[Int64]
  probes : Array[FfprobeProbe]
  samples : Array[Array[Bytes]]
  extract : Array[Bool]
  mut timed : Bool
  mut duration_from_packets : Bool
  mut audio_rate_from_packets : Bool
}

///|
/// The `-read_intervals` state while a file is read.
struct FfprobeIntervalReader {
  intervals : Array[FfprobeInterval]
  mut index : Int
  mut count : Int64
}

///|
/// Where a packet falls relative to the intervals: 1 inside the current
/// one, 0 before its start, -1 once the last one has ended. `pts` is
/// `FFPROBE_NOPTS` for a packet without a timestamp; such a packet counts
/// as inside.
fn ffprobe_interval_step(
  reader : FfprobeIntervalReader,
  pts : Int64,
  time_base : (Int64, Int64),
) -> Int {
  let n = reader.intervals.length()
  if n == 0 {
    return 1
  }
  if reader.index >= n {
    return -1
  }
  if pts == FFPROBE_NOPTS || time_base.0 <= 0L || time_base.1 <= 0L {
    return 1
  }
  let us = @libavutil.av_rescale(
    pts,
    1000000L * time_base.0,
    time_base.1,
  )
  // intervals the packet is already past
  while reader.index < n {
    let interval = reader.intervals[reader.index]
    if interval.has_end &&
      !interval.frames &&
      us >= interval.end &&
      !(interval.has_start && us < interval.start) {
      reader.index = reader.index + 1
      reader.count = 0L
    } else {
      break
    }
  }
  if reader.index >= n {
    return -1
  }
  let interval = reader.intervals[reader.index]
  if interval.has_start && us < interval.start {
    return 0
  }
  reader.count = reader.count + 1L
  if interval.has_end && interval.frames && reader.count >= interval.end {
    reader.index = reader.index + 1
    reader.count = 0L
  }
  1
}

///|
/// A packet's `data_hash` value, "" without `-show_data_hash`.
fn ffprobe_packet_hash(pkt : MediaPacket, algo : String) -> String {
  if algo == "" {
    return ""
  }
  match ffprobe_data_hash(algo, pkt.data) {
    Ok(value) => value
    Err(_) => ""
  }
}
