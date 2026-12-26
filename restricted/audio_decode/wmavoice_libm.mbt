// Adapted from GNU C Library 2.43 `sysdeps/ieee754/flt-32/` (`s_sinf.c`, `e_log10f.c`, `e_expf.c`, `e_powf.c`).
// Copyright (C) 2017-2026, 2018-2026 Free Software Foundation, Inc. (glibc parts, LGPL-2.1-or-later).
// log10f is CORE-MATH: Copyright (c) 2022-2023 Alexei Sibidanov (MIT).
// See LICENSE.md for upstream copyrights and license terms.

// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// glibc 2.43 float libm functions (`sinf`, `log10f`, `expf`, `powf`) used by the
/// WMA Voice decoder, ported so the postfilter reproduces the reference decoder
/// bit for bit. `cosf` is the Speex port in `speex_libm.mbt`.
///
/// Sources (all LGPL-2.1-or-later / MIT friendly, see upstream files):
/// - `sysdeps/ieee754/flt-32/s_sinf.c`, `s_sincosf.h`, `sincosf_poly.h`,
///   `s_sincosf_data.c` (ARM optimized-routines, MIT license)
/// - `sysdeps/ieee754/flt-32/e_log10f.c` (CORE-MATH, MIT license)
/// - `sysdeps/ieee754/flt-32/e_expf.c`, `e_exp2f_data.c` (MIT license)
/// - `sysdeps/ieee754/flt-32/e_powf.c`, `e_powf_log2_data.c` (LGPL-2.1-or-later)
///
/// The double constants are the exact decimal forms of the C hex literals.

///|
let wmavoice_sincos_hpi_inv : Double = 10680707.430881744

///|
let wmavoice_sincos_hpi : Double = 1.5707963267948966

///|
/// Cosine polynomial constants of `__sincosf_table[0]`; entry 1 of the
/// shifted tables computes `-cos(x)`.
let wmavoice_sincos_c1 : FixedArray[Double] = [
  -0.49999999725108224, 0.49999999725108224,
]

///|
let wmavoice_sincos_c2 : FixedArray[Double] = [
  0.041666623324344516, -0.041666623324344516,
]

///|
let wmavoice_sincos_c3 : FixedArray[Double] = [
  -0.001388676379437604, 0.001388676379437604,
]

///|
let wmavoice_sincos_c4 : FixedArray[Double] = [
  2.4390450703564542e-05, -2.4390450703564542e-05,
]

///|
let wmavoice_sincos_s1 : Double = -0.16666654943701084

///|
let wmavoice_sincos_s2 : Double = 0.008332178146138854

///|
let wmavoice_sincos_s3 : Double = -0.00019517298981385725

///|
/// NaN and infinities are built from bit patterns: WebAssembly traps on
/// `x / 0.0` and `0.0 / 0.0`.
let wmavoice_nan : Float = Float::reinterpret_from_uint(0x7fc00000U)

///|
let wmavoice_inf : Float = Float::reinterpret_from_uint(0x7f800000U)

///|
let wmavoice_ninf : Float = Float::reinterpret_from_uint(0xff800000U)

///|
fn wmavoice_top12(x : Float) -> Int32 {
  ((x.reinterpret_as_uint() >> 20) & 0x7ffU).reinterpret_as_int()
}

///|
/// `reduce_fast`: single-multiply range reduction to [-PI/4, PI/4].
fn wmavoice_reduce_fast(x : Double) -> (Double, Int32) {
  let r = x * wmavoice_sincos_hpi_inv
  let n = (r.to_int() + 0x800000) >> 24
  (x - n.to_double() * wmavoice_sincos_hpi, n)
}

///|
/// `sinf_poly` for an even quadrant index: the sine polynomial.
fn wmavoice_sinf_poly_even(x : Double, x2 : Double) -> Float {
  let x3 = x * x2
  let s1 = wmavoice_sincos_s2 + x2 * wmavoice_sincos_s3
  let x7 = x3 * x2
  let s = x + x3 * wmavoice_sincos_s1
  Float::from_double(s + x7 * s1)
}

