///|
/// Studio-profile and sprite-trajectory VLC tables from FFmpeg 9.0.3
/// `libavcodec/mpeg4data.h` and `mpeg4videodec.c:mpeg4_init_static`.
/// copyright (c) 2000,2001 Fabrice Bellard
/// copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2000,2001 Fabrice Bellard
/// Copyright (c) 2002-2010 Michael Niedermayer <michaelni@gmx.at>
/// Original FFmpeg code is LGPL-2.1-or-later. Ported on 2026-12-24.

fn m4_vlc_build_syms_w(syms : Array[Int], codes : Array[Int], lens : Array[Int]) -> M4Vlc {
  let mut width = 1
  for l in lens {
    if l > width { width = l }
  }
  let lut = Array::make(1 << width, 0)
  for i in 0..<codes.length() {
    let len = lens[i]
    if len > 0 {
      let base = codes[i] << (width - len)
      let fill = 1 << (width - len)
      let entry = (len << 16) | (syms[i] + 1)
      for k in 0..<fill {
        lut[base + k] = entry
      }
    }
  }
  { width, lut }
}

let m4_studio_dc_luma_syms : Array[Int] = [
  2, 10, 3, 1, 0, 11, 12, 13, 14, 15, 16, 17, 18, 7, 6, 8,
  5, 9, 4,
]

let m4_studio_dc_luma_codes : Array[Int] = [
  0, 1, 2, 6, 14, 30, 62, 126, 254, 510, 1022, 2046, 2047, 2, 3, 4,
  5, 6, 7,
]

let m4_studio_dc_luma_lens : Array[Int] = [
  4, 4, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 13, 3, 3, 3,
  3, 3, 3,
]

fn m4_studio_dc_luma_build() -> M4Vlc {
  m4_vlc_build_syms_w(m4_studio_dc_luma_syms, m4_studio_dc_luma_codes, m4_studio_dc_luma_lens)
}

let m4_studio_dc_chroma_syms : Array[Int] = [
  0, 8, 1, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 5, 4, 6,
  3, 7, 2,
]

let m4_studio_dc_chroma_codes : Array[Int] = [
  0, 1, 2, 6, 14, 30, 62, 126, 254, 510, 1022, 2046, 2047, 2, 3, 4,
  5, 6, 7,
]

let m4_studio_dc_chroma_lens : Array[Int] = [
  4, 4, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 13, 3, 3, 3,
  3, 3, 3,
]

fn m4_studio_dc_chroma_build() -> M4Vlc {
  m4_vlc_build_syms_w(m4_studio_dc_chroma_syms, m4_studio_dc_chroma_codes, m4_studio_dc_chroma_lens)
}

let m4_sprite_traj_syms : Array[Int] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14,
]

let m4_sprite_traj_codes : Array[Int] = [
  0, 2, 3, 4, 5, 6, 14, 30, 62, 126, 254, 510, 1022, 2046, 4094,
]

let m4_sprite_traj_lens : Array[Int] = [
  2, 3, 3, 3, 3, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
]

fn m4_sprite_traj_build() -> M4Vlc {
  m4_vlc_build_syms_w(m4_sprite_traj_syms, m4_sprite_traj_codes, m4_sprite_traj_lens)
}

let m4_studio_ac_0_syms : Array[Int] = [
  21, 6, 5, 4, 20, 3, 12, 11, 10, 2, 19, 18, 9, 8, 17, 7,
  1, 0, 16, 15, 14, 13,
]

let m4_studio_ac_0_codes : Array[Int] = [
  128, 129, 65, 33, 17, 9, 5, 3, 4, 5, 3, 4, 5, 3, 2, 3,
  4, 5, 3, 4, 5, 3,
]

let m4_studio_ac_0_lens : Array[Int] = [
  13, 13, 12, 11, 10, 9, 8, 7, 7, 7, 6, 6, 6, 5, 4, 4,
  4, 4, 3, 3, 3, 2,
]

let m4_studio_ac_1_syms : Array[Int] = [
  21, 20, 19, 18, 17, 16, 15, 14,
]

let m4_studio_ac_1_codes : Array[Int] = [
  4, 5, 3, 1, 1, 1, 1, 1,
]

let m4_studio_ac_1_lens : Array[Int] = [
  8, 8, 7, 5, 4, 3, 2, 1,
]

let m4_studio_ac_2_syms : Array[Int] = [
  20, 19, 6, 5, 21, 18, 17, 12, 4, 16, 3, 15, 11, 2, 1, 10,
  9, 14, 8, 7, 0, 13,
]

let m4_studio_ac_2_codes : Array[Int] = [
  513, 257, 258, 259, 130, 131, 33, 17, 9, 5, 3, 2, 3, 2, 3, 2,
  3, 2, 3, 4, 5, 3,
]

let m4_studio_ac_2_lens : Array[Int] = [
  15, 14, 14, 14, 13, 13, 11, 10, 9, 8, 7, 6, 6, 5, 5, 4,
  4, 3, 3, 3, 3, 2,
]

