// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_afwtdn.c.
// Copyright (c) 2020 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-14: wavelet-domain audio
// denoiser in double precision, matching upstream frame padding, delay drop,
// overlap-add, and noise profiling/adaptation.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum AfwtdnWavelet {
  Sym2
  Sym4
  Rbior68
  Deb10
  Sym10
  Coif5
  Bl3
}

///|
pub fn AfwtdnWavelet::from_name(name : String) -> AfwtdnWavelet? {
  match name {
    "sym2" | "0" => Some(Sym2)
    "sym4" | "1" => Some(Sym4)
    "rbior68" | "2" => Some(Rbior68)
    "deb10" | "3" => Some(Deb10)
    "sym10" | "4" => Some(Sym10)
    "coif5" | "5" => Some(Coif5)
    "bl3" | "6" => Some(Bl3)
    _ => None
  }
}

///|
priv struct AfwtdnChannel {
  output_length : Array[Int]
  filter_length : Array[Int]
  output_coefs : Array[Array[Double]]
  subbands : Array[Array[Double]]
  subband_offsets : Array[Int]
  mut tempa : Array[Double]
  mut tempd : Array[Double]
  mut temp_in : Array[Double]
  buffer : Array[Double]
  buffer2 : Array[Double]
  prev : Array[Double]
  overlap : Array[Double]
  stddev : Array[Double]
  absmean : Array[Double]
  new_stddev : Array[Double]
  new_absmean : Array[Double]
  filter : Array[Double]
  buffer_length : Int
  min_left_ext : Int
  max_left_ext : Int
}

///|
fn afwtdn_pow2(x : Int) -> Int {
  1 << x
}

///|
fn afwtdn_next_pow2(v : Int) -> Int {
  1 << (@libavutil.av_log2(v.reinterpret_as_uint()) + 1)
}

///|
fn afwtdn_max_left_ext(wavelet_length : Int, levels : Int) -> Int {
  (afwtdn_pow2(levels) - 1) * (wavelet_length - 1)
}

///|
fn afwtdn_min_left_ext(wavelet_length : Int, levels : Int) -> Int {
  (afwtdn_pow2(levels) - 1) * (wavelet_length - 2)
}

///|
fn afwtdn_left_ext(wavelet_length : Int, levels : Int, sn : UInt64) -> Int {
  if sn == 0UL {
    0
  } else {
    let p = afwtdn_pow2(levels)
    (p - 1) * (wavelet_length - 2) + (sn & (p - 1).to_uint64()).to_int()
  }
}

///|
fn afwtdn_nb_coefs(length : Int, level : Int, sn : UInt64) -> Int {
  let p = afwtdn_pow2(level).to_uint64()
  ((sn + length.to_uint64()) / p - sn / p).to_int()
}

///|
fn afwtdn_max_left_zeros_inverse(
  levels : Int,
  level : Int,
  wavelet_length : Int,
) -> Int {
  (afwtdn_pow2(levels - level) - 1) * (wavelet_length - 1)
}

///|
fn afwtdn_discard_left_ext(
  wavelet_length : Int,
  levels : Int,
  level : Int,
  sn : UInt64,
) -> Int {
  if levels == level || sn == 0UL {
    0
  } else {
    let p_all = afwtdn_pow2(levels)
    let p_lvl = afwtdn_pow2(level).to_uint64()
    (afwtdn_pow2(levels - level) - 1) * (wavelet_length - 2) +
    ((sn & (p_all - 1).to_uint64()) / p_lvl).to_int()
  }
}

///|
fn afwtdn_append_left_ext(
  wavelet_length : Int,
  levels : Int,
  level : Int,
  sn : UInt64,
) -> Int {
  if levels == level {
    0
  } else {
    let p_all = afwtdn_pow2(levels)
    let p_lvl = afwtdn_pow2(level).to_uint64()
    (afwtdn_pow2(levels - level) - 1) * (wavelet_length - 2) +
    ((sn & (p_all - 1).to_uint64()) / p_lvl).to_int()
  }
}

///|
fn afwtdn_zero_slice(arr : Array[Double], start : Int, count : Int) -> Unit {
  for i in 0..<count {
    arr[start + i] = 0.0
  }
}

