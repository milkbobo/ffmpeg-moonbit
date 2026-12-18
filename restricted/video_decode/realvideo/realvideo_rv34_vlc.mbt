///|
/// VLC tables, interleaved Exp-Golomb readers and transform coefficient
/// decoding for the RealVideo RV30 / RV40 decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv34.c` (VLC generation, coded block
/// pattern and 4x4 block decoding), `libavcodec/rv40.c` (RV40 table
/// initialisation), `libavcodec/rv34vlc.h`, `libavcodec/rv40vlc2.h`,
/// `libavcodec/golomb.h` and `libavcodec/golomb.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Konstantin Shishkov,
/// Copyright (c) 2007 Mike Melanson.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
/// Binary prefix tree of one VLC table. Leaves carry their symbol (>= 0),
/// internal nodes carry -1. Invalid prefixes end at a missing child (-1).
priv struct Rv34Vlc {
  left : Array[Int]
  right : Array[Int]
  sym : Array[Int]
}

///|
fn Rv34Vlc::decode(self : Rv34Vlc, gb : RvBits) -> Int {
  let mut node = 0
  let mut depth = 0
  while depth < 20 {
    let s = self.sym[node]
    if s >= 0 {
      return s
    }
    let b = gb.bit()
    node = if b == 0 { self.left[node] } else { self.right[node] }
    if node < 0 {
      return -1
    }
    depth += 1
  }
  -1
}

///|
/// Insert one canonical codeword into a prefix tree, creating nodes as
/// needed.
fn rv34_vlc_insert(
  left : Array[Int],
  right : Array[Int],
  sym : Array[Int],
  cw : Int,
  len : Int,
  s : Int,
) -> Unit {
  let mut node = 0
  for b in 0..<len {
    let bit = (cw >> (len - 1 - b)) & 1
    let child = if bit == 0 { left[node] } else { right[node] }
    if child < 0 {
      let idx = left.length()
      left.push(-1)
      right.push(-1)
      sym.push(-1)
      if bit == 0 {
        left[node] = idx
      } else {
        right[node] = idx
      }
      node = idx
    } else {
      node = child
    }
  }
  sym[node] = s
}

///|
/// `rv34_gen_vlc_ext` canonical length assignment with the symbol mapping
/// used by the intra / inter RV34 tables:
/// kind 0 = identity, 1 = `rv34_cbp_code`, 2 = `modulo_three_table`,
/// 3 = `(modulo_three_table[i >> 4] << 4) | (i & 15)`,
/// 4 = `(modulo_three_table[i >> 3] << 3) | (i & 7)`.
fn rv34_vlc_lens(
  lens : Array[Int],
  base : Int,
  size : Int,
  kind : Int,
) -> Rv34Vlc {
  let counts = Array::make(17, 0)
  for i in 0..<size {
    let l = lens[base + i]
    if l > 0 && l < 17 {
      counts[l] += 1
    }
  }
  let next = Array::make(17, 0)
  let mut code = 0
  for l in 1..<17 {
    next[l] = code
    code = (code + counts[l]) << 1
  }
  let left : Array[Int] = [-1]
  let right : Array[Int] = [-1]
  let sym : Array[Int] = [-1]
  for i in 0..<size {
    let l = lens[base + i]
    if l <= 0 {
      continue
    }
    let cw = next[l]
    next[l] = cw + 1
    let s = match kind {
      1 => rv34_cbp_code[i]
      2 => rv34_modulo_three[i]
      3 => (rv34_modulo_three[i >> 4] << 4) | (i & 15)
      4 => (rv34_modulo_three[i >> 3] << 3) | (i & 7)
      _ => i
    }
    rv34_vlc_insert(left, right, sym, cw, l, s)
  }
  { left, right, sym }
}

///|
/// Build a VLC from `(symbol, length)` pairs as used by the RV40 tables
/// (`ff_vlc_init_tables_from_lengths` with wrapping lens and symbols).
fn rv34_vlc_pairs(tab : Array[Int], base : Int, size : Int) -> Rv34Vlc {
  // ff_vlc_init_from_lengths assigns fractional 32-bit codes in table
  // order (the tables are already listed in canonical code order).
  let left : Array[Int] = [-1]
  let right : Array[Int] = [-1]
  let sym : Array[Int] = [-1]
  let mut code = 0
  for i in 0..<size {
    let l = tab[base + i * 2 + 1]
    if l <= 0 {
      continue
    }
    let cw = rv_ushr(code, 32 - l)
    rv34_vlc_insert(left, right, sym, cw, l, tab[base + i * 2])
    code = code + (1 << (32 - l))
  }
  { left, right, sym }
}

