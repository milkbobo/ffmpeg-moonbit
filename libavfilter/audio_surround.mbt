// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_surround.c
// and libavfilter/window_func.h.
// Copyright (c) 2017 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: stereo/2.1/3.0 to
// multichannel spectral upmix with angle/focus transforms, spread factors,
// LFE extraction and overlap-add single-precision RDFT.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
let surround_pi : Float = Float::from_double(3.14159265358979323846)
let surround_pi_2 : Float = Float::from_double(1.57079632679489661923)
let surround_pi_4 : Float = Float::from_double(0.78539816339744830962)
let surround_ln10 : Float = Float::from_double(2.30258509299404568402)
let surround_min_mag_sum : Float = Float::from_double(0.00000001)

///|
pub(all) struct AudioSurroundOptions {
  mut chl_out : UInt32
  mut chl_in : UInt32
  mut level_in : Float
  mut level_out : Float
  mut lfe : Bool
  mut lfe_low : Int32
  mut lfe_high : Int32
  mut lfe_mode : Int32
  mut smooth : Float
  mut angle : Float
  mut focus : Float
  f_i : Array[Float]
  f_o : Array[Float]
  mut all_x : Float
  mut all_y : Float
  f_x : Array[Float]
  f_y : Array[Float]
  mut win_size : Int32
  mut win_func : WindowFunc
  mut overlap : Float
}

///|
pub fn audio_surround_default_options() -> AudioSurroundOptions {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let half = Float::from_double(0.5)
  {
    chl_out: 0x3FU,
    chl_in: 0x3U,
    level_in: one,
    level_out: one,
    lfe: true,
    lfe_low: 128,
    lfe_high: 256,
    lfe_mode: 0,
    smooth: zero,
    angle: Float::from_double(90.0),
    focus: zero,
    f_i: Array::make(9, one),
    f_o: Array::make(9, one),
    all_x: Float::from_double(-1.0),
    all_y: Float::from_double(-1.0),
    f_x: Array::make(9, half),
    f_y: Array::make(9, half),
    win_size: 4096,
    win_func: WFUNC_HANNING,
    overlap: half,
  }
}

///|
fn surround_absf(x : Float) -> Float {
  if x < Float::from_double(0.0) {
    -x
  } else {
    x
  }
}

///|
fn surround_sqrf(x : Float) -> Float {
  x * x
}

///|
fn surround_clipf(x : Float, low : Float, high : Float) -> Float {
  if x < low {
    low
  } else if x > high {
    high
  } else {
    x
  }
}

///|
fn surround_fminf(a : Float, b : Float) -> Float {
  if a != a {
    b
  } else if b != b {
    a
  } else if a < b {
    a
  } else {
    b
  }
}

///|
fn surround_fmaxf(a : Float, b : Float) -> Float {
  if a != a {
    b
  } else if b != b {
    a
  } else if a > b {
    a
  } else {
    b
  }
}

///|
fn surround_sqrtf(x : Float) -> Float {
  Float::from_double(x.to_double().sqrt())
}

///|
fn surround_hypotf(x : Float, y : Float) -> Float {
  Float::from_double(
    @libavutil.av_hypot(x.to_double(), y.to_double()),
  )
}

///|
fn surround_sinf(x : Float) -> Float {
  @libavutil.av_sinf(x)
}

///|
fn surround_cosf(x : Float) -> Float {
  @libavutil.av_cosf(x)
}

///|
fn surround_tanf(x : Float) -> Float {
  @libavutil.av_tanf(x)
}

///|
fn surround_powf(x : Float, y : Float) -> Float {
  @libavutil.av_powf(x, y)
}

///|
fn surround_atan2f(y : Float, x : Float) -> Float {
  Float::from_double(@libavutil.av_atan2(y.to_double(), x.to_double()))
}

///|
fn surround_diff_sign(a : Float, b : Float) -> Float {
  if a > b {
    Float::from_double(1.0)
  } else if a < b {
    Float::from_double(-1.0)
  } else {
    Float::from_double(0.0)
  }
}

///|
fn surround_r_distance(a : Float) -> Float {
  let one = Float::from_double(1.0)
  let t1 = surround_tanf(a)
  let t2 = surround_tanf(a)
  let d1 = surround_sqrtf(one + surround_sqrf(t1))
  let q = one / t2
  let d2 = surround_sqrtf(one + surround_sqrf(q))
  surround_fminf(d1, d2)
}

///|
fn surround_angle_transform(
  x : Float,
  y : Float,
  angle : Float,
) -> (Float, Float) {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let two = Float::from_double(2.0)
  let three = Float::from_double(3.0)
  if angle == Float::from_double(90.0) {
    return (x, y)
  }
  let reference = angle * surround_pi / Float::from_double(180.0)
  let mut r = surround_hypotf(x, y)
  let mut a = surround_atan2f(x, y)
  r = r / surround_r_distance(a)
  if surround_absf(a) <= surround_pi_4 {
    a = a * (reference / surround_pi_2)
  } else {
    a = surround_pi +
      ((-two * surround_pi + reference) * (surround_pi - surround_absf(a)) *
        surround_diff_sign(a, zero) /
        (three * surround_pi_2))
  }
  r = r * surround_r_distance(a)
  (
    surround_clipf(surround_sinf(a) * r, -one, one),
    surround_clipf(surround_cosf(a) * r, -one, one),
  )
}

///|
fn surround_focus_transform(
  x : Float,
  y : Float,
  focus : Float,
) -> (Float, Float) {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  if focus == zero {
    return (x, y)
  }
  let a = surround_atan2f(x, y)
  let ra = surround_r_distance(a)
  let mut r = surround_clipf(surround_hypotf(x, y) / ra, zero, one)
  r = if focus > zero {
    one -
    surround_powf(one - r, one + focus * Float::from_double(20.0))
  } else {
    surround_powf(r, one - focus * Float::from_double(20.0))
  }
  r = r * ra
  (
    surround_clipf(surround_sinf(a) * r, -one, one),
    surround_clipf(surround_cosf(a) * r, -one, one),
  )
}

