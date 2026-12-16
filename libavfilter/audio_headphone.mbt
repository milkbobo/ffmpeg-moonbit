// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_headphone.c.
// Copyright (C) 2017 Paul B Mahol
// Copyright (C) 2013-2015 Andreas Fuchs, Wolfgang Hrauda
// MoonBit port by the project contributors, 2026-12-15: HRTF binaural
// spatialization with per-channel impulse responses in the time domain or
// with single-precision FFT convolution in the frequency domain.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
let headphone_ln10 : Double = 2.30258509299404568402

///|
/// The processing domain of `headphone`.
#derive(Eq, Debug)
pub(all) enum HeadphoneType {
  HeadphoneTime
  HeadphoneFrequency
}

///|
/// How the HRIR streams are packed.
#derive(Eq, Debug)
pub(all) enum HeadphoneHrirFormat {
  HrirStereo
  HrirMultiChannel
}

///|
/// The options of `headphone`. `map` must name at least every input channel;
/// `lfe_gain` is the `lfe` option (dB).
pub(all) struct AudioHeadphoneOptions {
  map : String
  gain : Float
  lfe_gain : Float
  kind : HeadphoneType
  size : Int32
  hrir_format : HeadphoneHrirFormat
}

///|
pub fn audio_headphone_default_options() -> AudioHeadphoneOptions {
  {
    map: "",
    gain: Float::from_double(0.0),
    lfe_gain: Float::from_double(0.0),
    kind: HeadphoneFrequency,
    size: 1024,
    hrir_format: HrirStereo,
  }
}

///|
/// The stereo binaural result and any clipping warnings the reference logs
/// per processed frame.
pub(all) struct HeadphoneResult {
  pcm : Array[Array[Double]]
  warnings : Array[String]
}

///|
priv struct HeadphoneMap {
  nb_irs : Int
  mapping : Array[Int]
  used_mask : UInt64
}

///|
fn headphone_channel_from_string(name : String) -> Int {
  match name {
    "FL" => 0
    "FR" => 1
    "FC" => 2
    "LFE" => 3
    "BL" => 4
    "BR" => 5
    "FLC" => 6
    "FRC" => 7
    "BC" => 8
    "SL" => 9
    "SR" => 10
    "TC" => 11
    "TFL" => 12
    "TFC" => 13
    "TFR" => 14
    "TBL" => 15
    "TBC" => 16
    "TBR" => 17
    "DL" => 18
    "DR" => 19
    "WL" => 20
    "WR" => 21
    "SDL" => 22
    "SDR" => 23
    "LFE2" => 24
    "TSL" => 25
    "TSR" => 26
    "BFC" => 27
    "BFL" => 28
    "BFR" => 29
    "SSL" => 30
    "SSR" => 31
    "TTL" => 32
    "TTR" => 33
    "BIL" => 34
    "BIR" => 35
    _ =>
      if name.has_prefix("USR") {
        let digits = name[3:].to_owned()
        if digits.is_empty() {
          return -1
        }
        let mut value = 0
        for char in digits {
          if char < '0' || char > '9' {
            return -1
          }
          value = value * 10 + char.to_int() - 48
          if value >= 64 {
            return -1
          }
        }
        value
      } else {
        -1
      }
  }
}

///|
fn headphone_parse_map(map_text : String) -> HeadphoneMap {
  let mapping : Array[Int] = Array::make(64, 0)
  let mut nb_irs = 0
  let mut used_mask = 0UL
  for token in map_text.split("|") {
    let name = token.to_owned()
    if name.is_empty() {
      continue
    }
    let channel = headphone_channel_from_string(name)
    if channel < 0 || channel >= 64 {
      continue
    }
    let bit = 1UL << channel
    if (used_mask & bit) != 0UL {
      continue
    }
    used_mask = used_mask | bit
    if nb_irs < 64 {
      mapping[nb_irs] = channel
      nb_irs += 1
    }
  }
  { nb_irs, mapping, used_mask }
}

///|
fn headphone_main_layout_index(mask : UInt32, channel : Int) -> Int {
  if channel < 0 || channel >= 32 {
    return -1
  }
  if ((mask >> channel) & 1U) == 0U {
    return -1
  }
  let mut index = 0
  for bit in 0..<channel {
    if ((mask >> bit) & 1U) != 0U {
      index += 1
    }
  }
  index
}

