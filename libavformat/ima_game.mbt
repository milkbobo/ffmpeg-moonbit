// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt.

///|
/// Write Simon & Schuster KVAG, or Rayman 2 APM with apm=true.
/// Both formats preserve the decoded mono or stereo track's sample rate.
pub fn DecodedAudio::to_ima_game(
  self : DecodedAudio,
  apm~ : Bool = false,
) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("SSI/APM export requires mono or stereo")
  }
  let rate = self.sample_rate
  guard rate > 0 && (!apm || rate <= 0x0fffffff) else {
    raise DecodeError("SSI/APM: invalid sample rate")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match
    @libavcodec.encode_ima_game(samples[:], self.channels, apm~) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
  let out : Array[Byte] = []
  let size = payload.length().reinterpret_as_uint()
  if apm {
    wav_mux_u16(out, 0x2000)
    wav_mux_u16(out, self.channels)
    wav_mux_u32(out, rate.reinterpret_as_uint())
    wav_mux_u32(out, (rate * self.channels * 2).reinterpret_as_uint())
    wav_mux_u16(out, 1024)
    wav_mux_u16(out, 4)
    wav_mux_u32(out, 80U)
    wav_mux_tag(out, "vs12")
    wav_mux_u32(out, size + 100U)
    wav_mux_u32(out, size)
    wav_mux_u32(out, 0xffffffffU)
    for _ in 0..<60 {
      out.push(0)
    }
    wav_mux_tag(out, "DATA")
  } else {
    wav_mux_tag(out, "KVAG")
    wav_mux_u32(out, size)
    wav_mux_u32(out, rate.reinterpret_as_uint())
    wav_mux_u16(out, self.channels - 1)
  }
  for b in payload {
    out.push(b)
  }
  Bytes::from_array(out)
}