///|
/// `sinf_poly` for an odd quadrant index: the cosine polynomial of table
/// entry `table` (1 computes `-cos(x)`).
fn wmavoice_sinf_poly_odd(x2 : Double, table : Int32) -> Float {
  let x4 = x2 * x2
  let c2 = wmavoice_sincos_c3[table] + x2 * wmavoice_sincos_c4[table]
  // c0 is +1 for the cosine table and -1 for its negated twin.
  let c1 = (if table == 0 { 1.0 } else { -1.0 }) +
    x2 * wmavoice_sincos_c1[table]
  let x6 = x4 * x2
  let c = c1 + x4 * wmavoice_sincos_c2[table]
  Float::from_double(c + x6 * c2)
}

///|
/// glibc `sinf` for `|y| < 120`. Larger arguments are unreachable for WMA Voice.
fn wmavoice_sinf(y : Float) -> Float {
  let stop = wmavoice_top12(y)
  let pio4 = wmavoice_top12(Float::from_double(0.7853981852531433))
  if stop < pio4 {
    let x = y.to_double()
    let s = x * x
    if stop < wmavoice_top12(Float::from_double(0.000244140625)) {
      return y
    }
    wmavoice_sinf_poly_even(x, s)
  } else if stop < wmavoice_top12(Float::from_double(120.0)) {
    let (x, n) = wmavoice_reduce_fast(y.to_double())
    let sign : Double = [1.0, -1.0, -1.0, 1.0][n & 3]
    let xs = x * sign
    let x2 = x * x
    if (n & 1) == 0 {
      wmavoice_sinf_poly_even(xs, x2)
    } else {
      wmavoice_sinf_poly_odd(x2, if (n & 2) == 2 { 1 } else { 0 })
    }
  } else {
    wmavoice_nan
  }
}

///|
/// `__exp2f_data.tab`: 2^(k/64) for k in [0, 64), as double bit patterns.
let wmavoice_exp2f_tab : FixedArray[UInt64] = [
  0x3ff0000000000000UL, 0x3fefd9b0d3158574UL, 0x3fefb5586cf9890fUL, 0x3fef9301d0125b51UL,
  0x3fef72b83c7d517bUL, 0x3fef54873168b9aaUL, 0x3fef387a6e756238UL, 0x3fef1e9df51fdee1UL,
  0x3fef06fe0a31b715UL, 0x3feef1a7373aa9cbUL, 0x3feedea64c123422UL, 0x3feece086061892dUL,
  0x3feebfdad5362a27UL, 0x3feeb42b569d4f82UL, 0x3feeab07dd485429UL, 0x3feea47eb03a5585UL,
  0x3feea09e667f3bcdUL, 0x3fee9f75e8ec5f74UL, 0x3feea11473eb0187UL, 0x3feea589994cce13UL,
  0x3feeace5422aa0dbUL, 0x3feeb737b0cdc5e5UL, 0x3feec49182a3f090UL, 0x3feed503b23e255dUL,
  0x3feee89f995ad3adUL, 0x3feeff76f2fb5e47UL, 0x3fef199bdd85529cUL, 0x3fef3720dcef9069UL,
  0x3fef5818dcfba487UL, 0x3fef7c97337b9b5fUL, 0x3fefa4afa2a490daUL, 0x3fefd0765b6e4540UL,
]

///|
let wmavoice_exp2f_poly : FixedArray[Double] = [
  0.05550361559341535, 0.2402284522445722, 0.6931471806916203,
]

///|
let wmavoice_exp2f_shift : Double = 6755399441055744.0

///|
let wmavoice_exp2f_invln2n : Double = 46.16624130844683

///|
let wmavoice_exp2f_poly_scaled : FixedArray[Double] = [
  1.6938359250920212e-06, 0.00023459809789509004, 0.021660849396613134,
]

