// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// The `av_tx` transforms of the WMA Voice averaging projection filter,
/// ported bit for bit from FFmpeg 9.0.3 `libavutil/tx_template.c` and the
/// codelet selection of `tx.c` with SIMD disabled (the reference `ffmpeg`
/// run with `-cpuflags 0` picks exactly these C codelets):
/// Copyright (c) Lynne
/// Copyright (c) 2008 Loren Merritt
/// Copyright (c) 2002 Fabrice Bellard
///
/// - RDFT 128 forward/inverse: `rdft_r2c` / `rdft_c2r` around `fft` (a
///   gather map and `fft64_ns`, see `wmavoice_tx.mbt`);
/// - DCT-I 64: `dctI` around `rdft_r2r_mod2` (length 126) around `fft_pfa`
///   of `fft7_ns` x `fft9_ns`;
/// - DST-I 64: `dstI` around `rdft_r2i_mod2` (length 130) around `fft_pfa`
///   of `fft_naive_small(13)` x `fft5_ns`.
///
/// Original FFmpeg code is LGPL-2.1-or-later. The RDFT stages read and
/// write the same interleaved float buffer in the C's order, so the
/// aliasing between the complex spectrum and the half-complex output is
/// reproduced as is.

// ---------------------------------------------------------------------------
// lookup tables
// ---------------------------------------------------------------------------

///|
fn wmavoice_tx_split_radix_permutation(
  i : Int32,
  len : Int32,
  inv : Int32,
) -> Int32 {
  let len = len >> 1
  if len <= 1 {
    return i & 1
  }
  if (i & len) == 0 {
    return wmavoice_tx_split_radix_permutation(i, len, inv) * 2
  }
  let len = len >> 1
  let odd = if (i & len) == 0 { 1 } else { 0 }
  wmavoice_tx_split_radix_permutation(i, len, inv) * 4 + 1 - 2 * (odd ^ inv)
}

///|
/// `ff_tx_gen_ptwo_revtab` (gather direction).
fn wmavoice_tx_ptwo_revtab(len : Int32, inv : Int32) -> FixedArray[Int32] {
  FixedArray::makei(len, i => {
    -wmavoice_tx_split_radix_permutation(i, len, inv) & (len - 1)
  })
}

///|
let wmavoice_tx_revtab_64_fwd : FixedArray[Int32] = wmavoice_tx_ptwo_revtab(
  64, 0,
)

///|
let wmavoice_tx_revtab_64_inv : FixedArray[Int32] = wmavoice_tx_ptwo_revtab(
  64, 1,
)

///|
/// `ff_tx_gen_split_radix_parity_revtab` (tx.c:241) for `len = 64`,
/// `basis = 8`, `dual_stride = 2`, gather direction — i.e. the map that
/// `parity_revtab_generator` (tx.c:198) produces for the split-radix codelet.
///
/// This is *not* the same table as `wmavoice_tx_ptwo_revtab`: the generic
/// FFT-64 (`fft_float_c` -> `fft64_ns_float_c`, used by `-cpuflags 0`) and the
/// AVX2 split-radix codelet (`fft_sr_float_avx2`, used by default ffmpeg) walk
/// the input in different orders, and the bit-exactness of the SIMD path
/// depends on feeding it *this* map. Values verified against
/// `ff_tx_gen_split_radix_parity_revtab` at run time (see
/// `doc/handoff/AGENT_HANDOFF_2026-11-29_WMA_VOICE_SIMD.md` §11).
let wmavoice_tx_parity_revtab_64_fwd : FixedArray[Int32] = [
  0, 16, 8, 56, 32, 48, 40, 24, 4, 20, 60, 12, 36, 52, 28, 44, 2, 18, 62, 14, 10,
  58, 6, 54, 34, 50, 30, 46, 42, 26, 38, 22, 1, 17, 9, 57, 33, 49, 41, 25, 5, 21,
  61, 13, 37, 53, 29, 45, 63, 15, 7, 55, 31, 47, 39, 23, 3, 19, 59, 11, 35, 51, 27,
  43,
]

