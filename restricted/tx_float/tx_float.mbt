///|
/// Float-domain av_tx building blocks shared by the patent-free audio
/// decoders (the ATRAC family): the split-radix FFT and the inverse MDCT
/// of `libavutil/tx_template.c` instantiated with TX_FLOAT
/// (RESCALE(x)=(float)x, FOLD(a,b)=a+b, CMUL=plain float32 madd).
///
/// Fidelity: the transforms are evaluated in float32 like the C, but the
/// x86-64 reference build runs the inverse MDCT as `ff_tx_mdct_inv_avx2`
/// with assembly sub transforms (`fft16_asm_fma3`, `fft_sr_asm_avx2`)
/// whose rounding order this scalar port does not reproduce. Its output
/// therefore differs from the reference's by float32 rounding noise: at
/// most 1 LSB as s16 on the ATRAC1 FATE samples (see
/// `restricted/format_decode/atrac1_realdata_test.mbt`).
///
/// FFmpeg n9.0.3 sources: libavutil/tx_template.c and libavutil/tx.c.
/// Copyright (c) Lynne; Copyright (c) 2008 Loren Merritt; Copyright (c)
/// 2002 Fabrice Bellard. Partly based on libdjbfft by D. J. Bernstein.
/// MoonBit adaptation, 2026-12-10. LGPL-2.1-or-later. Distributed WITHOUT
/// ANY WARRANTY. See the GNU Lesser General Public License for details.

///|
/// `fmaddsubps`: one rounding of `a*b ± c` (even lanes `+`, odd lanes `-`),
/// the rounding of the twiddle rotations in the asm kernels (the float32
/// product is exact in double, so one rounding of `a*b+c` in double equals
/// the hardware FMA).
fn txf_fma_add(a : Float, b : Float, c : Float) -> Float {
  Float::from_double(a.to_double() * b.to_double() + c.to_double())
}

///|
fn txf_fma_sub(a : Float, b : Float, c : Float) -> Float {
  Float::from_double(a.to_double() * b.to_double() - c.to_double())
}

///|
/// Plain float32 complex multiply, no FMA (`CMUL`, tx_priv.h TX_FLOAT).
fn txf_cmul(
  are : Float,
  aim : Float,
  bre : Float,
  bim : Float,
) -> (Float, Float) {
  let dre = are * bre - aim * bim
  let dim = are * bim + aim * bre
  (dre, dim)
}

///|
/// Float `SR_TABLE(len)`: len/4+1 entries of `RESCALE(cos(i * 2*PI/len))`,
/// the last entry zero.
fn txf_sr_table(len : Int32) -> FixedArray[Float] {
  let freq = 2.0 * @math.PI / len.to_double()
  let n = len / 4
  let tab : FixedArray[Float] = FixedArray::make(n + 1, 0.0)
  for i = 0; i < n; i = i + 1 {
    tab[i] = Float::from_double(@math.cos(i.to_double() * freq))
  }
  tab[n] = 0.0
  tab
}

///|
/// Complex FFT working arrays in float32 (re/im pairs) with the same
/// concatenated split-radix twiddle tables as the E-AC-3 variant,
/// extended to len 512.
priv struct TxFft {
  re : FixedArray[Float]
  im : FixedArray[Float]
  tab : FixedArray[Float]
  tab8_off : Int32
  tab16_off : Int32
  tab32_off : Int32
  tab64_off : Int32
  tab128_off : Int32
  tab256_off : Int32
  tab512_off : Int32
}

