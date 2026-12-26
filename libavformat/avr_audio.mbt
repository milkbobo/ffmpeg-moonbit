// Export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
/// Write AVR PCM in mono or stereo, with looping disabled.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_avr(
  self : DecodedAudio,
  bits~ : Int32 = 16,
  signed~ : Bool = true,
) -> Bytes raise MediaError {
  let channels = self.channels
  let rate = self.sample_rate
  guard (bits == 8 || bits == 16) &&
    (channels == 1 || channels == 2) &&
    rate > 0 &&
    rate <= 0xffffff else {
    raise UnsupportedCodec(
      "AVR export requires 8- or 16-bit mono/stereo PCM and a 24-bit sample rate",
    )
  }
  let frames = self.samples[0].length()
  let size = frames.to_int64() * channels.to_int64() * (bits / 8).to_int64()
  guard frames > 0 && size <= (0x7fffffff - avr_header_size).to_int64() else {
    raise DecodeError("avr: invalid PCM payload length")
  }
  let out : Array[Byte] = Array(capacity=avr_header_size + size.to_int())
  wav_mux_tag(out, "2BIT")
  for _ in 0..<8 {
    out.push(0)
  } // sample name
  aiff_mux_u16be(out, if channels == 2 { 0xffff } else { 0 })
  aiff_mux_u16be(out, bits)
  aiff_mux_u16be(out, if signed { 0xffff } else { 0 })
  aiff_mux_u16be(out, 0) // no loop
  aiff_mux_u16be(out, 0xffff) // no MIDI note
  aiff_mux_u32be(out, rate.reinterpret_as_uint())
  aiff_mux_u32be(out, frames.reinterpret_as_uint())
  aiff_mux_u32be(out, 0U)
  aiff_mux_u32be(out, frames.reinterpret_as_uint())
  for _ in out.length()..<avr_header_size {
    out.push(0)
  }
  let offset = if signed { 0 } else { 1 << (bits - 1) }
  for frame in 0..<frames {
    for plane in self.samples {
      let sample = playback_pcm_quantize(plane[frame], bits) + offset
      if bits == 8 {
        out.push(sample.to_byte())
      } else {
        aiff_mux_u16be(out, sample)
      }
    }
  }
  Bytes::from_array(out)
}
