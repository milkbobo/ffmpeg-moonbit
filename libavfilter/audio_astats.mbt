// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_astats.c.
// Copyright (c) 2009 Rob Sykes <robs@users.sourceforge.net>
// Copyright (c) 2013 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-13.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The sample format reaching the filter: it picks the integer each
/// sample is seen as and the unit it is normalized by.
pub(all) enum AStatsFormat {
  S16
  S32
  S64
  Flt
  Dbl
}

///|
/// How one measurement is printed: with `%f`, as an integer count, or
/// as the four bit depths.
pub(all) enum AStatsValue {
  Fixed(Double)
  Count(Int64)
  Depth(Int, Int, Int, Int)
}

///|
pub(all) struct AStatsLine {
  // The label with its trailing colon and space; a bare heading has no
  // value.
  text : String
  value : AStatsValue?
}

///|
priv struct AStatsChannel {
  mut last : Double
  mut last_non_zero : Double
  mut min_non_zero : Double
  mut sigma_x : Double
  mut sigma_x2 : Double
  mut avg_sigma_x2 : Double
  mut min_sigma_x2 : Double
  mut max_sigma_x2 : Double
  mut min : Double
  mut max : Double
  mut nmin : Double
  mut nmax : Double
  mut min_run : Double
  mut max_run : Double
  mut min_runs : Double
  mut max_runs : Double
  mut min_diff : Double
  mut max_diff : Double
  mut diff1_sum : Double
  mut diff1_sum_x2 : Double
  mut abs_peak : Double
  mask : Array[UInt64]
  mut min_count : Int64
  mut max_count : Int64
  mut abs_peak_count : Int64
  mut noise_floor_count : Int64
  mut zero_runs : Int64
  mut nb_samples : Int64
  mut nb_nans : Int64
  mut nb_infs : Int64
  mut nb_denormals : Int64
  win_samples : Array[Double]
  sorted_samples : Array[Double]
  ehistogram : Array[Int64]
  mut lasti : Int64
  mut sorted_front : Int
  mut sorted_back : Int
  mut win_pos : Int
  mut max_index : Int
  mut noise_floor : Double
  mut entropy : Double
}

///|
priv struct AStatsRun {
  mult : Double
  tc_samples : Int
  maxbitdepth : Int
  chstats : Array[AStatsChannel]
}

///|
/// The bit of a `measure_perchannel` or `measure_overall` flag name.
pub fn astats_measure(name : String) -> UInt64? {
  match name {
    "Bit_depth" => Some(1UL << 14)
    "Crest_factor" => Some(1UL << 11)
    "DC_offset" => Some(1UL << 0)
    "Dynamic_range" => Some(1UL << 15)
    "Entropy" => Some(1UL << 24)
    "Flat_factor" => Some(1UL << 12)
    "Max_difference" => Some(1UL << 4)
    "Max_level" => Some(1UL << 2)
    "Mean_difference" => Some(1UL << 5)
    "Min_difference" => Some(1UL << 3)
    "Min_level" => Some(1UL << 1)
    "Noise_floor" => Some(1UL << 22)
    "Noise_floor_count" => Some(1UL << 23)
    "Number_of_Infs" => Some(1UL << 20)
    "Number_of_NaNs" => Some(1UL << 19)
    "Number_of_denormals" => Some(1UL << 21)
    "Number_of_samples" => Some(1UL << 18)
    "Peak_count" => Some(1UL << 13)
    "Peak_level" => Some(1UL << 7)
    "RMS_difference" => Some(1UL << 6)
    "RMS_level" => Some(1UL << 8)
    "RMS_peak" => Some(1UL << 9)
    "RMS_trough" => Some(1UL << 10)
    "Zero_crossings" => Some(1UL << 16)
    "Zero_crossings_rate" => Some(1UL << 17)
    "Abs_Peak_count" => Some(1UL << 25)
    _ => None
  }
}

///|
/// `llrint` of any finite double, to the nearest integer, halfway to
/// even; anything outside Int64 comes back as the smallest value, as
/// x86-64 delivers it.
fn astats_llrint(value : Double) -> Int64 {
  if value != value ||
    value >= 9223372036854775808.0 ||
    value < -9223372036854775808.0 {
    -9223372036854775807L - 1L
  } else if value >= 4503599627370496.0 ||
    value < -4503599627370496.0 {
    // No fraction this large.
    value.to_int64()
  } else {
    biquad_lrint(value)
  }
}