///|
fn TxFft::new(len : Int32) -> TxFft {
  let tab8 = txf_sr_table(8)
  let tab16 = txf_sr_table(16)
  let tab32 = txf_sr_table(32)
  let tab64 = txf_sr_table(64)
  let tab128 = txf_sr_table(128)
  let tab256 = txf_sr_table(256)
  let tab512 = txf_sr_table(512)
  let total = tab8.length() +
    tab16.length() +
    tab32.length() +
    tab64.length() +
    tab128.length() +
    tab256.length() +
    tab512.length()
  let tab : FixedArray[Float] = FixedArray::make(total, 0.0)
  let mut o = 0
  let off8 = o
  for v in tab8 {
    tab[o] = v
    o += 1
  }
  let off16 = o
  for v in tab16 {
    tab[o] = v
    o += 1
  }
  let off32 = o
  for v in tab32 {
    tab[o] = v
    o += 1
  }
  let off64 = o
  for v in tab64 {
    tab[o] = v
    o += 1
  }
  let off128 = o
  for v in tab128 {
    tab[o] = v
    o += 1
  }
  let off256 = o
  for v in tab256 {
    tab[o] = v
    o += 1
  }
  let off512 = o
  for v in tab512 {
    tab[o] = v
    o += 1
  }
  ignore(off8)
  {
    re: FixedArray::make(len, 0.0),
    im: FixedArray::make(len, 0.0),
    tab,
    tab8_off: off8,
    tab16_off: off16,
    tab32_off: off32,
    tab64_off: off64,
    tab128_off: off128,
    tab256_off: off256,
    tab512_off: off512,
  }
}

///|
/// Float `BUTTERFLIES(a0, a1, a2, a3)` with running t1/t2/t5/t6.
fn TxFft::butterflies(
  self : TxFft,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  t1 : Float,
  t2 : Float,
  t5 : Float,
  t6 : Float,
) -> Unit {
  let re = self.re
  let im = self.im
  let r0 = re[a0]
  let i0 = im[a0]
  let r1 = re[a1]
  let i1 = im[a1]
  let t3 = t5 - t1
  let t5n = t5 + t1
  re[a2] = r0 - t5n
  re[a0] = r0 + t5n
  im[a3] = i1 - t3
  im[a1] = i1 + t3
  let t4 = t2 - t6
  let t6n = t2 + t6
  re[a3] = r1 - t4
  re[a1] = r1 + t4
  im[a2] = i0 - t6n
  im[a0] = i0 + t6n
}

///|
/// Split-radix twiddle rotation with the asm's FMA rounding variants:
/// FFT16 rounds the cosine product before fusing the sine product, the
/// larger combines fuse the cosine product, and the FFT16 diagonal
/// rotation factors out the common twiddle.
fn TxFft::transform(
  self : TxFft,
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  wre : Float,
  wim : Float,
  small~ : Bool = false,
  diagonal~ : Bool = false,
) -> Unit {
  let re = self.re
  let im = self.im
  let (t1, t2, t5, t6) = if diagonal {
    (
      (re[a2] + im[a2]) * wre,
      (im[a2] - re[a2]) * wre,
      (re[a3] - im[a3]) * wre,
      (im[a3] + re[a3]) * wre,
    )
  } else if small {
    (
      txf_fma_add(im[a2], wim, re[a2] * wre),
      txf_fma_sub(-re[a2], wim, -im[a2] * wre),
      txf_fma_add(-im[a3], wim, re[a3] * wre),
      txf_fma_sub(re[a3], wim, -im[a3] * wre),
    )
  } else {
    (
      txf_fma_add(re[a2], wre, im[a2] * wim),
      txf_fma_add(im[a2], wre, -re[a2] * wim),
      txf_fma_sub(re[a3], wre, im[a3] * wim),
      txf_fma_add(im[a3], wre, re[a3] * wim),
    )
  }
  self.butterflies(a0, a1, a2, a3, t1, t2, t5, t6)
}

///|
/// Float `fft4_ns` at base offset `o`.
fn TxFft::fft4(self : TxFft, o : Int32) -> Unit {
  let re = self.re
  let im = self.im
  let t3 = re[o] - re[o + 1]
  let t1 = re[o] + re[o + 1]
  let t8 = re[o + 3] - re[o + 2]
  let t6 = re[o + 3] + re[o + 2]
  let d2re = t1 - t6
  let d0re = t1 + t6
  let t4 = im[o] - im[o + 1]
  let t2 = im[o] + im[o + 1]
  let t7 = im[o + 2] - im[o + 3]
  let t5 = im[o + 2] + im[o + 3]
  let d3im = t4 - t8
  let d1im = t4 + t8
  let d3re = t3 - t7
  let d1re = t3 + t7
  let d2im = t2 - t5
  let d0im = t2 + t5
  re[o + 2] = d2re
  re[o] = d0re
  im[o + 3] = d3im
  im[o + 1] = d1im
  re[o + 3] = d3re
  re[o + 1] = d1re
  im[o + 2] = d2im
  im[o] = d0im
}

