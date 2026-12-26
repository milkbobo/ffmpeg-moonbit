// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// The `av_tx` FFT codelets used by the WMA Voice averaging projection
/// filter, ported bit for bit from FFmpeg 9.0.3 `libavutil/tx_template.c`
/// (the C codelets the reference picks with SIMD disabled): the power-of-two
/// split-radix codelets `fft4/8/16/32/64_ns`, and the odd factors `fft5`,
/// `fft7`, `fft9` plus the naive 13-point DFT.
/// Copyright (c) Lynne
/// Copyright (c) 2008 Loren Merritt
/// Copyright (c) 2002 Fabrice Bellard
///
/// Original FFmpeg code is LGPL-2.1-or-later. Every step is a float
/// operation in the same order as the C. Complex values are kept as separate
/// real/imaginary arrays; a codelet reads all of its inputs before it
/// writes, so the in-place calls of the split-radix codelets stay exact.

///|
let wmavoice_pi : Double = 3.14159265358979323846

///|
fn wmavoice_tx_cos(angle : Double) -> Float {
  Float::from_double(@math.cos(angle))
}

///|
fn wmavoice_tx_sin(angle : Double) -> Float {
  Float::from_double(@math.sin(angle))
}

///|
/// `ff_tx_init_tab_##len` for a power-of-two length: `cos(i * 2PI/len)` for
/// `i < len/4`, then 0.
fn wmavoice_tx_pow2_tab(len : Int32) -> FixedArray[Float] {
  let freq = 2.0 * wmavoice_pi / len.to_double()
  FixedArray::makei(len / 4 + 1, i => {
    if i < len / 4 {
      wmavoice_tx_cos(i.to_double() * freq)
    } else {
      0.0
    }
  })
}

///|
let wmavoice_tx_tab_8 : FixedArray[Float] = [
  wmavoice_tx_cos(0.0 * 2.0 * wmavoice_pi / 8.0),
  wmavoice_tx_cos(1.0 * 2.0 * wmavoice_pi / 8.0),
  0.0,
]

///|
let wmavoice_tx_tab_16 : FixedArray[Float] = [
  wmavoice_tx_cos(0.0 * 2.0 * wmavoice_pi / 16.0),
  wmavoice_tx_cos(1.0 * 2.0 * wmavoice_pi / 16.0),
  wmavoice_tx_cos(2.0 * 2.0 * wmavoice_pi / 16.0),
  wmavoice_tx_cos(3.0 * 2.0 * wmavoice_pi / 16.0),
  0.0,
]

///|
let wmavoice_tx_tab_32 : FixedArray[Float] = wmavoice_tx_pow2_tab(32)

///|
let wmavoice_tx_tab_64 : FixedArray[Float] = wmavoice_tx_pow2_tab(64)

///|
/// `ff_tx_tab_53`: the 5-point constants followed by the 3-point ones.
let wmavoice_tx_tab_53 : FixedArray[Float] = [
  wmavoice_tx_cos(2.0 * wmavoice_pi / 5.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 5.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 10.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 10.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 5.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 5.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 10.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 10.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 12.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 12.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 6.0),
  wmavoice_tx_cos(8.0 * wmavoice_pi / 6.0),
]

///|
/// `ff_tx_tab_7`, as `(re, im)` pairs of three complex constants.
let wmavoice_tx_tab_7 : FixedArray[Float] = [
  wmavoice_tx_cos(2.0 * wmavoice_pi / 7.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 7.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 28.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 28.0),
  wmavoice_tx_cos(2.0 * wmavoice_pi / 14.0),
  wmavoice_tx_sin(2.0 * wmavoice_pi / 14.0),
]

///|
/// `ff_tx_init_tab_9`.
fn wmavoice_tx_make_tab_9() -> FixedArray[Float] {
  let tab : FixedArray[Float] = FixedArray::make(8, 0.0)
  tab[0] = wmavoice_tx_cos(2.0 * wmavoice_pi / 3.0)
  tab[1] = wmavoice_tx_sin(2.0 * wmavoice_pi / 3.0)
  tab[2] = wmavoice_tx_cos(2.0 * wmavoice_pi / 9.0)
  tab[3] = wmavoice_tx_sin(2.0 * wmavoice_pi / 9.0)
  tab[4] = wmavoice_tx_cos(2.0 * wmavoice_pi / 36.0)
  tab[5] = wmavoice_tx_sin(2.0 * wmavoice_pi / 36.0)
  // The last pair is a float sum, not a fresh cosine.
  tab[6] = tab[2] + tab[5]
  tab[7] = tab[3] - tab[4]
  tab
}

