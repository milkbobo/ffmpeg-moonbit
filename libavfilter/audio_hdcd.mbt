// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_hdcd.c.
// Upstream is BSD-3-Clause licensed (not LGPL):
// Copyright (C) 2010, Chris Moeller, All rights reserved.
// Optimizations by Gumboot. Additional work by Burt P.
// Original code reverse engineered from the HDCD decoder library by Christopher Key.
//
// Redistribution and use in source and binary forms, with or without modification,
// are permitted provided that the following conditions are met:
//   1. Redistributions of source code must retain the above copyright
//      notice, this list of conditions and the following disclaimer.
//   2. Redistributions in binary form must reproduce the above copyright
//      notice, this list of conditions and the following disclaimer in the
//      documentation and/or other materials provided with the distribution.
//   3. The names of its contributors may not be used to endorse or promote
//      products derived from this software without specific prior written
//      permission.
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR
// CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// MoonBit port by the project contributors, 2026-12-12: a decoder for
// High Definition Compatible Digital, the control codes hidden in the
// least significant bits of some audio CDs. It restores the peak
// extension above -3 dBFS and the gain translation stored in the codes.

///|
let hdcd_peak_ext_level : Int64 = 0x5981L

///|
priv struct HdcdState {
  mut window : UInt64
  mut readahead : Int
  mut arg : Bool
  mut control : Int
  mut sustain : Int
  sustain_reset : Int
  mut running_gain : Int
  mut ana_snb : Int
}

///|
#derive(Eq)
/// What `analyze_mode` marks in the amplitude of a tone that replaces
/// the audio.
pub(all) enum HdcdAnalyzeMode {
  Off
  Lle
  Pe
  Cdt
  Tgm
}

///|
fn Int64::wrap_int32(self : Int64) -> Int64 {
  (self << 32) >> 32
}

///|

///|
fn hdcd_apply_gain(sample : Int64, gain : Int) -> Int64 {
  let scaled = (sample * hdcd_gaintab[gain]) >> 23
  scaled.wrap_int32()
}

///|
/// Consume `count` samples of the code stream, starting at `start` of
/// the interleaved `buffer` and stepping `stride`; `channels` adjacent
/// states share the read. Returns how many were consumed and, through
/// `flag`, which of them found a code.
fn hdcd_integrate(
  states : Array[HdcdState],
  buffer : Array[Int64],
  start : Int,
  stride : Int,
  count : Int,
  channels : Int,
  flag : Array[Int],
) -> Int {
  let mut result = count
  for i in 0..<channels {
    if states[i].readahead < result {
      result = states[i].readahead
    }
  }
  let bits = Array::make(channels, 0UL)
  for j in 0..<result {
    for i in 0..<channels {
      bits[i] = bits[i] | ((buffer[start + j * stride + i] & 1L).reinterpret_as_uint64() << (result - 1 - j))
    }
  }
  flag[0] = 0
  for i in 0..<channels {
    let state = states[i]
    state.window = (state.window << result) | bits[i]
    state.readahead -= result
    if state.readahead != 0 {
      continue
    }
    // The fold runs over the whole 64-bit window, so bits older than the
    // last 32 reach the result.
    let window = state.window
    let wbits = (window ^ (window >> 5) ^ (window >> 23)) & 0xffffffffUL
    if state.arg {
      let mut found = false
      if (wbits & 0x0fa00500UL) == 0x0fa00500UL {
        if (wbits & 0xc8UL) == 0UL {
          state.control = (wbits & 255UL).to_int() + (wbits & 7UL).to_int()
          found = true
        }
      } else if (wbits & 0xa0060000UL) == 0xa0060000UL {
        let inverted = ((wbits ^ 0xffffffffUL) >> 8) & 255UL
        if ((wbits ^ inverted) & 0xffff00ffUL) == 0xa0060000UL {
          state.control = (wbits & 0xff00UL).to_int() >> 8
          found = true
        }
      }
      if found {
        flag[0] = flag[0] | (1 << i)
      }
      state.arg = false
    }
    if wbits == 0x7e0fa005UL || wbits == 0x7e0fa006UL {
      state.readahead = (wbits & 3UL).to_int() * 8
      state.arg = true
    } else if wbits != 0UL {
      state.readahead = hdcd_readaheadtab[(wbits & 0xffUL).to_int()]
    } else {
      // Fast forward over digital silence.
      state.readahead = 31
    }
  }
  result
}