///|
fn surround_stereo_position(a : Float, p : Float) -> (Float, Float) {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let x = surround_clipf(
    a + a * surround_fmaxf(zero, p * p - surround_pi_2),
    -one,
    one,
  )
  let y = surround_clipf(
    surround_cosf(a * surround_pi_2 + surround_pi) *
    surround_cosf(surround_pi_2 - p / surround_pi) *
    surround_ln10 + one,
    -one,
    one,
  )
  (x, y)
}

///|
fn surround_get_lfe(
  output_lfe : Bool,
  n : Int32,
  lowcut : Float,
  highcut : Float,
  c_mag : Float,
  mag_total : Float,
  lfe_mode : Int32,
) -> (Float, Float) {
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let half = Float::from_double(0.5)
  if output_lfe && Float::from_int(n) < highcut {
    let factor = if Float::from_int(n) < lowcut {
      one
    } else {
      half * (one + surround_cosf(
        surround_pi * (lowcut - Float::from_int(n)) /
        (lowcut - highcut),
      ))
    }
    let lfe_mag = factor * c_mag
    let total = if lfe_mode != 0 { mag_total - lfe_mag } else { mag_total }
    (lfe_mag, total)
  } else {
    (zero, mag_total)
  }
}

///|
fn surround_ch_map(sc : Int) -> Int {
  match sc {
    0 => 0
    1 => 1
    2 => 2
    3 => 3
    4 => 4
    5 => 5
    6 => 8
    7 => 9
    8 => 10
    _ => 0
  }
}

///|
fn surround_sc_map(chan : Int) -> Int {
  match chan {
    0 => 0
    1 => 1
    2 => 2
    3 => 3
    4 => 4
    5 => 5
    8 => 6
    9 => 7
    10 => 8
    _ => 0
  }
}

///|
fn surround_layout_index(layout : UInt32, channel : Int) -> Int {
  if ((layout >> channel) & 1U) == 0U {
    return -1
  }
  let mut idx = 0
  for bit in 0..<channel {
    if ((layout >> bit) & 1U) != 0U {
      idx += 1
    }
  }
  idx
}

///|
fn surround_channel_from_index(layout : UInt32, index : Int) -> Int {
  let mut seen = 0
  for bit in 0..<32 {
    if ((layout >> bit) & 1U) != 0U {
      if seen == index {
        return bit
      }
      seen += 1
    }
  }
  -1
}

///|
fn surround_out_layout_supported(layout : UInt32) -> Bool {
  match layout {
    0x4U | 0x3U | 0xBU | 0x103U | 0x603U | 0x7U | 0xFU | 0x33U |
    0x107U | 0x10FU | 0x607U | 0x60FU | 0x37U | 0x3FU | 0x707U |
    0x70FU | 0x637U | 0x63FU | 0x737U => true
    _ => false
  }
}

///|
fn surround_copy_floats(
  dst : Array[Float],
  src : Array[Float],
  size : Int32,
) -> Unit {
  for i in 0..<size {
    dst[i] = src[i]
  }
}

///|
priv struct SurroundContext {
  in_layout : UInt32
  out_layout : UInt32
  rdft_size : Int32
  win_size : Int32
  hop_size : Int32
  lowcut : Float
  highcut : Float
  output_lfe : Bool
  create_lfe : Bool
  lfe_mode : Int32
  smooth : Float
  angle : Float
  focus : Float
  f_x : Array[Float]
  f_y : Array[Float]
  input_levels : Array[Float]
  output_levels : Array[Float]
  window_lut : Array[Float]
  win_gain : Float
  rdft : @libavutil.AvTxFloat
  irdft : @libavutil.AvTxFloat
  input_in : Array[Array[Float]]
  input_spectra : Array[Array[Float]]
  windowed : Array[Float]
  x_pos : Array[Float]
  y_pos : Array[Float]
  l_phase : Array[Float]
  r_phase : Array[Float]
  c_phase : Array[Float]
  c_mag : Array[Float]
  lfe_mag : Array[Float]
  lfe_phase : Array[Float]
  mag_total : Array[Float]
  factors : Array[Array[Float]]
  sfactors : Array[Array[Float]]
  output_mag : Array[Array[Float]]
  output_ph : Array[Array[Float]]
  output_spectra : Array[Array[Float]]
  overlap : Array[Array[Float]]
  output_out : Array[Float]
}

///|
fn surround_calculate_factors(
  ctx : SurroundContext,
  ch : Int,
  chan : Int,
) -> Unit {
  let one = Float::from_double(1.0)
  let half = Float::from_double(0.5)
  let factor = ctx.factors[ch]
  let idx = surround_sc_map(if chan >= 0 { chan } else { 0 })
  let f_x = ctx.f_x[idx]
  let f_y = ctx.f_y[idx]
  let x = ctx.x_pos
  let y = ctx.y_pos
  match chan {
    2 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(one - surround_absf(x[n]), f_x) *
          surround_powf((y[n] + one) * half, f_y)
      }
    0 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(half * (x[n] + one), f_x) *
          surround_powf((y[n] + one) * half, f_y)
      }
    1 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(half * (-x[n] + one), f_x) *
          surround_powf((y[n] + one) * half, f_y)
      }
    3 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(one - surround_absf(x[n]), f_x) *
          surround_powf(one - surround_absf(y[n]), f_y)
      }
    8 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(one - surround_absf(x[n]), f_x) *
          surround_powf((one - y[n]) * half, f_y)
      }
    4 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(half * (x[n] + one), f_x) *
          surround_powf(one - ((y[n] + one) * half), f_y)
      }
    5 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(half * (-x[n] + one), f_x) *
          surround_powf(one - ((y[n] + one) * half), f_y)
      }
    9 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(half * (x[n] + one), f_x) *
          surround_powf(one - surround_absf(y[n]), f_y)
      }
    10 =>
      for n in 0..<ctx.rdft_size {
        factor[n] = surround_powf(half * (-x[n] + one), f_x) *
          surround_powf(one - surround_absf(y[n]), f_y)
      }
    _ =>
      for n in 0..<ctx.rdft_size {
        factor[n] = one
      }
  }
}

