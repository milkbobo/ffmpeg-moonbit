///|
/// MPEG-TS to FLV stream-copy remux: one H.264/HEVC video track plus
/// optional one AAC, MP3 or Opus audio track. In-band H.264/HEVC parameter
/// sets become the avcC/hvcC sequence header and Annex B access units are
/// converted to the length-prefixed layout; AAC ADTS frames are stripped
/// and carry the AudioSpecificConfig derived from the ADTS header, while
/// Opus DVB access units lose their control headers and carry an OpusHead. B-frame
/// PTS/DTS and the FLV composition time are preserved; the TS lead-in is
/// removed.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn ts_flv_be32_at(data : Bytes, pos : Int32) -> UInt32 {
  if pos + 4 > data.length() {
    return 0U
  }
  (data[pos].to_uint() << 24) |
  (data[pos + 1].to_uint() << 16) |
  (data[pos + 2].to_uint() << 8) |
  data[pos + 3].to_uint()
}

///|
/// Stream-copy an MPEG-TS file with one H.264/HEVC video track and optional
/// one AAC/MP3 audio track into FLV.
pub fn av_mpegts_to_flv(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for i, stream in source.streams {
    if stream.codec_type == "video" {
      if vi >= 0 {
        return Err("remux: MPEG-TS supports only one video track")
      }
      vi = i
    } else if stream.codec_type == "audio" {
      if ai >= 0 {
        return Err("remux: MPEG-TS supports only one audio track")
      }
      ai = i
    } else {
      return Err("remux: MPEG-TS supports only video and audio streams")
    }
  }
  let video_packets : Array[TsPacket] = []
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if vi >= 0 && packet.stream_index == vi {
      video_packets.push(packet)
    } else if ai >= 0 && packet.stream_index == ai {
      audio_packets.push(packet)
    }
  }
  if vi < 0 {
    if ai < 0 {
      return Err("remux: MPEG-TS has no audio or video track")
    }
    if audio_packets.length() == 0 {
      return Err("remux: MPEG-TS audio track has no packets")
    }
    return ts_flv_audio_only(source.streams[ai], audio_packets)
  }
  let video_codec = match source.streams[vi].codec {
    "h264" => "h264"
    "hevc" => "hevc"
    other =>
      return Err(
        "remux: FLV supports only H.264 and HEVC video, found \{other}",
      )
  }
  if video_packets.length() == 0 {
    return Err("remux: MPEG-TS video track has no packets")
  }
  let sps_list : Array[Bytes] = []
  let pps_list : Array[Bytes] = []
  let vps_list : Array[Bytes] = []
  for packet in video_packets {
    for nal in ts_mkv_annexb_nals(packet.payload) {
      let t = ts_mkv_nal_type(video_codec, nal)
      if video_codec == "h264" {
        if t == 7 && !sps_list.contains(nal) {
          sps_list.push(nal)
        } else if t == 8 && !pps_list.contains(nal) {
          pps_list.push(nal)
        }
      } else if t == 32 && !vps_list.contains(nal) {
        vps_list.push(nal)
      } else if t == 33 && !sps_list.contains(nal) {
        sps_list.push(nal)
      } else if t == 34 && !pps_list.contains(nal) {
        pps_list.push(nal)
      }
    }
  }
  if sps_list.length() == 0 || pps_list.length() == 0 {
    return Err("remux: MPEG-TS video has no parameter sets")
  }
  let config = if video_codec == "h264" {
    if sps_list[0].length() < 4 {
      return Err("remux: invalid MPEG-TS H.264 SPS")
    }
    ts_mkv_build_avcc(sps_list, pps_list)
  } else {
    if vps_list.length() == 0 {
      return Err("remux: MPEG-TS HEVC video has no VPS")
    }
    match ts_mkv_build_hvcc(vps_list, sps_list, pps_list) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  let params = codec_parameters_from_extradata(
    video_codec,
    Some(config),
    0,
    0,
    0,
    0,
  )
  let width = params.width
  let height = params.height
  if width <= 0 || height <= 0 {
    return Err("remux: MPEG-TS video track has no dimensions")
  }
  let (fps_num, fps_den) = if params.fps_num > 0 && params.fps_den > 0 {
    (params.fps_num, params.fps_den)
  } else {
    (0, 1)
  }
  let fallback_duration = if fps_num > 0 && fps_den > 0 {
    let d = @libavutil.av_rescale(
      fps_den.to_int64(),
      1000L,
      fps_num.to_int64(),
    )
    if d > 0L && d <= 2147483647L {
      d.to_int()
    } else {
      40
    }
  } else {
    40
  }
  let mut sample_rate = 0
  let mut channels = 0
  let mut aac_asc : Bytes = b""
  let mut opus_head : Bytes = b""
  let mut audio_codec = "aac"
  let mut mp3_rate = 0
  let mut opus_plan : TsOpusRemuxPlan? = None
  if ai >= 0 {
    if audio_packets.length() == 0 {
      return Err("remux: MPEG-TS audio track has no packets")
    }
    match source.streams[ai].codec {
      "aac" => {
        let payload = audio_packets[0].payload
        if payload.length() < 7 ||
          payload[0].to_int() != 0xFF ||
          (payload[1].to_int() & 0xF6) != 0xF0 {
          return Err("remux: MPEG-TS AAC payload is not ADTS")
        }
        let object_type = ((payload[2].to_int() >> 6) & 3) + 1
        let sampling_index = (payload[2].to_int() >> 2) & 0xF
        let chan_config = ((payload[2].to_int() & 1) << 2) |
          (payload[3].to_int() >> 6)
        let rate = ts_mkv_adts_rate(sampling_index)
        if rate <= 0 || chan_config < 1 || chan_config > 7 {
          return Err("remux: invalid MPEG-TS AAC ADTS header")
        }
        let asc = ts_adts_to_asc(object_type, sampling_index, chan_config)
        let cfg = match @patented_format_decode.aac_container_config(asc) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid MPEG-TS AAC AudioSpecificConfig")
        }
        sample_rate = if cfg.sample_rate > 0 { cfg.sample_rate } else { rate }
        channels = if cfg.channels > 0 { cfg.channels } else { chan_config }
        if channels < 1 || channels > 2 {
          return Err("remux: FLV audio supports only mono or stereo audio")
        }
        aac_asc = asc
        audio_codec = "aac"
      }
      "mp3" => {
        let word = ts_flv_be32_at(audio_packets[0].payload, 0)
        if !@libavcodec.ff_mpa_check_header(word) {
          return Err("remux: invalid MPEG-TS MP3 frame")
        }
        let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
        }
        if hdr.layer != 3 {
          return Err("remux: MPEG-TS MPEG-audio track is not Layer III")
        }
        mp3_rate = hdr.sample_rate
        let mp3_channels = hdr.nb_channels
        if mp3_rate <= 0 || mp3_channels < 1 || mp3_channels > 2 {
          return Err("remux: FLV audio supports only mono or stereo audio")
        }
        sample_rate = mp3_rate
        channels = mp3_channels
        audio_codec = "mp3"
      }
      "opus" => {
        let plan = match ts_opus_remux_plan(source.streams[ai], audio_packets) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        audio_codec = "opus"
        sample_rate = 48000
        channels = plan.channels
        opus_head = plan.head
        opus_plan = Some(plan)
      }
      other =>
        return Err(
          "remux: FLV supports only AAC, MP3 and Opus audio from MPEG-TS, found \{other}",
        )
    }
  }
  let mut origin = 9223372036854775807L
  for packet in video_packets {
    let d = if packet.dts != ts_nopts {
      packet.dts
    } else {
      packet.pts
    }
    if d != ts_nopts && d < origin {
      origin = d
    }
    if packet.pts != ts_nopts && packet.pts < origin {
      origin = packet.pts
    }
  }
  for packet in audio_packets {
    if packet.pts != ts_nopts && packet.pts < origin {
      origin = packet.pts
    }
  }
  if origin == 9223372036854775807L {
    origin = 0L
  }
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  let v_dts : Array[Int64] = []
  for packet in video_packets {
    if packet.dts != ts_nopts {
      v_dts.push(packet.dts)
    } else if packet.pts != ts_nopts {
      v_dts.push(packet.pts)
    } else {
      v_dts.push(origin)
    }
  }
  let mut last_gap = fallback_duration
  for i, packet in video_packets {
    let nals = ts_mkv_annexb_nals(packet.payload)
    let body : Array[Byte] = []
    for nal in nals {
      let t = ts_mkv_nal_type(video_codec, nal)
      let keep = if video_codec == "h264" {
        t != 7 && t != 8
      } else {
        t != 32 && t != 33 && t != 34
      }
      if keep {
        let len = nal.length()
        body.push(((len >> 24) & 0xFF).to_byte())
        body.push(((len >> 16) & 0xFF).to_byte())
        body.push(((len >> 8) & 0xFF).to_byte())
        body.push((len & 0xFF).to_byte())
        for b in nal {
          body.push(b)
        }
      }
    }
    if body.length() == 0 {
      continue
    }
    let dts = v_dts[i]
    let pts = if packet.pts != ts_nopts { packet.pts } else { dts }
    let dts_ms = @libavutil.av_rescale(dts - origin, 1000L, 90000L)
    let pts_ms = @libavutil.av_rescale(pts - origin, 1000L, 90000L)
    let duration_ms = if i + 1 < video_packets.length() {
      let gap = @libavutil.av_rescale(
        v_dts[i + 1] - dts,
        1000L,
        90000L,
      )
      if gap > 0L && gap <= 2147483647L {
        gap.to_int()
      } else {
        fallback_duration
      }
    } else {
      last_gap
    }
    if i + 1 < video_packets.length() {
      last_gap = duration_ms
    }
    let cts = pts_ms - dts_ms
    if dts_ms < 0L ||
      dts_ms > 0x7fffffffL ||
      cts < -8388608L ||
      cts > 8388607L {
      return Err("remux: MPEG-TS video timestamp exceeds the FLV range")
    }
    events.push({
      time_ms: dts_ms,
      pts_ms,
      duration_ms,
      keyframe: ts_video_keyframe(video_codec, packet.payload),
      data: Bytes::from_array(body),
      is_video: true,
      order,
    })
    order += 1
  }
  if ai >= 0 {
    if audio_codec == "aac" {
      let cfg = match @patented_format_decode.aac_container_config(aac_asc) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid MPEG-TS AAC AudioSpecificConfig")
      }
      let frame_samples = if cfg.frame_length > 0 {
        cfg.frame_length
      } else {
        1024
      }
      let frame_ms = @libavutil.av_rescale(
        frame_samples.to_int64(),
        1000L,
        sample_rate.to_int64(),
      )
      let frame_ms = if frame_ms > 0L && frame_ms <= 2147483647L {
        frame_ms.to_int()
      } else {
        1
      }
      for packet in audio_packets {
        let base_pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        let units = match remux_ts_aac_units(packet.payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for i, unit in units {
          let unit_pts = base_pts +
            @libavutil.av_rescale(
              i.to_int64() * frame_samples.to_int64(),
              90000L,
              sample_rate.to_int64(),
            )
          let time_ms = @libavutil.av_rescale(
            unit_pts - origin,
            1000L,
            90000L,
          )
          if time_ms < 0L || time_ms > 0x7fffffffL {
            return Err("remux: MPEG-TS audio timestamp exceeds the FLV range")
          }
          events.push({
            time_ms,
            pts_ms: time_ms,
            duration_ms: frame_ms,
            keyframe: true,
            data: unit,
            is_video: false,
            order,
          })
          order += 1
        }
      }
    } else if audio_codec == "opus" {
      match opus_plan {
        Some(plan) => {
          for i, packet in audio_packets {
            let base_pts = if packet.pts != ts_nopts {
              packet.pts
            } else {
              origin
            }
            let time_ms = @libavutil.av_rescale(
              base_pts - origin,
              1000L,
              90000L,
            )
            let duration_ms = @libavutil.av_rescale(
              plan.samples[i].to_int64(),
              1000L,
              48000L,
            )
            let duration_ms = if duration_ms > 0L &&
              duration_ms <= 2147483647L {
              duration_ms.to_int()
            } else {
              1
            }
            if time_ms < 0L || time_ms > 0x7fffffffL {
              return Err("remux: MPEG-TS audio timestamp exceeds the FLV range")
            }
            events.push({
              time_ms,
              pts_ms: time_ms,
              duration_ms,
              keyframe: true,
              data: plan.packets[i],
              is_video: false,
              order,
            })
            order += 1
          }
        }
        None => return Err("remux: MPEG-TS Opus plan is missing")
      }
    } else {
      for packet in audio_packets {
        let payload = packet.payload
        let mut pos = 0
        let mut samples_seen = 0L
        let base_pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        while pos < payload.length() {
          let word = ts_flv_be32_at(payload, pos)
          if !@libavcodec.ff_mpa_check_header(word) {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
            Ok(v) => v
            Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
          }
          if hdr.layer != 3 || hdr.frame_size <= 0 ||
            pos + hdr.frame_size > payload.length() {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let samples = if hdr.lsf != 0 { 576 } else { 1152 }
          let frame_pts = base_pts +
            @libavutil.av_rescale(samples_seen, 90000L, mp3_rate.to_int64())
          let time_ms = @libavutil.av_rescale(
            frame_pts - origin,
            1000L,
            90000L,
          )
          let duration_ms = @libavutil.av_rescale(
            samples.to_int64(),
            1000L,
            mp3_rate.to_int64(),
          )
          let duration_ms = if duration_ms > 0L && duration_ms <= 2147483647L {
            duration_ms.to_int()
          } else {
            1
          }
          if time_ms < 0L || time_ms > 0x7fffffffL {
            return Err("remux: MPEG-TS audio timestamp exceeds the FLV range")
          }
          events.push({
            time_ms,
            pts_ms: time_ms,
            duration_ms,
            keyframe: true,
            data: payload[pos:pos + hdr.frame_size].to_owned(),
            is_video: false,
            order,
          })
          order += 1
          pos += hdr.frame_size
          samples_seen += samples.to_int64()
        }
      }
    }
  }
  flv_remux_finish(
    width,
    height,
    config,
    video_codec,
    fps_num,
    fps_den,
    sample_rate,
    channels,
    aac_asc,
    audio_codec,
    [],
    events,
    opus_head~,
  )
}
///|
/// Stream-copy an audio-only MPEG-TS AAC/MP3/Opus stream into a FLV file.
fn ts_flv_audio_only(
  stream : TsStream,
  audio_packets : Array[TsPacket],
) -> Result[Bytes, String] {
  if audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let mut origin = 9223372036854775807L
  for packet in audio_packets {
    if packet.pts != ts_nopts && packet.pts < origin {
      origin = packet.pts
    }
  }
  if origin == 9223372036854775807L {
    origin = 0L
  }
  let mut sample_rate = 0
  let mut channels = 0
  let mut aac_asc : Bytes = b""
  let mut opus_head : Bytes = b""
  let mut audio_codec = "aac"
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  match stream.codec {
    "aac" => {
      let payload = audio_packets[0].payload
      if payload.length() < 7 ||
        payload[0].to_int() != 0xFF ||
        (payload[1].to_int() & 0xF6) != 0xF0 {
        return Err("remux: MPEG-TS AAC payload is not ADTS")
      }
      let object_type = ((payload[2].to_int() >> 6) & 3) + 1
      let sampling_index = (payload[2].to_int() >> 2) & 0xF
      let chan_config = ((payload[2].to_int() & 1) << 2) |
        (payload[3].to_int() >> 6)
      let rate = ts_mkv_adts_rate(sampling_index)
      if rate <= 0 || chan_config < 1 || chan_config > 7 {
        return Err("remux: invalid MPEG-TS AAC ADTS header")
      }
      let asc = ts_adts_to_asc(object_type, sampling_index, chan_config)
      let cfg = match @patented_format_decode.aac_container_config(asc) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid MPEG-TS AAC AudioSpecificConfig")
      }
      sample_rate = if cfg.sample_rate > 0 { cfg.sample_rate } else { rate }
      channels = if cfg.channels > 0 { cfg.channels } else { chan_config }
      if channels < 1 || channels > 2 {
        return Err("remux: FLV audio supports only mono or stereo audio")
      }
      aac_asc = asc
      let frame_samples = if cfg.frame_length > 0 {
        cfg.frame_length
      } else {
        1024
      }
      let frame_ms = @libavutil.av_rescale(
        frame_samples.to_int64(),
        1000L,
        sample_rate.to_int64(),
      )
      let frame_ms = if frame_ms > 0L && frame_ms <= 2147483647L {
        frame_ms.to_int()
      } else {
        1
      }
      for packet in audio_packets {
        let base_pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        let units = match remux_ts_aac_units(packet.payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for i, unit in units {
          let unit_pts = base_pts +
            @libavutil.av_rescale(
              i.to_int64() * frame_samples.to_int64(),
              90000L,
              sample_rate.to_int64(),
            )
          let time_ms = @libavutil.av_rescale(
            unit_pts - origin,
            1000L,
            90000L,
          )
          if time_ms < 0L || time_ms > 0x7fffffffL {
            return Err("remux: MPEG-TS audio timestamp exceeds the FLV range")
          }
          events.push({
            time_ms,
            pts_ms: time_ms,
            duration_ms: frame_ms,
            keyframe: true,
            data: unit,
            is_video: false,
            order,
          })
          order += 1
        }
      }
    }
    "mp3" => {
      let word = ts_flv_be32_at(audio_packets[0].payload, 0)
      if !@libavcodec.ff_mpa_check_header(word) {
        return Err("remux: invalid MPEG-TS MP3 frame")
      }
      let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
      }
      if hdr.layer != 3 {
        return Err("remux: MPEG-TS MPEG-audio track is not Layer III")
      }
      let mp3_rate = hdr.sample_rate
      let mp3_channels = hdr.nb_channels
      if mp3_rate <= 0 || mp3_channels < 1 || mp3_channels > 2 {
        return Err("remux: FLV audio supports only mono or stereo audio")
      }
      sample_rate = mp3_rate
      channels = mp3_channels
      audio_codec = "mp3"
      for packet in audio_packets {
        let payload = packet.payload
        let mut pos = 0
        let mut samples_seen = 0L
        let base_pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        while pos < payload.length() {
          let word = ts_flv_be32_at(payload, pos)
          if !@libavcodec.ff_mpa_check_header(word) {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
            Ok(v) => v
            Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
          }
          if hdr.layer != 3 || hdr.frame_size <= 0 ||
            pos + hdr.frame_size > payload.length() {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let samples = if hdr.lsf != 0 { 576 } else { 1152 }
          let frame_pts = base_pts +
            @libavutil.av_rescale(samples_seen, 90000L, mp3_rate.to_int64())
          let time_ms = @libavutil.av_rescale(
            frame_pts - origin,
            1000L,
            90000L,
          )
          let duration_ms = @libavutil.av_rescale(
            samples.to_int64(),
            1000L,
            mp3_rate.to_int64(),
          )
          let duration_ms = if duration_ms > 0L && duration_ms <= 2147483647L {
            duration_ms.to_int()
          } else {
            1
          }
          if time_ms < 0L || time_ms > 0x7fffffffL {
            return Err("remux: MPEG-TS audio timestamp exceeds the FLV range")
          }
          events.push({
            time_ms,
            pts_ms: time_ms,
            duration_ms,
            keyframe: true,
            data: payload[pos:pos + hdr.frame_size].to_owned(),
            is_video: false,
            order,
          })
          order += 1
          pos += hdr.frame_size
          samples_seen += samples.to_int64()
        }
      }
    }
    "opus" => {
      let plan = match ts_opus_remux_plan(stream, audio_packets) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      audio_codec = "opus"
      sample_rate = 48000
      channels = plan.channels
      opus_head = plan.head
      for i, packet in audio_packets {
        let base_pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        let time_ms = @libavutil.av_rescale(
          base_pts - origin,
          1000L,
          90000L,
        )
        let duration_ms = @libavutil.av_rescale(
          plan.samples[i].to_int64(),
          1000L,
          48000L,
        )
        let duration_ms = if duration_ms > 0L && duration_ms <= 2147483647L {
          duration_ms.to_int()
        } else {
          1
        }
        if time_ms < 0L || time_ms > 0x7fffffffL {
          return Err("remux: MPEG-TS audio timestamp exceeds the FLV range")
        }
        events.push({
          time_ms,
          pts_ms: time_ms,
          duration_ms,
          keyframe: true,
          data: plan.packets[i],
          is_video: false,
          order,
        })
        order += 1
      }
    }
    other =>
      return Err(
        "remux: FLV supports only AAC, MP3 and Opus audio from MPEG-TS, found \{other}",
      )
  }
  flv_remux_finish_audio_only(
    sample_rate,
    channels,
    aac_asc,
    audio_codec,
    events,
    opus_head=opus_head,
  )
}
