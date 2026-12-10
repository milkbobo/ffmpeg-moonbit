// Float-domain av_tx building blocks for the E-AC-3 encoder: the float
// instances of `ff_tx_fft_sr_combine`, the split-radix twiddle tables and
// the forward MDCT for len=256 (libavutil/tx_template.c instantiated with
// TX_FLOAT: RESCALE(x)=(float)x, FOLD(a,b)=a+b, CMUL=plain float32 madd).
// The FFT follows the operation order of the x86 AVX2/FMA3 reference
// in `libavutil/x86/tx_float.asm`. The MDCT rotations use scalar CMUL.
//
// FFmpeg n9.0.3 sources: libavutil/tx_template.c, libavutil/x86/tx_float.asm
// and libavcodec/kbdwin.c.
// Copyright (c) Lynne
// Copyright (c) 2008 Loren Merritt
// Copyright (c) 2002 Fabrice Bellard
// The FFT is partly based on libdjbfft by D. J. Bernstein.
// MoonBit adaptation, 2026-12-10. LGPL-2.1-or-later. Distributed WITHOUT
// ANY WARRANTY. See the GNU Lesser General Public License for details.

///|
/// `ff_kbd_window_init(window, alpha, n)` with float32 output: identical
/// double-precision computation to the fixed variant, only without the
/// `lrintf(fwin * (1 << 22))` quantization step.
fn ac3_kbd_window_float(alpha : Double, n : Int32) -> FixedArray[Float] {
  let half = n / 2
  let alpha2 = 4.0 *
    (alpha * @math.PI / n.to_double()) *
    (alpha * @math.PI / n.to_double())
  let temp : FixedArray[Double] = FixedArray::make(half + 1, 0.0)
  let mut scale = 0.0
  for i = 0; i <= half; i = i + 1 {
    let t = i.to_double() * (n - i).to_double() * alpha2
    temp[i] = ac3_bessel_i0(t.sqrt())
    let w = if i != 0 && i != half { 2.0 } else { 1.0 }
    scale += temp[i] * w
  }
  scale = 1.0 / (scale + 1.0)
  let win : FixedArray[Float] = FixedArray::make(n, 0.0)
  let mut sum = 0.0
  for i = 0; i <= half; i = i + 1 {
    sum += temp[i]
    win[i] = Float::from_double((sum * scale).sqrt())
  }
  for i = half + 1; i < n; i = i + 1 {
    sum += temp[n - i]
    win[i] = Float::from_double((sum * scale).sqrt())
  }
  win
}

///|
/// Float `SR_TABLE(len)`: len/4+1 entries of `RESCALE(cos(i * 2*PI/len))`,
/// the last entry zero. RESCALE in the float instance is the implicit
/// double-to-float conversion.
fn ac3_tx_sr_table_float(len : Int32) -> FixedArray[Float] {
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
/// Float `ff_tx_mdct_gen_exp` (scale_d = -1, forward, len4 = 128). */
fn ac3_tx_mdct_exp_float() -> FixedArray[(Float, Float)] {
  let len4 = 128
  let theta = len4.to_double() + 1.0 / 8.0
  // ff_tx_mdct_gen_exp: the caller's scale (-2.0/512 for the AC-3 forward
  // MDCT) is folded into the table as sqrt(|scale_d|).
  let scale = (2.0 / 512.0).sqrt()
  let tab : FixedArray[(Float, Float)] = FixedArray::make(len4, (0.0, 0.0))
  for i = 0; i < len4; i = i + 1 {
    let alpha = @math.PI / 2.0 * (i.to_double() + theta) / len4.to_double()
    tab[i] = (
      Float::from_double(@math.cos(alpha) * scale),
      Float::from_double(@math.sin(alpha) * scale),
    )
  }
  tab
}

///|
/// Float `CMUL(dre, dim, are, aim, bre, bim)`: plain float32 multiply-add,
/// no FMA (tx_priv.h TX_FLOAT branch). */
fn ac3_tx_cmul_f(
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
/// Complex FFT working arrays in float32 (re/im pairs) with the same
/// concatenated split-radix twiddle tables as the fixed variant. */
priv struct Ac3FftF {
  re : FixedArray[Float]
  im : FixedArray[Float]
  tab : FixedArray[Float]
  tab8_off : Int32
  tab16_off : Int32
  tab32_off : Int32
  tab64_off : Int32
  tab128_off : Int32
}

///|
/// Build the concatenated split-radix tables (3 + 5 + 9 + 17 + 33 entries). */
fn Ac3FftF::new(len : Int32) -> Ac3FftF {
  let tab8 = ac3_tx_sr_table_float(8)
  let tab16 = ac3_tx_sr_table_float(16)
  let tab32 = ac3_tx_sr_table_float(32)
  let tab64 = ac3_tx_sr_table_float(64)
  let tab128 = ac3_tx_sr_table_float(128)
  let total = tab8.length() +
    tab16.length() +
    tab32.length() +
    tab64.length() +
    tab128.length()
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
  }
}

///|
/// Float `BUTTERFLIES(a0, a1, a2, a3)` with running t1/t2/t5/t6. */
fn Ac3FftF::butterflies(
  self : Ac3FftF,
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
/// Split-radix twiddle rotation. FFT16 rounds the cosine product before
/// fusing the sine product. The larger combines fuse the cosine product.
/// The FFT16 diagonal rotation factors out the common twiddle.
fn Ac3FftF::transform(
  self : Ac3FftF,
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
      ac3_fft_fma(im[a2], wim, re[a2] * wre),
      ac3_fft_fma(-re[a2], wim, im[a2] * wre),
      ac3_fft_fma(-im[a3], wim, re[a3] * wre),
      ac3_fft_fma(re[a3], wim, im[a3] * wre),
    )
  } else {
    (
      ac3_fft_fma(re[a2], wre, im[a2] * wim),
      ac3_fft_fma(im[a2], wre, -re[a2] * wim),
      ac3_fft_fma(re[a3], wre, -im[a3] * wim),
      ac3_fft_fma(im[a3], wre, re[a3] * wim),
    )
  }
  self.butterflies(a0, a1, a2, a3, t1, t2, t5, t6)
}

