// ima_game, moved from libavformat on 2026-12-09 (game/console private
// container; pending review per FORMAT_DISTRIBUTION chapter 4).
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// FFmpeg 9.0.3 kvag.c and apm.c, Copyright (C) 2020 Zane van Iperen.
/// LGPL-2.1-or-later.
pub fn probe_kvag(pd : ProbeData) -> Int32 {
  if pd.buf.length() >= 4 && pd.buf[:4] == b"KVAG" {
    probe_score_extension + 1
  } else {
    0
  }
}

///|
pub fn probe_apm(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 100 &&
    data[:2] == b"\x00\x20" &&
    data[20:24] == b"vs12" &&
    data[96:100] == b"DATA" {
    probe_score_max - 1
  } else {
    0
  }
}

///|
pub fn ima_game_open(data : Bytes, apm~ : Bool) -> Result[RawAudioTrack, String] {
  let view = data[:]
  let (start, rate, channels, declared_size, codec) = if apm {
    guard probe_apm(ProbeData::new(data)) != 0 &&
      wav_u32(view, 16, false) == 80L &&
      wav_u16(view, 14, false) == 4 else {
      return Err("apm: invalid header")
    }
    guard wav_u32(view, 40, false) == 0L else {
      return Err("apm: saved samples are unsupported")
    }
    (
      100,
      wav_u32(view, 4, false),
      wav_u16(view, 2, false),
      wav_u32(view, 28, false),
      "adpcm_ima_apm",
    )
  } else {
    guard data.length() >= 14 && view[:4] == b"KVAG" else {
      return Err("kvag: invalid header")
    }
    (
      14,
      wav_u32(view, 8, false),
      if wav_u16(view, 12, false) == 0 {
        1
      } else {
        2
      },
      wav_u32(view, 4, false),
      "adpcm_ima_ssi",
    )
  }
  guard rate > 0L &&
    rate <= (if apm { 0x0fffffffL } else { 0x7fffffffL }) &&
    (channels == 1 || channels == 2) else {
    return Err("SSI/APM: invalid sample rate or channel count")
  }
  let remaining = data.length() - start
  guard remaining > 0 && (!apm || remaining % channels == 0) else {
    return Err("SSI/APM: missing or incomplete audio payload")
  }
  let frames : Array[RawAudioFrame] = []
  for pos = start; pos < data.length(); {
    let size = (data.length() - pos).min(4096)
    frames.push({
      pos: pos.to_int64(),
      size,
      pts: (pos - start).to_int64() * 2L / channels.to_int64(),
      duration: size * 2 / channels,
      is_keyframe: pos == start,
    })
    continue pos + size
  }
  Ok({
    codec,
    profile: "",
    sample_rate: rate.to_int(),
    channels,
    frame_size: 4096 * 2 / channels,
    frames,
    total_samples: declared_size * 2L / channels.to_int64(),
    bit_rate: (rate * channels.to_int64() * 4L).min(0x7fffffffL).to_int(),
    id3v2_size: 0,
    info_frame_size: 0,
  })
}

