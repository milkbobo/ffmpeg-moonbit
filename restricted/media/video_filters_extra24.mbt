// Additional video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_pseudocolor.c (the pseudocolor filter).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2017 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `pseudocolor` options: per-component expressions, index plane, preset
/// and blend opacity.
pub(all) struct VideoPseudoColorOptions {
  c0 : String
  c1 : String
  c2 : String
  c3 : String
  index : Int32
  preset : Int32
  opacity : Float
}

///|
let video_extra24_curve_coef : Array[Array[Array[Double]]] = [
  [
    [
      -7.5631093e-16,
      7.4289183e-13,
      -2.8525484e-10,
      5.4446085e-08,
      -5.5596238e-06,
      0.00030569325,
      -0.0023137421,
      0.012152095,
    ],
    [
      1.3217636e-15,
      -1.2214648e-12,
      4.4319712e-10,
      -8.0197993e-08,
      7.659837e-06,
      -0.00036523704,
      0.008483667,
      -0.025536888,
    ],
    [
      -1.1446568e-15,
      1.0013446e-12,
      -3.5651575e-10,
      6.6775016e-08,
      -6.7120346e-06,
      0.00027346619,
      0.0047969657,
      0.011971441,
    ],
  ],
  [
    [
      -3.9848859e-18,
      9.4821649e-14,
      -6.7371977e-11,
      1.8469937e-08,
      -2.5359307e-06,
      0.00017959053,
      0.00039782564,
      0.00028845935,
    ],
    [
      6.8408539e-16,
      -6.5499979e-13,
      2.4562526e-10,
      -4.5989298e-08,
      4.5723324e-06,
      -0.00022111913,
      0.0052023164,
      -0.011226064,
    ],
    [
      -2.992147e-15,
      2.5864165e-12,
      -8.7403799e-10,
      1.4713388e-07,
      -1.2701505e-05,
      0.00045159935,
      0.0031087989,
      0.019122831,
    ],
  ],
  [
    [
      3.6196089e-16,
      -3.3623041e-13,
      1.232401e-10,
      -2.276906e-08,
      2.2297792e-06,
      -0.00012567829,
      0.0099791629,
      0.057247918,
    ],
    [
      5.0262888e-16,
      -5.3193896e-13,
      2.2451715e-10,
      -4.7529623e-08,
      5.1374873e-06,
      -0.00023260136,
      0.0031502825,
      0.015362491,
    ],
    [
      -1.7782261e-16,
      2.2487839e-13,
      -1.0610236e-10,
      2.4112644e-08,
      -2.6331623e-06,
      8.9499751e-05,
      0.0021386328,
      0.53824268,
    ],
  ],
  [
    [
      9.4850045e-16,
      -8.6629383e-13,
      3.0310944e-10,
      -5.1340396e-08,
      4.6024275e-06,
      -0.00022744239,
      0.0045559993,
      0.2566235,
    ],
    [
      9.6461041e-17,
      -6.9209477e-14,
      1.7625397e-11,
      -2.0229773e-09,
      1.490011e-07,
      -1.9315187e-05,
      0.0058967339,
      0.0039544827,
    ],
    [
      5.1785449e-16,
      -3.6663004e-13,
      1.024999e-10,
      -1.5431998e-08,
      1.5007941e-06,
      -0.00012001502,
      0.0076951526,
      0.32292815,
    ],
  ],
  [
    [
      -4.368389e-15,
      3.7020347e-12,
      -1.1712592e-09,
      1.640179e-07,
      -8.6842919e-06,
      -1.8542465e-06,
      0.0084485325,
      0.16267077,
    ],
    [
      -4.0011069e-16,
      2.7861423e-13,
      -6.3388921e-11,
      5.8872238e-09,
      -5.4466522e-07,
      1.8037114e-05,
      0.010599869,
      0.076914696,
    ],
    [
      -2.8242609e-15,
      2.9234108e-12,
      -1.1726546e-09,
      2.2552115e-07,
      -2.0059387e-05,
      0.00050595552,
      0.017714932,
      0.27271836,
    ],
  ],
  [
    [
      -9.5484131e-16,
      9.6988184e-13,
      -4.0058766e-10,
      8.5743924e-08,
      -9.9644797e-06,
      0.00059197908,
      -0.010361579,
      0.033164429,
    ],
    [
      1.2731941e-17,
      -9.4238449e-15,
      2.2808841e-12,
      -1.1548296e-10,
      -2.3888913e-08,
      3.898668e-06,
      0.002587933,
      0.12769733,
    ],
    [
      4.6004608e-16,
      -5.0686849e-13,
      2.2753449e-10,
      -5.3074099e-08,
      6.7196096e-06,
      -0.0004412002,
      0.013435551,
      0.28293355,
    ],
  ],
  [
    [
      0.0,
      0.0,
      0.0,
      0.0,
      1.983938313e-06,
      -0.0007618323,
      0.2,
      -1.5707963267948966,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      1.983938313e-06,
      -0.0007618323,
      0.2,
      -1.5707963267948966,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      1.983938313e-06,
      -0.0007618323,
      0.2,
      -1.5707963267948966,
    ],
  ],
  [
    [
      -1.682e-15,
      1.4982e-12,
      -5.0442e-10,
      8.049e-08,
      -6.1903e-06,
      0.00015821,
      0.0064359,
      0.62887,
    ],
    [
      1.2526e-15,
      -1.2203e-12,
      4.7013e-10,
      -8.936e-08,
      8.3839e-06,
      -0.00036642,
      0.014784,
      -0.0098075,
    ],
    [
      1.4755e-15,
      -1.6765e-12,
      7.3188e-10,
      -1.5522e-07,
      1.6406e-05,
      -0.00077883,
      0.014502,
      0.21597,
    ],
  ],
  [
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
  ],
  [
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
  ],
  [
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
  ],
  [
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
  ],
  [
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
    [
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.00390625,
      0.0,
    ],
  ],
]

