// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aiir.c.
// Copyright (c) 2018 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: an infinite
// impulse response filter with user supplied coefficients. The
// coefficients arrive as strings, in the coefficient formats upstream
// offers (transfer function, analog transfer function, Z-plane pairs,
// polar pairs, S-plane pairs, lattice-ladder), and the sample formats
// follow the `precision` option. The frequency response drawing is not
// ported: it feeds a video pad this CLI has no equivalent for.
// The arithmetic always runs in double, as upstream's four sample type
// macros share it; the types only decide how samples are read, clipped
// and written. The serial processor reads the plane it writes, like the
// upstream in-place frame.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The coefficient format of the `format` option.
pub(all) enum AudioIirFormat {
  LatticeLadder
  AnalogTransfer
  Transfer
  ZPole
  PoleRadians
  PoleDegrees
  SPlane
}

///|
/// The `process` option.
pub(all) enum AudioIirProcess {
  Direct
  Serial
  Parallel
}

///|
/// The `precision` option; it fixes the sample format of the links.
pub(all) enum AudioIirPrecision {
  Dbl
  Flt
  I32
  I16
}

///|
/// The options of one `aiir` filter; the coefficient strings stay raw
/// because upstream reads them per channel at link configuration time.
pub(all) struct AudioIirOptions {
  zeros : String
  poles : String
  gains : String
  dry : Double
  wet : Double
  format : AudioIirFormat
  process : AudioIirProcess
  precision : AudioIirPrecision
  normalize : Bool
  mix : Double
}

///|
/// One second order section of a serial or parallel decomposition.
priv struct AudioIirBiquad {
  mut b0 : Double
  mut b1 : Double
  mut b2 : Double
  a1 : Double
  a2 : Double
  mut w1 : Double
  mut w2 : Double
}

///|
/// Apply `aiir` to every channel of `samples`. The coefficient strings
/// repeat their last `|`-separated part to cover all channels, as the
/// upstream string parser does.
pub fn audio_aiir(
  samples : Array[Array[Double]],
  options~ : AudioIirOptions,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("aiir requires equally sized PCM planes")
  }
  let channels = samples.length()
  let format = options.format
  let process = options.process
  guard dry_wet_mix_ok(options) else {
    return Err("aiir dry, wet and mix must be from 0 to 1")
  }
  // Lattice-ladder and transfer function coefficients only have a direct
  // processor.
  if format is LatticeLadder && !(process is Direct) {
    return Err("Only direct processing is implemented for lattice-ladder function.")
  }
  if format_lands_transfer(format) && !(process is Direct) {
    return Err(
      if process is Serial {
        "Serial processing is not implemented for transfer function."
      } else {
        "Parallel processing is not implemented for transfer function."
      },
    )
  }
  let gains = match parse_gains(options.gains, channels) {
    Ok(gains) => gains
    Err(message) => return Err(message)
  }
  let complex = format_pairs(format)
  let a_list = match parse_coefficients(options.poles, channels, complex) {
    Ok(list) => list
    Err(message) => return Err(message)
  }
  let b_list = match parse_coefficients(options.zeros, channels, complex) {
    Ok(list) => list
    Err(message) => return Err(message)
  }
  let mut format_now = format
  // Analog transfer functions turn into digital ones coefficient by
  // coefficient, before any of the processing decisions below.
  if format_now is AnalogTransfer {
    for ch in 0..<channels {
      convert_sf2tf(a_list[ch])
      convert_sf2tf(b_list[ch])
    }
    format_now = Transfer
  } else if format_now is PoleRadians {
    for ch in 0..<channels {
      convert_polar(a_list[ch], false)
      convert_polar(b_list[ch], false)
    }
  } else if format_now is PoleDegrees {
    for ch in 0..<channels {
      convert_polar(a_list[ch], true)
      convert_polar(b_list[ch], true)
    }
  } else if format_now is SPlane {
    for ch in 0..<channels {
      convert_splane(a_list[ch])
      convert_splane(b_list[ch])
    }
  }
  if format_now is LatticeLadder {
    for ch in 0..<channels {
      if a_list[ch].length() != b_list[ch].length() + 1 {
        return Err(
          "Number of ladder coefficients must be one more than number of reflection coefficients.",
        )
      }
    }
    return run_lattice(samples, a_list, b_list, gains, options, channels)
  }
  if format_pairs(format_now) {
    if process is Direct {
      // The pole and zero pairs expand into polynomials first. The
      // channel gain is not baked in; the runtime applies it.
      for ch in 0..<channels {
        let expanded_a = match expand_pairs(a_list[ch]) {
          Ok(list) => list
          Err(message) => return Err(message)
        }
        let expanded_b = match expand_pairs(b_list[ch]) {
          Ok(list) => list
          Err(message) => return Err(message)
        }
        a_list[ch] = expanded_a
        b_list[ch] = expanded_b
        normalize_transfer(b_list[ch], a_list[ch], options.normalize)
      }
      return run_direct(samples, b_list, a_list, gains, options, channels)
    }
    // Serial and parallel run on second order sections decomposed from
    // the pairs.
    let biquads : Array[Array[AudioIirBiquad]] = []
    for ch in 0..<channels {
      match decompose_zp2biquads(a_list[ch], b_list[ch], gains[ch], options.normalize) {
        Ok(sections) => biquads.push(sections)
        Err(message) => return Err(message)
      }
    }
    if process is Serial {
      return run_serial(samples, biquads, gains, options, channels)
    }
    let parallel : Array[Array[AudioIirBiquad]] = []
    let firs = Array::make(channels, 0.0)
    for ch in 0..<channels {
      match convert_serial2parallel(biquads[ch]) {
        Ok((sections, fir)) => {
          parallel.push(sections)
          firs[ch] = fir
        }
        Err(message) => return Err(message)
      }
    }
    return run_parallel(samples, parallel, firs, gains, options, channels)
  }
  // Transfer function coefficients: normalize, bake the channel gain
  // into the numerator and run directly.
  for ch in 0..<channels {
    let a = a_list[ch]
    let b = b_list[ch]
    for i in 1..<a.length() {
      a[i] = a[i] / a[0]
    }
    a[0] = 1.0
    for i in 0..<b.length() {
      b[i] = b[i] * gains[ch]
    }
    normalize_transfer(b, a, options.normalize)
  }
  run_direct(samples, b_list, a_list, gains, options, channels)
}

