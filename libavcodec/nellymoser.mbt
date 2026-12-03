///|
/// Nellymoser Asao from FFmpeg 9.0.3: the shared tables and the sample bit
/// allocation of `nellymoser.c` and the decoder of `nellymoserdec.c`. Both
/// carry the MIT-style license of the nelly2pcm authors. Each 64-byte
/// block holds 256 mono samples.

///|
/// `ff_nelly_dequantization_table`. The C declares `float` values, so each
/// entry is narrowed to single precision where it is used.
let nelly_dequant_table : FixedArray[Double] = [
  0.0000000000, -0.8472560048, 0.7224709988, -1.5247479677, -0.4531480074, 0.3753609955,
  1.4717899561, -1.9822579622, -1.1929379702, -0.5829370022, -0.0693780035, 0.3909569979,
  0.9069200158, 1.4862740040, 2.2215409279, -2.3887870312, -1.8067539930, -1.4105420113,
  -1.0773609877, -0.7995010018, -0.5558109879, -0.3334020078, -0.1324490011, 0.0568020009,
  0.2548770010, 0.4773550034, 0.7386850119, 1.0443060398, 1.3954459429, 1.8098750114,
  2.3918759823, -2.3893830776, -1.9884680510, -1.7514040470, -1.5643119812, -1.3922129869,
  -1.2164649963, -1.0469499826, -0.8905100226, -0.7645580173, -0.6454579830, -0.5259280205,
  -0.4059549868, -0.3029719889, -0.2096900046, -0.1239869967, -0.0479229987, 0.0257730000,
  0.1001340002, 0.1737180054, 0.2585540116, 0.3522900045, 0.4569880068, 0.5767750144,
  0.7003160119, 0.8425520062, 1.0093879700, 1.1821349859, 1.3534560204, 1.5320819616,
  1.7332619429, 1.9722349644, 2.3978140354, -2.5756309032, -2.0573320389, -1.8984919786,
  -1.7727810144, -1.6662600040, -1.5742180347, -1.4993319511, -1.4316639900, -1.3652280569,
  -1.3000990152, -1.2280930281, -1.1588579416, -1.0921250582, -1.0135740042, -0.9202849865,
  -0.8287050128, -0.7374889851, -0.6447759867, -0.5590940118, -0.4857139885, -0.4110319912,
  -0.3459700048, -0.2851159871, -0.2341620028, -0.1870580018, -0.1442500055, -0.1107169986,
  -0.0739680007, -0.0365610011, -0.0073290002, 0.0203610007, 0.0479039997, 0.0751969963,
  0.0980999991, 0.1220389977, 0.1458999962, 0.1694349945, 0.1970459968, 0.2252430022,
  0.2556869984, 0.2870100141, 0.3197099864, 0.3525829911, 0.3889069855, 0.4334920049,
  0.4769459963, 0.5204820037, 0.5644530058, 0.6122040153, 0.6685929894, 0.7341650128,
  0.8032159805, 0.8784040213, 0.9566209912, 1.0397069454, 1.1293770075, 1.2211159468,
  1.3080279827, 1.4024800062, 1.5056819916, 1.6227730513, 1.7724959850, 1.9430880547,
  2.2903931141,
]

///|
let nelly_band_sizes : FixedArray[Int32] = [
  2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 4, 4, 5, 6, 6, 7, 8, 9, 10, 12, 14, 15,
]

///|
let nelly_init_table : FixedArray[Int32] = [
  3134, 5342, 6870, 7792, 8569, 9185, 9744, 10191, 10631, 11061, 11434, 11770, 12116,
  12513, 12925, 13300, 13674, 14027, 14352, 14716, 15117, 15477, 15824, 16157, 16513,
  16804, 17090, 17401, 17679, 17948, 18238, 18520, 18764, 19078, 19381, 19640, 19921,
  20205, 20500, 20813, 21162, 21465, 21794, 22137, 22453, 22756, 23067, 23350, 23636,
  23926, 24227, 24521, 24819, 25107, 25414, 25730, 26120, 26497, 26895, 27344, 27877,
  28463, 29426, 31355,
]

///|
let nelly_delta_table : FixedArray[Int32] = [
  -11725, -9420, -7910, -6801, -5948, -5233, -4599, -4039, -3507, -3030, -2596, -2170,
  -1774, -1383, -1016, -660, -329, -1, 337, 696, 1085, 1512, 1962, 2433, 2968, 3569,
  4314, 5279, 6622, 8154, 10076, 12975,
]

///|
/// C's conversion of an `int` to a `short`.
fn nelly_i16(value : Int32) -> Int32 {
  value << 16 >> 16
}

///|
fn nelly_abs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
/// `signed_shift`: a left shift wraps at 32 bits, a negative shift is an
/// arithmetic right shift.
fn nelly_signed_shift(value : Int32, shift : Int32) -> Int32 {
  if shift > 0 {
    (value.reinterpret_as_uint() << shift.to_int()).reinterpret_as_int()
  } else {
    value >> (-shift).to_int()
  }
}

