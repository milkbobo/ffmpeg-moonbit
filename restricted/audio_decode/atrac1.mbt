// ATRAC1 decoder ported on 2026-12-10 from FFmpeg n9.0.3
// libavcodec/atrac1.c and libavcodec/atrac1data.h.
// Copyright (c) 2009 Maxim Poliakovski and (c) 2009 Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// One 212-byte sound unit per channel decodes to 512 samples in the C's
/// float scale (within +/-1) through three inverse MDCTs (32/128/256,
/// scale `-1/32768`), the 32-point overlap window and the stacked 48-tap
/// QMF synthesis from `atrac_common.mbt`.
///
/// The C runs this pipeline in float32 and its x86-64 build rounds the
/// inverse MDCT in another order than `restricted/tx_float`, so the PCM
/// differs from the reference's by float32 noise: at most 1 LSB as s16
/// (144 of 236544 values on FATE `test_tones_small.aea` and 866 of 974848
/// on `chirp_tone_10-16000.aea`, each by exactly 1).

///|
const AT1_MAX_BFU : Int32 = 52

///|
const AT1_SU_SIZE : Int32 = 212

///|
pub const AT1_SU_SAMPLES : Int32 = 512

///|
const AT1_QMF_BANDS : Int32 = 3

///|
/// `bfu_amount_tab1[8]` (atrac1data.h).
let at1_bfu_amount_tab1 : Array[Int32] = [
  20, 28, 32, 36, 40, 44, 48, 52,
]

///|
let at1_bfu_amount_tab2 : Array[Int32] = [0, 112, 176, 208]

///|
let at1_bfu_amount_tab3 : Array[Int32] = [
  0, 24, 36, 48, 72, 108, 132, 156,
]

///|
/// `bfu_bands_t[4]`: number of BFUs at the start of each QMF band.
let at1_bfu_bands_t : Array[Int32] = [0, 20, 36, 52]

///|
/// `specs_per_bfu[52]`: spectral lines per block floating unit.
let at1_specs_per_bfu : Array[Int32] = [
  8, 8, 8, 8, 4, 4, 4, 4, 8, 8, 8, 8, 6, 6, 6, 6, 6, 6, 6, 6,
  6, 6, 6, 6, 7, 7, 7, 7, 9, 9, 9, 9, 10, 10, 10, 10,
  12, 12, 12, 12, 12, 12, 12, 12, 20, 20, 20, 20, 20, 20, 20, 20,
]

///|
/// `bfu_start_long[52]`: first spectral line per BFU, long block mode.
let at1_bfu_start_long : Array[Int32] = [
  0, 8, 16, 24, 32, 36, 40, 44, 48, 56, 64, 72, 80, 86, 92, 98, 104, 110,
  116, 122,
  128, 134, 140, 146, 152, 159, 166, 173, 180, 189, 198, 207, 216, 226, 236,
  246,
  256, 268, 280, 292, 304, 316, 328, 340, 352, 372, 392, 412, 432, 452, 472,
  492,
]

///|
/// `bfu_start_short[52]`: first spectral line per BFU, short block mode.
let at1_bfu_start_short : Array[Int32] = [
  0, 32, 64, 96, 8, 40, 72, 104, 12, 44, 76, 108, 20, 52, 84, 116, 26, 58,
  90, 122,
  128, 160, 192, 224, 134, 166, 198, 230, 141, 173, 205, 237, 150, 182, 214,
  246,
  256, 288, 320, 352, 384, 416, 448, 480, 268, 300, 332, 364, 396, 428, 460,
  492,
]

///|
/// `samples_per_band[3]`: transform samples per QMF band (long mode).
let at1_samples_per_band : Array[Int32] = [128, 128, 256]

///|
/// `mdct_long_nbits[3]`.
let at1_mdct_long_nbits : Array[Int32] = [7, 7, 8]

///|
/// `ff_sine_32`: `sinf((i + 0.5) * pi / 64)` (sinewin_tablegen.h, n = 1<<5).
let at1_sine_32 : Array[Float] = Array::makei(32, fn(i : Int) -> Float {
  Float::from_double(
    @math.sin((i.to_double() + 0.5) * (@math.PI / 64.0)),
  )
})

///|
/// One channel's sound unit state (`AT1SUCtx`).
priv struct At1Su {
  log2_block_count : Array[Int32]
  mut num_bfus : Int32
  mut spec0 : Array[Float]
  mut spec1 : Array[Float]
  fst_qmf_delay : Array[Float]
  snd_qmf_delay : Array[Float]
  last_qmf_delay : Array[Float]
}

