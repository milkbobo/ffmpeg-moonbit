// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_biquads.c.
// Copyright (c) 2013 Paul B Mahol
// Copyright (c) 2006-2008 Rob Sykes
// Two-pole filter design by Robert Bristow-Johnson.
// One-pole filters based on code copyright (c) 2000 Chris Bagwell.
// MoonBit port by the project contributors, 2026-12-08: apply a direct-form I
// filter with independent channel state to a complete double PCM buffer.
// Added band-pass and all-pass coefficients in the MoonBit port, 2026-12-09.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum AudioPassKind {
  LowPass
  HighPass
}

///|
pub(all) enum AudioPassWidth {
  Hertz
  Kilohertz
  QFactor
  Octave
  Slope
}

///|
pub(all) enum AudioBiquadKind {
  LowPass(Int32)
  HighPass(Int32)
  Peaking(Double)
  BandReject
  BandPass(constant_skirt_gain~ : Bool)
  AllPass(Int32)
  Bass(Int32, Double)
  Treble(Int32, Double)
  LowShelf(Int32, Double)
  HighShelf(Int32, Double)
  TiltShelf(Int32, Double)
  Biquad(
    a0~ : Double,
    a1~ : Double,
    a2~ : Double,
    b0~ : Double,
    b1~ : Double,
    b2~ : Double,
  )
}

///|
/// Apply a one- or two-pole low- or high-pass filter to each channel. The
/// output has the original length and the input planes remain reusable.
/// FFmpeg bypasses the filter when the cutoff is zero, above Nyquist, or
/// the width is zero.
///
/// ```mbt check
/// test {
///   let pcm = [[1.0, 0.0, 0.0]]
///   let filtered = @libavfilter.audio_pass_filter(
///     pcm,
///     LowPass,
///     sample_rate=8000,
///     frequency=500.0,
///     poles=1,
///   ).unwrap()
///   assert_true(filtered[0][0] > filtered[0][1])
///   assert_eq(pcm[0], [1.0, 0.0, 0.0])
/// }
/// ```
pub fn audio_pass_filter(
  samples : Array[Array[Double]],
  kind : AudioPassKind,
  sample_rate~ : Int32,
  frequency~ : Double,
  poles~ : Int32 = 2,
  width~ : Double = 0.707,
  width_type~ : AudioPassWidth = QFactor,
  mix~ : Double = 1.0,
  normalize~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  let kind : AudioBiquadKind = match kind {
    LowPass => LowPass(poles)
    HighPass => HighPass(poles)
  }
  audio_biquad_filter(
    samples,
    kind,
    sample_rate~,
    frequency~,
    width~,
    width_type~,
    mix~,
    normalize~,
  )
}

///|
/// Filter planar PCM in double precision with independent channel state.
/// `Peaking` takes a gain in dB. `BandReject` attenuates the region around
/// `frequency`. Both are two-pole filters. `Bass` and `Treble` take a pole
/// count and a gain in dB for the lower and upper frequencies, respectively.
/// `LowShelf` and `HighShelf` take the same arguments with the shelf edge of
/// FFmpeg's `lowshelf` and `highshelf` filters, which differs from the one
/// of `Bass` and `Treble`.
/// `BandPass` passes frequencies around the center. Disable constant skirt
/// gain for unity peak gain. `AllPass` takes an order of 1 or 2 and shifts phase.
///
///|
/// The sample format an `audio_biquad_filter` run computes in, as the
/// `precision` option of the upstream filters picks it.
#derive(Eq, Debug)
pub(all) enum AudioBiquadPrecision {
  Int16
  Int32
  Float
  Double
}

///|
/// The direct form I biquad over one plane, in single precision. Upstream
/// unrolls the loop by two and sums the odd tail sample in another order.
/// `state` keeps the two input and the two output samples the form reads,
/// and carries them from one call to the next.
fn biquad_direct_float(
  start : Int,
  length : Int,
  input : (Int) -> Float,
  store : (Int, Float) -> Unit,
  b0 : Float,
  b1 : Float,
  b2 : Float,
  a1 : Float,
  a2 : Float,
  wet : Float,
  dry : Float,
  state : Array[Float],
) -> Unit {
  let mut i1 = state[0]
  let mut i2 = state[1]
  let mut o1 = state[2]
  let mut o2 = state[3]
  let mut i = start
  let end = start + length
  while i + 1 < end {
    o2 = i2 * b2 + i1 * b1 + input(i) * b0 + o2 * a2 + o1 * a1
    i2 = input(i)
    store(i, o2 * wet + i2 * dry)
    i += 1
    o1 = i1 * b2 + i2 * b1 + input(i) * b0 + o1 * a2 + o2 * a1
    i1 = input(i)
    store(i, o1 * wet + i1 * dry)
    i += 1
  }
  if i < end {
    let o0 = input(i) * b0 + i1 * b1 + i2 * b2 + o1 * a1 + o2 * a2
    i2 = i1
    i1 = input(i)
    o2 = o1
    o1 = o0
    store(i, o0 * wet + i1 * dry)
  }
  state[0] = i1
  state[1] = i2
  state[2] = o1
  state[3] = o2
}


