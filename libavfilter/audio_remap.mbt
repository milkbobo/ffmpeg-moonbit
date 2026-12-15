// Channel remixing from FFmpeg libswresample/rematrix.c and
// rematrix_template.c, with the default swresample mix levels.
// Copyright (c) 2011-2012 Michael Niedermayer
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// `mono` (front center).
pub const AV_CH_LAYOUT_MONO : UInt32 = 0x4

///|
/// `stereo` (front left, front right).
pub const AV_CH_LAYOUT_STEREO : UInt32 = 0x3

///|
/// `2.1` (stereo with LFE).
pub const AV_CH_LAYOUT_2POINT1 : UInt32 = 0xB

///|
/// `3.0` (stereo with front center).
pub const AV_CH_LAYOUT_3POINT0 : UInt32 = 0x7

///|
/// `3.1` (3.0 with LFE).
pub const AV_CH_LAYOUT_3POINT1 : UInt32 = 0xF

///|
/// `4.0` (3.0 with back center).
pub const AV_CH_LAYOUT_4POINT0 : UInt32 = 0x107

///|
/// `quad` (front and back pairs).
pub const AV_CH_LAYOUT_QUAD : UInt32 = 0x33

///|
/// `quad(side)` (front and side pairs).
pub const AV_CH_LAYOUT_QUAD_SIDE : UInt32 = 0x603

///|
/// `5.0` (3.0 with a side pair).
pub const AV_CH_LAYOUT_5POINT0 : UInt32 = 0x607

///|
/// `5.0(back)` (3.0 with a back pair).
pub const AV_CH_LAYOUT_5POINT0_BACK : UInt32 = 0x37

///|
/// `5.1` (5.0 with LFE).
pub const AV_CH_LAYOUT_5POINT1 : UInt32 = 0x60F

///|
/// `5.1(back)` (5.0(back) with LFE).
pub const AV_CH_LAYOUT_5POINT1_BACK : UInt32 = 0x3F

///|
/// `6.0` (5.0 with back center).
pub const AV_CH_LAYOUT_6POINT0 : UInt32 = 0x707

///|
/// `6.1` (5.1 with back center).
pub const AV_CH_LAYOUT_6POINT1 : UInt32 = 0x70F

///|
/// `6.1(back)` (5.1(back) with back center).
pub const AV_CH_LAYOUT_6POINT1_BACK : UInt32 = 0x13F

///|
/// `7.1` (5.1 with a back pair).
pub const AV_CH_LAYOUT_7POINT1 : UInt32 = 0x63F

///|
const SQRT1_2 : Double = 0.70710678118654752440

///|
fn rematrix_popcount(mask : UInt32) -> Int32 {
  let mut count = 0
  let mut bits = mask
  while bits != 0U {
    count = count + (bits & 1U).reinterpret_as_int()
    bits = bits >> 1
  }
  count
}

///|
fn rematrix_has(mask : UInt32, channel : Int32) -> Bool {
  ((mask.reinterpret_as_int() >> channel) & 1) == 1
}

///|
/// The channel bits of a layout, lowest first.
fn rematrix_channels(mask : UInt32) -> Array[Int32] {
  let channels = []
  for channel in 0..<11 {
    if rematrix_has(mask, channel) {
      channels.push(channel)
    }
  }
  channels
}

///|
/// The mask of the FFmpeg default layout for a channel count:
/// mono, stereo, 2.1, 4.0, 5.0, 5.1, 6.1 and 7.1. A count beyond eight
/// has no default layout and yields 0.
pub fn av_channel_layout_default(channels : Int32) -> UInt32 {
  match channels {
    1 => AV_CH_LAYOUT_MONO
    2 => AV_CH_LAYOUT_STEREO
    3 => AV_CH_LAYOUT_2POINT1
    4 => AV_CH_LAYOUT_4POINT0
    5 => AV_CH_LAYOUT_5POINT0_BACK
    6 => AV_CH_LAYOUT_5POINT1_BACK
    7 => AV_CH_LAYOUT_6POINT1
    8 => AV_CH_LAYOUT_7POINT1
    _ => 0U
  }
}