///|
fn At1Su::make() -> At1Su {
  {
    log2_block_count: Array::make(3, 0),
    num_bfus: 0,
    spec0: Array::make(AT1_SU_SAMPLES, 0.0),
    spec1: Array::make(AT1_SU_SAMPLES, 0.0),
    fst_qmf_delay: Array::make(46, 0.0),
    snd_qmf_delay: Array::make(46, 0.0),
    last_qmf_delay: Array::make(256 + 39, 0.0),
  }
}

///|
/// The ATRAC1 decoder (`AT1Ctx` + `av_tx` contexts).
pub struct Atrac1Decoder {
  priv channels : Int32
  priv sus : Array[At1Su]
  priv spec : Array[Float]
  priv low : Array[Float]
  priv mid : Array[Float]
  priv high : Array[Float]
  priv mdct32 : @tx_float.TxMdctInv
  priv mdct128 : @tx_float.TxMdctInv
  priv mdct256 : @tx_float.TxMdctInv
}

///|
/// Open a decoder for 1..8 channels (the C rejects anything else).
pub fn Atrac1Decoder::new(channels : Int32) -> Result[Atrac1Decoder, String] {
  if channels < 1 || channels > 8 {
    return Err("atrac1: unsupported number of channels")
  }
  let sus : Array[At1Su] = []
  for _ in 0..<channels.to_int() {
    sus.push(At1Su::make())
  }
  Ok({
    channels,
    sus,
    spec: Array::make(AT1_SU_SAMPLES, 0.0),
    low: Array::make(256, 0.0),
    mid: Array::make(256, 0.0),
    high: Array::make(512, 0.0),
    mdct32: @tx_float.TxMdctInv::new(32, -1.0 / 32768.0),
    mdct128: @tx_float.TxMdctInv::new(128, -1.0 / 32768.0),
    mdct256: @tx_float.TxMdctInv::new(256, -1.0 / 32768.0),
  })
}

///|
/// `get_sbits(gb, n)`: sign-extended n-bit read.
fn at1_get_sbits(gb : @shared.BitReader, n : Int32) -> Int32 {
  let v = gb.read(n).reinterpret_as_int()
  let half = 1 << (n - 1)
  if v >= half {
    v - (1 << n)
  } else {
    v
  }
}

///|
/// `at1_imdct`: inverse MDCT of size `1 << nbits` into `su.spec0` (or
/// `su.spec1` after a band swap), reversing the spectrum for every band
/// the C reverses (it passes `band_num` as `rev_spec`: non-zero = reverse,
/// so both the middle and the high band are swapped).
fn At1Su::imdct(
  self : At1Su,
  q : Atrac1Decoder,
  spec_off : Int32,
  out_off : Int32,
  nbits : Int32,
  band_num : Int32,
) -> Unit {
  let transf_size = 1 << nbits
  let spec = q.spec
  if band_num != 0 {
    // rev_spec: swap the spectrum around before transforming
    let mut i = 0
    while i < transf_size / 2 {
      let a = spec[spec_off + i]
      spec[spec_off + i] = spec[spec_off + transf_size - 1 - i]
      spec[spec_off + transf_size - 1 - i] = a
      i += 1
    }
  }
  let mdct = if nbits == 5 {
    q.mdct32
  } else if nbits == 7 {
    q.mdct128
  } else {
    q.mdct256
  }
  mdct.run(self.spec0, out_off, spec, spec_off)
}

