///|
/// MPEG-TS adapter for the unified playback API: builds on the ported
/// `av_mpegts_open` demuxer (PES-level packets, 90 kHz timestamps). Video
/// payloads are Annex B NAL streams. ADTS, LATM, Dolby and MPEG audio
/// are indexed across PES boundaries.

///|
pub struct TsAudioPes {
  packets : Array[MediaPacket]
  mut end_pts : Int64
}

///|
/// Build the 2-byte AudioSpecificConfig from an ADTS header's raw fields:
/// 5-bit audio object type, 4-bit sampling frequency index, 4-bit channel
/// configuration, then the three zero GASpecificConfig bits.
pub fn ts_adts_to_asc(
  object_type : Int32,
  sampling_index : Int32,
  chan_config : Int32,
) -> Bytes {
  let v = ((object_type & 0x1F) << 11) |
    ((sampling_index & 0xF) << 7) |
    ((chan_config & 0xF) << 3)
  Bytes::from_array([(v >> 8).to_byte(), (v & 0xFF).to_byte()])
}

///|
/// True when an Annex B access unit holds an IDR slice (nal_unit_type 5) -
/// what the C's h264 parser turns into AV_PKT_FLAG_KEY, since the TS layer
/// itself does not mark keyframes. Every NAL is inspected: an IDR normally
/// follows an AUD, SPS, PPS or SEI inside the PES. (The parser also keys on
/// recovery-point SEIs, which open-GOP streams rely on; that case is not
/// covered here.)
fn ts_h264_is_idr(payload : Bytes) -> Bool {
  let n = payload.length()
  let mut i = 0
  while i + 3 < n {
    if payload[i].to_int() == 0 &&
      payload[i + 1].to_int() == 0 &&
      payload[i + 2].to_int() == 1 {
      if (payload[i + 3].to_int() & 0x1F) == 5 {
        return true
      }
      i = i + 3
    } else {
      i = i + 1
    }
  }
  false
}

///|
/// Read video dimensions from the first PES. TS has no codec configuration
/// box, so H.264/HEVC parameter sets and VP9/AV1 uncompressed headers are the
/// source of truth, just as FFmpeg's parser sees them.
fn ts_video_parameters(
  codec : String,
  payload : Bytes,
) -> (Bytes?, Int32, Int32) {
  match codec {
    "h264" => {
      let ps = @libavcodec.new_h264_param_sets()
      let _ = @libavcodec.ff_h264_decode_extradata(payload, ps)
      for sps in ps.sps_list {
        match sps {
          Some(s) =>
            return (
              Some(payload),
              16 * s.mb_width -
              (s.crop_left + s.crop_right) *
              (if s.chroma_format_idc == 1 { 2 } else { 1 }),
              16 * s.mb_height * (2 - s.frame_mbs_only_flag) -
              (s.crop_top + s.crop_bottom) *
              (if s.chroma_format_idc == 1 { 2 } else { 1 }),
            )
          None => ()
        }
      }
      (Some(payload), 0, 0)
    }
    "hevc" => {
      let ps = @libavcodec.new_hevc_param_sets()
      let _ = @libavcodec.ff_hevc_decode_extradata(payload, ps, true)
      for sps in ps.sps_list {
        match sps {
          Some(s) => return (Some(payload), s.width, s.height)
          None => ()
        }
      }
      (Some(payload), 0, 0)
    }
    "vp9" =>
      match @libavcodec.vp9_parse_frame_header(payload) {
        Ok(h) => (None, h.width, h.height)
        Err(_) => (None, 0, 0)
      }
    "av1" =>
      match @libavcodec.av1_parse_sequence_header(payload) {
        Ok(seq) => (None, seq.width, seq.height)
        Err(_) => (None, 0, 0)
      }
    "mpeg1video" | "mpeg2video" =>
      match @mpeg12.sequence_dimensions(payload) {
        Some((width, height, _)) => (None, width, height)
        None => (None, 0, 0)
      }
    _ => (None, 0, 0)
  }
}