///|
/// Parse the common FFmpeg channel layout names (as `aformat` spells
/// them). Counts and unknown names return None.
pub fn av_channel_layout_from_name(name : String) -> UInt32? {
  match name {
    "mono" => Some(AV_CH_LAYOUT_MONO)
    "stereo" | "downmix" => Some(AV_CH_LAYOUT_STEREO)
    "2.1" => Some(AV_CH_LAYOUT_2POINT1)
    "3.0" => Some(AV_CH_LAYOUT_3POINT0)
    "3.1" => Some(AV_CH_LAYOUT_3POINT1)
    "4.0" => Some(AV_CH_LAYOUT_4POINT0)
    "quad" => Some(AV_CH_LAYOUT_QUAD)
    "quad(side)" => Some(AV_CH_LAYOUT_QUAD_SIDE)
    // FFmpeg's bare `5.0` and `5.1` are the back layouts.
    "5.0" => Some(AV_CH_LAYOUT_5POINT0_BACK)
    "5.0(side)" => Some(AV_CH_LAYOUT_5POINT0)
    "5.1" => Some(AV_CH_LAYOUT_5POINT1_BACK)
    "5.1(side)" => Some(AV_CH_LAYOUT_5POINT1)
    "6.0" => Some(AV_CH_LAYOUT_6POINT0)
    "6.1" => Some(AV_CH_LAYOUT_6POINT1)
    "6.1(back)" => Some(AV_CH_LAYOUT_6POINT1_BACK)
    "7.1" => Some(AV_CH_LAYOUT_7POINT1)
    _ => None
  }
}

///|
/// The number format the samples are mixed in, mirroring the internal
/// format swresample picks.
pub(all) enum RematrixDomain {
  /// 16-bit signed samples with 15-bit integer coefficients.
  Int16
  /// 32-bit signed samples with 15-bit integer coefficients.
  Int32
  /// 32-bit float samples with float coefficients.
  Float
  /// 64-bit float samples with double coefficients.
  Double
}

///|
/// `build_matrix` for the default mix levels (center and surround at
/// -3 dB, LFE dropped, no matrix encoding), then the normalization
/// `swr_build_matrix2` applies when a row exceeds `maxval`. The matrix
/// is indexed [out * 11 + in] by channel bit, 0..=10.
fn rematrix_build_matrix(
  in_mask : UInt32,
  out_mask : UInt32,
  maxval : Double,
) -> Result[Array[Double], String] {
  if in_mask == 0U || out_mask == 0U {
    return Err("Remixing needs a channel layout on both ends")
  }
  // Only the classic eleven channels, up to `side right`, have rules.
  if (in_mask | out_mask) >> 11 != 0U {
    return Err("Remixing top or wide channels is unsupported")
  }
  // The center and surround mix level is the option default `M_SQRT1_2`,
  // held as a 32-bit float by the context.
  let clev = Float::from_double(SQRT1_2).to_double()
  let slev = clev
  let matrix = Array::make(11 * 11, 0.0)
  let unaccounted = (in_mask & (in_mask ^ out_mask)).reinterpret_as_int()
  let in_stereo = (in_mask.reinterpret_as_int() & 0x3) == 0x3
  let out_stereo = (out_mask.reinterpret_as_int() & 0x3) == 0x3
  for channel in 0..<11 {
    if rematrix_has(in_mask, channel) && rematrix_has(out_mask, channel) {
      matrix[channel * 11 + channel] = 1.0
    }
  }
  let add = fn(out : Int32, from : Int32, amount : Double) {
    matrix[out * 11 + from] = matrix[out * 11 + from] + amount
  }
  let fl = 0
  let fr = 1
  let fc = 2
  let bl = 4
  let br = 5
  let flc = 6
  let frc = 7
  let bc = 8
  let sl = 9
  let sr = 10
  if (unaccounted & 0x4) != 0 {
    if out_stereo {
      if in_stereo {
        add(fl, fc, clev)
        add(fr, fc, clev)
      } else {
        add(fl, fc, SQRT1_2)
        add(fr, fc, SQRT1_2)
      }
    } else {
      return Err("Remixing a front center needs a front output")
    }
  }
  if (unaccounted & 0x3) != 0 {
    if rematrix_has(out_mask, fc) {
      add(fc, fl, SQRT1_2)
      add(fc, fr, SQRT1_2)
      if rematrix_has(in_mask, fc) {
        matrix[fc * 11 + fc] = clev * 2.0.sqrt()
      }
    } else {
      return Err("Remixing a front pair needs a center output")
    }
  }
  if (unaccounted & 0x100) != 0 {
    if rematrix_has(out_mask, bl) {
      add(bl, bc, SQRT1_2)
      add(br, bc, SQRT1_2)
    } else if rematrix_has(out_mask, sl) {
      add(sl, bc, SQRT1_2)
      add(sr, bc, SQRT1_2)
    } else if rematrix_has(out_mask, fl) {
      add(fl, bc, slev * SQRT1_2)
      add(fr, bc, slev * SQRT1_2)
    } else if rematrix_has(out_mask, fc) {
      add(fc, bc, slev * SQRT1_2)
    } else {
      return Err("Remixing a back center has no rule for this output")
    }
  }
  if (unaccounted & 0x10) != 0 {
    if rematrix_has(out_mask, bc) {
      add(bc, bl, SQRT1_2)
      add(bc, br, SQRT1_2)
    } else if rematrix_has(out_mask, sl) {
      if rematrix_has(in_mask, sl) {
        add(sl, bl, SQRT1_2)
        add(sr, br, SQRT1_2)
      } else {
        add(sl, bl, 1.0)
        add(sr, br, 1.0)
      }
    } else if rematrix_has(out_mask, fl) {
      add(fl, bl, slev)
      add(fr, br, slev)
    } else if rematrix_has(out_mask, fc) {
      add(fc, bl, slev * SQRT1_2)
      add(fc, br, slev * SQRT1_2)
    } else {
      return Err("Remixing a back pair has no rule for this output")
    }
  }
  if (unaccounted & 0x200) != 0 {
    if rematrix_has(out_mask, bl) {
      if rematrix_has(in_mask, bl) {
        add(bl, sl, SQRT1_2)
        add(br, sr, SQRT1_2)
      } else {
        add(bl, sl, 1.0)
        add(br, sr, 1.0)
      }
    } else if rematrix_has(out_mask, bc) {
      add(bc, sl, SQRT1_2)
      add(bc, sr, SQRT1_2)
    } else if rematrix_has(out_mask, fl) {
      add(fl, sl, slev)
      add(fr, sr, slev)
    } else if rematrix_has(out_mask, fc) {
      add(fc, sl, slev * SQRT1_2)
      add(fc, sr, slev * SQRT1_2)
    } else {
      return Err("Remixing a side pair has no rule for this output")
    }
  }
  if (unaccounted & 0x40) != 0 {
    if rematrix_has(out_mask, fl) {
      add(fl, flc, 1.0)
      add(fr, frc, 1.0)
    } else if rematrix_has(out_mask, fc) {
      add(fc, flc, SQRT1_2)
      add(fc, frc, SQRT1_2)
    } else {
      return Err(
        "Remixing front-of-center channels has no rule for this output",
      )
    }
  }
  // The LFE mix level is 0, so an unaccounted LFE only needs a front
  // output to drop into.
  if (unaccounted & 0x8) != 0 &&
    !(rematrix_has(out_mask, fc) || rematrix_has(out_mask, fl)) {
    return Err("Remixing an LFE channel needs a front output")
  }
  let mut maxcoef = 0.0
  for out in 0..<11 {
    if !rematrix_has(out_mask, out) {
      continue
    }
    let mut sum = 0.0
    for from in 0..<11 {
      if rematrix_has(in_mask, from) {
        sum = sum + matrix[out * 11 + from].abs()
      }
    }
    maxcoef = maxcoef.max(sum)
  }
  if maxcoef > maxval {
    let divisor = maxcoef / maxval
    for i in 0..<matrix.length() {
      matrix[i] = matrix[i] / divisor
    }
  }
  Ok(matrix)
}

