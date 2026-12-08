// Moved to the restricted shared package on 2026-12-08.
///|
/// ADPCM block decoders ported from FFmpeg 9.0.3 `libavcodec/adpcm.c` and
/// `adpcm_data.c`: IMA WAV, Microsoft ADPCM, Yamaha ADPCM, Dialogic OKI IMA,
/// Creative Technology and IMA QuickTime.
///
/// `AdpcmDecoder` keeps the per-channel predictor/step state across blocks
/// (Yamaha, OKI and Creative carry it between blocks; IMA/MS re-initialize it from
/// each block header). Output is interleaved S16, matching FFmpeg's decoded
/// PCM bit for bit (32-bit integer arithmetic throughout).
///
/// Scope: IMA WAV at 2-5 bits per code (the usual 4), MS ADPCM at 1-6
/// channels, Yamaha and OKI at 1-2 channels, IMA QuickTime at 1-8 channels.
/// Other ADPCM variants of the C file are not ported.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// `ff_adpcm_index_table`.
pub let adpcm_index_table : FixedArray[Int32] = [
  -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8,
]

///|
/// `ff_adpcm_step_table`.
pub let adpcm_step_table : FixedArray[Int32] = [
  7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50,
  55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279,
  307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282,
  1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871,
  5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
  18500, 20350, 22385, 24623, 27086, 29794, 32767,
]

///|
/// `ff_adpcm_AdaptationTable`.
pub let adpcm_adaptation_table : FixedArray[Int32] = [
  230, 230, 230, 230, 307, 409, 512, 614, 768, 614, 512, 409, 307, 230, 230, 230,
]

///|
/// `ff_adpcm_AdaptCoeff1` (already divided by 4).
pub let adpcm_coeff1 : FixedArray[Int32] = [64, 128, 0, 48, 60, 115, 98]

///|
/// `ff_adpcm_AdaptCoeff2` (already divided by 4).
pub let adpcm_coeff2 : FixedArray[Int32] = [0, -64, 0, 16, 0, -52, -58]

///|
/// `ff_adpcm_yamaha_indexscale`.
pub let adpcm_yamaha_indexscale : FixedArray[Int32] = [
  230, 230, 230, 230, 307, 409, 512, 614, 230, 230, 230, 230, 307, 409, 512, 614,
]

///|
/// `ff_adpcm_yamaha_difflookup`.
pub let adpcm_yamaha_difflookup : FixedArray[Int32] = [
  1, 3, 5, 7, 9, 11, 13, 15, -1, -3, -5, -7, -9, -11, -13, -15,
]

///|
/// `oki_step_table` (Dialogic OKI IMA; the predictor is 12-bit).
pub let adpcm_oki_step_table : FixedArray[Int32] = [
  16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97,
  107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449,
  494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552,
]

///|
/// `ff_adpcm_ima_block_sizes` / `ff_adpcm_ima_block_samples`, indexed by
/// `bits_per_coded_sample - 2` (2-, 3-, 4- and 5-bit IMA WAV codes).
pub let adpcm_ima_block_sizes : FixedArray[Int32] = [4, 12, 4, 20]

///|
pub let adpcm_ima_block_samples : FixedArray[Int32] = [16, 32, 8, 32]

///|
/// Number of samples per channel in an IMA WAV or Microsoft ADPCM block.
/// A truncated header or invalid format yields zero.
pub fn adpcm_wav_block_samples(
  codec : String,
  bytes : Int32,
  channels : Int32,
  bits : Int32,
) -> Int32 {
  guard channels >= 1 && channels <= 8 else { return 0 }
  match codec {
    "adpcm_ima_wav" if bits >= 2 && bits <= 5 && bytes >= 4 * channels =>
      1 +
      (bytes - 4 * channels) /
      (adpcm_ima_block_sizes[bits - 2] * channels) *
      adpcm_ima_block_samples[bits - 2]
    "adpcm_ms" if channels <= 6 && bytes >= 7 * channels =>
      ((bytes - 7 * channels).to_int64() * 2L / channels.to_int64()).to_int() +
      2
    _ => 0
  }
}

///|
/// `adpcm_index_table2` / `adpcm_index_table3` / `adpcm_index_table5`: the
/// step index change per 2-, 3- and 5-bit code (the 4-bit one is
/// `adpcm_index_table`).
pub let adpcm_index_table2 : FixedArray[Int32] = [-1, 2, -1, 2]

///|
pub let adpcm_index_table3 : FixedArray[Int32] = [-1, -1, 1, 2, -1, -1, 1, 2]

///|
pub let adpcm_index_table5 : FixedArray[Int32] = [
  -1, -1, -1, -1, -1, -1, -1, -1, 1, 2, 4, 6, 8, 10, 13, 16, -1, -1, -1, -1, -1,
  -1, -1, -1, 1, 2, 4, 6, 8, 10, 13, 16,
]

///|
/// C integer division truncates toward zero.
pub fn adpcm_div_trunc(a : Int32, b : Int32) -> Int32 {
  if a >= 0 {
    a / b
  } else {
    -(-a / b)
  }
}

///|
pub fn adpcm_clip_int16(v : Int32) -> Int32 {
  if v > 32767 {
    32767
  } else if v < -32768 {
    -32768
  } else {
    v
  }
}

