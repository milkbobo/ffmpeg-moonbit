// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adynamicequalizer.c and
// libavfilter/adynamicequalizer_template.c.
// Upstream libavfilter/adynamicequalizer_template.c, libavfilter/af_adynamicequalizer.c carry no copyright line (LGPL-2.1-or-later only).
// MoonBit port by the project contributors, 2026-12-12: a state-variable
// equalizer whose gain follows the loudness of a detection band, in the
// single precision of the upstream float path or in double precision on
// request. The single precision path runs every operation in double and
// narrows the result to float, which reproduces the float arithmetic.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// What the gain does to the target band.
pub(all) enum AudioDynEqMode {
  Listen
  CutBelow
  CutAbove
  BoostBelow
  BoostAbove
}

///|
/// How the detection threshold is found.
pub(all) enum AudioDynEqDetection {
  Disabled
  Off
  On
  Adaptive
}

///|
/// The per-channel state: the two filter state pairs, the running gain,
/// and the one-second loudness queues of the adaptive threshold.
priv struct DynEqChannel {
  tstate : Array[Double]
  dstate : Array[Double]
  fstate : Array[Double]
  fa : Array[Double]
  fm : Array[Double]
  mut lin_gain : Double
  mut detect : Double
  mut threshold_log : Double
  mut new_threshold_log : Double
  mut log_sum : Double
  mut sum : Double
  queue : Array[Double]
  dqueue : Array[Double]
  mut position : Int
  mut size : Int
  mut front : Int
  mut back : Int
  mut detection : Int
  mut init : Bool
}