///|
/// glibc `expf`. Arguments in [-104, 89) take the regular path.
fn wmavoice_expf(x : Float) -> Float {
  let xd = x.to_double()
  let abstop = wmavoice_top12(x) & 0x7ff
  if abstop >= wmavoice_top12(Float::from_double(88.0)) {
    if x.reinterpret_as_uint() == 0xff800000U {
      return Float::from_double(0.0)
    }
    if abstop >= 0x7ff {
      return Float::from_double(xd + xd)
    }
    if xd > 88.72283172607422 {
      return wmavoice_inf
    }
    if xd < -103.97207641601562 {
      return Float::from_double(0.0)
    }
  }
  let z = wmavoice_exp2f_invln2n * xd
  let kd = z + wmavoice_exp2f_shift
  let ki = kd.reinterpret_as_uint64()
  let kd = kd - wmavoice_exp2f_shift
  let r = z - kd
  let t = wmavoice_exp2f_tab[(ki & 31UL).to_int()] + (ki << 47)
  let s = t.reinterpret_as_double()
  let z = wmavoice_exp2f_poly_scaled[0] * r + wmavoice_exp2f_poly_scaled[1]
  let r2 = r * r
  let y = wmavoice_exp2f_poly_scaled[2] * r + 1.0
  let y = z * r2 + y
  Float::from_double(y * s)
}

///|
/// `__powf_log2_data.tab`: `(invc, logc)` pairs.
let wmavoice_powf_log2_tab : FixedArray[Double] = [
  1.398907162146528, -0.48430022186289673, 1.3403141896637998, -0.42257122959194704,
  1.286432210124115, -0.3633754347673556, 1.2367150214269895, -0.30651309567405577,
  1.1906977166711752, -0.25180720160537634, 1.1479821020556429, -0.19910014943794563,
  1.1082251448272158, -0.14825100623281615, 1.0711297413057381, -0.09913323807318392,
  1.036437278977283, -0.051632812977629436, 1.0, 0.0, 0.9492859795739057, 0.07508531937943004,
  0.8951049428609004, 0.15987125980713107, 0.8476821620351103, 0.2384046664317681,
  0.8050314851692001, 0.31288288605863257, 0.7664671008843108, 0.38370422656453185,
  0.731428603316328, 0.451211048935815,
]

///|
let wmavoice_powf_log2_poly : FixedArray[Double] = [
  0.288457581109214, -0.36092606229713164, 0.480898481472577, -0.7213474675006291,
  1.4426950408774342,
]

///|
/// `log2_inline` for a normalized float bit pattern `ix`.
fn wmavoice_powf_log2(ix : UInt32) -> Double {
  let tmp = ix - 0x3f330000U
  let i = ((tmp >> 19) & 15U).reinterpret_as_int()
  let top = tmp & 0xff800000U
  let iz = ix - top
  let k = top.reinterpret_as_int() >> 23
  let invc = wmavoice_powf_log2_tab[i * 2]
  let logc = wmavoice_powf_log2_tab[i * 2 + 1]
  let z = Float::reinterpret_from_uint(iz).to_double()
  let r = z * invc - 1.0
  let y0 = logc + k.to_double()
  let r2 = r * r
  let y = wmavoice_powf_log2_poly[0] * r + wmavoice_powf_log2_poly[1]
  let p = wmavoice_powf_log2_poly[2] * r + wmavoice_powf_log2_poly[3]
  let r4 = r2 * r2
  let q = wmavoice_powf_log2_poly[4] * r + y0
  let q = p * r2 + q
  y * r4 + q
}

///|
/// `exp2_inline` without a sign bias.
fn wmavoice_powf_exp2(xd : Double) -> Double {
  // TOINT_INTRINSICS is 0 on x86-64: unscaled polynomial with the scaled shift.
  let kd = xd + 211106232532992.0
  let ki = kd.reinterpret_as_uint64()
  let kd = kd - 211106232532992.0
  let r = xd - kd
  let t = wmavoice_exp2f_tab[(ki & 31UL).to_int()] + (ki << 47)
  let s = t.reinterpret_as_double()
  let z = wmavoice_exp2f_poly[0] * r + wmavoice_exp2f_poly[1]
  let r2 = r * r
  let y = wmavoice_exp2f_poly[2] * r + 1.0
  let y = z * r2 + y
  y * s
}