///|
/// Float `fft8_ns` at base offset `o`.
fn TxFft::fft8(self : TxFft, o : Int32, diagonal~ : Bool = false) -> Unit {
  let re = self.re
  let im = self.im
  let cos = self.tab[self.tab8_off + 1]
  self.fft4(o)
  let t1 = re[o + 4] + re[o + 5]
  let t2 = im[o + 4] + im[o + 5]
  let t5 = re[o + 6] + re[o + 7]
  let t6 = im[o + 6] + im[o + 7]
  re[o + 5] = re[o + 4] - re[o + 5]
  im[o + 5] = im[o + 4] - im[o + 5]
  re[o + 7] = re[o + 6] - re[o + 7]
  im[o + 7] = im[o + 6] - im[o + 7]
  self.butterflies(o, o + 2, o + 4, o + 6, t1, t2, t5, t6)
  let (t1, t2) = if diagonal {
    ((re[o + 5] + im[o + 5]) * cos, (im[o + 5] - re[o + 5]) * cos)
  } else {
    txf_cmul(re[o + 5], im[o + 5], cos, -cos)
  }
  let (t5, t6) = if diagonal {
    ((re[o + 7] - im[o + 7]) * cos, (im[o + 7] + re[o + 7]) * cos)
  } else {
    txf_cmul(re[o + 7], im[o + 7], cos, cos)
  }
  self.butterflies(o + 1, o + 3, o + 5, o + 7, t1, t2, t5, t6)
}

///|
/// Float `fft16_ns` at base offset `o`.
fn TxFft::fft16(self : TxFft, o : Int32) -> Unit {
  let re = self.re
  let im = self.im
  let co = self.tab16_off
  self.fft8(o, diagonal=true)
  self.fft4(o + 8)
  self.fft4(o + 12)
  let t1 = re[o + 8]
  let t2 = im[o + 8]
  let t5 = re[o + 12]
  let t6 = im[o + 12]
  self.butterflies(o, o + 4, o + 8, o + 12, t1, t2, t5, t6)
  self.transform(
    o + 2,
    o + 6,
    o + 10,
    o + 14,
    self.tab[co + 2],
    diagonal=true,
    self.tab[co + 2],
  )
  self.transform(
    o + 1,
    o + 5,
    o + 9,
    o + 13,
    self.tab[co + 1],
    self.tab[co + 3],
    small=true,
  )
  self.transform(
    o + 3,
    o + 7,
    o + 11,
    o + 15,
    self.tab[co + 3],
    self.tab[co + 1],
    small=true,
  )
}

///|
/// Float `fft_sr_combine(z, cos, len)` at base offset `zo`, table offset
/// `co` (same iteration order as the E-AC-3 variant).
fn TxFft::combine(
  self : TxFft,
  zo : Int32,
  co : Int32,
  len : Int32,
) -> Unit {
  let o1 = 2 * len
  let o2 = 4 * len
  let o3 = 6 * len
  let tab = self.tab
  let mut w = co + o1 - 7
  let mut c = co
  let mut i = 0
  while i < 2 * len {
    self.transform(zo + i, zo + o1 + i, zo + o2 + i, zo + o3 + i, tab[c], tab[w + 7])
    self.transform(
      zo + i + 2,
      zo + o1 + i + 2,
      zo + o2 + i + 2,
      zo + o3 + i + 2,
      tab[c + 2],
      tab[w + 5],
    )
    self.transform(
      zo + i + 4,
      zo + o1 + i + 4,
      zo + o2 + i + 4,
      zo + o3 + i + 4,
      tab[c + 4],
      tab[w + 3],
    )
    self.transform(
      zo + i + 6,
      zo + o1 + i + 6,
      zo + o2 + i + 6,
      zo + o3 + i + 6,
      tab[c + 6],
      tab[w + 1],
    )
    self.transform(
      zo + i + 1,
      zo + o1 + i + 1,
      zo + o2 + i + 1,
      zo + o3 + i + 1,
      tab[c + 1],
      tab[w + 6],
    )
    self.transform(
      zo + i + 3,
      zo + o1 + i + 3,
      zo + o2 + i + 3,
      zo + o3 + i + 3,
      tab[c + 3],
      tab[w + 4],
    )
    self.transform(
      zo + i + 5,
      zo + o1 + i + 5,
      zo + o2 + i + 5,
      zo + o3 + i + 5,
      tab[c + 5],
      tab[w + 2],
    )
    self.transform(
      zo + i + 7,
      zo + o1 + i + 7,
      zo + o2 + i + 7,
      zo + o3 + i + 7,
      tab[c + 7],
      tab[w],
    )
    i += 8
    c += 8
    w -= 8
  }
}