///|
let video_extra24_curve_offset : Array[Array[Double]] = [
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, -9.0, 9.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
  [0.0, 0.0, 0.0],
]

///|
let video_extra24_curve_fun : Array[Array[Int32]] = [
  [0, 0, 0],
  [0, 0, 0],
  [0, 0, 0],
  [0, 0, 0],
  [0, 0, 0],
  [0, 0, 0],
  [1, 1, 1],
  [0, 0, 0],
  [2, 0, 3],
  [4, 0, 5],
  [6, 0, 7],
  [7, 0, 6],
  [7, 0, 7],
  [8, 0, 9],
]

///|
let video_extra24_curve_yuv : Array[Bool] = [
  false,
  false,
  false,
  false,
  false,
  false,
  false,
  false,
  true,
  true,
  true,
  true,
  true,
  true,
]

///|
let video_extra24_ranges : Array[Array[Array[Int32]]] = [
  [[0, 1, 1, 1]],
  [[0, 1, 16, 256], [16, 256, 236, 256], [236, 256, 256, 256]],
  [
    [0, 1, 16, 256],
    [16, 256, 22, 256],
    [22, 256, 226, 256],
    [226, 256, 236, 256],
    [236, 256, 256, 256],
  ],
  [[0, 1, 32, 256], [32, 256, 1, 1]],
  [[0, 1, 214, 256], [214, 256, 224, 256], [224, 256, 1, 1]],
  [
    [0, 1, 4096, 65536],
    [4096, 65536, 60161, 65536],
    [60161, 65536, 1, 1],
  ],
  [
    [0, 1, 1280, 65536],
    [1280, 65536, 62977, 65536],
    [62977, 65536, 1, 1],
  ],
  [
    [0, 1, 256, 65536],
    [256, 65536, 65280, 65536],
    [65280, 65536, 1, 1],
  ],
]

///|
let video_extra24_fills : Array[Array[Array[Double]]] = [
  [[0.5, 0.0, 0.5, 1.0], [-1.0, -1.0, -1.0, 1.0], [1.0, 0.0, 0.0, 1.0]],
  [
    [0.5, 0.0, 0.5, 1.0],
    [0.0, 1.0, 1.0, 1.0],
    [-1.0, -1.0, -1.0, 1.0],
    [1.0, 1.0, 0.0, 1.0],
    [1.0, 0.0, 0.0, 1.0],
  ],
  [[0.8, 0.4, 0.8, 1.0], [-1.0, -1.0, -1.0, 1.0]],
  [[-1.0, -1.0, -1.0, 1.0], [1.0, 0.3, 0.6, 1.0], [1.0, 0.2, 0.5, 1.0]],
]

///|
let video_extra24_preset_curve : Array[Int32] = [
  0, 1, 2, 3, 4, 5, -1, -1, -1, -1, 6, -1, -1, -1, 7, 8, 9, 10, 11, 12, 13,
]

///|
let video_extra24_preset_range_id : Array[Int32] = [
  0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 0, 5, 6, 7, 0, 0, 0, 0, 0, 0, 0,
]