///|
/// Inverse-direction counterpart of `wmavoice_tx_parity_revtab_64_fwd`
/// (`inv = 1` in the generator).
let wmavoice_tx_parity_revtab_64_inv : FixedArray[Int32] = [
  0, 48, 56, 8, 32, 16, 24, 40, 60, 44, 4, 52, 28, 12, 36, 20, 62, 46, 2, 50, 54,
  6, 58, 10, 30, 14, 34, 18, 22, 38, 26, 42, 63, 47, 55, 7, 31, 15, 23, 39, 59, 43,
  3, 51, 27, 11, 35, 19, 1, 49, 57, 9, 33, 17, 25, 41, 61, 45, 5, 53, 29, 13, 37,
  21,
]

///|
fn wmavoice_tx_mulinv(n : Int32, m : Int32) -> Int32 {
  let n = n % m
  for x in 1..<m {
    if n * x % m == 1 {
      return x
    }
  }
  0
}

///|
/// `ff_tx_gen_compound_mapping` (gather direction): `(in_map, out_map)` of
/// a PFA transform of `n * m` points with first sub-transform length `n`
/// and second `m`.
fn wmavoice_tx_compound_mapping(
  n : Int32,
  m : Int32,
) -> (FixedArray[Int32], FixedArray[Int32]) {
  let len = n * m
  let m_inv = wmavoice_tx_mulinv(m, n)
  let n_inv = wmavoice_tx_mulinv(n, m)
  let in_map = FixedArray::make(len, 0)
  let out_map = FixedArray::make(len, 0)
  for j in 0..<m {
    for i in 0..<n {
      in_map[j * n + i] = (i * m + j * n) % len
      out_map[(i * m * m_inv + j * n * n_inv) % len] = i * m + j
    }
  }
  (in_map, out_map)
}

///|
/// Fact table, twiddles and `len4` of `ff_tx_rdft_init`.
priv struct WmavoiceRdftTab {
  fact : FixedArray[Float]
  tcos : Array[Float]
  tsin : Array[Float]
  len4 : Int32
}

///|
fn wmavoice_tx_rdft_tab(
  len : Int32,
  scale : Double,
  inv : Bool,
  r2r : Bool,
) -> WmavoiceRdftTab {
  let len4 = (len + 3) / 4
  let m = if inv { 2.0 * scale } else { scale }
  let scale_f = Float::from_double(scale)
  let fact : FixedArray[Float] = FixedArray::make(8, (0.0 : Float))
  fact[0] = Float::from_double((if inv { 0.5 } else { 1.0 }) * m)
  fact[1] = Float::from_double(if inv { 0.5 * m } else { 1.0 * m })
  fact[2] = Float::from_double(m)
  fact[3] = Float::from_double(-m)
  fact[4] = Float::from_double((0.5 - 0.0) * m)
  fact[5] = if r2r {
    1.0 / scale_f
  } else {
    Float::from_double((0.0 - 0.5) * m)
  }
  let half_inv = if inv { 1.0 } else { 0.0 }
  fact[6] = Float::from_double((0.5 - half_inv) * m)
  fact[7] = Float::from_double(-(0.5 - half_inv) * m)
  let f = 2.0 * wmavoice_pi / len.to_double()
  let tcos = Array::makei(len4, i => wmavoice_tx_cos(i.to_double() * f))
  let tsin = Array::makei(len4, i => {
    let value = wmavoice_tx_cos((len - i * 4).to_double() / 4.0 * f)
    if inv {
      value
    } else {
      -value
    }
  })
  { fact, tcos, tsin, len4, }
}

///|
let wmavoice_tx_rdft_fwd_128 : WmavoiceRdftTab = wmavoice_tx_rdft_tab(
  128, 1.0, false, false,
)

///|
let wmavoice_tx_rdft_inv_128 : WmavoiceRdftTab = wmavoice_tx_rdft_tab(
  128, 1.0, true, false,
)

///|
let wmavoice_tx_rdft_r2r_126 : WmavoiceRdftTab = wmavoice_tx_rdft_tab(
  126,
  1.0 / 64.0,
  false,
  true,
)

///|
let wmavoice_tx_rdft_r2i_130 : WmavoiceRdftTab = wmavoice_tx_rdft_tab(
  130,
  1.0 / 64.0,
  false,
  false,
)

