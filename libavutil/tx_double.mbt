// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavutil/tx_template.c
// (TX_DOUBLE) and libavutil/tx.c.
// Copyright (c) Lynne
// Power of two FFT (tx_template.c):
// Copyright (c) 2008 Loren Merritt
// Copyright (c) 2002 Fabrice Bellard
// Partly based on libdjbfft by D. J. Bernstein.
// MoonBit port by the project contributors, 2026-12-14: the double split-radix
// codelets and the real DFT built on them, in the operation order of the C.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum AvTxDoubleType {
  AvTxDoubleFFT
  AvTxDoubleRDFT
}

///|
/// A double transform of `av_tx` as the reference dispatches it: the complex
/// FFT, or the real DFT on top of it. Complex values are interleaved in
/// double arrays.
pub(all) struct AvTxDouble {
  transform : AvTxDoubleType
  size : Int32
  inverse : Bool
  // The FFT's input permutation, the RDFT's factor and twiddle table.
  perm : Array[Int32]
  factors : Array[Double]
  child : AvTxDouble?
  scratch : Array[Double]
}

///|
/// `av_tx_init` for `AV_TX_DOUBLE_FFT` and `AV_TX_DOUBLE_RDFT`. The length
/// must be a power of two, up to 131072. The minimum is 2 for FFT and 4 for
/// RDFT. The FFT ignores scale and the RDFT incorporates it into its factors.
///
/// ```mbt check
/// test {
///   let fft = @libavutil.AvTxDouble::init(
///     kind=AvTxDoubleFFT,
///     inv=false,
///     len=2,
///   ).unwrap()
///   let output : Array[Double] = Array::make(4, 0.0)
///   fft.run(output, [1.0, 0.0, 0.0, 0.0])
///   assert_eq(output, [1.0, 0.0, 1.0, 0.0])
/// }
/// ```
pub fn AvTxDouble::init(
  kind~ : AvTxDoubleType,
  inv~ : Bool,
  len~ : Int32,
  scale~ : Double = 1.0,
) -> Result[AvTxDouble, String] {
  let is_pow2 = len >= 2 && len <= 131072 && (len & (len - 1)) == 0
  if kind is AvTxDoubleFFT {
    if !is_pow2 {
      return Err("unsupported FFT length \{len}")
    }
    let perm = Array::makei(len, i => -tx_split_radix_permutation(i, len, inv) & (len - 1))
    return Ok({
      transform: kind,
      size: len,
      inverse: inv,
      perm,
      factors: [],
      child: None,
      scratch: (Array::make(2 * len, 0.0) : Array[Double]),
    })
  }
  if !is_pow2 || len < 4 {
    return Err("unsupported RDFT length \{len}")
  }
  let child = AvTxDouble::init(kind=AvTxDoubleFFT, inv~, len=len >> 1).unwrap()
  let len4 = len / 4
  let factors : Array[Double] = Array::make(8 + 2 * len4, 0.0)
  let f = 6.283185307179586 / len.to_double()
  let m = if inv { 2.0 * scale } else { scale }
  let inv_flag = if inv { 1.0 } else { 0.0 }
  factors[0] = (if inv { 0.5 } else { 1.0 }) * m
  factors[1] = (if inv { 0.5 } else { 1.0 }) * m
  factors[2] = m
  factors[3] = -m
  factors[4] = (0.5 - 0.0) * m
  factors[5] = (0.0 - 0.5) * m
  factors[6] = (0.5 - inv_flag) * m
  factors[7] = -(0.5 - inv_flag) * m
  for i in 0..<len4 {
    factors[8 + i] = av_cos(i.to_double() * f)
  }
  for i in 0..<len4 {
    let arg = (len - 4 * i).to_double() / 4.0 * f
    let sign : Double = if inv { 1.0 } else { -1.0 }
    factors[8 + len4 + i] = av_cos(arg) * sign
  }
  Ok({
    transform: kind,
    size: len,
    inverse: inv,
    perm: [],
    factors,
    child: Some(child),
    scratch: (Array::make(len + 2, 0.0) : Array[Double]),
  })
}

///|
// The cosine tables `ff_tx_tab_N_double`, by log2 of the length.
let tx_double_tabs : Array[Array[Double]?] = Array::make(18, None)

