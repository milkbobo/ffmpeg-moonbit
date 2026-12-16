// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_arnndn.c.
// Copyright (c) 2018 Gregor Richards
// Copyright (c) 2017 Mozilla
// Copyright (c) 2005-2009 Xiph.Org Foundation
// Copyright (c) 2007-2008 CSIRO
// Copyright (c) 2008-2011 Octasic Inc.
// Copyright (c) Jean-Marc Valin
// Copyright (c) 2019 Paul B Mahol
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions
// are met:
//
// - Redistributions of source code must retain the above copyright
//   notice, this list of conditions and the following disclaimer.
//
// - Redistributions in binary form must reproduce the above copyright
//   notice, this list of conditions and the following disclaimer in the
//   documentation and/or other materials provided with the distribution.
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

///|
let arnndn_frame_size_shift : Int = 2

///|
let arnndn_frame_size : Int = 120 << 2

///|
let arnndn_window_size : Int = 2 * arnndn_frame_size

///|
let arnndn_freq_size : Int = arnndn_frame_size + 1

///|
let arnndn_pitch_min_period : Int = 60

///|
let arnndn_pitch_max_period : Int = 768

///|
let arnndn_pitch_frame_size : Int = 960

///|
let arnndn_pitch_buf_size : Int = arnndn_pitch_max_period + arnndn_pitch_frame_size

///|
let arnndn_nb_bands : Int = 22

///|
let arnndn_ceps_mem : Int = 8

///|
let arnndn_nb_delta_ceps : Int = 6

///|
let arnndn_nb_features : Int = arnndn_nb_bands + 3 * arnndn_nb_delta_ceps + 2

///|
let arnndn_max_neurons : Int = 128

///|
let arnndn_input_size : Int = 42

///|
let arnndn_pi : Double = 3.14159265358979323846

///|
let arnndn_eband5ms : ReadOnlyArray[Int] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 20, 24, 28, 34, 40, 48, 60, 78,
  100,
]

///|
let arnndn_second_check : ReadOnlyArray[Int] = [
  0, 0, 3, 2, 3, 2, 5, 2, 3, 2, 3, 2, 5, 2, 3, 2,
]

///|
let arnndn_activation_tanh : Int = 0

///|
let arnndn_activation_sigmoid : Int = 1

///|
let arnndn_activation_relu : Int = 2

///|
priv struct ArnndnDense {
  input_weights : Array[Float]
  bias : Array[Float]
  nb_inputs : Int
  nb_neurons : Int
  activation : Int
}

///|
priv struct ArnndnGru {
  input_weights : Array[Float]
  recurrent_weights : Array[Float]
  bias : Array[Float]
  nb_inputs : Int
  nb_neurons : Int
  activation : Int
}

///|
priv struct ArnndnModel {
  input_dense_size : Int
  input_dense : ArnndnDense
  vad_gru_size : Int
  vad_gru : ArnndnGru
  noise_gru_size : Int
  noise_gru : ArnndnGru
  denoise_gru : ArnndnGru
  denoise_output : ArnndnDense
  vad_output : ArnndnDense
}

///|
#derive(Debug)
suberror ArnndnParseError {
  ArnndnBadModel(String)
}

///|
priv struct ArnndnParser {
  text : String
  mut pos : Int
}

///|
fn arnndn_is_space(ch : Int) -> Bool {
  ch == 32 || (ch >= 9 && ch <= 13)
}

///|
fn ArnndnParser::skip_ws(self : ArnndnParser) -> Unit {
  let len = self.text.length()
  while self.pos < len &&
    arnndn_is_space(self.text[self.pos].to_int()) {
    self.pos += 1
  }
}

///|
fn ArnndnParser::skip_line(self : ArnndnParser) -> Unit {
  let len = self.text.length()
  while self.pos < len && self.text[self.pos] != '\n' {
    self.pos += 1
  }
  if self.pos < len {
    self.pos += 1
  }
}

///|
fn ArnndnParser::read_int(self : ArnndnParser) -> Int? {
  self.skip_ws()
  let len = self.text.length()
  if self.pos >= len {
    return None
  }
  let mut sign = 1
  if self.text[self.pos] == '-' || self.text[self.pos] == '+' {
    if self.text[self.pos] == '-' {
      sign = -1
    }
    self.pos += 1
  }
  let start = self.pos
  let mut value = 0
  while self.pos < len &&
    self.text[self.pos] >= '0' &&
    self.text[self.pos] <= '9' {
    value = value * 10 + (self.text[self.pos].to_int() - '0'.to_int())
    self.pos += 1
  }
  if self.pos == start {
    return None
  }
  Some(sign * value)
}

///|
fn ArnndnParser::need_int(self : ArnndnParser) -> Int raise ArnndnParseError {
  match self.read_int() {
    Some(value) => value
    None => raise ArnndnBadModel("unexpected end of model file")
  }
}

///|
fn ArnndnParser::need_value(self : ArnndnParser) -> Int raise ArnndnParseError {
  let value = self.need_int()
  if value < 0 || value > 128 {
    raise ArnndnBadModel("layer dimension or activation is out of range")
  }
  value
}

///|
fn ArnndnParser::need_activation(
  self : ArnndnParser,
) -> Int raise ArnndnParseError {
  let value = self.need_value()
  match value {
    1 => arnndn_activation_sigmoid
    2 => arnndn_activation_relu
    _ => arnndn_activation_tanh
  }
}

///|
fn ArnndnParser::need_float(
  self : ArnndnParser,
) -> Float raise ArnndnParseError {
  let value = self.need_int()
  Float::from_int(value)
}

///|
fn arnndn_align4(value : Int) -> Int {
  ((value + 3) / 4) * 4
}

///|
fn arnndn_read_dense(
  parser : ArnndnParser,
) -> ArnndnDense raise ArnndnParseError {
  let nb_inputs = parser.need_value()
  let nb_neurons = parser.need_value()
  let activation = parser.need_activation()
  parser.skip_line()
  let weight_count = nb_inputs * nb_neurons
  let input_weights : Array[Float] = Array::make(weight_count, 0.0)
  for i in 0..<weight_count {
    input_weights[i] = parser.need_float()
  }
  parser.skip_line()
  let bias : Array[Float] = Array::make(nb_neurons, 0.0)
  for i in 0..<nb_neurons {
    bias[i] = parser.need_float()
  }
  parser.skip_line()
  {
    input_weights,
    bias,
    nb_inputs,
    nb_neurons,
    activation,
  }
}

///|
fn arnndn_read_gru(
  parser : ArnndnParser,
) -> ArnndnGru raise ArnndnParseError {
  let nb_inputs = parser.need_value()
  let nb_neurons = parser.need_value()
  let activation = parser.need_activation()
  parser.skip_line()
  let am = arnndn_align4(nb_inputs)
  let an = arnndn_align4(nb_neurons)
  let input_weights : Array[Float] = Array::make(3 * am * an, 0.0)
  for k in 0..<nb_inputs {
    for gate in 0..<3 {
      for j in 0..<nb_neurons {
        let value = parser.need_float()
        input_weights[j * 3 * am + gate * am + k] = value
      }
    }
  }
  parser.skip_line()
  let recurrent_weights : Array[Float] = Array::make(3 * an * an, 0.0)
  for k in 0..<nb_neurons {
    for gate in 0..<3 {
      for j in 0..<nb_neurons {
        let value = parser.need_float()
        recurrent_weights[j * 3 * an + gate * an + k] = value
      }
    }
  }
  parser.skip_line()
  let bias : Array[Float] = Array::make(nb_neurons * 3, 0.0)
  for i in 0..<(nb_neurons * 3) {
    bias[i] = parser.need_float()
  }
  parser.skip_line()
  {
    input_weights,
    recurrent_weights,
    bias,
    nb_inputs,
    nb_neurons,
    activation,
  }
}

///|
fn arnndn_parse_model(
  model_text : String,
) -> ArnndnModel raise ArnndnParseError {
  let header = "rnnoise-nu model file version "
  if !model_text.has_prefix(header) {
    raise ArnndnBadModel("bad model file header")
  }
  let parser : ArnndnParser = { text: model_text, pos: header.length() }
  let version = parser.need_int()
  if version != 1 {
    raise ArnndnBadModel("unsupported model file version")
  }
  parser.skip_ws()
  let input_dense = arnndn_read_dense(parser)
  let vad_gru = arnndn_read_gru(parser)
  let noise_gru = arnndn_read_gru(parser)
  let denoise_gru = arnndn_read_gru(parser)
  let denoise_output = arnndn_read_dense(parser)
  let vad_output = arnndn_read_dense(parser)
  if vad_output.nb_neurons != 1 {
    raise ArnndnBadModel("vad output layer must have one neuron")
  }
  {
    input_dense_size: input_dense.nb_neurons,
    input_dense,
    vad_gru_size: vad_gru.nb_neurons,
    vad_gru,
    noise_gru_size: noise_gru.nb_neurons,
    noise_gru,
    denoise_gru,
    denoise_output,
    vad_output,
  }
}