///|
fn dry_wet_mix_ok(options : AudioIirOptions) -> Bool {
  options.dry >= 0.0 &&
  options.dry <= 1.0 &&
  options.wet >= 0.0 &&
  options.wet <= 1.0 &&
  options.mix >= 0.0 &&
  options.mix <= 1.0
}

///|
/// The formats whose coefficients end up as plain transfer functions.
fn format_lands_transfer(format : AudioIirFormat) -> Bool {
  format is Transfer || format is AnalogTransfer
}

///|
/// The formats whose coefficients are complex pole/zero pairs.
fn format_pairs(format : AudioIirFormat) -> Bool {
  format is ZPole ||
  format is PoleRadians ||
  format is PoleDegrees ||
  format is SPlane
}

///|
/// Scale a value from the plane domain onto the working grid of the
/// precision. Reading follows the C conversions of the four sample
/// types; integer grids work in counts.
fn aiir_quantize_in(value : Double, precision : AudioIirPrecision) -> Double {
  match precision {
    Dbl => value
    Flt => Float::from_double(value).to_double()
    I32 => biquad_lrint(value * 2147483648.0).to_double()
    I16 =>
      biquad_lrint(value * 32768.0)
        .clamp(min=-32768L, max=32767L)
        .to_double()
  }
}

///|
/// The count an output sample holds before it is scaled down: C assigns
/// the double to the integer sample type, which truncs towards zero.
fn aiir_store_count(value : Double, precision : AudioIirPrecision) -> Double {
  match precision {
    Dbl => value
    Flt => Float::from_double(value).to_double()
    I32 => {
      let low = -2147483648.0
      let high = 2147483647.0
      if value < low {
        low
      } else if value > high {
        high
      } else {
        value.trunc()
      }
    }
    I16 => {
      let low = -32768.0
      let high = 32767.0
      if value < low {
        low
      } else if value > high {
        high
      } else {
        value.trunc()
      }
    }
  }
}

///|
/// The final mix loop of the parallel processor stores without the clip
/// test. C narrows the double through `cvttsd2si`: the 32-bit target of
/// an `int32_t` yields the indefinite `INT32_MIN` when out of range,
/// while the 64-bit register a compiler uses for an `int16_t` keeps the
/// value exact, so the stored low 16 bits wrap around.
fn aiir_store_unclipped(value : Double, precision : AudioIirPrecision) -> Double {
  match precision {
    Dbl => value
    Flt => Float::from_double(value).to_double()
    I32 => {
      if value.is_nan() ||
        value >= 2147483648.0 ||
        value < -2147483648.0 {
        -2147483648.0
      } else {
        value.trunc()
      }
    }
    I16 => {
      if value.is_nan() ||
        value >= 9223372036854775807.0 ||
        value < -9223372036854775808.0 {
        0.0
      } else {
        let bits = value.to_int64() & 0xFFFF
        let unsigned = bits.to_int()
        if unsigned >= 32768 {
          (unsigned - 65536).to_double()
        } else {
          unsigned.to_double()
        }
      }
    }
  }
}