///|
/// The direct form I biquad over one plane, in double precision. Upstream
/// unrolls the loop by two and sums the odd tail sample in another order.
/// `state` keeps the two input and the two output samples the form reads,
/// and carries them from one call to the next.
fn biquad_direct_double(
  start : Int,
  length : Int,
  input : (Int) -> Double,
  store : (Int, Double) -> Unit,
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
  wet : Double,
  dry : Double,
  state : Array[Double],
) -> Unit {
  let mut i1 = state[0]
  let mut i2 = state[1]
  let mut o1 = state[2]
  let mut o2 = state[3]
  let mut i = start
  let end = start + length
  while i + 1 < end {
    o2 = i2 * b2 + i1 * b1 + input(i) * b0 + o2 * a2 + o1 * a1
    i2 = input(i)
    store(i, o2 * wet + i2 * dry)
    i += 1
    o1 = i1 * b2 + i2 * b1 + input(i) * b0 + o1 * a2 + o2 * a1
    i1 = input(i)
    store(i, o1 * wet + i1 * dry)
    i += 1
  }
  if i < end {
    let o0 = input(i) * b0 + i1 * b1 + i2 * b2 + o1 * a1 + o2 * a2
    i2 = i1
    i1 = input(i)
    o2 = o1
    o1 = o0
    store(i, o0 * wet + i1 * dry)
  }
  state[0] = i1
  state[1] = i2
  state[2] = o1
  state[3] = o2
}


///|
/// `lrint` of a small value: nearest integer, halfway cases to even.
fn biquad_lrint(value : Double) -> Int64 {
  // 1.5 * 2^52: the sum stays in [2^52, 2^53), where a double holds
  // every integer, whichever sign the value has.
  let magic = 6755399441055744.0
  ((value + magic) - magic).to_int64()
}

///|
/// The difference equation a biquad runs, as the `transform` option of the
/// upstream filters picks it.
#derive(Eq, Debug)
pub(all) enum AudioBiquadTransform {
  DirectFormI
  DirectFormII
  TransposedDirectFormI
  TransposedDirectFormII
  Lattice
  StateVariable
  ZeroDelay
}

///|
/// Coefficients of one difference equation. `a0` is read by the zero delay
/// form only.
priv struct BiquadForm {
  a0 : Double
  a1 : Double
  a2 : Double
  b0 : Double
  b1 : Double
  b2 : Double
}

