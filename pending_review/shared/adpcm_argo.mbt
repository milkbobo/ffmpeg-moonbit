///|
/// Argonaut Games ADPCM predictor shared by decoder and encoder.
///
/// Copyright (c) 2001-2003 The FFmpeg project
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn argo_predict(
  state : @restricted_shared.AdpcmChannel,
  second_order : Bool,
) -> Int32 {
  if second_order {
    2 * state.sample1 - state.sample2
  } else {
    state.sample1
  }
}

///|
/// Argonaut Games ADPCM expander shared by decoder and encoder.
pub fn argo_expand(
  state : @restricted_shared.AdpcmChannel,
  code : Int32,
  shift : Int32,
  second_order : Bool,
) -> Int32 {
  let signed = if code < 8 { code } else { code - 16 }
  let sample = @restricted_shared.adpcm_clip_int16(
    argo_predict(state, second_order) + (signed << (shift - 2)),
  )
  state.sample2 = state.sample1
  state.sample1 = sample
  sample
}