///|
/// `at1_imdct_block`: all three QMF bands of one sound unit. Returns false
/// on an invalid transform size (the C's AVERROR_INVALIDDATA).
fn At1Su::imdct_block(self : At1Su, q : Atrac1Decoder) -> Bool {
  let bands = [q.low, q.mid, q.high]
  let mut ref_pos = 0
  // the spectrum read position runs on across the three bands
  let mut pos = 0
  for band_num in 0..<AT1_QMF_BANDS {
    let band_samples = at1_samples_per_band[band_num]
    let log2_block_count = self.log2_block_count[band_num]
    let num_blocks = 1 << log2_block_count
    let mut block_size = 0
    let mut nbits = 0
    if num_blocks == 1 {
      block_size = band_samples >> log2_block_count
      nbits = at1_mdct_long_nbits[band_num] - log2_block_count
      if nbits != 5 && nbits != 7 && nbits != 8 {
        return false
      }
    } else {
      block_size = 32
      nbits = 5
    }
    let mut start_pos = 0
    // prev_buf starts at spectrum[1][ref_pos + band_samples - 16]
    let mut prev_buf_off = ref_pos + band_samples - 16
    let mut prev_buf = self.spec1
    for _ in 0..<num_blocks {
      let out_off = ref_pos + start_pos
      self.imdct(q, pos, out_off, nbits, band_num)
      // overlap and window into the band buffer
      at1_vector_fmul_window(
        bands[band_num],
        start_pos,
        prev_buf,
        prev_buf_off,
        self.spec0,
        out_off,
        16,
      )
      prev_buf = self.spec0
      prev_buf_off = out_off + 16
      start_pos += block_size
      pos += block_size
    }
    if num_blocks == 1 {
      // copy the remaining 240 samples of the band. The C overruns the
      // 256-entry low/mid band buffers by 16 floats here; those writes
      // land on the next band's buffer and are overwritten before they
      // are ever read, so they are dead data — clip them to the array.
      let band = bands[band_num]
      let band_len = band.length()
      for i in 0..<240 {
        let di = 32 + i
        if di < band_len {
          band[di] = self.spec0[ref_pos + 16 + i]
        }
      }
    }
    ref_pos += band_samples
  }
  // Swap buffers so the mdct overlap works
  let t = self.spec0
  self.spec0 = self.spec1
  self.spec1 = t
  true
}

///|
/// `at1_parse_bsm`: block size mode byte. Returns false on invalid modes.
fn At1Su::parse_bsm(self : At1Su, gb : @shared.BitReader) -> Bool {
  for i in 0..<2 {
    let tmp = gb.read(2).reinterpret_as_int()
    if (tmp & 1) != 0 {
      return false
    }
    self.log2_block_count[i] = 2 - tmp
  }
  let tmp = gb.read(2).reinterpret_as_int()
  if tmp != 0 && tmp != 3 {
    return false
  }
  self.log2_block_count[2] = 3 - tmp
  gb.skip(2)
  true
}

///|
/// `at1_unpack_dequant`: word lengths, scalefactors and the quantized
/// spectrum of one sound unit. Returns false on a bitstream overflow.
fn At1Su::unpack_dequant(
  self : At1Su,
  gb : @shared.BitReader,
  spec : Array[Float],
) -> Bool {
  let idwls : Array[Int32] = Array::make(AT1_MAX_BFU, 0)
  let idsfs : Array[Int32] = Array::make(AT1_MAX_BFU, 0)
  self.num_bfus = at1_bfu_amount_tab1[gb.read(3).reinterpret_as_int()]
  // The two `get_bits` calls sit in one expression: GCC evaluates
  // arguments right-to-left, so the 3-bit index is consumed first.
  let tab3_idx = gb.read(3).reinterpret_as_int()
  let tab2_idx = gb.read(2).reinterpret_as_int()
  let mut bits_used = self.num_bfus * 10 +
    32 +
    at1_bfu_amount_tab2[tab2_idx] +
    (at1_bfu_amount_tab3[tab3_idx] << 1)
  for i in 0..<self.num_bfus {
    idwls[i] = gb.read(4).reinterpret_as_int()
  }
  for i in 0..<self.num_bfus {
    idsfs[i] = gb.read(6).reinterpret_as_int()
  }
  for band_num in 0..<AT1_QMF_BANDS {
    for bfu_num in at1_bfu_bands_t[band_num]..<at1_bfu_bands_t[band_num + 1] {
      let num_specs = at1_specs_per_bfu[bfu_num]
      let word_len = (if idwls[bfu_num] != 0 { 1 } else { 0 }) + idwls[bfu_num]
      let scale_factor = atrac_sf_table[idsfs[bfu_num]]
      bits_used += word_len * num_specs
      if bits_used > AT1_SU_SIZE * 8 {
        return false
      }
      let pos = if self.log2_block_count[band_num] != 0 {
        at1_bfu_start_short[bfu_num]
      } else {
        at1_bfu_start_long[bfu_num]
      }
      if word_len != 0 {
        // C: `float max_quant = 1.0 / (float)((1 << (word_len - 1)) - 1);`
        // — the division runs in double and the result rounds to float32.
        let max_quant : Float = Float::from_double(
          1.0 / ((1 << (word_len - 1)) - 1).to_double(),
        )
        for i in 0..<num_specs {
          let v : Float = Float::from_double(
            at1_get_sbits(gb, word_len).to_double(),
          )
          spec[pos + i] = v * scale_factor * max_quant
        }
      } else {
        for i in 0..<num_specs {
          spec[pos + i] = 0.0
        }
      }
    }
  }
  true
}

