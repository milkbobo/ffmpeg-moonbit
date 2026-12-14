// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_anequalizer.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen and others
// Copyright (c) 2015 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-14: a high-order
// parametric equalizer in double precision. Every band is a fourth order
// band-pass (two cascaded second order sections in direct form I) designed
// as Butterworth, Chebyshev type I or type II; the bands of a channel run
// one after another over the whole plane, as upstream's per-frame loop
// keeps their state across frames. The video output of `curves` is not
// ported.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
#derive(Eq, Debug)
pub(all) enum ANEqualizerType {
  Butterworth
  Chebyshev1
  Chebyshev2
}

///|
/// One band: the channel index, the center frequency and width in Hz, the
/// gain in dB and the design.
#derive(Eq, Debug)
pub(all) struct ANEqualizerBand {
  channel : Int
  freq : Double
  width : Double
  gain : Double
  kind : ANEqualizerType
}

///|
/// One second order section of a band, with its direct form I history.
priv struct ANEqSection {
  mut a1 : Double
  mut a2 : Double
  mut a3 : Double
  mut a4 : Double
  mut b0 : Double
  mut b1 : Double
  mut b2 : Double
  mut b3 : Double
  mut b4 : Double
  num : Array[Double]
  denum : Array[Double]
}

///|
fn ANEqSection::new() -> ANEqSection {
  {
    a1: 0.0,
    a2: 0.0,
    a3: 0.0,
    a4: 0.0,
    b0: 0.0,
    b1: 0.0,
    b2: 0.0,
    b3: 0.0,
    b4: 0.0,
    num: Array::make(4, 0.0),
    denum: Array::make(4, 0.0),
  }
}

///|
/// `section_process`: the section output for `input`, then the history
/// shifts.
fn ANEqSection::process(self : ANEqSection, input : Double) -> Double {
  let mut out = self.b0 * input
  out += self.b1 * self.num[0] - self.denum[0] * self.a1
  out += self.b2 * self.num[1] - self.denum[1] * self.a2
  out += self.b3 * self.num[2] - self.denum[2] * self.a3
  out += self.b4 * self.num[3] - self.denum[3] * self.a4
  self.num[3] = self.num[2]
  self.num[2] = self.num[1]
  self.num[1] = self.num[0]
  self.num[0] = input
  self.denum[3] = self.denum[2]
  self.denum[2] = self.denum[1]
  self.denum[1] = self.denum[0]
  self.denum[0] = out
  out
}

///|
/// The identity section.
fn ANEqSection::identity(self : ANEqSection) -> Unit {
  self.b0 = 1.0
}

///|
fn aneq_exp10(x : Double) -> Double {
  @libavutil.av_exp2(3.321928094887362 * x)
}

///|
fn aneq_hz_2_rad(x : Double, fs : Double) -> Double {
  2.0 * 3.141592653589793 * x / fs
}

///|
/// Apply the equalizer. Bands on a channel outside the PCM, or with a
/// frequency outside (0, sample_rate / 2], are ignored as upstream's
/// `ignore` flag does; a band with zero gain passes the signal unchanged.
pub fn audio_anequalizer(
  samples : Array[Array[Double]],
  bands~ : Array[ANEqualizerBand],
  sample_rate~ : Int,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("anequalizer requires equally sized PCM planes")
  }
  guard sample_rate > 0 else { return Err("anequalizer needs a positive sample rate") }
  let fs = sample_rate.to_double()
  // Design every band once; the sections are per channel band index.
  let designs : Array[Array[Option[Array[ANEqSection]]]] = Array::makei(
    samples.length(),
    _ => Array::make(bands.length(), None),
  )
  for i, band in bands {
    let ignore = band.freq < 0.0 ||
      band.freq > fs / 2.0 ||
      band.channel < 0 ||
      band.channel >= samples.length()
    if ignore || band.gain == 0.0 {
      continue
    }
    let sections = [ANEqSection::new(), ANEqSection::new()]
    aneq_equalizer(sections, band, fs)
    designs[band.channel][i] = Some(sections)
  }
  Ok(
    Array::makei(samples.length(), ch => {
      let plane = samples[ch]
      let out = Array::makei(plane.length(), j => plane[j])
      for i in 0..<bands.length() {
        guard designs[ch][i] is Some(sections) else { continue }
        let s0 = sections[0]
        let s1 = sections[1]
        for n in 0..<out.length() {
          out[n] = s1.process(s0.process(out[n]))
        }
      }
      out
    }),
  )
}