///|
let wmavoice_tx_tab_9 : FixedArray[Float] = wmavoice_tx_make_tab_9()

///|
/// The `exp` table of `fft_naive_small(13)` for a forward transform: entry
/// `i * j` is `(cos(phase*i*j), sin(phase*i*j))` with `phase = -2PI/13`.
fn wmavoice_tx_make_exp_13() -> FixedArray[Float] {
  let phase = -2.0 * wmavoice_pi / 13.0
  let tab : FixedArray[Float] = FixedArray::make(13 * 13 * 2, 0.0)
  for i in 0..<13 {
    for j in 0..<13 {
      // `phase*i*j` associates as `((phase*i)*j)` in the C.
      let factor = phase * i.to_double() * j.to_double()
      tab[i * j * 2] = wmavoice_tx_cos(factor)
      tab[i * j * 2 + 1] = wmavoice_tx_sin(factor)
    }
  }
  tab
}

///|
let wmavoice_tx_exp_13 : FixedArray[Float] = wmavoice_tx_make_exp_13()

// ---------------------------------------------------------------------------
// power-of-two split-radix codelets
// ---------------------------------------------------------------------------

///|
/// `BUTTERFLIES(a0, a1, a2, a3)` with the twiddled `t1, t2, t5, t6`.
fn wmavoice_tx_butterflies(
  re : Array[Float],
  im : Array[Float],
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  t1 : Float,
  t2 : Float,
  t5 : Float,
  t6 : Float,
) -> Unit {
  let r0 = re[a0]
  let i0 = im[a0]
  let r1 = re[a1]
  let i1 = im[a1]
  let t3 = t5 - t1
  let t5 = t5 + t1
  re[a2] = r0 - t5
  re[a0] = r0 + t5
  im[a3] = i1 - t3
  im[a1] = i1 + t3
  let t4 = t2 - t6
  let t6 = t2 + t6
  re[a3] = r1 - t4
  re[a1] = r1 + t4
  im[a2] = i0 - t6
  im[a0] = i0 + t6
}

///|
/// `TRANSFORM(a0, a1, a2, a3, wre, wim)`.
fn wmavoice_tx_transform(
  re : Array[Float],
  im : Array[Float],
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  wre : Float,
  wim : Float,
) -> Unit {
  let nwim = -wim
  let t1 = re[a2] * wre - im[a2] * nwim
  let t2 = re[a2] * nwim + im[a2] * wre
  let t5 = re[a3] * wre - im[a3] * wim
  let t6 = re[a3] * wim + im[a3] * wre
  wmavoice_tx_butterflies(re, im, a0, a1, a2, a3, t1, t2, t5, t6)
}

///|
/// `ff_tx_fft_sr_combine(z, cos, len)` on the `8 * len` values at `off`.
fn wmavoice_tx_sr_combine(
  re : Array[Float],
  im : Array[Float],
  off : Int32,
  cos : FixedArray[Float],
  len : Int32,
) -> Unit {
  let o1 = 2 * len
  let o2 = 4 * len
  let o3 = 6 * len
  for it in 0..<(len / 4) {
    let z = off + 8 * it
    let c = 8 * it
    let wi = o1 - 7 - 8 * it
    wmavoice_tx_transform(
      re,
      im,
      z + 0,
      z + o1,
      z + o2,
      z + o3,
      cos[c + 0],
      cos[wi + 7],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 2,
      z + o1 + 2,
      z + o2 + 2,
      z + o3 + 2,
      cos[c + 2],
      cos[wi + 5],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 4,
      z + o1 + 4,
      z + o2 + 4,
      z + o3 + 4,
      cos[c + 4],
      cos[wi + 3],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 6,
      z + o1 + 6,
      z + o2 + 6,
      z + o3 + 6,
      cos[c + 6],
      cos[wi + 1],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 1,
      z + o1 + 1,
      z + o2 + 1,
      z + o3 + 1,
      cos[c + 1],
      cos[wi + 6],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 3,
      z + o1 + 3,
      z + o2 + 3,
      z + o3 + 3,
      cos[c + 3],
      cos[wi + 4],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 5,
      z + o1 + 5,
      z + o2 + 5,
      z + o3 + 5,
      cos[c + 5],
      cos[wi + 2],
    )
    wmavoice_tx_transform(
      re,
      im,
      z + 7,
      z + o1 + 7,
      z + o2 + 7,
      z + o3 + 7,
      cos[c + 7],
      cos[wi + 0],
    )
  }
}

