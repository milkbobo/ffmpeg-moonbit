// Ported from libspeex 1.2.1: lpc.c, quant_lsp.c, lsp.c, math_approx.h (floating-point build).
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
// Speex 1.2.1 encoder LPC/LSP conversion and LSP quantization
// (floating-point build).
///|
/// `spx_cos` (float approximation from `math_approx.h`).
fn speex_enc_spx_cos(x_in : Float) -> Float {
  let c1 : Float = 0.9999932946
  let c2 : Float = -0.4999124376
  let c3 : Float = 0.0414877472
  let c4 : Float = -0.0012712095
  let mut x = x_in
  if x.to_double() < 1.5707963268 {
    x = x * x
    c1 + x * (c2 + x * (c3 + c4 * x))
  } else {
    x = Float::from_double(3.14159265358979323846 - x.to_double())
    x = x * x
    -(c1 + x * (c2 + x * (c3 + c4 * x)))
  }
}

///|
/// `cheb_poly_eva` (float build).
fn speex_enc_cheb_poly_eva(
  coef : FixedArray[Float],
  coef_off : Int32,
  x_in : Float,
  m : Int32,
) -> Float {
  let mut b0 : Float = 0.0
  let mut b1 : Float = 0.0
  let x : Float = x_in * 2.0
  for k = m; k > 0; k = k - 1 {
    let tmp = b0
    b0 = x * b0 - b1 + coef[coef_off + m - k]
    b1 = tmp
  }
  Float::from_double(
    -b1.to_double() + 0.5 * x.to_double() * b0.to_double() +
    coef[coef_off + m].to_double(),
  )
}

///|
/// `lpc_to_lsp` (float build): returns the number of roots found.
fn speex_enc_lpc_to_lsp(
  a : FixedArray[Float],
  a_off : Int32,
  lpcrdr : Int32,
  freq : FixedArray[Float],
  freq_off : Int32,
  nb : Int32,
  delta : Float,
) -> Int32 {
  let m = lpcrdr / 2
  let p_arr : FixedArray[Float] = FixedArray::make(m + 1, 0.0)
  let q_arr : FixedArray[Float] = FixedArray::make(m + 1, 0.0)
  p_arr[0] = 1.0
  q_arr[0] = 1.0
  for i in 0..<m {
    p_arr[i + 1] = a[a_off + i] + a[a_off + lpcrdr - 1 - i] - p_arr[i]
    q_arr[i + 1] = a[a_off + i] - a[a_off + lpcrdr - 1 - i] + q_arr[i]
  }
  for i in 0..<m {
    p_arr[i] = p_arr[i] + p_arr[i]
    q_arr[i] = q_arr[i] + q_arr[i]
  }
  let mut roots = 0
  let mut xr : Float = 0.0
  let mut xl : Float = 1.0
  for j in 0..<lpcrdr {
    let pt = if (j & 1) != 0 { q_arr } else { p_arr }
    let mut psuml = speex_enc_cheb_poly_eva(pt, 0, xl, m)
    while xr.to_double() >= -1.0 {
      let dd0 : Double = delta.to_double() *
        (1.0 - 0.9 * xl.to_double() * xl.to_double())
      let mut dd : Float = Float::from_double(dd0)
      if psuml.to_double().abs() < 0.2 {
        dd = Float::from_double(dd.to_double() * 0.5)
      }
      xr = xl - dd
      let psumr = speex_enc_cheb_poly_eva(pt, 0, xr, m)
      let temp_psumr = psumr
      let temp_xr = xr
      if psumr * psuml < 0.0 {
        roots += 1
        let mut xm : Float = 0.0
        for _k in 0..=nb {
          let xl_xr : Float = xl + xr
    xm = Float::from_double(0.5 * xl_xr.to_double())
          let psumm = speex_enc_cheb_poly_eva(pt, 0, xm, m)
          if !(psumm * psuml < 0.0) {
            psuml = psumm
            xl = xm
          } else {
            xr = xm
          }
        }
        freq[freq_off + j] = Float::from_double(@math.acos(xm.to_double()))
        xl = xm
        break
      } else {
        psuml = temp_psumr
        xl = temp_xr
      }
    }
  }
  roots
}

