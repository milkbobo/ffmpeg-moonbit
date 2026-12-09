// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt.

///|
/// Write an audio-only Loki SMJPEG file with signed 16-bit little-endian PCM.
pub fn DecodedAudio::to_smjpeg_pcm(
  self : DecodedAudio,
) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("SMJPEG PCM export requires mono or stereo")
  }
  guard self.sample_rate > 0 && self.sample_rate <= 65535 else {
    raise DecodeError("SMJPEG PCM export requires a 16-bit sample rate")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let frames = samples.length() / self.channels
  guard frames > 0 else { raise DecodeError("SMJPEG PCM: no audio samples") }
  let rate = self.sample_rate.to_int64()
  let packet_frames = 1024
  let last_start = (frames - 1) / packet_frames * packet_frames
  let duration = (last_start.to_int64() * 1000L + rate / 2L) / rate +
    ((frames - last_start).to_int64() * 1000L + rate / 2L) / rate
  guard duration <= 0xffffffffL else {
    raise DecodeError("SMJPEG PCM duration exceeds header range")
  }
  let out = smjpeg_magic.to_array()
  aiff_mux_u32be(out, 0U)
  aiff_mux_u32be(out, duration.to_int().reinterpret_as_uint())
  wav_mux_tag(out, "_SND")
  aiff_mux_u32be(out, 8U)
  aiff_mux_u16be(out, self.sample_rate)
  out.push(16)
  out.push(self.channels.to_byte())
  wav_mux_tag(out, "NONE")
  wav_mux_tag(out, "HEND")
  for start = 0; start < frames; {
    let count = (frames - start).min(packet_frames)
    let pts = (start.to_int64() * 1000L + rate / 2L) / rate
    wav_mux_tag(out, "sndD")
    aiff_mux_u32be(out, pts.to_int().reinterpret_as_uint())
    aiff_mux_u32be(out, (count * self.channels * 2).reinterpret_as_uint())
    for i in (start * self.channels)..<((start + count) * self.channels) {
      wav_mux_u16(out, samples[i])
    }
    continue start + count
  }
  wav_mux_tag(out, "DONE")
  Bytes::from_array(out)
}