///|
let video_extra24_preset_fill_id : Array[Int32] = [
  -1, -1, -1, -1, -1, -1, 0, 1, 2, 3, -1, 0, 0, 0, -1, -1, -1, -1, -1, -1, -1,
]
///|
fn video_extra24_limit(x : Double) -> Double {
  if x < 0.0 {
    0.0
  } else if x > 1.0 {
    1.0
  } else {
    x
  }
}

///|
fn video_extra24_curve_fun_apply(fun : Int32, x : Double) -> Double {
  let pi = 3.14159265358979323846
  match fun {
    0 => video_extra24_limit(x)
    1 => 0.5 * av_sin(x) + 0.5
    2 => 0.25 * av_sin(2.0 * x * pi - pi) + 0.5
    3 => 0.25 * av_sin(2.0 * x * pi) + 0.5
    4 => 0.25 * av_cos(2.0 * x * pi + pi) + 0.75
    5 => 0.25 * av_sin(2.0 * x * pi) + 0.5
    6 => 0.75 - 0.25 * av_cos(2.0 * x * pi)
    7 => 0.25 + 0.25 * av_cos(2.0 * x * pi)
    8 => 0.5 + 0.15 * av_sin(5.0 * x * pi + pi)
    _ => 0.5 + 0.15 * av_cos(6.0 * x * pi + 1.5707963267948966)
  }
}

///|
fn video_extra24_poly_eval(
  coef : Array[Double],
  x : Double,
  fun : Int32,
) -> Double {
  let mut res = 0.0
  for i in 0..<8 {
    res = res + av_pow(x, i.to_double()) * coef[7 - i]
  }
  video_extra24_curve_fun_apply(fun, res)
}

///|
fn video_extra24_rgb_to_y(r : Double, g : Double, b : Double) -> Double {
  (0.21260 * 219.0 / 255.0) * r +
  (0.71520 * 219.0 / 255.0) * g +
  (0.07220 * 219.0 / 255.0) * b
}

///|
fn video_extra24_rgb_to_u(
  r : Double,
  g : Double,
  b : Double,
  maxf : Double,
) -> Double {
  -(0.11457 * 224.0 / 255.0) * r -
  (0.38543 * 224.0 / 255.0) * g +
  (0.50000 * 224.0 / 255.0) * b +
  maxf * 0.5
}

///|
fn video_extra24_rgb_to_v(
  r : Double,
  g : Double,
  b : Double,
  maxf : Double,
) -> Double {
  (0.50000 * 224.0 / 255.0) * r -
  (0.45415 * 224.0 / 255.0) * g -
  (0.04585 * 224.0 / 255.0) * b +
  maxf * 0.5
}

///|
fn video_extra24_yuv_to_r(
  y : Double,
  u : Double,
  v : Double,
  maxf : Double,
) -> Double {
  let wr = 0.2126
  let vmax = 0.615
  ignore(u)
  (y + v * (1.0 - wr) / vmax) * maxf
}

///|
fn video_extra24_yuv_to_g(
  y : Double,
  u : Double,
  v : Double,
  maxf : Double,
) -> Double {
  let wr = 0.2126
  let wb = 0.0722
  let wg = 1.0 - wr - wb
  let umax = 0.436
  let vmax = 0.615
  (y - (u * wb * (1.0 - wb) / (umax * wg)) -
    (v * wr * (1.0 - wr) / (vmax * wg))) * maxf
}

///|
fn video_extra24_yuv_to_b(
  y : Double,
  u : Double,
  v : Double,
  maxf : Double,
) -> Double {
  let wb = 0.0722
  let umax = 0.436
  ignore(v)
  (y + u * (1.0 - wb) / umax) * maxf
}