///|
/// glibc `powf` for a positive normalized base. WMA Voice only evaluates
/// `powf(1.0331663f, idx - 127)` with `idx > 127`.
fn wmavoice_powf(x : Float, y : Float) -> Float {
  let ix = x.reinterpret_as_uint()
  let ylogx = y.to_double() * wmavoice_powf_log2(ix)
  if ylogx <= -150.0 {
    return Float::from_double(0.0)
  }
  if ylogx > 127.99999995700433 {
    return wmavoice_inf
  }
  Float::from_double(wmavoice_powf_exp2(ylogx))
}

///|
/// `tr` of CORE-MATH `log10f`.
let wmavoice_log10f_tr : FixedArray[Double] = [
  1.0, 0.9846153855323792, 0.969696968793869, 0.9552238807082176, 0.9411764703691006,
  0.9275362323969603, 0.9142857138067484, 0.9014084506779909, 0.8888888880610466,
  0.876712329685688, 0.8648648653179407, 0.8533333335071802, 0.8421052638441324,
  0.8311688303947449, 0.8205128200352192, 0.8101265821605921, 0.8000000007450581,
  0.7901234570890665, 0.7804878056049347, 0.7710843365639448, 0.7619047611951828,
  0.7529411762952805, 0.744186045601964, 0.7356321830302477, 0.7272727265954018,
  0.7191011235117912, 0.7111111115664244, 0.7032967042177916, 0.6956521738320589,
  0.6881720423698425, 0.6808510646224022, 0.673684211447835, 0.666666666045785, 0.6597938146442175,
  0.6530612241476774, 0.6464646458625793, 0.6400000005960464, 0.6336633656173944,
  0.627450980246067, 0.6213592234998941, 0.615384615957737, 0.6095238104462624, 0.6037735845893621,
  0.5981308408081532, 0.5925925932824612, 0.5871559642255306, 0.5818181820213795,
  0.5765765774995089, 0.5714285708963871, 0.5663716811686754, 0.5614035092294216,
  0.5565217398107052, 0.551724137738347, 0.5470085479319096, 0.5423728805035353,
  0.5378151256591082, 0.533333333209157, 0.5289256200194359, 0.5245901644229889,
  0.5203252024948597, 0.5161290317773819, 0.5120000001043081, 0.5079365074634552,
  0.5039370078593493, 0.5,
]

///|
/// `tl` of CORE-MATH `log10f`.
let wmavoice_log10f_tl : FixedArray[Double] = [
  -1.3e-14, 0.006733382254487148, 0.013363961962436758, 0.01989482866636773, 0.02632893882345321,
  0.03266911651320212, 0.03891806625787005, 0.045078374747814745, 0.051152522851836545,
  0.05714288568152894, 0.06305174551956262, 0.06888128931932244, 0.07463361794298146,
  0.08031075159304996, 0.0859146289593729, 0.09144711736973943, 0.09691001260357517,
  0.10230504473043435, 0.10763387799534826, 0.11289811883456088, 0.11809931248244974,
  0.12323895183150962, 0.12831847779053213, 0.1333392791529433, 0.1383026985707367,
  0.14321003271157115, 0.14806253517735277, 0.15286141776840995, 0.15760785341221362,
  0.1623029749745032, 0.16694787911021317, 0.17154363071088485, 0.17609125946013648,
  0.18059176014330872, 0.18504610193610807, 0.189455221018118, 0.19382002561163159,
  0.19814140029168809, 0.20242019787913446, 0.20665725058223608, 0.21085336491041193,
  0.215009324428777, 0.21912589150838346, 0.22320380392882286, 0.2272437809974642,
  0.2312465232741833, 0.23521271102264926, 0.23914300410757744, 0.2430380490907497,
  0.24689846968911405, 0.2507248769986627, 0.25451786583884695, 0.2582780153946939,
  0.2620058870291628, 0.2657020340047654, 0.2693669877246214, 0.2730012721648417,
  0.2766053961808743, 0.2801798562863798, 0.2837251380874794, 0.28724171158280315,
  0.29073003893567884, 0.294190571538131, 0.29762374698469635, 0.3010299956639682,
]

