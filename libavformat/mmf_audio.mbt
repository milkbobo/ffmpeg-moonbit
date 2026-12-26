// MMF export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mmf_write_gate(out : Array[Byte], ticks : Int32) -> Unit {
  if ticks < 128 {
    out.push(ticks.to_byte())
  } else {
    let value = ticks - 128
    out.push((0x80 | (value >> 7)).to_byte())
    out.push((value & 0x7f).to_byte())
  }
}

///|
/// Encode one mono or stereo Yamaha ADPCM waveform in a SMAF audio track.
/// The last 1024-byte ADPCM block is padded with silence.
pub fn DecodedAudio::to_mmf(self : DecodedAudio) -> Bytes raise MediaError {
  let channels = self.channels
  guard channels == 1 || channels == 2 else {
    raise UnsupportedCodec("MMF export requires mono or stereo")
  }
  let rate = self.sample_rate
  let mut rate_code = 0
  while rate_code < mmf_rates.length() && mmf_rates[rate_code] != rate {
    rate_code += 1
  }
  guard rate_code < mmf_rates.length() else {
    raise DecodeError(
      "MMF export requires 4000, 8000, 11025, 22050 or 44100 Hz",
    )
  }
  let frames = self.samples[0].length()
  guard frames > 0 else { raise DecodeError("MMF: no audio samples") }
  let block_samples = 2048 / channels
  let payload_size = ((frames - 1).to_int64() / block_samples.to_int64() + 1L) *
    1024L
  let gate = payload_size * 500L / rate.to_int64()
  guard gate <= 16511L else {
    raise DecodeError("MMF waveform exceeds the two-byte SMAF gate time")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match
    @libavcodec.encode_adpcm_wav(samples[:], "adpcm_yamaha", channels) {
    Ok(encoded) => encoded.payload
    Err(error) => raise DecodeError(error)
  }

  let out = b"MMMD".to_array()
  let track_size = 6 + 8 + 16 + 8 + payload.length()
  aiff_mux_u32be(out, (13 + 16 + 8 + track_size).reinterpret_as_uint())
  wav_mux_tag(out, "CNTI")
  aiff_mux_u32be(out, 5U)
  out.append([0, 1, 1, 0, 0])
  wav_mux_tag(out, "OPDA")
  aiff_mux_u32be(out, 8U)
  wav_mux_tag(out, "VN:Lavf,")
  wav_mux_tag(out, "ATR\u0000")
  aiff_mux_u32be(out, track_size.reinterpret_as_uint())
  let stereo = channels - 1
  out.append([0, 0, (stereo * 128 + 16 + rate_code).to_byte(), 0, 2, 2])
  wav_mux_tag(out, "Atsq")
  aiff_mux_u32be(out, 16U)
  let sequence_end = out.length() + 16
  out.push(0)
  out.push((stereo * 64 + 1).to_byte())
  mmf_write_gate(out, gate.to_int())
  mmf_write_gate(out, gate.to_int())
  out.append([0xff, 0])
  while out.length() < sequence_end {
    out.push(0)
  }
  wav_mux_tag(out, "Awa\u0001")
  aiff_mux_u32be(out, payload.length().reinterpret_as_uint())
  for byte in payload {
    out.push(byte)
  }
  Bytes::from_array(out)
}