///|
/// Scan up to `max` samples for codes; stops right after a code is
/// found. Returns how many samples were covered.
fn hdcd_scan(
  states : Array[HdcdState],
  buffer : Array[Int64],
  start : Int,
  stride : Int,
  max~ : Int,
  channels : Int,
) -> Int {
  let mut max = max
  let cdt_active = Array::make(channels, false)
  for i in 0..<channels {
    if states[i].sustain > 0 {
      cdt_active[i] = true
      if states[i].sustain <= max {
        states[i].control = 0
        max = states[i].sustain
      }
      states[i].sustain -= max
    }
  }
  let mut result = 0
  let flag = [0]
  while result < max {
    let consumed = hdcd_integrate(
      states, buffer, start + result * stride, stride, max - result, channels, flag,
    )
    result += consumed
    if flag[0] == 0 {
      continue
    }
    for i in 0..<channels {
      if ((flag[0] >> i) & 1) == 1 {
        states[i].sustain = states[i].sustain_reset
      }
    }
    break
  }
  result
}

///|
/// Apply peak extension and move `gain` one run towards
/// `target_gain`; returns the new gain.
fn hdcd_envelope(
  buffer : Array[Int64],
  start : Int,
  stride : Int,
  count : Int,
  vbits : Int,
  gain~ : Int,
  target_gain~ : Int,
  peak~ : Bool,
) -> Int {
  let mut pe_level = hdcd_peak_ext_level
  let mut shft = 15
  if vbits != 16 {
    pe_level = (1L << (vbits - 1)) - (0x8000L - hdcd_peak_ext_level)
    shft = 32 - vbits - 1
  }
  if peak {
    for i in 0..<count {
      let at = start + i * stride
      let sample = buffer[at]
      let asample = sample.abs() - pe_level
      buffer[at] = if asample >= 0L {
        if sample >= 0L {
          hdcd_peaktab[asample.to_int()]
        } else {
          -hdcd_peaktab[asample.to_int()]
        }
      } else {
        sample << shft
      }
    }
  } else {
    for i in 0..<count {
      buffer[start + i * stride] = buffer[start + i * stride] << shft
    }
  }
  let mut pos = start
  let mut left = count
  let mut g = gain
  if g <= target_gain {
    let len = if left < target_gain - g { left } else { target_gain - g }
    for _ in 0..<len {
      g += 1
      buffer[pos] = hdcd_apply_gain(buffer[pos], g)
      pos += stride
    }
    left -= len
  } else {
    let len = if left < ((g - target_gain) >> 3) { left } else { (g - target_gain) >> 3 }
    for _ in 0..<len {
      g -= 8
      buffer[pos] = hdcd_apply_gain(buffer[pos], g)
      pos += stride
    }
    if g - 8 < target_gain {
      g = target_gain
    }
    left -= len
  }
  if g != 0 {
    for _ in 0..<left {
      buffer[pos] = hdcd_apply_gain(buffer[pos], g)
      pos += stride
    }
  }
  g
}

///|
/// Replace the samples with a 300 Hz tone whose low bits keep the code
/// stream and whose amplitude marks a property of the decoding.
fn hdcd_analyze_prepare(
  state : HdcdState,
  buffer : Array[Int64],
  start : Int,
  stride : Int,
  count : Int,
  rate : Int,
) -> Unit {
  let so = rate / 300
  for n in 0..<count {
    let at = start + n * stride
    let sample = buffer[at]
    let mut save = if sample.abs() - hdcd_peak_ext_level >= 0L { 2 } else { 0 }
    save = save | (sample & 1L).to_int()
    let tone = (@libavutil.av_sin(6.28318530718 * state.ana_snb.to_double() * 300.0 / rate.to_double()) *
      0.1 *
      0x7fff.0).to_int()
    buffer[at] = ((tone | 3) ^ ((save ^ 3) & 3)).to_int64()
    state.ana_snb += 1
    if state.ana_snb > so {
      state.ana_snb = 0
    }
  }
}

///|
fn hdcd_analyze_gen(sample : Int64, v : Int, maxv : Int) -> Int64 {
  let r = 18
  let m = 1024
  let level = m + v * r * m / maxv
  (sample * level.to_int64() / m.to_int64()).wrap_int32()
}