///|
/// One biquad over `length` samples from `start`, in single precision.
/// `c` holds the coefficients; `state` carries the samples of the form
/// between calls, as `biquad_direct_float` describes.
fn biquad_run_float(
  transform : AudioBiquadTransform,
  start : Int,
  length : Int,
  input : (Int) -> Float,
  store : (Int, Float) -> Unit,
  c : BiquadForm,
  wet : Float,
  dry : Float,
  state : Array[Float],
) -> Unit {
  let a0 = Float::from_double(c.a0)
  let a1 = Float::from_double(c.a1)
  let a2 = Float::from_double(c.a2)
  let b0 = Float::from_double(c.b0)
  let b1 = Float::from_double(c.b1)
  let b2 = Float::from_double(c.b2)
  let zero = Float::from_double(0.0)
  let end = start + length
  match transform {
    DirectFormI =>
      biquad_direct_float(start, length, input, store, b0, b1, b2, a1, a2, wet, dry, state)
    DirectFormII => {
      let mut w1 = state[0]
      let mut w2 = state[1]
      for i in start..<end {
        let x = input(i)
        let w0 = x + a1 * w1 + a2 * w2
        let value = b0 * w0 + b1 * w1 + b2 * w2
        w2 = w1
        w1 = w0
        store(i, value * wet + x * dry)
      }
      state[0] = w1
      state[1] = w2
    }
    TransposedDirectFormI => {
      let mut s1 = state[0]
      let mut s2 = state[1]
      let mut s3 = state[2]
      let mut s4 = state[3]
      for i in start..<end {
        let x = input(i) + s1
        let t1 = x * a1 + s2
        let t2 = x * a2
        let t3 = x * b1 + s4
        let t4 = x * b2
        let value = b0 * x + s3
        s1 = t1
        s2 = t2
        s3 = t3
        s4 = t4
        store(i, value * wet + x * dry)
      }
      state[0] = s1
      state[1] = s2
      state[2] = s3
      state[3] = s4
    }
    TransposedDirectFormII => {
      let mut w1 = state[0]
      let mut w2 = state[1]
      for i in start..<end {
        let x = input(i)
        let value = b0 * x + w1
        w1 = b1 * x + w2 + a1 * value
        w2 = b2 * x + a2 * value
        store(i, value * wet + x * dry)
      }
      state[0] = w1
      state[1] = w2
    }
    Lattice => {
      let k0 = a1
      let k1 = a2
      let mut s0 = state[0]
      let mut s1 = state[1]
      for i in start..<end {
        let x = input(i)
        let mut value = zero
        let mut t0 = x - k1 * s0
        let mut t1 = t0 * k1 + s0
        value = value + t1 * b2
        t0 = t0 - k0 * s1
        t1 = t0 * k0 + s1
        value = value + t1 * b1
        value = value + t0 * b0
        s0 = t1
        s1 = t0
        store(i, value * wet + x * dry)
      }
      state[0] = s0
      state[1] = s1
    }
    StateVariable => {
      let mut s0 = state[0]
      let mut s1 = state[1]
      for i in start..<end {
        let x = input(i)
        let value = b2 * x + s0
        let t0 = b0 * x + a1 * s0 + s1
        let t1 = b1 * x + a2 * s0
        s0 = t0
        s1 = t1
        store(i, value * wet + x * dry)
      }
      state[0] = s0
      state[1] = s1
    }
    ZeroDelay => {
      let two = Float::from_double(2.0)
      let mut u0 = state[0]
      let mut u1 = state[1]
      for i in start..<end {
        let x = input(i)
        let v0 = x
        let v3 = v0 - u1
        let v1 = a0 * u0 + a1 * v3
        let v2 = u1 + a1 * u0 + a2 * v3
        u0 = two * v1 - u0
        u1 = two * v2 - u1
        let value = b0 * v0 + b1 * v1 + b2 * v2
        store(i, value * wet + x * dry)
      }
      state[0] = u0
      state[1] = u1
    }
  }
}


///|
/// One biquad over `length` samples from `start`, in double precision.
/// `c` holds the coefficients; `state` carries the samples of the form
/// between calls, as `biquad_direct_float` describes.
fn biquad_run_double(
  transform : AudioBiquadTransform,
  start : Int,
  length : Int,
  input : (Int) -> Double,
  store : (Int, Double) -> Unit,
  c : BiquadForm,
  wet : Double,
  dry : Double,
  state : Array[Double],
) -> Unit {
  let a0 = c.a0
  let a1 = c.a1
  let a2 = c.a2
  let b0 = c.b0
  let b1 = c.b1
  let b2 = c.b2
  let zero = 0.0
  let end = start + length
  match transform {
    DirectFormI =>
      biquad_direct_double(start, length, input, store, b0, b1, b2, a1, a2, wet, dry, state)
    DirectFormII => {
      let mut w1 = state[0]
      let mut w2 = state[1]
      for i in start..<end {
        let x = input(i)
        let w0 = x + a1 * w1 + a2 * w2
        let value = b0 * w0 + b1 * w1 + b2 * w2
        w2 = w1
        w1 = w0
        store(i, value * wet + x * dry)
      }
      state[0] = w1
      state[1] = w2
    }
    TransposedDirectFormI => {
      let mut s1 = state[0]
      let mut s2 = state[1]
      let mut s3 = state[2]
      let mut s4 = state[3]
      for i in start..<end {
        let x = input(i) + s1
        let t1 = x * a1 + s2
        let t2 = x * a2
        let t3 = x * b1 + s4
        let t4 = x * b2
        let value = b0 * x + s3
        s1 = t1
        s2 = t2
        s3 = t3
        s4 = t4
        store(i, value * wet + x * dry)
      }
      state[0] = s1
      state[1] = s2
      state[2] = s3
      state[3] = s4
    }
    TransposedDirectFormII => {
      let mut w1 = state[0]
      let mut w2 = state[1]
      for i in start..<end {
        let x = input(i)
        let value = b0 * x + w1
        w1 = b1 * x + w2 + a1 * value
        w2 = b2 * x + a2 * value
        store(i, value * wet + x * dry)
      }
      state[0] = w1
      state[1] = w2
    }
    Lattice => {
      let k0 = a1
      let k1 = a2
      let mut s0 = state[0]
      let mut s1 = state[1]
      for i in start..<end {
        let x = input(i)
        let mut value = zero
        let mut t0 = x - k1 * s0
        let mut t1 = t0 * k1 + s0
        value = value + t1 * b2
        t0 = t0 - k0 * s1
        t1 = t0 * k0 + s1
        value = value + t1 * b1
        value = value + t0 * b0
        s0 = t1
        s1 = t0
        store(i, value * wet + x * dry)
      }
      state[0] = s0
      state[1] = s1
    }
    StateVariable => {
      let mut s0 = state[0]
      let mut s1 = state[1]
      for i in start..<end {
        let x = input(i)
        let value = b2 * x + s0
        let t0 = b0 * x + a1 * s0 + s1
        let t1 = b1 * x + a2 * s0
        s0 = t0
        s1 = t1
        store(i, value * wet + x * dry)
      }
      state[0] = s0
      state[1] = s1
    }
    ZeroDelay => {
      let two = 2.0
      let mut u0 = state[0]
      let mut u1 = state[1]
      for i in start..<end {
        let x = input(i)
        let v0 = x
        let v3 = v0 - u1
        let v1 = a0 * u0 + a1 * v3
        let v2 = u1 + a1 * u0 + a2 * v3
        u0 = two * v1 - u0
        u1 = two * v2 - u1
        let value = b0 * v0 + b1 * v1 + b2 * v2
        store(i, value * wet + x * dry)
      }
      state[0] = u0
      state[1] = u1
    }
  }
}