///|
fn surround_stereo_copy(ctx : SurroundContext, ch : Int, chan : Int) -> Unit {
  let omag = ctx.output_mag[ch]
  let oph = ctx.output_ph[ch]
  let size = ctx.rdft_size
  match chan {
    2 => surround_copy_floats(omag, ctx.c_mag, size)
    3 => surround_copy_floats(omag, ctx.lfe_mag, size)
    0 | 1 | 8 | 4 | 5 | 9 | 10 =>
      surround_copy_floats(omag, ctx.mag_total, size)
    _ => ()
  }
  match chan {
    2 | 3 | 8 => surround_copy_floats(oph, ctx.c_phase, size)
    0 | 4 | 9 => surround_copy_floats(oph, ctx.l_phase, size)
    1 | 5 | 10 => surround_copy_floats(oph, ctx.r_phase, size)
    _ => ()
  }
}

///|
fn surround_do_transform(ctx : SurroundContext, ch : Int) -> Unit {
  let one = Float::from_double(1.0)
  let smooth = ctx.smooth
  let factor = if smooth > Float::from_double(0.0) {
    let sfactor = ctx.sfactors[ch]
    let raw_factor = ctx.factors[ch]
    for n in 0..<ctx.rdft_size {
      sfactor[n] = smooth * raw_factor[n] +
      (one - smooth) * sfactor[n]
    }
    sfactor
  } else {
    ctx.factors[ch]
  }
  let omag = ctx.output_mag[ch]
  for n in 0..<ctx.rdft_size {
    omag[n] = omag[n] * factor[n]
  }
  let oph = ctx.output_ph[ch]
  let dst = ctx.output_spectra[ch]
  for n in 0..<ctx.rdft_size {
    let mag = omag[n]
    let ph = oph[n]
    dst[2 * n] = mag * surround_cosf(ph)
    dst[2 * n + 1] = mag * surround_sinf(ph)
  }
}

///|
fn surround_stereo_upmix(ctx : SurroundContext, ch : Int) -> Unit {
  let chan = surround_channel_from_index(ctx.out_layout, ch)
  surround_calculate_factors(ctx, ch, chan)
  surround_stereo_copy(ctx, ch, chan)
  surround_do_transform(ctx, ch)
}

///|
fn surround_l2_1_upmix(ctx : SurroundContext, ch : Int) -> Unit {
  let chan = surround_channel_from_index(ctx.out_layout, ch)
  if chan == 3 {
    surround_calculate_factors(ctx, ch, -1)
  } else {
    surround_calculate_factors(ctx, ch, chan)
  }
  let omag = ctx.output_mag[ch]
  let oph = ctx.output_ph[ch]
  let size = ctx.rdft_size
  match chan {
    2 => surround_copy_floats(omag, ctx.c_mag, size)
    3 => surround_copy_floats(omag, ctx.lfe_mag, size)
    0 | 1 | 8 | 4 | 5 | 9 | 10 =>
      surround_copy_floats(omag, ctx.mag_total, size)
    _ => ()
  }
  match chan {
    3 => surround_copy_floats(oph, ctx.lfe_phase, size)
    2 | 8 => surround_copy_floats(oph, ctx.c_phase, size)
    0 | 4 | 9 => surround_copy_floats(oph, ctx.l_phase, size)
    1 | 5 | 10 => surround_copy_floats(oph, ctx.r_phase, size)
    _ => ()
  }
  surround_do_transform(ctx, ch)
}

///|
fn surround_surround_upmix(ctx : SurroundContext, ch : Int) -> Unit {
  let chan = surround_channel_from_index(ctx.out_layout, ch)
  if chan == 2 {
    surround_calculate_factors(ctx, ch, -1)
  } else {
    surround_calculate_factors(ctx, ch, chan)
  }
  surround_stereo_copy(ctx, ch, chan)
  surround_do_transform(ctx, ch)
}

///|
fn surround_filter_stereo(ctx : SurroundContext) -> Unit {
  let srcl = ctx.input_spectra[0]
  let srcr = ctx.input_spectra[1]
  let output_lfe = ctx.output_lfe && ctx.create_lfe
  let angle = ctx.angle
  let focus = ctx.focus
  let lfe_mode = ctx.lfe_mode
  let lowcut = ctx.lowcut
  let highcut = ctx.highcut
  let half = Float::from_double(0.5)
  let one = Float::from_double(1.0)
  let two = Float::from_double(2.0)
  for n in 0..<ctx.rdft_size {
    let l_re = srcl[2 * n]
    let r_re = srcr[2 * n]
    let l_im = srcl[2 * n + 1]
    let r_im = srcr[2 * n + 1]
    let c_phase = surround_atan2f(l_im + r_im, l_re + r_re)
    let l_mag = surround_hypotf(l_re, l_im)
    let r_mag = surround_hypotf(r_re, r_im)
    let mag_total0 = surround_hypotf(l_mag, r_mag)
    let l_phase = surround_atan2f(l_im, l_re)
    let r_phase = surround_atan2f(r_im, r_re)
    let mut phase_dif = surround_absf(l_phase - r_phase)
    let mag_sum = l_mag + r_mag
    let c_mag = mag_sum * half
    let mag_sum2 = if mag_sum < surround_min_mag_sum { one } else { mag_sum }
    let mag_dif = (l_mag - r_mag) / mag_sum2
    if phase_dif > surround_pi {
      phase_dif = two * surround_pi - phase_dif
    }
    let (x0, y0) = surround_stereo_position(mag_dif, phase_dif)
    let (x1, y1) = surround_angle_transform(x0, y0, angle)
    let (x2, y2) = surround_focus_transform(x1, y1, focus)
    let (lfe_mag, mag_total) = surround_get_lfe(
      output_lfe,
      n,
      lowcut,
      highcut,
      c_mag,
      mag_total0,
      lfe_mode,
    )
    ctx.x_pos[n] = x2
    ctx.y_pos[n] = y2
    ctx.l_phase[n] = l_phase
    ctx.r_phase[n] = r_phase
    ctx.c_mag[n] = c_mag
    ctx.c_phase[n] = c_phase
    ctx.lfe_mag[n] = lfe_mag
    ctx.mag_total[n] = mag_total
  }
}

