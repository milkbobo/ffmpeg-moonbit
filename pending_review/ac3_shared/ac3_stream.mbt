// AC-3 / E-AC-3 elementary stream splitting, moved from
// `pending_review/format_decode` (spdif_ac3_dts.mbt) on 2026-12-09 so both
// the read-side demuxers and the pending-review container writers share one
// splitter without depending on each other.
//
// The stream splitter follows FFmpeg 9.0.3 `libavformat/ac3dec.c`.
// Copyright (c) 2007 Justin Ruggles <justin.ruggles@gmail.com>
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {
  id3_skip,
  type RawAudioFrame,
  type RawAudioTrack,
}

///|
/// Parse a raw (E-)AC-3 stream (`libavformat/ac3dec.c`): frames are split on
/// the header frame size, which varies per frame at 44.1 kHz AC-3.  Each
/// frame yields `num_blocks * 256` samples (normally 1536).  Both plain AC-3
/// (`bsid <= 10`) and E-AC-3 produce a track; `codec` distinguishes them.
pub fn av_ac3_open(data : Bytes) -> Result[RawAudioTrack, String] {
  ac3_open(data, fixed_format=false)
}

///|
/// Fixed-format (E-)AC-3 stream for container muxing: one independent
/// substream, no dependent frames.
pub fn av_ac3_open_fixed(data : Bytes) -> Result[RawAudioTrack, String] {
  ac3_open(data, fixed_format=true)
}

///|
fn ac3_open(
  data : Bytes,
  fixed_format~ : Bool,
) -> Result[RawAudioTrack, String] {
  let start = id3_skip(data)
  let frames : Array[RawAudioFrame] = []
  let mut pos = start
  let mut pts : Int64 = 0
  let mut sample_rate = 0
  let mut channels = 0
  let mut frame_size = 0
  let mut bit_rate = 0
  let mut codec = "ac3"
  while pos + 8 <= data.length() {
    if data[pos] != b'\x0B' || data[pos + 1] != b'\x77' {
      // Resync one byte at a time, like the parser.
      pos = pos + 1
      continue
    }
    let hdr = match
      ac3_parse_header(
        data[pos:pos + (data.length() - pos).min(4096)].to_owned(),
      ) {
      Ok(h) => h
      Err(_) => {
        pos = pos + 1
        continue
      }
    }
    let duration = hdr.num_blocks * 256
    if hdr.frame_size <= 0 || hdr.frame_size > data.length() - pos {
      break
    }
    let frame_codec = if hdr.bitstream_id > 10 { "eac3" } else { "ac3" }
    if fixed_format && (hdr.frame_type == 1 || hdr.substreamid != 0) {
      return Err("eac3: dependent or additional substreams are not supported")
    }
    if frames.length() == 0 {
      sample_rate = hdr.sample_rate
      channels = hdr.channels
      frame_size = duration
      bit_rate = hdr.bit_rate
      codec = frame_codec
    } else if hdr.sample_rate != sample_rate || hdr.channels != channels {
      // A format change mid-stream is not representable in one track.
      if fixed_format {
        return Err("ac3: changing sample rate or channel count")
      }
      break
    } else if fixed_format && frame_codec != codec {
      return Err("ac3: changing codec")
    }
    frames.push({
      pos: pos.to_int64(),
      size: hdr.frame_size,
      pts,
      duration,
      is_keyframe: true,
    })
    pts = pts + duration.to_int64()
    pos = pos + hdr.frame_size
  }
  if frames.length() == 0 {
    return Err("EINVAL")
  }
  Ok({
    codec,
    profile: "",
    sample_rate,
    channels,
    frame_size,
    frames,
    total_samples: pts,
    bit_rate,
    id3v2_size: start,
    info_frame_size: 0,
  })
}