// ---------------------------------------------------------------------------
// FFT wrappers
// ---------------------------------------------------------------------------

///|
/// Whether the RDFT path should use the bit-exact SIMD FFT-64 port
/// (`wmavoice_tx_simd.mbt`) instead of the C-codelet port (`wmavoice_tx.mbt`).
///
/// ffmpeg's *default* build selects `fft_sr_float_avx2` for length 64 (both
/// the `rdft_r2c_float_c` and `rdft_c2r_float_c` wrappers hand their complex
/// FFT to it), while `-cpuflags 0` selects `fft_float_c` ->
/// `fft64_ns_float_c`. The two differ in the last bit for roughly 40% of the
/// outputs, which the WMA Voice decoder amplifies. To reproduce default
/// ffmpeg byte for byte we must use the SIMD variant.
///
/// Set to `true` for the default-ffmpeg acceptance target; `false` keeps the
/// C path (used by the existing `ref_c` regressions).

///|
/// Pick the input-gather map that matches the active FFT-64 implementation.
///
/// The two implementations permute their input differently:
///   - the C codelet (`fft64_ns_float_c`) uses `ff_tx_gen_ptwo_revtab`;
///   - the AVX2 split-radix codelet uses
///     `ff_tx_gen_split_radix_parity_revtab`.
/// Passing the wrong one silently produces a permuted spectrum, so the choice
/// is tied to the same switch that selects the implementation.
fn wmavoice_tx_fft64_map(
  parity : FixedArray[Int32],
  ptwo : FixedArray[Int32],
) -> FixedArray[Int32] {
  if wmavoice_tx_use_simd_fft {
    parity
  } else {
    ptwo
  }
}

///|
let wmavoice_tx_use_simd_fft : Bool = true

///|
/// Dispatch hook for the SIMD FFT-64 port, defined only on targets where
/// `@simd` provides a fused multiply-add. Returns `true` when it handled the
/// call; the `js` build has no such overload, so the caller falls back to the
/// C codelet.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_tx_fft64_try_simd(
  dst : Array[Float],
  dst_off : Int32,
  src : Array[Float],
  src_off : Int32,
  map : FixedArray[Int32],
) -> Bool {
  if not(wmavoice_tx_use_simd_fft) {
    return false
  }
  // Bit-exact AVX2 codelet port; same signature, same gather semantics.
  @wmavoice_tx_simd.wmavoice_tx_fft64_gather_simd(
    dst, dst_off, src, src_off, map,
  )
  true
}

///|
#cfg(not(any(target="native", target="wasm", target="wasm-gc")))
fn wmavoice_tx_fft64_try_simd(
  dst : Array[Float],
  dst_off : Int32,
  src : Array[Float],
  src_off : Int32,
  map : FixedArray[Int32],
) -> Bool {
  ignore(dst)
  ignore(dst_off)
  ignore(src)
  ignore(src_off)
  ignore(map)
  false
}

///|
/// `ff_tx_fft`: gather `src[map[i]]` and run `fft64_ns` in place, writing
/// 64 complex values (128 floats) to `dst[dst_off..]`.
fn wmavoice_tx_fft64_gather(
  dst : Array[Float],
  dst_off : Int32,
  src : Array[Float],
  src_off : Int32,
  map : FixedArray[Int32],
) -> Unit {
  if wmavoice_tx_fft64_try_simd(dst, dst_off, src, src_off, map) {
    return
  }
  let re = (Array::make(64, (0.0 : Float)) : Array[Float])
  let im = (Array::make(64, (0.0 : Float)) : Array[Float])
  for i in 0..<64 {
    let s = src_off + 2 * map[i]
    re[i] = src[s]
    im[i] = src[s + 1]
  }
  wmavoice_tx_fft64(re, im)
  for i in 0..<64 {
    dst[dst_off + 2 * i] = re[i]
    dst[dst_off + 2 * i + 1] = im[i]
  }
}