///|
/// Reassemble only MPEG-1/2 video PES payloads for the playback packet table.
/// Other tracks retain their PES packets and their relative order.
fn playback_ts_frame_mpegvideo(demux : TsDemux) -> TsDemux {
  let tracks : Map[Int32, Array[(Int32, Bytes)]] = Map([])
  for i, packet in demux.packets {
    if mpegvideo_is_codec(demux.streams[packet.stream_index].codec) &&
      !packet.payload.is_empty() {
      match tracks.get(packet.stream_index) {
        Some(chunks) => chunks.push((i, packet.payload))
        None => tracks[packet.stream_index] = [(i, packet.payload)]
      }
    }
  }
  if tracks.is_empty() {
    return demux
  }
  let frames = mpegvideo_reframe_tracks(tracks)
  let packets = []
  for i, packet in demux.packets {
    if !tracks.contains(packet.stream_index) {
      packets.push(packet)
    } else if frames.get(i) is Some(pictures) {
      for j, picture in pictures {
        let (payload, is_keyframe) = picture
        packets.push({
          ..packet,
          payload,
          is_keyframe,
          pts: if j == 0 { packet.pts } else { ts_nopts },
          dts: if j == 0 { packet.dts } else { ts_nopts },
        })
      }
    }
  }
  { ..demux, packets }
}

///|
/// Open the TS demuxer and build the stream table and playback packet index.
fn playback_ts_build(data : Bytes) -> MediaFile raise MediaError {
  let demux = match av_mpegts_open(data) {
    Ok(v) => playback_ts_frame_mpegvideo(v)
    Err(e) => raise DemuxError(e)
  }
  let streams : Array[StreamInfo] = []
  let audio_frames : Map[Int32, TsAudioPes] = Map([])
  for i = 0; i < demux.streams.length(); i = i + 1 {
    let t = demux.streams[i]
    let mut mt = if t.codec_type == "video" {
      MediaType::Video
    } else if t.codec_type == "audio" {
      MediaType::Audio
    } else {
      MediaType::Subtitle
    }
    let mut rate = 0
    let mut ch = 0
    let mut extradata : Bytes? = None
    let mut width = 0
    let mut height = 0
    let mut codec = t.codec
    if mt == MediaType::Video {
      for p in demux.packets {
        if p.stream_index == i {
          let (extra, w, h) = ts_video_parameters(t.codec, p.payload)
          extradata = extra
          width = w
          height = h
          break
        }
      }
    }
    if t.codec == "pcm_bluray" || t.codec == "s302m" {
      for p in demux.packets {
        if p.stream_index == i &&
          ts_pcm_packet_params(t.codec, p.payload)
          is Some((sample_rate, channels, _)) {
          rate = sample_rate
          ch = channels
          break
        }
      }
    }
    if t.codec == "aac" {
      let (asc, sample_rate, channels) = playback_ts_index_adts(
        demux, i, audio_frames,
      )
      rate = sample_rate
      ch = channels
      extradata = Some(asc)
    } else if t.codec == "aac_latm" {
      let (config, asc) = playback_ts_index_latm(demux, i, audio_frames)
      rate = config.sample_rate
      ch = config.channels
      extradata = Some(asc)
    } else if t.codec == "opus" &&
      t.opus_channel_config is Some(code) &&
      ts_opus_head(code) is Some(head) {
      playback_ts_index_opus(demux, i, head, audio_frames)
      rate = 48000
      ch = head[9].to_int()
      extradata = Some(head)
    } else if ts_uses_audio_index(t.codec) {
      let track = playback_ts_index_raw_audio(demux, i, audio_frames, t.codec)
      rate = track.sample_rate
      ch = track.channels
      codec = track.codec
    } else if t.codec == "truehd" &&
      playback_ts_index_truehd(demux, i, audio_frames)
      is Some((sample_rate, channels)) {
      rate = sample_rate
      ch = channels
    } else if (t.codec == "dts" || (t.codec == "" && t.stream_type == 0x82)) &&
      playback_ts_index_dts(demux, i, audio_frames) is Some(track) {
      // FFmpeg also writes type 0x82 in plain TS without HDMV registration.
      // Require actual core frames before interpreting the private type.
      mt = MediaType::Audio
      codec = "dts"
      rate = track.sample_rate
      ch = track.channels
    }
    streams.push({
      index: i,
      media_type: mt,
      codec_id: codec,
      sample_rate: rate,
      channels: ch,
      width,
      height,
      extradata,
    })
  }
  {
    format_name: "mpegts",
    streams,
    source: Ts(demux, audio_frames),
    cursor: [0],
  }
}

///|
/// Parameters carried in a PCM PES rather than in its PMT descriptor.
fn ts_pcm_packet_params(
  codec : String,
  payload : Bytes,
) -> (Int32, Int32, Int32)? {
  match codec {
    "pcm_bluray" =>
      match @libavcodec.parse_bluray_lpcm_header(payload) {
        Ok(h) if h.payload_bytes == payload.length() - 4 =>
          Some((h.sample_rate, h.channels, h.samples))
        _ => None
      }
    "s302m" =>
      match @libavcodec.parse_s302m_header(payload) {
        Ok(h) => Some((h.sample_rate, h.channels, h.samples))
        Err(_) => None
      }
    _ => None
  }
}

