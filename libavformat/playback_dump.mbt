///|
/// Packet dumping for the CLI's `dump-packets` command (proposal
/// deliverable ②): one JSON object per packet, ffprobe `-show_packets`
/// style - `stream_index`, `pts` (the container's own timebase, converted to
/// milliseconds like ffprobe's default `pts_time`), `size` and `flags`
/// (`K` for keyframe, `-` otherwise). `MediaFile::dump_packets_json`
/// renders the whole file as newline-delimited JSON; the command streams
/// them line by line.
///
/// The timebase conversion is per container, matching what each demuxer
/// reports: MP4 tracks carry `mdhd` timescales, Matroska packets carry
/// nanosecond-scaled timecodes, Ogg Opus granules are 48 kHz samples, and
/// WAV's packetiser emits sample counts at the file rate.

///|
/// One stream's timebase as (ticks_per_second, tick_offset); `None` when the
/// container declares no usable timestamps for that stream. All four
/// adapters already emit packet `pts` on FFmpeg's presentation timeline
/// (the Ogg demuxer folds granule walk-back and pre-skip in), so the offset
/// is zero everywhere today - it stays in the signature for containers
/// that need a shift (e.g. MP4 edit lists applied at the demux layer).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn MediaFile::stream_timebase(
  self : MediaFile,
  index : Int32,
) -> (Double, Double)? {
  match self.source {
    Concat(demux) => Some((demux.rates[index.to_int()], 0.0))
    Mov(movie, _) => {
      let track = movie.tracks[index]
      if track.timescale > 0U {
        Some((track.timescale.to_double(), 0.0))
      } else {
        None
      }
    }
    RawH264(_) => Some((1200000.0, 0.0))
    RawMpegVideo(_) => None
    Mkv(mh) => Some((1.0e9 / mh.time_scale.to_double(), 0.0))
    OggOpus(_) => Some((48000.0, 0.0))
    OggVorbis(demux) => Some((demux.sample_rate.to_double(), 0.0))
    OggFlac(demux) => Some((demux.sample_rate.to_double(), 0.0))
    OggSpeex(demux) => Some((demux.rate.to_double(), 0.0))
    OggTheora(demux) =>
      if demux.fps_num > 0 && demux.fps_den > 0 {
        Some((demux.fps_num.to_double() / demux.fps_den.to_double(), 0.0))
      } else {
        None
      }
    OggAv(demux) =>
      if index == demux.video_index {
        let theora = demux.theora
        if theora.fps_num > 0 && theora.fps_den > 0 {
          Some((theora.fps_num.to_double() / theora.fps_den.to_double(), 0.0))
        } else {
          None
        }
      } else if index == demux.audio_index {
        match demux.audio {
          PlaybackOggOpus(_) => Some((48000.0, 0.0))
          PlaybackOggVorbis(d) => Some((d.sample_rate.to_double(), 0.0))
          PlaybackOggFlac(d) => Some((d.sample_rate.to_double(), 0.0))
          PlaybackOggSpeex(d) => Some((d.rate.to_double(), 0.0))
        }
      } else {
        None
      }
    AsfAudio(_) | FlvAudio(_, _) | Flv(_) | SmjpegAudio(_, _, _) =>
      Some((1000.0, 0.0))
    MpegPs(_, _) => Some((90000.0, 0.0))
    Avi(demux, _) => {
      guard demux.tracks.get(index) is Some(track) &&
        track.scale > 0U &&
        track.rate > 0U else {
        return None
      }
      Some((track.rate.to_double() / track.scale.to_double(), 0.0))
    }
    RealMediaAudio(_) => Some((1000.0, 0.0))
    RawAdts(_, _, _) => Some((self.streams[index].sample_rate.to_double(), 0.0))
    LoasAac(_, sample_rate, _) => Some((sample_rate.to_double(), 0.0))
    RawDts({ sample_rate, .. }, _)
    | RawSpdif({ sample_rate, .. }, _)
    | RawMpegAudio({ sample_rate, .. }, _, _, _)
    | NativeFlac({ sample_rate, .. }, _)
    | RawGsm({ sample_rate, .. }, _)
    | RawTelephony({ sample_rate, .. }, _, _)
    | WestwoodAud({ sample_rate, .. }, _)
    | RawSbc({ sample_rate, .. }, _)
    | VivoAudio({ track: { sample_rate, .. }, .. }, _)
    | RawAdx({ sample_rate, .. }, _)
    | RetroAudio({ sample_rate, .. }, _)
    | ProPinball({ sample_rate, .. }, _)
    | RawQoa({ sample_rate, .. }, _)
    | DsdAudio({ sample_rate, .. }, _)
    | RawAc3({ sample_rate, .. }, _)
    | Amr({ sample_rate, .. }, _) => Some((sample_rate.to_double(), 0.0))
    AiffAudio({ format: { sample_rate, .. }, .. }, _)
    | AuAudio({ format: { sample_rate, .. }, .. }, _)
    | CafAudio({ format: { sample_rate, .. }, .. }, _) =>
      Some((sample_rate.to_double(), 0.0))
    RawTak(track, _) => Some((track.info.sample_rate.to_double(), 0.0))
    RawTta(track, _) => Some((track.header.sample_rate.to_double(), 0.0))
    ApeAudio(demux) => Some((demux.sample_rate.to_double(), 0.0))
    Wv(demux, _) => Some((demux.sample_rate.to_double(), 0.0))
    Nut(demux, _) => {
      guard demux.streams.get(index) is Some(st) &&
        st.time_base_num > 0 &&
        st.time_base_den > 0 else {
        return None
      }
      Some((st.time_base_den.to_double() / st.time_base_num.to_double(), 0.0))
    }
    RawMlp(demux, _) => Some((demux.sample_rate.to_double(), 0.0))
    RawShorten(demux, _) => Some((demux.sample_rate.to_double(), 0.0))
    Xwma(demux, _) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Oma(demux, _) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    RawAea(_, _) => Some((44100.0, 0.0))
    Brstm(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Fsb(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Msf(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Vag(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Dtshd(demux, _) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Swf(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Sds(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Mxf(demux, _) => {
      guard demux.streams.get(index) is Some(stream) &&
        stream.time_base_num > 0 &&
        stream.time_base_den > 0 else {
        return None
      }
      Some(
        (stream.time_base_den.to_double() / stream.time_base_num.to_double(), 0.0),
      )
    }
    Ivf(demux) =>
      Some((demux.time_base_den.to_double() / demux.time_base_num.to_double(), 0.0))
    Gxf(demux) =>
      if demux.time_base_num > 0 && demux.time_base_den > 0 {
        Some(
          (
            demux.time_base_den.to_double() / demux.time_base_num.to_double(),
            0.0,
          ),
        )
      } else {
        None
      }
    Lxf(demux) =>
      if index == 1 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else if demux.video_tb_num > 0 && demux.video_tb_den > 0 {
        Some(
          (demux.video_tb_den.to_double() / demux.video_tb_num.to_double(), 0.0),
        )
      } else {
        None
      }
    Genh(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Aix(demux) =>
      match demux.streams.get(index) {
        Some(st) if st.sample_rate > 0 =>
          Some((st.sample_rate.to_double(), 0.0))
        _ => None
      }
    PsxContainer(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Aax(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double() / 32.0, 0.0))
      } else {
        None
      }
    Scd(demux) =>
      match demux.tracks.get(index) {
        Some(t) if t.sample_rate > 0 => Some((t.sample_rate.to_double(), 0.0))
        _ => None
      }
    Thp(demux) =>
      match demux.streams.get(index) {
        Some(st) if st.media_type == Audio && st.sample_rate > 0 =>
          Some((st.sample_rate.to_double(), 0.0))
        Some(_) if demux.fps > 0.0 => Some((demux.fps, 0.0))
        _ => None
      }
    ThpAudio(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    SimpleAudio(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Aa(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Nuv(demux) =>
      match demux.streams.get(index) {
        Some(st) if st.media_type == Audio &&
          st.codec == "mp3" &&
          st.sample_rate > 0 => Some((st.sample_rate.to_double(), 0.0))
        Some(_) => Some((1000.0, 0.0))
        None => None
      }
    Mv(demux) =>
      match demux.streams.get(index) {
        Some(st) if st.media_type == Audio && st.sample_rate > 0 =>
          Some((st.sample_rate.to_double(), 0.0))
        Some(_) => Some((15.0, 0.0))
        None => None
      }
    WsVqa(demux) =>
      match demux.streams.get(index) {
        Some(st) if st.media_type == Audio && st.sample_rate > 0 =>
          Some((st.sample_rate.to_double(), 0.0))
        Some(_) if demux.fps > 0 => Some((demux.fps.to_double(), 0.0))
        _ => None
      }
    Siff(demux) =>
      match demux.streams.get(index) {
        Some(st) if st.media_type == Audio && st.sample_rate > 0 =>
          Some((st.sample_rate.to_double(), 0.0))
        Some(_) => Some((12.0, 0.0))
        None => None
      }
    ConsoleAudio(demux) =>
      if demux.sample_rate > 0 {
        Some((demux.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    MusepackAudio(demux) => Some((demux.sample_rate.to_double() / 1152.0, 0.0))
    Musepack8Audio(demux) =>
      Some(
        (
          demux.sample_rate.to_double() /
          (1152 * demux.frames_per_packet).to_double(),
          0.0,
        ),
      )
    StillImage(_) | Ico(_) => None
    ImageSeq(_, _) => Some((25.0, 0.0))
    TextSubs(_) => Some((1000.0, 0.0))
    RawVideo(_, _, _, num, den, _) => Some((num.to_double() / den.to_double(), 0.0))
    GifPackets(_, _, _) => Some((100.0, 0.0))
    Wav(demux, _) =>
      if demux.format.sample_rate > 0 {
        Some((demux.format.sample_rate.to_double(), 0.0))
      } else {
        None
      }
    Ts(_, _) => Some((90000.0, 0.0))
  }
}

///|
/// Dump every packet as one JSON object per line (`packet` entries like
/// ffprobe's `-show_packets -of json` flattened to JSONL). Streams may be
/// filtered (`stream` = -1 for all) and the walk capped (`limit` = -1 for
/// everything; only emitted lines count toward it). The returned string
/// ends with a newline per emitted line.
pub fn MediaFile::dump_packets_json(
  self : MediaFile,
  stream~ : Int32 = -1,
  limit~ : Int32 = -1,
) -> String raise MediaError {
  let out = StringBuilder()
  let timebases : Array[(Double, Double)?] = []
  for i = 0; i < self.streams().length(); i = i + 1 {
    timebases.push(self.stream_timebase(i))
  }
  let mut emitted = 0
  while true {
    if limit >= 0 && emitted >= limit {
      break
    }
    let p = match self.next_packet_tolerant() {
      Ok(Some(pkt)) => pkt
      // ffprobe prints the packets a demuxer delivered before it failed
      // and exits 0, so the walk ends at the error instead of raising it.
      Ok(None) | Err(_) => break
    }
    if stream >= 0 && p.stream_index != stream {
      continue
    }
    let pts_ms = match timebases[p.stream_index] {
      Some((tps, off)) => {
        let ms = (p.pts.to_double() + off) * 1000.0 / tps
        // NaN (or absurd magnitudes from broken timestamps) render as null,
        // like ffprobe prints "N/A".
        if ms == ms && ms.abs() < 1.0e15 {
          ms.to_string()
        } else {
          "null"
        }
      }
      None => "null"
    }
    let flag = if p.keyframe { "K" } else { "-" }
    let size = if self.source is Ts(_, _) &&
      self.streams[p.stream_index].codec_id == "opus" &&
      ts_opus_control(p.data[:]) is Ok(control) {
      control.payload_end - control.payload_start
    } else {
      p.data.length()
    }
    out.write_string(
      "{\"stream_index\": \{p.stream_index}, \"pts_ms\": \{pts_ms}, \"size\": \{size}, \"flags\": \"\{flag}\"}\n",
    )
    emitted = emitted + 1
  }
  out.to_string()
}

///|
/// Render the `decode-audio` result as one JSON summary object (the PCM
/// itself goes to the WAV the command writes; this is what prints on
/// stdout): stream parameters, decoded length and duration.
pub fn DecodedAudio::summary_json(self : DecodedAudio) -> String {
  let dur = match self.duration_seconds {
    Some(v) => v.to_string()
    None => "null"
  }
  let nb = if self.samples.length() > 0 { self.samples[0].length() } else { 0 }
  let real_dur = if self.sample_rate > 0 {
    (nb.to_double() / self.sample_rate.to_double()).to_string()
  } else {
    "null"
  }
  let read_error = if self.read_error == "" {
    "null"
  } else {
    "\"" + probe_json_escape_for_test(self.read_error) + "\""
  }
  "{\n  \"codec_name\": \"\{self.codec_id}\",\n  \"sample_rate\": \{self.sample_rate},\n  \"channels\": \{self.channels},\n  \"format_name\": \"\{self.format_name}\",\n  \"samples_per_channel\": \{nb},\n  \"container_duration\": \{dur},\n  \"decoded_duration\": \{real_dur},\n  \"read_error\": \{read_error}\n}"
}