///|
fn afwtdn_conv_down(
  in_arr : Array[Double],
  low : Array[Double],
  high : Array[Double],
  out_length : Int,
  lp : FixedArray[Double],
  hp : FixedArray[Double],
  wavelet_length : Int,
  skip : Int,
  buffer : Array[Double],
  buffer_length : Int,
) -> Unit {
  let mask = buffer_length - 1
  let mut buff_idx = 1 + skip
  for i in 0..<buff_idx {
    buffer[i] = in_arr[i]
  }
  for i in buff_idx..<buffer_length {
    buffer[i] = 0.0
  }
  for i in 0..<(out_length - 1) {
    let mut thigh = 0.0
    let mut tlow = 0.0
    for j in 0..<wavelet_length {
      let idx = (-j + buff_idx - 1) & mask
      let btemp = buffer[idx]
      thigh += btemp * hp[j]
      tlow += btemp * lp[j]
    }
    high[i] = thigh
    low[i] = tlow
    buffer[buff_idx] = in_arr[2 * i + 1 + skip]
    buff_idx += 1
    buffer[buff_idx] = in_arr[2 * i + 2 + skip]
    buff_idx = (buff_idx + 1) & mask
  }
  let mut thigh = 0.0
  let mut tlow = 0.0
  for i in 0..<wavelet_length {
    let idx = (-i + buff_idx - 1) & mask
    let btemp = buffer[idx]
    thigh += btemp * hp[i]
    tlow += btemp * lp[i]
  }
  high[out_length - 1] = thigh
  low[out_length - 1] = tlow
}

///|
fn afwtdn_conv_up(
  low : Array[Double],
  low_off : Int,
  high : Array[Double],
  high_off : Int,
  in_length : Int,
  out : Array[Double],
  out_length : Int,
  lp : FixedArray[Double],
  hp : FixedArray[Double],
  filter_length : Int,
  buffer : Array[Double],
  buffer2 : Array[Double],
  buffer_length : Int,
) -> Unit {
  let mask = buffer_length - 1
  for i in 0..<buffer_length {
    buffer[i] = 0.0
    buffer2[i] = 0.0
  }
  let mut shift = 0
  let mut buff_idx = 0
  let mut in_idx = 0
  for i in 0..<out_length {
    let mut sum = 0.0
    if (i & 1) == 0 {
      if in_idx < in_length {
        buffer[buff_idx] = low[low_off + in_idx]
        buffer2[buff_idx] = high[high_off + in_idx]
        in_idx += 1
      } else {
        buffer[buff_idx] = 0.0
        buffer2[buff_idx] = 0.0
      }
      buff_idx += 1
      if buff_idx >= buffer_length {
        buff_idx = 0
      }
      shift = 0
    }
    let limit = (filter_length - shift + 1) / 2
    for j in 0..<limit {
      let idx = (-j + buff_idx - 1) & mask
      sum += buffer[idx] * lp[j * 2 + shift] + buffer2[idx] * hp[j * 2 + shift]
    }
    out[i] = sum
    shift = 1
  }
}

