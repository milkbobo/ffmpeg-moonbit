// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// DFPWM1a decoder from FFmpeg 9.0.3 `dfpwmdec.c`.
/// Copyright (c) 2022 Jack Bruienne and (c) 2012, 2016 Ben Russell.
/// This port is LGPL-2.1-or-later.
pub struct DfpwmDecoder {
  priv predictor : @shared.DfpwmPredictor
  mut filtered_charge : Int32
}

///|
/// Start decoding a DFPWM1a stream. Reuse the decoder across packets.
pub fn DfpwmDecoder::new() -> DfpwmDecoder {
  { predictor: @shared.DfpwmPredictor::new(), filtered_charge: 0, }
}

///|
/// Decode LSB-first DFPWM1a to eight unsigned 8-bit PCM samples per byte.
pub fn DfpwmDecoder::decode(self : DfpwmDecoder, data : BytesView) -> Bytes {
  let predictor = self.predictor
  Bytes::makei(data.length() * 8, i => {
    let target = if ((data[i / 8].to_int() >> (i % 8)) & 1) != 0 {
      127
    } else {
      -128
    }
    let old_charge = predictor.charge
    let changed = target != predictor.target
    predictor.update(target)
    let antijerk = if changed {
      (predictor.charge + old_charge + 1) >> 1
    } else {
      predictor.charge
    }
    self.filtered_charge += (140 * (antijerk - self.filtered_charge) + 128) >> 8
    (self.filtered_charge + 128).to_byte()
  })
}
