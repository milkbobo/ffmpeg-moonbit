///|
/// ASF/WMV remux helper for CLI and library callers. The demuxer keeps coded
/// packets in file order; durations are recovered from the next packet of the
/// same stream, with the previous duration reused for the final packet.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn asf_remux_duration(packets : Array[AsfPacket], index : Int32) -> Int64 {
  let packet = packets[index]
  let mut i = index + 1
  while i < packets.length() {
    if packets[i].stream_index == packet.stream_index {
      return packets[i].pts - packet.pts
    }
    i += 1
  }
  let mut i = index - 1
  while i >= 0 {
    if packets[i].stream_index == packet.stream_index {
      return packet.pts - packets[i].pts
    }
    i -= 1
  }
  if packet.stream_index == 0 { 40L } else { 46L }
}

///|
/// Remux an ASF/WMA/WMV file through the pure MoonBit muxer. Metadata is not
/// retained by the minimal ASF demuxer; coded packet bytes, timestamps,
/// keyframe flags and stream parameters are preserved.
pub fn av_asf_remux(
  data : Bytes,
  packet_size~ : Int32 = 0,
) -> Result[Bytes, String] {
  let demux = match av_asf_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let size = if packet_size == 0 { demux.packet_size } else { packet_size }
  if demux.tracks.length() == 1 && demux.tracks[0].is_audio {
    let track = demux.tracks[0]
    let mux = match AsfMuxer::new(
      sample_rate=track.sample_rate,
      channels=track.channels,
      bit_rate=track.bit_rate,
      block_align=track.block_align,
      codec_tag=track.codec_tag,
      codec_name=if track.codec == "wmav2" { "Windows Media Audio V8" } else { track.codec },
      extradata=track.extradata,
      tags=demux.tags,
      packet_size=size,
    ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for i, packet in demux.packets {
      if mux.write_packet(packet.data, packet.pts, asf_remux_duration(demux.packets, i)) is Err(e) {
        return Err(e)
      }
    }
    return Ok(mux.finish())
  }
  if demux.tracks.length() == 1 && !demux.tracks[0].is_audio {
    let track = demux.tracks[0]
    let mux = match AsfMuxer::new_video(
      video=AsfVideoStreamConfig::new(
        codec_tag=avi_fourcc_str(track.codec_tag),
        codec_name=track.codec,
        width=track.width,
        height=track.height,
        bits_per_sample=24,
        extradata=track.extradata,
      ),
      tags=demux.tags,
      packet_size=size,
    ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for i, packet in demux.packets {
      if mux.write_video_packet(
        packet.data,
        packet.pts,
        asf_remux_duration(demux.packets, i),
        keyframe=packet.is_keyframe,
      ) is Err(e) {
        return Err(e)
      }
    }
    return Ok(mux.finish())
  }
  if demux.tracks.length() != 2 || demux.tracks[0].is_audio || !demux.tracks[1].is_audio {
    return Err("asf: remux requires audio-only, video-only, or video+audio streams")
  }
  let video = demux.tracks[0]
  let audio = demux.tracks[1]
  let mux = match AsfMuxer::new(
    sample_rate=audio.sample_rate,
    channels=audio.channels,
    bit_rate=audio.bit_rate,
    block_align=audio.block_align,
    codec_tag=audio.codec_tag,
    codec_name=if audio.codec == "wmav2" { "Windows Media Audio V8" } else { audio.codec },
    extradata=audio.extradata,
    tags=demux.tags,
    packet_size=size,
    video=Some(AsfVideoStreamConfig::new(
      codec_tag=avi_fourcc_str(video.codec_tag),
      codec_name=video.codec,
      width=video.width,
      height=video.height,
      bits_per_sample=24,
      extradata=video.extradata,
    )),
  ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for i, packet in demux.packets {
    let duration = asf_remux_duration(demux.packets, i)
    let result = if packet.stream_index == 0 {
      mux.write_video_packet(packet.data, packet.pts, duration, keyframe=packet.is_keyframe)
    } else {
      mux.write_packet(packet.data, packet.pts, duration)
    }
    if result is Err(e) { return Err(e) }
  }
  Ok(mux.finish())
}
