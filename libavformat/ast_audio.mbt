// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt.

///|
/// Write Nintendo AST with signed 16-bit big-endian planar PCM and no loop.
pub fn DecodedAudio::to_ast(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.channels <= 256 && self.sample_rate > 0 else {
    raise DecodeError("ast: invalid sample rate or channel count")
  }
  let frames = self.samples[0].length()
  guard frames > 0 else { raise DecodeError("ast: no audio samples") }
  let packet_frames = 1024
  let packets = (frames - 1) / packet_frames + 1
  let size = frames.to_int64() * self.channels.to_int64() * 2L +
    packets.to_int64() * 32L
  guard size <= 0x7fffffffL - 64L else {
    raise DecodeError("ast: PCM exceeds output buffer limit")
  }
  let out : Array[Byte] = Array(capacity=64 + size.to_int())
  wav_mux_tag(out, "STRM")
  aiff_mux_u32be(out, size.to_int().reinterpret_as_uint())
  aiff_mux_u16be(out, 1)
  aiff_mux_u16be(out, 16)
  aiff_mux_u16be(out, self.channels)
  aiff_mux_u16be(out, 0)
  aiff_mux_u32be(out, self.sample_rate.reinterpret_as_uint())
  aiff_mux_u32be(out, frames.reinterpret_as_uint())
  aiff_mux_u32be(out, 0U)
  aiff_mux_u32be(out, frames.reinterpret_as_uint())
  aiff_mux_u32be(out, (frames.min(packet_frames) * 2).reinterpret_as_uint())
  aiff_mux_u32be(out, 0U)
  wav_mux_u32(out, 0x7fU)
  for _ in 44..<64 {
    out.push(0)
  }
  for start = 0; start < frames; {
    let count = (frames - start).min(packet_frames)
    wav_mux_tag(out, "BLCK")
    aiff_mux_u32be(out, (count * 2).reinterpret_as_uint())
    for _ in 0..<24 {
      out.push(0)
    }
    for plane in self.samples {
      for frame in start..<(start + count) {
        aiff_mux_u16be(out, playback_pcm_quantize(plane[frame], 16))
      }
    }
    continue start + count
  }
  Bytes::from_array(out)
}