///|
fn video_extra24_build_lut(
  options : VideoPseudoColorOptions,
  width : Int32,
  height : Int32,
  depth : Int32,
  max : Int32,
  lut_len : Int32,
  rgb : Bool,
  nb_planes : Int32,
) -> Array[FixedArray[Float]] raise VideoGeometryError {
  let luts : Array[FixedArray[Float]] = []
  for _ in 0..<4 {
    luts.push(FixedArray::make(lut_len, 0.0F))
  }
  let maxf = max.to_double()
  if options.preset < 0 {
    let exprs : Array[String] = [
      options.c0,
      options.c1,
      options.c2,
      options.c3,
    ]
    let names : Array[String] = [
      "w",
      "h",
      "val",
      "ymin",
      "umin",
      "vmin",
      "amin",
      "ymax",
      "umax",
      "vmax",
      "amax",
    ]
    let values : Array[Double] = Array::make(11, 0.0)
    values[0] = width.to_double()
    values[1] = height.to_double()
    let shift = 1 << (depth - 8)
    let minv = (16 * shift).to_double()
    values[3] = minv
    values[4] = minv
    values[5] = minv
    values[6] = 0.0
    values[7] = (235 * shift).to_double()
    values[8] = (240 * shift).to_double()
    values[9] = (240 * shift).to_double()
    values[10] = maxf
    for color in 0..<nb_planes {
      let source = exprs[color]
      if source == "val" {
        for val in 0..<lut_len {
          luts[color][val] = Float::from_int(val)
        }
      } else {
        let expr = match av_expr_parse(source, const_names=names) {
          Ok(value) => value
          Err(message) =>
            raise VideoGeometryError(
              "Error when parsing the expression '\{source}' for the component \{color} and color \{color}: \{message}",
            )
        }
        for val in 0..<lut_len {
          values[2] = val.to_double()
          let res = expr.eval(values)
          if res.is_nan() {
            raise VideoGeometryError(
              "Error when evaluating the expression '\{source}' for the value \{val} for the component \{color}",
            )
          }
          luts[color][val] = Float::from_double(res)
        }
      }
    }
  } else {
    let preset = options.preset.to_int()
    let curve_id = video_extra24_preset_curve[preset]
    let range_id = video_extra24_preset_range_id[preset]
    let fill_id = video_extra24_preset_fill_id[preset]
    let segs = video_extra24_ranges[range_id]
    for seg in 0..<segs.length() {
      let range = segs[seg]
      let sn = range[0].to_int64()
      let sd = range[1].to_int64()
      let en = range[2].to_int64()
      let ed = range[3].to_int64()
      let start = (((max + 1).to_int64() * sn + sd - 1L) / sd).to_int()
      let end = (((max + 1).to_int64() * en + ed - 1L) / ed).to_int()
      if curve_id >= 0 {
        let coef = video_extra24_curve_coef[curve_id]
        let off = video_extra24_curve_offset[curve_id]
        let funs = video_extra24_curve_fun[curve_id]
        let cyuv = video_extra24_curve_yuv[curve_id]
        for i in start..<end {
          let lf = i.to_double() / maxf * 256.0
          let mut g = video_extra24_poly_eval(coef[1], lf + off[1], funs[1])
          let mut b = video_extra24_poly_eval(coef[2], lf + off[2], funs[2])
          let mut r = video_extra24_poly_eval(coef[0], lf + off[0], funs[0])
          if !cyuv || !rgb {
            g = g * maxf
            b = b * maxf
            r = r * maxf
          }
          if !rgb && !cyuv {
            let y = video_extra24_rgb_to_y(r, g, b)
            let u = video_extra24_rgb_to_u(r, g, b, maxf)
            let v = video_extra24_rgb_to_v(r, g, b, maxf)
            r = v
            g = y
            b = u
          } else if rgb && cyuv {
            let y = g
            let u = b - 0.5
            let v = r - 0.5
            let rr = video_pixel_clip_double(
              video_extra24_yuv_to_r(y, u, v, maxf),
              0.0,
              maxf,
            )
            let gg = video_pixel_clip_double(
              video_extra24_yuv_to_g(y, u, v, maxf),
              0.0,
              maxf,
            )
            let bb = video_pixel_clip_double(
              video_extra24_yuv_to_b(y, u, v, maxf),
              0.0,
              maxf,
            )
            r = rr
            g = gg
            b = bb
          }
          luts[0][i] = Float::from_double(g)
          luts[1][i] = Float::from_double(b)
          luts[2][i] = Float::from_double(r)
          luts[3][i] = Float::from_double(maxf)
        }
      } else {
        let fill = video_extra24_fills[fill_id][seg]
        let mut g = fill[1]
        let mut b = fill[2]
        let mut r = fill[0]
        let a = fill[3]
        if g >= 0.0 && b >= 0.0 && r >= 0.0 {
          g = g * maxf
          b = b * maxf
          r = r * maxf
          if !rgb {
            let y = video_extra24_rgb_to_y(r, g, b)
            let u = video_extra24_rgb_to_u(r, g, b, maxf)
            let v = video_extra24_rgb_to_v(r, g, b, maxf)
            r = v
            g = y
            b = u
          }
        }
        for i in start..<end {
          luts[0][i] = Float::from_double(g)
          luts[1][i] = Float::from_double(b)
          luts[2][i] = Float::from_double(r)
          luts[3][i] = Float::from_double(a * maxf)
        }
      }
    }
  }
  luts
}