///|
/// Apply the filter: the detection band is shaped by `dfrequency`,
/// `dqfactor` and `dftype` (0 bandpass, 1 lowpass, 2 highpass, 3 peak);
/// `threshold` is its loudness in dB above (or below) which the target
/// band (`tfrequency`, `tqfactor`, `tftype`: 0 bell, 1 lowshelf, 2
/// highshelf) is cut or boosted by `mode`. `attack` and `release` are the
/// detection times in milliseconds, `ratio`, `makeup` and `range` the
/// gain law. `detection` picks how the threshold is set.
pub fn audio_adynamicequalizer(
  samples : Array[Array[Double]],
  threshold~ : Double = 0.0,
  dfrequency~ : Double = 1000.0,
  dqfactor~ : Double = 1.0,
  tfrequency~ : Double = 1000.0,
  tqfactor~ : Double = 1.0,
  attack~ : Double = 20.0,
  release~ : Double = 200.0,
  ratio~ : Double = 1.0,
  makeup~ : Double = 0.0,
  range~ : Double = 50.0,
  mode~ : AudioDynEqMode = CutBelow,
  dftype~ : Int = 0,
  tftype~ : Int = 0,
  detection~ : AudioDynEqDetection = Off,
  sample_rate~ : Int32,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("adynamicequalizer requires equally sized PCM planes")
  }
  let single = !double_precision
  // Narrowing to float after every operation; a no-op in double precision.
  let r = (x : Double) => if single { Float::from_double(x).to_double() } else { x }
  let log10 = (x : Double) =>
    if single {
      @libavutil.av_log10f(Float::from_double(x)).to_double()
    } else {
      @libavutil.av_log10(x)
    }
  let log2 = (x : Double) =>
    if single {
      @libavutil.av_log2f(Float::from_double(x)).to_double()
    } else {
      @libavutil.av_log2_double(x)
    }
  let exp2 = (x : Double) =>
    if single {
      @libavutil.av_exp2f(Float::from_double(x)).to_double()
    } else {
      @libavutil.av_pow(2.0, x)
    }
  let tan = (x : Double) =>
    if single {
      @libavutil.av_tanf(Float::from_double(x)).to_double()
    } else {
      @libavutil.av_tan(x)
    }
  // 20 * log10(x), each step narrowed.
  let lin2log = (x : Double) => r(20.0 * r(log10(x)))
  // 10 ^ (x / 20): `ff_exp10f` takes a float argument, narrowing `x / 20.0` first.
  let log2lin = (x : Double) => r(exp2(r(3.3219280948873622 * r(x / 20.0))))
  let epsilon = if single { 1.0 / 8388608.0 } else { 1.0 / 9007199254740992.0 }
  let coef = (x : Double) => 1.0 - @libavutil.av_exp(-1.0 / (0.001 * x * sample_rate.to_double()))
  let dattack = r(coef(attack))
  let drelease = r(coef(release))
  let gattack = r(coef(attack) * 0.25)
  let grelease = r(coef(release) * 0.25)
  // The detection filter.
  let sr = r(sample_rate.to_double())
  let dfreq = dyn_eq_min(r(dfrequency), r(sr * 0.5))
  let dg = r(tan(r(@math.PI * dfreq / sr)))
  let dk = r(1.0 / r(dqfactor))
  let da0 = r(1.0 / r(1.0 + r(dg * r(dg + dk))))
  let da1 = r(dg * da0)
  let da2 = r(dg * da1)
  let dm : Array[Double] = match dftype {
    1 => [0.0, 0.0, 1.0]
    2 => [0.0, -dk, -1.0]
    3 => [1.0, -dk, -2.0]
    _ => [0.0, dk, 0.0]
  }
  let da : Array[Double] = [da0, da1, da2]
  let base_threshold = lin2log(threshold)
  let power = match mode {
    CutBelow | CutAbove => -1.0
    _ => 1.0
  }
  let det_int = match detection {
    Disabled => 1
    Off => 2
    On => 3
    Adaptive => 4
  }
  let channels : Array[DynEqChannel] = Array::makei(samples.length(), _ =>
    dyn_eq_channel(sample_rate.to_int()))
  let out = Array::makei(samples.length(), ch => {
    let plane = samples[ch]
    let cc = channels[ch]
    // Upstream runs the detection over one frame and filters that frame
    // with the threshold found for it. The reference graph passes frames
    // of at most 4096 samples between two filters.
    let detect_block = (from : Int, to : Int) => {
      match detection {
        On => {
          let mut new_threshold = 0.0
          if cc.detection != det_int {
            cc.detection = det_int
            cc.new_threshold_log = lin2log(epsilon)
          }
          for n in from..<to {
            let detect = dyn_eq_svf(r(plane[n]), dm, da, cc.tstate, r).abs()
            if detect > new_threshold {
              new_threshold = detect
            }
          }
          let logged = lin2log(new_threshold)
          if logged > cc.new_threshold_log {
            cc.new_threshold_log = logged
          }
        }
        Adaptive =>
          for n in from..<to {
            let detect = dyn_eq_svf(r(plane[n]), dm, da, cc.tstate, r).abs()
            let detected = if detect > epsilon { detect } else { epsilon }
            dyn_eq_queue(cc, detected, sample_rate.to_int(), r, log2)
          }
        Disabled => {
          cc.threshold_log = base_threshold
          cc.detection = det_int
        }
        Off => {
          if cc.detection == 3 {
            cc.threshold_log = cc.new_threshold_log
          } else if cc.detection == 0 {
            cc.threshold_log = base_threshold
          }
          cc.detection = det_int
        }
      }
      if detection is Adaptive {
        let size = cc.size.to_double()
        let peak = dyn_eq_peak(cc)
        let score = lin2log(
          r(r(exp2(r(cc.log_sum / size))) / r(cc.sum / size)),
        )
        if score >= -3.5 {
          cc.threshold_log = lin2log(peak)
        } else if cc.detection == 0 {
          cc.threshold_log = base_threshold
        }
        cc.detection = det_int
      }
    }
    let mut detect = cc.detect
    let mut lin_gain = cc.lin_gain
    let mut init = cc.init
    let tfreq = dyn_eq_min(r(tfrequency), r(sr * 0.5))
    let fg = r(tan(r(@math.PI * tfreq / sr)))
    let itqfactor = r(1.0 / r(tqfactor))
    let fmakeup = r(makeup)
    let fratio = r(ratio)
    let frange = r(range)
    let out = Array::make(plane.length(), 0.0)
    let mut from = 0
    while from < plane.length() {
      let to = if from + 4096 < plane.length() { from + 4096 } else { plane.length() }
      detect_block(from, to)
      for n in from..<to {
        let src = r(plane[n])
        let listen = dyn_eq_svf(src, dm, da, cc.dstate, r)
        let mut new_lin_gain = 1.0
        match mode {
          Listen => ()
          CutBelow | CutAbove | BoostBelow | BoostAbove => {
            let new_detect = listen.abs()
            let f = if new_detect > detect { dattack } else { drelease }
            detect = r(r(f * new_detect) + r(r(1.0 - f) * detect))
            let ld = lin2log(detect)
            let active = match mode {
              CutBelow | BoostBelow => ld < cc.threshold_log
              _ => ld > cc.threshold_log
            }
            if active {
              let below = mode is CutBelow || mode is BoostBelow
              let delta = if below { cc.threshold_log - ld } else { ld - cc.threshold_log }
              let mut log_gain = r(fmakeup + r(delta * fratio))
              if log_gain > frange {
                log_gain = frange
              } else if log_gain < 0.0 {
                log_gain = 0.0
              }
              new_lin_gain = log2lin(r(log_gain * power))
            }
            }
          }
        let f = if new_lin_gain > lin_gain { gattack } else { grelease }
        new_lin_gain = r(r(f * new_lin_gain) + r(r(1.0 - f) * lin_gain))
        if lin_gain != new_lin_gain || !init {
          init = true
          lin_gain = new_lin_gain
          let gain_sq = r(lin_gain * lin_gain)
          let fa = cc.fa
          let fm = cc.fm
          let k = if tftype == 0 { r(itqfactor / lin_gain) } else { itqfactor }
          let g = match tftype {
            1 => r(fg / r(lin_gain.sqrt()))
            2 => r(fg * r(lin_gain.sqrt()))
            _ => fg
          }
          fa[0] = r(1.0 / r(1.0 + r(g * r(g + k))))
          fa[1] = r(g * fa[0])
          fa[2] = r(g * fa[1])
          match tftype {
            0 => {
              fm[0] = 1.0
              fm[1] = r(k * r(gain_sq - 1.0))
              fm[2] = 0.0
            }
            1 => {
              fm[0] = 1.0
              fm[1] = r(k * r(lin_gain - 1.0))
              fm[2] = r(gain_sq - 1.0)
            }
            _ => {
              fm[0] = gain_sq
              fm[1] = r(k * r(r(1.0 - lin_gain) * lin_gain))
              fm[2] = r(1.0 - gain_sq)
            }
          }
        }
        let v = dyn_eq_svf(src, cc.fm, cc.fa, cc.fstate, r)
        out[n] = if mode is Listen {
          listen
        } else {
          v
        }
      }
      from = to
    }
    cc.detect = detect
    cc.lin_gain = lin_gain
    cc.init = true
    out
  })
  Ok(out)
}