///|
fn aiir_scale(precision : AudioIirPrecision) -> Double {
  match precision {
    Dbl | Flt => 1.0
    I32 => 2147483648.0
    I16 => 32768.0
  }
}

///|
/// Split a `|`-separated option into one part per channel, repeating
/// the last part, as upstream's string tokenizer does. Consecutive
/// separators collapse into one.
fn aiir_channel_parts(spec : String, channels : Int) -> Array[String] {
  let parts : Array[String] = []
  for part in spec.split("|") {
    if parts.is_empty() || part != "" {
      parts.push(part.to_owned())
    }
  }
  let out = []
  for ch in 0..<channels {
    out.push(parts[ch.min(parts.length() - 1)])
  }
  out
}

///|
fn parse_gains(spec : String, channels : Int) -> Result[Array[Double], String] {
  let out = []
  for part in aiir_channel_parts(spec, channels) {
    let gain = @string.parse_double(part) catch {
      _ => return Err("Invalid gains supplied: \{part}")
    }
    if !gain.is_finite() {
      return Err("Invalid gains supplied: \{part}")
    }
    out.push(gain)
  }
  Ok(out)
}

///|
/// One channel's coefficients: space-separated real numbers, or for the
/// pair formats `re+imi`-style tokens. The item count comes from the
/// spaces plus one, exactly as upstream counts them, and missing tokens
/// stay zero.
fn parse_coefficients(
  spec : String,
  channels : Int,
  complex : Bool,
) -> Result[Array[Array[Double]], String] {
  let out = []
  for part in aiir_channel_parts(spec, channels) {
    let mut count = 1
    for ch in part {
      if ch == ' ' {
        count += 1
      }
    }
    let items : Array[String] = []
    for token in part.split(" ") {
      if token != "" {
        items.push(token.to_owned())
      }
    }
    let coefficients : Array[Double] = []
    for i in 0..<count {
      let item = if i < items.length() {
        items[i]
      } else {
        ""
      }
      if complex {
        let pair = match parse_complex(item) {
          Ok(pair) => pair
          Err(message) => return Err("Invalid coefficients supplied: \{message}")
        }
        coefficients.push(pair.0)
        coefficients.push(pair.1)
      } else {
        let value = if item == "" {
          0.0
        } else {
          @string.parse_double(item) catch {
            _ => return Err("Invalid coefficients supplied: \{item}")
          }
        }
        if item != "" && !value.is_finite() {
          return Err("Invalid coefficients supplied: \{item}")
        }
        coefficients.push(value)
      }
    }
    out.push(coefficients)
  }
  Ok(out)
}

///|
/// Parse one `re+imi`-style token: a real part, a sign between digits,
/// an imaginary or angular part, and an optional trailing `i`, `r` or
/// `d`. The upstream scanner stops after the second number, so it never
/// looks at the suffix; this parser accepts the same shapes.
fn parse_complex(item : String) -> Result[(Double, Double), String] {
  guard item.length() >= 2 else {
    return Err(item)
  }
  let mut body = item
  let suffix = item[item.length() - 1]
  if suffix == 'i' || suffix == 'r' || suffix == 'd' {
    body = item[:item.length() - 1].to_owned()
  }
  // The split sign must sit between digits, so exponents stay whole.
  let mut at = -1
  for i in 1..<(body.length() - 1) {
    let ch = body[i]
    if (ch == '+' || ch == '-') &&
      body[i - 1] >= '0' &&
      body[i - 1] <= '9' &&
      body[i + 1] >= '0' &&
      body[i + 1] <= '9' {
      at = i
      break
    }
  }
  guard at > 0 else { return Err(item) }
  let re = @string.parse_double(body[:at].to_owned()) catch {
    _ => return Err(item)
  }
  let im = @string.parse_double(body[at:].to_owned()) catch {
    _ => return Err(item)
  }
  if !re.is_finite() || !im.is_finite() {
    return Err(item)
  }
  Ok((re, im))
}

///|
/// The product of `(z - p)` over the given pairs, highest power first,
/// as real coefficients; upstream rejects results with an imaginary
/// part.
fn expand_pairs(pairs : Array[Double]) -> Result[Array[Double], String] {
  let n = pairs.length() / 2
  let coefs = Array::make((n + 1) * 2, 0.0)
  coefs[2 * n] = 1.0
  for i in 1..=n {
    for j in (n - i)..<n {
      let re = coefs[2 * (j + 1)] * pairs[2 * (i - 1)] -
        coefs[2 * (j + 1) + 1] * pairs[2 * (i - 1) + 1]
      let im = coefs[2 * (j + 1)] * pairs[2 * (i - 1) + 1] +
        coefs[2 * (j + 1) + 1] * pairs[2 * (i - 1)]
      coefs[2 * j] = coefs[2 * j] - re
      coefs[2 * j + 1] = coefs[2 * j + 1] - im
    }
  }
  // Upstream compares against FLT_EPSILON.
  let epsilon = @libavutil.av_pow(2.0, -23.0)
  for i in 0..=n {
    if coefs[2 * i + 1].abs() > epsilon {
      return Err("poles/zeros are not complex conjugates")
    }
  }
  Ok(Array::makei(n + 1, i => coefs[2 * (n - i)]))
}