let m4_studio_ac_3_syms : Array[Int] = [
  20, 12, 6, 5, 21, 19, 18, 4, 11, 17, 16, 3, 15, 10, 2, 0,
  9, 8, 1, 7, 14, 13,
]

let m4_studio_ac_3_codes : Array[Int] = [
  128, 129, 130, 131, 66, 67, 17, 9, 5, 3, 2, 3, 2, 3, 4, 5,
  3, 4, 5, 3, 2, 3,
]

let m4_studio_ac_3_lens : Array[Int] = [
  13, 13, 13, 13, 12, 12, 10, 9, 8, 7, 6, 6, 5, 5, 5, 5,
  4, 4, 4, 3, 2, 2,
]

let m4_studio_ac_4_syms : Array[Int] = [
  12, 6, 21, 20, 5, 19, 11, 4, 18, 10, 3, 0, 17, 16, 9, 2,
  8, 1, 15, 7, 14, 13,
]

let m4_studio_ac_4_codes : Array[Int] = [
  513, 257, 129, 130, 131, 33, 17, 9, 5, 3, 4, 5, 3, 4, 5, 3,
  2, 3, 2, 3, 2, 3,
]

let m4_studio_ac_4_lens : Array[Int] = [
  15, 14, 13, 13, 13, 11, 10, 9, 8, 7, 7, 7, 6, 6, 6, 5,
  4, 4, 3, 3, 2, 2,
]

let m4_studio_ac_5_syms : Array[Int] = [
  20, 12, 11, 6, 5, 21, 4, 19, 10, 3, 0, 9, 18, 8, 2, 17,
  7, 1, 16, 15, 14, 13,
]

let m4_studio_ac_5_codes : Array[Int] = [
  513, 257, 129, 130, 131, 66, 67, 34, 35, 18, 19, 5, 3, 4, 5, 3,
  2, 3, 1, 1, 2, 3,
]

let m4_studio_ac_5_lens : Array[Int] = [
  15, 14, 13, 13, 13, 12, 12, 11, 11, 10, 10, 8, 7, 7, 7, 6,
  5, 5, 3, 2, 2, 2,
]

let m4_studio_ac_6_syms : Array[Int] = [
  12, 11, 6, 5, 21, 20, 10, 4, 0, 9, 3, 19, 8, 2, 18, 7,
  1, 17, 14, 13, 16, 15,
]

let m4_studio_ac_6_codes : Array[Int] = [
  513, 257, 258, 259, 65, 66, 67, 34, 35, 18, 19, 5, 6, 7, 2, 3,
  1, 1, 2, 3, 2, 3,
]

let m4_studio_ac_6_lens : Array[Int] = [
  15, 14, 14, 14, 12, 12, 12, 11, 11, 10, 10, 8, 8, 8, 6, 6,
  4, 3, 3, 3, 2, 2,
]

let m4_studio_ac_7_syms : Array[Int] = [
  12, 6, 21, 11, 5, 20, 10, 9, 0, 8, 2, 19, 7, 4, 3, 18,
  1, 14, 13, 17, 16, 15,
]

let m4_studio_ac_7_codes : Array[Int] = [
  64, 65, 33, 34, 35, 18, 19, 10, 11, 6, 7, 4, 5, 6, 7, 2,
  3, 2, 3, 1, 2, 3,
]

let m4_studio_ac_7_lens : Array[Int] = [
  12, 12, 11, 11, 11, 10, 10, 9, 9, 8, 8, 7, 7, 7, 7, 5,
  5, 4, 4, 2, 2, 2,
]

let m4_studio_ac_8_syms : Array[Int] = [
  12, 6, 21, 11, 5, 20, 3, 10, 9, 2, 0, 8, 7, 4, 19, 1,
  13, 18, 15, 14, 17, 16,
]

let m4_studio_ac_8_codes : Array[Int] = [
  128, 129, 65, 66, 67, 34, 35, 18, 19, 20, 21, 11, 6, 7, 2, 3,
  1, 1, 2, 3, 2, 3,
]

let m4_studio_ac_8_lens : Array[Int] = [
  13, 13, 12, 12, 12, 11, 11, 10, 10, 10, 10, 9, 8, 8, 6, 6,
  4, 3, 3, 3, 2, 2,
]

let m4_studio_ac_9_syms : Array[Int] = [
  12, 11, 6, 0, 21, 10, 5, 20, 9, 2, 8, 7, 4, 3, 1, 13,
  19, 14, 16, 15, 18, 17,
]

let m4_studio_ac_9_codes : Array[Int] = [
  64, 65, 66, 67, 17, 18, 19, 5, 6, 7, 4, 5, 3, 4, 5, 3,
  2, 3, 2, 3, 2, 3,
]