///|
/// `headroom`: return the value shifted so that its top bit is set, and
/// the shift that was used.
fn nelly_headroom(value : Int32) -> (Int32, Int32) {
  if value == 0 {
    (0, 31)
  } else {
    let l = 30 - (31 - nelly_abs(value).clz())
    (value << l.to_int(), l)
  }
}

///|
/// `sum_bits`: the number of bits the scaled coefficients use with `off`
/// subtracted. The C arguments are `short`.
fn nelly_sum_bits(
  sbuf : FixedArray[Int32],
  shift : Int32,
  off : Int32,
) -> Int32 {
  let mut ret = 0
  let short_shift = nelly_i16(shift)
  let short_off = nelly_i16(off)
  for i in 0..<124 {
    let b = sbuf[i] - short_off
    ret += (((b >> (short_shift - 1)) + 1) >> 1).clamp(min=0, max=6)
  }
  ret
}

///|
/// `ff_nelly_get_sample_bits`: choose 0..6 bits for each of the 124
/// coefficients so that they add up to NELLY_DETAIL_BITS.
fn nelly_get_sample_bits(
  pows : ArrayView[Float],
  bits : FixedArray[Int32],
) -> Unit {
  let sbuf = FixedArray::make(128, 0)
  let mut max = 0
  for i in 0..<124 {
    let value = pows[i].to_int()
    if max <= value {
      max = value
    }
  }
  let (_, max_shift) = nelly_headroom(max)
  let mut shift = -16 + max_shift
  let mut sum = 0
  for i in 0..<124 {
    let scaled = nelly_signed_shift(pows[i].to_int(), nelly_i16(shift))
    sbuf[i] = nelly_i16((3 * nelly_i16(scaled)) >> 2)
    sum += sbuf[i]
  }
  shift += 11
  let shift_saved = shift
  sum -= 198 << shift_saved.to_int()
  let (scaled_sum, sum_shift) = nelly_headroom(sum)
  sum = scaled_sum
  shift += sum_shift
  let mut small_off = (4228 * (sum >> 16)) >> 15
  shift = nelly_i16(shift_saved - (19 + shift - 31))
  small_off = nelly_signed_shift(small_off, shift)
  let mut bitsum = nelly_sum_bits(sbuf, shift_saved, small_off)
  if bitsum != 198 {
    let mut off = bitsum - 198
    let mut off_shift = 0
    while nelly_abs(off) <= 16383 {
      off *= 2
      off_shift += 1
    }
    off = (off * 4228) >> 15
    shift = nelly_i16(shift_saved - (19 + off_shift - 15))
    off = nelly_signed_shift(off, shift)
    let mut last_off = 0
    let mut last_bitsum = 0
    let mut j = 1
    while j < 20 {
      last_off = small_off
      small_off += off
      last_bitsum = bitsum
      bitsum = nelly_sum_bits(sbuf, shift_saved, small_off)
      if (bitsum - 198) * (last_bitsum - 198) <= 0 {
        break
      }
      j += 1
    }
    let mut big_off = 0
    let mut big_bitsum = 0
    let mut small_bitsum = 0
    if bitsum > 198 {
      big_off = small_off
      small_off = last_off
      big_bitsum = bitsum
      small_bitsum = last_bitsum
    } else {
      big_off = last_off
      big_bitsum = last_bitsum
      small_bitsum = bitsum
    }
    while bitsum != 198 && j <= 19 {
      off = (big_off + small_off) >> 1
      bitsum = nelly_sum_bits(sbuf, shift_saved, off)
      if bitsum > 198 {
        big_off = off
        big_bitsum = bitsum
      } else {
        small_off = off
        small_bitsum = bitsum
      }
      j += 1
    }
    // Keep the side closer to NELLY_DETAIL_BITS; the larger bit sum is then
    // trimmed below.
    if nelly_abs(big_bitsum - 198) >= nelly_abs(small_bitsum - 198) {
      bitsum = small_bitsum
    } else {
      small_off = big_off
      bitsum = big_bitsum
    }
  }
  for i in 0..<124 {
    let tmp = sbuf[i] - small_off
    bits[i] = (((tmp >> (shift_saved - 1).to_int()) + 1) >> 1).clamp(
      min=0,
      max=6,
    )
  }
  if bitsum > 198 {
    let mut tmp = 0
    let mut i = 0
    while tmp < 198 {
      tmp += bits[i]
      i += 1
    }
    bits[i - 1] -= tmp - 198
    while i < 124 {
      bits[i] = 0
      i += 1
    }
  }
}

///|
/// `ff_sine_128`: `sinf` of the single-precision angle.
fn nelly_sine_128() -> Array[Float] {
  Array::makei(128, i => {
    let angle = Float::from_double(
      (i.to_double() + 0.5) * (3.14159265358979323846 / 256.0),
    )
    Float::from_double(@math.sin(angle.to_double()))
  })
}

///|
/// Stateful mono decoder. Use one decoder per stream.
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
    @libavutil.av_md5_sum(digest, Bytes::from_array(tmp), 16)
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
///   let dec = @libavcodec.nellymoser_decoder_new()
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