///|
/// Bit patterns of the exact powers of ten handled by the shortcut.
let wmavoice_log10f_st : FixedArray[UInt32] = [
  0x3f800000U, 0x41200000U, 0x42c80000U, 0x447a0000U, 0x461c4000U, 0x47c35000U, 0x49742400U,
  0x4b189680U, 0x4cbebc20U, 0x4e6e6b28U, 0x501502f9U, 0U, 0U, 0U, 0U, 0U,
]

///|
let wmavoice_log10f_b : FixedArray[Double] = [
  0.4342944824807513, -0.2171537707191556, 0.14474823783736052,
]

///|
let wmavoice_log10f_c : FixedArray[Double] = [
  0.4342944819032518, -0.2171472409516272, 0.14476482730105739, -0.10857362030408772,
  0.08685889777743865, -0.07238812530018697, 0.062026410488936715,
]

///|
/// CORE-MATH `log10f` (glibc 2.28+). `x` is non-negative in WMA Voice.
fn wmavoice_log10f(x : Float) -> Float {
  let mut ux = x.reinterpret_as_uint()
  if ux < 0x800000U || ux >= 0x7f800000U {
    if ux == 0U || ux >= 0x7f800000U {
      if ux == 0x7f800000U {
        return x
      }
      if ux << 1 == 0U {
        return wmavoice_ninf
      }
      if ux << 1 > 0xff000000U {
        return Float::from_double(x.to_double() + x.to_double())
      }
      return wmavoice_nan
    }
    let n = ux.clz() - 8
    ux = ux << n
    ux = ux - (n.reinterpret_as_uint() << 23)
  }
  let m = ux & 0x7fffffU
  let j = ((m + 0x10000U) >> 17).reinterpret_as_int()
  let ix = wmavoice_log10f_tr[j]
  let l = wmavoice_log10f_tl[j]
  let e = ux.reinterpret_as_int() >> 23
  let e = e - 127
  let je = (((e + 1).reinterpret_as_uint() * 0x4d104d4U) >> 28).reinterpret_as_int()
  if ux == wmavoice_log10f_st[je] {
    return Float::from_double(je.to_double())
  }
  let tz = ((m.to_int64() | (1023L << 23)) << 29).reinterpret_as_double()
  let z = tz * ix - 1.0
  let z2 = z * z
  let r = e.to_double() * 0.3010299956639812 +
    l +
    z * wmavoice_log10f_b[0] +
    z2 * (wmavoice_log10f_b[1] + z * wmavoice_log10f_b[2])
  let ub = Float::from_double(r)
  let lb = r + 9.823253321883385e-11
  if ub.to_double() != lb {
    let f = z *
      (
        wmavoice_log10f_c[0] +
        z * wmavoice_log10f_c[1] +
        z2 *
        (
          wmavoice_log10f_c[2] +
          z * wmavoice_log10f_c[3] +
          z2 *
          (
            wmavoice_log10f_c[4] +
            wmavoice_log10f_c[5] +
            z2 * wmavoice_log10f_c[6]
          )
        )
      )
    let f = f - 5.8314879359043e-17 * e.to_double()
    let f = f + (l - wmavoice_log10f_tl[0])
    let el = e.to_double() * 0.30102999566398125
    let r = el + f
    let ub = Float::from_double(r)
    if (r.reinterpret_as_uint64() & 0xfffffffUL) == 0UL {
      let dr = el - r + f
      let r = r + dr * 32.0
      return Float::from_double(r)
    }
    return ub
  }
  ub
}

///|

///|
