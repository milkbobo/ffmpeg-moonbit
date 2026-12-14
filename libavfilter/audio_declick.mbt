// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_adeclick.c.
// Copyright (c) 2018 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-14: impulsive-noise and
// clipping removal in double precision. The window function comes from the
// reference's double real DFT (`AvTxDouble`); the whole PCM runs through the
// reference's sample queue, window by window, in the C operation order. The
// window frame keeps whatever the previous window left in it, as the
// reference's does when the queue runs short at the end of the stream.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
#derive(Eq, Debug)
pub(all) enum DeclickOverlap {
  Add
  Save
}

///|
pub(all) struct DeclickResult {
  pcm : Array[Array[Double]]
  detected : Int64
  total : Int64
}

///|
priv struct DeclickChannel {
  detection : Array[Double]
  auxiliary : Array[Double]
  acoefficients : Array[Double]
  acorrelation : Array[Double]
  tmp : Array[Double]
  click : Array[Int32]
  index : Array[Int32]
  interpolated : Array[Double]
}

///|
/// One channel's queues and buffers: the input queue with its read offset,
/// the window frames of `config_input`, the overlap-add buffer and the
/// repaired-sample flags.
priv struct DeclickQueue {
  fifo : Array[Double]
  mut head : Int32
  input : Array[Double]
  output : Array[Double]
  buffer : Array[Double]
  flags : Array[Double]
  result : Array[Double]
}

///|
priv struct DeclickState {
  window_size : Int32
  ar_order : Int32
  nb_burst_samples : Int32
  hop_size : Int32
  overlap_skip : Int32
  declip : Bool
  threshold : Double
  histogram : Int32
  overlap_mode : DeclickOverlap
  lut : Array[Double]
  chan : Array[DeclickChannel]
  queue : Array[DeclickQueue]
  mut detected : Int64
  mut nb_samples : Int64
}

///|
fn declick_max(a : Int32, b : Int32) -> Int32 {
  if a > b { a } else { b }
}

///|
/// Remove impulsive noise (`declip` off) or clipping (`declip` on) from
/// double PCM planes. `window` is in milliseconds, `overlap` a percentage;
/// `ar` is the autoregression order in percent of the window, `threshold`
/// and `burst` the upstream values, `histogram` the number of histogram
/// bins the clip detector uses. The result carries the repaired PCM, the
/// number of samples replaced and the number of samples processed.
pub fn audio_declick(
  samples : Array[Array[Double]],
  declip~ : Bool = false,
  window~ : Double = 55.0,
  overlap~ : Double = 75.0,
  ar~ : Double = 2.0,
  threshold~ : Double = 2.0,
  burst~ : Double = 2.0,
  histogram~ : Int32 = 1000,
  overlap_mode~ : DeclickOverlap = Add,
  sample_rate~ : Int32,
) -> Result[DeclickResult, String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("adeclick requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("adeclick needs a positive sample rate")
  }
  guard window >= 10.0 &&
    window <= 100.0 &&
    overlap >= 50.0 &&
    overlap <= 95.0 &&
    ar >= 0.0 &&
    ar <= 25.0 &&
    threshold >= 1.0 &&
    threshold <= 100.0 &&
    burst >= 0.0 &&
    burst <= 10.0 &&
    histogram >= 100 &&
    histogram <= 9999 else {
    return Err("adeclick options are outside the supported ranges")
  }
  let window_size = declick_max(
    100,
    (sample_rate.to_double() * window / 1000.0).to_int(),
  )
  let ar_order = declick_max(1, (window_size.to_double() * ar / 100.0).to_int())
  let nb_burst_samples = (window_size.to_double() * burst / 1000.0).to_int()
  let hop_size = declick_max(
    1,
    (window_size.to_double() * (1.0 - overlap / 100.0)).to_int(),
  )
  let overlap_skip = if overlap_mode is Save {
    (window_size - hop_size) / 2
  } else {
    0
  }
  if length <= overlap_skip {
    return Ok({
      pcm: Array::makei(samples.length(), _ => []),
      detected: 0L,
      total: 0L,
    })
  }
  let nb_channels = samples.length()
  let state : DeclickState = {
    window_size,
    ar_order,
    nb_burst_samples,
    hop_size,
    overlap_skip,
    declip,
    threshold,
    histogram,
    overlap_mode,
    lut: declick_window_lut(window_size, hop_size),
    chan: Array::makei(nb_channels, _ => declick_new_channel(window_size, ar_order)),
    queue: Array::makei(nb_channels, _ => declick_new_queue(window_size, overlap_skip)),
    detected: 0L,
    nb_samples: 0L,
  }
  for ch in 0..<nb_channels {
    state.queue[ch].fifo.append(samples[ch])
  }
  // `activate`: a window is filtered whenever the queue holds one; at the
  // end of the stream the rest is drained one hop per window.
  while declick_fifo_size(state.queue[0]) >= window_size {
    guard declick_filter_frame(state, 0) is Ok(_) else {
      return Err("adeclick could not interpolate a window")
    }
  }
  let mut samples_left = declick_fifo_size(state.queue[0]) - overlap_skip
  while samples_left > 0 {
    guard declick_filter_frame(state, samples_left) is Ok(_) else {
      return Err("adeclick could not interpolate a window")
    }
    samples_left -= hop_size
  }
  let pcm = Array::makei(nb_channels, ch => state.queue[ch].result)
  Ok({ pcm, detected: state.detected, total: state.nb_samples })
}

