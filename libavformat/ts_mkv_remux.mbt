///|
/// MPEG-TS to Matroska stream-copy remux: one H.264/HEVC video track plus
/// optional one AAC/AC-3/E-AC-3/MP3/Opus audio track, or audio-only
/// Opus/AAC/AC-3/E-AC-3/MP3.
/// In-band H.264/HEVC
/// parameter sets become the avcC/hvcC CodecPrivate and Annex B access
/// units are converted to the length-prefixed layout; AAC ADTS frames are
/// stripped and carry the AudioSpecificConfig derived from the ADTS
/// header. B-frame presentation timestamps are kept, and the TS lead-in is
/// removed so the Matroska timeline starts at zero.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct TsMkvAudio {
  codec_id : String
  sample_rate : Int32
  channels : Int32
  private_data : Bytes
  frame_samples : Int32
}

///|
/// Split an Annex B payload into raw NAL units (start codes removed and
/// trailing zero bytes trimmed).
fn ts_mkv_annexb_nals(data : Bytes) -> Array[Bytes] {
  let n = data.length()
  let prefix_starts : Array[Int32] = []
  let data_starts : Array[Int32] = []
  let mut i = 0
  while i + 3 <= n {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      prefix_starts.push(i)
      data_starts.push(i + 3)
      i += 3
    } else if i + 4 <= n &&
      data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 0 &&
      data[i + 3].to_int() == 1 {
      prefix_starts.push(i)
      data_starts.push(i + 4)
      i += 4
    } else {
      i += 1
    }
  }
  let nals : Array[Bytes] = []
  for j, start in data_starts {
    let mut end = if j + 1 < prefix_starts.length() {
      prefix_starts[j + 1]
    } else {
      n
    }
    while end > start && data[end - 1].to_int() == 0 {
      end -= 1
    }
    if end > start {
      nals.push(data[start:end].to_owned())
    }
  }
  nals
}

///|
fn ts_mkv_nal_type(codec : String, nal : Bytes) -> Int32 {
  if nal.length() == 0 {
    return -1
  }
  if codec == "hevc" {
    (nal[0].to_int() >> 1) & 0x3F
  } else {
    nal[0].to_int() & 0x1F
  }
}

///|
fn ts_mkv_push_u16(out : Array[Byte], value : Int32) -> Unit {
  out.push(((value >> 8) & 0xFF).to_byte())
  out.push((value & 0xFF).to_byte())
}

