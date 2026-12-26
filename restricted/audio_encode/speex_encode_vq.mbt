// Ported from libspeex 1.2.1: vq.c (floating-point build).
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
// Speex 1.2.1 encoder scalar/VQ quantization helpers (vq.c, floating-point build).
///|
/// `scal_quant`: find the first boundary the value is below.
fn speex_enc_scal_quant(
  input : Float,
  boundary : FixedArray[Float],
  b_off : Int32,
  entries : Int32,
) -> Int32 {
  let mut i = 0
  while i < entries - 1 && input > boundary[b_off + i] {
    i += 1
  }
  i
}

///|
/// `vq_nbest`: keep the `n` best (lowest `0.5*E[i] - in.codebook[i]`) vectors.
fn speex_enc_vq_nbest(
  input : FixedArray[Float],
  in_off : Int32,
  codebook : FixedArray[Float],
  cb_off : Int32,
  len : Int32,
  entries : Int32,
  energy : FixedArray[Float],
  e_off : Int32,
  n : Int32,
  nbest : FixedArray[Int32],
  nb_off : Int32,
  best_dist : FixedArray[Float],
  bd_off : Int32,
) -> Unit {
  let mut used = 0
  for i in 0..<entries {
    let mut dist : Float = 0.0
    let base = cb_off + i * len
    for j in 0..<len {
      dist = dist + input[in_off + j] * codebook[base + j]
    }
    dist = 0.5 * energy[e_off + i] - dist
    if i < n || dist < best_dist[bd_off + n - 1] {
      let mut k = n - 1
      while k >= 1 && (k > used || dist < best_dist[bd_off + k - 1]) {
        best_dist[bd_off + k] = best_dist[bd_off + k - 1]
        nbest[nb_off + k] = nbest[nb_off + k - 1]
        k -= 1
      }
      best_dist[bd_off + k] = dist
      nbest[nb_off + k] = i
      used += 1
    }
  }
}

///|
/// `vq_nbest_sign`: like `vq_nbest` but allows negated codebook entries
/// (the sign is encoded by adding `entries` to the index).
fn speex_enc_vq_nbest_sign(
  input : FixedArray[Float],
  in_off : Int32,
  codebook : FixedArray[Float],
  cb_off : Int32,
  len : Int32,
  entries : Int32,
  energy : FixedArray[Float],
  e_off : Int32,
  n : Int32,
  nbest : FixedArray[Int32],
  nb_off : Int32,
  best_dist : FixedArray[Float],
  bd_off : Int32,
) -> Unit {
  let mut used = 0
  for i in 0..<entries {
    let mut dist : Float = 0.0
    let base = cb_off + i * len
    for j in 0..<len {
      dist = dist + input[in_off + j] * codebook[base + j]
    }
    let mut sign = false
    if dist > 0.0 {
      dist = -dist
    } else {
      sign = true
    }
    dist = dist + 0.5 * energy[e_off + i]
    if i < n || dist < best_dist[bd_off + n - 1] {
      let mut k = n - 1
      while k >= 1 && (k > used || dist < best_dist[bd_off + k - 1]) {
        best_dist[bd_off + k] = best_dist[bd_off + k - 1]
        nbest[nb_off + k] = nbest[nb_off + k - 1]
        k -= 1
      }
      best_dist[bd_off + k] = dist
      nbest[nb_off + k] = if sign { i + entries } else { i }
      used += 1
    }
  }
}