///|
/// `ff_tx_fft4_ns` on the four values at `off`.
fn wmavoice_tx_fft4(re : Array[Float], im : Array[Float], off : Int32) -> Unit {
  let t3 = re[off] - re[off + 1]
  let t1 = re[off] + re[off + 1]
  let t8 = re[off + 3] - re[off + 2]
  let t6 = re[off + 3] + re[off + 2]
  re[off + 2] = t1 - t6
  re[off] = t1 + t6
  let t4 = im[off] - im[off + 1]
  let t2 = im[off] + im[off + 1]
  let t7 = im[off + 2] - im[off + 3]
  let t5 = im[off + 2] + im[off + 3]
  im[off + 3] = t4 - t8
  im[off + 1] = t4 + t8
  re[off + 3] = t3 - t7
  re[off + 1] = t3 + t7
  im[off + 2] = t2 - t5
  im[off] = t2 + t5
}

///|
/// `ff_tx_fft8_ns` on the eight values at `off`.
fn wmavoice_tx_fft8(re : Array[Float], im : Array[Float], off : Int32) -> Unit {
  wmavoice_tx_fft4(re, im, off)
  let s4r = re[off + 4]
  let s4i = im[off + 4]
  let s5r = re[off + 5]
  let s5i = im[off + 5]
  let s6r = re[off + 6]
  let s6i = im[off + 6]
  let s7r = re[off + 7]
  let s7i = im[off + 7]
  let t1 = s4r + s5r
  re[off + 5] = s4r - s5r
  let t2 = s4i + s5i
  im[off + 5] = s4i - s5i
  let t5 = s6r + s7r
  re[off + 7] = s6r - s7r
  let t6 = s6i + s7i
  im[off + 7] = s6i - s7i
  wmavoice_tx_butterflies(
    re,
    im,
    off,
    off + 2,
    off + 4,
    off + 6,
    t1,
    t2,
    t5,
    t6,
  )
  let cos = wmavoice_tx_tab_8[1]
  wmavoice_tx_transform(re, im, off + 1, off + 3, off + 5, off + 7, cos, cos)
}

///|
/// `ff_tx_fft16_ns` on the sixteen values at `off`.
fn wmavoice_tx_fft16(re : Array[Float], im : Array[Float], off : Int32) -> Unit {
  wmavoice_tx_fft8(re, im, off)
  wmavoice_tx_fft4(re, im, off + 8)
  wmavoice_tx_fft4(re, im, off + 12)
  let cos = wmavoice_tx_tab_16
  let cos_16_1 = cos[1]
  let cos_16_2 = cos[2]
  let cos_16_3 = cos[3]
  let t1 = re[off + 8]
  let t2 = im[off + 8]
  let t5 = re[off + 12]
  let t6 = im[off + 12]
  wmavoice_tx_butterflies(
    re,
    im,
    off,
    off + 4,
    off + 8,
    off + 12,
    t1,
    t2,
    t5,
    t6,
  )
  wmavoice_tx_transform(
    re,
    im,
    off + 2,
    off + 6,
    off + 10,
    off + 14,
    cos_16_2,
    cos_16_2,
  )
  wmavoice_tx_transform(
    re,
    im,
    off + 1,
    off + 5,
    off + 9,
    off + 13,
    cos_16_1,
    cos_16_3,
  )
  wmavoice_tx_transform(
    re,
    im,
    off + 3,
    off + 7,
    off + 11,
    off + 15,
    cos_16_3,
    cos_16_1,
  )
}

///|
/// `ff_tx_fft32_ns` in place.
fn wmavoice_tx_fft32(re : Array[Float], im : Array[Float]) -> Unit {
  wmavoice_tx_fft16(re, im, 0)
  wmavoice_tx_fft8(re, im, 16)
  wmavoice_tx_fft8(re, im, 24)
  wmavoice_tx_sr_combine(re, im, 0, wmavoice_tx_tab_32, 4)
}