///|
/// `lsp_to_lpc` (float build).
fn speex_enc_lsp_to_lpc(
  freq : FixedArray[Float],
  freq_off : Int32,
  ak : FixedArray[Float],
  ak_off : Int32,
  lpcrdr : Int32,
) -> Unit {
  let m = lpcrdr >> 1
  let wp : FixedArray[Float] = FixedArray::make(4 * m + 2, 0.0)
  let x_freq : FixedArray[Float] = FixedArray::make(lpcrdr, 0.0)
  for i in 0..<lpcrdr {
    x_freq[i] = speex_enc_spx_cos(freq[freq_off + i])
  }
  let two : Float = 2.0
  let half : Float = 0.5
  let mut xin1 : Float = 1.0
  let mut xin2 : Float = 1.0
  for j in 0..=lpcrdr {
    let mut i2 = 0
    for i in 0..<m {
      let n1 = i * 4
      let xout1 = xin1 - two * x_freq[i2] * wp[n1] + wp[n1 + 1]
      let xout2 = xin2 - two * x_freq[i2 + 1] * wp[n1 + 2] + wp[n1 + 3]
      wp[n1 + 1] = wp[n1]
      wp[n1 + 3] = wp[n1 + 2]
      wp[n1] = xin1
      wp[n1 + 2] = xin2
      xin1 = xout1
      xin2 = xout2
      i2 += 2
    }
    let xout1 = xin1 + wp[4 * m]
    let xout2 = xin2 - wp[4 * m + 1]
    if j > 0 {
      ak[ak_off + j - 1] = (xout1 + xout2) * half
    }
    wp[4 * m] = xin1
    wp[4 * m + 1] = xin2
    xin1 = 0.0
    xin2 = 0.0
  }
}

///|
/// `lsp_interpolate` (float build).
fn speex_enc_lsp_interpolate(
  old_lsp : FixedArray[Float],
  old_off : Int32,
  new_lsp : FixedArray[Float],
  new_off : Int32,
  lsp : FixedArray[Float],
  lsp_off : Int32,
  len : Int32,
  subframe : Int32,
  nb_subframes : Int32,
  margin : Float,
) -> Unit {
  let one : Float = 1.0
  let tmp : Float = (one + Float::from_int(subframe)) /
    Float::from_int(nb_subframes)
  for i in 0..<len {
    lsp[lsp_off + i] = (one - tmp) * old_lsp[old_off + i] +
      tmp * new_lsp[new_off + i]
  }
  if lsp[lsp_off].to_double() < margin.to_double() {
    lsp[lsp_off] = margin
  }
  let upper_d : Double = 3.14159265358979323846 - margin.to_double()
  if lsp[lsp_off + len - 1].to_double() > upper_d {
    lsp[lsp_off + len - 1] = Float::from_double(upper_d)
  }
  for i in 1..<(len - 1) {
    if lsp[lsp_off + i] < lsp[lsp_off + i - 1] + margin {
      lsp[lsp_off + i] = lsp[lsp_off + i - 1] + margin
    }
    if lsp[lsp_off + i] > lsp[lsp_off + i + 1] - margin {
      let half : Float = 0.5
      lsp[lsp_off + i] = half *
        (lsp[lsp_off + i] + lsp[lsp_off + i + 1] - margin)
    }
  }
}

///|
/// `compute_quant_weights`.
fn speex_enc_compute_quant_weights(
  qlsp : FixedArray[Float],
  quant_weight : FixedArray[Float],
  order : Int32,
) -> Unit {
  let pi : Double = 3.14159265358979323846
  for i in 0..<order {
    let mut tmp1 : Float = if i == 0 { qlsp[i] } else { qlsp[i] - qlsp[i - 1] }
    let tmp2 : Float = if i == order - 1 {
      Float::from_double(pi - qlsp[i].to_double())
    } else {
      qlsp[i + 1] - qlsp[i]
    }
    if tmp2 < tmp1 {
      tmp1 = tmp2
    }
    quant_weight[i] = Float::from_double(10.0 / (0.04 + tmp1.to_double()))
  }
}

