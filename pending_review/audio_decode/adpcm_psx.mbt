// Moved to pending_review/audio_decode on 2026-12-08.
///|
/// PlayStation ADPCM filters from FFmpeg 9.0.3 adpcm.c. LGPL-2.1-or-later.
/// Copyright (c) 2001-2003 The FFmpeg project
let psx_adpcm_coeffs : FixedArray[(Int32, Int32)] = [
  (0, 0),
  (60, 0),
  (115, -52),
  (98, -55),
  (122, -60),
]

///|
pub struct PsxAdpcmDecoder {
  priv block_align : Int32
  priv states : Array[AdpcmChannel]
}

///|
/// Initialize a PlayStation ADPCM stream (`adpcm_psx`), supporting 1..=8
/// channels and an optional container `block_align` (a multiple of
/// `16 * channels`; 0 defaults to `16 * channels`).
pub fn PsxAdpcmDecoder::new(
  channels : Int32,
  block_align~ : Int32 = 0,
) -> Result[PsxAdpcmDecoder, String] {
  guard channels >= 1 && channels <= 8 else {
    return Err("PSX ADPCM: expected 1..=8 channels")
  }
  let min_align = channels * 16
  let align = if block_align <= 0 {
    min_align
  } else {
    guard block_align % min_align == 0 else {
      return Err("PSX ADPCM: block_align must be a multiple of 16 * channels")
    }
    block_align
  }
  Ok({
    block_align: align,
    states: Array::makei(channels, _ => adpcm_channel_new()),
  })
}

///|
/// Decode complete `block_align`-byte blocks (each channel runs
/// `block_align / (16 * channels)` consecutive 16-byte frames per block).
/// Each 16-byte frame emits 28 samples; the predictor uses unclipped values
/// while the output is clipped to s16.
pub fn PsxAdpcmDecoder::decode(
  self : PsxAdpcmDecoder,
  data : BytesView,
) -> Result[Array[Int32], String] {
  let channels = self.states.length()
  let stride = self.block_align
  let frames_per_ch = stride / (channels * 16)
  let blocks = data.length() / stride
  let samples_per_block = frames_per_ch * 28
  guard blocks > 0 &&
    data.length() % stride == 0 &&
    blocks <= 0x7fffffff / (samples_per_block * channels) else {
    return Err("PSX ADPCM: invalid packet size")
  }
  // Check all block headers before changing the stream's predictor history.
  for i = 0; i < data.length(); i = i + 16 {
    if data[i].to_int() >> 4 >= psx_adpcm_coeffs.length() {
      return Err("PSX ADPCM: invalid prediction filter")
    }
  }
  let pcm = Array::make(blocks * samples_per_block * channels, 0)
  for block in 0..<blocks {
    let block_base = block * stride
    let ch_stride = frames_per_ch * 16
    for ch in 0..<channels {
      let state = self.states[ch]
      let ch_base = block_base + ch * ch_stride
      for f in 0..<frames_per_ch {
        let pos = ch_base + f * 16
        let header = data[pos].to_int()
        let (coef1, coef2) = psx_adpcm_coeffs[header >> 4]
        let shift = header & 15
        let silent = (data[pos + 1].to_int() & 7) == 7
        let sample_base = block * samples_per_block + f * 28
        for i in 0..<28 {
          let code = (data[pos + 2 + i / 2].to_int() >> ((i & 1) * 4)) & 15
          let scale = if code < 8 { code } else { code - 16 }
          let sample = if silent {
            0
          } else {
            (scale << 12 >> shift) +
            (state.sample1 * coef1 + state.sample2 * coef2) / 64
          }
          state.sample2 = state.sample1
          state.sample1 = sample
          pcm[(sample_base + i) * channels + ch] = adpcm_clip_int16(sample)
        }
      }
    }
  }
  Ok(pcm)
}