///|
/// `ff_tx_fft_pfa` (non-preshuffled variant) of `n * m` points: the
/// interleaved complex input is read from `src[src_off..]` through
/// `in_map`, the first sub-transform (`n` points, output stride `m`)
/// writes `tmp`, the second (`m` points, in place) runs on each of the `n`
/// blocks, and the result is gathered through `out_map` into
/// `out[out_off..]`.
fn wmavoice_tx_pfa(
  out : Array[Float],
  out_off : Int32,
  src : Array[Float],
  src_off : Int32,
  n : Int32,
  m : Int32,
  maps : (FixedArray[Int32], FixedArray[Int32]),
  first : (
    Array[Float],
    Array[Float],
    Int32,
    Int32,
    Array[Float],
    Array[Float],
    Int32,
  ) -> Unit,
  second : (
    Array[Float],
    Array[Float],
    Int32,
    Int32,
    Array[Float],
    Array[Float],
    Int32,
  ) -> Unit,
) -> Unit {
  let (in_map, out_map) = maps
  let len = n * m
  let tmp_re = (Array::make(len, (0.0 : Float)) : Array[Float])
  let tmp_im = (Array::make(len, (0.0 : Float)) : Array[Float])
  let exp_re = (Array::make(n, (0.0 : Float)) : Array[Float])
  let exp_im = (Array::make(n, (0.0 : Float)) : Array[Float])
  for i in 0..<m {
    for j in 0..<n {
      let s = src_off + 2 * in_map[i * n + j]
      exp_re[j] = src[s]
      exp_im[j] = src[s + 1]
    }
    first(tmp_re, tmp_im, i, m, exp_re, exp_im, 0)
  }
  for i in 0..<n {
    second(tmp_re, tmp_im, i * m, 1, tmp_re, tmp_im, i * m)
  }
  for i in 0..<len {
    out[out_off + 2 * i] = tmp_re[out_map[i]]
    out[out_off + 2 * i + 1] = tmp_im[out_map[i]]
  }
}

///|
fn wmavoice_tx_pfa_63(
  out : Array[Float],
  out_off : Int32,
  src : Array[Float],
  src_off : Int32,
) -> Unit {
  wmavoice_tx_pfa(
    out, out_off, src, src_off, 7, 9, wmavoice_tx_pfa63_map, wmavoice_tx_fft7, wmavoice_tx_fft9,
  )
}

///|
fn wmavoice_tx_pfa_65(
  out : Array[Float],
  out_off : Int32,
  src : Array[Float],
  src_off : Int32,
) -> Unit {
  wmavoice_tx_pfa(
    out, out_off, src, src_off, 13, 5, wmavoice_tx_pfa65_map, wmavoice_tx_fft13_first,
    wmavoice_tx_fft5_second,
  )
}

///|
/// `(in_map, out_map)` of the 63-point PFA transform (7 x 9).
let wmavoice_tx_pfa63_map : (FixedArray[Int32], FixedArray[Int32]) = wmavoice_tx_compound_mapping(
  7, 9,
)

///|
/// `(in_map, out_map)` of the 65-point PFA transform (13 x 5).
let wmavoice_tx_pfa65_map : (FixedArray[Int32], FixedArray[Int32]) = wmavoice_tx_compound_mapping(
  13, 5,
)

///|
/// `fft_naive_small(13)` in the signature of the first PFA sub-transform.
fn wmavoice_tx_fft13_first(
  out_re : Array[Float],
  out_im : Array[Float],
  out_off : Int32,
  stride : Int32,
  in_re : Array[Float],
  in_im : Array[Float],
  _in_off : Int32,
) -> Unit {
  wmavoice_tx_fft13(out_re, out_im, out_off, stride, in_re, in_im)
}

///|
/// `fft5_ns` in place with stride 1, in the signature of the second PFA
/// sub-transform.
fn wmavoice_tx_fft5_second(
  out_re : Array[Float],
  out_im : Array[Float],
  out_off : Int32,
  _stride : Int32,
  in_re : Array[Float],
  in_im : Array[Float],
  in_off : Int32,
) -> Unit {
  wmavoice_tx_fft5(
    out_re, out_im, out_off, 1, wmavoice_tx_fft5_plain, in_re, in_im, in_off,
  )
}

// ---------------------------------------------------------------------------
// RDFT 128
// ---------------------------------------------------------------------------