///|
fn video_pixel_pseudocolor(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoPseudoColorOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let depth = info.depth
  if info.is_float || info.big_endian {
    raise VideoGeometryError("pseudocolor does not support this pixel format")
  }
  let ok_depth = depth == 8 ||
    depth == 9 ||
    depth == 10 ||
    depth == 12 ||
    depth == 14 ||
    depth == 16
  if !ok_depth {
    raise VideoGeometryError("pseudocolor does not support this pixel format")
  }
  let expected_bytes = if depth <= 8 {
    1
  } else {
    2
  }
  let valid = match layout {
    Packed(step) =>
      (info.model is GrayModel) &&
      !info.alpha &&
      step == expected_bytes
    PlanarRgb(sample_bytes~, alpha~) =>
      (info.model is RgbModel) &&
      sample_bytes == expected_bytes &&
      (!alpha || depth != 9)
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      let sampling_ok = (chroma_w_shift == 1 && chroma_h_shift == 1) ||
        (chroma_w_shift == 1 && chroma_h_shift == 0) ||
        (chroma_w_shift == 0 && chroma_h_shift == 0)
      let alpha_ok = if !alpha {
        true
      } else {
        match depth {
          8 | 9 | 10 | 16 => true
          12 => !(chroma_w_shift == 1 && chroma_h_shift == 1)
          _ => false
        }
      }
      (info.model is YuvModel) &&
      sample_bytes == expected_bytes &&
      !info.full_range &&
      sampling_ok &&
      alpha_ok
    }
    _ => false
  }
  if !valid {
    raise VideoGeometryError("pseudocolor does not support this pixel format")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let nb_planes = spans.length()
  if options.index >= nb_planes {
    raise VideoGeometryError("index out of allowed range")
  }
  let max = (1 << depth) - 1
  let lut_len = max + 1
  let rgb = info.model is RgbModel
  let (hsub, vsub) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) => (
      chroma_w_shift,
      chroma_h_shift,
    )
    _ => (0, 0)
  }
  let luts = video_extra24_build_lut(
    options,
    frame.width,
    frame.height,
    depth,
    max,
    lut_len,
    rgb,
    nb_planes,
  )
  let src = frame.data.to_fixedarray()
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  let opacity = options.opacity
  let index = options.index
  for p in 0..<nb_planes {
    let span = spans[p]
    let tw = span.width
    let th = span.height
    let tstep = span.step
    let idxspan = spans[index]
    let mut mode = 0
    if hsub == 1 && vsub == 1 {
      if index == 0 || index == 3 {
        if !(p == 0 || p == 3) {
          mode = 1
        }
      } else if !(p == 1 || p == 2) {
        mode = 3
      }
    } else if hsub == 1 && vsub == 0 {
      if index == 0 || index == 3 {
        if !(p == 0 || p == 3) {
          mode = 2
        }
      } else if !(p == 1 || p == 2) {
        mode = 4
      }
    }
    let lut = luts[p]
    for y in 0..<th {
      for x in 0..<tw {
        let mut iy = y
        let mut ix = x
        if mode == 1 {
          iy = y << 1
          ix = x << 1
        } else if mode == 2 {
          ix = x << 1
        } else if mode == 3 {
          iy = y >> 1
          ix = x >> 1
        } else if mode == 4 {
          ix = x >> 1
        }
        let ioff = idxspan.offset + (iy * idxspan.width + ix) * idxspan.step
        let ival = if idxspan.step == 1 {
          src[ioff].to_int() & 0xFF
        } else {
          video_pixel_read(src, ioff, 2, false)
        }
        let lv = lut[ival]
        let v = video_pixel_trunc(lv.to_double())
        let off = span.offset + (y * tw + x) * tstep
        let sval = if tstep == 1 {
          src[off].to_int() & 0xFF
        } else {
          video_pixel_read(src, off, 2, false)
        }
        if v >= 0 && v <= max {
          let v0 = Float::from_int(sval)
          let v1 = Float::from_int(v)
          let res = v0 + (v1 - v0) * opacity
          let rv = video_pixel_trunc(res.to_double())
          if tstep == 1 {
            out[off] = rv.to_byte()
          } else {
            video_pixel_write(out, off, 2, false, rv)
          }
        } else if tstep == 1 {
          out[off] = src[off]
        } else {
          video_pixel_write(out, off, 2, false, sval)
        }
      }
    }
  }
  {
    width: frame.width,
    height: frame.height,
    data: Bytes::from_array(out[:]),
  }
}
