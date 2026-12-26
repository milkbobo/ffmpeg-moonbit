///|
/// Stream-copy remux of FLV files into AVI: H.264 video with optional
/// AAC/MP3 audio, video-only H.264, or audio-only AAC/MP3. FLV H.264
/// samples are length-prefixed with avcC extradata and become Annex B access
/// units with parameter sets; FLV timestamps are dropped because AVI stores
/// no presentation timestamps, and the frame rate comes from onMetaData or
/// the video timestamp gaps.

///|
/// Stream-copy an audio-only FLV AAC/MP3 file into AVI.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn flv_avi_audio_only(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flv_audio_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if track.codec != "aac" && track.codec != "mp3" {
    return Err(
      "remux: AVI supports only AAC and MP3 audio from FLV, found \{track.codec}",
    )
  }
  if track.sample_rate <= 0 || track.channels < 1 || track.channels > 7 {
    return Err("remux: invalid FLV audio parameters")
  }
  if track.packets.is_empty() {
    return Err("remux: FLV audio track has no packets")
  }
  let frames : Array[Bytes] = []
  let mut frame_samples = 1024
  let mut asc : Bytes = b""
  if track.codec == "aac" {
    let extra = match track.extradata {
      Some(v) => v
      None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
    }
    let (_, _, frame) = match avi_remux_aac_info(extra) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    frame_samples = frame
    asc = extra
    for packet in track.packets {
      if packet.size > 0 {
        let start = packet.pos
        let end = start + packet.size
        if start < 0 || end > data.length() {
          return Err("remux: FLV audio packet out of range")
        }
        frames.push(data[start:end].to_owned())
      }
    }
  } else {
    let raw : Array[Byte] = []
    for packet in track.packets {
      if packet.size > 0 {
        let start = packet.pos
        let end = start + packet.size
        if start < 0 || end > data.length() {
          return Err("remux: FLV audio packet out of range")
        }
        for i in start..<end {
          raw.push(data[i])
        }
      }
    }
    if raw.is_empty() {
      return Err("remux: FLV audio track has no packets")
    }
    let bytes = Bytes::from_array(raw)
    let (_, _, mp3_frame) = match avi_remux_mp3_info(bytes) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    frame_samples = mp3_frame
    let mut pos = 0
    while pos < bytes.length() {
      let word = avi_remux_be32_at(bytes, pos)
      if !@libavcodec.ff_mpa_check_header(word) {
        return Err("remux: invalid FLV MP3 frame")
      }
      let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid FLV MP3 frame")
      }
      if hdr.layer != 3 ||
        hdr.frame_size <= 0 ||
        pos + hdr.frame_size > bytes.length() {
        return Err("remux: invalid FLV MP3 frame")
      }
      frames.push(bytes[pos:pos + hdr.frame_size].to_owned())
      pos += hdr.frame_size
    }
  }
  if frames.is_empty() {
    return Err("remux: FLV audio track has no packets")
  }
  avi_remux_write_audio_only(
    {
      codec: track.codec,
      sample_rate: track.sample_rate,
      channels: track.channels,
      frame_samples,
      extradata: asc,
      frames,
    },
    [],
  )
}