///|
/// Scale the numerator so that it sums to the denominator; upstream
/// skips this when the numerator sums to nearly zero.
fn normalize_transfer(b : Array[Double], a : Array[Double], normalize : Bool) -> Unit {
  if !normalize {
    return
  }
  let mut sum_den = 0.0
  for value in b {
    sum_den += value
  }
  if sum_den > 0.000001 {
    let mut sum_num = 0.0
    for value in a {
      sum_num += value
    }
    let factor = sum_num / sum_den
    for i in 0..<b.length() {
      b[i] = b[i] * factor
    }
  }
}

///|
/// `fact` of the analog transform: upstream returns 1 for zero and
/// negative arguments alike.
fn aiir_fact(i : Double) -> Double {
  if i <= 0.0 {
    return 1.0
  }
  i * aiir_fact(i - 1.0)
}

///|
/// One coefficient of the analog transfer function to digital one.
fn coef_sf2zf(a : Array[Double], n : Int) -> Double {
  let big_n = a.length() - 1
  let mut z = 0.0
  for i in 0..=big_n {
    let mut acc = 0.0
    let low = (n - big_n + i).max(0)
    let high = i.min(n)
    for k in low..=high {
      let term = (aiir_fact(i.to_double()) * aiir_fact((big_n - i).to_double())) /
        (aiir_fact(k.to_double()) *
        aiir_fact((i - k).to_double()) *
        aiir_fact((n - k).to_double()) *
        aiir_fact((big_n - i - n + k).to_double()))
      acc += term * (if (k & 1) == 1 { -1.0 } else { 1.0 })
    }
    z += a[i] * @libavutil.av_pow(2.0, i.to_double()) * acc
  }
  z
}

///|
fn convert_sf2tf(coefficients : Array[Double]) -> Unit {
  let temp = coefficients.copy()
  for n in 0..<coefficients.length() {
    coefficients[n] = coef_sf2zf(temp, n)
  }
}

///|
fn convert_polar(pairs : Array[Double], degrees : Bool) -> Unit {
  for n in 0..<(pairs.length() / 2) {
    let r = pairs[2 * n]
    let mut angle = pairs[2 * n + 1]
    if degrees {
      angle = @math.PI * angle / 180.0
    }
    pairs[2 * n] = r * @libavutil.av_cos(angle)
    pairs[2 * n + 1] = r * @libavutil.av_sin(angle)
  }
}

///|
fn convert_splane(pairs : Array[Double]) -> Unit {
  for n in 0..<(pairs.length() / 2) {
    let sr = pairs[2 * n]
    let si = pairs[2 * n + 1]
    pairs[2 * n] = @libavutil.av_exp(sr) * @libavutil.av_cos(si)
    pairs[2 * n + 1] = @libavutil.av_exp(sr) * @libavutil.av_sin(si)
  }
}