///|
fn declick_new_channel(window_size : Int32, ar_order : Int32) -> DeclickChannel {
  {
    detection: Array::make(window_size, 0.0),
    auxiliary: Array::make(ar_order + 1, 0.0),
    acoefficients: Array::make(ar_order + 1, 0.0),
    acorrelation: Array::make(ar_order + 1, 0.0),
    tmp: Array::make(ar_order, 0.0),
    click: Array::make(window_size, 0),
    index: Array::make(window_size, 0),
    interpolated: Array::make(window_size, 0.0),
  }
}

///|
fn declick_new_queue(window_size : Int32, overlap_skip : Int32) -> DeclickQueue {
  // `config_input` pre-fills the queue with `overlap_skip` samples.
  {
    fifo: Array::make(overlap_skip, 0.0),
    head: 0,
    input: Array::make(window_size, 0.0),
    output: Array::make(window_size, 0.0),
    buffer: Array::make(window_size * 2, 0.0),
    flags: Array::make(window_size, 0.0),
    result: [],
  }
}

///|
fn declick_fifo_size(queue : DeclickQueue) -> Int32 {
  queue.fifo.length() - queue.head
}

///|
/// `config_input`'s window table: the product of the transforms of two box
/// functions, transformed back. The buffers keep what earlier steps wrote
/// to them, as the reference's do.
fn declick_window_lut(window_size : Int32, hop_size : Int32) -> Array[Double] {
  let mut tx_size = 1
  while tx_size < window_size {
    tx_size = tx_size * 2
  }
  let tx = @libavutil.AvTxDouble::init(
    kind=AvTxDoubleRDFT,
    inv=false,
    len=tx_size,
  ).unwrap()
  let itx = @libavutil.AvTxDouble::init(
    kind=AvTxDoubleRDFT,
    inv=true,
    len=tx_size,
    scale=1.0 / tx_size.to_double(),
  ).unwrap()
  let in0 : Array[Double] = Array::make(tx_size + 2, 0.0)
  let in1 : Array[Double] = Array::make(tx_size + 2, 0.0)
  let out0 : Array[Double] = Array::make(tx_size + 2, 0.0)
  let out1 : Array[Double] = Array::make(tx_size + 2, 0.0)
  for n in 0..<(window_size - hop_size) {
    in0[n] = 1.0
  }
  for n in 0..<hop_size {
    in1[n] = 1.0
  }
  tx.run(out0, in0)
  tx.run(out1, in1)
  for n in 0..<(tx_size / 2 + 1) {
    let re0 = out0[2 * n]
    let im0 = out0[2 * n + 1]
    let re1 = out1[2 * n]
    let im1 = out1[2 * n + 1]
    in0[2 * n] = re0 * re1 - im0 * im1
    in0[2 * n + 1] = re0 * im1 + re1 * im0
  }
  itx.run(out0, in0)
  let scale = 1.0 / (window_size - hop_size).to_double()
  Array::makei(window_size, n => out0[n] * scale)
}

