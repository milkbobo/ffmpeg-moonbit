// Ported from libspeex 1.2.1: filters.c, math_approx.h (floating-point build).
// 
// Copyright 2002-2008  Xiph.org Foundation
// Copyright 2002-2008  Jean-Marc Valin
// Copyright 2005-2007  Analog Devices Inc.
// Copyright 2005-2008  Commonwealth Scientific and Industrial Research Organisation (CSIRO)
// Copyright 1993, 2002, 2006 David Rowe
// Copyright 2003       EpicGames
// Copyright 1992-1994  Jutta Degener, Carsten Bormann
// 
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions
// are met:
// 
// - Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
// 
// - Redistributions in binary form must reproduce the above copyright
// notice, this list of conditions and the following disclaimer in the
// documentation and/or other materials provided with the distribution.
// 
// - Neither the name of the Xiph.org Foundation nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
// 
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// ``AS IS'' AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED.  IN NO EVENT SHALL THE FOUNDATION OR
// CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
// 
// Speex 1.2.1 encoder DSP helpers (floating-point build).
// Macro identities of the float build are expanded explicitly; expressions
// that mix float with unsuffixed (double) literals in C are evaluated in
// double precision and rounded back to float, as the reference compiler does.
///|
let speex_enc_very_small : Float = 1.0e-15

///|
/// `inner_prod`: accumulates groups of four products, then adds each partial
/// sum to the running total (encoder variant, `ltp.c`).
fn speex_enc_inner_prod(
  x : FixedArray[Float],
  x_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  len : Int32,
) -> Float {
  let mut sum : Float = 0.0
  let groups = len >> 2
  for g in 0..<groups {
    let k = g * 4
    let mut part : Float = 0.0
    part = part + x[x_off + k] * y[y_off + k]
    part = part + x[x_off + k + 1] * y[y_off + k + 1]
    part = part + x[x_off + k + 2] * y[y_off + k + 2]
    part = part + x[x_off + k + 3] * y[y_off + k + 3]
    sum = sum + part
  }
  sum
}

///|
/// `inner_prod` with a single contiguous stride over `y`.
fn speex_enc_inner_prod1(
  x : FixedArray[Float],
  x_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  len : Int32,
) -> Float {
  speex_enc_inner_prod(x, x_off, y, y_off, len)
}

///|
/// `compute_rms`: float accumulation, double `sqrt(.1 + sum/len)`.
fn speex_enc_compute_rms(x : FixedArray[Float], off : Int32, len : Int32) -> Float {
  let mut sum : Float = 0.0
  for i in off..<(off + len) {
    sum = sum + x[i] * x[i]
  }
  // C: `return sqrt(.1+sum/len);` with a `float sum`: the division is a
  // single-precision division, then promoted to double for `.1 +` and sqrt.
  let mean : Float = sum / Float::from_int(len)
  Float::from_double((0.1 + mean.to_double()).sqrt())
}

///|
/// `filter_mem16`: A(z)/A(z/gamma) weight filter with memory.
fn speex_enc_filter_mem16(
  x : FixedArray[Float],
  x_off : Int32,
  num : FixedArray[Float],
  den : FixedArray[Float],
  y : FixedArray[Float],
  y_off : Int32,
  n : Int32,
  ord : Int32,
  mem : FixedArray[Float],
) -> Unit {
  for i in 0..<n {
    let xi = x[x_off + i]
    let yi = xi + mem[0]
    let nyi = -yi
    for j in 0..<(ord - 1) {
      mem[j] = mem[j + 1] + num[j] * xi + den[j] * nyi
    }
    mem[ord - 1] = num[ord - 1] * xi + den[ord - 1] * nyi
    y[y_off + i] = yi
  }
}

///|
/// `iir_mem16`: all-pole filter `1/den`.
fn speex_enc_iir_mem16(
  x : FixedArray[Float],
  x_off : Int32,
  den : FixedArray[Float],
  y : FixedArray[Float],
  y_off : Int32,
  n : Int32,
  ord : Int32,
  mem : FixedArray[Float],
) -> Unit {
  for i in 0..<n {
    let yi = x[x_off + i] + mem[0]
    let nyi = -yi
    for j in 0..<(ord - 1) {
      mem[j] = mem[j + 1] + den[j] * nyi
    }
    mem[ord - 1] = den[ord - 1] * nyi
    y[y_off + i] = yi
  }
}

