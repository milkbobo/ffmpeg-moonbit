// Moved to the restricted image_encode package on 2026-12-08.
///|
/// ADPCM blocks and WAVEFORMATEX extension from FFmpeg 9.0.3's default
/// (non-trellis) encoder paths in adpcmenc.c, LGPL-2.1-or-later.
/// Copyright (c) 2001-2003 The FFmpeg project
pub struct AdpcmWavEncoding {
  payload : Bytes
  format_tag : Int32
  samples_per_block : Int32
  extradata : Bytes
}

///|
fn adpcm_write_le16(out : Array[Byte], value : Int32) -> Unit {
  out.push(value.to_byte())
  out.push((value >> 8).to_byte())
}

///|
fn adpcm_wav_quantize(delta : Int32, step : Int32) -> Int32 {
  (delta.abs() * 4 / step).min(7) | (if delta < 0 { 8 } else { 0 })
}

///|
fn adpcm_ima_quantize_multiply(state : @shared.AdpcmChannel, sample : Int32) -> Int32 {
  let code = adpcm_wav_quantize(
    sample - state.predictor,
    @shared.adpcm_step_table[state.step_index],
  )
  // FFmpeg uses the multiply-and-shift predictor for encoding even though
  // its IMA WAV decoder reconstructs the delta with individual shifts.
  ignore(@shared.adpcm_ima_expand_multiply(state, code))
  code
}

///|
fn adpcm_wav_encode_ms(state : @shared.AdpcmChannel, sample : Int32) -> Int32 {
  // The default encoder selects coefficient pair 0 (predict from sample1).
  let delta = sample - state.sample1
  let bias = if delta >= 0 { state.idelta / 2 } else { -(state.idelta / 2) }
  let code = @shared.adpcm_clip((delta + bias) / state.idelta, -8, 7) & 15
  ignore(@shared.adpcm_ms_expand(state, code))
  code
}

///|
fn adpcm_ima_choose_nibble(
  state : @shared.AdpcmChannel,
  target : Int32,
) -> Int32 {
  let save_predictor = state.predictor
  let save_index = state.step_index
  let mut best_code : Int32 = 0
  let mut best_err : Int32 = 0x7FFFFFFF
  for code in 0..<16 {
    state.predictor = save_predictor
    state.step_index = save_index
    let out = @shared.adpcm_ima_expand_multiply(state, code)
    let err = (out - target).abs()
    if err < best_err {
      best_err = err
      best_code = code
    }
  }
  state.predictor = save_predictor
  state.step_index = save_index
  ignore(@shared.adpcm_ima_expand_multiply(state, best_code))
  best_code
}

///|
fn adpcm_oki_expand_state(
  predictor : Int32,
  step_index : Int32,
  nibble : Int32,
) -> (Int32, Int32, Int32) {
  let step = @shared.adpcm_oki_step_table[step_index]
  let next_index = @shared.adpcm_clip(
    step_index + @shared.adpcm_index_table[nibble], 0, 48,
  )
  let delta = nibble & 7
  let diff = ((2 * delta + 1) * step) >> 3
  let next = if (nibble & 8) != 0 {
    predictor - diff
  } else {
    predictor + diff
  }
  let clipped = @shared.adpcm_clip(next, -2048, 2047)
  (clipped, next_index, 16 * clipped)
}

///|
fn adpcm_oki_choose_nibble(
  state : @shared.AdpcmChannel,
  target : Int32,
) -> Int32 {
  let mut best_code : Int32 = 0
  let mut best_err : Int32 = 0x7FFFFFFF
  let mut best_pred = state.predictor
  let mut best_index = state.step_index
  for code in 0..<16 {
    let (pred, index, out) = adpcm_oki_expand_state(
      state.predictor, state.step_index, code,
    )
    let err = (out - target).abs()
    if err < best_err {
      best_err = err
      best_code = code
      best_pred = pred
      best_index = index
    }
  }
  state.predictor = best_pred
  state.step_index = best_index
  best_code
}

///|
fn adpcm_ct_expand_state(
  predictor : Int32,
  step : Int32,
  nibble : Int32,
) -> (Int32, Int32, Int32) {
  let magnitude = nibble & 7
  let diff = ((2 * magnitude + 1) * step) >> 3
  let delta = if (nibble & 8) == 0 { diff } else { -diff }
  let next = @shared.adpcm_clip_int16(((predictor * 254) >> 8) + delta)
  let next_step = @shared.adpcm_clip(
    (@shared.adpcm_adaptation_table[magnitude] * step) >> 8,
    511,
    32767,
  )
  (next, next_step, next)
}