///|
pub fn adpcm_clip(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
pub fn adpcm_sign16(v : Int32) -> Int32 {
  if v >= 0x8000 {
    v - 0x10000
  } else {
    v
  }
}

///|
pub fn adpcm_le16(data : Bytes, off : Int32) -> Int32 {
  let v = data[off].to_int() | (data[off + 1].to_int() << 8)
  if v >= 0x8000 {
    v - 0x10000
  } else {
    v
  }
}

///|
/// Per-channel predictor state shared by the three block formats.
pub(all) struct AdpcmChannel {
  mut predictor : Int32
  mut step_index : Int32
  mut step : Int32
  mut sample1 : Int32
  mut sample2 : Int32
  mut coeff1 : Int32
  mut coeff2 : Int32
  mut idelta : Int32
}

///|
pub fn adpcm_channel_new() -> AdpcmChannel {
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

///|
/// `ff_adpcm_ima_qt_expand_nibble`, used by IMA WAV's 4-bit blocks and shared
/// by both decoder and encoder.
pub fn adpcm_ima_expand(cs : AdpcmChannel, nibble : Int32) -> Int32 {
  let step = adpcm_step_table[cs.step_index]
  let step_index = adpcm_clip(cs.step_index + adpcm_index_table[nibble], 0, 88)
  let mut diff = step >> 3
  if (nibble & 4) != 0 {
    diff = diff + step
  }
  if (nibble & 2) != 0 {
    diff = diff + (step >> 1)
  }
  if (nibble & 1) != 0 {
    diff = diff + (step >> 2)
  }
  let predictor = if (nibble & 8) != 0 {
    cs.predictor - diff
  } else {
    cs.predictor + diff
  }
  cs.predictor = adpcm_clip_int16(predictor)
  cs.step_index = step_index
  cs.predictor
}

///|
/// Multiply-and-shift IMA expansion used by Duck and Westwood ADPCM.
pub fn adpcm_ima_expand_multiply(state : AdpcmChannel, code : Int32) -> Int32 {
  let step = adpcm_step_table[state.step_index]
  let diff = ((2 * (code & 7) + 1) * step) >> 3
  let delta = if (code & 8) == 0 { diff } else { -diff }
  state.predictor = adpcm_clip_int16(state.predictor + delta)
  state.step_index = adpcm_clip(
    state.step_index + adpcm_index_table[code],
    0,
    88,
  )
  state.predictor
}

///|
/// `adpcm_ms_expand_nibble`.
pub fn adpcm_ms_expand(cs : AdpcmChannel, nibble : Int32) -> Int32 {
  let mut predictor = adpcm_div_trunc(
    cs.sample1 * cs.coeff1 + cs.sample2 * cs.coeff2,
    64,
  )
  let delta = if (nibble & 8) != 0 { nibble - 16 } else { nibble }
  predictor = predictor + delta * cs.idelta
  cs.sample2 = cs.sample1
  cs.sample1 = adpcm_clip_int16(predictor)
  let mut idelta = (adpcm_adaptation_table[nibble] * cs.idelta) >> 8
  if idelta < 16 {
    idelta = 16
  }
  if idelta > 2796202 {
    idelta = 2796202
  }
  cs.idelta = idelta
  cs.sample1
}

///|
/// `adpcm_yamaha_expand_nibble`.
pub fn adpcm_yamaha_expand(cs : AdpcmChannel, nibble : Int32) -> Int32 {
  if cs.step == 0 {
    cs.predictor = 0
    cs.step = 127
  }
  cs.predictor = adpcm_clip_int16(
    cs.predictor + adpcm_div_trunc(cs.step * adpcm_yamaha_difflookup[nibble], 8),
  )
  cs.step = adpcm_clip(
    (cs.step * adpcm_yamaha_indexscale[nibble]) >> 8,
    127,
    24576,
  )
  cs.predictor
}

///|
/// IMA ALP nibble expander shared by decoder and encoder.
pub fn alp_expand(state : AdpcmChannel, code : Int32) -> Int32 {
  let step = adpcm_step_table[state.step_index]
  let magnitude = (step * (code & 7)) >> 2
  let delta = if code < 8 { magnitude } else { -magnitude }
  state.predictor = adpcm_clip_int16(state.predictor + delta)
  state.step_index = adpcm_clip(
    state.step_index + adpcm_index_table[code],
    0,
    88,
  )
  state.predictor
}

///|
/// Argonaut Games ADPCM predictor shared by decoder and encoder.
pub fn argo_predict(state : AdpcmChannel, second_order : Bool) -> Int32 {
  if second_order {
    2 * state.sample1 - state.sample2
  } else {
    state.sample1
  }
}

///|
/// Argonaut Games ADPCM expander shared by decoder and encoder.
pub fn argo_expand(
  state : AdpcmChannel,
  code : Int32,
  shift : Int32,
  second_order : Bool,
) -> Int32 {
  let signed = if code < 8 { code } else { code - 16 }
  let sample = adpcm_clip_int16(
    argo_predict(state, second_order) + (signed << (shift - 2)),
  )
  state.sample2 = state.sample1
  state.sample1 = sample
  sample
}