///|
fn surround_filter_2_1(ctx : SurroundContext) -> Unit {
  let srcl = ctx.input_spectra[0]
  let srcr = ctx.input_spectra[1]
  let srclfe = ctx.input_spectra[2]
  let angle = ctx.angle
  let focus = ctx.focus
  let half = Float::from_double(0.5)
  let one = Float::from_double(1.0)
  let two = Float::from_double(2.0)
  for n in 0..<ctx.rdft_size {
    let l_re = srcl[2 * n]
    let r_re = srcr[2 * n]
    let l_im = srcl[2 * n + 1]
    let r_im = srcr[2 * n + 1]
    let lfe_re = srclfe[2 * n]
    let lfe_im = srclfe[2 * n + 1]
    let c_phase = surround_atan2f(l_im + r_im, l_re + r_re)
    let l_mag = surround_hypotf(l_re, l_im)
    let r_mag = surround_hypotf(r_re, r_im)
    let lfe_mag = surround_hypotf(lfe_re, lfe_im)
    let lfe_phase = surround_atan2f(lfe_im, lfe_re)
    let mag_total = surround_hypotf(l_mag, r_mag)
    let l_phase = surround_atan2f(l_im, l_re)
    let r_phase = surround_atan2f(r_im, r_re)
    let mut phase_dif = surround_absf(l_phase - r_phase)
    let mag_sum = l_mag + r_mag
    let c_mag = mag_sum * half
    let mag_sum2 = if mag_sum < surround_min_mag_sum { one } else { mag_sum }
    let mag_dif = (l_mag - r_mag) / mag_sum2
    if phase_dif > surround_pi {
      phase_dif = two * surround_pi - phase_dif
    }
    let (x0, y0) = surround_stereo_position(mag_dif, phase_dif)
    let (x1, y1) = surround_angle_transform(x0, y0, angle)
    let (x2, y2) = surround_focus_transform(x1, y1, focus)
    ctx.x_pos[n] = x2
    ctx.y_pos[n] = y2
    ctx.l_phase[n] = l_phase
    ctx.r_phase[n] = r_phase
    ctx.c_mag[n] = c_mag
    ctx.c_phase[n] = c_phase
    ctx.lfe_mag[n] = lfe_mag
    ctx.lfe_phase[n] = lfe_phase
    ctx.mag_total[n] = mag_total
  }
}

///|
fn surround_filter_surround(ctx : SurroundContext) -> Unit {
  let srcl = ctx.input_spectra[0]
  let srcr = ctx.input_spectra[1]
  let srcc = ctx.input_spectra[2]
  let output_lfe = ctx.output_lfe && ctx.create_lfe
  let angle = ctx.angle
  let focus = ctx.focus
  let lfe_mode = ctx.lfe_mode
  let lowcut = ctx.lowcut
  let highcut = ctx.highcut
  let one = Float::from_double(1.0)
  let two = Float::from_double(2.0)
  for n in 0..<ctx.rdft_size {
    let l_re = srcl[2 * n]
    let r_re = srcr[2 * n]
    let l_im = srcl[2 * n + 1]
    let r_im = srcr[2 * n + 1]
    let c_re = srcc[2 * n]
    let c_im = srcc[2 * n + 1]
    let c_phase = surround_atan2f(c_im, c_re)
    let c_mag = surround_hypotf(c_re, c_im)
    let l_mag = surround_hypotf(l_re, l_im)
    let r_mag = surround_hypotf(r_re, r_im)
    let mag_total0 = surround_hypotf(l_mag, r_mag)
    let l_phase = surround_atan2f(l_im, l_re)
    let r_phase = surround_atan2f(r_im, r_re)
    let mut phase_dif = surround_absf(l_phase - r_phase)
    let mag_sum = l_mag + r_mag
    let mag_sum2 = if mag_sum < surround_min_mag_sum { one } else { mag_sum }
    let mag_dif = (l_mag - r_mag) / mag_sum2
    if phase_dif > surround_pi {
      phase_dif = two * surround_pi - phase_dif
    }
    let (x0, y0) = surround_stereo_position(mag_dif, phase_dif)
    let (x1, y1) = surround_angle_transform(x0, y0, angle)
    let (x2, y2) = surround_focus_transform(x1, y1, focus)
    let (lfe_mag, mag_total) = surround_get_lfe(
      output_lfe,
      n,
      lowcut,
      highcut,
      c_mag,
      mag_total0,
      lfe_mode,
    )
    ctx.x_pos[n] = x2
    ctx.y_pos[n] = y2
    ctx.l_phase[n] = l_phase
    ctx.r_phase[n] = r_phase
    ctx.c_mag[n] = c_mag
    ctx.c_phase[n] = c_phase
    ctx.lfe_mag[n] = lfe_mag
    ctx.mag_total[n] = mag_total
  }
}

///|
fn surround_upmix_7_1_5_0_side(
  ctx : SurroundContext,
  c_re : Float,
  c_im : Float,
  mag_totall : Float,
  mag_totalr : Float,
  fl_phase : Float,
  fr_phase : Float,
  bl_phase : Float,
  br_phase : Float,
  sl_phase : Float,
  sr_phase : Float,
  xl : Float,
  yl : Float,
  xr : Float,
  yr : Float,
  n : Int32,
) -> Unit {
  let half = Float::from_double(0.5)
  let one = Float::from_double(1.0)
  let dstl = ctx.output_spectra[0]
  let dstr = ctx.output_spectra[1]
  let dstc = ctx.output_spectra[2]
  let dstlfe = ctx.output_spectra[3]
  let dstlb = ctx.output_spectra[4]
  let dstrb = ctx.output_spectra[5]
  let dstls = ctx.output_spectra[6]
  let dstrs = ctx.output_spectra[7]
  let c_phase = surround_atan2f(c_im, c_re)
  let mag_total = (mag_totall + mag_totalr) * half
  let (lfe_mag, _) = surround_get_lfe(
    ctx.output_lfe,
    n,
    ctx.lowcut,
    ctx.highcut,
    surround_hypotf(c_re, c_im),
    mag_total,
    ctx.lfe_mode,
  )
  let fl_mag = surround_powf(half * (xl + one), ctx.f_x[0]) *
    surround_powf((yl + one) * half, ctx.f_y[0]) * mag_totall
  let fr_mag = surround_powf(half * (xr + one), ctx.f_x[1]) *
    surround_powf((yr + one) * half, ctx.f_y[1]) * mag_totalr
  let lb_mag = surround_powf(half * (-xl + one), ctx.f_x[4]) *
    surround_powf((yl + one) * half, ctx.f_y[4]) * mag_totall
  let rb_mag = surround_powf(half * (-xr + one), ctx.f_x[5]) *
    surround_powf((yr + one) * half, ctx.f_y[5]) * mag_totalr
  let ls_mag = surround_powf(one - surround_absf(xl), ctx.f_x[7]) *
    surround_powf((yl + one) * half, ctx.f_y[7]) * mag_totall
  let rs_mag = surround_powf(one - surround_absf(xr), ctx.f_x[8]) *
    surround_powf((yr + one) * half, ctx.f_y[8]) * mag_totalr
  dstl[2 * n] = fl_mag * surround_cosf(fl_phase)
  dstl[2 * n + 1] = fl_mag * surround_sinf(fl_phase)
  dstr[2 * n] = fr_mag * surround_cosf(fr_phase)
  dstr[2 * n + 1] = fr_mag * surround_sinf(fr_phase)
  dstc[2 * n] = c_re
  dstc[2 * n + 1] = c_im
  dstlfe[2 * n] = lfe_mag * surround_cosf(c_phase)
  dstlfe[2 * n + 1] = lfe_mag * surround_sinf(c_phase)
  dstlb[2 * n] = lb_mag * surround_cosf(bl_phase)
  dstlb[2 * n + 1] = lb_mag * surround_sinf(bl_phase)
  dstrb[2 * n] = rb_mag * surround_cosf(br_phase)
  dstrb[2 * n + 1] = rb_mag * surround_sinf(br_phase)
  dstls[2 * n] = ls_mag * surround_cosf(sl_phase)
  dstls[2 * n + 1] = ls_mag * surround_sinf(sl_phase)
  dstrs[2 * n] = rs_mag * surround_cosf(sr_phase)
  dstrs[2 * n + 1] = rs_mag * surround_sinf(sr_phase)
}

