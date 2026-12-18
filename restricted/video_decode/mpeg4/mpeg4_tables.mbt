///|
/// Tables for the MPEG-4 Part 2 Visual decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/mpeg4data.h`,
/// `libavcodec/mpeg4videodata.h`, `libavcodec/h263data.c` and
/// `libavcodec/mpegvideodata.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard, Copyright (c) 2001 Juan J.
/// Sierralta P. and Copyright (c) 2002-2004 Michael Niedermayer.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let m4_dc_lum_tab : Array[Int] = [
  3, 3, 3, 2, 2, 2, 2, 3, 1, 3, 1, 4, 1, 5,
  1, 6, 1, 7, 1, 8, 1, 9, 1, 10, 1, 11,
]

///|
let m4_dc_chrom_tab : Array[Int] = [
  3, 2, 2, 2, 1, 2, 1, 3, 1, 4, 1, 5, 1, 6,
  1, 7, 1, 8, 1, 9, 1, 10, 1, 11, 1, 12,
]

///|
let m4_intra_vlc : Array[Int] = [
  0x2, 2, 0x6, 3, 0xf, 4, 0xd, 5, 0xc, 5, 0x15, 6, 0x13, 6,
  0x12, 6, 0x17, 7, 0x1f, 8, 0x1e, 8, 0x1d, 8, 0x25, 9, 0x24, 9,
  0x23, 9, 0x21, 9, 0x21, 10, 0x20, 10, 0xf, 10, 0xe, 10, 0x7, 11,
  0x6, 11, 0x20, 11, 0x21, 11, 0x50, 12, 0x51, 12, 0x52, 12, 0xe, 4,
  0x14, 6, 0x16, 7, 0x1c, 8, 0x20, 9, 0x1f, 9, 0xd, 10, 0x22, 11,
  0x53, 12, 0x55, 12, 0xb, 5, 0x15, 7, 0x1e, 9, 0xc, 10, 0x56, 12,
  0x11, 6, 0x1b, 8, 0x1d, 9, 0xb, 10, 0x10, 6, 0x22, 9, 0xa, 10,
  0xd, 6, 0x1c, 9, 0x8, 10, 0x12, 7, 0x1b, 9, 0x54, 12, 0x14, 7,
  0x1a, 9, 0x57, 12, 0x19, 8, 0x9, 10, 0x18, 8, 0x23, 11, 0x17, 8,
  0x19, 9, 0x18, 9, 0x7, 10, 0x58, 12, 0x7, 4, 0xc, 6, 0x16, 8,
  0x17, 9, 0x6, 10, 0x5, 11, 0x4, 11, 0x59, 12, 0xf, 6, 0x16, 9,
  0x5, 10, 0xe, 6, 0x4, 10, 0x11, 7, 0x24, 11, 0x10, 7, 0x25, 11,
  0x13, 7, 0x5a, 12, 0x15, 8, 0x5b, 12, 0x14, 8, 0x13, 8, 0x1a, 8,
  0x15, 9, 0x14, 9, 0x13, 9, 0x12, 9, 0x11, 9, 0x26, 11, 0x27, 11,
  0x5c, 12, 0x5d, 12, 0x5e, 12, 0x5f, 12, 0x3, 7,
]

///|
let m4_intra_level : Array[Int] = [
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14,
  15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 1,
  2, 3, 4, 5, 6, 7, 8, 9, 10, 1, 2, 3, 4, 5,
  1, 2, 3, 4, 1, 2, 3, 1, 2, 3, 1, 2, 3, 1,
  2, 3, 1, 2, 1, 2, 1, 1, 1, 1, 1, 1, 2, 3,
  4, 5, 6, 7, 8, 1, 2, 3, 1, 2, 1, 2, 1, 2,
  1, 2, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 1,
]

///|
let m4_intra_run : Array[Int] = [
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2,
  3, 3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 6, 7,
  7, 7, 8, 8, 9, 9, 10, 11, 12, 13, 14, 0, 0, 0,
  0, 0, 0, 0, 0, 1, 1, 1, 2, 2, 3, 3, 4, 4,
  5, 5, 6, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
  17, 18, 19, 20,
]

