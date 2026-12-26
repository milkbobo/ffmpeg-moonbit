// Moved to the restricted shared package on 2026-12-08.
///|
/// G.722 ADPCM decoder, ported from FFmpeg 9.0.3 `libavcodec/g722dec.c`,
/// `g722.c` and `g722dsp.c` (ITU-T G.722, 48/56/64 kbit/s).
/// Copyright (c) CMU 1993 Computer Science, Speech Group
/// Copyright (c) 2005 Steve Underwood <steveu at coppice.org>
/// Copyright (c) 2009 Kenan Gillet
/// Copyright (c) 2010 Martin Storsjo
/// Copyright (c) 2015 Peter Meerwald <pmeerw@pmeerw.net>
///
/// `G722Decoder` keeps the sub-band predictor state and the QMF history
/// across packets. Each input byte yields two 16 kHz output samples.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// `inv_log2_table`.
pub let g722_inv_log2_table : FixedArray[Int32] = [
  2048, 2093, 2139, 2186, 2233, 2282, 2332, 2383, 2435, 2489, 2543, 2599, 2656, 2714,
  2774, 2834, 2896, 2960, 3025, 3091, 3158, 3228, 3298, 3371, 3444, 3520, 3597, 3676,
  3756, 3838, 3922, 4008,
]

///|
/// `high_log_factor_step`.
pub let g722_high_log_factor_step : FixedArray[Int32] = [798, -214]

///|
/// `ff_g722_high_inv_quant`.
pub let g722_high_inv_quant : FixedArray[Int32] = [-926, -202, 926, 202]

///|
/// `ff_g722_low_inv_quant4`, used by the low-band predictor update.
pub let g722_low_inv_quant4 : FixedArray[Int32] = [
  0, -2557, -1612, -1121, -786, -530, -323, -150, 2557, 1612, 1121, 786, 530, 323,
  150, 0,
]

///|
/// `low_log_factor_step`.
pub let g722_low_log_factor_step : FixedArray[Int32] = [
  -60, 3042, 1198, 538, 334, 172, 58, -30, 3042, 1198, 538, 334, 172, 58, -30, -60,
]

///|
/// `ff_g722_low_inv_quant6` (the default 8-bit codeword table).
pub let g722_low_inv_quant6 : FixedArray[Int32] = [
  -17, -17, -17, -17, -3101, -2738, -2376, -2088, -1873, -1689, -1535, -1399, -1279,
  -1170, -1072, -982, -899, -822, -750, -682, -618, -558, -501, -447, -396, -347,
  -300, -254, -211, -170, -130, -91, 3101, 2738, 2376, 2088, 1873, 1689, 1535, 1399,
  1279, 1170, 1072, 982, 899, 822, 750, 682, 618, 558, 501, 447, 396, 347, 300, 254,
  211, 170, 130, 91, 54, 17, -54, -17,
]

///|
/// `low_inv_quant5`, the low-band reconstruction table for 56 kbit/s.
pub let g722_low_inv_quant5 : FixedArray[Int32] = [
  -35, -35, -2919, -2195, -1765, -1458, -1219, -1023, -858, -714, -587, -473, -370,
  -276, -190, -110, 2919, 2195, 1765, 1458, 1219, 1023, 858, 714, 587, 473, 370,
  276, 190, 110, 35, -35,
]

///|
/// QMF coefficients (ITU-T G.722 Table 11), alternating xout[1]/xout[0].
#cfg(not(any(target="native", target="wasm")))
pub let g722_qmf_coeffs : FixedArray[Int32] = [
  3, -11, -11, 53, 12, -156, 32, 362, -210, -805, 951, 3876, 3876, 951, -805, -210,
  362, 32, -156, 12, 53, -11, -11, 3,
]

