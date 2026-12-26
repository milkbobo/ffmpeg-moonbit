// SBC export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
/// Encode mono or stereo as a raw SBC stream, or mono as mSBC. SBC keeps
/// the input rate, which must be 16, 32, 44.1 or 48 kHz; mSBC resamples to
/// 16 kHz. Only whole frames are written, as FFmpeg does, so an incomplete
/// final frame is dropped.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_sbc(
  self : DecodedAudio,
  msbc~ : Bool = false,
) -> Bytes raise MediaError {
  if msbc {
    guard self.channels == 1 else {
      raise UnsupportedCodec("mSBC export requires a mono track")
    }
  } else {
    guard self.channels == 1 || self.channels == 2 else {
      raise UnsupportedCodec("SBC export requires mono or stereo")
    }
  }
  let audio = if msbc && self.sample_rate != 16000 {
    self.resample_to(16000)
  } else {
    self
  }
  let samples = @swr.swr_flt_planar_to_s16(audio.samples, audio.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  match
    @libavcodec.encode_sbc(samples[:], audio.sample_rate, audio.channels, msbc~) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
