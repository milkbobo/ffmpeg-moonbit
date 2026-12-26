// Ported from libspeex 1.2.1: cb_search.c (floating-point build).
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
// Speex 1.2.1 encoder: innovation codebook search (split VQ, noise codebook)
// Ported from libspeex cb_search.c (floating-point build semantics).
///|
/// Forward declaration host for `SpeexEncBits` used by the search functions.
fn speex_enc_split_cb_search_shape_sign_N1(
  target : FixedArray[Float],
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  params : SpeexEncSplitParam,
  p : Int32,
  nsf : Int32,
  exc : FixedArray[Float],
  r : FixedArray[Float],
  bits : SpeexEncBits,
  update_target : Bool,
) -> Unit {
  let subvect_size = params.subvect_size
  let nb_subvect = params.nb_subvect
  let shape_cb_size = 1 << params.shape_bits
  let shape_cb = params.shape_cb
  let have_sign = params.have_sign
  let resp : FixedArray[Float] = FixedArray::make(
    shape_cb_size * subvect_size,
    0.0,
  )
  let e_arr : FixedArray[Float] = FixedArray::make(shape_cb_size, 0.0)
  let t : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let e : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  for i in 0..<nsf {
    t[i] = target[i]
  }
  speex_enc_compute_weighted_codebook(
    shape_cb, r, 0, resp, e_arr, shape_cb_size, subvect_size,
  )
  let best_index : FixedArray[Int32] = FixedArray::make(1, 0)
  let best_dist : FixedArray[Float] = FixedArray::make(1, 0.0)
  for i in 0..<nb_subvect {
    let x_off = subvect_size * i
    if have_sign {
      speex_enc_vq_nbest_sign(
        t, x_off, resp, 0, subvect_size, shape_cb_size, e_arr, 0, 1,
        best_index, 0, best_dist, 0,
      )
    } else {
      speex_enc_vq_nbest(
        t, x_off, resp, 0, subvect_size, shape_cb_size, e_arr, 0, 1,
        best_index, 0, best_dist, 0,
      )
    }
    let bi = best_index[0]
    bits.pack(bi, params.shape_bits + (if have_sign { 1 } else { 0 }))
    let mut rind = bi
    let mut sign : Float = 1.0
    if rind >= shape_cb_size {
      sign = -1.0
      rind -= shape_cb_size
    }
    let res_off = rind * subvect_size
    if sign > 0.0 {
      for m in 0..<subvect_size {
        t[x_off + m] = t[x_off + m] - resp[res_off + m]
      }
    } else {
      for m in 0..<subvect_size {
        t[x_off + m] = t[x_off + m] + resp[res_off + m]
      }
    }
    for j in 0..<subvect_size {
      e[x_off + j] = Float::from_double(
        sign.to_double() * 0.03125 * shape_cb[res_off + j].to_double(),
      )
    }
    for m in 0..<subvect_size {
      let q = subvect_size - m
      let g : Float = Float::from_double(
        sign.to_double() * 0.03125 * shape_cb[res_off + m].to_double(),
      )
      let len = nsf - subvect_size * (i + 1)
      speex_enc_target_update(t, subvect_size * (i + 1), g, r, q, len)
    }
  }
  for j in 0..<nsf {
    exc[j] = exc[j] + e[j]
  }
  if update_target {
    let r2 : FixedArray[Float] = FixedArray::make(nsf, 0.0)
    for j in 0..<nsf {
      r2[j] = e[j]
    }
    speex_enc_syn_percep_zero16(r2, 0, ak, awk1, awk2, r2, 0, nsf, p)
    for j in 0..<nsf {
      target[j] = target[j] - r2[j]
    }
  }
}