///|
/// `ff_tx_fft64_ns` in place on 64 values.
fn wmavoice_tx_fft64(re : Array[Float], im : Array[Float]) -> Unit {
  wmavoice_tx_fft32(re, im)
  wmavoice_tx_fft16(re, im, 32)
  wmavoice_tx_fft16(re, im, 48)
  wmavoice_tx_sr_combine(re, im, 0, wmavoice_tx_tab_64, 8)
}

// ---------------------------------------------------------------------------
// odd factors
// ---------------------------------------------------------------------------

///|
/// `fft5`: reads the five values at `in_off` and writes to
/// `out_*[out_off + d * stride]` for the five output index multipliers `d`.
fn wmavoice_tx_fft5(
  out_re : Array[Float],
  out_im : Array[Float],
  out_off : Int32,
  stride : Int32,
  d : FixedArray[Int32],
  in_re : Array[Float],
  in_im : Array[Float],
  in_off : Int32,
) -> Unit {
  let tab = wmavoice_tx_tab_53
  let dcr = in_re[in_off]
  let dci = in_im[in_off]
  let t1i = in_re[in_off + 1] - in_re[in_off + 4]
  let t0r = in_re[in_off + 1] + in_re[in_off + 4]
  let t1r = in_im[in_off + 1] - in_im[in_off + 4]
  let t0i = in_im[in_off + 1] + in_im[in_off + 4]
  let t3i = in_re[in_off + 2] - in_re[in_off + 3]
  let t2r = in_re[in_off + 2] + in_re[in_off + 3]
  let t3r = in_im[in_off + 2] - in_im[in_off + 3]
  let t2i = in_im[in_off + 2] + in_im[in_off + 3]
  let o0 = out_off + d[0] * stride
  out_re[o0] = dcr + t0r + t2r
  out_im[o0] = dci + t0i + t2i
  // SMUL(t[4].re, t[0].re, tab[0], tab[2], t[2].re, t[0].re)
  let t4r = tab[0] * t2r - tab[2] * t0r
  let n0r = tab[0] * t0r - tab[2] * t2r
  let t4i = tab[0] * t2i - tab[2] * t0i
  let n0i = tab[0] * t0i - tab[2] * t2i
  // CMUL(t[5].re, t[1].re, tab[4], tab[6], t[3].re, t[1].re)
  let t5r = tab[4] * t3r - tab[6] * t1r
  let n1r = tab[4] * t1r + tab[6] * t3r
  let t5i = tab[4] * t3i - tab[6] * t1i
  let n1i = tab[4] * t1i + tab[6] * t3i
  let z00r = n0r - n1r
  let z03r = n0r + n1r
  let z00i = n0i - n1i
  let z03i = n0i + n1i
  let z02r = t4r - t5r
  let z01r = t4r + t5r
  let z02i = t4i - t5i
  let z01i = t4i + t5i
  let o1 = out_off + d[1] * stride
  out_re[o1] = dcr + z03r
  out_im[o1] = dci + z00i
  let o2 = out_off + d[2] * stride
  out_re[o2] = dcr + z02r
  out_im[o2] = dci + z01i
  let o3 = out_off + d[3] * stride
  out_re[o3] = dcr + z01r
  out_im[o3] = dci + z02i
  let o4 = out_off + d[4] * stride
  out_re[o4] = dcr + z00r
  out_im[o4] = dci + z03i
}

///|
let wmavoice_tx_fft5_plain : FixedArray[Int32] = [0, 1, 2, 3, 4]