///|
/// The block form of the upstream filters, in single precision: every block
/// of `block` samples is filtered forwards, led into by the block before it,
/// then the two blocks together are filtered backwards over reversed time
/// with a fresh state. `quant` is what a stored sample becomes. The first
/// block's result is dropped and the last block's tail closes the output, so
/// the output has as many samples as the input; a lone block comes out
/// as its tail.
fn biquad_blocks_float(
  transform : AudioBiquadTransform,
  values : Array[Float],
  block : Int,
  c : BiquadForm,
  wet : Float,
  dry : Float,
  quant : (Float) -> Float,
  emit : (Float) -> Unit,
) -> Unit {
  let zero = Float::from_double(0.0)
  let span = block * 2
  let frames = (values.length() + block - 1) / block
  let history = Array::make(span, zero)
  let result = Array::make(span, zero)
  let reversed = Array::make(span, zero)
  let cache = Array::make(4, zero)
  let again = Array::make(4, zero)
  for k in 0..<frames {
    let start = k * block
    let count = if values.length() - start < block {
      values.length() - start
    } else {
      block
    }
    for i in 0..<count {
      history[block + i] = values[start + i]
    }
    for i in count..<block {
      history[block + i] = zero
    }
    let source = fn(i) { history[i] }
    let target = fn(i, value) { result[i] = quant(value) }
    biquad_run_float(transform, 0, block, source, target, c, wet, dry, cache)
    for j in 0..<4 {
      again[j] = cache[j]
    }
    biquad_run_float(
      transform, block, block, source, target, c, wet, dry, again,
    )
    for i in 0..<span {
      reversed[i] = result[span - 1 - i]
    }
    for j in 0..<4 {
      again[j] = zero
    }
    let back = fn(i) { reversed[i] }
    let back_target = fn(i, value) { reversed[i] = quant(value) }
    biquad_run_float(
      transform, 0, span, back, back_target, c, wet, dry, again,
    )
    for i in 0..<span {
      result[i] = reversed[span - 1 - i]
    }
    // The first block is dropped, and the last one is emitted as its tail.
    if k > 0 {
      for i in 0..<block {
        emit(result[i])
      }
    }
    for i in 0..<block {
      history[i] = history[block + i]
    }
  }
  if frames > 0 {
    let count = values.length() - (frames - 1) * block
    for i in 0..<count {
      emit(result[block + i])
    }
  }
}

