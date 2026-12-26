// Moved to pending_review/audio_encode on 2026-12-08.
///|
/// Nellymoser Asao encoder from FFmpeg 9.0.3 `nellymoserenc.c`
/// (LGPL-2.1-or-later). The MDCT is the bit-exact single precision port
/// shared with the AAC encoder, and every other step narrows to single
/// precision the way the C `float` variables do. Only the default greedy
/// exponent search is ported; FFmpeg's trellis option is not.
/// Copyright (c) 2008 Bartlomiej Wolowiec

///|
let nelly_sf_lut : FixedArray[Int32] = [
  0, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 5, 5, 5, 6, 7, 7, 8, 8, 9, 10,
  11, 11, 12, 13, 13, 14, 15, 15, 16, 17, 17, 18, 19, 19, 20, 21, 22, 22, 23, 24,
  25, 26, 27, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 37, 38, 39, 40, 41, 41,
  42, 43, 44, 45, 45, 46, 47, 48, 49, 50, 51, 52, 52, 53, 54, 55, 55, 56, 57, 57,
  58, 59, 59, 60, 60, 60, 61, 61, 61, 62,
]

///|
let nelly_sf_delta_lut : FixedArray[Int32] = [
  0, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 7, 7, 8, 8, 9,
  10, 10, 11, 11, 12, 13, 13, 14, 15, 16, 17, 17, 18, 19, 19, 20, 21, 21, 22, 22,
  23, 23, 24, 24, 25, 25, 25, 26, 26, 26, 26, 27, 27, 27, 27, 27, 28, 28, 28, 28,
  28, 28, 29, 29, 29, 29, 29, 29, 29, 29, 30,
]

///|
let nelly_quant_lut : FixedArray[Int32] = [
  0, 0, 1, 2, 0, 1, 2, 3, 4, 5, 6, 0, 1, 1, 2, 2, 3, 3, 4, 5, 6, 7, 8, 9, 10, 11,
  11, 12, 13, 13, 13, 14, 0, 1, 1, 2, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 8, 8, 9, 10,
  10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 22, 23, 23, 24, 24, 25, 25,
  26, 26, 27, 27, 28, 28, 29, 29, 29, 30, 0, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3,
  3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 7, 7, 7, 8, 8, 9, 9, 9, 10, 10, 11, 11, 11, 12,
  12, 13, 13, 13, 13, 14, 14, 14, 15, 15, 15, 15, 16, 16, 16, 17, 17, 17, 18, 18,
  18, 19, 19, 20, 20, 20, 21, 21, 22, 22, 23, 23, 24, 25, 26, 26, 27, 28, 29, 30,
  31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 42, 43, 44, 44, 45, 45, 46, 47,
  47, 48, 48, 49, 49, 50, 50, 50, 51, 51, 51, 52, 52, 52, 53, 53, 53, 54, 54, 54,
  55, 55, 55, 56, 56, 56, 57, 57, 57, 57, 58, 58, 58, 58, 59, 59, 59, 59, 60, 60,
  60, 60, 60, 61, 61, 61, 61, 61, 61, 61, 62,
]

///|
let nelly_quant_mul : FixedArray[Double] = [0.0, 0.0, 2.0, 2.0, 5.0, 12.0, 36.6]

///|
let nelly_quant_add : FixedArray[Double] = [
  0.0, 0.0, 2.0, 7.0, 21.0, 56.0, 157.0,
]

///|
let nelly_quant_offset : FixedArray[Int32] = [0, 0, 1, 4, 11, 32, 81, 230]

///|
/// `put_bits` with `BITSTREAM_WRITER_LE`: the first bit of a field is its
/// least significant one and goes to the lowest free bit of the stream.
priv struct NellyBits {
  bytes : Array[Byte]
  mut pos : Int32
}