///|
/// TS packet walk: emit indexed audio frames and video packets.
fn MediaFile::playback_ts_next(
  self : MediaFile,
  demux : TsDemux,
  audio_frames : Map[Int32, TsAudioPes],
) -> MediaPacket? raise MediaError {
  // cursor[1]: the next indexed audio frame completed by the current PES.
  // cursor[2]: the video PES currently held back. The C's h264 parser only
  // completes an access unit when the next one's start code is seen, so
  // PES i surfaces when PES i+1 arrives (and the last at end of stream).
  if self.cursor.length() < 2 {
    self.cursor.push(0)
  }
  if self.cursor.length() < 3 {
    self.cursor.push(-1)
  }
  let held = self.cursor[2]
  if self.cursor[0] >= demux.packets.length() && held >= 0 {
    let out = ts_video_packet(self, demux, held)
    self.cursor[2] = -1
    return out
  }
  while self.cursor[0] < demux.packets.length() {
    let p = demux.packets[self.cursor[0]]
    let current = self.cursor[0]
    self.cursor[0] = self.cursor[0] + 1
    let info = self.streams[p.stream_index]
    if ts_stream_uses_audio_index(info) {
      let idx = self.cursor[1]
      if audio_frames.get(current) is Some(pes) && idx < pes.packets.length() {
        self.cursor[0] = current
        self.cursor[1] = idx + 1
        return Some(pes.packets[idx])
      }
      self.cursor[1] = 0
      continue
    }
    if info.media_type == MediaType::Video {
      // Hold this PES; emit the one it completes. Read the slot afresh:
      // several video PES can pass within one call.
      let prev = self.cursor[2]
      self.cursor[2] = current
      if prev >= 0 {
        return ts_video_packet(self, demux, prev)
      }
      continue
    }
    let pts = if p.pts != ts_nopts {
      p.pts
    } else if p.dts != ts_nopts {
      p.dts
    } else {
      0
    }
    return Some({
      stream_index: p.stream_index,
      data: p.payload,
      pts,
      keyframe: info.codec_id == "pcm_bluray" || info.codec_id == "s302m",
    })
  }
  let last = self.cursor[2]
  if last >= 0 {
    self.cursor[2] = -1
    return ts_video_packet(self, demux, last)
  }
  None
}

///|
/// HEVC IRAP NAL types (BLA, IDR and CRA) are random-access points.
fn ts_hevc_is_irap(payload : Bytes) -> Bool {
  match @libavcodec.ff_hevc5_packet_split_annexb(payload) {
    Ok(packet) => {
      for nal in packet.nals {
        if nal.nal_type >= 16 && nal.nal_type <= 23 {
          return true
        }
      }
      false
    }
    Err(_) => false
  }
}

///|
/// Build the video packet for a held PES: codec-aware keyframe detection and
/// PES PTS (or DTS).
fn ts_video_packet(
  media : MediaFile,
  demux : TsDemux,
  index : Int32,
) -> MediaPacket? raise MediaError {
  // `av_read_frame` never hands back a stale index; a held PES that no
  // longer exists means the caller's cursor and the packet table have
  // drifted apart, which is a demuxer bug rather than an empty result.
  guard index >= 0 && index < demux.packets.length() else {
    raise DemuxError(
      "ts: held packet index \{index} outside 0..\{demux.packets.length()}",
    )
  }
  let p = demux.packets[index]
  let codec = media.streams[p.stream_index].codec_id
  let keyframe = match codec {
    "mpeg1video" | "mpeg2video" => p.is_keyframe
    "h264" => ts_h264_is_idr(p.payload)
    "hevc" => ts_hevc_is_irap(p.payload)
    "vp9" =>
      match @libavcodec.vp9_parse_frame_header(p.payload) {
        Ok(h) => h.keyframe
        Err(_) => false
      }
    "av1" =>
      match @libavcodec.av1_parse_sequence_header(p.payload) {
        Ok(seq) =>
          match @libavcodec.av1_parse_frame_header(p.payload, seq) {
            Ok(h) => h.frame_type == @libavcodec.av1_frame_key
            Err(_) => false
          }
        Err(_) => false
      }
    _ => false
  }
  let pts = if p.pts != ts_nopts {
    p.pts
  } else if p.dts != ts_nopts {
    p.dts
  } else if mpegvideo_is_codec(codec) {
    ts_nopts
  } else {
    0
  }
  Some({ stream_index: p.stream_index, data: p.payload, pts, keyframe, })
}