///|
pub fn g722_clip(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
pub fn g722_clip_int16(v : Int32) -> Int32 {
  g722_clip(v, -32768, 32767)
}

///|
/// `av_clip_intp2`: the valid range is `[-2^p, 2^p - 1]`.
pub fn g722_clip_intp2(v : Int32, bits : Int32) -> Int32 {
  let limit = 1 << bits
  g722_clip(v, -limit, limit - 1)
}

///|
/// Per-sub-band adaptive predictor state (`G722Band`).
pub(all) struct G722Band {
  mut s_predictor : Int32
  mut s_zero : Int32
  part_reconst_mem : FixedArray[Int32]
  mut prev_qtzd_reconst : Int32
  pole_mem : FixedArray[Int32]
  diff_mem : FixedArray[Int32]
  zero_mem : FixedArray[Int32]
  mut log_factor : Int32
  mut scale_factor : Int32
}

///|
pub fn g722_band_new() -> G722Band {
  {
    s_predictor: 0,
    s_zero: 0,
    part_reconst_mem: FixedArray::make(2, 0),
    prev_qtzd_reconst: 0,
    pole_mem: FixedArray::make(2, 0),
    diff_mem: FixedArray::make(6, 0),
    zero_mem: FixedArray::make(6, 0),
    log_factor: 0,
    scale_factor: 0,
  }
}

///|
pub fn g722_sign16(v : Int32) -> Int32 {
  if v >= 0x8000 {
    v - 0x10000
  } else if v < -0x8000 {
    v + 0x10000
  } else {
    v
  }
}

///|
/// `s_zero`.
pub fn g722_s_zero(band : G722Band, cur_diff : Int32) -> Unit {
  let mut acc = 0
  let start = if cur_diff != 0 { 0 } else { 0 }
  let _ = start
  // ACCUM(k, x, d) for k = 5..0 with the matching diff_mem history.
  let xs : FixedArray[Int32] = [
    band.diff_mem[4],
    band.diff_mem[3],
    band.diff_mem[2],
    band.diff_mem[1],
    band.diff_mem[0],
    cur_diff * 2,
  ]
  for idx = 0; idx < 6; idx = idx + 1 {
    let k = 5 - idx
    let tmp = xs[idx]
    let d = if cur_diff != 0 { 1 } else { 0 }
    let upd = ((band.zero_mem[k] * 255) >> 8) +
      d * (if (band.diff_mem[k] ^ cur_diff) < 0 { -128 } else { 128 })
    band.zero_mem[k] = g722_sign16(upd)
    band.diff_mem[k] = tmp
    acc = acc + ((tmp * band.zero_mem[k]) >> 15)
  }
  band.s_zero = acc
}

///|
/// `do_adaptive_prediction`.
pub fn g722_do_adaptive_prediction(band : G722Band, cur_diff : Int32) -> Unit {
  let cur_part_reconst = if band.s_zero + cur_diff < 0 { 1 } else { 0 }
  let sg0 = if cur_part_reconst != band.part_reconst_mem[0] { 1 } else { -1 }
  let sg1 = if cur_part_reconst == band.part_reconst_mem[1] { 1 } else { -1 }
  band.part_reconst_mem[1] = band.part_reconst_mem[0]
  band.part_reconst_mem[0] = cur_part_reconst
  band.pole_mem[1] = g722_clip(
    ((sg0 * g722_clip(band.pole_mem[0], -8191, 8191)) >> 5) +
    sg1 * 128 +
    ((band.pole_mem[1] * 127) >> 7),
    -12288,
    12288,
  )
  let limit = 15360 - band.pole_mem[1]
  band.pole_mem[0] = g722_clip(
    -192 * sg0 + ((band.pole_mem[0] * 255) >> 8),
    -limit,
    limit,
  )
  g722_s_zero(band, cur_diff)
  let cur_qtzd_reconst = g722_clip_int16((band.s_predictor + cur_diff) * 2)
  band.s_predictor = g722_clip_int16(
    band.s_zero +
    ((band.pole_mem[0] * cur_qtzd_reconst) >> 15) +
    ((band.pole_mem[1] * band.prev_qtzd_reconst) >> 15),
  )
  band.prev_qtzd_reconst = cur_qtzd_reconst
}

///|
/// `linear_scale_factor`.
pub fn g722_linear_scale_factor(log_factor : Int32) -> Int32 {
  let wd1 = g722_inv_log2_table[(log_factor >> 6) & 31]
  let shift = log_factor >> 11
  if shift < 0 {
    wd1 >> -shift
  } else {
    wd1 << shift
  }
}

///|
/// `ff_g722_update_low_predictor`.
pub fn g722_update_low_predictor(band : G722Band, ilow : Int32) -> Unit {
  g722_do_adaptive_prediction(
    band,
    (band.scale_factor * g722_low_inv_quant4[ilow]) >> 10,
  )
  band.log_factor = g722_clip(
    ((band.log_factor * 127) >> 7) + g722_low_log_factor_step[ilow],
    0,
    18432,
  )
  band.scale_factor = g722_linear_scale_factor(band.log_factor - (8 << 11))
}

///|
/// `ff_g722_update_high_predictor`.
pub fn g722_update_high_predictor(
  band : G722Band,
  dhigh : Int32,
  ihigh : Int32,
) -> Unit {
  g722_do_adaptive_prediction(band, dhigh)
  band.log_factor = g722_clip(
    ((band.log_factor * 127) >> 7) + g722_high_log_factor_step[ihigh & 1],
    0,
    22528,
  )
  band.scale_factor = g722_linear_scale_factor(band.log_factor - (10 << 11))
}
///|
/// `g722_apply_qmf`: `(xout[0], xout[1])`. On native/wasm it runs the
/// SIMD port (`g722_dsp_v128`, upstream `x86/g722dsp.asm`); the scalar
/// loop stays for the other targets.
#cfg(any(target="native", target="wasm"))
pub fn g722_apply_qmf(prev : FixedArray[Int32], start : Int32) -> (Int32, Int32) {
  @g722_dsp_v128.g722_apply_qmf_v128(prev, start)
}

///|
#cfg(not(any(target="native", target="wasm")))
pub fn g722_apply_qmf(prev : FixedArray[Int32], start : Int32) -> (Int32, Int32) {
  let mut x0 = 0
  let mut x1 = 0
  for i = 0; i < 12; i = i + 1 {
    x1 = x1 + prev[start + 2 * i] * g722_qmf_coeffs[2 * i]
    x0 = x0 + prev[start + 2 * i + 1] * g722_qmf_coeffs[2 * i + 1]
  }
  (x0, x1)
}

///|
pub fn g722_qmf_pair(
  history : FixedArray[Int32],
  pos : Int32,
  first : Int32,
  second : Int32,
) -> (Int32, Int32, Int32) {
  history[pos] = first
  history[pos + 1] = second
  let end = pos + 2
  let (x0, x1) = g722_apply_qmf(history, end - 24)
  let next_pos = if end == history.length() {
    for i in 0..<22 {
      history[i] = history[end - 22 + i]
    }
    22
  } else {
    end
  }
  (x0, x1, next_pos)
}
