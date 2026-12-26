// AC-3 MPEG-TS export entry (`DecodedAudio` facade API). The AC-3 remux
// logic (`av_ts_mux_ac3`) moved to `pending_review/format_encode` on
// 2026-12-09; the generic MPEG-TS writer lives in `patented/format_encode`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2003 Fabrice Bellard

///|
/// Encode PCM as AC-3 in audio-only MPEG-TS at the source sample rate.
///
/// ```mbt check
/// test {
///   let wav = @libavformat.wav_muxer_new(48000, 1, 16).unwrap()
///   wav.write_samples([0][:])
///   let source = @libavformat.decode_audio_file(wav.finish())
///   let audio = @libavformat.decode_audio_file(source.to_ts_ac3())
///   assert_eq(audio.sample_rate(), 48000)
/// }
/// ```
pub fn DecodedAudio::to_ts_ac3(self : DecodedAudio) -> Bytes raise MediaError {
  match av_ts_mux_ac3(self.to_ac3()) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
/// Encode planar PCM as raw E-AC-3 syncframes at the source sample rate.
pub fn DecodedAudio::to_eac3(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.channels <= 6 else {
    raise UnsupportedCodec("E-AC-3 export requires 1–6 channels")
  }
  match
    @ac3_encode.eac3_encode_planar_pcm(
      self.samples,
      self.sample_rate,
      self.channel_mask,
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
/// Encode PCM as E-AC-3 in audio-only MPEG-TS at the source sample rate.
pub fn DecodedAudio::to_ts_eac3(self : DecodedAudio) -> Bytes raise MediaError {
  match av_ts_mux_eac3(self.to_eac3()) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