///|
/// `lrintf`: round a value reduced to `Float` to the nearest integer,
/// halfway cases to even.
fn rematrix_lrintf(value : Double) -> Int64 {
  let magic = 6755399441055744.0
  let reduced = Float::from_double(value).to_double()
  (reduced + magic - magic).to_int64()
}

///|
/// `R(x)`: the shift back to a sample, with the clipping the template
/// picks when a row's coefficients can exceed unity.
fn rematrix_round(
  value : Int64,
  domain : RematrixDomain,
  clip : Bool,
) -> Double {
  let shifted = (value + 16384L) >> 15
  if domain is Int16 {
    let sample = if clip {
      shifted.clamp(min=-32768L, max=32767L)
    } else {
      shifted
    }
    sample.to_double() / 32768.0
  } else if domain is Int32 {
    shifted.to_double() / 2147483648.0
  } else {
    value.to_double()
  }
}

///|
/// The C sums of the integer templates are 32-bit; reproduce the wrap.
fn wrap32(value : Int64) -> Int64 {
  ((value + 0x80000000L) & 0xFFFFFFFFL) - 0x80000000L
}

///|
fn rematrix_float(value : Double) -> Float {
  Float::from_double(value)
}

///|
/// `mix6to2` / `mix8to2` of the float template for one output: the same
/// terms as the generic loop, grouped so the float additions land in the
/// C's order. Inputs are FL FR FC LFE, then back or side, then (8) side.
fn rematrix_mix_6or8_to_2(
  samples : Array[Array[Double]],
  native : Array[Double],
  inputs_in : Int32,
  out : Int32,
  eight : Bool,
) -> Array[Double] {
  let c = fn(in_ : Int32) { rematrix_float(native[out * inputs_in + in_]) }
  Array::makei(samples[0].length(), fn(i) {
    let center = rematrix_float(samples[2][i]) * c(2) +
      rematrix_float(samples[3][i]) * c(3)
    let value = center +
      rematrix_float(samples[out][i]) * c(out) +
      rematrix_float(samples[4 + out][i]) * c(4 + out)
    if eight {
      value + rematrix_float(samples[6 + out][i]) * c(6 + out)
    } else {
      value
    }
  }).map(value => value.to_double())
}