///|
/// `equalizer`: design the two sections of a band.
fn aneq_equalizer(sections : Array[ANEqSection], band : ANEqualizerBand, fs : Double) -> Unit {
  let w0 = aneq_hz_2_rad(band.freq, fs)
  let wb = aneq_hz_2_rad(band.width, fs)
  let gain = band.gain
  match band.kind {
    Butterworth =>
      aneq_butterworth(
        sections, w0, wb, gain,
        if gain <= -6.0 { gain + 3.0 } else if gain < 6.0 { gain * 0.5 } else { gain - 3.0 },
      )
    Chebyshev1 =>
      aneq_chebyshev1(
        sections, w0, wb, gain,
        if gain <= -6.0 { gain + 1.0 } else if gain < 6.0 { gain * 0.9 } else { gain - 1.0 },
      )
    Chebyshev2 =>
      aneq_chebyshev2(
        sections, w0, wb, gain,
        if gain <= -6.0 { -3.0 } else if gain < 6.0 { gain * 0.3 } else { 3.0 },
      )
  }
}

///|
/// `butterworth_bp_filter` at order 4 with `G0 = 0` dB.
fn aneq_butterworth(
  sections : Array[ANEqSection],
  w0 : Double,
  wb : Double,
  gain_db : Double,
  gb_db : Double,
) -> Unit {
  if gain_db == 0.0 {
    sections[0].identity()
    sections[1].identity()
    return
  }
  let g_lin = aneq_exp10(gain_db / 20.0)
  let gb_lin = aneq_exp10(gb_db / 20.0)
  let g0_lin = 1.0
  let epsilon = ((g_lin * g_lin - gb_lin * gb_lin) / (gb_lin * gb_lin - g0_lin * g0_lin)).sqrt()
  let g = @libavutil.av_pow(g_lin, 1.0 / 4.0)
  let g0 = @libavutil.av_pow(g0_lin, 1.0 / 4.0)
  let beta = @libavutil.av_pow(epsilon, -1.0 / 4.0) * @libavutil.av_tan(wb / 2.0)
  let c0 = @libavutil.av_cos(w0)
  for i in 1..=2 {
    let ui = (2.0 * i.to_double() - 1.0) / 4.0
    let si = @libavutil.av_sin(3.141592653589793 * ui / 2.0)
    let di = beta * beta + 2.0 * si * beta + 1.0
    aneq_butterworth_section(sections[i - 1], beta, si, g, g0, di, c0)
  }
}

///|
fn aneq_butterworth_section(
  s : ANEqSection,
  beta : Double,
  si : Double,
  g : Double,
  g0 : Double,
  d : Double,
  c0 : Double,
) -> Unit {
  if c0 == 1.0 || c0 == -1.0 {
    s.b0 = (g * g * beta * beta + 2.0 * g * g0 * si * beta + g0 * g0) / d
    s.b1 = 2.0 * c0 * (g * g * beta * beta - g0 * g0) / d
    s.b2 = (g * g * beta * beta - 2.0 * g0 * g * beta * si + g0 * g0) / d
    s.b3 = 0.0
    s.b4 = 0.0
    s.a1 = 2.0 * c0 * (beta * beta - 1.0) / d
    s.a2 = (beta * beta - 2.0 * beta * si + 1.0) / d
    s.a3 = 0.0
    s.a4 = 0.0
  } else {
    s.b0 = (g * g * beta * beta + 2.0 * g * g0 * si * beta + g0 * g0) / d
    s.b1 = -4.0 * c0 * (g0 * g0 + g * g0 * si * beta) / d
    s.b2 = 2.0 * (g0 * g0 * (1.0 + 2.0 * c0 * c0) - g * g * beta * beta) / d
    s.b3 = -4.0 * c0 * (g0 * g0 - g * g0 * si * beta) / d
    s.b4 = (g * g * beta * beta - 2.0 * g * g0 * si * beta + g0 * g0) / d
    s.a1 = -4.0 * c0 * (1.0 + si * beta) / d
    s.a2 = 2.0 * (1.0 + 2.0 * c0 * c0 - beta * beta) / d
    s.a3 = -4.0 * c0 * (1.0 - si * beta) / d
    s.a4 = (beta * beta - 2.0 * si * beta + 1.0) / d
  }
}