///|
/// Float `fft32_ns` at base offset `o`.
fn TxFft::fft32(self : TxFft, o : Int32) -> Unit {
  self.fft16(o)
  self.fft8(o + 16)
  self.fft8(o + 24)
  self.combine(o, self.tab32_off, 4)
}

///|
/// Float `fft64_ns` at base offset `o`.
fn TxFft::fft64(self : TxFft, o : Int32) -> Unit {
  self.fft32(o)
  self.fft16(o + 32)
  self.fft16(o + 48)
  self.combine(o, self.tab64_off, 8)
}

///|
/// Float `fft128_ns` at base offset `o`.
fn TxFft::fft128(self : TxFft, o : Int32) -> Unit {
  self.fft64(o)
  self.fft32(o + 64)
  self.fft32(o + 96)
  self.combine(o, self.tab128_off, 16)
}

///|
/// Float `fft256_ns` at base offset `o`.
fn TxFft::fft256(self : TxFft, o : Int32) -> Unit {
  self.fft128(o)
  self.fft64(o + 128)
  self.fft64(o + 192)
  self.combine(o, self.tab256_off, 32)
}

///|
/// Float `fft512_ns` at base offset `o`.
fn TxFft::fft512(self : TxFft, o : Int32) -> Unit {
  self.fft256(o)
  self.fft128(o + 256)
  self.fft128(o + 384)
  self.combine(o, self.tab512_off, 64)
}

///|
/// Dispatch an in-place NS FFT of the given size at base offset 0.
fn TxFft::run(self : TxFft, n : Int32) -> Unit {
  match n {
    8 => self.fft8(0)
    16 => self.fft16(0)
    32 => self.fft32(0)
    64 => self.fft64(0)
    128 => self.fft128(0)
    256 => self.fft256(0)
    512 => self.fft512(0)
    _ => abort("tx_float: unsupported FFT size")
  }
}

///|
/// `split_radix_permutation(i, len, inv)` (libavutil/tx.c). The odd branch
/// halves `len` once more before the term correction and the recursion.
fn txf_split_radix_permutation(i : Int32, len : Int32, inv : Bool) -> Int32 {
  let half = len >> 1
  if half <= 1 {
    return i & 1
  }
  if (i & half) == 0 {
    return txf_split_radix_permutation(i, half, inv) * 2
  }
  let quarter = half >> 1
  let nb = (if (i & quarter) == 0 { 1 } else { 0 }) ^
    (if inv { 1 } else { 0 })
  txf_split_radix_permutation(i, quarter, inv) * 4 + 1 - 2 * nb
}

///|
/// Inverse MDCT (`AV_TX_FLOAT_MDCT` with inv=1, half-length): `len` real
/// spectral floats in, `len` time-domain floats out, times `|scale|`.
///
/// Layout follows the x86 `ff_tx_mdct_inv_avx2` path: the pre-rotation
/// scatters its results through the inverse split-radix revtab
/// (`tx_float_init.c`: `map[map[i]] = i`), so the `_ns` FFT runs without a
/// shuffle of its own; the exponent table is `ff_tx_mdct_gen_exp` with the
/// pre-table applied (a negative scale shifts theta by len/2); and the
/// pre/post rotations keep the asm's `fmaddsub` single rounding.
pub struct TxMdctInv {
  priv fft : TxFft
  priv exp : FixedArray[(Float, Float)]
  priv map : FixedArray[Int32]
  priv len : Int32
  priv len2 : Int32
  priv len4 : Int32
}

