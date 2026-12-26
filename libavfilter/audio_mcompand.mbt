// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_mcompand.c.
// COpyright (c) 2002 Daniel Pouzzner
// Copyright (c) 1999 Chris Bagwell
// Copyright (c) 1999 Nick Bailey
// Copyright (c) 2007 Rob Sykes <robs@users.sourceforge.net>
// Copyright (c) 2013 Paul B Mahol
// Copyright (c) 2014 Andrew Kelley
// MoonBit port by the project contributors, 2026-12-12: split the input
// into bands with fourth-order Linkwitz-Riley crossovers and run a compand
// on each band, in double precision.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// One band of `mcompand`: `attacks` and `decays` are the detector times
/// in seconds per channel (the last pair covers the remaining channels),
/// `points` the transfer function in dB, `curve` the soft knee radius in
/// dB and `topfreq` the top of the band (0 keeps everything above the
/// previous crossovers). `delay` is a look-ahead in seconds and `volume`
/// the initial detector level in dB (`None` starts from silence).
pub(all) struct AudioMCompandBand {
  attacks : Array[Double]
  decays : Array[Double]
  points : Array[(Double, Double)]
  curve : Double
  topfreq : Double
  delay : Double
  volume : Double?
}

///|
/// The detector and look-ahead buffer of one channel of a band.
priv struct MCompandChannel {
  attack : Double
  decay : Double
  mut volume : Double
  delay_buf : Array[Double]
}

///|
/// One prepared band. The look-ahead position and count are shared by
/// every channel, as upstream's are: with several channels each channel
/// moves them for the next.
priv struct MCompandBand {
  segments : Array[CompandSegment]
  in_min_lin : Double
  out_min_lin : Double
  channels : Array[MCompandChannel]
  mut delay_ptr : Int
  mut delay_count : Int
  crossover : MCompandCrossover?
}

///|
/// A fourth-order crossover: the squared lowpass, highpass and feedback
/// quadratics, and the ring of past inputs and outputs per channel.
priv struct MCompandCrossover {
  coefs : Array[Double]
  states : Array[Array[Double]]
  mut pos : Int
}

const MCOMPAND_N = 4

///|
/// The largest frame the reference graph passes between two filters.
const MCOMPAND_FRAME = 4096

///|
/// Apply the filter with the bands of `bands` from the lowest up. The
/// crossover states and the look-ahead buffers start from zero, and every
/// band's look-ahead is as long as the longest delay of all bands (the
/// upstream band delays themselves stay unset). Frames of up to 4096
/// samples are processed one after another, channel by channel, as the
/// reference does; that only shows with a look-ahead and several channels.
pub fn audio_mcompand(
  samples : Array[Array[Double]],
  bands~ : Array[AudioMCompandBand],
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("mcompand requires equally sized PCM planes")
  }
  guard !bands.is_empty() else { return Err("mcompand needs at least one band") }
  let rate = sample_rate.to_double()
  let channels = samples.length()
  let frame = 1.0 / rate
  let mut delay_size = 0
  for band in bands {
    delay_size = (band.delay * rate).to_int().max(delay_size)
  }
  let prepared = []
  for band in bands {
    guard !band.attacks.is_empty() &&
      band.attacks.length() == band.decays.length() &&
      band.topfreq >= 0.0 &&
      band.topfreq < rate / 2.0 else {
      return Err("mcompand needs as many attacks as decays and a top frequency below Nyquist")
    }
    guard compand_segments(band.points, soft_knee=band.curve, gain=0.0)
      is Ok(segments) else {
      return Err("mcompand transfer function input values must be increasing")
    }
    let initial = match band.volume {
      Some(db) => @libavutil.av_pow(10.0, db / 20.0)
      None => 0.0
    }
    prepared.push({
      segments,
      in_min_lin: @libavutil.av_exp(segments[1].x),
      out_min_lin: @libavutil.av_exp(segments[1].y),
      channels: Array::makei(channels, ch => {
        let index = ch.min(band.attacks.length() - 1)
        let attack = if band.attacks[index] > frame {
          1.0 - @libavutil.av_exp(-1.0 / (rate * band.attacks[index]))
        } else {
          1.0
        }
        let decay = if band.decays[index] > frame {
          1.0 - @libavutil.av_exp(-1.0 / (rate * band.decays[index]))
        } else {
          1.0
        }
        { attack, decay, volume: initial, delay_buf: Array::make(delay_size, 0.0) }
      }),
      delay_ptr: 0,
      delay_count: 0,
      crossover: if band.topfreq != 0.0 {
        Some(mcompand_crossover(band.topfreq, sample_rate, channels))
      } else {
        None
      },
    })
  }
  let count = samples[0].length()
  let span = count.min(MCOMPAND_FRAME)
  // Three working buffers per channel, for the upstream frame pointers.
  let buffers = Array::makei(channels, _ =>
    Array::makei(3, _ => Array::make(span, 0.0)))
  let out = Array::makei(channels, _ => Array::make(count, 0.0))
  let mut from = 0
  while from < count {
    let to = (from + MCOMPAND_FRAME).min(count)
    for ch in 0..<channels {
      let work = buffers[ch]
      let input = samples[ch]
      // `a` holds the band about to be processed, `b` the band being
      // compressed and `c` the upper half of the last split.
      let mut a : Array[Double] = input
      let mut b : Array[Double] = work[1]
      let mut c : Array[Double] = work[0]
      for band in prepared {
        // The input plane is only ever read, at `from`; the working
        // buffers hold the current frame from index 0.
        if band.crossover is Some(cross) {
          mcompand_split(
            cross,
            ch,
            a,
            if physical_equal(a, input) { from } else { 0 },
            from,
            to,
            b,
            c,
          )
        } else {
          b = a
          a = c
        }
        if physical_equal(a, input) {
          a = work[2]
        }
        mcompand_channel(
          band,
          b,
          a,
          if physical_equal(b, input) { from } else { 0 },
          from,
          to,
          ch,
          delay_size,
        )
        let dest = out[ch]
        for i in 0..<(to - from) {
          dest[from + i] = dest[from + i] + a[i]
        }
        let swapped = a
        a = c
        c = swapped
      }
    }
    from = to
  }
  Ok(out)
}

