// Export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
/// Write mono or stereo Amiga MAUD with integer PCM or G.711.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_maud(
  self : DecodedAudio,
  codec~ : String = "pcm_s16be",
) -> Bytes raise MediaError {
  let (width, compression) = match codec {
    "pcm_u8" => (1, 0)
    "pcm_s16be" => (2, 0)
    "pcm_alaw" => (1, 2)
    "pcm_mulaw" => (1, 3)
    _ => raise UnsupportedCodec("MAUD export: " + codec)
  }
  let channels = self.channels
  guard (channels == 1 || channels == 2) && self.sample_rate > 0 else {
    raise UnsupportedCodec(
      "MAUD export requires mono or stereo and a valid sample rate",
    )
  }
  let frames = self.samples[0].length()
  let samples = frames.to_int64() * channels.to_int64()
  let size = samples * width.to_int64()
  let pad = size & 1L
  guard frames > 0 && size + pad <= 0x7fffffffL - 60L else {
    raise DecodeError("maud: invalid audio payload size")
  }
  let out : Array[Byte] = Array(capacity=60 + (size + pad).to_int())
  wav_mux_tag(out, "FORM")
  aiff_mux_u32be(out, (52L + size + pad).to_int().reinterpret_as_uint())
  wav_mux_tag(out, "MAUD")
  wav_mux_tag(out, "MHDR")
  aiff_mux_u32be(out, 32U)
  aiff_mux_u32be(out, samples.to_int().reinterpret_as_uint())
  aiff_mux_u16be(out, width * 8)
  aiff_mux_u16be(out, if compression == 0 { width * 8 } else { 16 })
  aiff_mux_u32be(out, self.sample_rate.reinterpret_as_uint())
  aiff_mux_u16be(out, 1) // sample clock divisor
  aiff_mux_u16be(out, channels - 1)
  aiff_mux_u16be(out, channels)
  aiff_mux_u16be(out, compression)
  for _ in 0..<12 {
    out.push(0)
  }
  wav_mux_tag(out, "MDAT")
  aiff_mux_u32be(out, size.to_int().reinterpret_as_uint())
  if compression == 0 {
    for frame in 0..<frames {
      for plane in self.samples {
        let sample = playback_pcm_quantize(plane[frame], width * 8)
        if width == 1 {
          out.push((sample + 128).to_byte())
        } else {
          aiff_mux_u16be(out, sample)
        }
      }
    }
  } else {
    let s16 = @swr.swr_flt_planar_to_s16(self.samples, channels) catch {
      error => raise DecodeError(error.to_string())
    }
    let payload = if compression == 2 {
      @libavcodec.pcm_alaw_encode(s16[:])
    } else {
      @libavcodec.pcm_mulaw_encode(s16[:])
    }
    for byte in payload {
      out.push(byte)
    }
  }
  if pad != 0L {
    out.push(0)
  }
  Bytes::from_array(out)
}