///|
pub fn TxMdctInv::new(len : Int32, scale : Double) -> TxMdctInv {
  let len2 = len >> 1
  let len4 = len >> 2
  // Inverse revtab: the pre-rotation's `i`-th result lands in slot map[i]
  // (-perm(i) & (len2 - 1)), the slot the `_ns` FFT chain reads it from.
  let map : FixedArray[Int32] = FixedArray::make(len2, 0)
  for i = 0; i < len2; i = i + 1 {
    let p = txf_split_radix_permutation(i, len2, false)
    map[-p & (len2 - 1)] = i
  }
  // ff_tx_mdct_gen_exp raw half at [len2, len). Negative scale folds
  // sqrt(|scale|) and shifts theta by len2.
  let neg = scale < 0.0
  let theta = (if neg { len2.to_double() } else { 0.0 }) + 1.0 / 8.0
  let s = Float::from_double((scale.abs()).sqrt())
  let exp : FixedArray[(Float, Float)] = FixedArray::make(len2 * 2, (0.0, 0.0))
  for i = 0; i < len2; i = i + 1 {
    let alpha = @math.PI / 2.0 * (i.to_double() + theta) / len2.to_double()
    exp[len2 + i] =
      (Float::from_double(@math.cos(alpha) * s.to_double()),
      Float::from_double(@math.sin(alpha) * s.to_double()))
  }
  {
    fft: TxFft::new(len2),
    exp,
    map,
    len,
    len2,
    len4,
  }
}

///|
/// Run the inverse MDCT: `src` holds `len` spectral floats (the codec's
/// flat spectral packing, read exactly as the C reads it), `dst` receives
/// `len` time-domain floats at `dst_off`.
pub fn TxMdctInv::run(
  self : TxMdctInv,
  dst : Array[Float],
  dst_off : Int32,
  src : Array[Float],
  src_off : Int32,
) -> Unit {
  let fft = self.fft
  let zr = fft.re
  let zi = fft.im
  let len = self.len
  let len2 = self.len2
  // Pre-rotation: slot i reads tmp.re = src[len-1-2i], tmp.im = src[2i]
  // and twiddles with exp_raw[i]. Results land scattered through the FFT's
  // working order. The second product of each lane is a separate rounded
  // multiply in the asm (`mulps`) and the add/sub is fused (`fmaddsub`).
  let exp = self.exp
  let map = self.map
  let wr : FixedArray[Float] = FixedArray::make(len2, 0.0)
  let wi : FixedArray[Float] = FixedArray::make(len2, 0.0)
  for i = 0; i < len2; i = i + 1 {
    let k = 2 * i
    let tre = src[src_off + len - 1 - k]
    let tim = src[src_off + k]
    let (ere, eim) = exp[len2 + i]
    let pre = tim * eim
    let preu = tre * eim
    wr[map[i]] = txf_fma_sub(tre, ere, pre)
    wi[map[i]] = txf_fma_add(tim, ere, preu)
  }
  // Inverse FFT via conjugate pairs: exact sign flips, no rounding cost.
  for i = 0; i < len2; i = i + 1 {
    zi[i] = -wi[i]
    zr[i] = wr[i]
  }
  fft.run(len2)
  for i = 0; i < len2; i = i + 1 {
    zi[i] = -zi[i]
  }
  // Post-rotation: raw table slots [len2 + len4, len2 + len2); source
  // pairs swap re/im and the twiddle reads (im, re) of the raw table.
  let mut i = 0
  while i < self.len4 {
    let i0 = self.len4 + i
    let i1 = self.len4 - i - 1
    let s1re = zi[i1]
    let s1im = zr[i1]
    let s0re = zi[i0]
    let s0im = zr[i0]
    let (e1re, e1im) = exp[len2 + i1]
    let (e0re, e0im) = exp[len2 + i0]
    let (d1re, d1im) = txf_cmul(s1re, s1im, e1im, e1re)
    let (d0re, d0im) = txf_cmul(s0re, s0im, e0im, e0re)
    zr[i1] = d1re
    zi[i0] = d1im
    zr[i0] = d0re
    zi[i1] = d0im
    i += 1
  }
  // Interleave to output (the asm writes the complex pairs back into the
  // output buffer as {re, im} pairs).
  for i = 0; i < len2; i = i + 1 {
    dst[dst_off + 2 * i] = zr[i]
    dst[dst_off + 2 * i + 1] = zi[i]
  }
}