///|
/// Remix planar PCM from `in_mask` to `out_mask` with the default swresample
/// rules. Integer domains use 15-bit fixed-point coefficients and normalize
/// any output row that would exceed unity gain; the float domain keeps the
/// mixing levels unless `normalize` is set (an integer output format). All
/// planes must be equally long.
///
/// ```mbt check
/// test {
///   let stereo = [[0.5, -0.25], [0.5, 0.25]]
///   // Integer path: 0.5 L + 0.5 R.
///   let mono = @libavfilter.audio_remap(
///     stereo,
///     in_mask=0x3U,
///     out_mask=0x4U,
///     domain=Int16,
///   ).unwrap()
///   assert_eq(mono, [[0.5, 0.0]])
///   // Float path: the center reaches both sides at -3 dB.
///   let wide = @libavfilter.audio_remap(
///     [[0.5, -0.25]],
///     in_mask=0x4U,
///     out_mask=0x3U,
///     domain=Float,
///   ).unwrap()
///   let loss : Double = 0.3535533845424652
///   assert_eq(wide, [[loss, -loss / 2.0], [loss, -loss / 2.0]])
/// }
/// ```
pub fn audio_remap(
  samples : Array[Array[Double]],
  in_mask~ : UInt32,
  out_mask~ : UInt32,
  domain~ : RematrixDomain,
  normalize~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  if in_mask == out_mask {
    return Ok(samples)
  }
  guard samples.get(0) is Some(first) &&
    samples.length() == rematrix_popcount(in_mask) &&
    samples.all(plane => plane.length() == first.length()) else {
    return Err("Remixing needs one equally sized plane per input channel")
  }
  let integer = domain is Int16 || domain is Int32
  let maxval = if integer || normalize { 1.0 } else { 2147483647.0 }
  let matrix = match rematrix_build_matrix(in_mask, out_mask, maxval) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let in_channels = rematrix_channels(in_mask)
  let out_channels = rematrix_channels(out_mask)
  let coefficient = fn(out : Int32, in_ : Int32) {
    matrix[out_channels[out] * 11 + in_channels[in_]]
  }
  Ok(rematrix_mix(samples, first.length(), out_channels.length(), coefficient, domain, in_mask, out_mask))
}