///|
let m4_inter_vlc : Array[Int] = [
  0x2, 2, 0xf, 4, 0x15, 6, 0x17, 7, 0x1f, 8, 0x25, 9, 0x24, 9,
  0x21, 10, 0x20, 10, 0x7, 11, 0x6, 11, 0x20, 11, 0x6, 3, 0x14, 6,
  0x1e, 8, 0xf, 10, 0x21, 11, 0x50, 12, 0xe, 4, 0x1d, 8, 0xe, 10,
  0x51, 12, 0xd, 5, 0x23, 9, 0xd, 10, 0xc, 5, 0x22, 9, 0x52, 12,
  0xb, 5, 0xc, 10, 0x53, 12, 0x13, 6, 0xb, 10, 0x54, 12, 0x12, 6,
  0xa, 10, 0x11, 6, 0x9, 10, 0x10, 6, 0x8, 10, 0x16, 7, 0x55, 12,
  0x15, 7, 0x14, 7, 0x1c, 8, 0x1b, 8, 0x21, 9, 0x20, 9, 0x1f, 9,
  0x1e, 9, 0x1d, 9, 0x1c, 9, 0x1b, 9, 0x1a, 9, 0x22, 11, 0x23, 11,
  0x56, 12, 0x57, 12, 0x7, 4, 0x19, 9, 0x5, 11, 0xf, 6, 0x4, 11,
  0xe, 6, 0xd, 6, 0xc, 6, 0x13, 7, 0x12, 7, 0x11, 7, 0x10, 7,
  0x1a, 8, 0x19, 8, 0x18, 8, 0x17, 8, 0x16, 8, 0x15, 8, 0x14, 8,
  0x13, 8, 0x18, 9, 0x17, 9, 0x16, 9, 0x15, 9, 0x14, 9, 0x13, 9,
  0x12, 9, 0x11, 9, 0x7, 10, 0x6, 10, 0x5, 10, 0x4, 10, 0x24, 11,
  0x25, 11, 0x26, 11, 0x27, 11, 0x58, 12, 0x59, 12, 0x5a, 12, 0x5b, 12,
  0x5c, 12, 0x5d, 12, 0x5e, 12, 0x5f, 12, 0x3, 7,
]

///|
let m4_inter_level : Array[Int] = [
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2,
  3, 4, 5, 6, 1, 2, 3, 4, 1, 2, 3, 1, 2, 3,
  1, 2, 3, 1, 2, 3, 1, 2, 1, 2, 1, 2, 1, 2,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 2, 3, 1, 2, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 1,
]

///|
let m4_inter_run : Array[Int] = [
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1,
  1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4,
  5, 5, 5, 6, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10,
  11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24,
  25, 26, 0, 0, 0, 1, 1, 2, 3, 4, 5, 6, 7, 8,
  9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22,
  23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36,
  37, 38, 39, 40,
]

///|
let m4_mb_type_b_tab : Array[Int] = [
  1, 1, 1, 2, 1, 3, 1, 4,
]

///|
let m4_intra_mcbpc_code : Array[Int] = [
  1, 1, 2, 3, 1, 1, 2, 3, 1,
]

///|
let m4_intra_mcbpc_bits : Array[Int] = [
  1, 3, 3, 3, 4, 6, 6, 6, 9,
]

///|
let m4_inter_mcbpc_code : Array[Int] = [
  1, 3, 2, 5, 3, 4, 3, 3, 3, 7, 6, 5, 4, 4,
  3, 2, 2, 5, 4, 5, 1, 0, 0, 0, 2, 12, 14, 15,
]

///|
let m4_inter_mcbpc_bits : Array[Int] = [
  1, 4, 4, 6, 5, 8, 8, 7, 3, 7, 7, 9, 6, 9,
  9, 9, 3, 7, 7, 8, 9, 0, 0, 0, 11, 13, 13, 13,
]

///|
let m4_cbpy_tab : Array[Int] = [
  3, 4, 5, 5, 4, 5, 9, 4, 3, 5, 7, 4, 2, 6,
  11, 4, 2, 5, 3, 6, 5, 4, 10, 4, 4, 4, 8, 4,
  6, 4, 3, 2,
]

///|
let m4_mv_tab : Array[Int] = [
  1, 1, 1, 2, 1, 3, 1, 4, 3, 6, 5, 7, 4, 7,
  3, 7, 11, 9, 10, 9, 9, 9, 17, 10, 16, 10, 15, 10,
  14, 10, 13, 10, 12, 10, 11, 10, 10, 10, 9, 10, 8, 10,
  7, 10, 6, 10, 5, 10, 4, 10, 7, 11, 6, 11, 5, 11,
  4, 11, 3, 11, 2, 11, 3, 12, 2, 12,
]

///|
let m4_default_intra_matrix : Array[Int] = [
  8, 17, 18, 19, 21, 23, 25, 27, 17, 18, 19, 21, 23, 25,
  27, 28, 20, 21, 22, 23, 24, 26, 28, 30, 21, 22, 23, 24,
  26, 28, 30, 32, 22, 23, 24, 26, 28, 30, 32, 35, 23, 24,
  26, 28, 30, 32, 35, 38, 25, 26, 28, 30, 32, 35, 38, 41,
  27, 28, 30, 32, 35, 38, 41, 45,
]

///|
let m4_default_non_intra_matrix : Array[Int] = [
  16, 17, 18, 19, 20, 21, 22, 23, 17, 18, 19, 20, 21, 22,
  23, 24, 18, 19, 20, 21, 22, 23, 24, 25, 19, 20, 21, 22,
  23, 24, 26, 27, 20, 21, 22, 23, 25, 26, 27, 28, 21, 22,
  23, 24, 26, 27, 28, 30, 22, 23, 24, 26, 27, 28, 30, 31,
  23, 24, 25, 27, 28, 30, 31, 33,
]