///|
/// The analyse-mode counterpart of `hdcd_envelope`.
fn hdcd_analyze(
  buffer : Array[Int64],
  start : Int,
  stride : Int,
  count : Int,
  gain~ : Int,
  target_gain~ : Int,
  peak~ : Bool,
  mode~ : HdcdAnalyzeMode,
  cdt_active~ : Int,
  tg_mismatch~ : Bool,
) -> Int {
  let maxg = 0xf << 7
  let mark = (sample : Int64, v : Int, maxv : Int) => hdcd_analyze_gen(sample, v, maxv)
  for i in 0..<count {
    let at = start + i * stride
    let sample = buffer[at] << 15
    buffer[at] = match mode {
      Pe => mark(sample, if ((sample >> 16) & 1L) == 1L && peak { 1 } else { 0 }, 1)
      Tgm if tg_mismatch => mark(sample, 1, 1)
      Cdt if cdt_active != 0 => mark(sample, 1, 1)
      _ => sample
    }
  }
  let mut pos = start
  let mut left = count
  let mut g = gain
  let lle = mode is Lle
  if g <= target_gain {
    let len = if left < target_gain - g { left } else { target_gain - g }
    for _ in 0..<len {
      g += 1
      if lle {
        buffer[pos] = hdcd_analyze_gen(buffer[pos], g, maxg)
      }
      pos += stride
    }
    left -= len
  } else {
    let len = if left < ((g - target_gain) >> 3) { left } else { (g - target_gain) >> 3 }
    for _ in 0..<len {
      g -= 8
      if lle {
        buffer[pos] = hdcd_analyze_gen(buffer[pos], g, maxg)
      }
      pos += stride
    }
    if g - 8 < target_gain {
      g = target_gain
    }
    left -= len
  }
  if g != 0 {
    for _ in 0..<left {
      if lle {
        buffer[pos] = hdcd_analyze_gen(buffer[pos], g, maxg)
      }
      pos += stride
    }
  }
  g
}

///|
fn hdcd_target_gain(state : HdcdState) -> Int {
  (state.control & 15) << 7
}

///|
fn hdcd_extend(force_pe : Bool, state : HdcdState) -> Bool {
  force_pe || (state.control & 16) != 0
}

///|
/// Decode the `members` channels of one frame held interleaved in
/// `buffer` with `stride` entries per frame. The code stream is read
/// from positions stepping `scan_stride`: upstream scans the stereo
/// mode with the frame stride, but the per-channel mode with a stride
/// of 0, which it clamps to 1, so that mode reads the channels
/// interleaved, starting at its own channel.
fn hdcd_run_group(
  states : Array[HdcdState],
  members : Array[Int],
  buffer : Array[Int64],
  stride : Int,
  count : Int,
  vbits : Int,
  rate : Int,
  scan_stride : Int,
  force_pe~ : Bool,
  analyze_mode~ : HdcdAnalyzeMode,
) -> Unit {
  let channels = members.length()
  let mode = analyze_mode
  if mode is Off {
    ()
  } else {
    for c in 0..<channels {
      hdcd_analyze_prepare(states[c], buffer, members[c], stride, count, rate)
    }
  }
  let mut val_target_gain = 0
  let gain = Array::makei(channels, c => states[c].running_gain)
  let peak = Array::make(channels, false)
  let target = Array::make(channels, 0)
  let control = fn() -> Bool {
    let mut mismatch = false
    for c in 0..<channels {
      peak[c] = hdcd_extend(force_pe, states[c])
      target[c] = hdcd_target_gain(states[c])
    }
    if channels == 2 {
      if target[0] == target[1] {
        val_target_gain = target[0]
      } else {
        mismatch = true
      }
      for c in 0..<channels {
        target[c] = val_target_gain
      }
    }
    mismatch
  }
  let mut mismatch = control()
  let mut pos = 0
  let mut left = count
  let mut lead = 0
  while left > lead {
    let max = left - lead
    let run = hdcd_scan(
      states, buffer, (pos + lead) * stride + members[0], scan_stride, max~,
      channels,
    ) +
      lead
    let envelope_run = run - 1
    for c in 0..<channels {
      gain[c] = if mode is Off {
        hdcd_envelope(
          buffer,
          pos * stride + members[c],
          stride,
          envelope_run,
          vbits,
          gain=gain[c],
          target_gain=target[c],
          peak=peak[c],
        )
      } else {
        hdcd_analyze(
          buffer,
          pos * stride + members[c],
          stride,
          envelope_run,
          gain=gain[c],
          target_gain=target[c],
          peak=peak[c],
          mode=mode,
          cdt_active=states[c].sustain,
          tg_mismatch=mismatch,
        )
      }
    }
    pos += envelope_run
    left -= envelope_run
    lead = run - envelope_run
    mismatch = control()
  }
  if left > 0 {
    for c in 0..<channels {
      gain[c] = if mode is Off {
        hdcd_envelope(
          buffer,
          pos * stride + members[c],
          stride,
          left,
          vbits,
          gain=gain[c],
          target_gain=target[c],
          peak=peak[c],
        )
      } else {
        hdcd_analyze(
          buffer,
          pos * stride + members[c],
          stride,
          left,
          gain=gain[c],
          target_gain=target[c],
          peak=peak[c],
          mode=mode,
          cdt_active=states[c].sustain,
          tg_mismatch=mismatch,
        )
      }
    }
  }
  for c in 0..<channels {
    states[c].running_gain = gain[c]
  }
}