///|
/// The block form of the upstream filters, in double precision: every block
/// of `block` samples is filtered forwards, led into by the block before it,
/// then the two blocks together are filtered backwards over reversed time
/// with a fresh state. `quant` is what a stored sample becomes. The first
/// block's result is dropped and the last block's tail closes the output, so
/// the output has as many samples as the input; a lone block comes out
/// as its tail.
fn biquad_blocks_double(
  transform : AudioBiquadTransform,
  values : Array[Double],
  block : Int,
  c : BiquadForm,
  wet : Double,
  dry : Double,
  quant : (Double) -> Double,
  emit : (Double) -> Unit,
) -> Unit {
  let zero = 0.0
  let span = block * 2
  let frames = (values.length() + block - 1) / block
  let history = Array::make(span, zero)
  let result = Array::make(span, zero)
  let reversed = Array::make(span, zero)
  let cache = Array::make(4, zero)
  let again = Array::make(4, zero)
  for k in 0..<frames {
    let start = k * block
    let count = if values.length() - start < block {
      values.length() - start
    } else {
      block
    }
    for i in 0..<count {
      history[block + i] = values[start + i]
    }
    for i in count..<block {
      history[block + i] = zero
    }
    let source = fn(i) { history[i] }
    let target = fn(i, value) { result[i] = quant(value) }
    biquad_run_double(transform, 0, block, source, target, c, wet, dry, cache)
    for j in 0..<4 {
      again[j] = cache[j]
    }
    biquad_run_double(
      transform, block, block, source, target, c, wet, dry, again,
    )
    for i in 0..<span {
      reversed[i] = result[span - 1 - i]
    }
    for j in 0..<4 {
      again[j] = zero
    }
    let back = fn(i) { reversed[i] }
    let back_target = fn(i, value) { reversed[i] = quant(value) }
    biquad_run_double(
      transform, 0, span, back, back_target, c, wet, dry, again,
    )
    for i in 0..<span {
      result[i] = reversed[span - 1 - i]
    }
    // The first block is dropped, and the last one is emitted as its tail.
    if k > 0 {
      for i in 0..<block {
        emit(result[i])
      }
    }
    for i in 0..<block {
      history[i] = history[block + i]
    }
  }
  if frames > 0 {
    let count = values.length() - (frames - 1) * block
    for i in 0..<count {
      emit(result[block + i])
    }
  }
}

///|
/// The coefficients of the difference equation `transform` runs, from the
/// normalized direct form `(a1, a2, b0, b1, b2)`.
fn biquad_form(
  transform : AudioBiquadTransform,
  kind : AudioBiquadKind,
  a1 : Double,
  a2 : Double,
  b0 : Double,
  b1 : Double,
  b2 : Double,
  sample_rate~ : Int32,
  frequency~ : Double,
  width~ : Double,
  width_type~ : AudioPassWidth,
  db~ : Double,
) -> BiquadForm {
  let plain = (1.0, -a1, -a2, b0, b1, b2)
  match transform {
    DirectFormI | DirectFormII | TransposedDirectFormI |
    TransposedDirectFormII => { let (x0, x1, x2, y0, y1, y2) = plain; { a0: x0, a1: x1, a2: x2, b0: y0, b1: y1, b2: y2 } }
    Lattice => {
      let k1 = a2
      let k0 = a1 / (1.0 + k1)
      let v2 = b2
      let v1 = b1 - v2 * a1
      let v0 = b0 - v1 * k0 - v2 * k1
      { a0: 0.0, a1: k0, a2: k1, b0: v0, b1: v1, b2: v2 }
    }
    StateVariable => {
      let (x0, x1, x2, _, _, _) = plain
      { a0: x0, a1: x1, a2: x2, b0: b1 - a1 * b0, b1: b2 - a2 * b0, b2: b0 }
    }
    ZeroDelay => {
      if kind is Biquad(a0~, a1~, a2~, b0~, b1~, b2~) {
        return { a0: a0, a1: a1, a2: a2, b0: b0, b1: b1, b2: b2 }
      }
      let w0 = 2.0 * @math.PI * frequency / sample_rate.to_double()
      let amplitude = @libavutil.av_pow(10.0, db / 40.0)
      let quality = match width_type {
        Hertz => frequency / width
        Kilohertz => frequency / (width * 1000.0)
        Octave => 1.0 / (2.0 * @libavutil.av_sinh(@libavutil.av_log(2.0) / 2.0 * width * w0 / @libavutil.av_sin(w0)))
        Slope =>
          1.0 /
          ((amplitude + 1.0 / amplitude) * (1.0 / width - 1.0) + 2.0).sqrt()
        QFactor => width
      }
      let (g, k, m0, m1, m2) = match kind {
        LowPass(_) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double())
          let k = 1.0 / quality
          (g, k, 0.0, 0.0, 1.0)
        }
        HighPass(_) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double())
          let k = 1.0 / quality
          (g, k, 1.0, -k, -1.0)
        }
        BandPass(constant_skirt_gain~) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double())
          let k = 1.0 / quality
          (g, k, 0.0, if constant_skirt_gain { 1.0 } else { k }, 0.0)
        }
        BandReject => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double())
          let k = 1.0 / quality
          (g, k, 1.0, -k, 0.0)
        }
        AllPass(_) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double())
          let k = 1.0 / quality
          (g, k, 1.0, -2.0 * k, 0.0)
        }
        Peaking(_) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double())
          let k = 1.0 / (quality * amplitude)
          (g, k, 1.0, k * (amplitude * amplitude - 1.0), 0.0)
        }
        Bass(_, _) | LowShelf(_, _) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double()) /
            amplitude.sqrt()
          let k = 1.0 / quality
          (g, k, 1.0, k * (amplitude - 1.0), amplitude * amplitude - 1.0)
        }
        TiltShelf(_, _) => {
          let a = amplitude * amplitude
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double()) /
            a.sqrt()
          let k = 1.0 / quality
          (g, k, 1.0 / a, k * (a - 1.0) / a, (a * a - 1.0) / a)
        }
        Biquad(..) => (1.0, 1.0, 0.0, 0.0, 0.0)
        Treble(_, _) | HighShelf(_, _) => {
          let g = @libavutil.av_tan(@math.PI * frequency / sample_rate.to_double()) *
            amplitude.sqrt()
          let k = 1.0 / quality
          (
            g,
            k,
            amplitude * amplitude,
            k * (1.0 - amplitude) * amplitude,
            1.0 - amplitude * amplitude,
          )
        }
      }
      let f0 = 1.0 / (1.0 + g * (g + k))
      let f1 = g * f0
      let f2 = g * f1
      { a0: f0, a1: f1, a2: f2, b0: m0, b1: m1, b2: m2 }
    }
  }
}