///|
fn afwtdn_reallocate(
  cp : AfwtdnChannel,
  in_length : Int,
  levels : Int,
  wavelet_length : Int,
  sn : UInt64,
) -> Unit {
  // reallocate_inputs
  for level in 0..<levels {
    let temp_length = afwtdn_nb_coefs(in_length, level + 1, sn)
    if temp_length > cp.output_coefs[level].length() - 1 {
      cp.output_coefs[level] = Array::make(temp_length + 1, 0.0)
    } else {
      afwtdn_zero_slice(
        cp.output_coefs[level],
        temp_length,
        cp.output_coefs[level].length() - temp_length,
      )
    }
    cp.output_length[level] = temp_length
  }
  let top_len = afwtdn_nb_coefs(in_length, levels, sn)
  if top_len > cp.output_coefs[levels].length() - 1 {
    cp.output_coefs[levels] = Array::make(top_len + 1, 0.0)
  } else {
    afwtdn_zero_slice(
      cp.output_coefs[levels],
      top_len,
      cp.output_coefs[levels].length() - top_len,
    )
  }
  cp.output_length[levels] = top_len
  // reallocate_outputs
  for level in 0..<levels {
    let temp_length = afwtdn_nb_coefs(in_length, level + 1, sn)
    let add = afwtdn_max_left_zeros_inverse(levels, level + 1, wavelet_length)
    if temp_length > cp.filter_length[level] {
      cp.subbands[level] = Array::make(add + temp_length + 1, 0.0)
      cp.subband_offsets[level] = add
    } else {
      let off = cp.subband_offsets[level]
      let rem = cp.subbands[level].length() - off - temp_length
      if rem > 0 {
        afwtdn_zero_slice(cp.subbands[level], off + temp_length, rem)
      }
    }
    cp.filter_length[level] = temp_length
  }
  if top_len > cp.filter_length[levels] {
    cp.subbands[levels] = Array::make(top_len + 1, 0.0)
    cp.subband_offsets[levels] = 0
  } else {
    let rem = cp.subbands[levels].length() - top_len
    if rem > 0 {
      afwtdn_zero_slice(cp.subbands[levels], top_len, rem)
    }
  }
  cp.filter_length[levels] = top_len
}

///|
fn afwtdn_forward(
  cp : AfwtdnChannel,
  src : Array[Double],
  in_length : Int,
  levels : Int,
  wavelet_length : Int,
  prev_length : Int,
  lp : FixedArray[Double],
  hp : FixedArray[Double],
  sn : UInt64,
) -> Unit {
  let skip = if sn != 0UL { wavelet_length - 1 } else { 1 }
  afwtdn_reallocate(cp, in_length, levels, wavelet_length, sn)
  let leftext = afwtdn_left_ext(wavelet_length, levels, sn)
  let need_in = in_length + cp.max_left_ext + skip
  if cp.temp_in.length() < need_in {
    cp.temp_in = Array::make(need_in, 0.0)
  } else {
    afwtdn_zero_slice(cp.temp_in, 0, cp.temp_in.length())
  }
  if leftext > 0 {
    let prev_off = prev_length - leftext
    for i in 0..<leftext {
      cp.temp_in[i] = cp.prev[prev_off + i]
    }
  }
  for i in 0..<in_length {
    cp.temp_in[leftext + i] = src[i]
  }
  let mut early_return = false
  if levels == 1 {
    afwtdn_conv_down(
      cp.temp_in,
      cp.output_coefs[1],
      cp.output_coefs[0],
      cp.output_length[1],
      lp,
      hp,
      wavelet_length,
      skip,
      cp.buffer,
      cp.buffer_length,
    )
  } else {
    let mut discard = afwtdn_discard_left_ext(wavelet_length, levels, 1, sn)
    let need_tempa = (in_length + cp.max_left_ext + wavelet_length - 1) / 2
    if cp.tempa.length() < need_tempa {
      cp.tempa = Array::make(need_tempa, 0.0)
      cp.tempd = Array::make(need_tempa, 0.0)
    } else {
      afwtdn_zero_slice(cp.tempa, 0, cp.tempa.length())
      afwtdn_zero_slice(cp.tempd, 0, cp.tempd.length())
    }
    let mut tempa_length = cp.output_length[0] + discard
    afwtdn_conv_down(
      cp.temp_in,
      cp.tempa,
      cp.tempd,
      tempa_length,
      lp,
      hp,
      wavelet_length,
      skip,
      cp.buffer,
      cp.buffer_length,
    )
    let out0 = cp.output_coefs[0]
    for i in 0..<cp.output_length[0] {
      out0[i] = cp.tempd[discard + i]
    }
    for level in 1..<(levels - 1) {
      if cp.output_length[level] == 0 {
        early_return = true
        break
      }
      discard = afwtdn_discard_left_ext(wavelet_length, levels, level + 1, sn)
      tempa_length = cp.output_length[level] + discard
      afwtdn_conv_down(
        cp.tempa,
        cp.tempa,
        cp.tempd,
        tempa_length,
        lp,
        hp,
        wavelet_length,
        skip,
        cp.buffer,
        cp.buffer_length,
      )
      let outl = cp.output_coefs[level]
      for i in 0..<cp.output_length[level] {
        outl[i] = cp.tempd[discard + i]
      }
    }
    if !early_return {
      if cp.output_length[levels] == 0 {
        early_return = true
      } else {
        afwtdn_conv_down(
          cp.tempa,
          cp.output_coefs[levels],
          cp.output_coefs[levels - 1],
          cp.output_length[levels],
          lp,
          hp,
          wavelet_length,
          skip,
          cp.buffer,
          cp.buffer_length,
        )
      }
    }
  }
  if !early_return {
    if prev_length < in_length {
      let src_off = in_length - cp.max_left_ext
      for i in 0..<cp.max_left_ext {
        cp.prev[i] = src[src_off + i]
      }
    } else {
      let keep = prev_length - in_length
      for i in 0..<keep {
        cp.prev[i] = cp.prev[in_length + i]
      }
      for i in 0..<in_length {
        cp.prev[keep + i] = src[i]
      }
    }
  }
}

