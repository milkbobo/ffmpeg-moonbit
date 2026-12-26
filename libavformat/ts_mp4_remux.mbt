///|
/// MPEG-TS to MP4 stream-copy remux: one H.264/HEVC video track plus one
/// AAC/AC-3/E-AC-3/MP3/Opus audio track, or audio-only
/// Opus/AAC/AC-3/E-AC-3/MP3, or video-only H.264/HEVC.
/// In-band H.264/HEVC parameter sets become
/// the avcC/hvcC configuration and Annex B access units are converted to the
/// length-prefixed layout; AAC ADTS frames are stripped and carry the
/// AudioSpecificConfig derived from the ADTS header. B-frame composition
/// offsets are kept and the TS lead-in is removed.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn ts_mp4_audio_codec(codec_id : String) -> String {
  match codec_id {
    "A_AAC" => "aac"
    "A_AC3" => "ac3"
    "A_EAC3" => "eac3"
    "A_MPEG/L3" => "mp3"
    _ => ""
  }
}

///|
/// Stream-copy an MPEG-TS file with one H.264/HEVC video track and one
/// AAC/AC-3/E-AC-3/MP3 audio track into MP4.
pub fn av_mpegts_to_mp4(data : Bytes) -> Result[Bytes, String] {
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
  if vi < 0 {
    if ai >= 0 && source.streams[ai].codec == "opus" {
      let audio_packets : Array[TsPacket] = []
      for packet in source.packets {
        if packet.stream_index == ai {
          audio_packets.push(packet)
        }
      }
      let plan = match ts_opus_remux_plan(source.streams[ai], audio_packets) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let lang = source.streams[ai].language
      let language = if lang != "" { lang } else { "und" }
      let mux = match
        mp4_opus_muxer_new(
          channels=plan.channels,
          pre_skip=plan.pre_skip,
          input_sample_rate=48000,
          timescale=48000,
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for raw in plan.packets {
        if mux.write_packet(raw) is Err(e) {
          return Err(e)
        }
      }
      let valid = plan.total_samples -
        plan.pre_skip.to_int64() -
        plan.discard.to_int64()
      return mux.finish_trimmed(valid)
    }
    if ai >= 0 {
      return mpegts_audio_only_to_mp4(source, ai)
    }
    return Err("remux: MPEG-TS has no video track")
  }
  if ai < 0 {
    return ts_mp4_video_only_to_mp4(source, vi)
  }
  let video_codec = match source.streams[vi].codec {
    "h264" => "h264"
    "hevc" => "hevc"
    other =>
      return Err(
        "remux: MP4 supports only H.264 and HEVC video, found \{other}",
      )
  }
  let audio_stream = source.streams[ai]
  match audio_stream.codec {
    "aac" | "ac3" | "eac3" | "mp3" | "opus" => ()
    other =>
      return Err(
        "remux: MP4 supports only AAC, AC-3, E-AC-3, MP3 and Opus audio from MPEG-TS, found \{other}",
      )
  }
  let video_packets : Array[TsPacket] = []
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if packet.stream_index == ai {
      audio_packets.push(packet)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: MPEG-TS video track has no packets")
  }
  if audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let config = match ts_mp4_video_config(video_codec, video_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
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
  let mut mp4_audio_codec = ""
  let mut audio_sample_rate = 0
  let mut audio_channels = 0
  let mut audio_priming = 0
  let mut audio_discard = 0
  let mut aac_frame_samples = 1024
  let mut aac_config : Bytes? = None
  let mut audio_entry : Array[Byte]? = None
  let mut opus_plan : TsOpusRemuxPlan? = None
  if audio_stream.codec == "opus" {
    let plan = match ts_opus_remux_plan(audio_stream, audio_packets) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    mp4_audio_codec = "opus"
    audio_sample_rate = 48000
    audio_channels = plan.channels
    audio_priming = plan.pre_skip
    audio_discard = plan.discard
    opus_plan = Some(plan)
  } else {
    let info = match ts_mkv_audio_info(audio_stream, audio_packets) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if info.sample_rate <= 0 || info.channels < 1 || info.channels > 7 {
      return Err("remux: invalid MPEG-TS audio parameters")
    }
    mp4_audio_codec = ts_mp4_audio_codec(info.codec_id)
    if mp4_audio_codec == "" {
      return Err(
        "remux: MP4 supports only AAC, AC-3, E-AC-3, MP3 and Opus audio from MPEG-TS",
      )
    }
    audio_sample_rate = info.sample_rate
    audio_channels = info.channels
    if mp4_audio_codec == "aac" {
      aac_frame_samples = if info.frame_samples > 0 {
        info.frame_samples
      } else {
        1024
      }
      aac_config = Some(info.private_data)
    } else if mp4_audio_codec == "ac3" || mp4_audio_codec == "eac3" {
      let eac3 = mp4_audio_codec == "eac3"
      let hdr = match @libavcodec.ac3_parse_header(audio_packets[0].payload) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      audio_entry = Some(
        if eac3 {
          mp4_eac3_entry(hdr)
        } else {
          mp4_ac3_entry(hdr)
        },
      )
    }
  }
  let video_language = if source.streams[vi].language != "" {
    source.streams[vi].language
  } else {
    "und"
  }
  let audio_language = if audio_stream.language != "" {
    audio_stream.language
  } else {
    "und"
  }
  let mux = match
    mp4_av_muxer_new(
      width,
      height,
      config,
      audio_sample_rate,
      audio_channels,
      aac_priming=audio_priming,
      audio_discard_padding=audio_discard,
      audio_entry~,
      aac_config~,
      audio_codec=mp4_audio_codec,
      video_codec~,
      video_language~,
      audio_language~,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (v_data, v_dts, v_pts, v_key) = match
    ts_mp4_video_frames(video_codec, video_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let fallback_duration = if params.fps_num > 0 && params.fps_den > 0 {
    let d = @libavutil.av_rescale(
      params.fps_den.to_int64(),
      90000L,
      params.fps_num.to_int64(),
    )
    if d > 0L && d <= 2147483647L {
      d.to_int()
    } else {
      3000
    }
  } else {
    3000
  }
  let mut last_gap = fallback_duration
  let n = v_data.length()
  for i in 0..<n {
    let duration = if i + 1 < n {
      let gap = v_dts[i + 1] - v_dts[i]
      if gap > 0L && gap <= 2147483647L {
        gap.to_int()
      } else {
        fallback_duration
      }
    } else {
      last_gap
    }
    if i + 1 < n {
      last_gap = duration
    }
    let cts = v_pts[i] - v_dts[i]
    if cts < -2147483648L || cts > 2147483647L {
      return Err("remux: MPEG-TS video timestamp exceeds 32-bit range")
    }
    if mux.write_video(v_data[i], duration~, keyframe=v_key[i], cts=cts.to_int())
      is Err(e) {
      return Err(e)
    }
  }
  if mp4_audio_codec == "aac" {
    let frame_samples = aac_frame_samples
    for packet in audio_packets {
      let units = match remux_ts_aac_units(packet.payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for unit in units {
        if mux.write_audio(unit, duration=frame_samples) is Err(e) {
          return Err(e)
        }
      }
    }
  } else if mp4_audio_codec == "mp3" {
    for packet in audio_packets {
      let payload = packet.payload
      let mut pos = 0
      while pos < payload.length() {
        let word = ts_flv_be32_at(payload, pos)
        if !@libavcodec.ff_mpa_check_header(word) {
          return Err("remux: invalid MPEG-TS MP3 frame")
        }
        let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
        }
        if hdr.layer != 3 ||
          hdr.frame_size <= 0 ||
          pos + hdr.frame_size > payload.length() {
          return Err("remux: invalid MPEG-TS MP3 frame")
        }
        let samples = if hdr.lsf != 0 { 576 } else { 1152 }
        if mux.write_audio(
          payload[pos:pos + hdr.frame_size].to_owned(),
          duration=samples,
        ) is Err(e) {
          return Err(e)
        }
        pos += hdr.frame_size
      }
    }
  } else if mp4_audio_codec == "opus" {
    match opus_plan {
      Some(plan) => {
        for i, raw in plan.packets {
          let samples = if plan.samples[i] > 0 { plan.samples[i] } else { 1 }
          if mux.write_audio(raw, duration=samples) is Err(e) {
            return Err(e)
          }
        }
      }
      None => return Err("remux: MPEG-TS Opus plan is missing")
    }
  } else {
    let eac3 = mp4_audio_codec == "eac3"
    for packet in audio_packets {
      let payload = packet.payload
      let mut pos = 0
      while pos < payload.length() {
        let hdr = match @libavcodec.ac3_parse_header(payload[pos:].to_owned()) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
        }
        if eac3 {
          if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
            return Err("remux: frame is not an independent E-AC-3 frame")
          }
        } else if hdr.bitstream_id > 10 {
          return Err("remux: E-AC-3 frame in an AC-3 track")
        }
        if hdr.frame_size <= 0 ||
          pos + hdr.frame_size > payload.length() {
          return Err("remux: invalid AC-3/E-AC-3 frame size")
        }
        let samples = hdr.num_blocks * 256
        if mux.write_audio(
          payload[pos:pos + hdr.frame_size].to_owned(),
          duration=samples,
        ) is Err(e) {
          return Err(e)
        }
        pos += hdr.frame_size
      }
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an audio-only MPEG-TS (AAC/AC-3/E-AC-3/MP3) into MP4.
fn mpegts_audio_only_to_mp4(
  source : TsDemux,
  ai : Int32,
) -> Result[Bytes, String] {
  let stream = source.streams[ai]
  match stream.codec {
    "aac" | "ac3" | "eac3" | "mp3" => ()
    other =>
      return Err(
        "remux: MP4 supports only AAC, AC-3, E-AC-3, MP3 and Opus audio from MPEG-TS, found \{other}",
      )
  }
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == ai {
      audio_packets.push(packet)
    }
  }
  if audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let info = match ts_mkv_audio_info(stream, audio_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if info.sample_rate <= 0 || info.channels < 1 || info.channels > 7 {
    return Err("remux: invalid MPEG-TS audio parameters")
  }
  let codec = ts_mp4_audio_codec(info.codec_id)
  if codec == "" {
    return Err(
      "remux: MP4 supports only AAC, AC-3, E-AC-3, MP3 and Opus audio from MPEG-TS",
    )
  }
  let language = if stream.language != "" { stream.language } else { "und" }
  match codec {
    "aac" => {
      let frame_samples = if info.frame_samples > 0 {
        info.frame_samples
      } else {
        1024
      }
      let config = info.private_data
      let entry = mp4_av_aac_entry(info.sample_rate, info.channels, config~)
      let mux = match
        mp4_audio_muxer_new(
          entry,
          info.sample_rate,
          info.channels,
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let units = match remux_ts_aac_units(packet.payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for unit in units {
          if mux.write_packet(unit, duration=frame_samples) is Err(e) {
            return Err(e)
          }
        }
      }
      Ok(mux.finish())
    }
    "mp3" => {
      let object_type = if info.sample_rate > 24000 { 0x6B } else { 0x69 }
      let entry = mp4_mp3_entry(info.sample_rate, info.channels, object_type)
      let mux = match
        mp4_audio_muxer_new(
          entry,
          info.sample_rate,
          info.channels,
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let payload = packet.payload
        let mut pos = 0
        while pos < payload.length() {
          let word = ts_flv_be32_at(payload, pos)
          if !@libavcodec.ff_mpa_check_header(word) {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
            Ok(v) => v
            Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
          }
          if hdr.layer != 3 ||
            hdr.frame_size <= 0 ||
            pos + hdr.frame_size > payload.length() {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let samples = if hdr.lsf != 0 { 576 } else { 1152 }
          if mux.write_packet(
            payload[pos:pos + hdr.frame_size].to_owned(),
            duration=samples,
          )
            is Err(e) {
            return Err(e)
          }
          pos += hdr.frame_size
        }
      }
      Ok(mux.finish())
    }
    _ => {
      let eac3 = codec == "eac3"
      let hdr = match
        @libavcodec.ac3_parse_header(audio_packets[0].payload) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      if eac3 {
        if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
          return Err("remux: frame is not an independent E-AC-3 frame")
        }
      } else if hdr.bitstream_id > 10 {
        return Err("remux: E-AC-3 frame in an AC-3 track")
      }
      let entry = if eac3 { mp4_eac3_entry(hdr) } else { mp4_ac3_entry(hdr) }
      let mux = match
        mp4_audio_muxer_new(
          entry,
          info.sample_rate,
          info.channels,
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let payload = packet.payload
        let mut pos = 0
        while pos < payload.length() {
          let hdr = match
            @libavcodec.ac3_parse_header(payload[pos:].to_owned()) {
            Ok(v) => v
            Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
          }
          if eac3 {
            if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
              return Err("remux: frame is not an independent E-AC-3 frame")
            }
          } else if hdr.bitstream_id > 10 {
            return Err("remux: E-AC-3 frame in an AC-3 track")
          }
          if hdr.frame_size <= 0 ||
            pos + hdr.frame_size > payload.length() {
            return Err("remux: invalid AC-3/E-AC-3 frame size")
          }
          let samples = hdr.num_blocks * 256
          if mux.write_packet(
            payload[pos:pos + hdr.frame_size].to_owned(),
            duration=samples,
          )
            is Err(e) {
            return Err(e)
          }
          pos += hdr.frame_size
        }
      }
      Ok(mux.finish())
    }
  }
}

///|
/// Build the avcC/hvcC configuration from the in-band parameter sets of an
/// MPEG-TS H.264/HEVC video stream.
fn ts_mp4_video_config(
  video_codec : String,
  video_packets : Array[TsPacket],
) -> Result[Bytes, String] {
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
  if video_codec == "h264" {
    if sps_list[0].length() < 4 {
      return Err("remux: invalid MPEG-TS H.264 SPS")
    }
    Ok(ts_mkv_build_avcc(sps_list, pps_list))
  } else {
    if vps_list.length() == 0 {
      return Err("remux: MPEG-TS HEVC video has no VPS")
    }
    ts_mkv_build_hvcc(vps_list, sps_list, pps_list)
  }
}

///|
/// Convert Annex B video packets to the length-prefixed MP4 sample layout
/// and collect their DTS/PTS/keyframe flags.
fn ts_mp4_video_frames(
  video_codec : String,
  video_packets : Array[TsPacket],
) -> Result[(Array[Bytes], Array[Int64], Array[Int64], Array[Bool]), String] {
  let v_data : Array[Bytes] = []
  let v_dts : Array[Int64] = []
  let v_pts : Array[Int64] = []
  let v_key : Array[Bool] = []
  for packet in video_packets {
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
    let dts = if packet.dts != ts_nopts {
      packet.dts
    } else if packet.pts != ts_nopts {
      packet.pts
    } else {
      0L
    }
    let pts = if packet.pts != ts_nopts { packet.pts } else { dts }
    v_data.push(Bytes::from_array(body))
    v_dts.push(dts)
    v_pts.push(pts)
    v_key.push(ts_video_keyframe(video_codec, packet.payload))
  }
  if v_data.length() == 0 {
    return Err("remux: MPEG-TS video track has no frames")
  }
  Ok((v_data, v_dts, v_pts, v_key))
}

///|
/// Stream-copy a video-only MPEG-TS H.264/HEVC track into MP4.
fn ts_mp4_video_only_to_mp4(
  source : TsDemux,
  vi : Int32,
) -> Result[Bytes, String] {
  let video_stream = source.streams[vi]
  let video_codec = match video_stream.codec {
    "h264" => "h264"
    "hevc" => "hevc"
    other =>
      return Err(
        "remux: MP4 supports only H.264 and HEVC video, found \{other}",
      )
  }
  let video_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: MPEG-TS video track has no packets")
  }
  let config = match ts_mp4_video_config(video_codec, video_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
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
  let (v_data, v_dts, v_pts, v_key) = match
    ts_mp4_video_frames(video_codec, video_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let fallback_duration = if params.fps_num > 0 && params.fps_den > 0 {
    let d = @libavutil.av_rescale(
      params.fps_den.to_int64(),
      90000L,
      params.fps_num.to_int64(),
    )
    if d > 0L && d <= 2147483647L {
      d.to_int()
    } else {
      3000
    }
  } else {
    3000
  }
  let payloads : Array[Bytes] = []
  let durations : Array[Int32] = []
  let keys : Array[Bool] = []
  let cts_values : Array[Int32] = []
  let mut last_gap = fallback_duration
  let n = v_data.length()
  for i in 0..<n {
    let duration = if i + 1 < n {
      let gap = v_dts[i + 1] - v_dts[i]
      if gap > 0L && gap <= 2147483647L {
        gap.to_int()
      } else {
        fallback_duration
      }
    } else {
      last_gap
    }
    if i + 1 < n {
      last_gap = duration
    }
    let cts = v_pts[i] - v_dts[i]
    if cts < -2147483648L || cts > 2147483647L {
      return Err("remux: MPEG-TS video timestamp exceeds 32-bit range")
    }
    payloads.push(v_data[i])
    durations.push(duration)
    keys.push(v_key[i])
    cts_values.push(cts.to_int())
  }
  let lang = video_stream.language
  let language = if lang != "" { lang } else { "und" }
  match video_codec {
    "h264" => {
      let mux = match
        mp4_h264_muxer_new(
          width,
          height,
          config,
          timescale=90000,
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i in 0..<n {
        if mux.write_packet(
          payloads[i],
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    _ => {
      let mux = match
        mp4_hevc_muxer_new(
          width,
          height,
          config,
          timescale=90000,
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i in 0..<n {
        if mux.write_packet(
          payloads[i],
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
  }
}