/// ```mbt check
/// test {
///   let pcm = [[1.0, 0.0, 0.0]]
///   let filtered = @libavfilter.audio_biquad_filter(
///     pcm,
///     BandReject,
///     sample_rate=8000,
///     frequency=2000.0,
///     width=0.5,
///   ).unwrap()
///   assert_true((filtered[0][0] - 0.5).abs() < 1.0e-12)
/// }
/// ```
pub fn audio_biquad_filter(
  samples : Array[Array[Double]],
  kind : AudioBiquadKind,
  sample_rate~ : Int32,
  frequency~ : Double,
  width? : Double,
  width_type~ : AudioPassWidth = QFactor,
  mix~ : Double = 1.0,
  normalize~ : Bool = false,
  precision~ : AudioBiquadPrecision = Double,
  transform~ : AudioBiquadTransform = DirectFormI,
  block_size~ : Int = 0,
) -> Result[Array[Array[Double]], String] {
  guard block_size >= 0 else { return Err("Biquad block size must not be negative") }
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Biquad filter requires equally sized PCM planes")
  }
  let width = width.unwrap_or(
    match kind {
      Peaking(_) => 1.0
      BandReject | BandPass(..) | Bass(_, _) | Treble(_, _) | LowShelf(_, _) |
    HighShelf(_, _) | TiltShelf(_, _) => 0.5
      Biquad(..) => 0.0
      _ => 0.707
    },
  )
  let (poles, db) = match kind {
    LowPass(poles) | HighPass(poles) | AllPass(poles) => (poles, 0.0)
    Peaking(db) => (2, db)
    Bass(poles, db) | Treble(poles, db) | LowShelf(poles, db) |
    HighShelf(poles, db) | TiltShelf(poles, db) => (poles, db)
    Biquad(..) | BandReject | BandPass(..) => (2, 0.0)
  }
  guard poles == 1 || poles == 2 else {
    return Err("Biquad filter poles must be 1 or 2")
  }
  guard db >= -900.0 && db <= 900.0 else {
    return Err("Biquad filter gain must be from -900 to 900 dB")
  }
  guard sample_rate > 0 &&
    frequency >= 0.0 &&
    frequency <= 999999.0 &&
    width >= 0.0 &&
    width <= 99999.0 &&
    mix >= 0.0 &&
    mix <= 1.0 else {
    return Err("Invalid biquad filter sample rate, frequency, width or mix")
  }
  let raw_biquad = kind is Biquad(..)
  let w = 2.0 * @math.PI * frequency / sample_rate.to_double()
  if mix == 0.0 ||
    (!raw_biquad && (w <= 0.0 || w > @math.PI || width == 0.0)) {
    return Ok(samples)
  }
  let effective_db = match kind {
    TiltShelf(_, db) => db * 2.0
    _ => db
  }
  let gain = @libavutil.av_pow(10.0, effective_db / 40.0)
  let (a1, a2, b0, b1, b2) = if kind is Biquad(a0~, a1~, a2~, b0~, b1~, b2~) {
    (a1 / a0, a2 / a0, b0 / a0, b1 / a0, b2 / a0)
  } else if kind is Bass(1, _) ||
    kind is Treble(1, _) ||
    kind is LowShelf(1, _) ||
    kind is TiltShelf(1, _) ||
    kind is HighShelf(1, _) {
    let sign = if kind is Bass(_, _) || kind is LowShelf(_, _) ||
      kind is TiltShelf(_, _) {
      1.0
    } else {
      -1.0
    }
    let ro = -sign *
      @libavutil.av_sin(w / 2.0 - @math.PI / 4.0) /
      @libavutil.av_sin(w / 2.0 + @math.PI / 4.0)
    // Reduced form of n - sign(n) * sqrt(n*n - 1), stable near zero gain.
    let alpha = (gain - 1.0) / (gain + 1.0)
    let shelf = gain * gain
    let beta0 = (1.0 + shelf + (1.0 - shelf) * alpha) * 0.5
    let beta1 = (1.0 - shelf + (1.0 + shelf) * alpha) * 0.5
    let a0 = 1.0 + ro * alpha
    (
      -sign * (ro + alpha) / a0,
      0.0,
      (beta0 + ro * beta1) / a0,
      -sign * (beta1 + ro * beta0) / a0,
      0.0,
    )
  } else if kind is AllPass(1) {
    let k = @libavutil.av_tan(w / 2.0)
    let a1 = -(1.0 - k) / (1.0 + k)
    (a1, 0.0, a1, 1.0, 0.0)
  } else if poles == 1 {
    let a1 = -@libavutil.av_exp(-w)
    if kind is LowPass(_) {
      (a1, 0.0, 1.0 + a1, 0.0, 0.0)
    } else {
      let b0 = (1.0 - a1) / 2.0
      (a1, 0.0, b0, -b0, 0.0)
    }
  } else {
    let sine = @libavutil.av_sin(w)
    let cosine = @libavutil.av_cos(w)
    let alpha = match width_type {
      Hertz => sine / (2.0 * frequency / width)
      Kilohertz => sine / (2.0 * frequency / (width * 1000.0))
      QFactor => sine / (2.0 * width)
      Octave => sine * @libavutil.av_sinh(@libavutil.av_log(2.0) / 2.0 * width * w / sine)
      Slope =>
        sine / 2.0 * ((gain + 1.0 / gain) * (1.0 / width - 1.0) + 2.0).sqrt()
    }
    let feedback = alpha / gain
    let boost = alpha * gain
    guard feedback.is_finite() && boost.is_finite() else {
      return Err("Biquad filter coefficients are not finite")
    }
    let a0 = 1.0 + feedback
    let a1 = -2.0 * cosine
    let a2 = 1.0 - feedback
    let (a0, a1, a2, b0, b1, b2) = match kind {
      LowPass(_) => {
        let edge = 1.0 - cosine
        (a0, a1, a2, edge / 2.0, edge, edge / 2.0)
      }
      HighPass(_) => {
        let edge = 1.0 + cosine
        (a0, a1, a2, edge / 2.0, -edge, edge / 2.0)
      }
      Peaking(_) => (a0, a1, a2, 1.0 + boost, a1, 1.0 - boost)
      BandReject => (a0, a1, a2, 1.0, a1, 1.0)
      BandPass(constant_skirt_gain~) => {
        let edge = if constant_skirt_gain { sine / 2.0 } else { alpha }
        (a0, a1, a2, edge, 0.0, -edge)
      }
      AllPass(_) => (a0, a1, a2, a2, a1, a0)
      Biquad(..) => (a0, a1, a2, 0.0, 0.0, 0.0)
      Bass(_, _) | Treble(_, _) | LowShelf(_, _) | HighShelf(_, _) |
      TiltShelf(_, _) => {
        // Shelves use 2 * sqrt(A); bass and treble use sqrt(2A).
        let beta = if kind is LowShelf(_, _) || kind is HighShelf(_, _) ||
          kind is TiltShelf(_, _) {
          gain.sqrt() * 2.0
        } else {
          (2.0 * gain).sqrt()
        }
        let sign = if kind is Bass(_, _) || kind is LowShelf(_, _) ||
          kind is TiltShelf(_, _) {
      1.0
    } else {
      -1.0
    }
        let sum = gain + 1.0
        let diff = gain - 1.0
        let edge = sign * diff * cosine
        let damping = beta * alpha
        (
          sum + edge + damping,
          -2.0 * (sign * diff + sum * cosine),
          sum + edge - damping,
          gain * (sum - edge + damping),
          2.0 * gain * (sign * diff - sum * cosine),
          gain * (sum - edge - damping),
        )
      }
    }
    (a1 / a0, a2 / a0, b0 / a0, b1 / a0, b2 / a0)
  }
  guard a1.is_finite() &&
    a2.is_finite() &&
    b0.is_finite() &&
    b1.is_finite() &&
    b2.is_finite() else {
    return Err("Biquad filter coefficients are not finite")
  }
  let sum = b0 + b1 + b2
  let scale = if normalize && sum.abs() > 1.0e-6 {
    (1.0 + a1 + a2) / sum
  } else {
    1.0
  }
  let b0 = b0 * scale
  let b1 = b1 * scale
  let b2 = b2 * scale
  let (b0, b1, b2) = if kind is TiltShelf(_, _) {
    (b0 / gain, b1 / gain, b2 / gain)
  } else {
    (b0, b1, b2)
  }
  let form = biquad_form(
    transform,
    kind,
    a1,
    a2,
    b0,
    b1,
    b2,
    sample_rate~,
    frequency~,
    width~,
    width_type~,
    db~,
  )
  let dry = 1.0 - mix
  if block_size > 0 {
    return Ok(
      match precision {
        Float | Int16 => {
          let clipped = precision is Int16
          let low = Float::from_double(-32768.0)
          let high = Float::from_double(32767.0)
          let quant = fn(value : Float) -> Float {
            if clipped {
              let sample = if value < low {
                low
              } else if value > high {
                high
              } else {
                value
              }
              Float::from_double(sample.to_double().trunc())
            } else {
              value
            }
          }
          samples.map(plane => {
            let values = plane.map(value =>
              if clipped {
                Float::from_double(
                  biquad_lrint(value * 32768.0)
                  .clamp(min=-32768L, max=32767L)
                  .to_double(),
                )
              } else {
                Float::from_double(value)
              })
            let out = []
            let scale = if clipped { 32768.0 } else { 1.0 }
            biquad_blocks_float(
              transform,
              values,
              block_size,
              form,
              Float::from_double(mix),
              Float::from_double(dry),
              quant,
              fn(value) { out.push(value.to_double() / scale) },
            )
            out
          })
        }
        Double | Int32 => {
          let wide = precision is Int32
          let low = -2147483648.0
          let high = 2147483647.0
          let quant = fn(value : Double) -> Double {
            if wide {
              if value < low {
                low
              } else if value > high {
                high
              } else {
                value.trunc()
              }
            } else {
              value
            }
          }
          samples.map(plane => {
            let values = plane.map(value =>
              if wide {
                biquad_lrint(value * 2147483648.0).to_double()
              } else {
                value
              })
            let out = []
            let scale = if wide { 2147483648.0 } else { 1.0 }
            biquad_blocks_double(
              transform,
              values,
              block_size,
              form,
              mix,
              dry,
              quant,
              fn(value) { out.push(value / scale) },
            )
            out
          })
        }
      },
    )
  }
  match precision {
    Double | Int32 => {
      // s32 keeps double coefficients and sums, over int32 values.
      let low = -2147483648.0
      let high = 2147483647.0
      let wide = precision is Int32
      Ok(
        samples.map(plane => {
          let out = Array::make(length, 0.0)
          let input = if wide {
            fn(i) { biquad_lrint(plane[i] * 2147483648.0).to_double() }
          } else {
            fn(i) { plane[i] }
          }
          let store = fn(i, value) {
            // C narrows double to int32 towards zero after the clip test.
            if wide {
              let sample = if value < low {
                low
              } else if value > high {
                high
              } else {
                value.trunc()
              }
              out[i] = sample / 2147483648.0
            } else {
              out[i] = value
            }
          }
          biquad_run_double(
            transform,
            0,
            length,
            input,
            store,
            form,
            mix,
            dry,
            Array::make(4, 0.0),
          )
          out
        }),
      )
    }
    Float | Int16 => {
      // Both narrow the coefficients, the state and the sums to float.
      let clipped = precision is Int16
      Ok(
        samples.map(plane => {
          let out = Array::make(length, 0.0)
          let input = if clipped {
            fn(i) {
              Float::from_double(
                biquad_lrint(plane[i] * 32768.0).clamp(min=-32768L, max=32767L).to_double(),
              )
            }
          } else {
            fn(i) { Float::from_double(plane[i]) }
          }
          let store = fn(i, value) {
            if clipped {
              // C narrows float to int16 towards zero after the clip test.
              let low = Float::from_double(-32768.0)
              let high = Float::from_double(32767.0)
              let sample = if value < low {
                low
              } else if value > high {
                high
              } else {
                value
              }
              out[i] = sample.to_double().trunc() / 32768.0
            } else {
              out[i] = value.to_double()
            }
          }
          biquad_run_float(
            transform,
            0,
            length,
            input,
            store,
            form,
            Float::from_double(mix),
            Float::from_double(dry),
            Array::make(4, Float::from_double(0.0)),
          )
          out
        }),
      )
    }
  }
}