///|
/// `autocorrelation`.
fn declick_autocorrelation(
  input : Array[Double],
  order : Int32,
  size : Int32,
  output : Array[Double],
  scale : Double,
) -> Unit {
  for i in 0..=order {
    let mut value = 0.0
    for j in i..<size {
      value += input[j] * input[j - i]
    }
    output[i] = value * scale
  }
}

///|
/// `autoregression`: Levinson-Durbin. `k` receives the coefficients, `a`
/// and `r` are scratch; returns the square root of the error.
fn declick_autoregression(
  samples : Array[Double],
  ar_order : Int32,
  nb_samples : Int32,
  k : Array[Double],
  r : Array[Double],
  a : Array[Double],
) -> Double {
  for i in 0..<ar_order {
    a[i] = 0.0
  }
  declick_autocorrelation(samples, ar_order, nb_samples, r, 1.0 / nb_samples.to_double())
  a[0] = -r[1] / r[0]
  k[0] = a[0]
  let mut alpha = r[0] * (1.0 - k[0] * k[0])
  for i in 1..<ar_order {
    let mut epsilon = 0.0
    for j in 0..<i {
      epsilon += a[j] * r[i - j]
    }
    epsilon += r[i + 1]
    k[i] = -epsilon / alpha
    alpha *= 1.0 - k[i] * k[i]
    let ki = k[i]
    let mut j = i - 1
    while j >= 0 {
      k[j] = a[j] + ki * a[i - j - 1]
      j -= 1
    }
    for j in 0..=i {
      a[j] = k[j]
    }
  }
  k[0] = 1.0
  for i in 1..=ar_order {
    k[i] = a[i - 1]
  }
  alpha.sqrt()
}

///|
/// `find_index`: is `value` one of the first `size` entries?
fn declick_find_index(index : Array[Int32], value : Int32, size : Int32) -> Bool {
  if value < index[0] || value > index[size - 1] {
    return false
  }
  let mut start = 0
  let mut end = size - 1
  while start <= end {
    let i = (end + start) / 2
    if index[i] == value {
      return true
    }
    if value < index[i] {
      end = i - 1
    }
    if value > index[i] {
      start = i + 1
    }
  }
  false
}

///|
/// `factorization`: the in-place Cholesky-like factorization of an `n` by
/// `n` matrix; `false` when it hits a zero pivot.
fn declick_factorization(matrix : Array[Double], n : Int32) -> Bool {
  for i in 0..<n {
    let inn = i * n
    let mut value = matrix[inn + i]
    for j in 0..<i {
      value -= matrix[j * n + j] * matrix[inn + j] * matrix[inn + j]
    }
    if value == 0.0 {
      return false
    }
    matrix[inn + i] = value
    for j in (i + 1)..<n {
      let jn = j * n
      let mut x = matrix[jn + i]
      for k in 0..<i {
        x -= matrix[k * n + k] * matrix[inn + k] * matrix[jn + k]
      }
      matrix[jn + i] = x / matrix[inn + i]
    }
  }
  true
}

///|
/// `do_interpolation`: solve for `out` with the factored matrix.
fn declick_do_interpolation(
  matrix : Array[Double],
  vector : Array[Double],
  n : Int32,
  y : Array[Double],
  out : Array[Double],
) -> Unit {
  for i in 0..<n {
    let inn = i * n
    let mut value = vector[i]
    for j in 0..<i {
      value -= matrix[inn + j] * y[j]
    }
    y[i] = value
  }
  let mut i = n - 1
  while i >= 0 {
    out[i] = y[i] / matrix[i * n + i]
    for j in (i + 1)..<n {
      out[i] -= matrix[j * n + i] * out[j]
    }
    i -= 1
  }
}