///|
let m4_y_dc_scale_table : Array[Int] = [
  0, 8, 8, 8, 8, 10, 12, 14, 16, 17, 18, 19, 20, 21,
  22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 34, 36, 38,
  40, 42, 44, 46,
]

///|
let m4_c_dc_scale_table : Array[Int] = [
  0, 8, 8, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13,
  13, 14, 14, 15, 15, 16, 16, 17, 17, 18, 18, 19, 20, 21,
  22, 23, 24, 25,
]

///|
let m4_dc_threshold : Array[Int] = [99, 13, 15, 17, 19, 21, 23, 0]

///|
let m4_zigzag : Array[Int] = [
  0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
  12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
  35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
  58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63,
]

///|
let m4_h_scan : Array[Int] = [
  0, 1, 2, 3, 8, 9, 16, 17, 10, 11, 4, 5, 6, 7,
  15, 14, 13, 12, 19, 18, 24, 25, 32, 33, 26, 27, 20, 21,
  22, 23, 28, 29, 30, 31, 34, 35, 40, 41, 48, 49, 42, 43,
  36, 37, 38, 39, 44, 45, 46, 47, 50, 51, 56, 57, 58, 59,
  52, 53, 54, 55, 60, 61, 62, 63,
]

///|
let m4_v_scan : Array[Int] = [
  0, 8, 16, 24, 1, 9, 2, 10, 17, 25, 32, 40, 48, 56,
  57, 49, 41, 33, 26, 18, 3, 11, 4, 12, 19, 27, 34, 42,
  50, 58, 35, 43, 51, 59, 20, 28, 5, 13, 6, 14, 21, 29,
  36, 44, 52, 60, 37, 45, 53, 61, 22, 30, 7, 15, 23, 31,
  38, 46, 54, 62, 39, 47, 55, 63,
]

///|
let m4_chroma_roundtab : Array[Int] = [
  0, 0, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1,
]

///|
let m4_quant_tab : Array[Int] = [-1, -2, 1, 2]

///|
priv struct M4Vlc {
  width : Int
  lut : Array[Int]
}

///|
fn m4_vlc_build(codes : Array[Int], lens : Array[Int]) -> M4Vlc {
  let mut width = 0
  for len in lens {
    if len > width {
      width = len
    }
  }
  let lut = Array::make(1 << width, 0)
  for i in 0..<codes.length() {
    let len = lens[i]
    if len <= 0 {
      continue
    }
    let base = codes[i] << (width - len)
    let fill = 1 << (width - len)
    let entry = (len << 16) | (i + 1)
    for k in 0..<fill {
      lut[base + k] = entry
    }
  }
  { width, lut }
}

///|
fn m4_vlc_build_pairs(tab : Array[Int], count : Int) -> M4Vlc {
  let codes = Array::make(count, 0)
  let lens = Array::make(count, 0)
  for i in 0..<count {
    codes[i] = tab[i * 2]
    lens[i] = tab[i * 2 + 1]
  }
  m4_vlc_build(codes, lens)
}

///|
priv struct M4Rl {
  width : Int
  len : Array[Int]
  run : Array[Int]
  level : Array[Int]
  flag : Array[Int]
  max_level : Array[Int]
  max_run : Array[Int]
}

///|
fn m4_rl_build(
  vlc : Array[Int],
  n : Int,
  last : Int,
  runs : Array[Int],
  levels : Array[Int],
) -> M4Rl {
  let mut width = 0
  for i in 0..<(n + 1) {
    let l = vlc[i * 2 + 1]
    if l > width {
      width = l
    }
  }
  let size = 1 << width
  let lens = Array::make(size, 0)
  let run_lut = Array::make(size, 0)
  let level_lut = Array::make(size, 0)
  let flags = Array::make(size, 0)
  for i in 0..<(n + 1) {
    let code = vlc[i * 2]
    let len = vlc[i * 2 + 1]
    if len <= 0 {
      continue
    }
    let base = code << (width - len)
    let fill = 1 << (width - len)
    if i == n {
      for k in 0..<fill {
        lens[base + k] = len
        flags[base + k] = 1
      }
    } else {
      let actual = runs[i] + 1
      let run = if i >= last { actual + 192 } else { actual }
      for k in 0..<fill {
        lens[base + k] = len
        run_lut[base + k] = run
        level_lut[base + k] = levels[i]
      }
    }
  }
  let max_level = Array::make(2 * 64, 0)
  let max_run = Array::make(2 * 64, 0)
  for last_flag in 0..<2 {
    let start = if last_flag == 0 { 0 } else { last }
    let end = if last_flag == 0 { last } else { n }
    for i in start..<end {
      let run = runs[i]
      let level = levels[i]
      let ml = last_flag * 64 + run
      if level > max_level[ml] {
        max_level[ml] = level
      }
      let mr = last_flag * 64 + level
      if run > max_run[mr] {
        max_run[mr] = run
      }
    }
  }
  {
    width,
    len: lens,
    run: run_lut,
    level: level_lut,
    flag: flags,
    max_level,
    max_run,
  }
}