///|
/// Build a VLC from a length array and a matching symbol array (used for
/// the RV40 AIC mode 2 tables) with `ff_vlc_init_from_lengths` code
/// assignment in table order.
fn rv40_vlc_lens_syms(
  lens : Array[Int],
  lbase : Int,
  syms : Array[Int],
  sbase : Int,
  size : Int,
) -> Rv34Vlc {
  let left : Array[Int] = [-1]
  let right : Array[Int] = [-1]
  let sym : Array[Int] = [-1]
  let mut code = 0
  for i in 0..<size {
    let l = lens[lbase + i]
    if l <= 0 {
      continue
    }
    let cw = rv_ushr(code, 32 - l)
    rv34_vlc_insert(left, right, sym, cw, l, syms[sbase + i])
    code = code + (1 << (32 - l))
  }
  { left, right, sym }
}

///|
/// One RV34 VLC table set (`RV34VLC`): coded block pattern tables, first,
/// second and third coefficient pattern tables and the coefficient table.
priv struct Rv34VlcSet {
  cbppattern : Array[Rv34Vlc]
  /// Indexed by `table * 4 + ones`.
  cbp : Array[Rv34Vlc]
  first_pattern : Array[Rv34Vlc]
  second_pattern : Array[Rv34Vlc]
  third_pattern : Array[Rv34Vlc]
  coefficient : Rv34Vlc
}

///|
fn rv34_build_intra_vlc_set(t : Int) -> Rv34VlcSet {
  // rv34_table_intra_cbppat[5][2][1296], generated with offset 4.
  let cbppattern : Array[Rv34Vlc] = []
  for j in 0..<2 {
    cbppattern.push(
      rv34_vlc_lens(rv34_intra_cbppat, (t * 2 + j) * 1296, 1296, 3),
    )
  }
  // rv34_table_intra_cbp[5][8][16], built from flat index j + k*2 where j
  // is the is16 table (0/1) and k is the ones count (0..3).
  let cbp : Array[Rv34Vlc] = []
  for table in 0..<2 {
    for ones in 0..<4 {
      cbp.push(
        rv34_vlc_lens(
          rv34_intra_cbp,
          (t * 8 + table + ones * 2) * 16,
          16,
          1,
        ),
      )
    }
  }
  // first_pattern uses offset 3, second/third use modulo_three_table.
  let first_pattern : Array[Rv34Vlc] = []
  for j in 0..<4 {
    first_pattern.push(
      rv34_vlc_lens(rv34_intra_firstpat, (t * 4 + j) * 864, 864, 4),
    )
  }
  let second_pattern : Array[Rv34Vlc] = []
  for j in 0..<2 {
    second_pattern.push(
      rv34_vlc_lens(rv34_intra_secondpat, (t * 2 + j) * 108, 108, 2),
    )
  }
  let third_pattern : Array[Rv34Vlc] = []
  for j in 0..<2 {
    third_pattern.push(
      rv34_vlc_lens(rv34_intra_thirdpat, (t * 2 + j) * 108, 108, 2),
    )
  }
  let coefficient = rv34_vlc_lens(rv34_intra_coeff, t * 32, 32, 0)
  {
    cbppattern,
    cbp,
    first_pattern,
    second_pattern,
    third_pattern,
    coefficient,
  }
}

///|
fn rv34_build_inter_vlc_set(t : Int) -> Rv34VlcSet {
  let cbppattern = [rv34_vlc_lens(rv34_inter_cbppat, t * 1296, 1296, 3)]
  let cbp : Array[Rv34Vlc] = []
  // inter_vlcs[i].cbp[0][j] built from rv34_inter_cbp[i][j]; cbp[1] is
  // never populated (inter blocks only use table 0; MIX16x16 switches to
  // an intra VLC set before decoding coefficients).
  for ones in 0..<4 {
    cbp.push(
      rv34_vlc_lens(rv34_inter_cbp, (t * 4 + ones) * 16, 16, 1),
    )
  }
  for _ in 0..<4 {
    cbp.push(cbp[0])
  }
  let first_pattern : Array[Rv34Vlc] = []
  for j in 0..<2 {
    first_pattern.push(
      rv34_vlc_lens(rv34_inter_firstpat, (t * 2 + j) * 864, 864, 4),
    )
  }
  let second_pattern : Array[Rv34Vlc] = []
  for j in 0..<2 {
    second_pattern.push(
      rv34_vlc_lens(rv34_inter_secondpat, (t * 2 + j) * 108, 108, 2),
    )
  }
  let third_pattern : Array[Rv34Vlc] = []
  for j in 0..<2 {
    third_pattern.push(
      rv34_vlc_lens(rv34_inter_thirdpat, (t * 2 + j) * 108, 108, 2),
    )
  }
  let coefficient = rv34_vlc_lens(rv34_inter_coeff, t * 32, 32, 0)
  {
    cbppattern,
    cbp,
    first_pattern,
    second_pattern,
    third_pattern,
    coefficient,
  }
}