///|
fn NellyBits::put(self : NellyBits, value : Int32, bits : Int32) -> Unit {
  for i in 0..<bits {
    let index = self.pos >> 3
    let mask = 1 << (self.pos & 7)
    let byte = self.bytes[index].to_int()
    if ((value >> i.to_int()) & 1) != 0 {
      self.bytes[index] = (byte | mask).to_byte()
    } else {
      self.bytes[index] = (byte & (255 - mask)).to_byte()
    }
    self.pos += 1
  }
}

///|
/// `put_bits(pb, target - put_bits_count(pb), 0)`: pad with zeros up to
/// `target`. A first half that used more than NELLY_DETAIL_BITS gets a
/// negative count in C, which backs the writer up over the extra bits.
fn NellyBits::seek(self : NellyBits, target : Int32) -> Unit {
  if self.pos > target {
    let extra = self.pos - target
    self.pos = target
    self.put(0, extra)
  }
  self.put(0, target - self.pos)
}

///|
/// Stateful mono encoder. Feed frames of at most 256 samples; the last
/// frame may be shorter, then call `flush`.
pub struct NellymoserEncoder {
  tx : @aac_mdct_tx.AacMdctTx
  sine : Array[Float]
  buf : Array[Float]
  in_buff : Array[Double]
  mdct_out : Array[Double]
  pow_table : FixedArray[Float]
  mut last_frame : Bool
}

///|
pub fn nellymoser_encoder_new() -> NellymoserEncoder {
  let zero = Float::from_int(0)
  let one = Float::from_int(1)
  let half_sqrt = 0.7071067811865476
  // pow_table[i] = pow(2, -i / 2048.0 - 3.0 + POW_TABLE_OFFSET)
  let pow_table = FixedArray::make(2048, one)
  pow_table[1024] = Float::from_double(half_sqrt)
  for i in 1..<=512 {
    let tmp = @math.pow(2.0, -i.to_double() / 2048.0)
    pow_table[i] = Float::from_double(tmp)
    pow_table[1024 - i] = Float::from_double(half_sqrt / tmp)
    pow_table[1024 + i] = Float::from_double(tmp * half_sqrt)
    pow_table[2048 - i] = Float::from_double(0.5 / tmp)
  }
  {
    tx: @aac_mdct_tx.AacMdctTx::new(),
    sine: nelly_sine_128(),
    buf: Array::make(384, zero),
    in_buff: Array::make(256, 0.0),
    mdct_out: Array::make(256, 0.0),
    pow_table,
    last_frame: false,
  }
}

///|
/// `apply_mdct`: two sine-windowed 256-point MDCTs over the sample buffer.
fn NellymoserEncoder::apply_mdct(self : NellymoserEncoder) -> Unit {
  for half in 0..<2 {
    nelly_enc_window(self.in_buff, self.buf, half * 128, self.sine)
    let out = @aac_mdct_tx.aac_mdct_tx_128(self.tx, self.in_buff)
    for i in 0..<128 {
      self.mdct_out[half * 128 + i] = out[i]
    }
  }
}

///|
fn nelly_rintf(x : Float) -> Int32 {
  let d = x.to_double()
  let r = d + 6755399441055744.0 - 6755399441055744.0
  r.to_int()
}

///|
/// `find_best`: a look-up table proposes an index, then the neighbour is
/// checked against the value.
fn nelly_find_best(
  value : Float,
  table : FixedArray[Int32],
  lut : FixedArray[Int32],
  lut_add : Int32,
  lut_size : Int32,
) -> Int32 {
  let probe = (nelly_rintf(value) >> 8) + lut_add
  let mut best = lut[probe.clamp(min=0, max=lut_size - 1)]
  let to_lower = value - Float::from_int(table[best])
  let to_upper = value - Float::from_int(table[best + 1])
  if to_lower.to_double().abs() > to_upper.to_double().abs() {
    best += 1
  }
  best
}