///|
priv struct ArnndnTables {
  window : Array[Float]
  dct_table : Array[Array[Float]]
  tw64_re : Array[Float]
  tw64_im : Array[Float]
  tw15_re : Array[Float]
  tw15_im : Array[Float]
  tw960_re : Array[Float]
  tw960_im : Array[Float]
  bitrev : Array[Int]
  fft_re : Array[Float]
  fft_im : Array[Float]
  sub_re : Array[Float]
  sub_im : Array[Float]
  y_re : Array[Float]
  y_im : Array[Float]
}

///|
fn arnndn_sqrtf(value : Float) -> Float {
  Float::from_double(value.to_double().sqrt())
}

///|
fn arnndn_twiddle(index : Int, modulus : Int) -> (Float, Float) {
  let angle = -2.0 * arnndn_pi * index.to_double() / modulus.to_double()
  (
    Float::from_double(@libavutil.av_cos(angle)),
    Float::from_double(@libavutil.av_sin(angle)),
  )
}

///|
fn arnndn_tables_new() -> ArnndnTables {
  let window : Array[Float] = Array::make(arnndn_window_size, 0.0)
  for i in 0..<arnndn_frame_size {
    let t = (i.to_double() + 0.5) / arnndn_frame_size.to_double()
    let inner = @libavutil.av_sin(0.5 * arnndn_pi * t)
    let outer = @libavutil
      .av_sin((0.5 * arnndn_pi * inner) * inner)
    let value = Float::from_double(outer)
    window[i] = value
    window[arnndn_window_size - 1 - i] = value
  }
  let dct_table : Array[Array[Float]] = Array::makei(
    arnndn_align4(arnndn_nb_bands),
    _ => Array::make(arnndn_align4(arnndn_nb_bands), 0.0),
  )
  let sqrt_half = arnndn_sqrtf(Float::from_double(0.5))
  for i in 0..<arnndn_nb_bands {
    for j in 0..<arnndn_nb_bands {
      let base = (Float::from_int(i) + Float::from_double(0.5)) *
        Float::from_int(j)
      let arg = Float::from_double(
        base.to_double() * arnndn_pi /
        Float::from_int(arnndn_nb_bands).to_double(),
      )
      let value = @libavutil.av_cosf(arg)
      dct_table[j][i] = if j == 0 { value * sqrt_half } else { value }
    }
  }
  let tw64_re : Array[Float] = Array::make(32, 0.0)
  let tw64_im : Array[Float] = Array::make(32, 0.0)
  for k in 0..<32 {
    let (re, im) = arnndn_twiddle(k, 64)
    tw64_re[k] = re
    tw64_im[k] = im
  }
  let tw15_re : Array[Float] = Array::make(225, 0.0)
  let tw15_im : Array[Float] = Array::make(225, 0.0)
  for n in 0..<15 {
    for k in 0..<15 {
      let (re, im) = arnndn_twiddle(n * k, 15)
      tw15_re[n * 15 + k] = re
      tw15_im[n * 15 + k] = im
    }
  }
  let tw960_re : Array[Float] = Array::make(960, 0.0)
  let tw960_im : Array[Float] = Array::make(960, 0.0)
  for n1 in 0..<15 {
    for k2 in 0..<64 {
      let (re, im) = arnndn_twiddle(n1 * k2, 960)
      tw960_re[n1 * 64 + k2] = re
      tw960_im[n1 * 64 + k2] = im
    }
  }
  let bitrev : Array[Int] = Array::make(64, 0)
  for i in 0..<64 {
    let mut value = 0
    for bit in 0..<6 {
      value = (value << 1) | ((i >> bit) & 1)
    }
    bitrev[i] = value
  }
  {
    window,
    dct_table,
    tw64_re,
    tw64_im,
    tw15_re,
    tw15_im,
    tw960_re,
    tw960_im,
    bitrev,
    fft_re: Array::make(arnndn_window_size, 0.0),
    fft_im: Array::make(arnndn_window_size, 0.0),
    sub_re: Array::make(64, 0.0),
    sub_im: Array::make(64, 0.0),
    y_re: Array::make(arnndn_window_size, 0.0),
    y_im: Array::make(arnndn_window_size, 0.0),
  }
}

///|
fn arnndn_fft64(
  re : Array[Float],
  im : Array[Float],
  tables : ArnndnTables,
) -> Unit {
  for i in 0..<64 {
    let j = tables.bitrev[i]
    if i < j {
      let tr = re[i]
      re[i] = re[j]
      re[j] = tr
      let ti = im[i]
      im[i] = im[j]
      im[j] = ti
    }
  }
  let mut length = 2
  while length <= 64 {
    let half = length / 2
    let step = 64 / length
    let mut start = 0
    while start < 64 {
      for j in 0..<half {
        let tw_idx = j * step
        let wr = tables.tw64_re[tw_idx]
        let wi = tables.tw64_im[tw_idx]
        let i1 = start + j
        let i2 = i1 + half
        let xr = re[i2]
        let xi = im[i2]
        let vr = xr * wr - xi * wi
        let vi = xr * wi + xi * wr
        let ur = re[i1]
        let ui = im[i1]
        re[i1] = ur + vr
        im[i1] = ui + vi
        re[i2] = ur - vr
        im[i2] = ui - vi
      }
      start += length
    }
    length *= 2
  }
}

///|
/// The unnormalized 960-point complex FFT used by arnndn. 960 = 15 * 64;
/// each column is a radix-2 64-point FFT and each row a 15-point DFT,
/// followed by the 960-point twiddles.
fn arnndn_fft960(tables : ArnndnTables, inverse : Bool) -> Unit {
  if inverse {
    for i in 0..<arnndn_window_size {
      tables.fft_im[i] = -tables.fft_im[i]
    }
  }
  for n1 in 0..<15 {
    for n2 in 0..<64 {
      let index = n1 + 15 * n2
      tables.sub_re[n2] = tables.fft_re[index]
      tables.sub_im[n2] = tables.fft_im[index]
    }
    arnndn_fft64(tables.sub_re, tables.sub_im, tables)
    for k2 in 0..<64 {
      tables.y_re[n1 * 64 + k2] = tables.sub_re[k2]
      tables.y_im[n1 * 64 + k2] = tables.sub_im[k2]
    }
  }
  for k2 in 0..<64 {
    for n1 in 0..<15 {
      let yr = tables.y_re[n1 * 64 + k2]
      let yi = tables.y_im[n1 * 64 + k2]
      let wr = tables.tw960_re[n1 * 64 + k2]
      let wi = tables.tw960_im[n1 * 64 + k2]
      let br = yr * wr - yi * wi
      let bi = yr * wi + yi * wr
      tables.sub_re[n1] = br
      tables.sub_im[n1] = bi
    }
    for k1 in 0..<15 {
      let mut sum_re : Float = 0.0
      let mut sum_im : Float = 0.0
      for n1 in 0..<15 {
        let br = tables.sub_re[n1]
        let bi = tables.sub_im[n1]
        let wr = tables.tw15_re[n1 * 15 + k1]
        let wi = tables.tw15_im[n1 * 15 + k1]
        let pr = br * wr - bi * wi
        let pi = br * wi + bi * wr
        sum_re = sum_re + pr
        sum_im = sum_im + pi
      }
      tables.fft_re[k2 + 64 * k1] = sum_re
      tables.fft_im[k2 + 64 * k1] = sum_im
    }
  }
  if inverse {
    for i in 0..<arnndn_window_size {
      tables.fft_im[i] = -tables.fft_im[i]
    }
  }
}

///|
fn arnndn_forward_transform(
  tables : ArnndnTables,
  out : Array[Float],
  input : Array[Float],
) -> Unit {
  for i in 0..<arnndn_window_size {
    tables.fft_re[i] = input[i]
    tables.fft_im[i] = 0.0
  }
  arnndn_fft960(tables, false)
  for i in 0..<arnndn_freq_size {
    out[2 * i] = tables.fft_re[i]
    out[2 * i + 1] = tables.fft_im[i]
  }
}

///|
fn arnndn_inverse_transform(
  tables : ArnndnTables,
  out : Array[Float],
  input : Array[Float],
) -> Unit {
  for i in 0..<arnndn_freq_size {
    tables.fft_re[i] = input[2 * i]
    tables.fft_im[i] = input[2 * i + 1]
  }
  for i in arnndn_freq_size..<arnndn_window_size {
    let mirror = arnndn_window_size - i
    tables.fft_re[i] = tables.fft_re[mirror]
    tables.fft_im[i] = -tables.fft_im[mirror]
  }
  arnndn_fft960(tables, true)
  let scale = Float::from_int(arnndn_window_size)
  for i in 0..<arnndn_window_size {
    out[i] = tables.fft_re[i] / scale
  }
}

///|
fn arnndn_round_float(value : Double) -> Double {
  Float::from_double(value).to_double()
}

///|
fn arnndn_fma(a : Float, b : Float, c : Float) -> Float {
  Float::from_double(
    anlms_fma_float(a.to_double(), b.to_double(), c.to_double(), arnndn_round_float),
  )
}