///|
/// `interpolation`: rebuild the `nb_errors` samples at `index` from the
/// autoregression model. `false` when the matrix has no factorization.
fn declick_interpolation(
  src : Array[Double],
  ar_order : Int32,
  acoefficients : Array[Double],
  index : Array[Int32],
  nb_errors : Int32,
  auxiliary : Array[Double],
  interpolated : Array[Double],
  matrix : Array[Double],
  vector : Array[Double],
  y : Array[Double],
) -> Bool {
  declick_autocorrelation(acoefficients, ar_order, ar_order + 1, auxiliary, 1.0)
  for i in 0..<nb_errors {
    let im = i * nb_errors
    for j in i..<nb_errors {
      let d = (index[j] - index[i]).abs()
      if d <= ar_order {
        matrix[j * nb_errors + i] = auxiliary[d]
        matrix[im + j] = auxiliary[d]
      } else {
        matrix[j * nb_errors + i] = 0.0
        matrix[im + j] = 0.0
      }
    }
  }
  for i in 0..<nb_errors {
    let mut value = 0.0
    for j in -ar_order..=ar_order {
      if !declick_find_index(index, index[i] - j, nb_errors) {
        value -= src[index[i] - j] * auxiliary[j.abs()]
      }
    }
    vector[i] = value
  }
  if declick_factorization(matrix, nb_errors) {
    declick_do_interpolation(matrix, vector, nb_errors, y, interpolated)
    true
  } else {
    false
  }
}

///|
/// `detect_clips`: samples at or above the histogram's clipping level.
fn declick_detect_clips(
  state : DeclickState,
  c : DeclickChannel,
  src : Array[Double],
  dst : Array[Double],
) -> Int32 {
  let histogram = Array::make(state.histogram, 0)
  let mut max_amplitude = 0.0
  for i in 0..<state.window_size {
    let level = src[i].abs()
    let idx = ((if level < 1.0 { level } else { 1.0 }) *
      (state.histogram - 1).to_double()).to_int()
    histogram[idx] = histogram[idx] + 1
    dst[i] = src[i]
    c.click[i] = 0
  }
  let mut i = state.histogram - 1
  while i > 1 {
    if histogram[i] != 0 {
      let below = declick_max(histogram[i - 1], 1)
      if histogram[i].to_double() / below.to_double() > state.threshold {
        max_amplitude = i.to_double() / state.histogram.to_double()
      }
      break
    }
    i -= 1
  }
  if max_amplitude > 0.0 {
    for i in 0..<state.window_size {
      c.click[i] = if src[i].abs() >= max_amplitude { 1 } else { 0 }
    }
  }
  declick_collect(state, c)
}

///|
/// `detect_clicks`: samples whose prediction error stands out.
fn declick_detect_clicks(
  state : DeclickState,
  c : DeclickChannel,
  sigmae : Double,
  acoefficients : Array[Double],
  src : Array[Double],
  dst : Array[Double],
) -> Int32 {
  let mut prev = -1
  for i in 0..<state.window_size {
    c.detection[i] = 0.0
  }
  for i in state.ar_order..<state.window_size {
    let mut sum = 0.0
    for j in 0..=state.ar_order {
      sum += acoefficients[j] * src[i - j]
    }
    c.detection[i] = sum
  }
  for i in 0..<state.window_size {
    c.click[i] = if c.detection[i].abs() > sigmae * state.threshold { 1 } else { 0 }
    dst[i] = src[i]
  }
  for i in 0..<state.window_size {
    if c.click[i] == 0 {
      continue
    }
    if prev >= 0 && i > prev + 1 && i <= state.nb_burst_samples + prev {
      for j in (prev + 1)..<i {
        c.click[j] = 1
      }
    }
    prev = i
  }
  declick_collect(state, c)
}

