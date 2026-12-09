// Yamaha SMAF (MMF) demuxer, moved from libavformat on 2026-12-09.
// Yamaha ADPCM is patent-free (FORMAT_DISTRIBUTION chapter 1.2).
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Yamaha SMAF audio-track layout from FFmpeg 9.0.3 mmf.c.
/// Copyright (c) 2005 Vidar Madsen. LGPL-2.1-or-later.
pub let mmf_rates : FixedArray[Int32] = [4000, 8000, 11025, 22050, 44100]

///|
pub fn probe_mmf(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 12 && data[:4] == b"MMMD" && data[8:12] == b"CNTI" {
    probe_score_max
  } else {
    0
  }
}

///|
pub fn mmf_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard data.length() >= 8 && data[:4] == b"MMMD" else {
    return Err("mmf: invalid file header")
  }
  let file_end = pb_be32(data, 4).to_int64() + 8L
  guard file_end <= data.length().to_int64() else {
    return Err("mmf: truncated file")
  }
  let end = file_end.to_int()
  let mut track = 8
  while track <= end - 8 &&
        (data[track:track + 4] == b"CNTI" || data[track:track + 4] == b"OPDA") {
    let body = track + 8
    let size = pb_be32(data, track + 4).to_int64()
    guard size <= (end - body).to_int64() else {
      return Err("mmf: truncated metadata chunk")
    }
    track = body + size.to_int()
  }
  guard track <= end - 14 && data[track:track + 3] == b"ATR" else {
    return Err("mmf: missing SMAF audio track")
  }
  let body = track + 8
  let track_size = pb_be32(data, track + 4).to_int64()
  guard track_size >= 6L && track_size <= (end - body).to_int64() else {
    return Err("mmf: invalid audio track size")
  }
  let track_end = body + track_size.to_int()
  let params = data[body + 2].to_int()
  let rate_code = params & 15
  guard data[body] == 0 &&
    (params & 0x70) == 0x10 &&
    rate_code < mmf_rates.length() else {
    return Err("mmf: unsupported SMAF waveform format")
  }
  let rate = mmf_rates[rate_code]
  let channels = (params >> 7) + 1
  for chunk = body + 6; chunk <= track_end - 8; {
    let start = chunk + 8
    let size = pb_be32(data, chunk + 4).to_int64()
    guard size <= (track_end - start).to_int64() else {
      return Err("mmf: truncated audio subchunk")
    }
    if data[chunk:chunk + 3] == b"Awa" {
      guard size > 0L else { return Err("mmf: empty waveform") }
      let frames : Array[RawAudioFrame] = []
      let wave_end = start + size.to_int()
      for pos = start; pos < wave_end; {
        let bytes = (wave_end - pos).min(4096)
        frames.push({
          pos: pos.to_int64(),
          size: bytes,
          pts: (pos - start).to_int64() * 2L / channels.to_int64(),
          duration: bytes * 2 / channels,
          is_keyframe: pos == start,
        })
        continue pos + bytes
      }
      return Ok({
        codec: "adpcm_yamaha",
        profile: "",
        sample_rate: rate,
        channels,
        frame_size: frames[0].duration,
        frames,
        total_samples: size * 2L / channels.to_int64(),
        bit_rate: rate * 4 * channels,
        id3v2_size: 0,
        info_frame_size: 0,
      })
    }
    let tag = data[chunk:chunk + 4]
    guard tag == b"Atsq" || tag == b"AspI" else {
      return Err("mmf: unsupported audio subchunk")
    }
    continue start + size.to_int()
  }
  Err("mmf: missing waveform")
}

