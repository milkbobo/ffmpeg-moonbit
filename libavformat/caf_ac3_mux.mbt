// AC-3 CAF export entry (`DecodedAudio` facade API). The CAF remux logic
// (`av_caf_mux_ac3`) and the AC-3 channel mask helper moved out on
// 2026-12-09: the remux entry to `pending_review/format_encode`, the channel
// mask to `pending_review/ac3_shared`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Encode PCM as AC-3 in CAF, with the encoder delay and padding in the packet table.
pub fn DecodedAudio::to_caf_ac3(self : DecodedAudio) -> Bytes raise MediaError {
  let raw = self.to_ac3()
  match
    av_caf_mux_ac3(
      raw,
      priming=ac3_pcm_priming,
      valid_frames=self.samples[0].length().to_int64(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
let ac3_pcm_priming : Int32 = 256

///|
/// Encode planar PCM as raw AC-3 syncframes at the source sample rate.
/// The output includes 256 samples of encoder delay and final frame padding.
pub fn DecodedAudio::to_ac3(self : DecodedAudio) -> Bytes raise MediaError {
  let defaults : FixedArray[UInt32] = [4U, 3U, 7U, 0x107U, 0x607U, 0x60fU]
  guard self.channels >= 1 && self.channels <= defaults.length() else {
    raise UnsupportedCodec("AC-3 export requires 1–6 channels")
  }
  let channels = self.channels
  let mask = if self.channel_mask.popcnt() == channels {
    self.channel_mask
  } else {
    defaults[channels - 1]
  }
  let frames = self.samples[0].length()
  guard frames > 0 && frames <= 0x7fffffff - ac3_pcm_priming - 1535 else {
    raise DecodeError("ac3: invalid PCM length")
  }
  let padded = (frames + ac3_pcm_priming + 1535) / 1536 * 1536
  let pcm = self.samples.map(plane => {
    FixedArray::makei(padded, i => {
      if i < frames {
        playback_pcm_quantize(plane[i], 32)
      } else {
        0
      }
    })
  })
  match
    @libavcodec.ff_ac3_fixed_encode_stream(
      pcm,
      self.sample_rate,
      0,
      mask.reinterpret_as_int(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
