// ALP container reader.
// Based on FFmpeg n9.0.3 libavformat/alp.c.
// Copyright (c) 2020 Zane van Iperen.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn probe_alp(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 14 &&
    data[:4] == b"ALP " &&
    data[8:14] == b"ADPCM\x00" &&
    (data[4:8] == b"\x08\x00\x00\x00" || data[4:8] == b"\x0c\x00\x00\x00") {
    probe_score_max - 1
  } else {
    0
  }
}

///|
pub fn alp_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard probe_alp(ProbeData::new(data)) != 0 else {
    return Err("alp: invalid header")
  }
  let pcm = data[4] == b'\x0c'
  let start = if pcm { 20 } else { 16 }
  guard data.length() > start else { return Err("alp: missing audio payload") }
  let rate = if pcm { wav_u32(data[:], 16, false) } else { 22050L }
  guard rate >= 1L && rate <= 44100L else {
    return Err("alp: invalid sample rate")
  }
  let channels = data[15].to_int()
  guard channels == 1 || channels == 2 else {
    return Err("alp: expected mono or stereo")
  }
  let payload_size = data.length() - start
  guard payload_size % channels == 0 else {
    return Err("alp: incomplete channel pair")
  }
  let packet_size = 4096
  let frames : Array[RawAudioFrame] = []
  for pos = start; pos < data.length(); {
    let size = packet_size.min(data.length() - pos)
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
    codec: "adpcm_ima_alp",
    profile: "",
    sample_rate: rate.to_int(),
    channels,
    frame_size: packet_size * 2 / channels,
    frames,
    total_samples: payload_size.to_int64() * 2L / channels.to_int64(),
    bit_rate: rate.to_int() * channels * 4,
    id3v2_size: 0,
    info_frame_size: 0,
  })
}