let m4_studio_ac_9_lens : Array[Int] = [
  12, 12, 12, 12, 10, 10, 10, 8, 8, 8, 7, 7, 6, 6, 6, 5,
  4, 4, 3, 3, 2, 2,
]

let m4_studio_ac_10_syms : Array[Int] = [
  12, 6, 5, 0, 4, 11, 21, 10, 9, 8, 2, 7, 1, 20, 14, 13,
  15, 3, 17, 16, 19, 18,
]

let m4_studio_ac_10_codes : Array[Int] = [
  128, 129, 130, 131, 33, 17, 9, 10, 11, 6, 7, 4, 5, 3, 2, 3,
  2, 3, 2, 3, 2, 3,
]

let m4_studio_ac_10_lens : Array[Int] = [
  13, 13, 13, 13, 11, 10, 9, 9, 9, 8, 8, 7, 7, 6, 5, 5,
  4, 4, 3, 3, 2, 2,
]

let m4_studio_ac_11_syms : Array[Int] = [
  6, 5, 12, 11, 0, 21, 10, 4, 3, 9, 8, 2, 7, 1, 18, 17,
  16, 15, 19, 14, 13, 20,
]

let m4_studio_ac_11_codes : Array[Int] = [
  32, 33, 17, 18, 19, 10, 11, 12, 13, 7, 2, 3, 2, 3, 2, 3,
  4, 5, 3, 4, 5, 3,
]

let m4_studio_ac_11_lens : Array[Int] = [
  11, 11, 10, 10, 10, 9, 9, 9, 9, 8, 6, 6, 5, 5, 4, 4,
  4, 4, 3, 3, 3, 2,
]

fn m4_studio_ac_build_all() -> Array[M4Vlc] {
  let v0 = m4_vlc_build_syms_w(m4_studio_ac_0_syms, m4_studio_ac_0_codes, m4_studio_ac_0_lens)
  let v1 = m4_vlc_build_syms_w(m4_studio_ac_1_syms, m4_studio_ac_1_codes, m4_studio_ac_1_lens)
  let v2 = m4_vlc_build_syms_w(m4_studio_ac_2_syms, m4_studio_ac_2_codes, m4_studio_ac_2_lens)
  let v3 = m4_vlc_build_syms_w(m4_studio_ac_3_syms, m4_studio_ac_3_codes, m4_studio_ac_3_lens)
  let v4 = m4_vlc_build_syms_w(m4_studio_ac_4_syms, m4_studio_ac_4_codes, m4_studio_ac_4_lens)
  let v5 = m4_vlc_build_syms_w(m4_studio_ac_5_syms, m4_studio_ac_5_codes, m4_studio_ac_5_lens)
  let v6 = m4_vlc_build_syms_w(m4_studio_ac_6_syms, m4_studio_ac_6_codes, m4_studio_ac_6_lens)
  let v7 = m4_vlc_build_syms_w(m4_studio_ac_7_syms, m4_studio_ac_7_codes, m4_studio_ac_7_lens)
  let v8 = m4_vlc_build_syms_w(m4_studio_ac_8_syms, m4_studio_ac_8_codes, m4_studio_ac_8_lens)
  let v9 = m4_vlc_build_syms_w(m4_studio_ac_9_syms, m4_studio_ac_9_codes, m4_studio_ac_9_lens)
  let v10 = m4_vlc_build_syms_w(m4_studio_ac_10_syms, m4_studio_ac_10_codes, m4_studio_ac_10_lens)
  let v11 = m4_vlc_build_syms_w(m4_studio_ac_11_syms, m4_studio_ac_11_codes, m4_studio_ac_11_lens)
  [v0, v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11]
}

let m4_studio_ac_state : Array[Array[Int]] = [
  [0, 0],
  [0, 1],
  [1, 1],
  [2, 1],
  [3, 1],
  [4, 1],
  [5, 1],
  [1, 2],
  [2, 2],
  [3, 2],
  [4, 2],
  [5, 2],
  [6, 2],
  [1, 3],
  [2, 4],
  [3, 5],
  [4, 6],
  [5, 7],
  [6, 8],
  [7, 9],
  [8, 10],
  [0, 11],
]

let m4_studio_block_count : Array[Int] = [0, 6, 8, 12]

let m4_mpeg2_non_linear_qscale : Array[Int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 18, 20, 22, 24, 28, 32, 36, 40, 44, 48, 52, 56, 64, 72, 80, 88, 96, 104, 112]

let m4_alternate_vertical_scan : Array[Int] = [
  0, 8, 16, 24, 1, 9, 2, 10, 17, 25, 32, 40, 48, 56, 57, 49,
  41, 33, 26, 18, 3, 11, 4, 12, 19, 27, 34, 42, 50, 58, 35, 43,
  51, 59, 20, 28, 5, 13, 6, 14, 21, 29, 36, 44, 52, 60, 37, 45,
  53, 61, 22, 30, 7, 15, 23, 31, 38, 46, 54, 62, 39, 47, 55, 63,
]