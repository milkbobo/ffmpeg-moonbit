///|
/// A RIFF/WAVE stream with tightly packed, interleaved integer PCM samples.
/// Eight-bit samples are unsigned. Wider samples are little-endian signed.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub(all) struct PcmWave {
  channels : Int32
  sample_rate : Int32
  bits_per_sample : Int32
  samples : BytesView
}

///|
pub fn pcm_frame_size(
  channels : Int32,
  rate : Int32,
  bits : Int32,
) -> Result[Int32, String] {
  guard channels > 0 && channels <= 65535 && rate > 0 else {
    return Err("WAV: invalid channel count or sample rate")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    return Err("WAV: integer PCM must use 8, 16, 24 or 32 bits")
  }
  let frame_size = channels * (bits / 8)
  guard frame_size <= 65535 &&
    rate.to_int64() * frame_size.to_int64() <= 0xffffffffL else {
    return Err("WAV: block alignment or byte rate exceeds the RIFF field size")
  }
  Ok(frame_size)
}
