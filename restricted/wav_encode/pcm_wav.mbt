///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn pcm_write_le(out : Array[Byte], value : Int64, bytes : Int32) -> Unit {
  for i in 0..<bytes {
    out.push((value >> (i * 8)).to_byte())
  }
}

///|
pub fn pcm_wav_write(wave : @shared.PcmWave) -> Result[Bytes, String] {
  let frame_size = match
    @shared.pcm_frame_size(
      wave.channels,
      wave.sample_rate,
      wave.bits_per_sample,
    ) {
    Ok(size) => size
    Err(error) => return Err(error)
  }
  let size = wave.samples.length()
  let pad = size & 1
  guard size.to_int64() + 44 + pad.to_int64() <= 0x7fffffffL &&
    size % frame_size == 0 else {
    return Err(
      "WAV: PCM length exceeds RIFF capacity or contains a partial frame",
    )
  }
  let out = b"RIFF".to_array()
  pcm_write_le(out, size.to_int64() + pad.to_int64() + 36, 4)
  out.append(b"WAVEfmt ".to_array()[:])
  pcm_write_le(out, 16, 4)
  pcm_write_le(out, 1, 2)
  pcm_write_le(out, wave.channels.to_int64(), 2)
  pcm_write_le(out, wave.sample_rate.to_int64(), 4)
  pcm_write_le(out, wave.sample_rate.to_int64() * frame_size.to_int64(), 4)
  pcm_write_le(out, frame_size.to_int64(), 2)
  pcm_write_le(out, wave.bits_per_sample.to_int64(), 2)
  out.append(b"data".to_array()[:])
  pcm_write_le(out, size.to_int64(), 4)
  for sample in wave.samples {
    out.push(sample)
  }
  if pad != 0 {
    out.push(b'\x00')
  }
  Ok(Bytes::from_array(out))
}