///|
fn surround_upmix_7_1_5_1(
  ctx : SurroundContext,
  c_re : Float,
  c_im : Float,
  lfe_re : Float,
  lfe_im : Float,
  mag_totall : Float,
  mag_totalr : Float,
  fl_phase : Float,
  fr_phase : Float,
  bl_phase : Float,
  br_phase : Float,
  sl_phase : Float,
  sr_phase : Float,
  xl : Float,
  yl : Float,
  xr : Float,
  yr : Float,
  n : Int32,
) -> Unit {
  let half = Float::from_double(0.5)
  let one = Float::from_double(1.0)
  let dstl = ctx.output_spectra[0]
  let dstr = ctx.output_spectra[1]
  let dstc = ctx.output_spectra[2]
  let dstlfe = ctx.output_spectra[3]
  let dstlb = ctx.output_spectra[4]
  let dstrb = ctx.output_spectra[5]
  let dstls = ctx.output_spectra[6]
  let dstrs = ctx.output_spectra[7]
  let fl_mag = surround_powf(half * (xl + one), ctx.f_x[0]) *
    surround_powf((yl + one) * half, ctx.f_y[0]) * mag_totall
  let fr_mag = surround_powf(half * (xr + one), ctx.f_x[1]) *
    surround_powf((yr + one) * half, ctx.f_y[1]) * mag_totalr
  let lb_mag = surround_powf(half * (-xl + one), ctx.f_x[4]) *
    surround_powf((yl + one) * half, ctx.f_y[4]) * mag_totall
  let rb_mag = surround_powf(half * (-xr + one), ctx.f_x[5]) *
    surround_powf((yr + one) * half, ctx.f_y[5]) * mag_totalr
  let ls_mag = surround_powf(one - surround_absf(xl), ctx.f_x[7]) *
    surround_powf((yl + one) * half, ctx.f_y[7]) * mag_totall
  let rs_mag = surround_powf(one - surround_absf(xr), ctx.f_x[8]) *
    surround_powf((yr + one) * half, ctx.f_y[8]) * mag_totalr
  dstl[2 * n] = fl_mag * surround_cosf(fl_phase)
  dstl[2 * n + 1] = fl_mag * surround_sinf(fl_phase)
  dstr[2 * n] = fr_mag * surround_cosf(fr_phase)
  dstr[2 * n + 1] = fr_mag * surround_sinf(fr_phase)
  dstc[2 * n] = c_re
  dstc[2 * n + 1] = c_im
  dstlfe[2 * n] = lfe_re
  dstlfe[2 * n + 1] = lfe_im
  dstlb[2 * n] = lb_mag * surround_cosf(bl_phase)
  dstlb[2 * n + 1] = lb_mag * surround_sinf(bl_phase)
  dstrb[2 * n] = rb_mag * surround_cosf(br_phase)
  dstrb[2 * n + 1] = rb_mag * surround_sinf(br_phase)
  dstls[2 * n] = ls_mag * surround_cosf(sl_phase)
  dstls[2 * n + 1] = ls_mag * surround_sinf(sl_phase)
  dstrs[2 * n] = rs_mag * surround_cosf(sr_phase)
  dstrs[2 * n + 1] = rs_mag * surround_sinf(sr_phase)
}