///|
/// `ff_tx_tab_N_double`: `cos(2*pi*i/N)` for `i < N/4`, then a zero.
fn tx_double_tab(n : Int32) -> Array[Double] {
  let log = av_log2(n.reinterpret_as_uint()).to_int()
  let cached = tx_double_tabs[log]
  if cached is Some(tab) {
    return tab
  }
  let tab : Array[Double] = Array::make(n / 4 + 1, 0.0)
  let freq = 6.283185307179586 / n.to_double()
  for i in 0..<(n / 4) {
    tab[i] = av_cos(i.to_double() * freq)
  }
  tx_double_tabs[log] = Some(tab)
  tab
}

///|
/// `BF`: the difference and the sum of two values.
fn tx_double_bf(a : Double, b : Double) -> (Double, Double) {
  (a - b, a + b)
}

///|
/// `BUTTERFLIES` on four complex values of `z`. `t1`, `t2`, `t5` and `t6`
/// are the caller's temporaries; the new `t1` and `t2` are not used.
fn tx_double_butterflies(
  z : Array[Double],
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  t1 : Double,
  t2 : Double,
  t5 : Double,
  t6 : Double,
) -> Unit {
  let r0 = z[a0]
  let i0 = z[a0 + 1]
  let r1 = z[a1]
  let i1 = z[a1 + 1]
  let (t3, t5) = tx_double_bf(t5, t1)
  let (a2_re, _) = tx_double_bf(r0, t5)
  let (a3_im, _) = tx_double_bf(i1, t3)
  let (t4, t6) = tx_double_bf(t2, t6)
  let (a3_re, _) = tx_double_bf(r1, t4)
  let (a2_im, _) = tx_double_bf(i0, t6)
  z[a2] = a2_re
  z[a0] = r0 + t5
  z[a3 + 1] = a3_im
  z[a1 + 1] = i1 + t3
  z[a3] = a3_re
  z[a1] = r1 + t4
  z[a2 + 1] = a2_im
  z[a0 + 1] = i0 + t6
}

///|
/// `TRANSFORM`: twiddle the third and fourth value, then `BUTTERFLIES`.
fn tx_double_transform(
  z : Array[Double],
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  wre : Double,
  wim : Double,
) -> Unit {
  let nwim = -wim
  let t1 = z[a2] * wre - z[a2 + 1] * nwim
  let t2 = z[a2] * nwim + z[a2 + 1] * wre
  let t5 = z[a3] * wre - z[a3 + 1] * wim
  let t6 = z[a3] * wim + z[a3 + 1] * wre
  tx_double_butterflies(z, a0, a1, a2, a3, t1, t2, t5, t6)
}

///|
/// `ff_tx_fft2_ns_double_c`. `o` and `i` are complex offsets.
fn tx_double_fft2(z : Array[Double], o : Int32, s : Array[Double], i : Int32) -> Unit {
  let (t_re, s0_re) = tx_double_bf(s[2 * i], s[2 * i + 2])
  let (t_im, s0_im) = tx_double_bf(s[2 * i + 1], s[2 * i + 3])
  z[2 * o] = s0_re
  z[2 * o + 1] = s0_im
  z[2 * o + 2] = t_re
  z[2 * o + 3] = t_im
}

///|
/// `ff_tx_fft4_ns_double_c`.
fn tx_double_fft4(z : Array[Double], o : Int32, s : Array[Double], i : Int32) -> Unit {
  let i = 2 * i
  let o = 2 * o
  let (t3, t1) = tx_double_bf(s[i], s[i + 2])
  let (t8, t6) = tx_double_bf(s[i + 6], s[i + 4])
  let (o2_re, o0_re) = tx_double_bf(t1, t6)
  let (t4, t2) = tx_double_bf(s[i + 1], s[i + 3])
  let (t7, t5) = tx_double_bf(s[i + 5], s[i + 7])
  let (o3_im, o1_im) = tx_double_bf(t4, t8)
  let (o3_re, o1_re) = tx_double_bf(t3, t7)
  let (o2_im, o0_im) = tx_double_bf(t2, t5)
  z[o + 4] = o2_re
  z[o] = o0_re
  z[o + 7] = o3_im
  z[o + 3] = o1_im
  z[o + 6] = o3_re
  z[o + 2] = o1_re
  z[o + 5] = o2_im
  z[o + 1] = o0_im
}

