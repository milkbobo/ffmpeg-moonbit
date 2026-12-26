// Moved to pending_review/audio_decode on 2026-12-08.
///|
/// Stateful mono decoder. Use one decoder per stream.
///
/// Nellymoser Asao from FFmpeg 9.0.3 (`libavcodec/nellymoserdec.c`): MIT licensed (not LGPL).
/// Copyright (c) 2007 a840bda5870ba11f19698ff6eb9581dfb0f95fa5,
///                    539459aeb7d425140b62a3ec7dbf6dc8e408a306, and
///                    520e17cd55896441042b14df2566a6eb610ed444
/// Copyright (c) 2007 Loic Minier <lool at dooz.org>
///                    Benjamin Larsson
/// 
/// MIT licensed (not LGPL):
/// Permission is hereby granted, free of charge, to any person obtaining a
/// copy of this software and associated documentation files (the "Software"),
/// to deal in the Software without restriction, including without limitation
/// the rights to use, copy, modify, merge, publish, distribute, sublicense,
/// and/or sell copies of the Software, and to permit persons to whom the
/// Software is furnished to do so, subject to the following conditions:
/// 
/// The above copyright notice and this permission notice shall be included in
/// all copies or substantial portions of the Software.
/// 
/// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
/// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
/// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
/// THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
/// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
/// FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
/// DEALINGS IN THE SOFTWARE.
pub struct NellymoserDecoder {
  cos_down : FixedArray[Double]
  cos_up : FixedArray[Double]
  sine : Array[Float]
  overlap : FixedArray[Array[Float]]
  mut current : Int32
  input : Array[Float]
  random_state : FixedArray[UInt32]
  mut random_index : UInt32
}

///|
/// `av_lfg_init` with seed 0. The C hashes a 16-byte buffer that is zeroed
/// once, outside the loop: every pass rewrites bytes 0..4 and keeps bytes
/// 5..16 of the previous digest.
fn nelly_lfg_seed(state : FixedArray[UInt32]) -> Unit {
  let tmp = Array::make(16, b'\x00')
  let digest = FixedArray::make(16, b'\x00')
  let mut i = 8
  while i < 64 {
    for byte in 0..<4 {
      tmp[byte] = b'\x00'
    }
    tmp[4] = i.to_byte()
    @shared.av_md5_sum(digest, Bytes::from_array(tmp), 16)
    for byte in 0..<16 {
      tmp[byte] = digest[byte]
    }
    for word in 0..<4 {
      state[i + word] = digest[word * 4].to_int().reinterpret_as_uint() |
        (digest[word * 4 + 1].to_int().reinterpret_as_uint() << 8) |
        (digest[word * 4 + 2].to_int().reinterpret_as_uint() << 16) |
        (digest[word * 4 + 3].to_int().reinterpret_as_uint() << 24)
    }
    i += 4
  }
}

///|
fn NellymoserDecoder::lfg_get(self : NellymoserDecoder) -> UInt32 {
  let index = self.random_index
  let late = ((index - 24U) & 63U).reinterpret_as_int()
  let early = ((index - 55U) & 63U).reinterpret_as_int()
  let value = self.random_state[late] + self.random_state[early]
  self.random_state[(index & 63U).reinterpret_as_int()] = value
  self.random_index = index + 1U
  value
}

///|
/// Create a decoder with zero overlap history.
///
/// ```mbt check
/// test {
///   let dec = @audio_decode.nellymoser_decoder_new()
///   assert_true(dec.decode_packet(b"") is Err(_))
///   let silence = Bytes::makei(64, _ => b'\x00')
///   assert_eq(dec.decode_packet(silence).unwrap().length(), 256)
/// }
/// ```
pub fn nellymoser_decoder_new() -> NellymoserDecoder {
  let phase = 3.14159265358979323846 / 512.0
  let zero = Float::from_int(0)
  let state = FixedArray::make(64, 0U)
  nelly_lfg_seed(state)
  {
    cos_down: FixedArray::makei(8192, k => {
      let i = k % 64
      let a = (2 * (k / 64) + 1).to_double()
      @math.cos(a * (phase * (256.0 - 2.0 * i.to_double() - 1.0)))
    }),
    cos_up: FixedArray::makei(8192, k => {
      let i = k % 64
      let a = (2 * (k / 64) + 1).to_double()
      @math.cos(a * (phase * (384.0 + 2.0 * i.to_double() + 1.0)))
    }),
    sine: nelly_sine_128(),
    overlap: FixedArray::makei(2, _ => Array::make(128, zero)),
    current: 0,
    input: Array::make(128, zero),
    random_state: state,
    random_index: 0U,
  }
}