///|
fn afwtdn_inverse(
  cp : AfwtdnChannel,
  dst : Array[Double],
  out_length : Int,
  levels : Int,
  wavelet_length : Int,
  overlap_length : Int,
  ilp : FixedArray[Double],
  ihp : FixedArray[Double],
  sn : UInt64,
) -> Unit {
  let leftext = afwtdn_left_ext(wavelet_length, levels, sn)
  let temp_skip = if sn == 0UL { cp.min_left_ext } else { 0 }
  afwtdn_zero_slice(dst, 0, out_length)
  let need_in = out_length + cp.max_left_ext + wavelet_length - 1
  if cp.temp_in.length() < need_in {
    cp.temp_in = Array::make(need_in, 0.0)
  } else {
    afwtdn_zero_slice(cp.temp_in, 0, cp.temp_in.length())
  }
  let temp_in_length = out_length + cp.max_left_ext
  if levels == 1 {
    afwtdn_conv_up(
      cp.subbands[1],
      cp.subband_offsets[1],
      cp.subbands[0],
      cp.subband_offsets[0],
      cp.filter_length[1],
      cp.temp_in,
      temp_in_length,
      ilp,
      ihp,
      wavelet_length,
      cp.buffer,
      cp.buffer2,
      cp.buffer_length,
    )
    let shift_out = cp.max_left_ext - leftext
    let copy_n = if out_length > shift_out { out_length - shift_out } else { 0 }
    for i in 0..<copy_n {
      dst[shift_out + i] = cp.temp_in[temp_skip + i]
    }
  } else {
    let need_tempa = (out_length + cp.max_left_ext + wavelet_length - 1) / 2
    if cp.tempa.length() < need_tempa {
      cp.tempa = Array::make(need_tempa, 0.0)
    } else {
      afwtdn_zero_slice(cp.tempa, 0, cp.tempa.length())
    }
    let mut hp1 = if (levels & 1) != 0 { cp.temp_in } else { cp.tempa }
    let mut hp2 = if (levels & 1) != 0 { cp.tempa } else { cp.temp_in }
    let mut add = afwtdn_append_left_ext(wavelet_length, levels, levels - 1, sn)
    afwtdn_conv_up(
      cp.subbands[levels],
      cp.subband_offsets[levels],
      cp.subbands[levels - 1],
      cp.subband_offsets[levels - 1],
      cp.filter_length[levels],
      hp1,
      cp.filter_length[levels - 2] + add,
      ilp,
      ihp,
      wavelet_length,
      cp.buffer,
      cp.buffer2,
      cp.buffer_length,
    )
    let mut level = levels - 1
    while level > 1 {
      let add2 = afwtdn_append_left_ext(wavelet_length, levels, level - 1, sn)
      add = afwtdn_append_left_ext(wavelet_length, levels, level, sn)
      afwtdn_conv_up(
        hp1,
        0,
        cp.subbands[level - 1],
        cp.subband_offsets[level - 1] - add,
        cp.filter_length[level - 1] + add,
        hp2,
        cp.filter_length[level - 2] + add2,
        ilp,
        ihp,
        wavelet_length,
        cp.buffer,
        cp.buffer2,
        cp.buffer_length,
      )
      let tmp = hp1
      hp1 = hp2
      hp2 = tmp
      level -= 1
    }
    add = afwtdn_append_left_ext(wavelet_length, levels, 1, sn)
    afwtdn_conv_up(
      hp1,
      0,
      cp.subbands[0],
      cp.subband_offsets[0] - add,
      cp.filter_length[0] + add,
      cp.temp_in,
      temp_in_length,
      ilp,
      ihp,
      wavelet_length,
      cp.buffer,
      cp.buffer2,
      cp.buffer_length,
    )
  }
  afwtdn_zero_slice(cp.temp_in, 0, temp_skip)
  let shift_out = cp.max_left_ext - leftext
  if overlap_length <= out_length {
    let copy_n = if out_length > shift_out { out_length - shift_out } else { 0 }
    for i in 0..<copy_n {
      dst[shift_out + i] = cp.temp_in[temp_skip + i]
    }
    let add_n = if overlap_length < out_length { overlap_length } else { out_length }
    for i in 0..<add_n {
      dst[i] += cp.overlap[i]
    }
    let ov_off = out_length - shift_out
    for i in 0..<overlap_length {
      cp.overlap[i] = cp.temp_in[ov_off + i]
    }
  } else {
    let add_n = overlap_length - shift_out
    for i in 0..<add_n {
      cp.overlap[i + shift_out] += cp.temp_in[i]
    }
    for i in 0..<out_length {
      dst[i] = cp.overlap[i]
    }
    let keep = overlap_length - out_length
    for i in 0..<keep {
      cp.overlap[i] = cp.overlap[out_length + i]
    }
    for i in 0..<out_length {
      cp.overlap[keep + i] = cp.temp_in[leftext + i]
    }
  }
}