///|
/// Decompose one channel's poles and zeros into second order sections.
/// The outmost pole pairs with the nearest zero, each with its exact
/// conjugate; used pairs are marked NaN, like upstream's buffers.
fn decompose_zp2biquads(
  a_pairs : Array[Double],
  b_pairs : Array[Double],
  gain : Double,
  normalize : Bool,
) -> Result[Array[AudioIirBiquad], String] {
  let nb_biquads = (a_pairs.length().max(b_pairs.length()) / 2 + 1) / 2
  let biquads : Array[AudioIirBiquad] = []
  let left_a = a_pairs.copy()
  let left_b = b_pairs.copy()
  let not_a_number = 0.0 / 0.0
  let mut section = 0
  while section < nb_biquads {
    let mut outmost = (-1, -1)
    let mut nearest = (-1, -1)
    let mut max_mag = 0.0
    for i in 0..<(left_a.length() / 2) {
      if left_a[2 * i].is_nan() || left_a[2 * i + 1].is_nan() {
        continue
      }
      let mag = @libavutil.av_hypot(left_a[2 * i], left_a[2 * i + 1])
      if mag > max_mag {
        max_mag = mag
        outmost = (i, outmost.1)
      }
    }
    for i in 0..<(left_a.length() / 2) {
      if left_a[2 * i].is_nan() || left_a[2 * i + 1].is_nan() {
        continue
      }
      if left_a[2 * i] == left_a[2 * outmost.0] &&
        left_a[2 * i + 1] == -left_a[2 * outmost.0 + 1] {
        outmost = (outmost.0, i)
        break
      }
    }
    if outmost.0 < 0 || outmost.1 < 0 {
      return Err("poles/zeros are not complex conjugates")
    }
    let mut min_distance = @libavutil.av_pow(2.0, 1023.0)
    for i in 0..<(left_b.length() / 2) {
      if left_b[2 * i].is_nan() || left_b[2 * i + 1].is_nan() {
        continue
      }
      let distance = @libavutil.av_hypot(
        left_a[2 * outmost.0] - left_b[2 * i],
        left_a[2 * outmost.0 + 1] - left_b[2 * i + 1],
      )
      if distance < min_distance {
        min_distance = distance
        nearest = (i, nearest.1)
      }
    }
    for i in 0..<(left_b.length() / 2) {
      if left_b[2 * i].is_nan() || left_b[2 * i + 1].is_nan() {
        continue
      }
      if left_b[2 * i] == left_b[2 * nearest.0] &&
        left_b[2 * i + 1] == -left_b[2 * nearest.0 + 1] {
        nearest = (nearest.0, i)
        break
      }
    }
    if nearest.0 < 0 || nearest.1 < 0 {
      return Err("poles/zeros are not complex conjugates")
    }
    let poles = [left_a[2 * outmost.0], left_a[2 * outmost.0 + 1], 0.0, 0.0]
    let zeros = [left_b[2 * nearest.0], left_b[2 * nearest.0 + 1], 0.0, 0.0]
    if !(nearest.0 == nearest.1 && outmost.0 == outmost.1) {
      poles[2] = left_a[2 * outmost.1]
      poles[3] = left_a[2 * outmost.1 + 1]
      zeros[2] = left_b[2 * nearest.1]
      zeros[3] = left_b[2 * nearest.1 + 1]
    }
    let b = match expand_pairs(zeros) {
      Ok(list) => list
      Err(message) => return Err(message)
    }
    let a = match expand_pairs(poles) {
      Ok(list) => list
      Err(message) => return Err(message)
    }
    left_a[2 * outmost.0] = not_a_number
    left_a[2 * outmost.0 + 1] = not_a_number
    left_a[2 * outmost.1] = not_a_number
    left_a[2 * outmost.1 + 1] = not_a_number
    left_b[2 * nearest.0] = not_a_number
    left_b[2 * nearest.0 + 1] = not_a_number
    left_b[2 * nearest.1] = not_a_number
    left_b[2 * nearest.1 + 1] = not_a_number
    // The expanded arrays read highest power first, so the leading
    // coefficient is at index 0.
    let biquad : AudioIirBiquad = {
      b0: b[0] / a[0],
      b1: b[1] / a[0],
      b2: b[2] / a[0],
      a1: a[1] / a[0],
      a2: a[2] / a[0],
      w1: 0.0,
      w2: 0.0,
    }
    if normalize && (biquad.b0 + biquad.b1 + biquad.b2).abs() > 0.000001 {
      let factor = (1.0 + biquad.a1 + biquad.a2) /
        (biquad.b0 + biquad.b1 + biquad.b2)
      biquad.b0 = biquad.b0 * factor
      biquad.b1 = biquad.b1 * factor
      biquad.b2 = biquad.b2 * factor
    }
    // Only the first section carries the channel gain.
    let section_gain = if section == 0 { gain } else { 1.0 }
    biquad.b0 = biquad.b0 * section_gain
    biquad.b1 = biquad.b1 * section_gain
    biquad.b2 = biquad.b2 * section_gain
    biquads.push(biquad)
    section += 1
  }
  Ok(biquads)
}

///|
/// Run one biquad transfer function over `x` into `y` with fresh state,
/// as the decomposition's impulse responses do.
fn aiir_biquad_process(
  x : Array[Double],
  y : Array[Double],
  length : Int,
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
) -> Unit {
  let mut w1 = 0.0
  let mut w2 = 0.0
  let a1 = -a1
  let a2 = -a2
  for n in 0..<length {
    let input = x[n]
    let out = input * b0 + w1
    y[n] = out
    w1 = b1 * input + w2 + a1 * out
    w2 = b2 * input + a2 * out
  }
}

