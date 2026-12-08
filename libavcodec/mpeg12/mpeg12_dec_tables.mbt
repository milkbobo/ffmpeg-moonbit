///|
/// MoonBit port of the tables FFmpeg 9.0.3 uses for its MPEG-1/2 video
/// decoder: `libavcodec/mpeg12data.c` (DC, macroblock address increment,
/// coded block pattern and motion vector code tables, the MPEG-1 and MPEG-2
/// run/level tables and the default quantizer matrices) and the two scan
/// orders of `libavcodec/mpegutils.c` / `mpegvideodata.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later, Copyright (c) 2000, 2001
/// Fabrice Bellard and Copyright (c) 2002-2013 Michael Niedermayer
/// <michaelni@gmx.at>. This port keeps the same license.
///
/// The variable-length tables are stored exactly as upstream, one
/// `(code, length)` pair per symbol, and turned into flat lookup tables by
/// `m12_vlc_build` when a decoder is created.

///|
/// One variable-length code table: `codes[sym]` / `lens[sym]` are the code
/// and its length, `lut` maps the next `width` bits to `len * 256 + sym`
/// (0 = no code starts with those bits).
pub(all) struct M12Vlc {
  width : Int
  lut : Array[Int32]
}

///|
pub fn m12_vlc_build(codes : Array[Int], lens : Array[Int]) -> M12Vlc {
  let mut max_len = 0
  for len in lens {
    if len > max_len {
      max_len = len
    }
  }
  let width = max_len
  let lut = Array::makei(1 << width, fn(_i) { 0 })
  for i in 0..<codes.length() {
    let len = lens[i]
    if len == 0 {
      continue
    }
    // Every bit pattern that starts with this code resolves to it.
    let base = codes[i] << (width - len)
    let entry = len * 256 + i
    for k in 0..<(1 << (width - len)) {
      lut[base + k] = entry
    }
  }
  { width, lut }
}

///|
/// `ff_mpeg1_default_intra_matrix`, in natural (row-major) order.
pub let m12_default_intra_matrix : Array[Int] = [
  8, 16, 19, 22, 26, 27, 29, 34,
  16, 16, 22, 24, 27, 29, 34, 37,
  19, 22, 26, 27, 29, 34, 34, 38,
  22, 22, 26, 27, 29, 34, 37, 40,
  22, 26, 27, 29, 32, 35, 40, 48,
  26, 27, 29, 32, 35, 40, 48, 58,
  26, 27, 29, 34, 38, 46, 56, 69,
  27, 29, 35, 38, 46, 56, 69, 83,
]

///|
/// `ff_mpeg1_default_non_intra_matrix`.
pub let m12_default_non_intra_matrix : Array[Int] = Array::make(64, 16)

///|
/// `ff_zigzag_direct`.
pub let m12_zigzag_scan : Array[Int] = [
  0, 1, 8, 16, 9, 2, 3, 10,
  17, 24, 32, 25, 18, 11, 4, 5,
  12, 19, 26, 33, 40, 48, 41, 34,
  27, 20, 13, 6, 7, 14, 21, 28,
  35, 42, 49, 56, 57, 50, 43, 36,
  29, 22, 15, 23, 30, 37, 44, 51,
  58, 59, 52, 45, 38, 31, 39, 46,
  53, 60, 61, 54, 47, 55, 62, 63,
]

///|
/// `ff_alternate_vertical_scan`.
pub let m12_alternate_scan : Array[Int] = [
  0, 8, 16, 24, 1, 9, 2, 10,
  17, 25, 32, 40, 48, 56, 57, 49,
  41, 33, 26, 18, 3, 11, 4, 12,
  19, 27, 34, 42, 50, 58, 35, 43,
  51, 59, 20, 28, 5, 13, 6, 14,
  21, 29, 36, 44, 52, 60, 37, 45,
  53, 61, 22, 30, 7, 15, 23, 31,
  38, 46, 54, 62, 39, 47, 55, 63,
]

///|
/// `ff_mpeg12_non_linear_qscale`, indexed by the 5-bit quantiser_scale_code.
pub let m12_non_linear_qscale : Array[Int] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 18, 20, 22, 24, 28, 32, 36, 40,
  44, 48, 52, 56, 64, 72, 80, 88, 96, 104, 112,
]