///|
fn arnndn_sp_l16(
  x : Array[Float],
  y : Array[Float],
  xo : Int,
  yo : Int,
  offset : Int,
  end : Int,
  xmm0 : Array[Float],
) -> Float {
  let mut off = offset
  while off < end {
    for j in 0..<4 {
      let product = x[xo + off + j] * y[yo + off + j]
      xmm0[j] = xmm0[j] + product
    }
    off += 4
  }
  let low = xmm0[0] + xmm0[2]
  let high = xmm0[1] + xmm0[3]
  low + high
}

///|
fn arnndn_sp_fma8(
  acc : Array[Float],
  x : Array[Float],
  y : Array[Float],
  xo : Int,
  yo : Int,
  offset : Int,
) -> Unit {
  for j in 0..<8 {
    acc[j] = arnndn_fma(x[xo + offset + j], y[yo + offset + j], acc[j])
  }
}

///|
fn arnndn_sp_fma16(
  acc0 : Array[Float],
  acc1 : Array[Float],
  x : Array[Float],
  y : Array[Float],
  xo : Int,
  yo : Int,
  offset : Int,
) -> Unit {
  for j in 0..<8 {
    acc0[j] = arnndn_fma(x[xo + offset + j], y[yo + offset + j], acc0[j])
    acc1[j] = arnndn_fma(
      x[xo + offset + 8 + j],
      y[yo + offset + 8 + j],
      acc1[j],
    )
  }
}

///|
fn arnndn_sp_add8(a : Array[Float], b : Array[Float]) -> Unit {
  for j in 0..<8 {
    a[j] = a[j] + b[j]
  }
}

///|
fn arnndn_sp_extract(m0 : Array[Float]) -> Array[Float] {
  [
    m0[0] + m0[4],
    m0[1] + m0[5],
    m0[2] + m0[6],
    m0[3] + m0[7],
  ]
}

///|
/// The FMA3 `scalarproduct_float` of the x86-64 reference, including its
/// lane accumulation and horizontal reduction order. All callers pass a
/// multiple of four floats.
fn arnndn_scalarproduct_float(
  x : Array[Float],
  xo : Int,
  y : Array[Float],
  yo : Int,
  len : Int,
) -> Float {
  if len <= 0 {
    return 0.0
  }
  if len % 4 != 0 {
    let mut sum : Float = 0.0
    for i in 0..<len {
      sum = sum + x[xo + i] * y[yo + i]
    }
    return sum
  }
  let m0 : Array[Float] = Array::make(8, 0.0)
  let m1 : Array[Float] = Array::make(8, 0.0)
  let m2 : Array[Float] = Array::make(8, 0.0)
  let m3 : Array[Float] = Array::make(8, 0.0)
  let mut offset = 0
  if len < 8 {
    let xmm0 : Array[Float] = [0.0, 0.0, 0.0, 0.0]
    return arnndn_sp_l16(x, y, xo, yo, 0, len, xmm0)
  }
  if len < 16 {
    let end32 = len & -8
    while offset < end32 {
      arnndn_sp_fma8(m0, x, y, xo, yo, offset)
      offset += 8
    }
    let xmm0 = arnndn_sp_extract(m0)
    let rem = len & 7
    if rem >= 4 {
      return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem & -4), xmm0)
    }
    return (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
  }
  if len < 32 {
    let end64 = len & -16
    while offset < end64 {
      arnndn_sp_fma16(m0, m1, x, y, xo, yo, offset)
      offset += 16
    }
    arnndn_sp_add8(m0, m1)
    let rem = len & 15
    if rem >= 8 {
      let end32 = offset + (rem & -8)
      while offset < end32 {
        arnndn_sp_fma8(m0, x, y, xo, yo, offset)
        offset += 8
      }
      let xmm0 = arnndn_sp_extract(m0)
      let rem2 = len & 7
      if rem2 >= 4 {
        return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem2 & -4), xmm0)
      }
      return (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
    }
    let xmm0 = arnndn_sp_extract(m0)
    if rem >= 4 {
      return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem & -4), xmm0)
    }
    return (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
  }
  let end128 = len & -32
  while offset < end128 {
    for j in 0..<8 {
      m0[j] = arnndn_fma(
        x[xo + offset + j],
        y[yo + offset + j],
        m0[j],
      )
      m1[j] = arnndn_fma(
        x[xo + offset + 8 + j],
        y[yo + offset + 8 + j],
        m1[j],
      )
      m2[j] = arnndn_fma(
        x[xo + offset + 16 + j],
        y[yo + offset + 16 + j],
        m2[j],
      )
      m3[j] = arnndn_fma(
        x[xo + offset + 24 + j],
        y[yo + offset + 24 + j],
        m3[j],
      )
    }
    offset += 32
  }
  arnndn_sp_add8(m0, m2)
  arnndn_sp_add8(m1, m3)
  let rem = len & 31
  if rem >= 16 {
    let end64 = offset + (rem & -16)
    while offset < end64 {
      arnndn_sp_fma16(m0, m1, x, y, xo, yo, offset)
      offset += 16
    }
    arnndn_sp_add8(m0, m1)
    let rem2 = len & 15
    if rem2 >= 8 {
      let end32 = offset + (rem2 & -8)
      while offset < end32 {
        arnndn_sp_fma8(m0, x, y, xo, yo, offset)
        offset += 8
      }
      let xmm0 = arnndn_sp_extract(m0)
      let rem3 = len & 7
      if rem3 >= 4 {
        return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem3 & -4), xmm0)
      }
      return (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
    }
    let xmm0 = arnndn_sp_extract(m0)
    if rem2 >= 4 {
      return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem2 & -4), xmm0)
    }
    return (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
  }
  arnndn_sp_add8(m0, m1)
  if rem >= 8 {
    let end32 = offset + (rem & -8)
    while offset < end32 {
      arnndn_sp_fma8(m0, x, y, xo, yo, offset)
      offset += 8
    }
    let xmm0 = arnndn_sp_extract(m0)
    let rem3 = len & 7
    if rem3 >= 4 {
      return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem3 & -4), xmm0)
    }
    return (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
  }
  let xmm0 = arnndn_sp_extract(m0)
  if rem >= 4 {
    return arnndn_sp_l16(x, y, xo, yo, offset, offset + (rem & -4), xmm0)
  }
  (xmm0[0] + xmm0[2]) + (xmm0[1] + xmm0[3])
}

///|
let arnndn_tansig_table : ReadOnlyArray[Double] = [
  0.000000, 0.039979, 0.079830, 0.119427, 0.158649, 0.197375, 0.235496,
  0.272905, 0.309507, 0.345214, 0.379949, 0.413644, 0.446244, 0.477700,
  0.507977, 0.537050, 0.564900, 0.591519, 0.616909, 0.641077, 0.664037,
  0.685809, 0.706419, 0.725897, 0.744277, 0.761594, 0.777888, 0.793199,
  0.807569, 0.821040, 0.833655, 0.845456, 0.856485, 0.866784, 0.876393,
  0.885352, 0.893698, 0.901468, 0.908698, 0.915420, 0.921669, 0.927473,
  0.932862, 0.937863, 0.942503, 0.946806, 0.950795, 0.954492, 0.957917,
  0.961090, 0.964028, 0.966747, 0.969265, 0.971594, 0.973749, 0.975743,
  0.977587, 0.979293, 0.980869, 0.982327, 0.983675, 0.984921, 0.986072,
  0.987136, 0.988119, 0.989027, 0.989867, 0.990642, 0.991359, 0.992020,
  0.992631, 0.993196, 0.993718, 0.994199, 0.994644, 0.995055, 0.995434,
  0.995784, 0.996108, 0.996407, 0.996682, 0.996937, 0.997172, 0.997389,
  0.997590, 0.997775, 0.997946, 0.998104, 0.998249, 0.998384, 0.998508,
  0.998623, 0.998728, 0.998826, 0.998916, 0.999000, 0.999076, 0.999147,
  0.999213, 0.999273, 0.999329, 0.999381, 0.999428, 0.999472, 0.999513,
  0.999550, 0.999585, 0.999617, 0.999646, 0.999673, 0.999699, 0.999722,
  0.999743, 0.999763, 0.999781, 0.999798, 0.999813, 0.999828, 0.999841,
  0.999853, 0.999865, 0.999875, 0.999885, 0.999893, 0.999902, 0.999909,
  0.999916, 0.999923, 0.999929, 0.999934, 0.999939, 0.999944, 0.999948,
  0.999952, 0.999956, 0.999959, 0.999962, 0.999965, 0.999968, 0.999970,
  0.999973, 0.999975, 0.999977, 0.999978, 0.999980, 0.999982, 0.999983,
  0.999984, 0.999986, 0.999987, 0.999988, 0.999989, 0.999990, 0.999990,
  0.999991, 0.999992, 0.999992, 0.999993, 0.999994, 0.999994, 0.999994,
  0.999995, 0.999995, 0.999996, 0.999996, 0.999996, 0.999997, 0.999997,
  0.999997, 0.999997, 0.999997, 0.999998, 0.999998, 0.999998, 0.999998,
  0.999998, 0.999998, 0.999999, 0.999999, 0.999999, 0.999999, 0.999999,
  0.999999, 0.999999, 0.999999, 0.999999, 0.999999, 0.999999, 0.999999, 0.999999,
  1.000000, 1.000000, 1.000000, 1.000000, 1.000000, 1.000000, 1.000000,
  1.000000, 1.000000, 1.000000, 1.000000,
]