///|
/// `lsp_quant`: nearest codebook vector (unweighted). `x` is modified.
fn speex_enc_lsp_quant(
  x : FixedArray[Float],
  x_off : Int32,
  cdbk : FixedArray[Float],
  cdbk_off : Int32,
  nb_vec : Int32,
  nb_dim : Int32,
) -> Int32 {
  let mut best_dist : Float = 1.0e15
  let mut best_id = 0
  for i in 0..<nb_vec {
    let mut dist : Float = 0.0
    let base = i * nb_dim
    for j in 0..<nb_dim {
      let tmp = x[x_off + j] - cdbk[cdbk_off + base + j]
      dist = dist + tmp * tmp
    }
    if dist < best_dist {
      best_dist = dist
      best_id = i
    }
  }
  for j in 0..<nb_dim {
    x[x_off + j] = x[x_off + j] - cdbk[cdbk_off + best_id * nb_dim + j]
  }
  best_id
}

///|
/// `lsp_weight_quant`: weighted nearest codebook vector. `x` is modified.
fn speex_enc_lsp_weight_quant(
  x : FixedArray[Float],
  x_off : Int32,
  weight : FixedArray[Float],
  w_off : Int32,
  cdbk : FixedArray[Float],
  cdbk_off : Int32,
  nb_vec : Int32,
  nb_dim : Int32,
) -> Int32 {
  let mut best_dist : Float = 1.0e15
  let mut best_id = 0
  for i in 0..<nb_vec {
    let mut dist : Float = 0.0
    let base = i * nb_dim
    for j in 0..<nb_dim {
      let tmp = x[x_off + j] - cdbk[cdbk_off + base + j]
      dist = dist + weight[w_off + j] * (tmp * tmp)
    }
    if dist < best_dist {
      best_dist = dist
      best_id = i
    }
  }
  for j in 0..<nb_dim {
    x[x_off + j] = x[x_off + j] - cdbk[cdbk_off + best_id * nb_dim + j]
  }
  best_id
}

///|
/// `LSP_LINEAR(i)` evaluated in double then rounded to float like the C.
fn speex_enc_lsp_linear(i : Int32) -> Float {
  Float::from_double(0.25 * i.to_double() + 0.25)
}

///|
/// `LSP_LINEAR_HIGH(i)`.
fn speex_enc_lsp_linear_high(i : Int32) -> Float {
  Float::from_double(0.3125 * i.to_double() + 0.75)
}

///|
/// `lsp_quant_nb`.
fn speex_enc_lsp_quant_nb(
  lsp : FixedArray[Float],
  lsp_off : Int32,
  qlsp : FixedArray[Float],
  qlsp_off : Int32,
  order : Int32,
  bits : SpeexEncBits,
) -> Unit {
  let quant_weight : FixedArray[Float] = FixedArray::make(10, 0.0)
  for i in 0..<order {
    qlsp[qlsp_off + i] = lsp[lsp_off + i]
  }
  speex_enc_compute_quant_weights(qlsp, quant_weight, order)
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(
      qlsp[qlsp_off + i].to_double() - speex_enc_lsp_linear(i).to_double(),
    )
  }
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(256.0 * qlsp[qlsp_off + i].to_double())
  }
  let mut id = speex_enc_lsp_quant(
    qlsp, qlsp_off, @audio_decode.speex_cdbk_nb, 0, 64, order,
  )
  bits.pack(id, 6)
  for i in 0..<order {
    qlsp[qlsp_off + i] = qlsp[qlsp_off + i] * 2.0
  }
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off, quant_weight, 0, @audio_decode.speex_cdbk_nb_low1, 0, 64, 5,
  )
  bits.pack(id, 6)
  for i in 0..<5 {
    qlsp[qlsp_off + i] = qlsp[qlsp_off + i] * 2.0
  }
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off, quant_weight, 0, @audio_decode.speex_cdbk_nb_low2, 0, 64, 5,
  )
  bits.pack(id, 6)
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off + 5, quant_weight, 5, @audio_decode.speex_cdbk_nb_high1, 0, 64,
    5,
  )
  bits.pack(id, 6)
  for i in 5..<10 {
    qlsp[qlsp_off + i] = qlsp[qlsp_off + i] * 2.0
  }
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off + 5, quant_weight, 5, @audio_decode.speex_cdbk_nb_high2, 0, 64,
    5,
  )
  bits.pack(id, 6)
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(
      qlsp[qlsp_off + i].to_double() * 0.00097656,
    )
  }
  for i in 0..<order {
    qlsp[qlsp_off + i] = lsp[lsp_off + i] - qlsp[qlsp_off + i]
  }
}