let rv34_intra_vlcs : Array[Rv34VlcSet] = Array::makei(
  5,
  t => rv34_build_intra_vlc_set(t),
)

let rv34_inter_vlcs : Array[Rv34VlcSet] = Array::makei(
  7,
  t => rv34_build_inter_vlc_set(t),
)

let rv40_aic_top_vlc : Rv34Vlc = rv34_vlc_pairs(rv40_aic_top_vlc_tab, 0, 16)

let rv40_aic_mode2_vlcs : Array[Rv34Vlc] = Array::makei(
  20,
  k => rv40_vlc_lens_syms(
    rv40_aic_mode2_bits,
    k * 81,
    rv40_aic_mode2_syms,
    k * 81,
    81,
  ),
)

let rv40_aic_mode1_vlcs : Array[Rv34Vlc] = Array::makei(
  90,
  i => if i % 10 == 9 {
    rv40_aic_top_vlc
  } else {
    rv34_vlc_pairs(rv40_aic_mode1_tabs, i * 18, 9)
  },
)

let rv40_ptype_vlcs : Array[Rv34Vlc] = Array::makei(
  7,
  i => rv34_vlc_pairs(rv40_ptype_tabs, i * 16, 8),
)

let rv40_btype_vlcs : Array[Rv34Vlc] = Array::makei(
  6,
  i => rv34_vlc_pairs(rv40_btype_tabs, i * 14, 7),
)

///|
/// Logical (unsigned) right shift of a 32-bit pattern held in an `Int`.
fn rv_ushr(x : Int, n : Int) -> Int {
  if n <= 0 {
    x
  } else if n >= 32 {
    0
  } else {
    (x >> n) & ((1 << (32 - n)) - 1)
  }
}

///|
/// `get_interleaved_ue_golomb` (golomb.h, non-cached reader).
fn rv_interleaved_ue(gb : RvBits) -> Int {
  let mut buf = gb.peek(32)
  if (buf & 0xAA800000) != 0 {
    let idx = rv_ushr(buf, 24) & 0xFF
    gb.skip(rv_interleaved_golomb_len[idx])
    return rv_interleaved_ue_code[idx]
  }
  let mut ret = 1
  while true {
    let idx = rv_ushr(buf, 24) & 0xFF
    let l = rv_interleaved_golomb_len[idx]
    gb.skip(if l < 8 { l } else { 8 })
    if l != 9 {
      ret = (ret << ((l - 1) >> 1)) | rv_interleaved_dirac_code[idx]
      break
    }
    ret = (ret << 4) | rv_interleaved_dirac_code[idx]
    if !(ret < 0x8000000 && gb.pos < gb.size + 8) {
      break
    }
    buf = gb.peek(32)
  }
  ret - 1
}

///|
/// `get_interleaved_se_golomb` (golomb.h, non-cached reader). Returns
/// `INVALID_VLC` (0x80000000) when no valid code is found.
fn rv_interleaved_se(gb : RvBits) -> Int {
  let mut buf = gb.peek(32)
  if (buf & 0xAA800000) != 0 {
    let idx = rv_ushr(buf, 24) & 0xFF
    gb.skip(rv_interleaved_golomb_len[idx])
    return rv_interleaved_se_code[idx]
  }
  gb.skip(8)
  buf = buf | 1 | rv_ushr(gb.peek(32), 8)
  if (buf & 0xAAAAAAAA) == 0 {
    return -2147483648
  }
  let mut log = 31
  while (buf & (1 << 31)) == 0 {
    buf = (buf << 2) - rv_ushr(buf << log, log - 1) + rv_ushr(buf, 30)
    log -= 1
  }
  gb.skip(63 - 2 * log - 8)
  let mut x = rv_ushr(buf << log, log) - 1
  x = x ^ -(buf & 1)
  x = x + 1
  x >> 1
}

///|
/// `rv34_decode_cbp`: decode the coded block pattern for the current
/// macroblock.
fn rv34_decode_cbp(gb : RvBits, vlcs : Rv34VlcSet, table : Int) -> Int {
  let code_full = vlcs.cbppattern[table].decode(gb)
  let pattern = code_full & 0xF
  let code = code_full >> 4
  let ones = rv34_count_ones[pattern]
  let shifts = [0, 2, 8, 10]
  let cbp_masks = [0x100000, 0x010000, 0x110000]
  let mut cbp = 0
  for i in 0..<4 {
    if (pattern & (8 >> i)) != 0 {
      let v = vlcs.cbp[table * 4 + ones].decode(gb)
      cbp = cbp | (v << shifts[i])
    }
  }
  for i in 0..<4 {
    let t = (code >> (6 - 2 * i)) & 3
    if t == 1 {
      cbp = cbp | (cbp_masks[gb.bit()] << i)
    }
    if t == 2 {
      cbp = cbp | (cbp_masks[2] << i)
    }
  }
  cbp
}

