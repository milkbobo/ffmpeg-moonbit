// Moved to the restricted shared package on 2026-12-08 (Classic aptX tables only; aptX HD tables stay outside restricted/).
///|
/// aptX / aptX HD quantization tables and QMF coefficients, extracted
/// verbatim from FFmpeg 9.0.3 `libavcodec/aptx.c` and `aptx.h`.
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>

///|
pub let aptx_quantize_intervals_LF : FixedArray[Int32] = [
  -9948, 9948, 29860, 49808, 69822, 89926, 110144, 130502, 151026, 171738, 192666,
  213832, 235264, 256982, 279014, 301384, 324118, 347244, 370790, 394782, 419250,
  444226, 469742, 495832, 522536, 549890, 577936, 606720, 636290, 666700, 698006,
  730270, 763562, 797958, 833538, 870398, 908640, 948376, 989740, 1032874, 1077948,
  1125150, 1174700, 1226850, 1281900, 1340196, 1402156, 1468282, 1539182, 1615610,
  1698514, 1789098, 1888944, 2000168, 2125700, 2269750, 2438670, 2642660, 2899462,
  3243240, 3746078, 4535138, 5664098, 7102424, 8897462,
]

///|
pub let aptx_quantize_intervals_MLF : FixedArray[Int32] = [
  -89806, 89806, 278502, 494338, 759442, 1113112, 1652322, 2720256, 5190186,
]

///|
pub let aptx_quantize_intervals_MHF : FixedArray[Int32] = [-194080, 194080, 890562]

///|
pub let aptx_quantize_intervals_HF : FixedArray[Int32] = [
  -163006, 163006, 542708, 1120554, 2669238,
]

///|
pub let aptx_invert_quantize_dither_factors_LF : FixedArray[Int32] = [
  9948, 9948, 9962, 9988, 10026, 10078, 10142, 10218, 10306, 10408, 10520, 10646,
  10784, 10934, 11098, 11274, 11462, 11664, 11880, 12112, 12358, 12618, 12898, 13194,
  13510, 13844, 14202, 14582, 14988, 15422, 15884, 16380, 16912, 17484, 18098, 18762,
  19480, 20258, 21106, 22030, 23044, 24158, 25390, 26760, 28290, 30008, 31954, 34172,
  36728, 39700, 43202, 47382, 52462, 58762, 66770, 77280, 91642, 112348, 144452,
  199326, 303512, 485546, 643414, 794914, 1000124,
]

///|
pub let aptx_invert_quantize_dither_factors_MLF : FixedArray[Int32] = [
  89806, 89806, 98890, 116946, 148158, 205512, 333698, 734236, 1735696,
]

///|
pub let aptx_invert_quantize_dither_factors_MHF : FixedArray[Int32] = [
  194080, 194080, 502402,
]

///|
pub let aptx_invert_quantize_dither_factors_HF : FixedArray[Int32] = [
  163006, 163006, 216698, 361148, 1187538,
]

///|
pub let aptx_quantize_factor_select_offset_LF : FixedArray[Int32] = [
  0, -21, -19, -17, -15, -12, -10, -8, -6, -4, -1, 1, 3, 6, 8, 10, 13, 15, 18, 20,
  23, 26, 29, 31, 34, 37, 40, 43, 47, 50, 53, 57, 60, 64, 68, 72, 76, 80, 85, 89,
  94, 99, 105, 110, 116, 123, 129, 136, 144, 152, 161, 171, 182, 194, 207, 223, 241,
  263, 291, 328, 382, 467, 522, 522, 522,
]

///|
pub let aptx_quantize_factor_select_offset_MLF : FixedArray[Int32] = [
  0, -14, 6, 29, 58, 96, 154, 270, 521,
]

///|
pub let aptx_quantize_factor_select_offset_MHF : FixedArray[Int32] = [0, -33, 136]

///|
pub let aptx_quantize_factor_select_offset_HF : FixedArray[Int32] = [
  0, -8, 33, 95, 262,
]

///|
pub let aptx_quantization_factors : FixedArray[Int32] = [
  2048, 2093, 2139, 2186, 2233, 2282, 2332, 2383, 2435, 2489, 2543, 2599, 2656, 2714,
  2774, 2834, 2896, 2960, 3025, 3091, 3158, 3228, 3298, 3371, 3444, 3520, 3597, 3676,
  3756, 3838, 3922, 4008,
]

///|
pub let aptx_qmf_outer_coeffs : FixedArray[FixedArray[Int32]] = [
  [
    730, -413, -9611, 43626, -121026, 269973, -585547, 2801966, 697128, -160481,
    27611, 8478, -10043, 3511, 688, -897,
  ],
  [
    -897, 688, 3511, -10043, 8478, 27611, -160481, 697128, 2801966, -585547, 269973,
    -121026, 43626, -9611, -413, 730,
  ],
]

///|
pub let aptx_qmf_inner_coeffs : FixedArray[FixedArray[Int32]] = [
  [
    1033, -584, -13592, 61697, -171156, 381799, -828088, 3962579, 985888, -226954,
    39048, 11990, -14203, 4966, 973, -1268,
  ],
  [
    -1268, 973, 4966, -14203, 11990, 39048, -226954, 985888, 3962579, -828088, 381799,
    -171156, 61697, -13592, -584, 1033,
  ],
]

///|
/// Forward quantizer dither factors from FFmpeg 9.0.3 `aptx.c`.
/// Original code copyright (C) 2017 Aurelien Jacobs.
/// Original FFmpeg code and this port are licensed LGPL-2.1-or-later.
pub let aptx_encode_dither_lf : FixedArray[Int32] = [
  0, 4, 7, 10, 13, 16, 19, 22, 26, 28, 32, 35, 38, 41, 44, 47, 51, 54, 58, 62, 65,
  70, 74, 79, 84, 90, 95, 102, 109, 116, 124, 133, 143, 154, 166, 180, 195, 212,
  231, 254, 279, 308, 343, 383, 430, 487, 555, 639, 743, 876, 1045, 1270, 1575, 2002,
  2628, 3591, 5177, 8026, 13719, 26047, 45509, 39467, 37875, 51303, 0,
]

///|
pub let aptx_encode_dither_mlf : FixedArray[Int32] = [
  0, 2271, 4514, 7803, 14339, 32047, 100135, 250365, 0,
]

///|
pub let aptx_encode_dither_mhf : FixedArray[Int32] = [0, 77081, 0]

///|
pub let aptx_encode_dither_hf : FixedArray[Int32] = [0, 13423, 36113, 206598, 0]

