// Moved to the restricted shared package on 2026-12-08.
///|
/// DFPWM1a predictor core shared by both decoder and encoder, from FFmpeg
/// 9.0.3 `dfpwmdec.c` and `dfpwmenc.c`.
/// Copyright (c) 2022 Jack Bruienne and (c) 2012, 2016 Ben Russell.
/// This port is LGPL-2.1-or-later.
pub(all) struct DfpwmPredictor {
  mut charge : Int32
  mut strength : Int32
  mut target : Int32
}

///|
pub fn DfpwmPredictor::new() -> DfpwmPredictor {
  { charge: 0, strength: 0, target: -128, }
}

///|
pub fn DfpwmPredictor::update(self : DfpwmPredictor, target : Int32) -> Unit {
  let charge = self.charge +
    ((self.strength * (target - self.charge) + 512) >> 10)
  self.charge = if charge == self.charge && charge != target {
    charge + (if target == 127 { 1 } else { -1 })
  } else {
    charge
  }
  self.strength = if target == self.target {
    (self.strength + 1).clamp(min=8, max=1023)
  } else {
    (self.strength - 1).max(8)
  }
  self.target = target
}