///|
fn surround_filter_5_0_side(ctx : SurroundContext) -> Unit {
  let srcl = ctx.input_spectra[0]
  let srcr = ctx.input_spectra[1]
  let srcc = ctx.input_spectra[2]
  let srcsl = ctx.input_spectra[3]
  let srcsr = ctx.input_spectra[4]
  let two = Float::from_double(2.0)
  for n in 0..<ctx.rdft_size {
    let fl_re = srcl[2 * n]
    let fr_re = srcr[2 * n]
    let fl_im = srcl[2 * n + 1]
    let fr_im = srcr[2 * n + 1]
    let c_re = srcc[2 * n]
    let c_im = srcc[2 * n + 1]
    let sl_re = srcsl[2 * n]
    let sl_im = srcsl[2 * n + 1]
    let sr_re = srcsr[2 * n]
    let sr_im = srcsr[2 * n + 1]
    let fl_mag = surround_hypotf(fl_re, fl_im)
    let fr_mag = surround_hypotf(fr_re, fr_im)
    let fl_phase = surround_atan2f(fl_im, fl_re)
    let fr_phase = surround_atan2f(fr_im, fr_re)
    let sl_mag = surround_hypotf(sl_re, sl_im)
    let sr_mag = surround_hypotf(sr_re, sr_im)
    let sl_phase = surround_atan2f(sl_im, sl_re)
    let sr_phase = surround_atan2f(sr_im, sr_re)
    let mut phase_difl = surround_absf(fl_phase - sl_phase)
    let mut phase_difr = surround_absf(fr_phase - sr_phase)
    let magl_sum = fl_mag + sl_mag
    let magr_sum = fr_mag + sr_mag
    let mag_difl = if magl_sum < surround_min_mag_sum {
      surround_diff_sign(fl_mag, sl_mag)
    } else {
      (fl_mag - sl_mag) / magl_sum
    }
    let mag_difr = if magr_sum < surround_min_mag_sum {
      surround_diff_sign(fr_mag, sr_mag)
    } else {
      (fr_mag - sr_mag) / magr_sum
    }
    let mag_totall = surround_hypotf(fl_mag, sl_mag)
    let mag_totalr = surround_hypotf(fr_mag, sr_mag)
    let bl_phase = surround_atan2f(fl_im + sl_im, fl_re + sl_re)
    let br_phase = surround_atan2f(fr_im + sr_im, fr_re + sr_re)
    if phase_difl > surround_pi {
      phase_difl = two * surround_pi - phase_difl
    }
    if phase_difr > surround_pi {
      phase_difr = two * surround_pi - phase_difr
    }
    let (xl, yl) = surround_stereo_position(mag_difl, phase_difl)
    let (xr, yr) = surround_stereo_position(mag_difr, phase_difr)
    surround_upmix_7_1_5_0_side(
      ctx,
      c_re,
      c_im,
      mag_totall,
      mag_totalr,
      fl_phase,
      fr_phase,
      bl_phase,
      br_phase,
      sl_phase,
      sr_phase,
      xl,
      yl,
      xr,
      yr,
      n,
    )
  }
}

///|
fn surround_filter_5_1_side(ctx : SurroundContext) -> Unit {
  let srcl = ctx.input_spectra[0]
  let srcr = ctx.input_spectra[1]
  let srcc = ctx.input_spectra[2]
  let srclfe = ctx.input_spectra[3]
  let srcsl = ctx.input_spectra[4]
  let srcsr = ctx.input_spectra[5]
  let two = Float::from_double(2.0)
  for n in 0..<ctx.rdft_size {
    let fl_re = srcl[2 * n]
    let fr_re = srcr[2 * n]
    let fl_im = srcl[2 * n + 1]
    let fr_im = srcr[2 * n + 1]
    let c_re = srcc[2 * n]
    let c_im = srcc[2 * n + 1]
    let lfe_re = srclfe[2 * n]
    let lfe_im = srclfe[2 * n + 1]
    let sl_re = srcsl[2 * n]
    let sl_im = srcsl[2 * n + 1]
    let sr_re = srcsr[2 * n]
    let sr_im = srcsr[2 * n + 1]
    let fl_mag = surround_hypotf(fl_re, fl_im)
    let fr_mag = surround_hypotf(fr_re, fr_im)
    let fl_phase = surround_atan2f(fl_im, fl_re)
    let fr_phase = surround_atan2f(fr_im, fr_re)
    let sl_mag = surround_hypotf(sl_re, sl_im)
    let sr_mag = surround_hypotf(sr_re, sr_im)
    let sl_phase = surround_atan2f(sl_im, sl_re)
    let sr_phase = surround_atan2f(sr_im, sr_re)
    let mut phase_difl = surround_absf(fl_phase - sl_phase)
    let mut phase_difr = surround_absf(fr_phase - sr_phase)
    let magl_sum = fl_mag + sl_mag
    let magr_sum = fr_mag + sr_mag
    let mag_difl = if magl_sum < surround_min_mag_sum {
      surround_diff_sign(fl_mag, sl_mag)
    } else {
      (fl_mag - sl_mag) / magl_sum
    }
    let mag_difr = if magr_sum < surround_min_mag_sum {
      surround_diff_sign(fr_mag, sr_mag)
    } else {
      (fr_mag - sr_mag) / magr_sum
    }
    let mag_totall = surround_hypotf(fl_mag, sl_mag)
    let mag_totalr = surround_hypotf(fr_mag, sr_mag)
    let bl_phase = surround_atan2f(fl_im + sl_im, fl_re + sl_re)
    let br_phase = surround_atan2f(fr_im + sr_im, fr_re + sr_re)
    if phase_difl > surround_pi {
      phase_difl = two * surround_pi - phase_difl
    }
    if phase_difr > surround_pi {
      phase_difr = two * surround_pi - phase_difr
    }
    let (xl, yl) = surround_stereo_position(mag_difl, phase_difl)
    let (xr, yr) = surround_stereo_position(mag_difr, phase_difr)
    surround_upmix_7_1_5_1(
      ctx,
      c_re,
      c_im,
      lfe_re,
      lfe_im,
      mag_totall,
      mag_totalr,
      fl_phase,
      fr_phase,
      bl_phase,
      br_phase,
      sl_phase,
      sr_phase,
      xl,
      yl,
      xr,
      yr,
      n,
    )
  }
}