///|
fn mcompand_crossover(
  frequency : Double,
  sample_rate : Int32,
  channels : Int,
) -> MCompandCrossover {
  let w0 = 2.0 * @math.PI * frequency / sample_rate.to_double()
  let alpha = @libavutil.av_sin(w0) / (2.0 * 0.5.sqrt())
  let norm = 1.0 + alpha
  let cos_w0 = @libavutil.av_cos(w0)
  // All nine coefficients are normalized by the feedback lead.
  let low = [
    (1.0 - cos_w0) / 2.0 / norm,
    (1.0 - cos_w0) / norm,
    (1.0 - cos_w0) / 2.0 / norm,
  ]
  let high = [
    (1.0 + cos_w0) / 2.0 / norm,
    -(1.0 + cos_w0) / norm,
    (1.0 + cos_w0) / 2.0 / norm,
  ]
  let feedback = [1.0, -2.0 * cos_w0 / norm, (1.0 - alpha) / norm]
  let coefs = Array::make(15, 0.0)
  mcompand_square(low, coefs, 0)
  mcompand_square(high, coefs, 5)
  mcompand_square(feedback, coefs, 10)
  {
    coefs,
    states: Array::makei(channels, _ => Array::make(MCOMPAND_N * 2 * 3, 0.0)),
    pos: 0,
  }
}

///|
/// Square a quadratic: the coefficients of its cascade with itself.
fn mcompand_square(x : Array[Double], y : Array[Double], at : Int) -> Unit {
  y[at] = x[0] * x[0]
  y[at + 1] = 2.0 * x[0] * x[1]
  y[at + 2] = 2.0 * x[0] * x[2] + x[1] * x[1]
  y[at + 3] = 2.0 * x[1] * x[2]
  y[at + 4] = x[2] * x[2]
}

///|
/// Split the frame ending at `to` of `input` into the low band `low` and
/// the high band `high` of channel `ch`, both indexed from the frame
/// start; `input` is read from `at`.
fn mcompand_split(
  cross : MCompandCrossover,
  ch : Int,
  input : Array[Double],
  at : Int,
  from : Int,
  to : Int,
  low : Array[Double],
  high : Array[Double],
) -> Unit {
  let state = cross.states[ch]
  let n = MCOMPAND_N
  let coefs = cross.coefs
  for i in 0..<(to - from) {
    cross.pos = if cross.pos != 0 { cross.pos - 1 } else { n - 1 }
    let pos = cross.pos
    let src = input[at + i]
    let mut out_low = coefs[0] * src
    let mut out_high = coefs[n + 1] * src
    for j in 1..=n {
      let at = (pos + j) * 3
      out_low += coefs[j] * state[at] - coefs[2 * n + 2 + j] * state[at + 1]
      out_high += coefs[j + n + 1] * state[at] -
        coefs[2 * n + 2 + j] * state[at + 2]
    }
    low[i] = out_low
    high[i] = out_high
    for at in [pos * 3, (pos + n) * 3] {
      state[at] = src
      state[at + 1] = out_low
      state[at + 2] = out_high
    }
  }
}

///|
/// Compress the frame ending at `to` of one band of channel `ch` from
/// `source` (read from `source_at`) into `dest`, which is indexed from
/// the frame start. The
/// look-ahead is the whole delay buffer, since the band's own delay stays
/// zero upstream.
fn mcompand_channel(
  band : MCompandBand,
  source : Array[Double],
  dest : Array[Double],
  source_at : Int,
  from : Int,
  to : Int,
  ch : Int,
  delay_size : Int,
) -> Unit {
  let cc = band.channels[ch]
  for i in 0..<(to - from) {
    let input = source[source_at + i]
    let delta = input.abs() - cc.volume
    cc.volume += if delta > 0.0 { delta * cc.attack } else { delta * cc.decay }
    let level = compand_get_volume(
      band.segments,
      in_min_lin=band.in_min_lin,
      out_min_lin=band.out_min_lin,
      cc.volume,
    )
    if delay_size <= 0 {
      dest[i] = input * level
    } else {
      let buf = cc.delay_buf
      buf[band.delay_ptr] = buf[band.delay_ptr] * level
      if band.delay_count >= delay_size {
        dest[i] = buf[band.delay_ptr]
      } else {
        band.delay_count += 1
      }
      buf[band.delay_ptr] = input
      band.delay_ptr = (band.delay_ptr + 1) % delay_size
    }
  }
}

///|
test "mcompand leaves a signal under 0 dB on a linear band" {
  let band : AudioMCompandBand = {
    attacks: [0.0],
    decays: [0.8],
    points: [(-70.0, -70.0), (0.0, 0.0)],
    curve: 0.0,
    topfreq: 0.0,
    delay: 0.0,
    volume: None,
  }
  let input = [[1.0, 0.5, 0.03125]]
  let out = audio_mcompand(input, bands=[band], sample_rate=1000).unwrap()
  assert_eq(out[0][:3], [1.0, 0.5, 0.03125])
}