///|
/// `chebyshev1_bp_filter` at order 4 with `G0 = 0` dB.
fn aneq_chebyshev1(
  sections : Array[ANEqSection],
  w0 : Double,
  wb : Double,
  gain_db : Double,
  gb_db : Double,
) -> Unit {
  if gain_db == 0.0 {
    sections[0].identity()
    sections[1].identity()
    return
  }
  let g_lin = aneq_exp10(gain_db / 20.0)
  let gb_lin = aneq_exp10(gb_db / 20.0)
  let g0_lin = 1.0
  let epsilon = ((g_lin * g_lin - gb_lin * gb_lin) / (gb_lin * gb_lin - g0_lin * g0_lin)).sqrt()
  let g0 = @libavutil.av_pow(g0_lin, 1.0 / 4.0)
  let alfa = @libavutil.av_pow(
    1.0 / epsilon + (1.0 + 1.0 / (epsilon * epsilon)).sqrt(),
    1.0 / 4.0,
  )
  let beta = @libavutil.av_pow(
    g_lin / epsilon + gb_lin * (1.0 + 1.0 / (epsilon * epsilon)).sqrt(),
    1.0 / 4.0,
  )
  let a = 0.5 * (alfa - 1.0 / alfa)
  let b = 0.5 * (beta - g0 * g0 * (1.0 / beta))
  let tetta_b = @libavutil.av_tan(wb / 2.0)
  let c0 = @libavutil.av_cos(w0)
  for i in 1..=2 {
    let ui = (2.0 * i.to_double() - 1.0) / 4.0
    let ci = @libavutil.av_cos(3.141592653589793 * ui / 2.0)
    let si = @libavutil.av_sin(3.141592653589793 * ui / 2.0)
    let di = (a * a + ci * ci) * tetta_b * tetta_b +
      2.0 * a * si * tetta_b +
      1.0
    aneq_chebyshev1_section(sections[i - 1], a, ci, tetta_b, g0, si, b, di, c0)
  }
}

///|
fn aneq_chebyshev1_section(
  s : ANEqSection,
  a : Double,
  c : Double,
  tetta_b : Double,
  g0 : Double,
  si : Double,
  b : Double,
  d : Double,
  c0 : Double,
) -> Unit {
  if c0 == 1.0 || c0 == -1.0 {
    s.b0 = (tetta_b * tetta_b * (b * b + g0 * g0 * c * c) +
      2.0 * g0 * b * si * tetta_b * tetta_b +
      g0 * g0) /
    d
    s.b1 = 2.0 * c0 * (tetta_b * tetta_b * (b * b + g0 * g0 * c * c) - g0 * g0) / d
    s.b2 = (tetta_b * tetta_b * (b * b + g0 * g0 * c * c) -
      2.0 * g0 * b * si * tetta_b +
      g0 * g0) /
    d
    s.b3 = 0.0
    s.b4 = 0.0
    s.a1 = 2.0 * c0 * (tetta_b * tetta_b * (a * a + c * c) - 1.0) / d
    s.a2 = (tetta_b * tetta_b * (a * a + c * c) - 2.0 * a * si * tetta_b + 1.0) / d
    s.a3 = 0.0
    s.a4 = 0.0
  } else {
    s.b0 = ((b * b + g0 * g0 * c * c) * tetta_b * tetta_b +
      2.0 * g0 * b * si * tetta_b +
      g0 * g0) /
    d
    s.b1 = -4.0 * c0 * (g0 * g0 + g0 * b * si * tetta_b) / d
    s.b2 = 2.0 *
      (g0 * g0 * (1.0 + 2.0 * c0 * c0) - (b * b + g0 * g0 * c * c) * tetta_b * tetta_b) /
    d
    s.b3 = -4.0 * c0 * (g0 * g0 - g0 * b * si * tetta_b) / d
    s.b4 = ((b * b + g0 * g0 * c * c) * tetta_b * tetta_b -
      2.0 * g0 * b * si * tetta_b +
      g0 * g0) /
    d
    s.a1 = -4.0 * c0 * (1.0 + a * si * tetta_b) / d
    s.a2 = 2.0 * (1.0 + 2.0 * c0 * c0 - (a * a + c * c) * tetta_b * tetta_b) / d
    s.a3 = -4.0 * c0 * (1.0 - a * si * tetta_b) / d
    s.a4 = ((a * a + c * c) * tetta_b * tetta_b - 2.0 * a * si * tetta_b + 1.0) / d
  }
}