///|
fn surround_filter_5_1_back(ctx : SurroundContext) -> Unit {
  let srcl = ctx.input_spectra[0]
  let srcr = ctx.input_spectra[1]
  let srcc = ctx.input_spectra[2]
  let srclfe = ctx.input_spectra[3]
  let srcbl = ctx.input_spectra[4]
  let srcbr = ctx.input_spectra[5]
  let two = Float::from_double(2.0)
  for n in 0..<ctx.rdft_size {
    let fl_re = srcl[2 * n]
    let fr_re = srcr[2 * n]
    let fl_im = srcl[2 * n + 1]
    let fr_im = srcr[2 * n + 1]
    let c_re = srcc[2 * n]
    let c_im = srcc[2 * n + 1]
    let lfe_re = srclfe[2 * n]
    let lfe_im = srclfe[2 * n + 1]
    let bl_re = srcbl[2 * n]
    let bl_im = srcbl[2 * n + 1]
    let br_re = srcbr[2 * n]
    let br_im = srcbr[2 * n + 1]
    let fl_mag = surround_hypotf(fl_re, fl_im)
    let fr_mag = surround_hypotf(fr_re, fr_im)
    let fl_phase = surround_atan2f(fl_im, fl_re)
    let fr_phase = surround_atan2f(fr_im, fr_re)
    let bl_mag = surround_hypotf(bl_re, bl_im)
    let br_mag = surround_hypotf(br_re, br_im)
    let bl_phase = surround_atan2f(bl_im, bl_re)
    let br_phase = surround_atan2f(br_im, br_re)
    let mut phase_difl = surround_absf(fl_phase - bl_phase)
    let mut phase_difr = surround_absf(fr_phase - br_phase)
    let magl_sum = fl_mag + bl_mag
    let magr_sum = fr_mag + br_mag
    let mag_difl = if magl_sum < surround_min_mag_sum {
      surround_diff_sign(fl_mag, bl_mag)
    } else {
      (fl_mag - bl_mag) / magl_sum
    }
    let mag_difr = if magr_sum < surround_min_mag_sum {
      surround_diff_sign(fr_mag, br_mag)
    } else {
      (fr_mag - br_mag) / magr_sum
    }
    let mag_totall = surround_hypotf(fl_mag, bl_mag)
    let mag_totalr = surround_hypotf(fr_mag, br_mag)
    let sl_phase = surround_atan2f(fl_im + bl_im, fl_re + bl_re)
    let sr_phase = surround_atan2f(fr_im + br_im, fr_re + br_re)
    if phase_difl > surround_pi {
      phase_difl = two * surround_pi - phase_difl
    }
    if phase_difr > surround_pi {
      phase_difr = two * surround_pi - phase_difr
    }
    let (xl, yl) = surround_stereo_position(mag_difl, phase_difl)
    let (xr, yr) = surround_stereo_position(mag_difr, phase_difr)
    surround_upmix_7_1_5_1(
      ctx,
      c_re,
      c_im,
      lfe_re,
      lfe_im,
      mag_totall,
      mag_totalr,
      fl_phase,
      fr_phase,
      bl_phase,
      br_phase,
      sl_phase,
      sr_phase,
      xl,
      yl,
      xr,
      yr,
      n,
    )
  }
}

///|
fn surround_filter_spectrum(ctx : SurroundContext) -> Unit {
  match ctx.in_layout {
    0x3U => surround_filter_stereo(ctx)
    0xBU => surround_filter_2_1(ctx)
    0x7U => surround_filter_surround(ctx)
    0x607U => surround_filter_5_0_side(ctx)
    0x60FU => surround_filter_5_1_side(ctx)
    0x3FU => surround_filter_5_1_back(ctx)
    _ => ()
  }
}

///|
fn surround_fft_channel(
  ctx : SurroundContext,
  ch : Int,
  samples : Array[Array[Double]],
  start : Int32,
  nb_samples : Int32,
) -> Unit {
  let zero = Float::from_double(0.0)
  let src = ctx.input_in[ch]
  let offset = ctx.win_size - ctx.hop_size
  for i in 0..<offset {
    src[i] = src[i + ctx.hop_size]
  }
  for i in 0..<nb_samples {
    src[offset + i] = Float::from_double(samples[ch][start + i])
  }
  for i in nb_samples..<ctx.hop_size {
    src[offset + i] = zero
  }
  let win = ctx.windowed
  let lut = ctx.window_lut
  let level_in = ctx.input_levels[ch]
  for n in 0..<ctx.win_size {
    win[n] = src[n] * lut[n] * level_in
  }
  ctx.rdft.run(ctx.input_spectra[ch], win)
}

///|
fn surround_ifft_channel(
  ctx : SurroundContext,
  ch : Int,
  nb_samples : Int32,
  outputs : Array[Array[Double]],
) -> Unit {
  let zero = Float::from_double(0.0)
  ctx.irdft.run(ctx.output_out, ctx.output_spectra[ch])
  let buf = ctx.overlap[ch]
  let hop = ctx.hop_size
  let win = ctx.win_size
  for i in 0..<win {
    buf[i] = buf[i + hop]
  }
  for i in win..<(win + hop) {
    buf[i] = zero
  }
  let level_out = ctx.output_levels[ch] * ctx.win_gain
  let frame = ctx.output_out
  let lut = ctx.window_lut
  for n in 0..<win {
    buf[n] = buf[n] + frame[n] * lut[n] * level_out
  }
  for i in 0..<nb_samples {
    outputs[ch].push(buf[i].to_double())
  }
}