///|
fn adpcm_ct_choose_nibble(
  state : @shared.AdpcmChannel,
  target : Int32,
) -> Int32 {
  let mut best_code : Int32 = 0
  let mut best_err : Int32 = 0x7FFFFFFF
  let mut best_pred = state.predictor
  let mut best_step = state.step
  for code in 0..<16 {
    let (pred, step, out) = adpcm_ct_expand_state(
      state.predictor, state.step, code,
    )
    let err = (out - target).abs()
    if err < best_err {
      best_err = err
      best_code = code
      best_pred = pred
      best_step = step
    }
  }
  state.predictor = best_pred
  state.step = best_step
  best_code
}

///|
/// Encode interleaved signed 16-bit PCM as mono or stereo ADPCM WAV blocks.
/// The final block is padded with silence to the requested power-of-two
/// block size (32–8192 bytes).
pub fn encode_adpcm_wav(
  samples : ArrayView[Int32],
  codec : String,
  channels : Int32,
  block_size~ : Int32 = 1024,
) -> Result[AdpcmWavEncoding, String] {
  guard channels == 1 || channels == 2 else {
    return Err("adpcm: WAV encoding requires mono or stereo")
  }
  guard !samples.is_empty() && samples.length() % channels == 0 else {
    return Err("adpcm: expected complete PCM frames")
  }
  guard block_size >= 32 &&
    block_size <= 8192 &&
    (block_size & (block_size - 1)) == 0 else {
    return Err("adpcm: block size must be a power of two from 32 to 8192")
  }
  let (format_tag, samples_per_block) = match codec {
    "adpcm_ima_wav" => (0x0011, (block_size / channels - 4) * 2 + 1)
    "adpcm_ms" => (0x0002, (block_size / channels - 7) * 2 + 2)
    "adpcm_yamaha" => (0x0020, block_size * 2 / channels)
    "adpcm_ima_oki" => (0x0010, block_size * 2 / channels)
    "adpcm_ct" => (0x0200, block_size * 2 / channels)
    "adpcm_ima_dk4" =>
      (0x0061, 1 + (block_size - 4 * channels) * 2 / channels)
    "adpcm_ima_dk3" => {
      guard channels == 2 else {
        return Err("adpcm: Duck IMA DK3 requires stereo")
      }
      (0x0062, ((block_size - 16) * 2 / 3) * 2)
    }
    _ => return Err("adpcm: unsupported WAV encoder \{codec}")
  }
  let input_frames = samples.length() / channels
  let blocks = (input_frames - 1) / samples_per_block + 1
  let padded_samples = blocks.to_int64() * samples_per_block.to_int64()
  guard padded_samples * channels.to_int64() <= 0x7FFFFFFFL else {
    return Err("adpcm: too many PCM samples")
  }
  let extra : Array[Byte] = []
  if codec == "adpcm_ima_wav" || codec == "adpcm_ms" {
    adpcm_write_le16(extra, samples_per_block)
  }
  if codec == "adpcm_ms" {
    adpcm_write_le16(extra, @shared.adpcm_coeff1.length())
    for i in 0..<@shared.adpcm_coeff1.length() {
      adpcm_write_le16(extra, @shared.adpcm_coeff1[i] * 4)
      adpcm_write_le16(extra, @shared.adpcm_coeff2[i] * 4)
    }
  }
  let states = Array::makei(channels, _ => @shared.adpcm_channel_new())
  if codec == "adpcm_ct" {
    for state in states {
      state.step = 511
    }
  }
  let out : Array[Byte] = Array(capacity=blocks * block_size)
  for block in 0..<blocks {
    let base = block * samples_per_block * channels
    let sample = fn(i : Int32) -> Int32 {
      let pos = base + i
      if pos < samples.length() {
        @shared.adpcm_clip_int16(samples[pos])
      } else {
        0
      }
    }
    match codec {
      "adpcm_ima_wav" => {
        for c in 0..<channels {
          let state = states[c]
          state.predictor = sample(c)
          adpcm_write_le16(out, state.predictor)
          adpcm_write_le16(out, state.step_index)
        }
        for start = 1; start < samples_per_block; start = start + 8 {
          for c in 0..<channels {
            let state = states[c]
            for i = 0; i < 8; i = i + 2 {
              let pos = (start + i) * channels + c
              let low = adpcm_ima_quantize_multiply(state, sample(pos))
              let high = adpcm_ima_quantize_multiply(
                state,
                sample(pos + channels),
              )
              out.push((low | (high << 4)).to_byte())
            }
          }
        }
      }
      "adpcm_ms" => {
        for _ in 0..<channels {
          out.push(0)
        }
        for state in states {
          state.idelta = state.idelta.max(16)
          state.coeff1 = @shared.adpcm_coeff1[0]
          adpcm_write_le16(out, state.idelta)
        }
        for c in 0..<channels {
          states[c].sample1 = sample(channels + c)
          adpcm_write_le16(out, states[c].sample1)
        }
        for c in 0..<channels {
          states[c].sample2 = sample(c)
          adpcm_write_le16(out, states[c].sample2)
        }
        for i = 2 * channels; i < samples_per_block * channels; i = i + 2 {
          let high = adpcm_wav_encode_ms(states[0], sample(i))
          let low = adpcm_wav_encode_ms(states[channels - 1], sample(i + 1))
          out.push(((high << 4) | low).to_byte())
        }
      }
      "adpcm_ima_oki" | "adpcm_ct" => {
        let oki = codec == "adpcm_ima_oki"
        let choose = fn(
          state : @shared.AdpcmChannel,
          target : Int32,
        ) -> Int32 {
          if oki {
            adpcm_oki_choose_nibble(state, target)
          } else {
            adpcm_ct_choose_nibble(state, target)
          }
        }
        if channels == 1 {
          for i in 0..<(samples_per_block / 2) {
            let s0 = sample(base + i * 2)
            let s1 = sample(base + i * 2 + 1)
            let hi = choose(states[0], s0)
            let lo = choose(states[0], s1)
            out.push(((hi << 4) | lo).to_byte())
          }
        } else {
          for i in 0..<samples_per_block {
            let s0 = sample(base + i * 2)
            let s1 = sample(base + i * 2 + 1)
            let hi = choose(states[0], s0)
            let lo = choose(states[1], s1)
            out.push(((hi << 4) | lo).to_byte())
          }
        }
      }
      "adpcm_ima_dk4" => {
        for c in 0..<channels {
          let first = sample(base + c)
          states[c].predictor = first
          adpcm_write_le16(out, first)
          adpcm_write_le16(out, states[c].step_index)
        }
        if channels == 1 {
          let pairs = (samples_per_block - 1) / 2
          for i in 0..<pairs {
            let s0 = sample(base + 1 + i * 2)
            let s1 = sample(base + 2 + i * 2)
            let hi = adpcm_ima_choose_nibble(states[0], s0)
            let lo = adpcm_ima_choose_nibble(states[0], s1)
            out.push(((hi << 4) | lo).to_byte())
          }
        } else {
          for i in 0..<(samples_per_block - 1) {
            let s0 = sample(base + (i + 1) * 2)
            let s1 = sample(base + (i + 1) * 2 + 1)
            let hi = adpcm_ima_choose_nibble(states[0], s0)
            let lo = adpcm_ima_choose_nibble(states[1], s1)
            out.push(((hi << 4) | lo).to_byte())
          }
        }
      }
      "adpcm_ima_dk3" => {
        let block_start = out.length()
        for _ in 0..<10 {
          out.push(b'\x00')
        }
        adpcm_write_le16(out, states[0].predictor)
        adpcm_write_le16(out, states[1].predictor)
        out.push(states[0].step_index.to_byte())
        out.push(states[1].step_index.to_byte())
        let nibbles : Array[Byte] = []
        let groups = samples_per_block / 2
        for g in 0..<groups {
          let l0 = sample(base + g * 4)
          let r0 = sample(base + g * 4 + 1)
          let l1 = sample(base + g * 4 + 2)
          let r1 = sample(base + g * 4 + 3)
          let mid0 = (l0 + r0) / 2
          let mid1 = (l1 + r1) / 2
          let diff = ((l0 - r0) + (l1 - r1)) / 4
          let n0 = adpcm_ima_choose_nibble(states[0], mid0)
          let n1 = adpcm_ima_choose_nibble(states[1], diff)
          let n2 = adpcm_ima_choose_nibble(states[0], mid1)
          nibbles.push(n0.to_byte())
          nibbles.push(n1.to_byte())
          nibbles.push(n2.to_byte())
        }
        let mut k = 0
        while k < nibbles.length() {
          let low = nibbles[k].to_int()
          let high = if k + 1 < nibbles.length() {
            nibbles[k + 1].to_int()
          } else {
            0
          }
          out.push((low | (high << 4)).to_byte())
          k += 2
        }
        while out.length() < block_start + block_size {
          out.push(b'\x00')
        }
      }
      _ =>
        for i = 0; i < samples_per_block * channels; i = i + 2 {
          let state0 = states[0]
          let state1 = states[channels - 1]
          let low = adpcm_wav_quantize(
            sample(i) - state0.predictor,
            state0.step.max(127),
          )
          ignore(@shared.adpcm_yamaha_expand(state0, low))
          let high = adpcm_wav_quantize(
            sample(i + 1) - state1.predictor,
            state1.step.max(127),
          )
          ignore(@shared.adpcm_yamaha_expand(state1, high))
          out.push((low | (high << 4)).to_byte())
        }
    }
  }
  Ok({
    payload: Bytes::from_array(out),
    format_tag,
    samples_per_block,
    extradata: Bytes::from_array(extra),
  })
}