///|
/// `fir_mem16`: FIR filter over `x` plus memory.
fn speex_enc_fir_mem16(
  x : FixedArray[Float],
  x_off : Int32,
  num : FixedArray[Float],
  y : FixedArray[Float],
  y_off : Int32,
  n : Int32,
  ord : Int32,
  mem : FixedArray[Float],
) -> Unit {
  for i in 0..<n {
    let xi = x[x_off + i]
    let yi = xi + mem[0]
    for j in 0..<(ord - 1) {
      mem[j] = mem[j + 1] + num[j] * xi
    }
    mem[ord - 1] = num[ord - 1] * xi
    y[y_off + i] = yi
  }
}

///|
/// `syn_percep_zero16`: zero-state response of the perceptual filter chain.
fn speex_enc_syn_percep_zero16(
  xx : FixedArray[Float],
  xx_off : Int32,
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  y : FixedArray[Float],
  y_off : Int32,
  n : Int32,
  ord : Int32,
) -> Unit {
  let mem : FixedArray[Float] = FixedArray::make(ord, 0.0)
  speex_enc_iir_mem16(xx, xx_off, ak, y, y_off, n, ord, mem)
  for i in 0..<ord {
    mem[i] = 0.0
  }
  speex_enc_filter_mem16(y, y_off, awk1, awk2, y, y_off, n, ord, mem)
}

///|
/// `compute_impulse_response`.
fn speex_enc_compute_impulse_response(
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  y : FixedArray[Float],
  n : Int32,
  ord : Int32,
) -> Unit {
  let mem1 : FixedArray[Float] = FixedArray::make(ord, 0.0)
  let mem2 : FixedArray[Float] = FixedArray::make(ord, 0.0)
  y[0] = 1.0
  for i in 0..<ord {
    y[i + 1] = awk1[i]
  }
  let mut i = ord + 1
  while i < n {
    y[i] = speex_enc_very_small
    i += 1
  }
  for k in 0..<n {
    let y1 : Float = y[k] + mem1[0]
    let ny1i : Float = -y1
    let yk : Float = y1 + mem2[0]
    y[k] = yk
    let ny2i : Float = -yk
    for j in 0..<(ord - 1) {
      mem1[j] = mem1[j + 1] + awk2[j] * ny1i
      mem2[j] = mem2[j + 1] + ak[j] * ny2i
    }
    mem1[ord - 1] = awk2[ord - 1] * ny1i
    mem2[ord - 1] = ak[ord - 1] * ny2i
  }
}

///|
/// `signal_mul` (float build): `y[i] = scale * x[i]`.
fn speex_enc_signal_mul(
  x : FixedArray[Float],
  x_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  scale : Float,
  len : Int32,
) -> Unit {
  for i in 0..<len {
    y[y_off + i] = scale * x[x_off + i]
  }
}

///|
/// `signal_div` (float build): `scale_1 = 1/scale; y[i] = scale_1*x[i]`.
fn speex_enc_signal_div(
  x : FixedArray[Float],
  x_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  scale : Float,
  len : Int32,
) -> Unit {
  let one : Float = 1.0
  let scale_1 : Float = one / scale
  for i in 0..<len {
    y[y_off + i] = scale_1 * x[x_off + i]
  }
}

///|
/// `qmf_decomp`: split-band analysis filter bank.
fn speex_enc_qmf_decomp(
  xx : FixedArray[Float],
  xx_off : Int32,
  aa : FixedArray[Float],
  y1 : FixedArray[Float],
  y1_off : Int32,
  y2 : FixedArray[Float],
  y2_off : Int32,
  n : Int32,
  m : Int32,
  mem : FixedArray[Float],
) -> Unit {
  let a : FixedArray[Float] = FixedArray::make(m, 0.0)
  let x : FixedArray[Float] = FixedArray::make(n + m - 1, 0.0)
  let m2 = m >> 1
  for i in 0..<m {
    a[m - i - 1] = aa[i]
  }
  for i in 0..<(m - 1) {
    x[i] = mem[m - i - 2]
  }
  for i in 0..<n {
    x[i + m - 1] = xx[xx_off + i]
  }
  for i in 0..<(m - 1) {
    mem[i] = xx[xx_off + n - i - 1]
  }
  let x2_off = m - 1
  let mut k = 0
  let mut i = 0
  while i < n {
    let mut y1k : Float = 0.0
    let mut y2k : Float = 0.0
    let mut j = 0
    while j < m2 {
      y1k = y1k + a[j] * (x[i + j] + x[x2_off + i - j])
      y2k = y2k - a[j] * (x[i + j] - x[x2_off + i - j])
      j += 1
      y1k = y1k + a[j] * (x[i + j] + x[x2_off + i - j])
      y2k = y2k + a[j] * (x[i + j] - x[x2_off + i - j])
      j += 1
    }
    y1[y1_off + k] = y1k
    y2[y2_off + k] = y2k
    i += 2
    k += 1
  }
}