///|
/// Apply the `surround` upmix. Input planes must be in `chl_in` layout order
/// and the result is returned in `chl_out` layout order; the caller updates
/// the channel mask to `chl_out`. Non-power-of-two window sizes are rejected
/// because `AvTxFloat` has no composite-length RDFT.
pub fn audio_surround(
  samples : Array[Array[Double]],
  options~ : AudioSurroundOptions,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("surround requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("surround requires a positive sample rate")
  }
  if options.lfe_low >= options.lfe_high {
    return Err(
      "Low cut-off '\{options.lfe_low}' should be less than high cut-off '\{options.lfe_high}'.",
    )
  }
  guard options.win_size >= 1024 && options.win_size <= 65536 else {
    return Err("surround window size must be between 1024 and 65536")
  }
  guard (options.win_size & (options.win_size - 1)) == 0 else {
    return Err("surround window size must be a power of two")
  }
  guard options.overlap >= Float::from_double(0.0) &&
    options.overlap <= Float::from_double(1.0) else {
    return Err("surround overlap must be between 0 and 1")
  }
  guard options.level_in >= Float::from_double(0.0) &&
    options.level_in <= Float::from_double(10.0) &&
    options.level_out >= Float::from_double(0.0) &&
    options.level_out <= Float::from_double(10.0) else {
    return Err("surround levels must be between 0 and 10")
  }
  guard options.smooth >= Float::from_double(0.0) &&
    options.smooth <= Float::from_double(1.0) else {
    return Err("surround smooth must be between 0 and 1")
  }
  guard options.focus >= Float::from_double(-1.0) &&
    options.focus <= Float::from_double(1.0) else {
    return Err("surround focus must be between -1 and 1")
  }
  guard options.angle >= Float::from_double(0.0) &&
    options.angle <= Float::from_double(360.0) else {
    return Err("surround angle must be between 0 and 360")
  }
  guard options.f_i.length() == 9 && options.f_o.length() == 9 &&
    options.f_x.length() == 9 && options.f_y.length() == 9 else {
    return Err("surround channel level/spread tables must have 9 entries")
  }
  let in_channels = samples.length()
  guard in_channels == options.chl_in.popcnt().to_int() else {
    return Err("surround input channel count does not match chl_in layout")
  }
  let out_channels = options.chl_out.popcnt().to_int()
  let in_name = av_channel_layout_describe(options.chl_in, in_channels)
  let out_name = av_channel_layout_describe(options.chl_out, out_channels)
  let supported =
    surround_out_layout_supported(options.chl_out) &&
    (match options.chl_in {
      0x3U | 0xBU | 0x7U => true
      0x607U | 0x60FU | 0x3FU => options.chl_out == 0x63FU
      _ => false
    })
  if !supported {
    return Err("Unsupported upmix: '\{in_name}' -> '\{out_name}'.")
  }
  let win_size = options.win_size
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let f_x = options.f_x.copy()
  let f_y = options.f_y.copy()
  if options.all_x >= zero {
    for i in 0..<9 {
      f_x[i] = options.all_x
    }
  }
  if options.all_y >= zero {
    for i in 0..<9 {
      f_y[i] = options.all_y
    }
  }
  let input_levels = Array::make(in_channels, options.level_in)
  for n in 0..<9 {
    let idx = surround_layout_index(options.chl_in, surround_ch_map(n))
    if idx >= 0 {
      input_levels[idx] = options.f_i[n]
    }
  }
  let output_levels = Array::make(out_channels, options.level_out)
  for n in 0..<9 {
    let idx = surround_layout_index(options.chl_out, surround_ch_map(n))
    if idx >= 0 {
      output_levels[idx] = options.f_o[n]
    }
  }
  let (raw_window, default_overlap) = generate_window_func(
    win_size.to_int(),
    options.win_func,
  )
  let mut actual_overlap = options.overlap
  if actual_overlap == one {
    actual_overlap = default_overlap
  }
  let hop_raw = win_size.to_double() * (1.0 - actual_overlap.to_double())
  let hop_size : Int32 = if hop_raw > 1.0 { hop_raw.to_int() } else { 1 }
  let window_lut = Array::makei(win_size, i => {
    surround_sqrtf(raw_window[i.to_int()] / Float::from_int(win_size))
  })
  let temp_lut = Array::make(win_size, zero)
  let mut j : Int32 = 0
  while j < win_size {
    for i in 0..<win_size {
      let idx = (i + j) % win_size
      temp_lut[idx] = temp_lut[idx] + window_lut[i]
    }
    j += hop_size
  }
  let mut max : Float = zero
  for i in 0..<win_size {
    max = surround_fmaxf(temp_lut[i], max)
  }
  let win_gain = one / (max * surround_sqrtf(Float::from_int(win_size)))
  let lowcut = Float::from_double(
    options.lfe_low.to_double() / (sample_rate.to_double() * 0.5) *
    (win_size / 2).to_double(),
  )
  let highcut = Float::from_double(
    options.lfe_high.to_double() / (sample_rate.to_double() * 0.5) *
    (win_size / 2).to_double(),
  )
  let create_lfe = (options.chl_out & (1U << 3)) != 0U
  let rdft_size = win_size / 2 + 1
  let rdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=false,
    len=win_size,
    scale=one,
  ).unwrap()
  let irdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=true,
    len=win_size,
    scale=one,
  ).unwrap()
  let ctx : SurroundContext = {
    in_layout: options.chl_in,
    out_layout: options.chl_out,
    rdft_size,
    win_size,
    hop_size,
    lowcut,
    highcut,
    output_lfe: options.lfe,
    create_lfe,
    lfe_mode: options.lfe_mode,
    smooth: options.smooth,
    angle: options.angle,
    focus: options.focus,
    f_x,
    f_y,
    input_levels,
    output_levels,
    window_lut,
    win_gain,
    rdft,
    irdft,
    input_in: Array::makei(in_channels, _ => Array::make(win_size, zero)),
    input_spectra: Array::makei(
      in_channels,
      _ => Array::make(win_size + 2, zero),
    ),
    windowed: Array::make(win_size, zero),
    x_pos: Array::make(rdft_size, zero),
    y_pos: Array::make(rdft_size, zero),
    l_phase: Array::make(rdft_size, zero),
    r_phase: Array::make(rdft_size, zero),
    c_phase: Array::make(rdft_size, zero),
    c_mag: Array::make(rdft_size, zero),
    lfe_mag: Array::make(rdft_size, zero),
    lfe_phase: Array::make(rdft_size, zero),
    mag_total: Array::make(rdft_size, zero),
    factors: Array::makei(
      out_channels,
      _ => Array::make(rdft_size, zero),
    ),
    sfactors: Array::makei(
      out_channels,
      _ => Array::make(rdft_size, zero),
    ),
    output_mag: Array::makei(
      out_channels,
      _ => Array::make(rdft_size, zero),
    ),
    output_ph: Array::makei(
      out_channels,
      _ => Array::make(rdft_size, zero),
    ),
    output_spectra: Array::makei(
      out_channels,
      _ => Array::make(win_size + 2, zero),
    ),
    overlap: Array::makei(
      out_channels,
      _ => Array::make(win_size * 2, zero),
    ),
    output_out: Array::make(win_size, zero),
  }
  let outputs = Array::makei(out_channels, _ => {
    let plane : Array[Double] = []
    plane
  })
  let per_channel_upmix = options.chl_in is 0x3U ||
    options.chl_in is 0xBU ||
    options.chl_in is 0x7U
  let mut start : Int32 = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < hop_size { remaining } else { hop_size }
    for ch in 0..<in_channels {
      surround_fft_channel(ctx, ch, samples, start, nb_samples)
    }
    surround_filter_spectrum(ctx)
    for ch in 0..<out_channels {
      if per_channel_upmix {
        match options.chl_in {
          0x3U => surround_stereo_upmix(ctx, ch)
          0xBU => surround_l2_1_upmix(ctx, ch)
          0x7U => surround_surround_upmix(ctx, ch)
          _ => ()
        }
      }
      surround_ifft_channel(ctx, ch, nb_samples, outputs)
    }
    start += nb_samples
  }
  Ok(outputs)
}
