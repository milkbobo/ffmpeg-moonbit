///|
/// Write native SoX signed 32-bit PCM in the requested byte order.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_sox(
  self : DecodedAudio,
  big_endian~ : Bool = false,
) -> Bytes raise MediaError {
  guard self.sample_rate > 0 &&
    self.channels >= 1 &&
    self.channels <= 65535 &&
    !self.samples[0].is_empty() else {
    raise DecodeError("sox: invalid stream parameters or no audio samples")
  }
  let frames = self.samples[0].length()
  let samples = frames.to_int64() * self.channels.to_int64()
  guard samples <= (0x7fffffffL - 32L) / 4L else {
    raise DecodeError("sox: PCM exceeds output buffer limit")
  }
  let out : Array[Byte] = Array(capacity=samples.to_int() * 4)
  for frame in 0..<frames {
    for plane in self.samples {
      wav_mux_w32(
        out,
        playback_pcm_quantize(plane[frame], 32).reinterpret_as_uint(),
        big_endian,
      )
    }
  }
  match
    @format_encode.sox_write_pcm(
      Bytes::from_array(out[:])[:],
      self.sample_rate,
      self.channels,
      big_endian~,
    ) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
