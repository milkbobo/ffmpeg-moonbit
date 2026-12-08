///|
/// Root-package helpers left behind by the 2026-12-08 restricted expansion:
/// the ADPCM predictor state (`AdpcmChannel`), its constructor and the two
/// small clipping helpers are still used by the root game-console ADPCM
/// decoders (`adpcm_thp` / `adpcm_psx` / `adpcm_afc` / `rsd_dsp`), which
/// stay outside the restricted snapshot pending classification. The full
/// shared copy lives in `restricted/shared/adpcm_core.mbt`.

///|
fn adpcm_clip_int16(v : Int32) -> Int32 {
  if v > 32767 {
    32767
  } else if v < -32768 {
    -32768
  } else {
    v
  }
}

///|
fn adpcm_clip(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn adpcm_sign16(v : Int32) -> Int32 {
  if v >= 0x8000 {
    v - 0x10000
  } else {
    v
  }
}

///|
/// Per-channel predictor state. Only `sample1`/`sample2` are written by the
/// root game-console decoders; the other fields exist so the constructor
/// keeps the same shape as the shared original.
pub struct AdpcmChannel {
  predictor : Int32
  step_index : Int32
  step : Int32
  mut sample1 : Int32
  mut sample2 : Int32
  coeff1 : Int32
  coeff2 : Int32
  idelta : Int32
}

///|
fn adpcm_channel_new() -> AdpcmChannel {
  {
    predictor: 0,
    step_index: 0,
    step: 0,
    sample1: 0,
    sample2: 0,
    coeff1: 0,
    coeff2: 0,
    idelta: 0,
  }
}