///|
/// `_spx_autocorr` (float build): adds `10` to `ac[0]` afterwards.
fn speex_enc_autocorr(
  x : FixedArray[Float],
  x_off : Int32,
  ac : FixedArray[Float],
  lag : Int32,
  n : Int32,
) -> Unit {
  let mut l = lag
  while l > 0 {
    l -= 1
    let mut d : Float = 0.0
    for i in l..<n {
      d = d + x[x_off + i] * x[x_off + i - l]
    }
    ac[l] = d
  }
  ac[0] = ac[0] + 10.0
}

///|
/// `_spx_lpc`: Levinson-Durbin. The reflection coefficient division is done
/// in double precision like the C (`rr/(error+.003*ac[0])`).
fn speex_enc_lpc(
  lpc : FixedArray[Float],
  ac : FixedArray[Float],
  p : Int32,
) -> Float {
  let mut error : Float = ac[0]
  for i in 0..<p {
    let mut rr : Float = -ac[i + 1]
    for j in 0..<i {
      rr = rr - lpc[j] * ac[i - j]
    }
    let denom : Double = error.to_double() + 0.003 * ac[0].to_double()
    let r : Float = Float::from_double(rr.to_double() / denom)
    lpc[i] = r
    for j in 0..<((i + 1) >> 1) {
      let tmp1 = lpc[j]
      let tmp2 = lpc[i - 1 - j]
      lpc[j] = tmp1 + r * tmp2
      lpc[i - 1 - j] = tmp2 + r * tmp1
    }
    error = error - r * (error * r)
  }
  error
}
///|
/// `bw_lpc`: bandwidth expansion by repeated multiplication by `gamma`.
fn speex_enc_bw_lpc(
  gamma : Float,
  lpc_in : FixedArray[Float],
  in_off : Int32,
  lpc_out : FixedArray[Float],
  out_off : Int32,
  order : Int32,
) -> Unit {
  let mut tmp : Float = gamma
  for i in 0..<order {
    lpc_out[out_off + i] = tmp * lpc_in[in_off + i]
    tmp = tmp * gamma
  }
}

///|
/// `highpass` (float build). Filter coefficients for the 5 filter ids.
fn speex_enc_highpass(
  x : FixedArray[Float],
  x_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  len : Int32,
  filt_id_in : Int32,
  mem : FixedArray[Float],
) -> Unit {
  let pcoef : FixedArray[FixedArray[Float]] = [
    [1.00000, -1.91120, 0.91498],
    [1.00000, -1.92683, 0.93071],
    [1.00000, -1.93338, 0.93553],
    [1.00000, -1.97226, 0.97332],
    [1.00000, -1.37000, 0.39900],
  ]
  let zcoef : FixedArray[FixedArray[Float]] = [
    [0.95654, -1.91309, 0.95654],
    [0.96446, -1.92879, 0.96446],
    [0.96723, -1.93445, 0.96723],
    [0.98645, -1.97277, 0.98645],
    [0.88000, -1.76000, 0.88000],
  ]
  let filt_id = if filt_id_in > 4 { 4 } else { filt_id_in }
  let den = pcoef[filt_id]
  let num = zcoef[filt_id]
  for i in 0..<len {
    let xi = x[x_off + i]
    let vout : Float = num[0] * xi + mem[0]
    mem[0] = mem[1] + num[1] * xi + -den[1] * vout
    mem[1] = num[2] * xi + -den[2] * vout
    y[y_off + i] = vout
  }
}