///|
fn arnndn_tansig_approx(value : Float) -> Float {
  let eight = Float::from_double(8.0)
  if !(value < eight) {
    return 1.0
  }
  if !(value > -eight) {
    return -1.0
  }
  if value != value {
    return 0.0
  }
  let mut x = value
  let mut sign : Float = 1.0
  if x < Float::from_double(0.0) {
    x = -x
    sign = -1.0
  }
  let arg = Float::from_double(0.5) + Float::from_int(25) * x
  let i = arg.to_double().floor().to_int()
  x = x - Float::from_double(0.04) * Float::from_int(i)
  let y = Float::from_double(arnndn_tansig_table[i])
  let dy = Float::from_double(1.0) - y * y
  let correction = x * dy * (Float::from_double(1.0) - y * x)
  sign * (y + correction)
}

///|
fn arnndn_sigmoid_approx(value : Float) -> Float {
  Float::from_double(0.5) +
  Float::from_double(0.5) * arnndn_tansig_approx(Float::from_double(0.5) * value)
}

///|
fn arnndn_weights_scale() -> Float {
  Float::from_double(1.0 / 256.0)
}

///|
fn arnndn_compute_dense(
  layer : ArnndnDense,
  output : Array[Float],
  input : Array[Float],
) -> Unit {
  let n = layer.nb_neurons
  let m = layer.nb_inputs
  let stride = n
  for i in 0..<n {
    let mut sum = layer.bias[i]
    for j in 0..<m {
      sum = sum + layer.input_weights[j * stride + i] * input[j]
    }
    output[i] = arnndn_weights_scale() * sum
  }
  match layer.activation {
    a if a == arnndn_activation_sigmoid =>
      for i in 0..<n {
        output[i] = arnndn_sigmoid_approx(output[i])
      }
    a if a == arnndn_activation_tanh =>
      for i in 0..<n {
        output[i] = arnndn_tansig_approx(output[i])
      }
    a if a == arnndn_activation_relu =>
      for i in 0..<n {
        output[i] = arnndn_ffmax(Float::from_double(0.0), output[i])
      }
    _ => ()
  }
}

///|
fn arnndn_compute_gru(
  gru : ArnndnGru,
  state : Array[Float],
  input : Array[Float],
) -> Unit {
  let m = gru.nb_inputs
  let n = gru.nb_neurons
  let an = arnndn_align4(n)
  let am = arnndn_align4(m)
  let stride = 3 * an
  let istride = 3 * am
  let z : Array[Float] = Array::make(n, 0.0)
  let r : Array[Float] = Array::make(n, 0.0)
  let h : Array[Float] = Array::make(n, 0.0)
  let weights_scale = arnndn_weights_scale()
  for i in 0..<n {
    let mut sum = gru.bias[i]
    sum = sum + arnndn_scalarproduct_float(gru.input_weights, i * istride, input, 0, am)
    sum = sum + arnndn_scalarproduct_float(gru.recurrent_weights, i * stride, state, 0, an)
    z[i] = arnndn_sigmoid_approx(weights_scale * sum)
  }
  for i in 0..<n {
    let mut sum = gru.bias[n + i]
    sum = sum +
      arnndn_scalarproduct_float(gru.input_weights, am + i * istride, input, 0, am)
    sum = sum +
      arnndn_scalarproduct_float(gru.recurrent_weights, an + i * stride, state, 0, an)
    r[i] = arnndn_sigmoid_approx(weights_scale * sum)
  }
  for i in 0..<n {
    let mut sum = gru.bias[2 * n + i]
    sum = sum +
      arnndn_scalarproduct_float(gru.input_weights, 2 * am + i * istride, input, 0, am)
    for j in 0..<n {
      sum = sum +
        (gru.recurrent_weights[2 * an + i * stride + j] * state[j]) * r[j]
    }
    let activated = if gru.activation == arnndn_activation_sigmoid {
      arnndn_sigmoid_approx(weights_scale * sum)
    } else if gru.activation == arnndn_activation_tanh {
      arnndn_tansig_approx(weights_scale * sum)
    } else if gru.activation == arnndn_activation_relu {
      arnndn_ffmax(Float::from_double(0.0), weights_scale * sum)
    } else {
      weights_scale * sum
    }
    h[i] = z[i] * state[i] + (Float::from_double(1.0) - z[i]) * activated
  }
  for i in 0..<n {
    state[i] = h[i]
  }
}

///|
fn arnndn_compute_rnn(
  model : ArnndnModel,
  rnn : ArnndnRnnState,
  gains : Array[Float],
  input : Array[Float],
) -> Float {
  let dense_out : Array[Float] = Array::make(arnndn_max_neurons, 0.0)
  let noise_input : Array[Float] = Array::make(
    arnndn_max_neurons * 3,
    0.0,
  )
  let denoise_input : Array[Float] = Array::make(
    arnndn_max_neurons * 3,
    0.0,
  )
  let vad : Array[Float] = Array::make(1, 0.0)
  arnndn_compute_dense(model.input_dense, dense_out, input)
  arnndn_compute_gru(model.vad_gru, rnn.vad_gru_state, dense_out)
  arnndn_compute_dense(model.vad_output, vad, rnn.vad_gru_state)
  let n1 = model.input_dense_size
  let nvad = model.vad_gru_size
  for i in 0..<n1 {
    noise_input[i] = dense_out[i]
  }
  for i in 0..<nvad {
    noise_input[n1 + i] = rnn.vad_gru_state[i]
  }
  for i in 0..<arnndn_input_size {
    noise_input[n1 + nvad + i] = input[i]
  }
  arnndn_compute_gru(model.noise_gru, rnn.noise_gru_state, noise_input)
  let nnoise = model.noise_gru_size
  for i in 0..<nvad {
    denoise_input[i] = rnn.vad_gru_state[i]
  }
  for i in 0..<nnoise {
    denoise_input[nvad + i] = rnn.noise_gru_state[i]
  }
  for i in 0..<arnndn_input_size {
    denoise_input[nvad + nnoise + i] = input[i]
  }
  arnndn_compute_gru(model.denoise_gru, rnn.denoise_gru_state, denoise_input)
  arnndn_compute_dense(model.denoise_output, gains, rnn.denoise_gru_state)
  vad[0]
}

///|
priv struct ArnndnRnnState {
  vad_gru_state : Array[Float]
  noise_gru_state : Array[Float]
  denoise_gru_state : Array[Float]
}

///|
priv struct ArnndnDenoiseState {
  analysis_mem : Array[Float]
  cepstral_mem : Array[Array[Float]]
  mut memid : Int
  synthesis_mem : Array[Float]
  pitch_buf : Array[Float]
  mut last_gain : Float
  mut last_period : Int
  mem_hp_x : Array[Float]
  lastg : Array[Float]
  history : Array[Float]
  rnn : ArnndnRnnState
}

///|
priv struct ArnndnContext {
  model : ArnndnModel
  mix : Float
  tables : ArnndnTables
}

///|
let arnndn_a_hp : ReadOnlyArray[Float] = [
  Float::from_double(-1.99599),
  Float::from_double(0.99600),
]

///|
let arnndn_b_hp : ReadOnlyArray[Float] = [
  Float::from_double(-2.0),
  Float::from_double(1.0),
]

///|
fn arnndn_biquad(
  y : Array[Float],
  mem : Array[Float],
  x : Array[Float],
  b : ReadOnlyArray[Float],
  a : ReadOnlyArray[Float],
  len : Int,
) -> Unit {
  for i in 0..<len {
    let xi = x[i]
    let yi = xi + mem[0]
    mem[0] = mem[1] + (b[0] * xi - a[0] * yi)
    mem[1] = b[1] * xi - a[1] * yi
    y[i] = yi
  }
}