///|
/// The inverse MDCT of `ff_tx_mdct_inv` for 128 inputs, written as the two
/// sums of `ff_tx_mdct_naive_inv`, with both halves reversed and the first
/// one negated. That is the layout `ff_tx_mdct_inv` hands to
/// `vector_fmul_window`, which only reconstructs with it.
fn NellymoserDecoder::imdct(
  self : NellymoserDecoder,
  out : Array[Float],
) -> Unit {
  let src = FixedArray::makei(128, i => self.input[i].to_double())
  for i in 0..<64 {
    let row = 63 - i
    let mut sum_d = 0.0
    let mut sum_u = 0.0
    for j in 0..<128 {
      sum_d += self.cos_down[j * 64 + row] * src[j]
      sum_u += self.cos_up[j * 64 + row] * src[j]
    }
    out[i] = Float::from_double(-sum_d)
    out[64 + i] = Float::from_double(-sum_u)
  }
}

///|
/// Decode one 64-byte block into 256 samples.
pub fn NellymoserDecoder::decode_block(
  self : NellymoserDecoder,
  block : Bytes,
) -> Array[Double] {
  let zero = Float::from_int(0)
  let audio = Array::make(256, 0.0)
  let values = FixedArray::make(128, zero)
  let pows = FixedArray::make(128, zero)
  let bits = FixedArray::make(128, 0)
  let header = RealAudioBits::new(block)
  let mut value = nelly_init_table[header.read(6).reinterpret_as_int()]
  let mut fill = 0
  for band in 0..<23 {
    if band > 0 {
      value += nelly_delta_table[header.read(5).reinterpret_as_int()]
    }
    // pval = -exp2(val / 2048) * scale_bias, scale_bias = 1 / (32768 * 8)
    let pval = Float::from_double(
      -@math.pow(2.0, value.to_double() / 2048.0) / 262144.0,
    )
    for _ in 0..<nelly_band_sizes[band] {
      values[fill] = Float::from_int(value)
      pows[fill] = pval
      fill += 1
    }
  }
  nelly_get_sample_bits(values[:], bits)
  for half in 0..<2 {
    let out = self.overlap[self.current]
    let prev = self.overlap[1 - self.current]
    let reader = RealAudioBits::new(block)
    let mut skip = 116 + half * 198
    while skip > 0 {
      let take = skip.min(31)
      let _ = reader.read(take)
      skip -= take
    }
    for j in 0..<124 {
      self.input[j] = if bits[j] == 0 {
        // M_SQRT1_2 * pows[j], with a random sign.
        let mut sample = Float::from_double(
          0.7071067811865476 * pows[j].to_double(),
        )
        if (self.lfg_get() & 1U) != 0U {
          sample = zero - sample
        }
        sample
      } else {
        let v = reader.read(bits[j]).reinterpret_as_int()
        Float::from_double(nelly_dequant_table[(1 << bits[j].to_int()) - 1 + v]) *
        pows[j]
      }
    }
    for j in 124..<128 {
      self.input[j] = zero
    }
    self.imdct(out)
    // vector_fmul_window(audio + half * 128, imdct_prev + 64, imdct_out,
    //                    ff_sine_128, 64): the C advances dst, win and src0
    // by 64 and writes 2 * 64 samples.
    let base = half * 128
    if !nelly_window_simd(audio, base, prev, out, self.sine) {
      for k in 0..<64 {
        let s0 = prev[64 + k]
        let s1 = out[63 - k]
        let wi = self.sine[64 + k]
        let wj = self.sine[63 - k]
        audio[base + 64 + k] = (s0 * wj - s1 * wi).to_double()
        audio[base + 63 - k] = (s0 * wi + s1 * wj).to_double()
      }
    }
    self.current = 1 - self.current
  }
  audio
}

///|
/// Decode the whole 64-byte blocks of a packet. Leftover bytes are ignored.
pub fn NellymoserDecoder::decode_packet(
  self : NellymoserDecoder,
  data : Bytes,
) -> Result[Array[Double], String] {
  let blocks = data.length() / 64
  if blocks <= 0 {
    return Err("nellymoser: packet is too small or too large")
  }
  let out = Array::make(blocks * 256, 0.0)
  for i in 0..<blocks {
    let pcm = self.decode_block(data[i * 64:(i + 1) * 64].to_owned())
    for k in 0..<256 {
      out[i * 256 + k] = pcm[k]
    }
  }
  Ok(out)
}

///|
/// `vector_fmul_window` of `nellymoserdec` in `f32x4` (`float_dsp_v128`):
/// `s0 = prev[64 + k]`, `s1 = out[63 - k]`, `wi = sine[64 + k]`,
/// `wj = sine[63 - k]`. Returns `true` when it ran.
#cfg(any(target="native", target="wasm"))
fn nelly_window_simd(
  audio : Array[Double],
  base : Int32,
  prev : Array[Float],
  out : Array[Float],
  sine : Array[Float],
) -> Bool {
  @float_dsp_v128.vector_fmul_window_to_double_v128(
    audio, base, prev, 64, out, 0, sine, 64, 0, 64,
  )
  true
}

///|
#cfg(not(any(target="native", target="wasm")))
fn nelly_window_simd(
  audio : Array[Double],
  base : Int32,
  prev : Array[Float],
  out : Array[Float],
  sine : Array[Float],
) -> Bool {
  ignore(audio)
  ignore(base)
  ignore(prev)
  ignore(out)
  ignore(sine)
  false
}