///|
/// `decode_coeff`: decode one transform coefficient and store it scaled.
fn rv34_decode_coeff(
  blk : Array[Int],
  pos : Int,
  coef : Int,
  esc : Int,
  gb : RvBits,
  vlcs : Rv34VlcSet,
  q : Int,
) -> Unit {
  if coef == 0 {
    return
  }
  let mut c = coef
  if c == esc {
    c = vlcs.coefficient.decode(gb)
    if c > 23 {
      c -= 23
      c = 22 + ((1 << c) | gb.bits(c))
    }
    c += esc
  }
  if gb.bit() != 0 {
    c = -c
  }
  blk[pos] = rv_i16((c * q + 8) >> 4)
}

///|
fn rv34_decode_subblock(
  blk : Array[Int],
  base : Int,
  flags : Int,
  is_block2 : Bool,
  gb : RvBits,
  vlcs : Rv34VlcSet,
  q : Int,
) -> Unit {
  rv34_decode_coeff(blk, base + 0, flags >> 6, 3, gb, vlcs, q)
  if is_block2 {
    rv34_decode_coeff(blk, base + 4, (flags >> 4) & 3, 2, gb, vlcs, q)
    rv34_decode_coeff(blk, base + 1, (flags >> 2) & 3, 2, gb, vlcs, q)
  } else {
    rv34_decode_coeff(blk, base + 1, (flags >> 4) & 3, 2, gb, vlcs, q)
    rv34_decode_coeff(blk, base + 4, (flags >> 2) & 3, 2, gb, vlcs, q)
  }
  rv34_decode_coeff(blk, base + 5, flags & 3, 2, gb, vlcs, q)
}

///|
fn rv34_decode_subblock1(
  blk : Array[Int],
  base : Int,
  flags : Int,
  gb : RvBits,
  vlcs : Rv34VlcSet,
  q : Int,
) -> Unit {
  rv34_decode_coeff(blk, base, flags >> 6, 3, gb, vlcs, q)
}

///|
fn rv34_decode_subblock3(
  blk : Array[Int],
  base : Int,
  flags : Int,
  gb : RvBits,
  vlcs : Rv34VlcSet,
  q_dc : Int,
  q_ac1 : Int,
  q_ac2 : Int,
) -> Unit {
  rv34_decode_coeff(blk, base + 0, flags >> 6, 3, gb, vlcs, q_dc)
  rv34_decode_coeff(blk, base + 1, (flags >> 4) & 3, 2, gb, vlcs, q_ac1)
  rv34_decode_coeff(blk, base + 4, (flags >> 2) & 3, 2, gb, vlcs, q_ac1)
  rv34_decode_coeff(blk, base + 5, flags & 3, 2, gb, vlcs, q_ac2)
}

///|
/// `rv34_decode_block`: decode one 4x4 block (16 coefficients stored in the
/// flattened 4x4 block at `blk`). Returns whether AC coefficients follow.
fn rv34_decode_block(
  blk : Array[Int],
  gb : RvBits,
  vlcs : Rv34VlcSet,
  fc : Int,
  sc : Int,
  q_dc : Int,
  q_ac1 : Int,
  q_ac2 : Int,
) -> Bool {
  let flags0 = vlcs.first_pattern[fc].decode(gb)
  let pattern = flags0 & 7
  let flags = flags0 >> 3
  if (flags & 0x3F) != 0 {
    rv34_decode_subblock3(blk, 0, flags, gb, vlcs, q_dc, q_ac1, q_ac2)
  } else {
    rv34_decode_subblock1(blk, 0, flags, gb, vlcs, q_dc)
    if pattern == 0 {
      return false
    }
  }
  if (pattern & 4) != 0 {
    let f = vlcs.second_pattern[sc].decode(gb)
    rv34_decode_subblock(blk, 2, f, false, gb, vlcs, q_ac2)
  }
  if (pattern & 2) != 0 {
    let f = vlcs.second_pattern[sc].decode(gb)
    rv34_decode_subblock(blk, 8, f, true, gb, vlcs, q_ac2)
  }
  if (pattern & 1) != 0 {
    let f = vlcs.third_pattern[sc].decode(gb)
    rv34_decode_subblock(blk, 10, f, false, gb, vlcs, q_ac2)
  }
  true
}