///|
/// Turn the serial second order sections of one channel into a parallel
/// bank: solve for the per-section feedforward pairs and return the
/// direct FIR term the solver found.
fn convert_serial2parallel(
  biquads : Array[AudioIirBiquad],
) -> Result[(Array[AudioIirBiquad], Double), String] {
  let nb_biquads = biquads.length()
  let length = nb_biquads * 2 + 1
  let impulse = Array::make(length, 0.0)
  let y = Array::make(length, 0.0)
  let resp = Array::make(length, 0.0)
  let n = length - 1
  let matrix = Array::make(n * n, 0.0)
  let lu = Array::make(n * n, 0.0)
  impulse[0] = 1.0
  for section in 0..<nb_biquads {
    let biquad = biquads[section]
    let source = if section == 0 { impulse } else { y }
    aiir_biquad_process(
      source, y, length, biquad.b0, biquad.b1, biquad.b2, biquad.a1, biquad.a2,
    )
  }
  for section in 0..<nb_biquads {
    let biquad = biquads[section]
    aiir_biquad_process(
      impulse, resp, length - 1, 1.0, 0.0, 0.0, biquad.a1, biquad.a2,
    )
    // The delayed copy sits one slot into the second row, leaving a
    // zero at the row start: its column holds resp[i - 1].
    for i in 0..<n {
      matrix[section * 2 * n + i] = resp[i]
    }
    for i in 0..<(n - 1) {
      matrix[section * 2 * n + n + 1 + i] = resp[i]
    }
    for i in 0..<length {
      resp[i] = 0.0
    }
  }
  // The vector starts one element into `y`, the scratch one element into
  // `impulse`; the first sample stays the direct term.
  let vector = Array::makei(n, i => y[i + 1])
  let scratch = Array::makei(n, i => impulse[i + 1])
  solve_iir(matrix, vector, n, scratch, resp, lu)
  let out : Array[AudioIirBiquad] = []
  for section in 0..<nb_biquads {
    let biquad = biquads[section]
    let part : AudioIirBiquad = {
      b0: 0.0,
      b1: resp[section * 2],
      b2: resp[section * 2 + 1],
      a1: biquad.a1,
      a2: biquad.a2,
      w1: 0.0,
      w2: 0.0,
    }
    out.push(part)
  }
  Ok((out, y[0]))
}

///|
/// Solve `matrix * x = vector` through an LU decomposition, written
/// after upstream's `solve` with its transposed reads.
fn solve_iir(
  matrix : Array[Double],
  vector : Array[Double],
  n : Int,
  y : Array[Double],
  x : Array[Double],
  lu : Array[Double],
) -> Unit {
  for i in 0..<n {
    for j in i..<n {
      let mut sum = 0.0
      for k in 0..<i {
        sum += lu[i * n + k] * lu[k * n + j]
      }
      lu[i * n + j] = matrix[j * n + i] - sum
    }
    for j in (i + 1)..<n {
      let mut sum = 0.0
      for k in 0..<i {
        sum += lu[j * n + k] * lu[k * n + i]
      }
      lu[j * n + i] = (1.0 / lu[i * n + i]) * (matrix[i * n + j] - sum)
    }
  }
  for i in 0..<n {
    let mut sum = 0.0
    for k in 0..<i {
      sum += lu[i * n + k] * y[k]
    }
    y[i] = vector[i] - sum
  }
  let mut i = n - 1
  while i >= 0 {
    let mut sum = 0.0
    for k in (i + 1)..<n {
      sum += lu[i * n + k] * x[k]
    }
    x[i] = (1.0 / lu[i * n + i]) * (y[i] - sum)
    i -= 1
  }
}

///|
/// The direct difference equation over the whole plane. The caches
/// shift by one before every sample, as upstream's memmoves do.
fn run_direct(
  samples : Array[Array[Double]],
  b_list : Array[Array[Double]],
  a_list : Array[Array[Double]],
  gains : Array[Double],
  options : AudioIirOptions,
  channels : Int,
) -> Result[Array[Array[Double]], String] {
  let ig = options.dry
  let og = options.wet
  let mix = options.mix
  let imix = 1.0 - mix
  let precision = options.precision
  let scale = aiir_scale(precision)
  Ok(
    Array::makei(channels, ch => {
      let source = samples[ch]
      let a = a_list[ch]
      let b = b_list[ch]
      let g = gains[ch]
      let nb_a = a.length()
      let nb_b = b.length()
      let ic = Array::make(nb_b + 1, 0.0)
      let oc = Array::make(nb_a + 1, 0.0)
      Array::makei(source.length(), n => {
        let mut sample = 0.0
        let mut x = nb_b - 2
        while x >= 0 {
          ic[x + 1] = ic[x]
          x -= 1
        }
        x = nb_a - 2
        while x >= 0 {
          oc[x + 1] = oc[x]
          x -= 1
        }
        ic[0] = aiir_quantize_in(source[n], precision) * ig
        for i in 0..<nb_b {
          sample += b[i] * ic[i]
        }
        for i in 1..<nb_a {
          sample -= a[i] * oc[i]
        }
        oc[0] = sample
        sample *= og * g
        sample = sample * mix + ic[0] * imix
        aiir_store_count(sample, precision) / scale
      })
    }),
  )
}