///|
/// `at1_subband_synthesis`: stack the two QMF stages into `pOut` (512
/// samples for one channel).
fn At1Su::subband_synthesis(
  self : At1Su,
  q : Atrac1Decoder,
  pOut : Array[Float],
  out_off : Int32,
) -> Unit {
  let temp : Array[Float] = Array::make(256, 0.0)
  let iqmf_temp : Array[Float] = Array::make(512 + 46, 0.0)
  // combine low and middle bands
  atrac_iqmf(
    q.low,
    q.mid,
    0,
    0,
    128,
    temp,
    0,
    self.fst_qmf_delay,
    0,
    iqmf_temp,
  )
  // delay the high band by 39 samples
  for i in 0..<39 {
    self.last_qmf_delay[i] = self.last_qmf_delay[256 + i]
  }
  for i in 0..<256 {
    self.last_qmf_delay[39 + i] = q.high[i]
  }
  // combine (low + middle) and high bands
  atrac_iqmf(
    temp,
    self.last_qmf_delay,
    0,
    0,
    256,
    pOut,
    out_off,
    self.snd_qmf_delay,
    0,
    iqmf_temp,
  )
}

///|
/// `atrac1_decode_frame`: one packet of `212 * channels` bytes, returning
/// 512 samples per channel as planar rows (`AV_SAMPLE_FMT_FLTP`).
pub fn Atrac1Decoder::decode_frame(
  self : Atrac1Decoder,
  buf : Bytes,
) -> Result[Array[Array[Double]], String] {
  let channels = self.channels.to_int()
  if buf.length() < AT1_SU_SIZE * channels {
    return Err("atrac1: not enough data to decode")
  }
  let rows : Array[Array[Double]] = []
  for ch in 0..<channels {
    let su = self.sus[ch]
    let gb = @shared.BitReader::new(
      buf[(AT1_SU_SIZE * ch):(AT1_SU_SIZE * (ch + 1))].to_owned(),
    )
    if !su.parse_bsm(gb) {
      return Err("atrac1: invalid block size mode")
    }
    if !su.unpack_dequant(gb, self.spec) {
      return Err("atrac1: bitstream overflow")
    }
    if !su.imdct_block(self) {
      return Err("atrac1: invalid transform size")
    }
    let out : Array[Float] = Array::make(AT1_SU_SAMPLES, 0.0)
    su.subband_synthesis(self, out, 0)
    let row : Array[Double] = []
    for i in 0..<AT1_SU_SAMPLES {
      row.push(out[i].to_double())
    }
    rows.push(row)
  }
  Ok(rows)
}

///|
/// `ff_vector_fmul_window` (float_dsp.c). Native/wasm run the v128 kernel
/// that matches the x86 asm bit-for-bit; other targets fall back to the
/// scalar transcription.
#cfg(any(target="native", target="wasm"))
fn at1_vector_fmul_window(
  dst : Array[Float],
  dst_off : Int32,
  src0 : Array[Float],
  s0_off : Int32,
  src1 : Array[Float],
  s1_off : Int32,
  len : Int32,
) -> Unit {
  @float_dsp_v128.vector_fmul_window_v128(
    dst, dst_off, src0, s0_off, src1, s1_off, at1_sine_32, 0, len,
  )
}

///|
#cfg(not(any(target="native", target="wasm")))
fn at1_vector_fmul_window(
  dst : Array[Float],
  dst_off : Int32,
  src0 : Array[Float],
  s0_off : Int32,
  src1 : Array[Float],
  s1_off : Int32,
  len : Int32,
) -> Unit {
  // C: dst += len; win += len; src0 += len; loop i = -len..-1, j = len-1..0
  for i = 0; i < len; i = i + 1 {
    let ic = -len + i
    let j = len - 1 - i
    let s0 = src0[s0_off + len + ic]
    let s1 = src1[s1_off + j]
    let wi = at1_sine_32[len + ic]
    let wj = at1_sine_32[len + j]
    dst[dst_off + len + ic] = s0 * wj - s1 * wi
    dst[dst_off + len + j] = s0 * wi + s1 * wj
  }
}