///|
fn AStatsChannel::new(tc_samples : Int) -> AStatsChannel {
  {
    last: 0.0 / 0.0,
    last_non_zero: 0.0,
    min_non_zero: 1.7976931348623157e308,
    sigma_x: 0.0,
    sigma_x2: 0.0,
    avg_sigma_x2: 0.0,
    min_sigma_x2: 1.7976931348623157e308,
    max_sigma_x2: -1.7976931348623157e308,
    min: 1.7976931348623157e308,
    max: -1.7976931348623157e308,
    nmin: 1.7976931348623157e308,
    nmax: -1.7976931348623157e308,
    min_run: 0.0,
    max_run: 0.0,
    min_runs: 0.0,
    max_runs: 0.0,
    min_diff: 1.7976931348623157e308,
    max_diff: 0.0,
    diff1_sum: 0.0,
    diff1_sum_x2: 0.0,
    abs_peak: 0.0,
    mask: [0UL, 0UL, 0xffffffffffffffffUL, 0UL],
    min_count: 0L,
    max_count: 0L,
    abs_peak_count: 0L,
    noise_floor_count: 0L,
    zero_runs: 0L,
    nb_samples: 0L,
    nb_nans: 0L,
    nb_infs: 0L,
    nb_denormals: 0L,
    win_samples: Array::make(tc_samples, 0.0),
    sorted_samples: Array::make(tc_samples, -1.0),
    ehistogram: Array::make(8192, 0L),
    lasti: 0L,
    sorted_front: 0,
    sorted_back: 0,
    win_pos: 0,
    max_index: 0,
    noise_floor: 0.0 / 0.0,
    entropy: 0.0,
  }
}

///|
fn astats_bit_depth(
  run : AStatsRun,
  mask : Array[UInt64],
) -> (Int, Int, Int, Int) {
  let result = run.maxbitdepth
  let mut amask = mask[1] & (mask[2] ^ 0xffffffffffffffffUL)
  let mut d0 = 0
  let mut d1 = 0
  let mut d3 = 0
  for i in 0..<result {
    if (mask[0] & (1UL << i)) != 0UL {
      d0 += 1
    }
    if (mask[1] & (1UL << i)) != 0UL {
      d1 += 1
    }
    if (mask[3] & (1UL << i)) != 0UL {
      d3 += 1
    }
  }
  let mut d2 = result
  for _ in 0..<result {
    if (amask & 1UL) != 0UL {
      break
    }
    d2 -= 1
    amask = amask >> 1
  }
  (d0, d1, d2, d3)
}

///|
fn astats_entropy(p : AStatsChannel) -> Double {
  let mut entropy = 0.0
  let nb = p.nb_samples.to_double()
  for count in p.ehistogram {
    let entry = count.to_double() / nb
    if entry > 0.00000001 {
      entropy += entry * @libavutil.av_log2_double(entry)
    }
  }
  -entropy / @libavutil.av_log2_double(8192.0)
}

