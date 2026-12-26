///|
/// Write little-endian IRCAM with the specified PCM or G.711 codec.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_ircam(
  self : DecodedAudio,
  codec~ : String = "pcm_s16le",
) -> Bytes raise MediaError {
  guard @format_encode.ircam_pcm_encoding(codec) is Some((_, width)) else {
    raise UnsupportedCodec("IRCAM export: " + codec)
  }
  let rate = Float::from_int(self.sample_rate)
  guard rate >= 1.0F &&
    rate.to_double() <= 2147483647.0 &&
    self.channels >= 1 &&
    self.channels <= 512 else {
    raise DecodeError("ircam: invalid sample rate or channel count")
  }
  let frames = self.samples[0].length()
  let payload = frames.to_int64() * self.channels.to_int64() * width.to_int64()
  guard payload <= 0x7fffffffL - ircam_header_size.to_int64() else {
    raise DecodeError("ircam: PCM exceeds output buffer limit")
  }
  let out : Array[Byte] = Array(capacity=payload.to_int())
  if codec == "pcm_alaw" || codec == "pcm_mulaw" {
    let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
      error => raise DecodeError(error.to_string())
    }
    let encoded = if codec == "pcm_alaw" {
      @libavcodec.pcm_alaw_encode(samples[:])
    } else {
      @libavcodec.pcm_mulaw_encode(samples[:])
    }
    for byte in encoded {
      out.push(byte)
    }
  } else {
    for frame in 0..<frames {
      for plane in self.samples {
        let sample = plane[frame]
        match codec {
          "pcm_f32le" =>
            wav_mux_u32(out, Float::from_double(sample).reinterpret_as_uint())
          "pcm_f64le" =>
            wav_mux_u64(
              out,
              sample.reinterpret_as_uint64().reinterpret_as_int64(),
            )
          _ => {
            let quantized = playback_pcm_quantize(sample, width * 8)
            for byte in 0..<width {
              out.push((quantized >> (8 * byte)).to_byte())
            }
          }
        }
      }
    }
  }
  match
    @format_encode.ircam_write_pcm(
      Bytes::from_array(out[:])[:],
      self.sample_rate,
      self.channels,
      codec~,
    ) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