///|
/// `fft7`: reads the seven values at `in_off`, writes with output stride
/// `stride`.
fn wmavoice_tx_fft7(
  out_re : Array[Float],
  out_im : Array[Float],
  out_off : Int32,
  stride : Int32,
  in_re : Array[Float],
  in_im : Array[Float],
  in_off : Int32,
) -> Unit {
  let tab = wmavoice_tx_tab_7
  // tab[k] as complex constants
  let c0 = tab[0]
  let s0 = tab[1]
  let c1 = tab[2]
  let s1 = tab[3]
  let c2 = tab[4]
  let s2 = tab[5]
  let dcr = in_re[in_off]
  let dci = in_im[in_off]
  let t1r = in_re[in_off + 1] - in_re[in_off + 6]
  let t0r = in_re[in_off + 1] + in_re[in_off + 6]
  let t1i = in_im[in_off + 1] - in_im[in_off + 6]
  let t0i = in_im[in_off + 1] + in_im[in_off + 6]
  let t3r = in_re[in_off + 2] - in_re[in_off + 5]
  let t2r = in_re[in_off + 2] + in_re[in_off + 5]
  let t3i = in_im[in_off + 2] - in_im[in_off + 5]
  let t2i = in_im[in_off + 2] + in_im[in_off + 5]
  let t5r = in_re[in_off + 3] - in_re[in_off + 4]
  let t4r = in_re[in_off + 3] + in_re[in_off + 4]
  let t5i = in_im[in_off + 3] - in_im[in_off + 4]
  let t4i = in_im[in_off + 3] + in_im[in_off + 4]
  let o0 = out_off
  out_re[o0] = dcr + t0r + t2r + t4r
  out_im[o0] = dci + t0i + t2i + t4i
  let z0r = c0 * t0r - c2 * t4r - c1 * t2r
  let z1r = c0 * t4r - c1 * t0r - c2 * t2r
  let z2r = c0 * t2r - c2 * t0r - c1 * t4r
  let z0i = c0 * t0i - c1 * t2i - c2 * t4i
  let z1i = c0 * t4i - c1 * t0i - c2 * t2i
  let z2i = c0 * t2i - c2 * t0i - c1 * t4i
  let u0r = s2 * t1i + s1 * t5i - s0 * t3i
  let u2r = s0 * t5i + s2 * t3i - s1 * t1i
  let u4r = s2 * t5i + s1 * t3i + s0 * t1i
  let u0i = s0 * t1r + s1 * t3r + s2 * t5r
  let u2i = s2 * t3r + s0 * t5r - s1 * t1r
  let u4i = s2 * t1r + s1 * t5r - s0 * t3r
  let b1r = z0r - u4r
  let n0r = z0r + u4r
  let b3r = z1r - u2r
  let n1r = z1r + u2r
  let b5r = z2r - u0r
  let n2r = z2r + u0r
  let b1i = z0i - u0i
  let n0i = z0i + u0i
  let b3i = z1i - u2i
  let n1i = z1i + u2i
  let b5i = z2i - u4i
  let n2i = z2i + u4i
  let o1 = out_off + stride
  out_re[o1] = dcr + n0r
  out_im[o1] = dci + b1i
  let o2 = out_off + 2 * stride
  out_re[o2] = dcr + b3r
  out_im[o2] = dci + n1i
  let o3 = out_off + 3 * stride
  out_re[o3] = dcr + n2r
  out_im[o3] = dci + b5i
  let o4 = out_off + 4 * stride
  out_re[o4] = dcr + b5r
  out_im[o4] = dci + n2i
  let o5 = out_off + 5 * stride
  out_re[o5] = dcr + n1r
  out_im[o5] = dci + b3i
  let o6 = out_off + 6 * stride
  out_re[o6] = dcr + b1r
  out_im[o6] = dci + n0i
}

