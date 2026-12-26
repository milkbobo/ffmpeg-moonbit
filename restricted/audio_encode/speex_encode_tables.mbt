// Ported from libspeex 1.2.1: lpc.c, filters.c, quant_lsp.c, lsp.c and related tables.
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
// Speex 1.2.1 encoder tables (floating-point build), ported from `libspeex`.

///|
/// LPC analysis window (`lpc_window`, 200 taps).
let speex_enc_lpc_window : FixedArray[Float] = [
  0.080000, 0.080158, 0.080630, 0.081418,
  0.082520, 0.083935, 0.085663, 0.087703,
  0.090052, 0.092710, 0.095674, 0.098943,
  0.102514, 0.106385, 0.110553, 0.115015,
  0.119769, 0.124811, 0.130137, 0.135744,
  0.141628, 0.147786, 0.154212, 0.160902,
  0.167852, 0.175057, 0.182513, 0.190213,
  0.198153, 0.206328, 0.214731, 0.223357,
  0.232200, 0.241254, 0.250513, 0.259970,
  0.269619, 0.279453, 0.289466, 0.299651,
  0.310000, 0.320507, 0.331164, 0.341965,
  0.352901, 0.363966, 0.375151, 0.386449,
  0.397852, 0.409353, 0.420943, 0.432615,
  0.444361, 0.456172, 0.468040, 0.479958,
  0.491917, 0.503909, 0.515925, 0.527959,
  0.540000, 0.552041, 0.564075, 0.576091,
  0.588083, 0.600042, 0.611960, 0.623828,
  0.635639, 0.647385, 0.659057, 0.670647,
  0.682148, 0.693551, 0.704849, 0.716034,
  0.727099, 0.738035, 0.748836, 0.759493,
  0.770000, 0.780349, 0.790534, 0.800547,
  0.810381, 0.820030, 0.829487, 0.838746,
  0.847800, 0.856643, 0.865269, 0.873672,
  0.881847, 0.889787, 0.897487, 0.904943,
  0.912148, 0.919098, 0.925788, 0.932214,
  0.938372, 0.944256, 0.949863, 0.955189,
  0.960231, 0.964985, 0.969447, 0.973615,
  0.977486, 0.981057, 0.984326, 0.987290,
  0.989948, 0.992297, 0.994337, 0.996065,
  0.997480, 0.998582, 0.999370, 0.999842,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 0.998640,
  0.994566, 0.987787, 0.978324, 0.966203,
  0.951458, 0.934131, 0.914270, 0.891931,
  0.867179, 0.840084, 0.810723, 0.779182,
  0.745551, 0.709930, 0.672424, 0.633148,
  0.592223, 0.549781, 0.505964, 0.460932,
  0.414863, 0.367968, 0.320511, 0.272858,
  0.225569, 0.179655, 0.137254, 0.103524,
]

///|
/// Lag window applied to autocorrelation values (`lag_window`).
let speex_enc_lag_window : FixedArray[Float] = [
  1.00000, 0.99716, 0.98869, 0.97474,
  0.95554, 0.93140, 0.90273, 0.86998,
  0.83367, 0.79434, 0.75258,
]

///|
/// Spectral folding gain quantization boundaries (32 entries).
let speex_enc_fold_quant_bound : FixedArray[Float] = [
  0.30498, 0.34559, 0.39161, 0.44375,
  0.50283, 0.56979, 0.64565, 0.73162,
  0.82903, 0.93942, 1.06450, 1.20624,
  1.36685, 1.54884, 1.75506, 1.98875,
  2.25355, 2.55360, 2.89361, 3.27889,
  3.71547, 4.21018, 4.77076, 5.40598,
  6.12577, 6.94141, 7.86565, 8.91295,
  10.09969, 11.44445, 12.96826, 14.69497,
]

///|
/// High-band gain quantization boundaries (16 entries).
let speex_enc_gc_quant_bound : FixedArray[Float] = [
  0.97979, 1.28384, 1.68223, 2.20426,
  2.88829, 3.78458, 4.95900, 6.49787,
  8.51428, 11.15642, 14.61846, 19.15484,
  25.09895, 32.88761, 43.09325, 56.46588,
]

///|
/// Sub-frame excitation gain boundaries, 3-bit (`exc_gain_quant_scal3_bound`).
let speex_enc_exc_gain_quant_scal3_bound : FixedArray[Float] = [
  0.112338, 0.236980, 0.369316, 0.492054,
  0.637471, 0.828874, 1.132784,
]

///|
/// Sub-frame excitation gain codebook, 3-bit (`exc_gain_quant_scal3`).
let speex_enc_exc_gain_quant_scal3 : FixedArray[Float] = [
  0.061130, 0.163546, 0.310413, 0.428220,
  0.555887, 0.719055, 0.938694, 1.326874,
]

///|
/// Sub-frame excitation gain boundary, 1-bit.
let speex_enc_exc_gain_quant_scal1_bound : FixedArray[Float] = [
  0.87798,
]

///|
/// Sub-frame excitation gain codebook, 1-bit.
let speex_enc_exc_gain_quant_scal1 : FixedArray[Float] = [
  0.70469, 1.05127,
]