///|
/// The serial second order section chain. The plane works like the
/// upstream in-place frame: every section reads what the previous one
/// wrote, and the quantized input is where the cascade starts.
fn run_serial(
  samples : Array[Array[Double]],
  biquad_list : Array[Array[AudioIirBiquad]],
  gains : Array[Double],
  options : AudioIirOptions,
  channels : Int,
) -> Result[Array[Array[Double]], String] {
  let ig = options.dry
  let og = options.wet
  let mix = options.mix
  let imix = 1.0 - mix
  let precision = options.precision
  let scale = aiir_scale(precision)
  Ok(
    Array::makei(channels, ch => {
      let source = samples[ch]
      let biquads = biquad_list[ch]
      let nb_biquads = biquads.length()
      let g = gains[ch]
      let counts = Array::make(source.length(), 0.0)
      for n in 0..<source.length() {
        counts[n] = aiir_quantize_in(source[n], precision)
      }
      let mut i = nb_biquads - 1
      while i >= 0 {
        let biquad = biquads[i]
        let a1 = -biquad.a1
        let a2 = -biquad.a2
        let b0 = biquad.b0
        let b1 = biquad.b1
        let b2 = biquad.b2
        let mut w1 = biquad.w1
        let mut w2 = biquad.w2
        for n in 0..<source.length() {
          let i0 = ig * counts[n]
          let mut o0 = i0 * b0 + w1
          w1 = b1 * i0 + w2 + a1 * o0
          w2 = b2 * i0 + a2 * o0
          o0 *= og * g
          o0 = o0 * mix + imix * i0
          counts[n] = aiir_store_count(o0, precision)
        }
        biquad.w1 = w1
        biquad.w2 = w2
        i -= 1
      }
      counts.map(fn(value) { value / scale })
    }),
  )
}

///|
/// The parallel bank: every section reads the same quantized input and
/// accumulates into the shared quantized output, then the direct FIR
/// term and the dry mix follow, both without the clip test.
fn run_parallel(
  samples : Array[Array[Double]],
  biquad_list : Array[Array[AudioIirBiquad]],
  firs : Array[Double],
  gains : Array[Double],
  options : AudioIirOptions,
  channels : Int,
) -> Result[Array[Array[Double]], String] {
  let ig = options.dry
  let og = options.wet
  let mix = options.mix
  let imix = 1.0 - mix
  let precision = options.precision
  let scale = aiir_scale(precision)
  Ok(
    Array::makei(channels, ch => {
      let source = samples[ch]
      let biquads = biquad_list[ch]
      let nb_biquads = biquads.length()
      let fir = firs[ch]
      let g = gains[ch]
      let counts = Array::make(source.length(), 0.0)
      for i in 0..<nb_biquads {
        let biquad = biquads[i]
        let a1 = -biquad.a1
        let a2 = -biquad.a2
        let b1 = biquad.b1
        let b2 = biquad.b2
        let mut w1 = biquad.w1
        let mut w2 = biquad.w2
        for n in 0..<source.length() {
          let i0 = ig * aiir_quantize_in(source[n], precision)
          let mut o0 = w1
          w1 = b1 * i0 + w2 + a1 * o0
          w2 = b2 * i0 + a2 * o0
          o0 *= og * g
          o0 += counts[n]
          counts[n] = aiir_store_count(o0, precision)
        }
        biquad.w1 = w1
        biquad.w2 = w2
      }
      for n in 0..<source.length() {
        let input = aiir_quantize_in(source[n], precision)
        counts[n] = aiir_store_unclipped(counts[n] + fir * input, precision)
        counts[n] = aiir_store_unclipped(counts[n] * mix + imix * input, precision)
      }
      counts.map(fn(value) { value / scale })
    }),
  )
}

///|
/// The lattice-ladder form: `v` holds the ladder gains, `k` the
/// reflection coefficients, both read as real numbers.
fn run_lattice(
  samples : Array[Array[Double]],
  a_list : Array[Array[Double]],
  b_list : Array[Array[Double]],
  gains : Array[Double],
  options : AudioIirOptions,
  channels : Int,
) -> Result[Array[Array[Double]], String] {
  let ig = options.dry
  let og = options.wet
  let mix = options.mix
  let precision = options.precision
  let scale = aiir_scale(precision)
  Ok(
    Array::makei(channels, ch => {
      let source = samples[ch]
      let v = a_list[ch]
      let k = b_list[ch]
      let nb_stages = k.length()
      let g = gains[ch]
      let x = Array::make(nb_stages + 2, 0.0)
      Array::makei(source.length(), n => {
        let input = aiir_quantize_in(source[n], precision) * ig
        let mut out = 0.0
        let mut n1 = input
        let mut i = nb_stages - 1
        while i >= 0 {
          let n0 = n1 - k[i] * x[i]
          let p0 = n0 * k[i] + x[i]
          out += p0 * v[i + 1]
          x[i] = p0
          n1 = n0
          i -= 1
        }
        out += n1 * v[0]
        let mut j = nb_stages - 1
        while j >= 0 {
          x[j + 1] = x[j]
          j -= 1
        }
        x[0] = n1
        out *= og * g
        out = out * mix + input * (1.0 - mix)
        aiir_store_count(out, precision) / scale
      })
    }),
  )
}