///|
/// `ff_tx_fft8_ns_double_c`.
fn tx_double_fft8(z : Array[Double], o : Int32, s : Array[Double], i : Int32) -> Unit {
  tx_double_fft4(z, o, s, i)
  let i = 2 * i
  let o = 2 * o
  let s4_re = s[i + 8]
  let s4_im = s[i + 9]
  let n5_re = -s[i + 10]
  let n5_im = -s[i + 11]
  let (t1, d5_re) = tx_double_bf(s4_re, n5_re)
  let (t2, d5_im) = tx_double_bf(s4_im, n5_im)
  let n7_re = -s[i + 14]
  let n7_im = -s[i + 15]
  let (t5, d7_re) = tx_double_bf(s[i + 12], n7_re)
  let (t6, d7_im) = tx_double_bf(s[i + 13], n7_im)
  z[o + 10] = d5_re
  z[o + 11] = d5_im
  z[o + 14] = d7_re
  z[o + 15] = d7_im
  tx_double_butterflies(z, o, o + 4, o + 8, o + 12, t1, t2, t5, t6)
  let cos = tx_double_tab(8)[1]
  tx_double_transform(z, o + 2, o + 6, o + 10, o + 14, cos, cos)
}

///|
/// `ff_tx_fft16_ns_double_c`.
fn tx_double_fft16(z : Array[Double], o : Int32, s : Array[Double], i : Int32) -> Unit {
  tx_double_fft8(z, o, s, i)
  tx_double_fft4(z, o + 8, s, i + 8)
  tx_double_fft4(z, o + 12, s, i + 12)
  let o = 2 * o
  let t1 = z[o + 16]
  let t2 = z[o + 17]
  let t5 = z[o + 24]
  let t6 = z[o + 25]
  tx_double_butterflies(z, o, o + 8, o + 16, o + 24, t1, t2, t5, t6)
  let cos = tx_double_tab(16)
  tx_double_transform(z, o + 4, o + 12, o + 20, o + 28, cos[2], cos[2])
  tx_double_transform(z, o + 2, o + 10, o + 18, o + 26, cos[1], cos[3])
  tx_double_transform(z, o + 6, o + 14, o + 22, o + 30, cos[3], cos[1])
}

///|
/// `ff_tx_fft_sr_combine_double_c` for a transform of `n` points at `z`.
fn tx_double_sr_combine(z : Array[Double], o : Int32, n : Int32) -> Unit {
  // Upstream counts complex values from `z`; the offsets here are in doubles.
  let o = 2 * o
  let o1 = n / 2
  let o2 = n
  let o3 = 3 * n / 2
  let tab = tx_double_tab(n)
  // Each iteration consumes eight entries of the cosine table forwards and
  // backwards; `wim[0]` of the last iteration is the table's final zero.
  for k in 0..<(n / 32) {
    let even = o + 16 * k
    for j in [0, 2, 4, 6, 1, 3, 5, 7] {
      let a = even + 2 * j
      tx_double_transform(
        z,
        a,
        a + o1,
        a + o2,
        a + o3,
        tab[8 * k + j],
        tab[n / 4 - 8 * k - j],
      )
    }
  }
}

///|
/// `ff_tx_fftN_ns_double_c`: the split-radix codelet of `n` points at the
/// complex offsets `o` (output) and `i` (input).
fn tx_double_ns(z : Array[Double], o : Int32, s : Array[Double], i : Int32, n : Int32) -> Unit {
  let n4 = n / 4
  match n {
    2 => tx_double_fft2(z, o, s, i)
    4 => tx_double_fft4(z, o, s, i)
    8 => tx_double_fft8(z, o, s, i)
    16 => tx_double_fft16(z, o, s, i)
    _ => {
      tx_double_ns(z, o, s, i, n / 2)
      tx_double_ns(z, o + 2 * n4, s, i + 2 * n4, n4)
      tx_double_ns(z, o + 3 * n4, s, i + 3 * n4, n4)
      tx_double_sr_combine(z, o, n)
    }
  }
}