///|
pub let m12_dc_lum_code : Array[Int] = [
  0x4, 0x0, 0x1, 0x5, 0x6, 0xe, 0x1e, 0x3e, 0x7e, 0xfe, 0x1fe, 0x1ff,
]

///|
pub let m12_dc_lum_bits : Array[Int] = [
  3, 2, 2, 3, 3, 4, 5, 6, 7, 8, 9, 9,
]

///|
pub let m12_dc_chroma_code : Array[Int] = [
  0x0, 0x1, 0x2, 0x6, 0xe, 0x1e, 0x3e, 0x7e, 0xfe, 0x1fe, 0x3fe, 0x3ff,
]

///|
pub let m12_dc_chroma_bits : Array[Int] = [
  2, 2, 2, 3, 4, 5, 6, 7, 8, 9, 10, 10,
]

///|
/// `ff_mpeg12_mbMotionVectorTable`, symbols 1..17 (code / length).
pub let m12_mv_code : Array[Int] = [
  0x1, 0x1, 0x1, 0x1, 0x3, 0x5, 0x4, 0x3, 0xb, 0xa, 0x9, 0x11, 0x10, 0xf,
  0xe, 0xd, 0xc,
]

///|
pub let m12_mv_bits : Array[Int] = [
  1, 2, 3, 4, 6, 7, 7, 7, 9, 9, 9, 10, 10, 10, 10, 10, 10,
]

///|
/// `ff_mpeg12_mbAddrIncrTable`; symbols 0..32 are increments 1..33, 33 is
/// the escape (+33), 34 stuffing and 35 the end code.
pub let m12_mbincr_code : Array[Int] = [
  0x1, 0x3, 0x2, 0x3, 0x2, 0x3, 0x2, 0x7, 0x6, 0xb, 0xa, 0x9, 0x8, 0x7, 0x6,
  0x17, 0x16, 0x15, 0x14, 0x13, 0x12, 0x23, 0x22, 0x21, 0x20, 0x1f, 0x1e, 0x1d,
  0x1c, 0x1b, 0x1a, 0x19, 0x18, 0x8, 0xf, 0x0,
]

///|
pub let m12_mbincr_bits : Array[Int] = [
  1, 3, 3, 4, 4, 5, 5, 7, 7, 8, 8, 8, 8, 8, 8, 10, 10, 10, 10, 10, 10, 11, 11,
  11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 8,
]

///|
/// `ff_mpeg12_mbPatTable`; the symbol is the coded block pattern itself.
pub let m12_mbpat_code : Array[Int] = [
  0x1, 0xb, 0x9, 0xd, 0xd, 0x17, 0x13, 0x1f, 0xc, 0x16, 0x12, 0x1e, 0x13, 0x1b,
  0x17, 0x13, 0xb, 0x15, 0x11, 0x1d, 0x11, 0x19, 0x15, 0x11, 0xf, 0xf, 0xd, 0x3,
  0xf, 0xb, 0x7, 0x7, 0xa, 0x14, 0x10, 0x1c, 0xe, 0xe, 0xc, 0x2, 0x10, 0x18, 0x14,
  0x10, 0xe, 0xa, 0x6, 0x6, 0x12, 0x1a, 0x16, 0x12, 0xd, 0x9, 0x5, 0x5, 0xc, 0x8,
  0x4, 0x4, 0x7, 0xa, 0x8, 0xc,
]

///|
pub let m12_mbpat_bits : Array[Int] = [
  9, 5, 5, 6, 4, 7, 7, 8, 4, 7, 7, 8, 5, 8, 8, 8, 4, 7, 7, 8, 5, 8, 8, 8, 6, 8,
  8, 9, 5, 8, 8, 9, 4, 7, 7, 8, 6, 8, 8, 9, 5, 8, 8, 8, 5, 8, 8, 9, 5, 8, 8, 8,
  5, 8, 8, 9, 5, 8, 8, 9, 3, 5, 5, 6,
]