///|
/// `split_cb_search_shape_sign`.
fn speex_enc_split_cb_search_shape_sign(
  target : FixedArray[Float],
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  params : SpeexEncSplitParam,
  p : Int32,
  nsf : Int32,
  exc : FixedArray[Float],
  r : FixedArray[Float],
  bits : SpeexEncBits,
  complexity : Int32,
  update_target : Bool,
) -> Unit {
  let mut n = complexity
  if n > 10 {
    n = 10
  }
  n = 2 * n / 3
  if n < 1 {
    n = 1
  }
  if n == 1 {
    speex_enc_split_cb_search_shape_sign_N1(
      target, ak, awk1, awk2, params, p, nsf, exc, r, bits, update_target,
    )
    return
  }
  let subvect_size = params.subvect_size
  let nb_subvect = params.nb_subvect
  let shape_cb_size = 1 << params.shape_bits
  let shape_cb = params.shape_cb
  let have_sign = params.have_sign
  let resp : FixedArray[Float] = FixedArray::make(
    shape_cb_size * subvect_size,
    0.0,
  )
  let e_arr : FixedArray[Float] = FixedArray::make(shape_cb_size, 0.0)
  let t : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let e : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let ind : FixedArray[Int32] = FixedArray::make(nb_subvect, 0)
  let ot : FixedArray[FixedArray[Float]] = FixedArray::make(
    n,
    FixedArray::make(0, 0.0),
  )
  let nt : FixedArray[FixedArray[Float]] = FixedArray::make(
    n,
    FixedArray::make(0, 0.0),
  )
  for j in 0..<n {
    ot[j] = FixedArray::make(nsf, 0.0)
    nt[j] = FixedArray::make(nsf, 0.0)
  }
  let best_index : FixedArray[Int32] = FixedArray::make(n, 0)
  let best_dist : FixedArray[Float] = FixedArray::make(n, 0.0)
  let best_nind : FixedArray[Int32] = FixedArray::make(n, 0)
  let best_ntarget : FixedArray[Int32] = FixedArray::make(n, 0)
  let ndist : FixedArray[Float] = FixedArray::make(n, 0.0)
  let odist : FixedArray[Float] = FixedArray::make(n, 0.0)
  let nind : FixedArray[FixedArray[Int32]] = FixedArray::make(
    n,
    FixedArray::make(0, 0),
  )
  let oind : FixedArray[FixedArray[Int32]] = FixedArray::make(
    n,
    FixedArray::make(0, 0),
  )
  for j in 0..<n {
    nind[j] = FixedArray::make(nb_subvect, 0)
    oind[j] = FixedArray::make(nb_subvect, 0)
  }
  for i in 0..<nsf {
    t[i] = target[i]
  }
  for j in 0..<n {
    for m in 0..<nsf {
      ot[j][m] = t[m]
    }
    odist[j] = 0.0
  }
  speex_enc_compute_weighted_codebook(
    shape_cb, r, 0, resp, e_arr, shape_cb_size, subvect_size,
  )
  let mut ot_cur = ot
  let mut nt_cur = nt
  for i in 0..<nb_subvect {
    for j in 0..<n {
      ndist[j] = 1.0e15
      best_nind[j] = 0
      best_ntarget[j] = 0
    }
    for j in 0..<n {
      let x_off = subvect_size * i
      let x = ot_cur[j]
      let mut tener : Float = 0.0
      for m in 0..<subvect_size {
        tener = tener + x[x_off + m] * x[x_off + m]
      }
      tener = tener * 0.5
      if have_sign {
        speex_enc_vq_nbest_sign(
          x, x_off, resp, 0, subvect_size, shape_cb_size, e_arr, 0, n,
          best_index, 0, best_dist, 0,
        )
      } else {
        speex_enc_vq_nbest(
          x, x_off, resp, 0, subvect_size, shape_cb_size, e_arr, 0, n,
          best_index, 0, best_dist, 0,
        )
      }
      for k in 0..<n {
        let err = odist[j] + best_dist[k] + tener
        if err < ndist[n - 1] {
          for m in 0..<n {
            if err < ndist[m] {
              let mut nn = n - 1
              while nn > m {
                ndist[nn] = ndist[nn - 1]
                best_nind[nn] = best_nind[nn - 1]
                best_ntarget[nn] = best_ntarget[nn - 1]
                nn -= 1
              }
              ndist[m] = err
              best_nind[m] = best_index[k]
              best_ntarget[m] = j
              break
            }
          }
        }
      }
      if i == 0 {
        break
      }
    }
    for j in 0..<n {
      let tail_start = (i + 1) * subvect_size
      for m in tail_start..<nsf {
        nt_cur[j][m] = ot_cur[best_ntarget[j]][m]
      }
      let rind0 = best_nind[j]
      let sign : Float = if rind0 >= shape_cb_size { -1.0 } else { 1.0 }
      let rind = if rind0 >= shape_cb_size {
        rind0 - shape_cb_size
      } else {
        rind0
      }
      for m in 0..<subvect_size {
        let q = subvect_size - m
        let g : Float = Float::from_double(
          sign.to_double() * 0.03125 *
          shape_cb[rind * subvect_size + m].to_double(),
        )
        let len = nsf - subvect_size * (i + 1)
        speex_enc_target_update(nt_cur[j], subvect_size * (i + 1), g, r, q, len)
      }
      for q in 0..<nb_subvect {
        nind[j][q] = oind[best_ntarget[j]][q]
      }
      nind[j][i] = best_nind[j]
    }
    let tmp = ot_cur
    ot_cur = nt_cur
    nt_cur = tmp
    for j in 0..<n {
      for m in 0..<nb_subvect {
        oind[j][m] = nind[j][m]
      }
      odist[j] = ndist[j]
    }
  }
  for i in 0..<nb_subvect {
    ind[i] = nind[0][i]
    bits.pack(ind[i], params.shape_bits + (if have_sign { 1 } else { 0 }))
  }
  for i in 0..<nb_subvect {
    let mut rind = ind[i]
    let mut sign : Float = 1.0
    if rind >= shape_cb_size {
      sign = -1.0
      rind -= shape_cb_size
    }
    for j in 0..<subvect_size {
      e[subvect_size * i + j] = Float::from_double(
        sign.to_double() * 0.03125 *
        shape_cb[rind * subvect_size + j].to_double(),
      )
    }
  }
  for j in 0..<nsf {
    exc[j] = exc[j] + e[j]
  }
  if update_target {
    let r2 : FixedArray[Float] = FixedArray::make(nsf, 0.0)
    for j in 0..<nsf {
      r2[j] = e[j]
    }
    speex_enc_syn_percep_zero16(r2, 0, ak, awk1, awk2, r2, 0, nsf, p)
    for j in 0..<nsf {
      target[j] = target[j] - r2[j]
    }
    ignore(r2)
  }
}