///|
fn ts_mkv_build_avcc(sps : Array[Bytes], pps : Array[Bytes]) -> Bytes {
  let header = sps[0]
  let out : Array[Byte] = [
    b'\x01',
    header[1],
    header[2],
    header[3],
    b'\xff',
    (0xE0 | (sps.length() & 0x1F)).to_byte(),
  ]
  for s in sps {
    ts_mkv_push_u16(out, s.length())
    for b in s {
      out.push(b)
    }
  }
  out.push((pps.length() & 0xFF).to_byte())
  for p in pps {
    ts_mkv_push_u16(out, p.length())
    for b in p {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn ts_mkv_build_hvcc(
  vps : Array[Bytes],
  sps : Array[Bytes],
  pps : Array[Bytes],
) -> Result[Bytes, String] {
  let sps_annexb : Array[Byte] = []
  for prefix in b"\x00\x00\x00\x01" {
    sps_annexb.push(prefix)
  }
  for b in sps[0] {
    sps_annexb.push(b)
  }
  let params = match
    @patented_format_decode.hevc_container_params(
      Bytes::from_array(sps_annexb),
    ) {
    Some(v) => v
    None => return Err("remux: MPEG-TS HEVC SPS does not parse")
  }
  let profile = params.profile
  let level = params.level
  let chroma = params.chroma_format
  let bit_depth = if params.bit_depth >= 8 { params.bit_depth } else { 8 }
  let out : Array[Byte] = [
    b'\x01',
    ((profile & 0x1F) | (if level > 120 { 0x20 } else { 0 })).to_byte(),
    b'\x00',
    b'\x00',
    b'\x00',
    b'\x00',
    b'\x90',
    b'\x00',
    b'\x00',
    b'\x00',
    b'\x00',
    b'\x00',
    (level & 0xFF).to_byte(),
    b'\xf0',
    b'\x00',
    b'\xfc',
    (0xFC | (chroma & 3)).to_byte(),
    (0xF8 | ((bit_depth - 8) & 7)).to_byte(),
    (0xF8 | ((bit_depth - 8) & 7)).to_byte(),
    b'\x00',
    b'\x00',
    b'\x0f',
    b'\x03',
  ]
  let arrays : Array[(Int32, Array[Bytes])] = [
    (32, vps),
    (33, sps),
    (34, pps),
  ]
  for entry in arrays {
    let (nal_type, list) = entry
    out.push((0x80 | nal_type).to_byte())
    ts_mkv_push_u16(out, list.length())
    for nal in list {
      ts_mkv_push_u16(out, nal.length())
      for b in nal {
        out.push(b)
      }
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn ts_mkv_adts_rate(index : Int32) -> Int32 {
  match index {
    0 => 96000
    1 => 88200
    2 => 64000
    3 => 48000
    4 => 44100
    5 => 32000
    6 => 24000
    7 => 22050
    8 => 16000
    9 => 12000
    10 => 11025
    11 => 8000
    12 => 7350
    _ => 0
  }
}

///|
fn ts_mkv_be32(data : Bytes) -> UInt32 {
  if data.length() < 4 {
    return 0U
  }
  (data[0].to_uint() << 24) |
  (data[1].to_uint() << 16) |
  (data[2].to_uint() << 8) |
  data[3].to_uint()
}

///|
fn ts_mkv_audio_info(
  stream : TsStream,
  audio_packets : Array[TsPacket],
) -> Result[TsMkvAudio, String] {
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
      let sample_rate = if cfg.sample_rate > 0 { cfg.sample_rate } else { rate }
      let channels = if cfg.channels > 0 { cfg.channels } else { chan_config }
      let frame_samples = if cfg.frame_length > 0 { cfg.frame_length } else { 1024 }
      Ok({
        codec_id: "A_AAC",
        sample_rate,
        channels,
        private_data: asc,
        frame_samples,
      })
    }
    "ac3" | "eac3" => {
      let eac3 = stream.codec == "eac3"
      let payload = audio_packets[0].payload
      let hdr = match @libavcodec.ac3_parse_header(payload) {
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
      Ok({
        codec_id: if eac3 { "A_EAC3" } else { "A_AC3" },
        sample_rate: hdr.sample_rate,
        channels: hdr.channels,
        private_data: b"",
        frame_samples: hdr.num_blocks * 256,
      })
    }
    "mp3" => {
      let payload = audio_packets[0].payload
      let word = ts_mkv_be32(payload)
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
      Ok({
        codec_id: "A_MPEG/L3",
        sample_rate: hdr.sample_rate,
        channels: hdr.nb_channels,
        private_data: b"",
        frame_samples: if hdr.lsf != 0 { 576 } else { 1152 },
      })
    }
    other =>
      Err(
        "remux: Matroska supports only AAC, AC-3, E-AC-3, MP3 and Opus audio from MPEG-TS, found \{other}",
      )
  }
}

///|
/// Stream-copy an MPEG-TS file with one H.264/HEVC video track and optional
/// one AAC/AC-3/E-AC-3/MP3 audio track into Matroska.
pub fn av_mpegts_to_matroska(data : Bytes) -> Result[Bytes, String] {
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
        webm_opus_muxer_new(
          channels=plan.channels,
          pre_skip=plan.pre_skip,
          input_sample_rate=48000,
          doctype="matroska",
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
      return mpegts_audio_only_to_matroska(source, ai)
    }
    return Err("remux: MPEG-TS has no video track")
  }
  let video_codec = match source.streams[vi].codec {
    "h264" => "h264"
    "hevc" => "hevc"
    other =>
      return Err(
        "remux: Matroska supports only H.264 and HEVC video, found \{other}",
      )
  }
  let video_packets : Array[TsPacket] = []
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if ai >= 0 && packet.stream_index == ai {
      audio_packets.push(packet)
    }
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
  let mut audio_info : TsMkvAudio? = None
  let mut opus_plan : TsOpusRemuxPlan? = None
  let mut audio_language = "und"
  if ai >= 0 {
    if audio_packets.length() == 0 {
      return Err("remux: MPEG-TS audio track has no packets")
    }
    if source.streams[ai].codec == "opus" {
      opus_plan = Some(
        match ts_opus_remux_plan(source.streams[ai], audio_packets) {
          Ok(v) => v
          Err(e) => return Err(e)
        },
      )
    } else {
      audio_info = Some(
        match ts_mkv_audio_info(source.streams[ai], audio_packets) {
          Ok(v) => v
          Err(e) => return Err(e)
        },
      )
    }
    let lang = source.streams[ai].language
    if lang != "" {
      audio_language = lang
    }
  }
  let mut origin = 9223372036854775807L
  for packet in video_packets {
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
  let durations : Map[Int64, Int64] = Map([])
  if video_packets.length() >= 2 {
    let pts_values : Array[Int64] = []
    for packet in video_packets {
      if packet.pts != ts_nopts {
        pts_values.push(packet.pts)
      }
    }
    pts_values.sort()
    let unique : Array[Int64] = []
    for p in pts_values {
      if unique.length() == 0 || unique[unique.length() - 1] != p {
        unique.push(p)
      }
    }
    if unique.length() >= 2 {
      for i in 0..<(unique.length() - 1) {
        let gap = @libavutil.av_rescale(
          unique[i + 1] - unique[i],
          1000L,
          90000L,
        )
        durations[unique[i]] = if gap > 0L { gap } else { 40L }
      }
      let last = unique.length() - 1
      let prev = @libavutil.av_rescale(
        unique[last] - unique[last - 1],
        1000L,
        90000L,
      )
      durations[unique[last]] = if prev > 0L { prev } else { 40L }
    }
  }
  let mux_result = match (audio_info, opus_plan) {
    (Some(info), _) =>
      mkv_av_muxer_new(
        width,
        height,
        config,
        info.sample_rate,
        channels=info.channels,
        audio_codec=info.codec_id,
        audio_private=info.private_data,
        audio_language~,
        video_codec~,
      )
    (None, Some(plan)) =>
      mkv_av_muxer_new(
        width,
        height,
        config,
        48000,
        channels=plan.channels,
        audio_codec="A_OPUS",
        audio_private=plan.head,
        audio_priming=plan.pre_skip,
        audio_discard_padding=plan.discard,
        audio_language~,
        video_codec~,
      )
    (None, None) => mkv_video_muxer_new(width, height, config, video_codec~)
  }
  let mux = match mux_result {
    Ok(v) => v
    Err(e) => return Err(e)
  }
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
    let pts = if packet.pts != ts_nopts { packet.pts } else { origin }
    let pts_ms = @libavutil.av_rescale(pts - origin, 1000L, 90000L)
    let duration_ms = match durations.get(packet.pts) {
      Some(d) => d
      None => 40L
    }
    let duration_ms = if duration_ms > 0L && duration_ms <= 2147483647L {
      duration_ms.to_int()
    } else {
      1
    }
    if pts_ms < 0L || pts_ms > 32767L {
      return Err("remux: MPEG-TS video timestamp exceeds the Matroska range")
    }
    let keyframe = ts_video_keyframe(video_codec, packet.payload)
    if mux.write_video(
      Bytes::from_array(body),
      pts_ms,
      duration_ms,
      keyframe~,
    )
      is Err(e) {
      return Err(e)
    }
  }
  match audio_info {
    Some(info) => {
      let frame_ms = @libavutil.av_rescale(
        info.frame_samples.to_int64(),
        1000L,
        info.sample_rate.to_int64(),
      )
      let frame_ms = if frame_ms > 0L { frame_ms } else { 1L }
      for packet in audio_packets {
        let pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        if info.codec_id == "A_AAC" {
          let units = match remux_ts_aac_units(packet.payload) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          for i, unit in units {
            let unit_pts = pts +
              @libavutil.av_rescale(
                i.to_int64() * info.frame_samples.to_int64(),
                90000L,
                info.sample_rate.to_int64(),
              )
            let pts_ms = @libavutil.av_rescale(
              unit_pts - origin,
              1000L,
              90000L,
            )
            if pts_ms < 0L || pts_ms > 32767L {
              return Err(
                "remux: MPEG-TS audio timestamp exceeds the Matroska range",
              )
            }
            if mux.write_audio(unit, pts_ms, frame_ms.to_int()) is Err(e) {
              return Err(e)
            }
          }
        } else {
          let pts_ms = @libavutil.av_rescale(pts - origin, 1000L, 90000L)
          if pts_ms < 0L || pts_ms > 32767L {
            return Err(
              "remux: MPEG-TS audio timestamp exceeds the Matroska range",
            )
          }
          if mux.write_audio(
            packet.payload,
            pts_ms,
            frame_ms.to_int(),
          )
            is Err(e) {
            return Err(e)
          }
        }
      }
    }
    None =>
      match opus_plan {
        Some(plan) => {
          for i, packet in audio_packets {
            let pts = if packet.pts != ts_nopts { packet.pts } else { origin }
            let pts_ms = @libavutil.av_rescale(pts - origin, 1000L, 90000L)
            if pts_ms < 0L || pts_ms > 32767L {
              return Err(
                "remux: MPEG-TS audio timestamp exceeds the Matroska range",
              )
            }
            let duration_ms = @libavutil.av_rescale(
              plan.samples[i].to_int64(),
              1000L,
              48000L,
            )
            let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
            if mux.write_audio(
              plan.packets[i],
              pts_ms,
              duration_ms.to_int(),
            )
              is Err(e) {
              return Err(e)
            }
          }
        }
        None => ()
      }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an audio-only MPEG-TS (AAC/AC-3/E-AC-3/MP3) into Matroska.
fn mpegts_audio_only_to_matroska(
  source : TsDemux,
  ai : Int32,
) -> Result[Bytes, String] {
  let stream = source.streams[ai]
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
  let language = if stream.language != "" { stream.language } else { "und" }
  let mut origin = 9223372036854775807L
  for packet in audio_packets {
    if packet.pts != ts_nopts && packet.pts < origin {
      origin = packet.pts
    }
  }
  if origin == 9223372036854775807L {
    origin = 0L
  }
  match info.codec_id {
    "A_AAC" => {
      let frame_samples = if info.frame_samples > 0 {
        info.frame_samples
      } else {
        1024
      }
      let mux = match
        mkv_aac_muxer_new(
          info.sample_rate,
          channels=info.channels,
          asc=Some(info.private_data),
          language~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let duration = @libavutil.av_rescale(
        frame_samples.to_int64(),
        1000L,
        info.sample_rate.to_int64(),
      )
      let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
      for packet in audio_packets {
        let pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        let units = match remux_ts_aac_units(packet.payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for i, unit in units {
          let unit_pts = pts +
            @libavutil.av_rescale(
              i.to_int64() * frame_samples.to_int64(),
              90000L,
              info.sample_rate.to_int64(),
            )
          let pts_ms = @libavutil.av_rescale(unit_pts - origin, 1000L, 90000L)
          if pts_ms < 0L || pts_ms > 32767L {
            return Err(
              "remux: MPEG-TS audio timestamp exceeds the Matroska range",
            )
          }
          if mux.write_packet(unit, pts_ms, duration_ms) is Err(e) {
            return Err(e)
          }
        }
      }
      Ok(mux.finish())
    }
    "A_MPEG/L3" => {
      let mux = match
        mkv_mp3_muxer_new(info.sample_rate, info.channels, language~) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let payload = packet.payload
        let pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        let mut pos = 0
        let mut frame_offset = 0L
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
          let frame_pts = pts +
            @libavutil.av_rescale(
              frame_offset,
              90000L,
              info.sample_rate.to_int64(),
            )
          let pts_ms = @libavutil.av_rescale(frame_pts - origin, 1000L, 90000L)
          if pts_ms < 0L || pts_ms > 32767L {
            return Err(
              "remux: MPEG-TS audio timestamp exceeds the Matroska range",
            )
          }
          let duration = @libavutil.av_rescale(
            samples.to_int64(),
            1000L,
            info.sample_rate.to_int64(),
          )
          let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
          if mux.write_packet(
            payload[pos:pos + hdr.frame_size].to_owned(),
            pts_ms,
            duration_ms,
          )
            is Err(e) {
            return Err(e)
          }
          frame_offset += samples.to_int64()
          pos += hdr.frame_size
        }
      }
      Ok(mux.finish())
    }
    _ => {
      let eac3 = info.codec_id == "A_EAC3"
      let mux = match
        (if eac3 {
          mkv_eac3_muxer_new(info.sample_rate, info.channels, language~)
        } else {
          mkv_ac3_muxer_new(info.sample_rate, info.channels, language~)
        }) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let payload = packet.payload
        let pts = if packet.pts != ts_nopts { packet.pts } else { origin }
        let mut pos = 0
        let mut frame_offset = 0L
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
          let frame_pts = pts +
            @libavutil.av_rescale(
              frame_offset,
              90000L,
              info.sample_rate.to_int64(),
            )
          let pts_ms = @libavutil.av_rescale(frame_pts - origin, 1000L, 90000L)
          if pts_ms < 0L || pts_ms > 32767L {
            return Err(
              "remux: MPEG-TS audio timestamp exceeds the Matroska range",
            )
          }
          let duration = @libavutil.av_rescale(
            samples.to_int64(),
            1000L,
            info.sample_rate.to_int64(),
          )
          let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
          if mux.write_packet(
            payload[pos:pos + hdr.frame_size].to_owned(),
            pts_ms,
            duration_ms,
          )
            is Err(e) {
            return Err(e)
          }
          frame_offset += samples.to_int64()
          pos += hdr.frame_size
        }
      }
      Ok(mux.finish())
    }
  }
}