///|
/// `ff_tx_fft_double_c` on the codelet the reference picks for a power of two:
/// gather the input by the permutation, then run the codelet.
fn AvTxDouble::run_fft(
  self : AvTxDouble,
  out : Array[Double],
  inp : Array[Double],
) -> Unit {
  let work = self.scratch
  let perm = self.perm
  for i in 0..<self.size {
    work[2 * i] = inp[2 * perm[i]]
    work[2 * i + 1] = inp[2 * perm[i] + 1]
  }
  tx_double_ns(out, 0, work, 0, self.size)
}

///|
/// `ff_tx_rdft_r2c_double_c`.
fn AvTxDouble::run_r2c(
  self : AvTxDouble,
  out : Array[Double],
  inp : Array[Double],
) -> Unit {
  let d = out
  self.child.unwrap().run_fft(d, inp)
  let len2 = self.size / 2
  let len4 = self.size / 4
  let fact = self.factors
  let tcos = 8
  let tsin = 8 + len4
  let re0 = d[0]
  d[0] = re0 + d[1]
  d[1] = re0 - d[1]
  d[0] = d[0] * fact[0]
  d[1] = d[1] * fact[1]
  d[2 * len4] = d[2 * len4] * fact[2]
  d[2 * len4 + 1] = d[2 * len4 + 1] * fact[3]
  for i in 1..<len4 {
    let j = len2 - i
    let t0re = fact[4] * (d[2 * i] + d[2 * j])
    let t0im = fact[5] * (d[2 * i + 1] - d[2 * j + 1])
    let t1re = fact[6] * (d[2 * i + 1] + d[2 * j + 1])
    let t1im = fact[7] * (d[2 * i] - d[2 * j])
    let t2re = t1re * fact[tcos + i] - t1im * fact[tsin + i]
    let t2im = t1re * fact[tsin + i] + t1im * fact[tcos + i]
    d[2 * i] = t0re + t2re
    d[2 * i + 1] = t2im - t0im
    d[2 * j] = t0re - t2re
    d[2 * j + 1] = t2im + t0im
  }
  d[2 * len2] = d[1]
  d[1] = 0.0
  d[2 * len2 + 1] = 0.0
}

///|
/// `ff_tx_rdft_c2r_double_c`. Upstream rewrites its input in place; here the
/// input is copied to the work buffer first.
fn AvTxDouble::run_c2r(
  self : AvTxDouble,
  out : Array[Double],
  inp : Array[Double],
) -> Unit {
  let d = self.scratch
  let len2 = self.size / 2
  let len4 = self.size / 4
  let fact = self.factors
  let tcos = 8
  let tsin = 8 + len4
  for i in 0..<(self.size + 2) {
    d[i] = inp[i]
  }
  d[1] = d[2 * len2]
  let re0 = d[0]
  d[0] = re0 + d[1]
  d[1] = re0 - d[1]
  d[0] = d[0] * fact[0]
  d[1] = d[1] * fact[1]
  d[2 * len4] = d[2 * len4] * fact[2]
  d[2 * len4 + 1] = d[2 * len4 + 1] * fact[3]
  for i in 1..<len4 {
    let j = len2 - i
    let t0re = fact[4] * (d[2 * i] + d[2 * j])
    let t0im = fact[5] * (d[2 * i + 1] - d[2 * j + 1])
    let t1re = fact[6] * (d[2 * i + 1] + d[2 * j + 1])
    let t1im = fact[7] * (d[2 * i] - d[2 * j])
    let t2re = t1re * fact[tcos + i] - t1im * fact[tsin + i]
    let t2im = t1re * fact[tsin + i] + t1im * fact[tcos + i]
    d[2 * i] = t0re + t2re
    d[2 * i + 1] = t2im - t0im
    d[2 * j] = t0re - t2re
    d[2 * j + 1] = t2im + t0im
  }
  self.child.unwrap().run_fft(out, d)
}

///|
/// Run the transform with separate input and output arrays. A complex FFT
/// in either direction reads `2*len` doubles of `inp` and writes `2*len`
/// to `out`; the forward RDFT reads `len` and writes `len + 2`, the inverse
/// RDFT reads `len + 2` and writes `len`.
pub fn AvTxDouble::run(
  self : AvTxDouble,
  out : Array[Double],
  inp : Array[Double],
) -> Unit {
  match self.transform {
    AvTxDoubleFFT => self.run_fft(out, inp)
    AvTxDoubleRDFT =>
      if self.inverse {
        self.run_c2r(out, inp)
      } else {
        self.run_r2c(out, inp)
      }
  }
}