///|
/// The tail of both detectors: clear the `ar_order` samples at both ends,
/// then list and count the remaining detections.
fn declick_collect(state : DeclickState, c : DeclickChannel) -> Int32 {
  for i in 0..<state.ar_order {
    c.click[i] = 0
    c.click[state.window_size - state.ar_order + i] = 0
  }
  let mut count = 0
  for i in state.ar_order..<(state.window_size - state.ar_order) {
    if c.click[i] != 0 {
      c.index[count] = i
      count += 1
    }
  }
  count
}

///|
/// `filter_channel` for one channel: detect, repair, and overlap.
fn declick_filter_channel(state : DeclickState, ch : Int32) -> Bool {
  let c = state.chan[ch]
  let q = state.queue[ch]
  let src = q.input
  let dst = q.output
  let flags = q.flags
  let buf = q.buffer
  let w = state.lut
  let mut repaired = true
  let sigmae = declick_autoregression(
    src,
    state.ar_order,
    state.window_size,
    c.acoefficients,
    c.acorrelation,
    c.tmp,
  )
  if c.acoefficients.all(v => v.is_finite()) {
    let nb_errors = if state.declip {
      declick_detect_clips(state, c, src, dst)
    } else {
      declick_detect_clicks(state, c, sigmae, c.acoefficients, src, dst)
    }
    if nb_errors > 0 {
      let n = nb_errors
      let matrix : Array[Double] = Array::make(n * n, 0.0)
      let vector : Array[Double] = Array::make(n, 0.0)
      let y : Array[Double] = Array::make(n, 0.0)
      repaired = declick_interpolation(
        src,
        state.ar_order,
        c.acoefficients,
        c.index,
        n,
        c.auxiliary,
        c.interpolated,
        matrix,
        vector,
        y,
      )
      if repaired {
        for j in 0..<n {
          // The timeline is always enabled here.
          dst[c.index[j]] = c.interpolated[j]
          flags[c.index[j]] = 1.0
        }
      }
    }
  } else {
    for i in 0..<state.window_size {
      dst[i] = src[i]
    }
  }
  if state.overlap_mode is Add {
    for j in 0..<state.window_size {
      buf[j] += dst[j] * w[j]
    }
  } else {
    let skip = state.overlap_skip
    for j in 0..<state.hop_size {
      buf[j] = dst[skip + j]
    }
  }
  repaired
}

///|
/// `filter_frame`: fill the window from the queue, filter every channel,
/// and emit one hop. `samples_left` is the rest of the stream once its end
/// has been seen, else 0; fewer than a hop may then be emitted.
fn declick_filter_frame(
  state : DeclickState,
  samples_left : Int32,
) -> Result[Unit, String] {
  let window_size = state.window_size
  let hop_size = state.hop_size
  let available = declick_fifo_size(state.queue[0])
  let mut out_samples = hop_size
  if samples_left > 0 {
    out_samples = if hop_size < samples_left { hop_size } else { samples_left }
  }
  let copy = if available < window_size { available } else { window_size }
  for q in state.queue {
    for i in 0..<copy {
      q.input[i] = q.fifo[q.head + i]
    }
  }
  for ch in 0..<state.chan.length() {
    if !declick_filter_channel(state, ch) {
      return Err("adeclick could not interpolate a window")
    }
  }
  for q in state.queue {
    let ptr = q.buffer
    for j in 0..<out_samples {
      q.result.push(ptr[j])
    }
    q.head += hop_size
    // memmove(buf, buf + hop, (2*window - hop)), then clear the tail.
    let keep = window_size * 2 - hop_size
    for j in 0..<keep {
      q.buffer[j] = q.buffer[j + hop_size]
    }
    for j in keep..<(window_size * 2) {
      q.buffer[j] = 0.0
    }
    let keep_is = window_size - hop_size
    for j in 0..<keep_is {
      q.flags[j] = q.flags[j + hop_size]
    }
    for j in keep_is..<window_size {
      q.flags[j] = 0.0
    }
    // Upstream counts after every channel has shifted its flags.
    for j in 0..<hop_size {
      if q.flags[j] != 0.0 {
        state.detected += 1L
      }
    }
  }
  state.nb_samples += out_samples.to_int64() * state.chan.length().to_int64()
  Ok(())
}