///|
/// `fft9`: reads the nine values at `in_off`, writes with output stride
/// `stride`.
fn wmavoice_tx_fft9(
  out_re : Array[Float],
  out_im : Array[Float],
  out_off : Int32,
  stride : Int32,
  in_re : Array[Float],
  in_im : Array[Float],
  in_off : Int32,
) -> Unit {
  let tab = wmavoice_tx_tab_9
  let t1r = in_re[in_off + 1] - in_re[in_off + 8]
  let t0r = in_re[in_off + 1] + in_re[in_off + 8]
  let t1i = in_im[in_off + 1] - in_im[in_off + 8]
  let t0i = in_im[in_off + 1] + in_im[in_off + 8]
  let t3r = in_re[in_off + 2] - in_re[in_off + 7]
  let t2r = in_re[in_off + 2] + in_re[in_off + 7]
  let t3i = in_im[in_off + 2] - in_im[in_off + 7]
  let t2i = in_im[in_off + 2] + in_im[in_off + 7]
  let t5r = in_re[in_off + 3] - in_re[in_off + 6]
  let t4r = in_re[in_off + 3] + in_re[in_off + 6]
  let t5i = in_im[in_off + 3] - in_im[in_off + 6]
  let t4i = in_im[in_off + 3] + in_im[in_off + 6]
  let t7r = in_re[in_off + 4] - in_re[in_off + 5]
  let t6r = in_re[in_off + 4] + in_re[in_off + 5]
  let t7i = in_im[in_off + 4] - in_im[in_off + 5]
  let t6i = in_im[in_off + 4] + in_im[in_off + 5]
  let w0r = t0r - t6r
  let w0i = t0i - t6i
  let w1r = t2r - t6r
  let w1i = t2i - t6i
  let w2r = t1r - t7r
  let w2i = t1i - t7i
  let w3r = t3r + t7r
  let w3i = t3i + t7i
  let dcr = in_re[in_off]
  let dci = in_im[in_off]
  let z0r = dcr + t4r
  let z0i = dci + t4i
  let z1r = t0r + t2r + t6r
  let z1i = t0i + t2i + t6i
  let o0 = out_off
  out_re[o0] = z0r + z1r
  out_im[o0] = z0i + z1i
  let y3r = tab[1] * (t1r - t3r + t7r)
  let y3i = tab[1] * (t1i - t3i + t7i)
  let x3r = z0r + tab[0] * z1r
  let x3i = z0i + tab[0] * z1i
  let nz0r = dcr + tab[0] * t4r
  let nz0i = dci + tab[0] * t4i
  let x1r = tab[2] * w0r + tab[5] * w1r
  let x1i = tab[2] * w0i + tab[5] * w1i
  let x2r = tab[5] * w0r - tab[6] * w1r
  let x2i = tab[5] * w0i - tab[6] * w1i
  let y1r = tab[3] * w2r + tab[4] * w3r
  let y1i = tab[3] * w2i + tab[4] * w3i
  let y2r = tab[4] * w2r - tab[7] * w3r
  let y2i = tab[4] * w2i - tab[7] * w3i
  let y0r = tab[1] * t5r
  let y0i = tab[1] * t5i
  let x4r = x1r + x2r
  let x4i = x1i + x2i
  let y4r = y1r - y2r
  let y4i = y1i - y2i
  let x1r = x1r + nz0r
  let x1i = x1i + nz0i
  let y1r = y0r + y1r
  let y1i = y0i + y1i
  let x2r = nz0r + x2r
  let x2i = nz0i + x2i
  let y2r = y2r - y0r
  let y2i = y2i - y0i
  let x4r = nz0r - x4r
  let x4i = nz0i - x4i
  let y4r = y0r - y4r
  let y4i = y0i - y4i
  let o1 = out_off + stride
  out_re[o1] = x1r + y1i
  out_im[o1] = x1i - y1r
  let o2 = out_off + 2 * stride
  out_re[o2] = x2r + y2i
  out_im[o2] = x2i - y2r
  let o3 = out_off + 3 * stride
  out_re[o3] = x3r + y3i
  out_im[o3] = x3i - y3r
  let o4 = out_off + 4 * stride
  out_re[o4] = x4r + y4i
  out_im[o4] = x4i - y4r
  let o5 = out_off + 5 * stride
  out_re[o5] = x4r - y4i
  out_im[o5] = x4i + y4r
  let o6 = out_off + 6 * stride
  out_re[o6] = x3r - y3i
  out_im[o6] = x3i + y3r
  let o7 = out_off + 7 * stride
  out_re[o7] = x2r - y2i
  out_im[o7] = x2i + y2r
  let o8 = out_off + 8 * stride
  out_re[o8] = x1r - y1i
  out_im[o8] = x1i + y1r
}

///|
/// `ff_tx_fft_naive_small` for 13 points: reads `in_*[0..12]`, writes with
/// output stride `stride`.
fn wmavoice_tx_fft13(
  out_re : Array[Float],
  out_im : Array[Float],
  out_off : Int32,
  stride : Int32,
  in_re : Array[Float],
  in_im : Array[Float],
) -> Unit {
  let exp = wmavoice_tx_exp_13
  for i in 0..<13 {
    let mut tr : Float = 0.0
    let mut ti : Float = 0.0
    for j in 0..<13 {
      let e = i * j * 2
      let sr = in_re[j]
      let si = in_im[j]
      let er = exp[e]
      let ei = exp[e + 1]
      // CMUL3(res, src[j], mult)
      let rr = sr * er - si * ei
      let ri = sr * ei + si * er
      tr = tr + rr
      ti = ti + ri
    }
    let o = out_off + i * stride
    out_re[o] = tr
    out_im[o] = ti
  }
}

///|