///|
fn astats_noise_floor(
  run : AStatsRun,
  p : AStatsChannel,
  nd : Double,
  drop : Double,
) -> Double {
  let ss = p.sorted_samples
  let n = run.tc_samples
  let ax = nd.abs()
  let mut front = p.sorted_front
  let mut back = p.sorted_back
  let mut empty = front == back && ss[front] == -1.0

  if !empty && drop.abs() == ss[front] {
    ss[front] = -1.0
    if back != front {
      front -= 1
      if front < 0 {
        front = n - 1
      }
    }
    empty = front == back
  }
  if !empty && ax >= ss[front] {
    while true {
      ss[front] = -1.0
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
  while !empty && ax >= ss[back] {
    ss[back] = -1.0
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
  ss[back] = ax
  let r = ss[front]
  p.sorted_front = front
  p.sorted_back = back
  r
}

///|
fn astats_update_minmax(p : AStatsChannel, d : Double) -> Unit {
  if d < p.min {
    p.min = d
  }
  if d > p.max {
    p.max = d
  }
}

///|
fn astats_update(run : AStatsRun, p : AStatsChannel, d : Double, nd : Double, i : Int64) -> Unit {
  let abs_d = d.abs()
  if p.abs_peak < abs_d {
    p.abs_peak = abs_d
    p.abs_peak_count = 1L
  } else if p.abs_peak == abs_d {
    p.abs_peak_count += 1L
  }
  if d < p.min {
    p.min = d
    p.nmin = nd
    p.min_run = 1.0
    p.min_runs = 0.0
    p.min_count = 1L
  } else if d == p.min {
    p.min_count += 1L
    p.min_run = if d == p.last { p.min_run + 1.0 } else { 1.0 }
  } else if p.last == p.min {
    p.min_runs += p.min_run * p.min_run
  }
  if d != 0.0 && d.abs() < p.min_non_zero {
    p.min_non_zero = d.abs()
  }
  if d > p.max {
    p.max = d
    p.nmax = nd
    p.max_run = 1.0
    p.max_runs = 0.0
    p.max_count = 1L
  } else if d == p.max {
    p.max_count += 1L
    p.max_run = if d == p.last { p.max_run + 1.0 } else { 1.0 }
  } else if p.last == p.max {
    p.max_runs += p.max_run * p.max_run
  }
  if d != 0.0 {
      // FFSIGN tells only positive from the rest: zero signs as negative.
    if (d > 0.0) != (p.last_non_zero > 0.0) {
      p.zero_runs += 1L
    }
    p.last_non_zero = d
  }
  p.sigma_x += nd
  p.sigma_x2 += nd * nd
  p.avg_sigma_x2 = p.avg_sigma_x2 * run.mult + (1.0 - run.mult) * nd * nd
  let has_last = !(p.last != p.last)
  if has_last {
    let diff = (d - p.last).abs()
    if diff < p.min_diff {
      p.min_diff = diff
    }
    if diff > p.max_diff {
      p.max_diff = diff
    }
    p.diff1_sum += diff
    p.diff1_sum_x2 += (d - p.last) * (d - p.last)
  }
  let bits = i.reinterpret_as_uint64()
  p.mask[0] = p.mask[0] | (if i < 0L { (-i).reinterpret_as_uint64() } else { bits })
  p.mask[1] = p.mask[1] | bits
  p.mask[2] = p.mask[2] & bits
  if has_last {
    p.mask[3] = p.mask[3] | (i ^ p.lasti).reinterpret_as_uint64()
  }
  p.lasti = i
  p.last = d
  let drop = p.win_samples[p.win_pos]
  p.win_samples[p.win_pos] = nd
  let index = astats_llrint(
    (if nd.abs() < 0.0 {
      0.0
    } else if nd.abs() > 1.0 {
      1.0
    } else {
      nd.abs()
    }) * 8191.0,
  ).to_int()
  let index = if index < 0 {
    0
  } else if index > 8191 {
    8191
  } else {
    index
  }
  if index > p.max_index {
    p.max_index = index
  }
  p.ehistogram[index] += 1L
  p.win_pos += 1
  if p.win_pos >= run.tc_samples {
    p.win_pos = 0
  }
  if p.nb_samples >= run.tc_samples.to_int64() {
    if p.avg_sigma_x2 > p.max_sigma_x2 {
      p.max_sigma_x2 = p.avg_sigma_x2
    }
    if p.avg_sigma_x2 < p.min_sigma_x2 {
      p.min_sigma_x2 = p.avg_sigma_x2
    }
  }
  p.nb_samples += 1L
  let noise_floor = astats_noise_floor(run, p, nd, drop)
  if p.nb_samples >= run.tc_samples.to_int64() {
    if p.noise_floor != p.noise_floor {
      p.noise_floor = noise_floor
      p.noise_floor_count = 1L
    } else if noise_floor < p.noise_floor {
      p.noise_floor = noise_floor
      p.noise_floor_count = 1L
    } else if noise_floor == p.noise_floor {
      p.noise_floor_count += 1L
    }
  }
}

///|
fn astats_classify(
  format : AStatsFormat,
  value : Double,
  p : AStatsChannel,
) -> Unit {
  if format is S16 || format is S32 || format is S64 {
    return
  }
  let tiny = if format is Flt { 1.1754943508222875e-38 } else { 2.2250738585072014e-308 }
  if value != value {
    p.nb_nans += 1L
  } else if value == 1.0 / 0.0 || value == -1.0 / 0.0 {
    p.nb_infs += 1L
  } else if value != 0.0 && value.abs() < tiny {
    p.nb_denormals += 1L
  }
}

///|
fn astats_to_db(x : Double) -> Double {
  @libavutil.av_log10(x) * 20.0
}

///|
fn astats_depth_text(depth : (Int, Int, Int, Int)) -> AStatsValue {
  Depth(depth.0, depth.1, depth.2, depth.3)
}

///|
/// The statistics `astats` logs over `samples`, normalized planes of
/// one signal, in the order upstream prints them. `format` is the
/// sample format of the filter's input, `length` its window in
/// seconds and the two masks the measurements wanted per channel and
/// overall (see `astats_measure`). Frames are whole here, so the
/// `reset` option has no counterpart. An empty signal prints nothing.
pub fn audio_astats(
  samples : Array[Array[Double]],
  format : AStatsFormat,
  sample_rate : Int,
  length~ : Double,
  measure_perchannel~ : UInt64,
  measure_overall~ : UInt64,
) -> Array[AStatsLine] {
  // Truncation of the larger of `length * rate + 0.5` and one.
  let tc_samples = if length * sample_rate.to_double() + 0.5 < 1.0 {
    1
  } else {
    (length * sample_rate.to_double() + 0.5).to_int()
  }
  let run : AStatsRun = {
    mult: @libavutil.av_exp(-1.0 / length / sample_rate.to_double()),
    tc_samples,
    maxbitdepth: match format {
      S16 => 16
      S32 | Flt => 32
      S64 | Dbl => 64
    },
    chstats: Array::makei(samples.length(), fn(_) { AStatsChannel::new(tc_samples) }),
  }
  let lines : Array[AStatsLine] = []
  if samples[0].is_empty() {
    return lines
  }

  // Min, max and peak level alone read the raw integer of an integer
  // format; everything else normalizes it.
  let levels = astats_measure("Min_level").unwrap() |
    (astats_measure("Max_level").unwrap() | astats_measure("Peak_level").unwrap())
  let minmax_only = ((measure_overall | measure_perchannel) & (levels ^ 0xffffffffffffffffUL)) ==
    0UL
  // The integer the sample is read as, its value as a double, and
  // that value normalized by the integer range.
  let unit = match format {
    S16 => 32767.0
    S32 => 2147483647.0
    S64 => 9223372036854775807.0
    _ => 1.0
  }
  let integer = (value : Double, scale : Double) => {
    let x = astats_llrint(value * scale)
    (x, x.to_double())
  }
  let read = fn(value : Double) -> (Int64, Double, Double) {
    let (bits, sample) = match format {
      S16 => integer(value, 32768.0)
      S32 => integer(value, 2147483648.0)
      S64 => integer(value, 9223372036854775808.0)
      Flt => {
        let single = Float::from_double(value)
        let unit = Float::from_double(2147483648.0)
        (astats_llrint((single * unit).to_double()), single.to_double())
      }
      Dbl =>
        (astats_llrint(value * 9223372036854775808.0), value)
    }
    (bits, sample, sample / unit)
  }
  let max = samples[0].length()
  for c in 0..<samples.length() {
    let p = run.chstats[c]
    for n in 0..<max {
      let value = samples[c][n]
      let (i, d, nd) = read(value)
      if minmax_only {
        astats_update_minmax(p, d)
      } else {
        astats_update(run, p, d, nd, i)
        astats_classify(format, d, p)
      }
    }
    if minmax_only {
      // Only the levels are divided by the integer range afterwards.
      let unit = match format {
        S16 => 32767.0
        S32 => 2147483647.0
        S64 => 9223372036854775807.0
        _ => 1.0
      }
      p.nmin = p.min / unit
      p.nmax = p.max / unit
    }
  }

  let mut min = 1.7976931348623157e308
  let mut maxv = -1.7976931348623157e308
  let mut nmin = 1.7976931348623157e308
  let mut nmax = -1.7976931348623157e308
  let mut min_diff = 1.7976931348623157e308
  let mut max_diff = 0.0
  let mut diff1_sum = 0.0
  let mut diff1_sum_x2 = 0.0
  let mut min_sigma_x2 = 1.7976931348623157e308
  let mut max_sigma_x2 = -1.7976931348623157e308
  let mut sigma_x2 = 0.0
  let mut noise_floor = 0.0
  let mut entropy = 0.0
  let mut max_sigma_x = 0.0
  let mut min_count = 0L
  let mut max_count = 0L
  let mut abs_peak_count = 0L
  let mut noise_floor_count = 0L
  let mut min_runs = 0.0
  let mut max_runs = 0.0
  let mut nb_samples = 0L
  let mut nb_nans = 0L
  let mut nb_infs = 0L
  let mut nb_denormals = 0L
  let mask = [0UL, 0UL, 0xffffffffffffffffUL, 0UL]
  let floating = format is Flt || format is Dbl
  let emit = fn(text : String, value : AStatsValue?) -> Unit {
    lines.push({ text, value })
  }
  let fixed = fn(text : String, value : Double) {
    lines.push({ text, value: Some(Fixed(value)) })
  }
  let count = fn(text : String, value : Int64) {
    lines.push({ text, value: Some(Count(value)) })
  }
  let want = fn(m : UInt64, name : String) {
    (m & astats_measure(name).unwrap()) != 0UL
  }
  let ffmax = fn(a : Double, b : Double) { if a > b { a } else { b } }
  let ffmin = fn(a : Double, b : Double) { if a < b { a } else { b } }

  for c in 0..<run.chstats.length() {
    let p = run.chstats[c]
    if p.nb_samples < tc_samples.to_int64() {
      p.min_sigma_x2 = p.sigma_x2 / p.nb_samples.to_double()
      p.max_sigma_x2 = p.min_sigma_x2
    }
    min = ffmin(min, p.min)
    maxv = ffmax(maxv, p.max)
    nmin = ffmin(nmin, p.nmin)
    nmax = ffmax(nmax, p.nmax)
    min_diff = ffmin(min_diff, p.min_diff)
    max_diff = ffmax(max_diff, p.max_diff)
    diff1_sum += p.diff1_sum
    diff1_sum_x2 += p.diff1_sum_x2
    min_sigma_x2 = ffmin(min_sigma_x2, p.min_sigma_x2)
    max_sigma_x2 = ffmax(max_sigma_x2, p.max_sigma_x2)
    sigma_x2 += p.sigma_x2
    noise_floor = ffmax(noise_floor, p.noise_floor)
    p.entropy = astats_entropy(p)
    entropy += p.entropy
    min_count += p.min_count
    max_count += p.max_count
    abs_peak_count += p.abs_peak_count
    noise_floor_count += p.noise_floor_count
    min_runs += p.min_runs
    max_runs += p.max_runs
    for k in 0..<4 {
      mask[k] = match k {
        2 => mask[k] & p.mask[k]
        _ => mask[k] | p.mask[k]
      }
    }
    nb_samples += p.nb_samples
    nb_nans += p.nb_nans
    nb_infs += p.nb_infs
    nb_denormals += p.nb_denormals
    if p.sigma_x.abs() > max_sigma_x.abs() {
      max_sigma_x = p.sigma_x
    }

    let m : UInt64 = measure_perchannel
    if m != 0UL {
      emit("Channel: \{c + 1}", None)
    }
    if want(m, "DC_offset") {
      fixed("DC offset: ", p.sigma_x / p.nb_samples.to_double())
    }
    if want(m, "Min_level") {
      fixed("Min level: ", p.min)
    }
    if want(m, "Max_level") {
      fixed("Max level: ", p.max)
    }
    if want(m, "Min_difference") {
      fixed("Min difference: ", p.min_diff)
    }
    if want(m, "Max_difference") {
      fixed("Max difference: ", p.max_diff)
    }
    if want(m, "Mean_difference") {
      fixed(
        "Mean difference: ",
        p.diff1_sum / (p.nb_samples - 1L).to_double(),
      )
    }
    if want(m, "RMS_difference") {
      fixed(
        "RMS difference: ",
        (p.diff1_sum_x2 / (p.nb_samples - 1L).to_double()).sqrt(),
      )
    }
    if want(m, "Peak_level") {
      fixed("Peak level dB: ", astats_to_db(ffmax(-p.nmin, p.nmax)))
    }
    if want(m, "RMS_level") {
      fixed(
        "RMS level dB: ",
        astats_to_db((p.sigma_x2 / p.nb_samples.to_double()).sqrt()),
      )
    }
    if want(m, "RMS_peak") {
      fixed("RMS peak dB: ", astats_to_db(p.max_sigma_x2.sqrt()))
    }
    if want(m, "RMS_trough") {
      if p.min_sigma_x2 != 1.0 {
        fixed("RMS through dB: ", astats_to_db(p.min_sigma_x2.sqrt()))
      }
    }
    if want(m, "Crest_factor") {
      fixed(
        "Crest factor: ",
        if p.sigma_x2 != 0.0 {
          ffmax(-p.nmin, p.nmax) / (p.sigma_x2 / p.nb_samples.to_double()).sqrt()
        } else {
          1.0
        },
      )
    }
    if want(m, "Flat_factor") {
      fixed(
        "Flat factor: ",
        astats_to_db(
          (p.min_runs + p.max_runs) /
          (p.min_count + p.max_count).to_double(),
        ),
      )
    }
    if want(m, "Peak_count") {
      count("Peak count: ", p.min_count + p.max_count)
    }
    if want(m, "Abs_Peak_count") {
      count("Abs Peak count: ", p.abs_peak_count)
    }
    if want(m, "Noise_floor") {
      fixed("Noise floor dB: ", astats_to_db(p.noise_floor))
    }
    if want(m, "Noise_floor_count") {
      count("Noise floor count: ", p.noise_floor_count)
    }
    if want(m, "Entropy") {
      fixed("Entropy: ", p.entropy)
    }
    if want(m, "Bit_depth") {
      emit("Bit depth: ", Some(astats_depth_text(astats_bit_depth(run, p.mask))))
    }
    if want(m, "Dynamic_range") {
      fixed(
        "Dynamic range: ",
        astats_to_db(
          2.0 * ffmax(p.min.abs(), p.max.abs()) / p.min_non_zero,
        ),
      )
    }
    if want(m, "Zero_crossings") {
      count("Zero crossings: ", p.zero_runs)
    }
    if want(m, "Zero_crossings_rate") {
      fixed("Zero crossings rate: ", p.zero_runs.to_double() / p.nb_samples.to_double())
    }
    if floating && want(m, "Number_of_NaNs") {
      count("Number of NaNs: ", p.nb_nans)
    }
    if floating && want(m, "Number_of_Infs") {
      count("Number of Infs: ", p.nb_infs)
    }
    if floating && want(m, "Number_of_denormals") {
      count("Number of denormals: ", p.nb_denormals)
    }
  }

  let m : UInt64 = measure_overall
  if m != 0UL {
    emit("Overall", None)
  }
  let channels = samples.length()
  let has = (name : String) => want(m, name)
  if has("DC_offset") {
    fixed(
      "DC offset: ",
      max_sigma_x / (nb_samples / channels.to_int64()).to_double(),
    )
  }
  if has("Min_level") {
    fixed("Min level: ", min)
  }
  if has("Max_level") {
    fixed("Max level: ", maxv)
  }
  if has("Min_difference") {
    fixed("Min difference: ", min_diff)
  }
  if has("Max_difference") {
    fixed("Max difference: ", max_diff)
  }
  if has("Mean_difference") {
    fixed(
      "Mean difference: ",
      diff1_sum / (nb_samples - channels.to_int64()).to_double(),
    )
  }
  if has("RMS_difference") {
    fixed(
      "RMS difference: ",
      (diff1_sum_x2 / (nb_samples - channels.to_int64()).to_double()).sqrt(),
    )
  }
  if has("Peak_level") {
    fixed("Peak level dB: ", astats_to_db(ffmax(-nmin, nmax)))
  }
  if has("RMS_level") {
    fixed("RMS level dB: ", astats_to_db((sigma_x2 / nb_samples.to_double()).sqrt()))
  }
  if has("RMS_peak") {
    fixed("RMS peak dB: ", astats_to_db(max_sigma_x2.sqrt()))
  }
  if has("RMS_trough") {
    if min_sigma_x2 != 1.0 {
      fixed("RMS through dB: ", astats_to_db(min_sigma_x2.sqrt()))
    }
  }
  if has("Flat_factor") {
    fixed(
      "Flat factor: ",
      astats_to_db(
        (min_runs + max_runs) / (min_count + max_count).to_double(),
      ),
    )
  }
  if has("Peak_count") {
    fixed("Peak count: ", (min_count + max_count).to_double() / channels.to_double())
  }
  if has("Abs_Peak_count") {
    fixed(
      "Abs Peak count: ",
      abs_peak_count.to_double() / channels.to_double(),
    )
  }
  if has("Noise_floor") {
    fixed("Noise floor dB: ", astats_to_db(noise_floor))
  }
  if has("Noise_floor_count") {
    fixed(
      "Noise floor count: ",
      noise_floor_count.to_double() / channels.to_double(),
    )
  }
  if has("Entropy") {
    fixed("Entropy: ", entropy / channels.to_double())
  }
  if has("Bit_depth") {
    emit(
      "Bit depth: ",
      Some(astats_depth_text(astats_bit_depth(run, mask))),
    )
  }
  if has("Number_of_samples") {
    count("Number of samples: ", nb_samples / channels.to_int64())
  }
  // Upstream divides by a float here, so the quotient is a float.
  let per_channel = fn(v : Int64) {
    let single = Float::from_double
    (single(v.to_double()) / single(channels.to_double())).to_double()
  }
  if floating && has("Number_of_NaNs") {
    fixed("Number of NaNs: ", per_channel(nb_nans))
  }
  if floating && has("Number_of_Infs") {
    fixed("Number of Infs: ", per_channel(nb_infs))
  }
  if floating && has("Number_of_denormals") {
    fixed("Number of denormals: ", per_channel(nb_denormals))
  }
  lines
}

///|
test "astats reports levels of a short signal" {
  let lines = audio_astats(
    [[0.25, -0.5, 0.125, 0.0]],
    Flt,
    48000,
    length=0.05,
    measure_perchannel=0xffffffffffffffffUL,
    measure_overall=0xffffffffffffffffUL,
  )
  let texts = lines.map(line => line.text)
  assert_eq(texts[0], "Channel: 1")
  assert_eq(texts[1], "DC offset: ")
  // Every label comes once per channel and once more overall.
  assert_eq(lines.filter(line => line.text == "Overall").length(), 1)
  let number = fn(label : String) -> Double raise {
    guard lines.filter(line => line.text == label)[0].value is Some(Fixed(v)) else {
      fail("expected a number for \{label}")
    }
    v
  }
  assert_true(number("DC offset: ") == -0.03125)
  assert_true(number("Min level: ") == -0.5)
  assert_true(number("Max level: ") == 0.25)
  assert_true(number("Min difference: ") == 0.125)
  assert_true(number("Max difference: ") == 0.75)
  assert_true(number("Mean difference: ") == 0.5)
  assert_true(number("RMS difference: ") == (0.96875 / 3.0).sqrt())
  assert_true((number("Peak level dB: ") + 20.0 * @math.log10(2.0)).abs() < 0.000000000001)
  // Fewer samples than the window: the peak and the trough are the level.
  assert_true(number("RMS peak dB: ") == number("RMS level dB: "))
  assert_true(number("RMS level dB: ") > -10.87 && number("RMS level dB: ") < -10.86)
  // Every nonzero sample counts here: the previous one starts as zero,
  // which signs as negative.
  guard lines.filter(line => line.text == "Zero crossings: ")[0].value
    is Some(Count(3L)) else {
    fail("expected three zero crossings")
  }
  assert_true(number("Zero crossings rate: ") == 0.75)
  // No full window, so there is no noise floor yet.
  assert_true(number("Noise floor dB: ") != number("Noise floor dB: "))
}

///|
test "astats minmax mode keeps the raw integer" {
  let mask : UInt64 = (1UL << 1) | ((1UL << 2) | (1UL << 7))
  let lines = audio_astats(
    [[16384.0 / 32768.0, -8192.0 / 32768.0, 0.0]],
    S16,
    48000,
    length=0.05,
    measure_perchannel=mask,
    measure_overall=mask,
  )
  // Only the levels come out: 16384 and -8192 as seen in 16-bit PCM.
  assert_eq(lines.length(), 8)
  guard lines[2].value is Some(Fixed(v)) else { fail("expected a number") }
  assert_true(v == 16384.0)
  guard lines[1].value is Some(Fixed(lo)) else { fail("expected a number") }
  assert_true(lo == -8192.0)
}