///|
test "aiir parses signed complex pairs" {
  guard parse_complex("1+0i") is Ok((1.0, 0.0)) else { fail("1+0i") }
  guard parse_complex("0.6-34.4d") is Ok((0.6, -34.4)) else { fail("0.6-34.4d") }
  guard parse_complex("-1+2i") is Ok((-1.0, 2.0)) else { fail("-1+2i") }
  guard parse_complex("1") is Err(_) else { fail("a lone number is no pair") }
}

///|
test "aiir expands conjugate pairs into a real polynomial" {
  guard expand_pairs([1.0, 0.0, -1.0, 0.0]) is Ok([1.0, 0.0, -1.0]) else {
    fail("(z-1)(z+1) = z^2 - 1")
  }
  guard expand_pairs([0.5, 0.3]) is Err(_) else {
    fail("a lone complex root leaves an imaginary part")
  }
}

///|
test "aiir turns a first order analog transfer function into itself" {
  let coefficients = [1.0]
  convert_sf2tf(coefficients)
  assert_eq(coefficients, [1.0])
}

///|
test "aiir passes a flat transfer function through and bakes the gain twice" {
  let input = [[0.5, -0.25], [0.125, -0.0625]]
  let flat = audio_aiir(
    input,
    options={ zeros: "1", poles: "1", gains: "1|1", dry: 1.0, wet: 1.0, format: Transfer, process: Direct, precision: Dbl, normalize: false, mix: 1.0 },
  ).unwrap()
  assert_eq(flat[0], [0.5, -0.25])
  // Upstream multiplies the gain into the numerator and again at runtime.
  let gained = audio_aiir(
    input,
    options={ zeros: "1", poles: "1", gains: "2|2", dry: 1.0, wet: 1.0, format: Transfer, process: Direct, precision: Dbl, normalize: false, mix: 1.0 },
  ).unwrap()
  assert_eq(gained[0], [2.0, -1.0])
}

///|
test "aiir rejects the processors its formats do not have" {
  let input = [[0.5]]
  guard
    audio_aiir(
        input,
        options={ zeros: "1", poles: "1", gains: "1", dry: 1.0, wet: 1.0, format: Transfer, process: Serial, precision: Dbl, normalize: true, mix: 1.0 },
      )
      is
      Err(_) else {
    fail("serial transfer function")
  }
  guard
    audio_aiir(
        input,
        options={ zeros: "1", poles: "1", gains: "1", dry: 1.0, wet: 1.0, format: LatticeLadder, process: Parallel, precision: Dbl, normalize: true, mix: 1.0 },
      )
      is
      Err(_) else {
    fail("parallel lattice-ladder")
  }
}

///|
test "aiir wants one more ladder than reflection coefficient" {
  guard
    audio_aiir(
        [[0.5]],
        options={ zeros: "0.5 0.5", poles: "1 0.3", gains: "1", dry: 1.0, wet: 1.0, format: LatticeLadder, process: Direct, precision: Dbl, normalize: true, mix: 1.0 },
      )
      is
      Err(_) else {
    fail("ladder count")
  }
}

///|
test "aiir repeats the last channel part and pads missing coefficients" {
  let gains = parse_gains("1|0.5", 3).unwrap()
  assert_eq(gains, [1.0, 0.5, 0.5])
  let coefficients = parse_coefficients("1  2", 1, false).unwrap()
  // Two spaces make three items upstream, the missing one stays zero.
  assert_eq(coefficients[0], [1.0, 2.0, 0.0])
  let pairs = parse_coefficients("1+2i", 1, true).unwrap()
  assert_eq(pairs[0], [1.0, 2.0])
}

///|
test "aiir rejects coefficient and gain strings it cannot read" {
  let options = { zeros: "1i", poles: "1", gains: "1", dry: 1.0, wet: 1.0, format: ZPole, process: Serial, precision: Dbl, normalize: true, mix: 1.0 }
  guard audio_aiir([[0.5]], options~) is Err(_) else { fail("no pair in 1i") }
  let bad_gains = { zeros: "1+0i", poles: "1", gains: "abc", dry: 1.0, wet: 1.0, format: ZPole, process: Serial, precision: Dbl, normalize: true, mix: 1.0 }
  guard audio_aiir([[0.5]], options=bad_gains) is Err(_) else { fail("bad gains") }
}
