///|
/// Constant tables of the FFmpeg VP3/Theora decoder that live in C code
/// rather than vp3data.h: `ModeAlphabet`, `hilbert_offset`,
/// `predictor_transform`, `compatible_frame` from `libavcodec/vp3.c`, and
/// the standard zigzag scan `ff_zigzag_direct` used to build the VP3
/// transpose permutation.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003-2004 The FFmpeg project
/// Copyright (c) 2019 Peter Ross
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let mode_inter_no_mv : Int = 0

///|
let mode_intra : Int = 1

///|
let mode_inter_plus_mv : Int = 2

///|
let mode_inter_last_mv : Int = 3

///|
let mode_inter_prior_last : Int = 4

///|
let mode_using_golden : Int = 5

///|
let mode_golden_mv : Int = 6

///|
let mode_inter_fourmv : Int = 7

///|
let mode_copy : Int = 8

///|
let sb_not_coded : Int = 0

///|
let sb_partially_coded : Int = 1

///|
let sb_fully_coded : Int = 2

///|
let maximum_long_bit_run : Int = 4129

///|
let theora_mode_alphabet : Array[Int] = [
  3, 4, 2, 0, 1, 5, 6, 7,
  3, 4, 0, 2, 1, 5, 6, 7,
  3, 2, 4, 0, 1, 5, 6, 7,
  3, 2, 0, 4, 1, 5, 6, 7,
  0, 3, 4, 2, 1, 5, 6, 7,
  0, 5, 3, 4, 2, 1, 6, 7,
]

///|
let theora_hilbert_offset : Array[Int] = [
  0, 0, 1, 0, 1, 1, 0, 1,
  0, 2, 0, 3, 1, 3, 1, 2,
  2, 2, 2, 3, 3, 3, 3, 2,
  3, 1, 2, 1, 2, 0, 3, 0,
]

///|
let theora_predictor_transform : Array[Int] = [
  0, 0, 0, 0,
  0, 0, 0, 128,
  0, 0, 128, 0,
  0, 0, 53, 75,
  0, 128, 0, 0,
  0, 64, 0, 64,
  0, 128, 0, 0,
  0, 0, 53, 75,
  128, 0, 0, 0,
  0, 0, 0, 128,
  64, 0, 64, 0,
  0, 0, 53, 75,
  0, 128, 0, 0,
  -104, 116, 0, 116,
  24, 80, 24, 0,
  -104, 116, 0, 116,
]

///|
let theora_compatible_frame : Array[Int] = [1, 0, 1, 1, 1, 2, 2, 1, 3]

///|
let theora_zigzag_direct : Array[Int] = [
  0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
  12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
  35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
  58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63,
]
