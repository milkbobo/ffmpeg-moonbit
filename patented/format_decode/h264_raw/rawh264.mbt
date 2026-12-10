///|
/// Raw Annex B H.264 demuxer. FFmpeg's `h264dec.c` leaves access-unit framing
/// to the parser; this port materialises the same units eagerly, as it does for
/// the other in-memory demuxers. Timestamps use the upstream raw-video default
/// of 25 fps in a 1/1200000 time base.
///
/// Copyright (c) 2008 Michael Niedermayer (h264dec.c).
/// Copyright (c) 2001 Fabrice Bellard and Copyright (c) 2005 Alex Beregszaszi
/// (rawdec.c). LGPL-2.1-or-later. Modified for MoonBit on 2026-12-04.

///|
/// One raw H.264 access unit.
pub struct RawH264Packet {
  data : Bytes
  pos : Int64
  pts : Int64
  is_keyframe : Bool
}

///|
/// A parsed raw H.264 stream.
pub struct RawH264Track {
  packets : Array[RawH264Packet]
  extradata : Bytes
  width : Int32
  height : Int32
}

///|
/// Split a raw Annex B stream into access units and recover its SPS geometry.
pub fn av_h264_open(data : Bytes) -> Result[RawH264Track, String] {
  let units = match @patented_video_shared.ff_h264_split_access_units(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let extradata = units[0].data
  let params = @patented_video_shared.h264_container_params(extradata)
  let packets : Array[RawH264Packet] = []
  for i = 0; i < units.length(); i = i + 1 {
    let unit = units[i]
    packets.push({
      data: unit.data,
      pos: unit.pos,
      pts: i.to_int64() * 48000L,
      is_keyframe: unit.is_keyframe,
    })
  }
  Ok({
    packets,
    extradata,
    width: params.map(p => p.width).unwrap_or(0),
    height: params.map(p => p.height).unwrap_or(0),
  })
}