///|
fn rematrix_mix(
  samples : Array[Array[Double]],
  length : Int32,
  outputs : Int32,
  coefficient : (Int32, Int32) -> Double,
  domain : RematrixDomain,
  in_mask : UInt32,
  out_mask : UInt32,
) -> Array[Array[Double]] {
  let inputs_in = samples.length()
  let integer = domain is Int16 || domain is Int32
  // `swri_rematrix_init`: native coefficients and the clipping decision.
  let native = Array::make(outputs * inputs_in, 0.0)
  let mut maxsum = 0L
  for out in 0..<outputs {
    let mut remainder = 0.0
    let mut sum = 0L
    for in_ in 0..<inputs_in {
      let value = coefficient(out, in_)
      if integer {
        let target = value * 32768.0 + remainder
        let quantized = rematrix_lrintf(target)
        native[out * inputs_in + in_] = quantized.to_double()
        remainder = remainder + target - quantized.to_double()
        sum = sum + quantized.abs()
      } else {
        native[out * inputs_in + in_] = if domain is Double {
          value
        } else {
          rematrix_float(value).to_double()
        }
      }
    }
    maxsum = maxsum.max(sum)
  }
  let clip = domain is Int16 && maxsum > 32768L
  // The inputs that contribute to each output, in channel order.
  let inputs = Array::makei(outputs, fn(out) {
    let row = []
    for in_ in 0..<inputs_in {
      if coefficient(out, in_) != 0.0 {
        row.push(in_)
      }
    }
    row
  })
  // `get_mix_any_func`: 5.1, 5.1(back) or 7.1 to stereo with the usual
  // left/right split takes the dedicated 6to2 / 8to2 mixers.
  let wide = in_mask == AV_CH_LAYOUT_7POINT1
  let special = out_mask == AV_CH_LAYOUT_STEREO &&
    (in_mask == AV_CH_LAYOUT_5POINT1 ||
      in_mask == AV_CH_LAYOUT_5POINT1_BACK ||
      wide) &&
    coefficient(0, 2) == coefficient(1, 2) &&
    coefficient(0, 3) == coefficient(1, 3) &&
    coefficient(0, 1) == 0.0 &&
    coefficient(0, 5) == 0.0 &&
    coefficient(1, 0) == 0.0 &&
    coefficient(1, 4) == 0.0 &&
    (!wide || (coefficient(0, 7) == 0.0 && coefficient(1, 6) == 0.0))
  let int_samples : Array[Array[Int64]] = if integer {
    samples.map(plane => {
      plane.map(sample => {
        (sample * (if domain is Int16 { 32768.0 } else { 2147483648.0 })).to_int64()
      })
    })
  } else {
    []
  }
  Array::makei(outputs, fn(out) {
    let row_inputs = inputs[out]
    let native_at = fn(in_ : Int32) { native[out * inputs_in + in_] }
    if row_inputs.is_empty() {
      return Array::make(length, 0.0)
    }
    if row_inputs.length() == 1 {
      let only = row_inputs[0]
      if coefficient(out, only) == 1.0 {
        return samples[only].copy()
      }
      if integer {
        let c = native_at(only).to_int64()
        return Array::makei(length, fn(i) {
          rematrix_round(c * int_samples[only][i], domain, clip)
        })
      }
      if domain is Double {
        let c = native_at(only)
        return Array::makei(length, fn(i) { samples[only][i] * c })
      }
      let c = rematrix_float(native_at(only))
      return Array::makei(length, fn(i) {
        (rematrix_float(samples[only][i]) * c).to_double()
      })
    }
    if row_inputs.length() == 2 {
      let a = row_inputs[0]
      let b = row_inputs[1]
      if integer {
        let ca = native_at(a).to_int64()
        let cb = native_at(b).to_int64()
        let plane_a = int_samples[a]
        let plane_b = int_samples[b]
        return Array::makei(length, fn(i) {
          rematrix_round(
            wrap32(ca * plane_a[i] + cb * plane_b[i]),
            domain,
            clip,
          )
        })
      }
      if domain is Double {
        let ca = native_at(a)
        let cb = native_at(b)
        let plane_a = samples[a]
        let plane_b = samples[b]
        return Array::makei(length, fn(i) { plane_a[i] * ca + plane_b[i] * cb })
      }
      let ca = rematrix_float(native_at(a))
      let cb = rematrix_float(native_at(b))
      let plane_a = samples[a]
      let plane_b = samples[b]
      return Array::makei(length, fn(i) {
        (rematrix_float(plane_a[i]) * ca + rematrix_float(plane_b[i]) * cb).to_double()
      })
    }
    if special && integer {
      // The integer 6to2 / 8to2 mixers keep the native coefficients.
      let c = fn(in_ : Int) { native[out * inputs_in + in_].to_int64() }
      return Array::makei(length, fn(i) {
        let center = int_samples[2][i] * c(2) + int_samples[3][i] * c(3)
        let mut value = center +
          int_samples[out][i] * c(out) +
          int_samples[4 + out][i] * c(4 + out)
        if wide {
          value = value + int_samples[6 + out][i] * c(6 + out)
        }
        rematrix_round(wrap32(value), domain, clip)
      })
    }
    if special && domain is Float {
      return rematrix_mix_6or8_to_2(samples, native, inputs_in, out, wide)
    }
    if integer {
      // The generic loop uses `matrix32`: each coefficient rounded alone.
      let row32 = row_inputs.map(in_ => {
        rematrix_lrintf(coefficient(out, in_) * 32768.0)
      })
      return Array::makei(length, fn(i) {
        let mut value = 0L
        for j in 0..<row_inputs.length() {
          value = value + row32[j] * int_samples[row_inputs[j]][i]
        }
        rematrix_round(wrap32(value), domain, false)
      })
    }
    if domain is Double {
      return Array::makei(length, fn(i) {
        let mut value = 0.0
        for in_ in row_inputs {
          value = value + samples[in_][i] * native_at(in_)
        }
        value
      })
    }
    Array::makei(length, fn(i) {
      let mut value = (0.0 : Float)
      for in_ in row_inputs {
        value = value +
          rematrix_float(samples[in_][i]) * rematrix_float(native_at(in_))
      }
      value.to_double()
    })
  })
}