///|
/// `lsp_quant_lbr`.
fn speex_enc_lsp_quant_lbr(
  lsp : FixedArray[Float],
  lsp_off : Int32,
  qlsp : FixedArray[Float],
  qlsp_off : Int32,
  order : Int32,
  bits : SpeexEncBits,
) -> Unit {
  let quant_weight : FixedArray[Float] = FixedArray::make(10, 0.0)
  for i in 0..<order {
    qlsp[qlsp_off + i] = lsp[lsp_off + i]
  }
  speex_enc_compute_quant_weights(qlsp, quant_weight, order)
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(
      qlsp[qlsp_off + i].to_double() - speex_enc_lsp_linear(i).to_double(),
    )
  }
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(256.0 * qlsp[qlsp_off + i].to_double())
  }
  let mut id = speex_enc_lsp_quant(
    qlsp, qlsp_off, @audio_decode.speex_cdbk_nb, 0, 64, order,
  )
  bits.pack(id, 6)
  for i in 0..<order {
    qlsp[qlsp_off + i] = qlsp[qlsp_off + i] * 2.0
  }
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off, quant_weight, 0, @audio_decode.speex_cdbk_nb_low1, 0, 64, 5,
  )
  bits.pack(id, 6)
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off + 5, quant_weight, 5, @audio_decode.speex_cdbk_nb_high1, 0, 64,
    5,
  )
  bits.pack(id, 6)
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(
      qlsp[qlsp_off + i].to_double() * 0.0019531,
    )
  }
  for i in 0..<order {
    qlsp[qlsp_off + i] = lsp[lsp_off + i] - qlsp[qlsp_off + i]
  }
}

///|
/// `lsp_quant_high`.
fn speex_enc_lsp_quant_high(
  lsp : FixedArray[Float],
  lsp_off : Int32,
  qlsp : FixedArray[Float],
  qlsp_off : Int32,
  order : Int32,
  bits : SpeexEncBits,
) -> Unit {
  let quant_weight : FixedArray[Float] = FixedArray::make(10, 0.0)
  for i in 0..<order {
    qlsp[qlsp_off + i] = lsp[lsp_off + i]
  }
  speex_enc_compute_quant_weights(qlsp, quant_weight, order)
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(
      qlsp[qlsp_off + i].to_double() - speex_enc_lsp_linear_high(i).to_double(),
    )
  }
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(256.0 * qlsp[qlsp_off + i].to_double())
  }
  let mut id = speex_enc_lsp_quant(
    qlsp, qlsp_off, @audio_decode.speex_high_lsp_cdbk, 0, 64, order,
  )
  bits.pack(id, 6)
  for i in 0..<order {
    qlsp[qlsp_off + i] = qlsp[qlsp_off + i] * 2.0
  }
  id = speex_enc_lsp_weight_quant(
    qlsp, qlsp_off, quant_weight, 0, @audio_decode.speex_high_lsp_cdbk2, 0, 64,
    order,
  )
  bits.pack(id, 6)
  for i in 0..<order {
    qlsp[qlsp_off + i] = Float::from_double(
      qlsp[qlsp_off + i].to_double() * 0.0019531,
    )
  }
  for i in 0..<order {
    qlsp[qlsp_off + i] = lsp[lsp_off + i] - qlsp[qlsp_off + i]
  }
}