///|
/// `ff_tx_rdft_r2c` for length 128 and scale 1: `src[src_off..]` holds 128
/// floats; `dst` needs 130 entries. The meaningful spectrum is `dst[0]`,
/// `dst[2..65]` and `dst[128]`; the rest keeps the FFT tail like the C.
fn wmavoice_tx_rdft_fwd(
  src : Array[Float],
  src_off : Int32,
  dst : Array[Float],
) -> Unit {
  let tab = wmavoice_tx_rdft_fwd_128
  let fact = tab.fact
  wmavoice_tx_fft64_gather(
    dst,
    0,
    src,
    src_off,
    wmavoice_tx_fft64_map(
      wmavoice_tx_parity_revtab_64_fwd, wmavoice_tx_revtab_64_fwd,
    ),
  )
  wmavoice_tx_rdft_post(tab, dst)
  // Move [0].im to the last position (data[len2], i.e. floats 128 and 129),
  // as convention requires
  dst[128] = dst[1]
  dst[1] = 0.0
  dst[129] = 0.0
}

///|
/// `ff_tx_rdft_c2r` for length 128 and scale 1: `src` holds the 130-float
/// half-complex spectrum, `dst[dst_off..][0..127]` receives the real signal.
fn wmavoice_tx_rdft_inv(
  src : Array[Float],
  dst : Array[Float],
  dst_off : Int32,
) -> Unit {
  let tab = wmavoice_tx_rdft_inv_128
  // data[0].im = data[len2].re
  src[1] = src[128]
  wmavoice_tx_rdft_post(tab, src)
  wmavoice_tx_fft64_gather(
    dst,
    dst_off,
    src,
    0,
    wmavoice_tx_fft64_map(
      wmavoice_tx_parity_revtab_64_inv, wmavoice_tx_revtab_64_inv,
    ),
  )
}

///|
/// The shared body of `rdft_r2c` / `rdft_c2r` after (forward) or before
/// (inverse) the complex FFT: operates on the interleaved `data` buffer.
fn wmavoice_tx_rdft_post(tab : WmavoiceRdftTab, data : Array[Float]) -> Unit {
  let len2 = 64
  let len4 = 32
  let fact = tab.fact
  let tcos = tab.tcos
  let tsin = tab.tsin
  let t0 = data[0]
  data[0] = t0 + data[1]
  data[1] = t0 - data[1]
  data[0] = fact[0] * data[0]
  data[1] = fact[1] * data[1]
  data[2 * len4] = fact[2] * data[2 * len4]
  data[2 * len4 + 1] = fact[3] * data[2 * len4 + 1]
  for i in 1..<len4 {
    let a = 2 * i
    let b = 2 * (len2 - i)
    let t0r = fact[4] * (data[a] + data[b])
    let t0i = fact[5] * (data[a + 1] - data[b + 1])
    let t1r = fact[6] * (data[a + 1] + data[b + 1])
    let t1i = fact[7] * (data[a] - data[b])
    let t2r = t1r * tcos[i] - t1i * tsin[i]
    let t2i = t1r * tsin[i] + t1i * tcos[i]
    data[a] = t0r + t2r
    data[a + 1] = t2i - t0i
    data[b] = t0r - t2r
    data[b + 1] = t2i + t0i
  }
}

// ---------------------------------------------------------------------------
// DCT-I 64 and DST-I 64
// ---------------------------------------------------------------------------

///|
/// `ff_tx_dctI` for 64 points and scale 1/64: `src[0..63]` in, `dst[0..63]`
/// out (`dst` needs 130 entries).
fn wmavoice_tx_dct_i(src : Array[Float], dst : Array[Float]) -> Unit {
  let len = 63
  let tmp = (Array::make(130, (0.0 : Float)) : Array[Float])
  for i in 0..<len {
    tmp[i] = src[i]
    tmp[2 * len - i] = src[i]
  }
  tmp[len] = src[len]
  wmavoice_tx_pfa_63(dst, 0, tmp, 0)
  let tab = wmavoice_tx_rdft_r2r_126
  wmavoice_tx_rdft_r2r_mod2(tab, dst)
}