///|
fn arnndn_xcorr_kernel(
  x : Array[Float],
  xo_in : Int,
  y : Array[Float],
  yo_in : Int,
  sum : Array[Float],
  len : Int,
) -> Unit {
  let mut xo = xo_in
  let mut yo = yo_in
  let mut y_0 = y[yo]
  yo += 1
  let mut y_1 = y[yo]
  yo += 1
  let mut y_2 = y[yo]
  yo += 1
  let mut y_3 : Float = 0.0
  let mut j = 0
  while j < len - 3 {
    let mut tmp = x[xo]
    xo += 1
    y_3 = y[yo]
    yo += 1
    sum[0] = sum[0] + tmp * y_0
    sum[1] = sum[1] + tmp * y_1
    sum[2] = sum[2] + tmp * y_2
    sum[3] = sum[3] + tmp * y_3

    tmp = x[xo]
    xo += 1
    y_0 = y[yo]
    yo += 1
    sum[0] = sum[0] + tmp * y_1
    sum[1] = sum[1] + tmp * y_2
    sum[2] = sum[2] + tmp * y_3
    sum[3] = sum[3] + tmp * y_0

    tmp = x[xo]
    xo += 1
    y_1 = y[yo]
    yo += 1
    sum[0] = sum[0] + tmp * y_2
    sum[1] = sum[1] + tmp * y_3
    sum[2] = sum[2] + tmp * y_0
    sum[3] = sum[3] + tmp * y_1

    tmp = x[xo]
    xo += 1
    y_2 = y[yo]
    yo += 1
    sum[0] = sum[0] + tmp * y_3
    sum[1] = sum[1] + tmp * y_0
    sum[2] = sum[2] + tmp * y_1
    sum[3] = sum[3] + tmp * y_2
    j += 4
  }
  let mut cond = j < len
  j += 1
  if cond {
    let tmp = x[xo]
    xo += 1
    y_3 = y[yo]
    yo += 1
    sum[0] = sum[0] + tmp * y_0
    sum[1] = sum[1] + tmp * y_1
    sum[2] = sum[2] + tmp * y_2
    sum[3] = sum[3] + tmp * y_3
  }
  cond = j < len
  j += 1
  if cond {
    let tmp = x[xo]
    xo += 1
    y_0 = y[yo]
    yo += 1
    sum[0] = sum[0] + tmp * y_1
    sum[1] = sum[1] + tmp * y_2
    sum[2] = sum[2] + tmp * y_3
    sum[3] = sum[3] + tmp * y_0
  }
  if j < len {
    let tmp = x[xo]
    y_1 = y[yo]
    sum[0] = sum[0] + tmp * y_2
    sum[1] = sum[1] + tmp * y_3
    sum[2] = sum[2] + tmp * y_0
    sum[3] = sum[3] + tmp * y_1
  }
}

///|
fn arnndn_celt_inner_prod(
  x : Array[Float],
  xo : Int,
  y : Array[Float],
  yo : Int,
  len : Int,
) -> Float {
  let mut xy : Float = 0.0
  for i in 0..<len {
    xy = xy + x[xo + i] * y[yo + i]
  }
  xy
}

///|
fn arnndn_celt_pitch_xcorr(
  x : Array[Float],
  xo : Int,
  y : Array[Float],
  yo : Int,
  xcorr : Array[Float],
  len : Int,
  max_pitch : Int,
) -> Unit {
  let mut i = 0
  while i < max_pitch - 3 {
    let sum : Array[Float] = [0.0, 0.0, 0.0, 0.0]
    arnndn_xcorr_kernel(x, xo, y, yo + i, sum, len)
    xcorr[i] = sum[0]
    xcorr[i + 1] = sum[1]
    xcorr[i + 2] = sum[2]
    xcorr[i + 3] = sum[3]
    i += 4
  }
  while i < max_pitch {
    xcorr[i] = arnndn_celt_inner_prod(x, xo, y, yo + i, len)
    i += 1
  }
}

///|
fn arnndn_celt_autocorr(
  x : Array[Float],
  ac : Array[Float],
  window : Array[Float]?,
  overlap : Int,
  lag : Int,
  n : Int,
) -> Unit {
  let fast_n = n - lag
  let xx : Array[Float] = Array::make(arnndn_pitch_buf_size >> 1, 0.0)
  let xptr = if overlap == 0 {
    x
  } else {
    for i in 0..<n {
      xx[i] = x[i]
    }
    if window is Some(win) {
      for i in 0..<overlap {
        xx[i] = x[i] * win[i]
        xx[n - i - 1] = x[n - i - 1] * win[i]
      }
    }
    xx
  }
  arnndn_celt_pitch_xcorr(xptr, 0, xptr, 0, ac, fast_n, lag + 1)
  for k in 0..=lag {
    let mut d : Float = 0.0
    for i in (k + fast_n)..<n {
      d = d + xptr[i] * xptr[i - k]
    }
    ac[k] = ac[k] + d
  }
}

///|
fn arnndn_celt_lpc(
  lpc : Array[Float],
  ac : Array[Float],
  p : Int,
) -> Unit {
  for i in 0..<p {
    lpc[i] = 0.0
  }
  let mut error = ac[0]
  if ac[0] != 0.0 {
    for i in 0..<p {
      let mut rr : Float = 0.0
      for j in 0..<i {
        rr = rr + lpc[j] * ac[i - j]
      }
      rr = rr + ac[i + 1]
      let r = (-rr) / error
      lpc[i] = r
      for j in 0..<((i + 1) >> 1) {
        let tmp1 = lpc[j]
        let tmp2 = lpc[i - 1 - j]
        lpc[j] = tmp1 + r * tmp2
        lpc[i - 1 - j] = tmp2 + r * tmp1
      }
      error = error - (r * r * error)
      if error < Float::from_double(0.001) * ac[0] {
        break
      }
    }
  }
}

///|
fn arnndn_celt_fir5(
  x : Array[Float],
  num : Array[Float],
  y : Array[Float],
  len : Int,
  mem : Array[Float],
) -> Unit {
  let num0 = num[0]
  let num1 = num[1]
  let num2 = num[2]
  let num3 = num[3]
  let num4 = num[4]
  let mut mem0 = mem[0]
  let mut mem1 = mem[1]
  let mut mem2 = mem[2]
  let mut mem3 = mem[3]
  let mut mem4 = mem[4]
  for i in 0..<len {
    let mut sum = x[i]
    sum = sum + num0 * mem0
    sum = sum + num1 * mem1
    sum = sum + num2 * mem2
    sum = sum + num3 * mem3
    sum = sum + num4 * mem4
    mem4 = mem3
    mem3 = mem2
    mem2 = mem1
    mem1 = mem0
    mem0 = x[i]
    y[i] = sum
  }
  mem[0] = mem0
  mem[1] = mem1
  mem[2] = mem2
  mem[3] = mem3
  mem[4] = mem4
}

///|
fn arnndn_pitch_downsample(
  x : Array[Float],
  x_lp : Array[Float],
  len : Int,
) -> Unit {
  let ac : Array[Float] = Array::make(5, 0.0)
  let lpc : Array[Float] = Array::make(4, 0.0)
  let mem : Array[Float] = Array::make(5, 0.0)
  let lpc2 : Array[Float] = Array::make(5, 0.0)
  let half = Float::from_double(0.5)
  let c1 = Float::from_double(0.8)
  for i in 1..<(len >> 1) {
    x_lp[i] = half *
      (half * (x[2 * i - 1] + x[2 * i + 1]) + x[2 * i])
  }
  x_lp[0] = half * (half * x[1] + x[0])
  arnndn_celt_autocorr(x_lp, ac, None, 0, 4, len >> 1)
  ac[0] = ac[0] * Float::from_double(1.0001)
  for i in 1..=4 {
    let scale = Float::from_double(0.008) * Float::from_int(i)
    ac[i] = ac[i] - (ac[i] * scale) * scale
  }
  arnndn_celt_lpc(lpc, ac, 4)
  let mut tmp : Float = 1.0
  for i in 0..<4 {
    tmp = Float::from_double(0.9) * tmp
    lpc[i] = lpc[i] * tmp
  }
  lpc2[0] = lpc[0] + Float::from_double(0.8)
  lpc2[1] = lpc[1] + c1 * lpc[0]
  lpc2[2] = lpc[1] * c1 + lpc[2]
  lpc2[3] = lpc[3] + c1 * lpc[2]
  lpc2[4] = c1 * lpc[3]
  arnndn_celt_fir5(x_lp, lpc2, x_lp, len >> 1, mem)
}

///|
fn arnndn_dual_inner_prod(
  x : Array[Float],
  xo : Int,
  y01 : Array[Float],
  y01o : Int,
  y02 : Array[Float],
  y02o : Int,
  len : Int,
) -> (Float, Float) {
  let mut xy01 : Float = 0.0
  let mut xy02 : Float = 0.0
  for i in 0..<len {
    xy01 = xy01 + x[xo + i] * y01[y01o + i]
    xy02 = xy02 + x[xo + i] * y02[y02o + i]
  }
  (xy01, xy02)
}

///|
fn arnndn_compute_pitch_gain(xy : Float, xx : Float, yy : Float) -> Float {
  xy / arnndn_sqrtf(Float::from_double(1.0) + xx * yy)
}