///|
fn ac3_fft_fma(a : Float, b : Float, c : Float) -> Float {
  Float::from_double(a.to_double() * b.to_double() + c.to_double())
}

///|
/// Float `fft4_ns` at base offset `o`. */
fn Ac3FftF::fft4(self : Ac3FftF, o : Int32) -> Unit {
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
/// Float `fft8_ns` at base offset `o`. */
fn Ac3FftF::fft8(self : Ac3FftF, o : Int32, diagonal~ : Bool = false) -> Unit {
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
    ac3_tx_cmul_f(re[o + 5], im[o + 5], cos, -cos)
  }
  let (t5, t6) = if diagonal {
    ((re[o + 7] - im[o + 7]) * cos, (im[o + 7] + re[o + 7]) * cos)
  } else {
    ac3_tx_cmul_f(re[o + 7], im[o + 7], cos, cos)
  }
  self.butterflies(o + 1, o + 3, o + 5, o + 7, t1, t2, t5, t6)
}

///|
/// Float `fft16_ns` at base offset `o`. */
fn Ac3FftF::fft16(self : Ac3FftF, o : Int32) -> Unit {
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
/// `co` (same iteration order as the fixed variant). */
fn Ac3FftF::combine(
  self : Ac3FftF,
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
    self.transform(
      zo + i,
      zo + o1 + i,
      zo + o2 + i,
      zo + o3 + i,
      tab[c],
      tab[w + 7],
    )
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
/// Float `fft32_ns` at base offset `o`. */
fn Ac3FftF::fft32(self : Ac3FftF, o : Int32) -> Unit {
  self.fft16(o)
  self.fft8(o + 16)
  self.fft8(o + 24)
  self.combine(o, self.tab32_off, 4)
}

///|
/// Float `fft64_ns` at base offset `o`. */
fn Ac3FftF::fft64(self : Ac3FftF, o : Int32) -> Unit {
  self.fft32(o)
  self.fft16(o + 32)
  self.fft16(o + 48)
  self.combine(o, self.tab64_off, 8)
}

///|
/// Float `fft128_ns` (in-place over the whole 128-point array). */
fn Ac3FftF::fft128(self : Ac3FftF) -> Unit {
  self.fft64(0)
  self.fft32(64)
  self.fft32(96)
  self.combine(0, self.tab128_off, 16)
}

///|
/// Float forward MDCT for len=256: 512 windowed samples in, 256 float
/// coefficients out. Same folding / pre-reindexing / post-twiddle stages
/// as the fixed variant (`ff_tx_mdct_fwd`). */
priv struct Ac3MdctF {
  fft : Ac3FftF
  exp : FixedArray[(Float, Float)]
  map : FixedArray[Int32]
}

///|
fn Ac3MdctF::new() -> Ac3MdctF {
  {
    fft: Ac3FftF::new(128),
    exp: ac3_tx_mdct_exp_float(),
    map: ac3_tx_fft128_map(),
  }
}

///|
fn Ac3MdctF::run(
  self : Ac3MdctF,
  dst : FixedArray[Float],
  src : FixedArray[Float],
) -> Unit {
  let fft = self.fft
  let re = fft.re
  let im = fft.im
  // Folding and pre-reindexing
  for i = 0; i < 128; i = i + 1 {
    let k = 2 * i
    let idx = self.map[i]
    let tre = if k < 128 {
      -src[128 + k] + src[127 - k]
    } else {
      -src[128 + k] - src[639 - k]
    }
    let tim = if k < 128 {
      -src[384 + k] - src[383 - k]
    } else {
      src[k - 128] - src[383 - k]
    }
    let (dre, dim) = ac3_tx_cmul_f(tre, tim, self.exp[i].0, self.exp[i].1)
    im[idx] = dre
    re[idx] = dim
  }
  fft.fft128()
  // Post-twiddle
  let exp = self.exp
  for i = 0; i < 64; i = i + 1 {
    let i0 = 64 + i
    let i1 = 64 - i - 1
    let s1re = re[i1]
    let s1im = im[i1]
    let s0re = re[i0]
    let s0im = im[i0]
    let (d0re, d0im) = ac3_tx_cmul_f(s0re, s0im, exp[i0].1, exp[i0].0)
    dst[2 * i1 + 1] = d0re
    dst[2 * i0] = d0im
    let (d1re, d1im) = ac3_tx_cmul_f(s1re, s1im, exp[i1].1, exp[i1].0)
    dst[2 * i0 + 1] = d1re
    dst[2 * i1] = d1im
  }
}