///|
/// `encode_block`: turn the buffered 384 samples into one 64-byte block.
/// 9.0.3 rejects inputs that produce non-finite band energies and exponent
/// indices whose power scale runs off the table.
fn NellymoserEncoder::encode_block(
  self : NellymoserEncoder,
) -> Result[Bytes, String] {
  self.apply_mdct()
  let zero = Float::from_int(0)
  let writer : NellyBits = { bytes: Array::make(64, b'\x00'), pos: 0, }
  let cand = FixedArray::make(23, zero)
  let mut i = 0
  for band in 0..<23 {
    let size = nelly_band_sizes[band]
    let mut coeff_sum = zero
    for _ in 0..<size {
      let a = Float::from_double(self.mdct_out[i])
      let b = Float::from_double(self.mdct_out[i + 128])
      coeff_sum = coeff_sum + (a * a + b * b)
      i += 1
    }
    let mean = coeff_sum / Float::from_int(size << 7)
    let clipped = if 1.0 > mean.to_double() { 1.0 } else { mean.to_double() }
    cand[band] = Float::from_double(@math.log2(clipped) * 1024.0)
    if !cand[band].to_double().is_finite() {
      return Err("nellymoser: input contains NaN/+-Inf")
    }
  }

  // get_exponent_greedy
  let idx_table = FixedArray::make(23, 0)
  idx_table[0] = nelly_find_best(
    cand[0],
    nelly_init_table,
    nelly_sf_lut,
    -20,
    96,
  )
  let mut power_idx = nelly_init_table[idx_table[0]]
  for band in 1..<23 {
    let candidate = cand[band] - Float::from_int(power_idx)
    idx_table[band] = nelly_find_best(
      candidate, nelly_delta_table, nelly_sf_delta_lut, 37, 78,
    )
    power_idx += nelly_delta_table[idx_table[band]]
  }

  let pows = Array::make(128, zero)
  i = 0
  power_idx = 0
  for band in 0..<23 {
    if band > 0 {
      power_idx += nelly_delta_table[idx_table[band]]
      writer.put(idx_table[band], 5)
    } else {
      power_idx = nelly_init_table[idx_table[0]]
      writer.put(idx_table[0], 6)
    }
    let scale = 1 << ((power_idx >> 11) + 3).to_int()
    // POW_TABLE_OFFSET is 3; beyond (31 - 3) << 11 the scale overflows
    if power_idx >= 28 << 11 {
      return Err("nellymoser: invalid exponent")
    }
    let power_val = self.pow_table[power_idx & 0x7FF] / Float::from_int(scale)
    for _ in 0..<nelly_band_sizes[band] {
      let first = Float::from_double(self.mdct_out[i]) * power_val
      let second = Float::from_double(self.mdct_out[i + 128]) * power_val
      self.mdct_out[i] = first.to_double()
      self.mdct_out[i + 128] = second.to_double()
      pows[i] = Float::from_int(power_idx)
      i += 1
    }
  }

  let bits = FixedArray::make(128, 0)
  nelly_get_sample_bits(pows[:], bits)
  for block in 0..<2 {
    for k in 0..<124 {
      let width = bits[k]
      if width > 0 {
        let w = width.to_int()
        let base = (1 << w) - 1
        let coeff = Float::from_double(self.mdct_out[block * 128 + k])
        let scaled = coeff * Float::from_double(nelly_quant_mul[w]) +
          Float::from_double(nelly_quant_add[w])
        let lo = nelly_quant_offset[w]
        let hi = nelly_quant_offset[w + 1] - 1
        let mut best = nelly_quant_lut[scaled.to_int().clamp(min=lo, max=hi)]
        let to_lower = coeff -
          Float::from_double(nelly_dequant_table[base + best])
        let to_upper = coeff -
          Float::from_double(nelly_dequant_table[base + best + 1])
        if to_lower.to_double().abs() > to_upper.to_double().abs() {
          best += 1
        }
        writer.put(best, width)
      }
    }
    if block == 0 {
      writer.seek(116 + 198)
    }
  }
  Ok(Bytes::from_array(writer.bytes))
}