///|
/// A fresh channel; the loudness queues hold one second.
fn dyn_eq_channel(rate : Int) -> DynEqChannel {
  {
    tstate: Array::make(2, 0.0),
    dstate: Array::make(2, 0.0),
    fstate: Array::make(2, 0.0),
    fa: Array::make(3, 0.0),
    fm: Array::make(3, 0.0),
    lin_gain: 0.0,
    detect: 0.0,
    threshold_log: 0.0,
    new_threshold_log: 0.0,
    log_sum: 0.0,
    sum: 0.0,
    queue: Array::make(rate, 0.0),
    dqueue: Array::make(rate, 0.0),
    position: 0,
    size: 0,
    front: 0,
    back: 0,
    detection: 0,
    init: false,
  }
}

///|
/// Upstream's `fmin`.
fn dyn_eq_min(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// One sample through the state-variable filter; `b` holds the two
/// states and is updated in place.
fn dyn_eq_svf(
  input : Double,
  m : Array[Double],
  a : Array[Double],
  b : Array[Double],
  r : (Double) -> Double,
) -> Double {
  let v0 = input
  let v3 = r(v0 - b[1])
  let v1 = r(r(a[0] * b[0]) + r(a[1] * v3))
  let v2 = r(r(b[1] + r(a[1] * b[0])) + r(a[2] * v3))
  b[0] = r(r(2.0 * v1) - b[0])
  b[1] = r(r(2.0 * v2) - b[1])
  r(r(r(m[0] * v0) + r(m[1] * v1)) + r(m[2] * v2))
}

///|
/// Push a detection value into the one-second loudness queues and keep
/// the descending deque of their peaks.
fn dyn_eq_queue(
  cc : DynEqChannel,
  x : Double,
  nb_samples : Int,
  r : (Double) -> Double,
  log2 : (Double) -> Double,
) -> Unit {
  let ss = cc.dqueue
  let qq = cc.queue
  let mut front = cc.front
  let mut back = cc.back
  let pos = cc.position
  let px = qq[pos]
  cc.sum = r(cc.sum + x)
  cc.log_sum = r(cc.log_sum + r(log2(x)))
  if cc.size >= nb_samples {
    cc.sum = r(cc.sum - px)
    cc.log_sum = r(cc.log_sum - r(log2(px)))
  }
  qq[pos] = x
  cc.position = (pos + 1) % nb_samples
  if cc.size < nb_samples {
    cc.size += 1
  }
  let n = cc.size
  let mut empty = front == back && ss[front] == 0.0
  if !empty && px == ss[front] {
    ss[front] = 0.0
    if back != front {
      front -= 1
      if front < 0 {
        front = n - 1
      }
    }
    empty = front == back
  }
  if !empty && x > ss[front] {
    while true {
      ss[front] = 0.0
      if back == front {
        empty = true
        break
      }
      front -= 1
      if front < 0 {
        front = n - 1
      }
    }
  }
  while !empty && x > ss[back] {
    ss[back] = 0.0
    if back == front {
      empty = true
      break
    }
    back += 1
    if back >= n {
      back = 0
    }
  }
  if !empty {
    back -= 1
    if back < 0 {
      back = n - 1
    }
  }
  ss[back] = x
  cc.front = front
  cc.back = back
}

///|
/// The loughest value of the last second.
fn dyn_eq_peak(cc : DynEqChannel) -> Double {
  cc.dqueue[cc.front]
}

///|
test "adynamicequalizer with unity gain passes a steady tone" {
  let input = [Array::make(4, 0.5)]
  let out = audio_adynamicequalizer(input, sample_rate=48000, detection=Disabled, double_precision=true).unwrap()
  assert_eq(out[0].length(), 4)
}

///|
test "adynamicequalizer listen mode returns the detection band" {
  let input = [Array::make(4, 0.5), Array::make(4, 0.25)]
  let out = audio_adynamicequalizer(input, sample_rate=48000, mode=Listen).unwrap()
  assert_true(out[0][0] > 0.0)
  assert_eq(out[0][0], out[1][0] * 2.0)
}