///|
/// `ff_mpeg12_run`: run minus one, for the 111 run/level symbols shared by
/// the MPEG-1 and MPEG-2 tables.
pub let m12_rl_run : Array[Int] = [
  0, 0, 0, 0, 0, 0, 0, 0,
  0, 0, 0, 0, 0, 0, 0, 0,
  0, 0, 0, 0, 0, 0, 0, 0,
  0, 0, 0, 0, 0, 0, 0, 0,
  0, 0, 0, 0, 0, 0, 0, 0,
  1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 2, 2, 2, 2, 2, 3,
  3, 3, 3, 4, 4, 4, 5, 5,
  5, 6, 6, 6, 7, 7, 8, 8,
  9, 9, 10, 10, 11, 11, 12, 12,
  13, 13, 14, 14, 15, 15, 16, 16,
  17, 18, 19, 20, 21, 22, 23, 24,
  25, 26, 27, 28, 29, 30, 31,
]

///|
/// `ff_mpeg12_level` for the same 111 symbols.
pub let m12_rl_level : Array[Int] = [
  1, 2, 3, 4, 5, 6, 7, 8,
  9, 10, 11, 12, 13, 14, 15, 16,
  17, 18, 19, 20, 21, 22, 23, 24,
  25, 26, 27, 28, 29, 30, 31, 32,
  33, 34, 35, 36, 37, 38, 39, 40,
  1, 2, 3, 4, 5, 6, 7, 8,
  9, 10, 11, 12, 13, 14, 15, 16,
  17, 18, 1, 2, 3, 4, 5, 1,
  2, 3, 4, 1, 2, 3, 1, 2,
  3, 1, 2, 3, 1, 2, 1, 2,
  1, 2, 1, 2, 1, 2, 1, 2,
  1, 2, 1, 2, 1, 2, 1, 2,
  1, 1, 1, 1, 1, 1, 1, 1,
  1, 1, 1, 1, 1, 1, 1,
]

///|
/// `ff_mpeg1_vlc_table`: 111 run/level symbols, then the escape (symbol
/// 111) and the end-of-block code (symbol 112).
pub let m12_mpeg1_rl_code : Array[Int] = [
  0x3, 0x4, 0x5, 0x6, 0x26, 0x21, 0xa, 0x1d, 0x18, 0x13, 0x10, 0x1a, 0x19,
  0x18, 0x17, 0x1f, 0x1e, 0x1d, 0x1c, 0x1b, 0x1a, 0x19, 0x18, 0x17, 0x16, 0x15,
  0x14, 0x13, 0x12, 0x11, 0x10, 0x18, 0x17, 0x16, 0x15, 0x14, 0x13, 0x12, 0x11,
  0x10, 0x3, 0x6, 0x25, 0xc, 0x1b, 0x16, 0x15, 0x1f, 0x1e, 0x1d, 0x1c, 0x1b,
  0x1a, 0x19, 0x13, 0x12, 0x11, 0x10, 0x5, 0x4, 0xb, 0x14, 0x14, 0x7, 0x24,
  0x1c, 0x13, 0x6, 0xf, 0x12, 0x7, 0x9, 0x12, 0x5, 0x1e, 0x14, 0x4, 0x15, 0x7,
  0x11, 0x5, 0x11, 0x27, 0x10, 0x23, 0x1a, 0x22, 0x19, 0x20, 0x18, 0xe, 0x17,
  0xd, 0x16, 0x8, 0x15, 0x1f, 0x1a, 0x19, 0x17, 0x16, 0x1f, 0x1e, 0x1d, 0x1c,
  0x1b, 0x1f, 0x1e, 0x1d, 0x1c, 0x1b, 0x1, 0x2,
]

///|
pub let m12_mpeg1_rl_bits : Array[Int] = [
  2, 4, 5, 7, 8, 8, 10, 12, 12, 12, 12, 13, 13, 13, 13, 14, 14, 14, 14, 14, 14,
  14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 15, 15, 15, 15, 15, 15, 15, 15, 15,
  3, 6, 8, 10, 12, 13, 13, 15, 15, 15, 15, 15, 15, 15, 16, 16, 16, 16, 4, 7,
  10, 12, 13, 5, 8, 12, 13, 5, 10, 12, 6, 10, 13, 6, 12, 16, 6, 12, 7, 12, 7,
  13, 8, 13, 8, 16, 8, 16, 8, 16, 10, 16, 10, 16, 10, 16, 12, 12, 12, 12, 12,
  13, 13, 13, 13, 13, 16, 16, 16, 16, 16, 6, 2,
]

