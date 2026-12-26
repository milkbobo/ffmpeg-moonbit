///|
/// Index raw aptX-family blocks without interpreting their payload.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn aptx_index_blocks(
  data : Bytes,
  codec : String,
  sample_rate : Int32,
  block_size : Int32,
) -> Result[RawAudioTrack, String] {
  guard sample_rate > 0 else { return Err("aptx: invalid sample rate") }
  guard block_size > 0 && block_size <= 0x7fffff else {
    return Err("aptx: invalid block size")
  }
  guard !data.is_empty() && data.length() % block_size == 0 else {
    return Err("aptx: empty stream or incomplete block")
  }
  let packet_size = block_size * 256
  let frames : Array[RawAudioFrame] = []
  for pos = 0; pos < data.length(); {
    let size = packet_size.min(data.length() - pos)
    frames.push({
      pos: pos.to_int64(),
      size,
      pts: (pos / block_size).to_int64() * 4L,
      duration: size / block_size * 4,
      is_keyframe: true,
    })
    continue pos + size
  }
  Ok({
    codec,
    profile: "",
    sample_rate,
    channels: 2,
    frame_size: 1024,
    frames,
    total_samples: (data.length() / block_size).to_int64() * 4L,
    bit_rate: (sample_rate.to_int64() * block_size.to_int64() * 2L)
    .min(2147483647L)
    .to_int(),
    id3v2_size: 0,
    info_frame_size: 0,
  })
}