///|
fn afwtdn_measure_mean(arr : Array[Double], length : Int) -> Double {
  let mut sum = 0.0
  for i in 0..<length {
    sum += arr[i]
  }
  sum / length.to_double()
}

///|
fn afwtdn_measure_absmean(arr : Array[Double], length : Int) -> Double {
  let mut sum = 0.0
  for i in 0..<length {
    sum += arr[i].abs()
  }
  sum / length.to_double()
}

///|
fn afwtdn_measure_stddev(
  arr : Array[Double],
  length : Int,
  mean : Double,
) -> Double {
  let mut sum = 0.0
  for i in 0..<length {
    let d = arr[i] - mean
    sum += d * d
  }
  (sum / length.to_double()).sqrt()
}

///|
fn afwtdn_lrint(x : Double) -> Int {
  let magic = 6755399441055744.0
  ((x + magic) - magic).to_int()
}

///|
/// Denoise planar double-precision PCM using the fast wavelet transform
/// (`afwtdn`). Output length matches upstream's `activate`/`filter_frame`
/// framing and EOF flushing.
pub fn audio_afwtdn(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  sigma~ : Double = 0.0,
  levels~ : Int = 10,
  wavelet~ : AfwtdnWavelet = Sym10,
  percent~ : Double = 85.0,
  profile~ : Bool = false,
  adaptive~ : Bool = false,
  nb_samples~ : Int = 8192,
  softness~ : Double = 1.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(total_len) else {
    return Err("afwtdn requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("afwtdn requires a positive sample rate")
  }
  guard sigma >= 0.0 && sigma <= 1.0 else {
    return Err("afwtdn sigma must be between 0 and 1")
  }
  guard levels >= 1 && levels <= 12 else {
    return Err("afwtdn levels must be between 1 and 12")
  }
  guard percent >= 0.0 && percent <= 100.0 else {
    return Err("afwtdn percent must be between 0 and 100")
  }
  guard nb_samples >= 512 && nb_samples <= 65536 else {
    return Err("afwtdn samples must be between 512 and 65536")
  }
  guard softness >= 0.0 && softness <= 10.0 else {
    return Err("afwtdn softness must be between 0 and 10")
  }
  let (wavelet_length, lp, hp, ilp, ihp) = match wavelet {
    Sym2 =>
      (4, afwtdn_sym2_lp, afwtdn_sym2_hp, afwtdn_sym2_ilp, afwtdn_sym2_ihp)
    Sym4 =>
      (8, afwtdn_sym4_lp, afwtdn_sym4_hp, afwtdn_sym4_ilp, afwtdn_sym4_ihp)
    Rbior68 =>
      (
        18, afwtdn_rbior68_lp, afwtdn_rbior68_hp, afwtdn_rbior68_ilp,
        afwtdn_rbior68_ihp,
      )
    Deb10 =>
      (
        20, afwtdn_deb10_lp, afwtdn_deb10_hp, afwtdn_deb10_ilp,
        afwtdn_deb10_ihp,
      )
    Sym10 =>
      (
        20, afwtdn_sym10_lp, afwtdn_sym10_hp, afwtdn_sym10_ilp,
        afwtdn_sym10_ihp,
      )
    Coif5 =>
      (
        30, afwtdn_coif5_lp, afwtdn_coif5_hp, afwtdn_coif5_ilp,
        afwtdn_coif5_ihp,
      )
    Bl3 =>
      (42, afwtdn_bl3_lp, afwtdn_bl3_hp, afwtdn_bl3_ilp, afwtdn_bl3_ihp)
  }
  let ln2 = 0.6931471805599453
  let max_lvl = afwtdn_lrint(
    @libavutil.av_log(nb_samples.to_double() / (wavelet_length - 1).to_double()) /
    ln2,
  )
  let actual_levels = if levels < max_lvl { levels } else { max_lvl }
  let overlap_length = afwtdn_max_left_ext(wavelet_length, actual_levels)
  let prev_length = overlap_length
  let mut drop_samples = overlap_length
  let mut padd_samples = overlap_length
  let mut sn = 1UL
  let mut got_profile = false
  let nch = samples.length()
  let buf_len = afwtdn_next_pow2(wavelet_length)
  let min_ext = afwtdn_min_left_ext(wavelet_length, actual_levels)
  let max_ext = overlap_length
  let channels : Array[AfwtdnChannel] = Array::makei(nch, _ => {
    output_length: Array::make(actual_levels + 1, 0),
    filter_length: Array::make(actual_levels + 1, 0),
    output_coefs: Array::makei(actual_levels + 1, _ => []),
    subbands: Array::makei(actual_levels + 1, _ => []),
    subband_offsets: Array::make(actual_levels + 1, 0),
    tempa: [],
    tempd: [],
    temp_in: [],
    buffer: Array::make(buf_len, 0.0),
    buffer2: Array::make(buf_len, 0.0),
    prev: Array::make(prev_length, 0.0),
    overlap: Array::make(overlap_length, 0.0),
    stddev: Array::make(13, 0.0),
    absmean: Array::make(13, 0.0),
    new_stddev: Array::make(13, 0.0),
    new_absmean: Array::make(13, 0.0),
    filter: Array::make(nb_samples, 0.0),
    buffer_length: buf_len,
    min_left_ext: min_ext,
    max_left_ext: max_ext,
  })
  let out_planes : Array[Array[Double]] = Array::makei(nch, _ => [])
  let frame_in : Array[Array[Double]] = Array::makei(nch, _ =>
    Array::make(nb_samples, 0.0)
  )
  let frame_out : Array[Array[Double]] = Array::makei(nch, _ =>
    Array::make(nb_samples, 0.0)
  )
  let flt_epsilon = 1.1920928955078125e-07
  let x_mix = percent * 0.01
  let y_mix = 1.0 - x_mix
  let process_frame = (has_input : Bool, chunk_len : Int) => {
    let eof = !has_input
    if !has_input || chunk_len < nb_samples {
      padd_samples -= nb_samples - (if has_input { chunk_len } else { 0 })
    }
    for ch in 0..<nch {
      let cp = channels[ch]
      let src = frame_in[ch]
      let dst = frame_out[ch]
      afwtdn_forward(
        cp, src, nb_samples, actual_levels, wavelet_length, prev_length, lp, hp,
        sn,
      )
      if !got_profile && profile {
        for level in 0..<=actual_levels {
          let length = cp.output_length[level]
          let scale = (2.0 * @libavutil.av_log(length.to_double())).sqrt()
          let mean = afwtdn_measure_mean(cp.output_coefs[level], length)
          cp.stddev[level] = afwtdn_measure_stddev(
              cp.output_coefs[level],
              length,
              mean,
            ) *
            scale
          cp.absmean[level] = afwtdn_measure_absmean(
              cp.output_coefs[level],
              length,
            ) *
            scale
        }
      } else if !got_profile && !profile && !adaptive {
        for level in 0..<=actual_levels {
          let length = cp.output_length[level]
          let scale = (2.0 * @libavutil.av_log(length.to_double())).sqrt()
          cp.stddev[level] = 0.5 * sigma * scale
          cp.absmean[level] = 0.5 * sigma * scale
        }
      }
      let mut is_noise = 0.0
      for level in 0..<=actual_levels {
        let length = cp.output_length[level]
        let mean = afwtdn_measure_mean(cp.output_coefs[level], length)
        cp.new_stddev[level] = afwtdn_measure_stddev(
          cp.output_coefs[level],
          length,
          mean,
        )
        cp.new_absmean[level] = afwtdn_measure_absmean(
          cp.output_coefs[level],
          length,
        )
        let vad = if cp.new_absmean[level] <= flt_epsilon {
          1.0
        } else {
          cp.new_stddev[level] / cp.new_absmean[level]
        }
        if level < actual_levels {
          let d = vad - 1.232
          is_noise += d * d
        }
      }
      is_noise *= sample_rate.to_double()
      is_noise /= nb_samples.to_double()
      for level in 0..<=actual_levels {
        let length = cp.output_length[level]
        let scale = (2.0 * @libavutil.av_log(length.to_double())).sqrt()
        if is_noise < 0.05 && adaptive {
          cp.stddev[level] = cp.new_stddev[level] * scale
          cp.absmean[level] = cp.new_absmean[level] * scale
        }
        let sd = cp.stddev[level]
        let am = cp.absmean[level]
        let nsd = cp.new_stddev[level]
        let coefs = cp.output_coefs[level]
        let flt = cp.filter
        for i in 0..<length {
          let v = coefs[i]
          if nsd <= sd || v.abs() <= am {
            flt[i] = 0.0
          } else {
            let sgn = if v > 0.0 { 1.0 } else { -1.0 }
            flt[i] = v -
              sgn *
              am /
              @libavutil.av_exp(3.0 * softness * (v.abs() - am) / am)
          }
        }
        let sub = cp.subbands[level]
        let off = cp.subband_offsets[level]
        for i in 0..<length {
          sub[off + i] = x_mix * flt[i] + coefs[i] * y_mix
        }
      }
      afwtdn_inverse(
        cp, dst, nb_samples, actual_levels, wavelet_length, overlap_length, ilp,
        ihp, sn,
      )
    }
    if profile {
      got_profile = true
    }
    sn += nb_samples.to_uint64()
    if drop_samples >= nb_samples {
      drop_samples -= nb_samples
    } else if drop_samples > 0 {
      for ch in 0..<nch {
        let dst = frame_out[ch]
        let out = out_planes[ch]
        for i in drop_samples..<nb_samples {
          out.push(dst[i])
        }
      }
      drop_samples = 0
    } else {
      let mut emit = nb_samples
      if padd_samples < 0 && eof {
        emit = if nb_samples + padd_samples > 0 {
          nb_samples + padd_samples
        } else {
          0
        }
        padd_samples = 0
      }
      for ch in 0..<nch {
        let dst = frame_out[ch]
        let out = out_planes[ch]
        for i in 0..<emit {
          out.push(dst[i])
        }
      }
    }
  }
  let mut pos = 0
  while pos < total_len {
    let chunk = if total_len - pos < nb_samples {
      total_len - pos
    } else {
      nb_samples
    }
    for ch in 0..<nch {
      let src = samples[ch]
      let dst = frame_in[ch]
      for i in 0..<chunk {
        dst[i] = src[pos + i]
      }
      for i in chunk..<nb_samples {
        dst[i] = 0.0
      }
    }
    process_frame(true, chunk)
    pos += chunk
  }
  while padd_samples != 0 {
    for ch in 0..<nch {
      afwtdn_zero_slice(frame_in[ch], 0, nb_samples)
    }
    process_frame(false, 0)
  }
  Ok(out_planes)
}
