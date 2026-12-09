// ALP-specific IMA predictor shared by the reading and writing packages.

///|
/// IMA ALP nibble expander shared by decoder and encoder.
pub fn alp_expand(
  state : @restricted_shared.AdpcmChannel,
  code : Int32,
) -> Int32 {
  let step = @restricted_shared.adpcm_step_table[state.step_index]
  let magnitude = (step * (code & 7)) >> 2
  let delta = if code < 8 { magnitude } else { -magnitude }
  state.predictor = @restricted_shared.adpcm_clip_int16(state.predictor + delta)
  state.step_index = @restricted_shared.adpcm_clip(
    state.step_index + @restricted_shared.adpcm_index_table[code],
    0,
    88,
  )
  state.predictor
}