///|
fn headphone_mask64_index(mask : UInt64, channel : Int) -> Int {
  if channel < 0 || channel >= 64 {
    return -1
  }
  let bit = 1UL << channel
  if (mask & bit) == 0UL {
    return -1
  }
  let mut index = 0
  for lower in 0..<channel {
    if ((mask >> lower) & 1UL) != 0UL {
      index += 1
    }
  }
  index
}

///|
/// `1 << (32 - ff_clz(value))`: the smallest power of two strictly greater
/// than `value`.
fn headphone_next_pow2(value : Int) -> Int {
  let mut p = 1
  while p <= value {
    p = p * 2
  }
  p
}

///|
fn headphone_align32(value : Int) -> Int {
  ((value + 31) / 32) * 32
}

///|
fn headphone_add_float(a : Double, b : Double) -> Double {
  (Float::from_double(a) + Float::from_double(b)).to_double()
}

///|
fn headphone_round_float(x : Double) -> Double {
  Float::from_double(x).to_double()
}

///|
fn headphone_abs_float(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn headphone_absf(x : Float) -> Float {
  if x < Float::from_double(0.0) {
    -x
  } else {
    x
  }
}

///|
/// Apply `headphone` to planar PCM. `samples` holds the main input planes;
/// `hrirs` holds the auxiliary HRIR streams, either one stereo pair per
/// `map` entry or one multichannel stream. The result is always two planes
/// (left and right), with the same number of samples as the main input.
pub fn audio_headphone(
  samples : Array[Array[Double]],
  hrirs : Array[Array[Array[Double]]],
  options~ : AudioHeadphoneOptions,
  channel_mask~ : UInt32 = 0U,
) -> Result[HeadphoneResult, String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("headphone requires equally sized PCM planes")
  }
  let in_channels = samples.length()
  if in_channels <= 0 || in_channels > 32 {
    return Err("headphone input has an unsupported channel count")
  }
  if options.map == "" {
    return Err("Valid mapping must be set.")
  }
  if options.gain < Float::from_double(-20.0) ||
    options.gain > Float::from_double(40.0) {
    return Err("headphone gain must be between -20 and 40")
  }
  if options.lfe_gain < Float::from_double(-20.0) ||
    options.lfe_gain > Float::from_double(40.0) {
    return Err("headphone lfe gain must be between -20 and 40")
  }
  if options.size < 1024 || options.size > 96000 {
    return Err("headphone size must be between 1024 and 96000")
  }
  let parsed_map = headphone_parse_map(options.map)
  if parsed_map.nb_irs < in_channels {
    return Err("Number of HRIRs must be >= \{in_channels}.")
  }
  let input_mask = if channel_mask != 0U {
    channel_mask
  } else {
    av_channel_layout_default(in_channels)
  }
  if input_mask == 0U ||
    input_mask.popcnt().to_int() != in_channels {
    return Err("headphone input channel count does not match the layout")
  }
  let stereo = options.hrir_format is HrirStereo
  let expected_hrir_streams = if stereo { parsed_map.nb_irs } else { 1 }
  if hrirs.length() != expected_hrir_streams {
    return Err(
      "headphone requires \{expected_hrir_streams} HRIR stream(s), got \{hrirs.length()}",
    )
  }
  if !stereo {
    let nch = hrirs[0].length()
    if nch < in_channels * 2 {
      return Err(
        "Number of channels in HRIR stream must be >= \{in_channels * 2}.",
      )
    }
    if nch / 2 > 64 {
      return Err("Too many channels in HRIR stream.")
    }
  }
  let mut ir_len = 0
  for i in 0..<hrirs.length() {
    guard audio_plane_length(hrirs[i]) is Some(stream_length) else {
      return Err("headphone HRIR streams require equally sized PCM planes")
    }
    if stereo && hrirs[i].length() != 2 {
      return Err("headphone HRIR stream \{i} must have 2 channels")
    }
    if stream_length > 65536 {
      return Err("Too big length of IRs: \{stream_length} > 65536.")
    }
    if stream_length == 0 {
      return Err("No samples provided for HRIR stream \{i}.")
    }
    if stream_length > ir_len {
      ir_len = stream_length
    }
  }
  let zero_f = Float::from_double(0.0)
  let one_f = Float::from_double(1.0)
  let air_len_base = headphone_next_pow2(ir_len)
  let time_domain = options.kind is HeadphoneTime
  let air_len = if time_domain {
    headphone_align32(air_len_base)
  } else {
    air_len_base
  }
  let buffer_length = headphone_next_pow2(air_len)
  let n_fft = headphone_next_pow2(ir_len + options.size)
  if !time_domain && n_fft > 131072 {
    return Err(
      "headphone FFT length \{n_fft} exceeds the supported 131072",
    )
  }
  let gain_minus = options.gain - Float::from_int(3 * in_channels)
  let gain_lin = @libavutil.av_expf(
    Float::from_double(
      (gain_minus / Float::from_int(20)).to_double() * headphone_ln10,
    ),
  )
  let lfe_sum = gain_minus + options.lfe_gain
  let gain_lfe = @libavutil.av_expf(
    Float::from_double(
      (lfe_sum / Float::from_int(20)).to_double() * headphone_ln10,
    ),
  )
  let lfe_channel = headphone_main_layout_index(input_mask, 3)
  let mapping = parsed_map.mapping
  let hrir_map : Array[Int] = Array::make(64, 0)
  let slot_count = if parsed_map.nb_irs > in_channels {
    parsed_map.nb_irs
  } else {
    in_channels
  }
  let warnings : Array[String] = []
  let chunk_size = options.size
  let mut chunk_start = 0

  if time_domain {
    let left_ir : Array[Array[Double]] = Array::makei(
      slot_count,
      _ => Array::make(air_len, 0.0),
    )
    let right_ir : Array[Array[Double]] = Array::makei(
      slot_count,
      _ => Array::make(air_len, 0.0),
    )
    if stereo {
      for i in 0..<hrirs.length() {
        let idx = headphone_mask64_index(parsed_map.used_mask, mapping[i])
        if idx < 0 {
          continue
        }
        hrir_map[i] = idx
        let stream = hrirs[i]
        let len = stream[0].length()
        let target_left = left_ir[idx]
        let target_right = right_ir[idx]
        for j in 0..<len {
          target_left[j] = (Float::from_double(stream[0][len - 1 - j]) *
            gain_lin).to_double()
          target_right[j] = (Float::from_double(stream[1][len - 1 - j]) *
            gain_lin).to_double()
        }
      }
    } else {
      let stream = hrirs[0]
      let nch = stream.length()
      let len = stream[0].length()
      for k in 0..<(nch / 2) {
        let idx = headphone_main_layout_index(input_mask, mapping[k])
        if idx < 0 {
          continue
        }
        hrir_map[k] = idx
        let left_ch = k * 2
        let right_ch = left_ch + 1
        let target_left = left_ir[idx]
        let target_right = right_ir[idx]
        for j in 0..<len {
          target_left[j] = (Float::from_double(stream[left_ch][len - 1 - j]) *
            gain_lin).to_double()
          target_right[j] = (
            Float::from_double(stream[right_ch][len - 1 - j]) * gain_lin
          ).to_double()
        }
      }
    }
    let out_left : Array[Double] = Array::make(length, 0.0)
    let out_right : Array[Double] = Array::make(length, 0.0)
    let buffers : Array[Array[Double]] = Array::makei(
      in_channels,
      _ => Array::make(buffer_length, 0.0),
    )
    let temp_src : Array[Double] = Array::make(air_len, 0.0)
    let aligned_len = headphone_align32(ir_len)
    let modulo = buffer_length - 1
    let mut write_pos = 0
    while chunk_start < length {
      let remaining = length - chunk_start
      let nb_samples = if remaining < chunk_size { remaining } else { chunk_size }
      let mut clipped = 0
      for j in 0..<nb_samples {
        let index = chunk_start + j
        for ch in 0..<in_channels {
          buffers[ch][write_pos] = Float::from_double(samples[ch][index]).to_double()
        }
        let mut sum_left = 0.0
        let mut sum_right = 0.0
        for ch in 0..<in_channels {
          if ch == lfe_channel {
            let lfe_sample = Float::from_double(samples[ch][index])
            let contribution = (lfe_sample * gain_lfe).to_double()
            sum_left = headphone_add_float(sum_left, contribution)
            sum_right = headphone_add_float(sum_right, contribution)
            continue
          }
          let bptr = buffers[ch]
          let mut read = (write_pos - (ir_len - 1)) % buffer_length
          if read < 0 {
            read += buffer_length
          }
          if read + ir_len < buffer_length {
            for t in 0..<ir_len {
              temp_src[t] = bptr[read + t]
            }
          } else {
            let first = headphone_min(
              air_len - (read % ir_len),
              buffer_length - read,
            )
            for t in 0..<first {
              temp_src[t] = bptr[read + t]
            }
            let rest = air_len - first
            for t in 0..<rest {
              temp_src[first + t] = bptr[t]
            }
          }
          let dot_left = anlms_product_float(
            left_ir[ch],
            temp_src,
            aligned_len,
            headphone_round_float,
          )
          let dot_right = anlms_product_float(
            right_ir[ch],
            temp_src,
            aligned_len,
            headphone_round_float,
          )
          sum_left = headphone_add_float(sum_left, dot_left)
          sum_right = headphone_add_float(sum_right, dot_right)
        }
        out_left[index] = sum_left
        out_right[index] = sum_right
        if headphone_abs_float(sum_left) > 1.0 {
          clipped += 1
        }
        if headphone_abs_float(sum_right) > 1.0 {
          clipped += 1
        }
        write_pos = (write_pos + 1) & modulo
      }
      if clipped > 0 {
        warnings.push(
          "\{clipped} of \{nb_samples * 2} samples clipped. Please reduce gain.",
        )
      }
      chunk_start += nb_samples
    }
    return Ok({
      pcm: [out_left, out_right],
      warnings,
    })
  }

  // Frequency domain: single precision complex FFT convolution with a
  // per-channel overlap ringbuffer.
  let fft = match
    @libavutil.AvTxFloat::init(
      kind=AvTxFFT,
      inv=false,
      len=n_fft,
      scale=one_f,
    ) {
    Ok(ctx) => ctx
    Err(error) => return Err("headphone: \{error}")
  }
  let ifft = match
    @libavutil.AvTxFloat::init(
      kind=AvTxFFT,
      inv=true,
      len=n_fft,
      scale=one_f,
    ) {
    Ok(ctx) => ctx
    Err(error) => return Err("headphone: \{error}")
  }
  let hrtf_left : Array[Array[Float]] = Array::makei(
    slot_count,
    _ => Array::make(2 * n_fft, zero_f),
  )
  let hrtf_right : Array[Array[Float]] = Array::makei(
    slot_count,
    _ => Array::make(2 * n_fft, zero_f),
  )
  let fft_in_left : Array[Float] = Array::make(2 * n_fft, zero_f)
  let fft_in_right : Array[Float] = Array::make(2 * n_fft, zero_f)
  if stereo {
    for i in 0..<hrirs.length() {
      let idx = headphone_mask64_index(parsed_map.used_mask, mapping[i])
      if idx < 0 {
        continue
      }
      hrir_map[i] = idx
      let stream = hrirs[i]
      let len = stream[0].length()
      for j in 0..<len {
        fft_in_left[2 * j] = Float::from_double(stream[0][j]) * gain_lin
        fft_in_right[2 * j] = Float::from_double(stream[1][j]) * gain_lin
      }
      fft.run(hrtf_left[idx], fft_in_left)
      fft.run(hrtf_right[idx], fft_in_right)
    }
  } else {
    let stream = hrirs[0]
    let nch = stream.length()
    let len = stream[0].length()
    for k in 0..<(nch / 2) {
      let idx = headphone_main_layout_index(input_mask, mapping[k])
      if idx < 0 {
        continue
      }
      hrir_map[k] = idx
      let left_ch = k * 2
      let right_ch = left_ch + 1
      for j in 0..<len {
        fft_in_left[2 * j] = Float::from_double(stream[left_ch][j]) * gain_lin
        fft_in_right[2 * j] = Float::from_double(stream[right_ch][j]) * gain_lin
      }
      fft.run(hrtf_left[idx], fft_in_left)
      fft.run(hrtf_right[idx], fft_in_right)
    }
  }
  let out_left_f : Array[Float] = Array::make(length, zero_f)
  let out_right_f : Array[Float] = Array::make(length, zero_f)
  let ring_left : Array[Float] = Array::make(buffer_length, zero_f)
  let ring_right : Array[Float] = Array::make(buffer_length, zero_f)
  let modulo = buffer_length - 1
  let fft_scale = one_f / Float::from_int(n_fft)
  let fft_in : Array[Float] = Array::make(2 * n_fft, zero_f)
  let fft_out : Array[Float] = Array::make(2 * n_fft, zero_f)
  let ifft_out : Array[Float] = Array::make(2 * n_fft, zero_f)
  let acc_left : Array[Float] = Array::make(2 * n_fft, zero_f)
  let acc_right : Array[Float] = Array::make(2 * n_fft, zero_f)
  let mut write_left = 0
  let mut write_right = 0
  while chunk_start < length {
    let remaining = length - chunk_start
    let nb_samples = if remaining < chunk_size { remaining } else { chunk_size }
    let n_read = if ir_len < nb_samples { ir_len } else { nb_samples }
    for j in 0..<n_read {
      out_left_f[chunk_start + j] = ring_left[write_left]
      ring_left[write_left] = zero_f
      write_left = (write_left + 1) & modulo
    }
    for j in n_read..<nb_samples {
      out_left_f[chunk_start + j] = zero_f
    }
    for j in 0..<n_read {
      out_right_f[chunk_start + j] = ring_right[write_right]
      ring_right[write_right] = zero_f
      write_right = (write_right + 1) & modulo
    }
    for j in n_read..<nb_samples {
      out_right_f[chunk_start + j] = zero_f
    }
    for j in 0..<(2 * n_fft) {
      acc_left[j] = zero_f
      acc_right[j] = zero_f
    }
    for i in 0..<in_channels {
      if i == lfe_channel {
        for j in 0..<nb_samples {
          let value = Float::from_double(samples[i][chunk_start + j]) * gain_lfe
          out_left_f[chunk_start + j] = out_left_f[chunk_start + j] + value
          out_right_f[chunk_start + j] = out_right_f[chunk_start + j] + value
        }
        continue
      }
      for j in 0..<(2 * n_fft) {
        fft_in[j] = zero_f
      }
      for j in 0..<nb_samples {
        fft_in[2 * j] = Float::from_double(samples[i][chunk_start + j])
      }
      fft.run(fft_out, fft_in)
      let hrtf_l = hrtf_left[hrir_map[i]]
      let hrtf_r = hrtf_right[hrir_map[i]]
      for j in 0..<n_fft {
        let re = fft_out[2 * j]
        let im = fft_out[2 * j + 1]
        let hl_re = hrtf_l[2 * j]
        let hl_im = hrtf_l[2 * j + 1]
        acc_left[2 * j] = acc_left[2 * j] + (re * hl_re - im * hl_im)
        acc_left[2 * j + 1] = acc_left[2 * j + 1] + (re * hl_im + im * hl_re)
        let hr_re = hrtf_r[2 * j]
        let hr_im = hrtf_r[2 * j + 1]
        acc_right[2 * j] = acc_right[2 * j] + (re * hr_re - im * hr_im)
        acc_right[2 * j + 1] = acc_right[2 * j + 1] + (re * hr_im + im * hr_re)
      }
    }
    let mut clipped = 0
    ifft.run(ifft_out, acc_left)
    for j in 0..<nb_samples {
      let index = chunk_start + j
      let value = out_left_f[index] + ifft_out[2 * j] * fft_scale
      out_left_f[index] = value
      if headphone_absf(value) > one_f {
        clipped += 1
      }
    }
    for j in 0..<(ir_len - 1) {
      let write_pos = (write_left + j) & modulo
      ring_left[write_pos] = ring_left[write_pos] +
      ifft_out[2 * (nb_samples + j)] * fft_scale
    }
    ifft.run(ifft_out, acc_right)
    for j in 0..<nb_samples {
      let index = chunk_start + j
      let value = out_right_f[index] + ifft_out[2 * j] * fft_scale
      out_right_f[index] = value
      if headphone_absf(value) > one_f {
        clipped += 1
      }
    }
    for j in 0..<(ir_len - 1) {
      let write_pos = (write_right + j) & modulo
      ring_right[write_pos] = ring_right[write_pos] +
      ifft_out[2 * (nb_samples + j)] * fft_scale
    }
    if clipped > 0 {
      warnings.push(
        "\{clipped} of \{nb_samples * 2} samples clipped. Please reduce gain.",
      )
    }
    chunk_start += nb_samples
  }
  let out_left : Array[Double] = Array::makei(
    length,
    i => out_left_f[i].to_double(),
  )
  let out_right : Array[Double] = Array::makei(
    length,
    i => out_right_f[i].to_double(),
  )
  Ok({
    pcm: [out_left, out_right],
    warnings,
  })
}

///|
fn headphone_min(a : Int, b : Int) -> Int {
  if a < b {
    a
  } else {
    b
  }
}
