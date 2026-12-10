// Moved to the restricted audio_encode package on 2026-12-08.
///|
/// DFPWM1a encoder from FFmpeg 9.0.3 `dfpwmenc.c`.
/// Copyright (c) 2022 Jack Bruienne and (c) 2012, 2016 Ben Russell.
/// This port is LGPL-2.1-or-later.

///|
/// Encode unsigned 8-bit PCM to LSB-first DFPWM1a, padding the last byte
/// with encoded silence. Each call starts a fresh stream.
pub fn encode_dfpwm(samples : BytesView) -> Bytes {
  let predictor = @shared.DfpwmPredictor::new()
  Bytes::makei(
    samples.length() / 8 + (if samples.length() % 8 == 0 { 0 } else { 1 }),
    i => {
      let mut code = 0
      for bit in 0..<8 {
        let index = i * 8 + bit
        let sample = if index < samples.length() {
          samples[index].to_int() - 128
        } else {
          0
        }
        let high = sample > predictor.charge || sample == 127
        if high {
          code = code | (1 << bit)
        }
        predictor.update(if high { 127 } else { -128 })
      }
      code.to_byte()
    },
  )
}