///|
fn arnndn_ffmax(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn arnndn_remove_doubling(
  x : Array[Float],
  maxperiod_in : Int,
  minperiod_in : Int,
  n_in : Int,
  t0_in : Int,
  prev_period_in : Int,
  prev_gain : Float,
) -> (Float, Int) {
  let minperiod0 = minperiod_in
  let maxperiod = maxperiod_in / 2
  let minperiod = minperiod_in / 2
  let mut t0 = t0_in / 2
  let prev_period = prev_period_in / 2
  let n = n_in / 2
  let base = maxperiod
  if t0 >= maxperiod {
    t0 = maxperiod - 1
  }
  let mut best_t = t0
  let yy_lookup : Array[Float] = Array::make(maxperiod + 1, 0.0)
  let (xx, xy_initial) = arnndn_dual_inner_prod(
    x,
    base,
    x,
    base,
    x,
    base - t0,
    n,
  )
  let mut xy = xy_initial
  yy_lookup[0] = xx
  let mut yy = xx
  for i in 1..=maxperiod {
    yy = yy + x[base - i] * x[base - i] -
      x[base + n - i] * x[base + n - i]
    yy_lookup[i] = if Float::from_double(0.0) > yy {
      Float::from_double(0.0)
    } else {
      yy
    }
  }
  yy = yy_lookup[t0]
  let mut best_xy = xy
  let mut best_yy = yy
  let g0 = arnndn_compute_pitch_gain(xy, xx, yy)
  let mut g = g0
  for k in 2..=15 {
    let t1 = (2 * t0 + k) / (2 * k)
    if t1 < minperiod {
      break
    }
    let t1b = if k == 2 {
      if t1 + t0 > maxperiod {
        t0
      } else {
        t1 + t0
      }
    } else {
      (2 * arnndn_second_check[k] * t0 + k) / (2 * k)
    }
    let (xy1, xy2) = arnndn_dual_inner_prod(
      x,
      base,
      x,
      base - t1,
      x,
      base - t1b,
      n,
    )
    xy = Float::from_double(0.5) * (xy1 + xy2)
    yy = Float::from_double(0.5) * (yy_lookup[t1] + yy_lookup[t1b])
    let g1 = arnndn_compute_pitch_gain(xy, xx, yy)
    let diff = if t1 > prev_period {
      t1 - prev_period
    } else {
      prev_period - t1
    }
    let cont = if diff <= 1 {
      prev_gain
    } else if diff <= 2 && 5 * k * k < t0 {
      prev_gain * Float::from_double(0.5)
    } else {
      Float::from_double(0.0)
    }
    let mut thresh = arnndn_ffmax(
      Float::from_double(0.3),
      Float::from_double(0.7) * g0 - cont,
    )
    if t1 < 3 * minperiod {
      thresh = arnndn_ffmax(
        Float::from_double(0.4),
        Float::from_double(0.85) * g0 - cont,
      )
    } else if t1 < 2 * minperiod {
      thresh = arnndn_ffmax(
        Float::from_double(0.5),
        Float::from_double(0.9) * g0 - cont,
      )
    }
    if g1 > thresh {
      best_xy = xy
      best_yy = yy
      best_t = t1
      g = g1
    }
  }
  if best_xy < Float::from_double(0.0) {
    best_xy = Float::from_double(0.0)
  }
  let pg = if best_yy <= best_xy {
    Float::from_double(1.0)
  } else {
    best_xy / (best_yy + Float::from_double(1.0))
  }
  let xcorr : Array[Float] = Array::make(3, 0.0)
  for k in 0..<3 {
    xcorr[k] = arnndn_celt_inner_prod(
      x,
      base,
      x,
      base - (best_t + k - 1),
      n,
    )
  }
  let offset = if xcorr[2] - xcorr[0] >
    Float::from_double(0.7) * (xcorr[1] - xcorr[0]) {
    1
  } else if xcorr[0] - xcorr[2] >
    Float::from_double(0.7) * (xcorr[1] - xcorr[2]) {
    -1
  } else {
    0
  }
  let result_pg = if pg > g { g } else { pg }
  let mut new_t0 = 2 * best_t + offset
  if new_t0 < minperiod0 {
    new_t0 = minperiod0
  }
  (result_pg, new_t0)
}

///|
fn arnndn_find_best_pitch(
  xcorr : Array[Float],
  y : Array[Float],
  len : Int,
  max_pitch : Int,
  best_pitch : Array[Int],
) -> Unit {
  let best_num : Array[Float] = [-1.0, -1.0]
  let best_den : Array[Float] = [0.0, 0.0]
  let mut syy = Float::from_double(1.0)
  best_pitch[0] = 0
  best_pitch[1] = 1
  for j in 0..<len {
    syy = syy + y[j] * y[j]
  }
  for i in 0..<max_pitch {
    if xcorr[i] > Float::from_double(0.0) {
      let mut xcorr16 = xcorr[i]
      xcorr16 = xcorr16 * Float::from_double(0.000000000001)
      let num = xcorr16 * xcorr16
      if num * best_den[1] > best_num[1] * syy {
        if num * best_den[0] > best_num[0] * syy {
          best_num[1] = best_num[0]
          best_den[1] = best_den[0]
          best_pitch[1] = best_pitch[0]
          best_num[0] = num
          best_den[0] = syy
          best_pitch[0] = i
        } else {
          best_num[1] = num
          best_den[1] = syy
          best_pitch[1] = i
        }
      }
    }
    syy = syy + (y[i + len] * y[i + len] - y[i] * y[i])
    syy = if Float::from_double(1.0) > syy {
      Float::from_double(1.0)
    } else {
      syy
    }
  }
}

///|
fn arnndn_pitch_search(
  x_lp : Array[Float],
  x_offset : Int,
  y : Array[Float],
  len : Int,
  max_pitch : Int,
) -> Int {
  let best_pitch : Array[Int] = [0, 0]
  let x_lp4 : Array[Float] = Array::make(arnndn_window_size, 0.0)
  let y_lp4 : Array[Float] = Array::make(arnndn_window_size, 0.0)
  let xcorr : Array[Float] = Array::make(arnndn_window_size, 0.0)
  let lag = len + max_pitch
  for j in 0..<(len >> 2) {
    x_lp4[j] = x_lp[x_offset + 2 * j]
  }
  for j in 0..<(lag >> 2) {
    y_lp4[j] = y[2 * j]
  }
  arnndn_celt_pitch_xcorr(x_lp4, 0, y_lp4, 0, xcorr, len >> 2, max_pitch >> 2)
  arnndn_find_best_pitch(xcorr, y_lp4, len >> 2, max_pitch >> 2, best_pitch)
  for i in 0..<(max_pitch >> 1) {
    xcorr[i] = 0.0
    let d0 = i - 2 * best_pitch[0]
    let d1 = i - 2 * best_pitch[1]
    let ad0 = if d0 < 0 { -d0 } else { d0 }
    let ad1 = if d1 < 0 { -d1 } else { d1 }
    if ad0 > 2 && ad1 > 2 {
      continue
    }
    let sum = arnndn_celt_inner_prod(x_lp, x_offset, y, i, len >> 1)
    xcorr[i] = if Float::from_double(-1.0) > sum {
      Float::from_double(-1.0)
    } else {
      sum
    }
  }
  arnndn_find_best_pitch(xcorr, y, len >> 1, max_pitch >> 1, best_pitch)
  let offset = if best_pitch[0] > 0 && best_pitch[0] < (max_pitch >> 1) - 1 {
    let a = xcorr[best_pitch[0] - 1]
    let b = xcorr[best_pitch[0]]
    let c = xcorr[best_pitch[0] + 1]
    if c - a > Float::from_double(0.7) * (b - a) {
      1
    } else if a - c > Float::from_double(0.7) * (b - c) {
      -1
    } else {
      0
    }
  } else {
    0
  }
  2 * best_pitch[0] - offset
}

///|
fn arnndn_compute_band_energy(
  band_energy : Array[Float],
  x : Array[Float],
) -> Unit {
  let sum : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let one = Float::from_double(1.0)
  for i in 0..<(arnndn_nb_bands - 1) {
    let band_size = (arnndn_eband5ms[i + 1] - arnndn_eband5ms[i]) <<
      arnndn_frame_size_shift
    for j in 0..<band_size {
      let frac = Float::from_int(j) / Float::from_int(band_size)
      let index = (arnndn_eband5ms[i] << arnndn_frame_size_shift) + j
      let mut tmp = x[2 * index] * x[2 * index]
      tmp = tmp + x[2 * index + 1] * x[2 * index + 1]
      sum[i] = sum[i] + (one - frac) * tmp
      sum[i + 1] = sum[i + 1] + frac * tmp
    }
  }
  sum[0] = sum[0] * Float::from_double(2.0)
  sum[arnndn_nb_bands - 1] = sum[arnndn_nb_bands - 1] *
    Float::from_double(2.0)
  for i in 0..<arnndn_nb_bands {
    band_energy[i] = sum[i]
  }
}

///|
fn arnndn_compute_band_corr(
  band_energy : Array[Float],
  x : Array[Float],
  p : Array[Float],
) -> Unit {
  let sum : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let one = Float::from_double(1.0)
  for i in 0..<(arnndn_nb_bands - 1) {
    let band_size = (arnndn_eband5ms[i + 1] - arnndn_eband5ms[i]) <<
      arnndn_frame_size_shift
    for j in 0..<band_size {
      let frac = Float::from_int(j) / Float::from_int(band_size)
      let index = (arnndn_eband5ms[i] << arnndn_frame_size_shift) + j
      let mut tmp = x[2 * index] * p[2 * index]
      tmp = tmp + x[2 * index + 1] * p[2 * index + 1]
      sum[i] = sum[i] + (one - frac) * tmp
      sum[i + 1] = sum[i + 1] + frac * tmp
    }
  }
  sum[0] = sum[0] * Float::from_double(2.0)
  sum[arnndn_nb_bands - 1] = sum[arnndn_nb_bands - 1] *
    Float::from_double(2.0)
  for i in 0..<arnndn_nb_bands {
    band_energy[i] = sum[i]
  }
}

///|
fn arnndn_ffmin(a : Float, b : Float) -> Float {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn arnndn_clipf(
  value : Float,
  low : Float,
  high : Float,
) -> Float {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
fn arnndn_frame_analysis(
  ctx : ArnndnContext,
  st : ArnndnDenoiseState,
  x_spec : Array[Float],
  ex : Array[Float],
  input : Array[Float],
) -> Unit {
  let window = ctx.tables.window
  let x : Array[Float] = Array::make(arnndn_window_size, 0.0)
  for i in 0..<arnndn_frame_size {
    x[i] = st.analysis_mem[i]
    x[arnndn_frame_size + i] = input[i]
    st.analysis_mem[i] = input[i]
  }
  for i in 0..<arnndn_window_size {
    x[i] = x[i] * window[i]
  }
  arnndn_forward_transform(ctx.tables, x_spec, x)
  arnndn_compute_band_energy(ex, x_spec)
}

///|
fn arnndn_frame_synthesis(
  ctx : ArnndnContext,
  st : ArnndnDenoiseState,
  out : Array[Float],
  y : Array[Float],
) -> Unit {
  let window = ctx.tables.window
  let x : Array[Float] = Array::make(arnndn_window_size, 0.0)
  arnndn_inverse_transform(ctx.tables, x, y)
  for i in 0..<arnndn_window_size {
    x[i] = x[i] * window[i]
  }
  let one = Float::from_double(1.0)
  for i in 0..<arnndn_frame_size {
    x[i] = x[i] + one * st.synthesis_mem[i]
  }
  for i in 0..<arnndn_frame_size {
    out[i] = x[i]
  }
  for i in 0..<arnndn_frame_size {
    st.synthesis_mem[i] = x[arnndn_frame_size + i]
  }
  let mix = ctx.mix
  let imix = one - arnndn_ffmax(mix, Float::from_double(0.0))
  for i in 0..<arnndn_frame_size {
    out[i] = out[i] * mix + st.history[i] * imix
  }
}

///|
fn arnndn_dct(
  ctx : ArnndnContext,
  out : Array[Float],
  input : Array[Float],
) -> Unit {
  let scale = arnndn_sqrtf(
    Float::from_int(2) / Float::from_int(arnndn_nb_bands),
  )
  let length = arnndn_align4(arnndn_nb_bands)
  for i in 0..<arnndn_nb_bands {
    let sum = arnndn_scalarproduct_float(
      input,
      0,
      ctx.tables.dct_table[i],
      0,
      length,
    )
    out[i] = sum * scale
  }
}

///|
fn arnndn_compute_frame_features(
  ctx : ArnndnContext,
  st : ArnndnDenoiseState,
  x_spec : Array[Float],
  p_spec : Array[Float],
  ex : Array[Float],
  ep : Array[Float],
  exp : Array[Float],
  features : Array[Float],
  input : Array[Float],
) -> Int {
  let mut e : Float = 0.0
  let mut spec_variability : Float = 0.0
  let ly_len = arnndn_align4(arnndn_nb_bands)
  let ly : Array[Float] = Array::make(ly_len, 0.0)
  let p : Array[Float] = Array::make(arnndn_window_size, 0.0)
  let pitch_buf : Array[Float] = Array::make(
    arnndn_pitch_buf_size >> 1,
    0.0,
  )
  let tmp : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  arnndn_frame_analysis(ctx, st, x_spec, ex, input)
  for i in 0..<(arnndn_pitch_buf_size - arnndn_frame_size) {
    st.pitch_buf[i] = st.pitch_buf[i + arnndn_frame_size]
  }
  for i in 0..<arnndn_frame_size {
    st.pitch_buf[arnndn_pitch_buf_size - arnndn_frame_size + i] = input[i]
  }
  arnndn_pitch_downsample(st.pitch_buf, pitch_buf, arnndn_pitch_buf_size)
  let pitch_raw = arnndn_pitch_search(
    pitch_buf,
    arnndn_pitch_max_period >> 1,
    pitch_buf,
    arnndn_pitch_frame_size,
    arnndn_pitch_max_period - 3 * arnndn_pitch_min_period,
  )
  let mut pitch_index = arnndn_pitch_max_period - pitch_raw
  let (gain, new_pitch_index) = arnndn_remove_doubling(
    pitch_buf,
    arnndn_pitch_max_period,
    arnndn_pitch_min_period,
    arnndn_pitch_frame_size,
    pitch_index,
    st.last_period,
    st.last_gain,
  )
  pitch_index = new_pitch_index
  st.last_period = pitch_index
  st.last_gain = gain
  for i in 0..<arnndn_window_size {
    p[i] = st.pitch_buf[arnndn_pitch_buf_size - arnndn_window_size -
    pitch_index + i]
  }
  let window = ctx.tables.window
  for i in 0..<arnndn_window_size {
    p[i] = p[i] * window[i]
  }
  arnndn_forward_transform(ctx.tables, p_spec, p)
  arnndn_compute_band_energy(ep, p_spec)
  arnndn_compute_band_corr(exp, x_spec, p_spec)
  for i in 0..<arnndn_nb_bands {
    let arg = Float::from_double(0.001) + ex[i] * ep[i]
    exp[i] = exp[i] / arnndn_sqrtf(arg)
  }
  for i in arnndn_nb_bands..<ly_len {
    exp[i] = 0.0
  }
  arnndn_dct(ctx, tmp, exp)
  for i in 0..<arnndn_nb_delta_ceps {
    features[arnndn_nb_bands + 2 * arnndn_nb_delta_ceps + i] = tmp[i]
  }
  let exp_offset = arnndn_nb_bands + 2 * arnndn_nb_delta_ceps
  features[exp_offset] = Float::from_double(features[exp_offset].to_double() - 1.3)
  features[exp_offset + 1] = Float::from_double(features[exp_offset + 1].to_double() - 0.9)
  features[arnndn_nb_bands + 3 * arnndn_nb_delta_ceps] = Float::from_double(
    0.01 * (pitch_index - 300).to_double(),
  )
  let mut log_max = Float::from_double(-2.0)
  let mut follow = Float::from_double(-2.0)
  for i in 0..<arnndn_nb_bands {
    let ly_raw = @libavutil
      .av_log10f(Float::from_double(0.01) + ex[i])
    let log_limit = log_max - Float::from_double(7.0)
    let follow_limit = follow.to_double() - 1.5
    let inner = if follow_limit > ly_raw.to_double() {
      follow_limit
    } else {
      ly_raw.to_double()
    }
    let outer = if log_limit.to_double() > inner {
      log_limit.to_double()
    } else {
      inner
    }
    ly[i] = Float::from_double(outer)
    log_max = arnndn_ffmax(log_max, ly[i])
    let next_follow = if follow_limit > ly[i].to_double() {
      follow_limit
    } else {
      ly[i].to_double()
    }
    follow = Float::from_double(next_follow)
    e = e + ex[i]
  }
  if e < Float::from_double(0.04) {
    for i in 0..<arnndn_nb_features {
      features[i] = 0.0
    }
    return 1
  }
  for i in arnndn_nb_bands..<ly_len {
    ly[i] = 0.0
  }
  arnndn_dct(ctx, features, ly)
  features[0] = features[0] - Float::from_double(12.0)
  features[1] = features[1] - Float::from_double(4.0)
  let memid = st.memid
  let ceps_0 = st.cepstral_mem[memid]
  let idx1 = if memid < 1 {
    arnndn_ceps_mem + memid - 1
  } else {
    memid - 1
  }
  let idx2 = if memid < 2 {
    arnndn_ceps_mem + memid - 2
  } else {
    memid - 2
  }
  let ceps_1 = st.cepstral_mem[idx1]
  let ceps_2 = st.cepstral_mem[idx2]
  for i in 0..<arnndn_nb_bands {
    ceps_0[i] = features[i]
  }
  st.memid = memid + 1
  for i in 0..<arnndn_nb_delta_ceps {
    features[i] = ceps_0[i] + ceps_1[i] + ceps_2[i]
    features[arnndn_nb_bands + i] = ceps_0[i] - ceps_2[i]
    features[arnndn_nb_bands + arnndn_nb_delta_ceps + i] =
      (ceps_0[i] - Float::from_double(2.0) * ceps_1[i]) + ceps_2[i]
  }
  if st.memid == arnndn_ceps_mem {
    st.memid = 0
  }
  for i in 0..<arnndn_ceps_mem {
    let mut mindist = Float::from_double(1000000000000000.0)
    for j in 0..<arnndn_ceps_mem {
      let mut dist : Float = 0.0
      for k in 0..<arnndn_nb_bands {
        let diff = st.cepstral_mem[i][k] - st.cepstral_mem[j][k]
        dist = dist + diff * diff
      }
      if j != i {
        mindist = arnndn_ffmin(mindist, dist)
      }
    }
    spec_variability = spec_variability + mindist
  }
  let quotient = spec_variability / Float::from_int(arnndn_ceps_mem)
  features[arnndn_nb_bands + 3 * arnndn_nb_delta_ceps + 1] = Float::from_double(
    quotient.to_double() - 2.1,
  )
  0
}

///|
fn arnndn_interp_band_gain(
  g : Array[Float],
  band_energy : Array[Float],
) -> Unit {
  for i in 0..<arnndn_freq_size {
    g[i] = 0.0
  }
  let one = Float::from_double(1.0)
  for i in 0..<(arnndn_nb_bands - 1) {
    let band_size = (arnndn_eband5ms[i + 1] - arnndn_eband5ms[i]) <<
      arnndn_frame_size_shift
    for j in 0..<band_size {
      let frac = Float::from_int(j) / Float::from_int(band_size)
      let index = (arnndn_eband5ms[i] << arnndn_frame_size_shift) + j
      g[index] = (one - frac) * band_energy[i] + frac * band_energy[i + 1]
    }
  }
}

///|
fn arnndn_pitch_filter(
  x : Array[Float],
  p : Array[Float],
  ex : Array[Float],
  ep : Array[Float],
  exp : Array[Float],
  g : Array[Float],
) -> Unit {
  let new_e : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let r : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let norm : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let rf : Array[Float] = Array::make(arnndn_freq_size, 0.0)
  let normf : Array[Float] = Array::make(arnndn_freq_size, 0.0)
  let one = Float::from_double(1.0)
  for i in 0..<arnndn_nb_bands {
    if exp[i] > g[i] {
      r[i] = 1.0
    } else {
      let exp2 = exp[i] * exp[i]
      let g2 = g[i] * g[i]
      let numerator = exp2 * (one - g2)
      let g_part = g2 * (one - exp2)
      let denominator = 0.001 + g_part.to_double()
      r[i] = Float::from_double(numerator.to_double() / denominator)
    }
    r[i] = arnndn_sqrtf(
      arnndn_clipf(r[i], Float::from_double(0.0), Float::from_double(1.0)),
    )
    let ratio = Float::from_double(
      ex[i].to_double() / (0.00000001 + ep[i].to_double()),
    )
    r[i] = r[i] * arnndn_sqrtf(ratio)
  }
  arnndn_interp_band_gain(rf, r)
  for i in 0..<arnndn_freq_size {
    x[2 * i] = x[2 * i] + rf[i] * p[2 * i]
    x[2 * i + 1] = x[2 * i + 1] + rf[i] * p[2 * i + 1]
  }
  arnndn_compute_band_energy(new_e, x)
  for i in 0..<arnndn_nb_bands {
    let ratio = Float::from_double(
      ex[i].to_double() / (0.00000001 + new_e[i].to_double()),
    )
    norm[i] = arnndn_sqrtf(ratio)
  }
  arnndn_interp_band_gain(normf, norm)
  for i in 0..<arnndn_freq_size {
    x[2 * i] = x[2 * i] * normf[i]
    x[2 * i + 1] = x[2 * i + 1] * normf[i]
  }
}

///|
fn arnndn_state_new() -> ArnndnDenoiseState {
  {
    analysis_mem: Array::make(arnndn_frame_size, 0.0),
    cepstral_mem: Array::makei(
      arnndn_ceps_mem,
      _ => Array::make(arnndn_nb_bands, 0.0),
    ),
    memid: 0,
    synthesis_mem: Array::make(arnndn_frame_size, 0.0),
    pitch_buf: Array::make(arnndn_pitch_buf_size, 0.0),
    last_gain: 0.0,
    last_period: 0,
    mem_hp_x: Array::make(2, 0.0),
    lastg: Array::make(arnndn_nb_bands, 0.0),
    history: Array::make(arnndn_frame_size, 0.0),
    rnn: {
      vad_gru_state: Array::make(arnndn_max_neurons, 0.0),
      noise_gru_state: Array::make(arnndn_max_neurons, 0.0),
      denoise_gru_state: Array::make(arnndn_max_neurons, 0.0),
    },
  }
}

///|
fn arnndn_rnnoise_channel(
  ctx : ArnndnContext,
  st : ArnndnDenoiseState,
  out : Array[Float],
  input : Array[Float],
) -> Unit {
  let x_spec : Array[Float] = Array::make(2 * arnndn_freq_size, 0.0)
  let p_spec : Array[Float] = Array::make(2 * arnndn_freq_size, 0.0)
  let x : Array[Float] = Array::make(arnndn_frame_size, 0.0)
  let ex : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let ep : Array[Float] = Array::make(arnndn_nb_bands, 0.0)
  let exp : Array[Float] = Array::make(
    arnndn_align4(arnndn_nb_bands),
    0.0,
  )
  let features_len = if ctx.model.input_dense.nb_inputs > arnndn_nb_features {
    ctx.model.input_dense.nb_inputs
  } else {
    arnndn_nb_features
  }
  let features : Array[Float] = Array::make(features_len, 0.0)
  let gain_len = if ctx.model.denoise_output.nb_neurons > arnndn_nb_bands {
    ctx.model.denoise_output.nb_neurons
  } else {
    arnndn_nb_bands
  }
  let g : Array[Float] = Array::make(gain_len, 0.0)
  let gf : Array[Float] = Array::make(arnndn_freq_size, 0.0)
  arnndn_biquad(
    x,
    st.mem_hp_x,
    input,
    arnndn_b_hp,
    arnndn_a_hp,
    arnndn_frame_size,
  )
  let silence = arnndn_compute_frame_features(
    ctx,
    st,
    x_spec,
    p_spec,
    ex,
    ep,
    exp,
    features,
    x,
  )
  if silence == 0 {
    ignore(arnndn_compute_rnn(ctx.model, st.rnn, g, features))
    arnndn_pitch_filter(x_spec, p_spec, ex, ep, exp, g)
    for i in 0..<arnndn_nb_bands {
      let alpha = Float::from_double(0.6)
      g[i] = arnndn_ffmax(g[i], alpha * st.lastg[i])
      st.lastg[i] = g[i]
    }
    arnndn_interp_band_gain(gf, g)
    for i in 0..<arnndn_freq_size {
      x_spec[2 * i] = x_spec[2 * i] * gf[i]
      x_spec[2 * i + 1] = x_spec[2 * i + 1] * gf[i]
    }
  }
  arnndn_frame_synthesis(ctx, st, out, x_spec)
  for i in 0..<arnndn_frame_size {
    st.history[i] = input[i]
  }
}

///|
/// Apply `arnndn` to planar PCM at 48 kHz. `model` is the contents of an
/// `rnnoise-nu model file version 1` file; the model file itself is not
/// shipped with this repository. Output has the same channel count and
/// sample count as the input; final partial frames are zero-padded.
pub fn audio_arnndn(
  samples : Array[Array[Double]],
  model~ : String,
  mix~ : Float = Float::from_double(1.0),
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("arnndn requires equally sized PCM planes")
  }
  if sample_rate != 48000 {
    return Err("arnndn supports only 48000 Hz; resample first")
  }
  if mix < Float::from_double(-1.0) || mix > Float::from_double(1.0) {
    return Err("arnndn mix must be between -1 and 1")
  }
  let parsed = arnndn_parse_model(model) catch {
    ArnndnBadModel(message) => return Err("arnndn model: \{message}")
  }
  let channels = samples.length()
  if channels <= 0 {
    return Err("arnndn requires at least one input channel")
  }
  let ctx : ArnndnContext = {
    model: parsed,
    mix,
    tables: arnndn_tables_new(),
  }
  let outputs : Array[Array[Double]] = Array::makei(
    channels,
    _ => Array::make(length, 0.0),
  )
  for ch in 0..<channels {
    let state = arnndn_state_new()
    let input : Array[Float] = Array::make(arnndn_frame_size, 0.0)
    let output : Array[Float] = Array::make(arnndn_frame_size, 0.0)
    let mut start = 0
    while start < length {
      let remaining = length - start
      let nb_samples = if remaining < arnndn_frame_size {
        remaining
      } else {
        arnndn_frame_size
      }
      for i in 0..<arnndn_frame_size {
        input[i] = if i < nb_samples {
          Float::from_double(samples[ch][start + i])
        } else {
          0.0
        }
      }
      arnndn_rnnoise_channel(ctx, state, output, input)
      for i in 0..<nb_samples {
        outputs[ch][start + i] = output[i].to_double()
      }
      start += nb_samples
    }
  }
  Ok(outputs)
}