///|
/// Stream-copy an FLV file (H.264 video with optional AAC/MP3 audio, or
/// video-only H.264) into AVI.
pub fn av_flv_to_avi(data : Bytes) -> Result[Bytes, String] {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err("flv: no video track") => return flv_avi_audio_only(data)
    Err(e) => return Err(e)
  }
  let video = match file.video {
    Some(v) => v
    None => return Err("remux: FLV has no video track")
  }
  if video.codec != "h264" {
    return Err(
      "remux: AVI supports only H.264 video from FLV, found \{video.codec}",
    )
  }
  if video.extradata.length() < 7 {
    return Err("remux: FLV H.264 track has no avcC")
  }
  let mut width = video.width
  let mut height = video.height
  if width <= 0 || height <= 0 {
    let params = codec_parameters_from_extradata(
      "h264",
      Some(video.extradata),
      0,
      0,
      0,
      0,
    )
    if width <= 0 {
      width = params.width
    }
    if height <= 0 {
      height = params.height
    }
  }
  if width <= 0 || height <= 0 {
    return Err("remux: FLV video track has no dimensions")
  }
  let video_packets : Array[FlvPacket] = []
  let audio_packets : Array[FlvPacket] = []
  for packet in file.packets {
    if packet.stream == 0 {
      video_packets.push(packet)
    } else if packet.stream == 1 {
      audio_packets.push(packet)
    }
  }
  if video_packets.is_empty() {
    return Err("remux: FLV video track has no packets")
  }
  let video_frames : Array[(Bytes, Bool)] = []
  for packet in video_packets {
    if packet.data.is_empty() {
      continue
    }
    let annexb = match hls_h264_annexb(video.extradata, packet.data) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    video_frames.push((annexb, packet.keyframe))
  }
  if video_frames.is_empty() {
    return Err("remux: FLV video track has no frames")
  }
  let mut frame_rate = (1, 25)
  if video.frame_rate_num > 0 && video.frame_rate_den > 0 {
    frame_rate = avi_remux_reduce(
      video.frame_rate_den.to_int64(),
      video.frame_rate_num.to_int64(),
    )
  } else if video_packets.length() >= 2 {
    let mut best = 0L
    for i in 1..<video_packets.length() {
      let gap = video_packets[i].pts - video_packets[i - 1].pts
      if gap > 0L && (best == 0L || gap < best) {
        best = gap
      }
    }
    if best > 0L {
      frame_rate = avi_remux_reduce(best, 1000L)
    }
  }
  let tags = file.metadata.map(pair => (pair.0.to_lower(), pair.1))
  let audio : AviRemuxAudio? = match file.audio {
    Some(track) => {
      if track.codec != "aac" && track.codec != "mp3" {
        return Err(
          "remux: AVI supports only AAC and MP3 audio from FLV, found \{track.codec}",
        )
      }
      if track.sample_rate <= 0 || track.channels < 1 || track.channels > 7 {
        return Err("remux: invalid FLV audio parameters")
      }
      if audio_packets.is_empty() {
        return Err("remux: FLV audio track has no packets")
      }
      let frames : Array[Bytes] = []
      let mut frame_samples = 1024
      let mut asc : Bytes = b""
      if track.codec == "aac" {
        let extra = match track.extradata {
          Some(v) => v
          None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
        }
        let (_, _, frame) = match avi_remux_aac_info(extra) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        frame_samples = frame
        asc = extra
        for packet in audio_packets {
          if packet.data.length() > 0 {
            frames.push(packet.data)
          }
        }
      } else {
        let raw : Array[Byte] = []
        for packet in audio_packets {
          for b in packet.data {
            raw.push(b)
          }
        }
        if raw.is_empty() {
          return Err("remux: FLV audio track has no packets")
        }
        let bytes = Bytes::from_array(raw)
        let (_, _, mp3_frame) = match avi_remux_mp3_info(bytes) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        frame_samples = mp3_frame
        let mut pos = 0
        while pos < bytes.length() {
          let word = avi_remux_be32_at(bytes, pos)
          if !@libavcodec.ff_mpa_check_header(word) {
            return Err("remux: invalid FLV MP3 frame")
          }
          let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
            Ok(v) => v
            Err(_) => return Err("remux: invalid FLV MP3 frame")
          }
          if hdr.layer != 3 ||
            hdr.frame_size <= 0 ||
            pos + hdr.frame_size > bytes.length() {
            return Err("remux: invalid FLV MP3 frame")
          }
          frames.push(bytes[pos:pos + hdr.frame_size].to_owned())
          pos += hdr.frame_size
        }
      }
      if frames.is_empty() {
        return Err("remux: FLV audio track has no packets")
      }
      Some({
        codec: track.codec,
        sample_rate: track.sample_rate,
        channels: track.channels,
        frame_samples,
        extradata: asc,
        frames,
      })
    }
    None => None
  }
  match audio {
    Some(a) =>
      avi_remux_write(
        width,
        height,
        frame_rate,
        video_frames,
        a,
        tags,
      )
    None =>
      avi_remux_write_video_only(
        width,
        height,
        frame_rate,
        video_frames,
        tags,
      )
  }
}