///|
/// `chebyshev2_bp_filter` at order 4 with `G0 = 0` dB.
fn aneq_chebyshev2(
  sections : Array[ANEqSection],
  w0 : Double,
  wb : Double,
  gain_db : Double,
  gb_db : Double,
) -> Unit {
  if gain_db == 0.0 {
    sections[0].identity()
    sections[1].identity()
    return
  }
  let g_lin = aneq_exp10(gain_db / 20.0)
  let gb_lin = aneq_exp10(gb_db / 20.0)
  let g0_lin = 1.0
  let epsilon = ((g_lin * g_lin - gb_lin * gb_lin) / (gb_lin * gb_lin - g0_lin * g0_lin)).sqrt()
  let g = @libavutil.av_pow(g_lin, 1.0 / 4.0)
  let eu = @libavutil.av_pow(
    epsilon + (1.0 + epsilon * epsilon).sqrt(),
    1.0 / 4.0,
  )
  let ew = @libavutil.av_pow(
    g0_lin * epsilon + gb_lin * (1.0 + epsilon * epsilon).sqrt(),
    1.0 / 4.0,
  )
  let a = (eu - 1.0 / eu) / 2.0
  let b = (ew - g * g / ew) / 2.0
  let tetta_b = @libavutil.av_tan(wb / 2.0)
  let c0 = @libavutil.av_cos(w0)
  for i in 1..=2 {
    let ui = (2.0 * i.to_double() - 1.0) / 4.0
    let ci = @libavutil.av_cos(3.141592653589793 * ui / 2.0)
    let si = @libavutil.av_sin(3.141592653589793 * ui / 2.0)
    let di = tetta_b * tetta_b +
      2.0 * a * si * tetta_b +
      a * a +
      ci * ci
    aneq_chebyshev2_section(sections[i - 1], a, ci, tetta_b, g, si, b, di, c0)
  }
}

///|
fn aneq_chebyshev2_section(
  s : ANEqSection,
  a : Double,
  c : Double,
  tetta_b : Double,
  g : Double,
  si : Double,
  b : Double,
  d : Double,
  c0 : Double,
) -> Unit {
  if c0 == 1.0 || c0 == -1.0 {
    s.b0 = (g * g * tetta_b * tetta_b +
      2.0 * tetta_b * g * b * si +
      b * b +
      g * g * c * c) /
    d
    s.b1 = 2.0 * c0 * (g * g * tetta_b * tetta_b - b * b - g * g * c * c) / d
    s.b2 = (g * g * tetta_b * tetta_b -
      2.0 * tetta_b * g * b * si +
      b * b +
      g * g * c * c) /
    d
    s.b3 = 0.0
    s.b4 = 0.0
    s.a1 = 2.0 * c0 * (tetta_b * tetta_b - a * a - c * c) / d
    s.a2 = (tetta_b * tetta_b - 2.0 * tetta_b * a * si + a * a + c * c) / d
    s.a3 = 0.0
    s.a4 = 0.0
  } else {
    s.b0 = (g * g * tetta_b * tetta_b +
      2.0 * g * b * si * tetta_b +
      b * b +
      g * g * c * c) /
    d
    s.b1 = -4.0 * c0 * (b * b + g * g * c * c + g * b * si * tetta_b) / d
    s.b2 = 2.0 *
      ((b * b + g * g * c * c) * (1.0 + 2.0 * c0 * c0) - g * g * tetta_b * tetta_b) /
    d
    s.b3 = -4.0 * c0 * (b * b + g * g * c * c - g * b * si * tetta_b) / d
    s.b4 = (g * g * tetta_b * tetta_b -
      2.0 * g * b * si * tetta_b +
      b * b +
      g * g * c * c) /
    d
    s.a1 = -4.0 * c0 * (a * a + c * c + a * si * tetta_b) / d
    s.a2 = 2.0 *
      ((a * a + c * c) * (1.0 + 2.0 * c0 * c0) - tetta_b * tetta_b) /
    d
    s.a3 = -4.0 * c0 * (a * a + c * c - a * si * tetta_b) / d
    s.a4 = (tetta_b * tetta_b - 2.0 * a * si * tetta_b + a * a + c * c) / d
  }
}