///|
/// `ff_mpeg2_vlc_table`, same symbol layout as the MPEG-1 table.
pub let m12_mpeg2_rl_code : Array[Int] = [
  0x2, 0x6, 0x7, 0x1c, 0x1d, 0x5, 0x4, 0x7b, 0x7c, 0x23, 0x22, 0xfa, 0xfb,
  0xfe, 0xff, 0x1f, 0x1e, 0x1d, 0x1c, 0x1b, 0x1a, 0x19, 0x18, 0x17, 0x16, 0x15,
  0x14, 0x13, 0x12, 0x11, 0x10, 0x18, 0x17, 0x16, 0x15, 0x14, 0x13, 0x12, 0x11,
  0x10, 0x2, 0x6, 0x79, 0x27, 0x20, 0x16, 0x15, 0x1f, 0x1e, 0x1d, 0x1c, 0x1b,
  0x1a, 0x19, 0x13, 0x12, 0x11, 0x10, 0x5, 0x7, 0xfc, 0xc, 0x14, 0x7, 0x26,
  0x1c, 0x13, 0x6, 0xfd, 0x12, 0x7, 0x4, 0x12, 0x6, 0x1e, 0x14, 0x4, 0x15, 0x5,
  0x11, 0x78, 0x11, 0x7a, 0x10, 0x21, 0x1a, 0x25, 0x19, 0x24, 0x18, 0x5, 0x17,
  0x7, 0x16, 0xd, 0x15, 0x1f, 0x1a, 0x19, 0x17, 0x16, 0x1f, 0x1e, 0x1d, 0x1c,
  0x1b, 0x1f, 0x1e, 0x1d, 0x1c, 0x1b, 0x1, 0x6,
]

///|
pub let m12_mpeg2_rl_bits : Array[Int] = [
  2, 3, 4, 5, 5, 6, 6, 7, 7, 8, 8, 8, 8, 8, 8, 14, 14, 14, 14, 14, 14, 14, 14,
  14, 14, 14, 14, 14, 14, 14, 14, 15, 15, 15, 15, 15, 15, 15, 15, 15, 3, 5, 7,
  8, 8, 13, 13, 15, 15, 15, 15, 15, 15, 15, 16, 16, 16, 16, 5, 7, 8, 10, 13, 5,
  8, 12, 13, 6, 8, 12, 6, 9, 13, 7, 12, 16, 7, 12, 7, 12, 7, 13, 7, 13, 8, 16,
  8, 16, 8, 16, 9, 16, 9, 16, 10, 16, 12, 12, 12, 12, 12, 13, 13, 13, 13, 13,
  16, 16, 16, 16, 16, 6, 4,
]

///|
/// `table_mb_ptype` / `ptype2mb_type` of `mpeg12.c`: one `(code, length)`
/// pair per symbol, as upstream stores them.
pub let m12_ptype_code : Array[Int] = [3, 1, 1, 1, 1, 1, 2]

///|
pub let m12_ptype_bits : Array[Int] = [5, 2, 3, 1, 6, 5, 5]

///|
/// `table_mb_btype` / `btype2mb_type`.
pub let m12_btype_code : Array[Int] = [3, 2, 3, 2, 3, 2, 3, 1, 2, 3, 2]

///|
pub let m12_btype_bits : Array[Int] = [5, 3, 3, 4, 4, 2, 2, 6, 6, 6, 5]

///|
/// `ff_mpeg12_frame_rate_tab` for frame_rate_code 1..8, as (numerator,
/// denominator).
pub let m12_frame_rate_tab : Array[(Int, Int)] = [
  (24000, 1001),
  (24, 1),
  (25, 1),
  (30000, 1001),
  (30, 1),
  (50, 1),
  (60000, 1001),
  (60, 1),
]
