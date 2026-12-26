// RoQ audio demuxer, moved from libavformat on 2026-12-09. The export
// entry (DecodedAudio facade API) stays in the facade.
/// Copyright (c) 2003 The FFmpeg project
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
pub let roq_file_header : Bytes = b"\x84\x10\xff\xff\xff\xff\x1e\x00"

///|
pub fn probe_roq(pd : ProbeData) -> Int32 {
  if pd.buf.length() >= 8 && pd.buf[:6] == roq_file_header[:6] {
    probe_score_max
  } else {
    0
  }
}

///|
/// Index RoQ audio chunks and skip the video info, codebook and frame chunks.
pub fn roq_audio_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard data.length() >= 8 && data[:6] == roq_file_header[:6] else {
    return Err("roq: missing file header")
  }
  let frames : Array[RawAudioFrame] = []
  let mut channels = 0
  let mut pts = 0L
  for pos = 8; pos < data.length(); {
    guard pos <= data.length() - 8 else {
      return Err("roq: incomplete chunk header")
    }
    let id = wav_u16(data[:], pos, false)
    let length = wav_u32(data[:], pos + 2, false)
    guard length <= (data.length() - pos - 8).to_int64() else {
      return Err("roq: truncated chunk")
    }
    let size = length.to_int() + 8
    match id {
      0x1020 | 0x1021 => {
        let packet_channels = id - 0x101f
        guard channels == 0 || channels == packet_channels else {
          return Err("roq: audio channel layout changed")
        }
        channels = packet_channels
        guard length.to_int() % channels == 0 else {
          return Err("roq: incomplete audio sample")
        }
        if length > 0L {
          let duration = length.to_int() / channels
          frames.push({
            pos: pos.to_int64(),
            size,
            pts,
            duration,
            is_keyframe: true,
          })
          pts += duration.to_int64()
        }
      }
      0x1001 | 0x1002 | 0x1011 => ()
      _ => return Err("roq: unsupported chunk type \{id}")
    }
    continue pos + size
  }
  guard !frames.is_empty() else { return Err("roq: no audio chunks") }
  Ok({
    codec: "roq_dpcm",
    profile: "",
    sample_rate: 22050,
    channels,
    frame_size: 735,
    frames,
    total_samples: pts,
    bit_rate: 22050 * 8 * channels,
    id3v2_size: 0,
    info_frame_size: 0,
  })
}