///|
/// `rdft_r2r_mod2` of length 126 on the interleaved complex spectrum `out`.
fn wmavoice_tx_rdft_r2r_mod2(tab : WmavoiceRdftTab, out : Array[Float]) -> Unit {
  let len = 126
  let len2 = 63
  let len4 = 31
  let fact = tab.fact
  let tcos = tab.tcos
  let tsin = tab.tsin
  let dc = out[0]
  out[0] = fact[0] * (dc + out[1])
  let tmp_dc = fact[1] * (dc - out[1])
  out[2 * len4] = fact[2] * out[2 * len4]
  // mod2 middle
  let sfr = out[2 * len4]
  let sfi = out[2 * len4 + 1]
  let slr = out[2 * len4 + 2]
  let sli = out[2 * len4 + 3]
  let m0 = fact[4] * (sfr + slr)
  let m1 = fact[6] * (sfi + sli)
  let m2 = fact[7] * (sfr - slr)
  let m3 = m1 * tcos[len4] - m2 * tsin[len4]
  let tmp_mid = m0 - m3
  for i in 1..<=len4 {
    let a = 2 * i
    let b = 2 * (len2 - i)
    let sfr = out[a]
    let sfi = out[a + 1]
    let slr = out[b]
    let sli = out[b + 1]
    let t0 = fact[4] * (sfr + slr)
    let t1 = fact[6] * (sfi + sli)
    let t2 = fact[7] * (sfr - slr)
    let t3 = t1 * tcos[i] - t2 * tsin[i]
    out[i] = t0 + t3
    out[len - i] = t0 - t3
  }
  for i in 1..<len4 {
    out[len2 - i] = out[len - i]
  }
  out[len2] = tmp_dc
  out[len4 + 1] = tmp_mid * fact[5]
}

///|
/// `ff_tx_dstI` for 64 points and scale 1/64: `src[0..63]` in, `dst[0..64]`
/// out (`dst` needs 130 entries).
fn wmavoice_tx_dst_i(src : Array[Float], dst : Array[Float]) -> Unit {
  let len = 65
  let tmp = (Array::make(130, (0.0 : Float)) : Array[Float])
  tmp[0] = 0.0
  for i in 1..<len {
    let a = src[i - 1]
    tmp[i] = -a
    tmp[2 * len - i] = a
  }
  tmp[len] = 0.0
  wmavoice_tx_pfa_65(dst, 0, tmp, 0)
  let tab = wmavoice_tx_rdft_r2i_130
  wmavoice_tx_rdft_r2i_mod2(tab, dst)
}

///|
/// `rdft_r2i_mod2` of length 130 on the interleaved complex spectrum `out`.
fn wmavoice_tx_rdft_r2i_mod2(tab : WmavoiceRdftTab, out : Array[Float]) -> Unit {
  let len = 130
  let len2 = 65
  let len4 = 32
  let fact = tab.fact
  let tcos = tab.tcos
  let tsin = tab.tsin
  let dc = out[0]
  out[0] = fact[0] * (dc + out[1])
  out[2 * len4] = fact[2] * out[2 * len4]
  // mod2 middle
  let sfr = out[2 * len4]
  let sfi = out[2 * len4 + 1]
  let slr = out[2 * len4 + 2]
  let sli = out[2 * len4 + 3]
  let m0 = fact[5] * (sfi - sli)
  let m1 = fact[6] * (sfi + sli)
  let m2 = fact[7] * (sfr - slr)
  let m3 = m1 * tsin[len4] + m2 * tcos[len4]
  let tmp_mid = m0 + m3
  for i in 1..<=len4 {
    let a = 2 * i
    let b = 2 * (len2 - i)
    let sfr = out[a]
    let sfi = out[a + 1]
    let slr = out[b]
    let sli = out[b + 1]
    let t0 = fact[5] * (sfi - sli)
    let t1 = fact[6] * (sfi + sli)
    let t2 = fact[7] * (sfr - slr)
    let t3 = t1 * tsin[i] + t2 * tcos[i]
    out[i - 1] = t3 - t0
    out[len - i - 1] = t0 + t3
  }
  for i in 1..<(len4 + 1) {
    out[len2 - i] = out[len - i]
  }
  out[len4] = tmp_mid
}

///|