///|
/// `compute_weighted_codebook`: convolved codebook responses and energies.
fn speex_enc_compute_weighted_codebook(
  shape_cb : FixedArray[Float],
  r : FixedArray[Float],
  r_off : Int32,
  resp : FixedArray[Float],
  e_arr : FixedArray[Float],
  shape_cb_size : Int32,
  subvect_size : Int32,
) -> Unit {
  for i in 0..<shape_cb_size {
    let base = i * subvect_size
    e_arr[i] = 0.0
    for j in 0..<subvect_size {
      let mut resj : Float = 0.0
      for k in 0..=j {
        resj = resj + shape_cb[base + k] * r[r_off + j - k]
      }
      let res16 : Float = 0.03125 * resj
      e_arr[i] = e_arr[i] + res16 * res16
      resp[base + j] = res16
    }
  }
}

///|
/// `target_update`: t[n] -= g*r[n].
fn speex_enc_target_update(
  t : FixedArray[Float],
  t_off : Int32,
  g : Float,
  r : FixedArray[Float],
  r_off : Int32,
  len : Int32,
) -> Unit {
  for n in 0..<len {
    t[t_off + n] = t[t_off + n] - g * r[r_off + n]
  }
}

///|
/// `residue_percep_zero16`.
fn speex_enc_residue_percep_zero16(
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
  speex_enc_filter_mem16(xx, xx_off, ak, awk1, y, y_off, n, ord, mem)
  for i in 0..<ord {
    mem[i] = 0.0
  }
  speex_enc_fir_mem16(y, y_off, awk2, y, y_off, n, ord, mem)
}

///|
/// `noise_codebook_quant`.
fn speex_enc_noise_codebook_quant(
  target : FixedArray[Float],
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  p : Int32,
  nsf : Int32,
  exc : FixedArray[Float],
) -> Unit {
  let tmp : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  speex_enc_residue_percep_zero16(target, 0, ak, awk1, awk2, tmp, 0, nsf, p)
  for i in 0..<nsf {
    exc[i] = exc[i] + tmp[i]
  }
  for i in 0..<nsf {
    target[i] = 0.0
  }
}