///|
/// Decode HDCD in `samples`, where every value is a PCM sample in
/// [-1, 1). `input_bits` is 16 or 32: where the true least significant
/// bit sits, as the decoder reads the code stream from it. With
/// 16-bit input `bits_per_sample` falls back to 16, as upstream. The
/// result holds one or two channels of 32-bit PCM as values in [-1, 1).
/// With `analyze_mode` the audio is replaced by a tone.
pub fn audio_hdcd(
  samples : Array[Array[Double]],
  sample_rate~ : Int,
  input_bits~ : Int,
  process_stereo~ : Bool = true,
  cdt_ms~ : Int = 2000,
  force_pe~ : Bool = false,
  analyze_mode~ : HdcdAnalyzeMode = Off,
  bits_per_sample~ : Int = 16,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 1 || samples.length() == 2 else {
    return Err("hdcd needs one or two channels")
  }
  guard audio_plane_length(samples) is Some(length) else {
    return Err("hdcd requires equally sized PCM planes")
  }
  guard input_bits == 16 || input_bits == 32 else {
    return Err("hdcd input bits must be 16 or 32")
  }
  let vbits = if input_bits == 16 { 16 } else { bits_per_sample }
  let scale = if input_bits == 16 { 32768.0 } else { 2147483648.0 }
  let shift = 32 - vbits
  let channels = samples.length()
  let inter = Array::makei(length * channels, k => {
    let value = biquad_lrint(samples[k % channels][k / channels] * scale)
    if input_bits == 16 { value } else { value >> shift }
  })
  let sustain_reset = cdt_ms.to_int64() * sample_rate.to_int64() / 1000L
  let states = Array::makei(channels, fn(_) {
    {
      window: 0UL,
      readahead: 32,
      arg: false,
      control: 0,
      sustain: 0,
      sustain_reset: sustain_reset.to_int(),
      running_gain: 0,
      ana_snb: 0,
    }
  })
    if process_stereo && channels == 2 {
    hdcd_run_group(states, [0, 1], inter, 2, length, vbits, sample_rate, 2, force_pe~, analyze_mode~)
  } else {
    for c in 0..<channels {
      hdcd_run_group([states[c]], [c], inter, channels, length, vbits, sample_rate, 1, force_pe~, analyze_mode~)
    }
  }
  Ok(
    Array::makei(channels, c =>
      Array::makei(
        length,
        n => inter[n * channels + c].wrap_int32().to_double() / 2147483648.0,
      )
    ),
  )
}

///|
test "hdcd passes plain 16-bit audio through" {
  let input = [Array::makei(64, n => ((n.to_int64() * 1103515245L + 12345L) % 20001L - 10000L).to_double() / 32768.0)]
  let out = audio_hdcd(input, sample_rate=44100, input_bits=16).unwrap()
  // Low bits without a packet prefix only shift the sample up 15 bits,
  // so 16-bit PCM comes out at half of the 32-bit range.
  for n in 0..<64 {
    assert_eq(out[0][n] * 65536.0, input[0][n] * 32768.0)
  }
}

///|
test "hdcd rejects unsupported shapes" {
  let input = [
    Array::make(4, 0.5),
    Array::make(4, 0.5),
    Array::make(4, 0.5),
  ]
  guard audio_hdcd(input, sample_rate=44100, input_bits=16) is Err(_) else {
    fail("expected an error")
  }
  let one = [Array::make(4, 0.5)]
  guard audio_hdcd(one, sample_rate=44100, input_bits=24) is Err(_) else {
    fail("expected an error")
  }
}