///|
/// Encode one frame of at most 256 mono samples in [-1, 1). A shorter frame
/// is padded with silence; a short final frame of at least 128 samples also
/// ends the stream. Returns `None` once the stream has ended.
pub fn NellymoserEncoder::encode(
  self : NellymoserEncoder,
  samples : ArrayView[Double],
) -> Result[Bytes, String]? {
  if self.last_frame {
    return None
  }
  for i in 0..<128 {
    self.buf[i] = self.buf[256 + i]
  }
  let count = samples.length()
  let zero = Float::from_int(0)
  for i in 0..<256 {
    self.buf[128 + i] = if i < count {
      Float::from_double(samples[i])
    } else {
      zero
    }
  }
  if count < 256 && count >= 128 {
    self.last_frame = true
  }
  Some(self.encode_block())
}

///|
/// Finish the stream with a block of silence, as FFmpeg's null frame does.
/// Returns `None` if a short final frame already ended it.
pub fn NellymoserEncoder::flush(
  self : NellymoserEncoder,
) -> Result[Bytes, String]? {
  if self.last_frame {
    return None
  }
  for i in 0..<128 {
    self.buf[i] = self.buf[256 + i]
  }
  for i in 0..<256 {
    self.buf[128 + i] = Float::from_int(0)
  }
  self.last_frame = true
  Some(self.encode_block())
}

///|
/// Encode mono PCM as a raw Nellymoser stream, one 64-byte block per 256
/// samples, with FFmpeg's end-of-stream handling.
///
/// ```mbt check
/// test {
///   let pcm = Array::makei(256 * 3, i => {
///     (i * 12289 % 65536 - 32768).to_double() / 32768.0
///   })
///   let data = @audio_encode.encode_nellymoser(pcm[:], 22050).unwrap()
///   assert_eq(data.length(), 4 * 64)
///   assert_true(@audio_encode.encode_nellymoser(pcm[:], 48000) is Err(_))
/// }
/// ```
pub fn encode_nellymoser(
  samples : ArrayView[Double],
  sample_rate : Int32,
) -> Result[Bytes, String] {
  let rates = [8000, 11025, 16000, 22050, 44100]
  if !rates.contains(sample_rate) {
    return Err(
      "nellymoser: works only with 8000, 16000, 11025, 22050 and 44100 sample rate",
    )
  }
  let encoder = nellymoser_encoder_new()
  let out : Array[Byte] = []
  let mut pos = 0
  while pos + 256 <= samples.length() {
    match encoder.encode(samples[pos:pos + 256]) {
      Some(Ok(block)) =>
        for byte in block {
          out.push(byte)
        }
      Some(Err(e)) => return Err(e)
      None => ()
    }
    pos += 256
  }
  if pos < samples.length() {
    match encoder.encode(samples[pos:]) {
      Some(Ok(block)) =>
        for byte in block {
          out.push(byte)
        }
      Some(Err(e)) => return Err(e)
      None => ()
    }
  }
  match encoder.flush() {
    Some(Ok(block)) =>
      for byte in block {
        out.push(byte)
      }
    Some(Err(e)) => return Err(e)
    None => ()
  }
  Ok(Bytes::from_array(out))
}

///|
/// `vector_fmul` + `vector_fmul_reverse` windowing of `nellymoserenc`.
/// Native/wasm run both halves in `f32x4` (`float_dsp_v128`).
#cfg(any(target="native", target="wasm"))
fn nelly_enc_window(
  in_buff : Array[Double],
  buf : Array[Float],
  off : Int32,
  sine : Array[Float],
) -> Unit {
  @float_dsp_v128.vector_fmul_to_double_v128(in_buff, 0, buf, off, sine, 0, 128)
  @float_dsp_v128.vector_fmul_reverse_to_double_v128(
    in_buff,
    128,
    buf,
    off + 128,
    sine,
    0,
    128,
  )
}

///|
#cfg(not(any(target="native", target="wasm")))
fn nelly_enc_window(
  in_buff : Array[Double],
  buf : Array[Float],
  off : Int32,
  sine : Array[Float],
) -> Unit {
  for i in 0..<128 {
    in_buff[i] = (buf[off + i] * sine[i]).to_double()
    in_buff[128 + i] = (buf[off + 128 + i] * sine[127 - i]).to_double()
  }
}
