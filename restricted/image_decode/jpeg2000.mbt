///|
/// JPEG 2000, part 1: the MQ arithmetic decoder, the tier-1 context tables,
/// the tag trees and the inverse discrete wavelet transforms (the reversible
/// 5/3 and the irreversible 9/7), as in `mqcdec.c`, `mqc.c`, `jpeg2000.c` and
/// `jpeg2000dwt.c` of libavcodec. The decoder itself is `jpeg2000dec.mbt`.
///
/// Copyright (c) 2007 Kamil Nowosad
/// Copyright (c) 2013 Nicolas Bertrand <nicoinattendu@gmail.com>
/// Ported to MoonBit on 2026-12-06. Licensed under LGPL-2.1-or-later.
/// See COPYING.LGPLv2.1. The code is distributed without warranty.
/// Moved to the restricted decoder package on 2026-12-08.

// flags of a tier-1 coefficient: the significance of its neighbors
let t1_sig_n = 0x0001

let t1_sig_e = 0x0002

let t1_sig_w = 0x0004

let t1_sig_s = 0x0008

let t1_sig_ne = 0x0010

let t1_sig_nw = 0x0020

let t1_sig_se = 0x0040

let t1_sig_sw = 0x0080

let t1_sig_nb = 0x00FF

// the signs of the neighbors
let t1_sgn_n = 0x0100

let t1_sgn_s = 0x0200

let t1_sgn_w = 0x0400

let t1_sgn_e = 0x0800

let t1_vis = 0x1000

let t1_sig = 0x2000

let t1_ref = 0x4000

// code-block coding styles
let cblk_bypass = 0x01

let cblk_reset = 0x02

let cblk_termall = 0x04

let cblk_vsc = 0x08

let cblk_segsym = 0x20

// coding styles
let csty_prec = 0x01

let csty_sop = 0x02

let csty_eph = 0x04

// transforms
let dwt97 = 0

let dwt53 = 1

// progression orders
let pgod_lrcp = 0

let pgod_rlcp = 1

let pgod_rpcl = 2

let pgod_pcrl = 3

let pgod_cprl = 4

let max_declevels = 33

let max_reslevels = 34

let max_passes = 100

let mqc_cx_uni = 17

let mqc_cx_rl = 18

///|
let mqc_qe : Array[Int] = [
  0x5601, 0x5601, 0x3401, 0x3401, 0x1801, 0x1801, 0x0ac1, 0x0ac1, 0x0521,
  0x0521, 0x0221, 0x0221, 0x5601, 0x5601, 0x5401, 0x5401, 0x4801, 0x4801,
  0x3801, 0x3801, 0x3001, 0x3001, 0x2401, 0x2401, 0x1c01, 0x1c01, 0x1601,
  0x1601, 0x5601, 0x5601, 0x5401, 0x5401, 0x5101, 0x5101, 0x4801, 0x4801,
  0x3801, 0x3801, 0x3401, 0x3401, 0x3001, 0x3001, 0x2801, 0x2801, 0x2401,
  0x2401, 0x2201, 0x2201, 0x1c01, 0x1c01, 0x1801, 0x1801, 0x1601, 0x1601,
  0x1401, 0x1401, 0x1201, 0x1201, 0x1101, 0x1101, 0x0ac1, 0x0ac1, 0x09c1,
  0x09c1, 0x08a1, 0x08a1, 0x0521, 0x0521, 0x0441, 0x0441, 0x02a1, 0x02a1,
  0x0221, 0x0221, 0x0141, 0x0141, 0x0111, 0x0111, 0x0085, 0x0085, 0x0049,
  0x0049, 0x0025, 0x0025, 0x0015, 0x0015, 0x0009, 0x0009, 0x0005, 0x0005,
  0x0001, 0x0001, 0x5601, 0x5601,
]

///|
let mqc_nlps : Array[Int] = [
  3, 2, 12, 13, 18, 19, 24, 25, 58, 59, 66, 67, 13, 12, 28, 29, 28, 29, 28,
  29, 34, 35, 36, 37, 40, 41, 42, 43, 29, 28, 28, 29, 30, 31, 32, 33, 34, 35,
  36, 37, 38, 39, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52,
  53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71,
  72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 92, 93,
]

///|
let mqc_nmps : Array[Int] = [
  2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 76, 77, 14, 15, 16, 17, 18, 19, 20, 21, 22,
  23, 24, 25, 26, 27, 58, 59, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41,
  42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60,
  61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79,
  80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 90, 91, 92, 93,
]

///|
/// The MQ arithmetic decoder over the bytes of a code-block from `base` on.
/// Bytes behind the end of the data read as zero.
priv struct J2kMqc {
  mut data : Array[Byte]
  mut base : Int
  mut bp : Int
  mut a : Int
  mut c : Int
  cx_states : Array[Int]
  mut raw : Bool
}

///|
fn J2kMqc::byte(self : J2kMqc, i : Int) -> Byte {
  let at = self.base + i
  if at < self.data.length() {
    self.data[at]
  } else {
    b'\x00'
  }
}

///|
/// `bytein`: the next byte of the code-block goes into `c`; a `ff` followed
/// by more than `8f` is the end marker and only counts as a carry.
fn J2kMqc::bytein(self : J2kMqc) -> Unit {
  if self.byte(self.bp) == 0xff {
    if self.byte(self.bp + 1).to_int() > 0x8f {
      self.c = self.c + 1
    } else {
      self.bp = self.bp + 1
      self.c = self.c + 2 + 0xfe00 - (self.byte(self.bp).to_int() << 9)
    }
  } else {
    self.bp = self.bp + 1
    self.c = self.c + 1 + 0xff00 - (self.byte(self.bp).to_int() << 8)
  }
}

///|
/// `ff_mqc_init_contexts`
fn J2kMqc::init_contexts(self : J2kMqc) -> Unit {
  for i in 0..<(19) {
    self.cx_states[i] = 0
  }
  self.cx_states[mqc_cx_uni] = 92
  self.cx_states[mqc_cx_rl] = 6
  self.cx_states[0] = 8
}

///|
fn J2kMqc::initdec(self : J2kMqc, base : Int, raw : Bool, reset : Bool) -> Unit {
  self.raw = raw
  if reset {
    self.init_contexts()
  }
  self.base = base
  self.bp = 0
  self.c = (self.byte(0).to_int() ^ 0xff) << 16
  self.bytein()
  self.c = self.c << 7
  self.a = 0x8000
}

///|
/// `exchange` of the MQ decoder: the LPS/MPS exchange followed by the
/// renormalization. `cx` is the context, whose state is updated.
fn J2kMqc::exchange(self : J2kMqc, cx : Int, lps : Bool) -> Int {
  let st = self.cx_states[cx]
  let mut d = 0
  if (self.a < mqc_qe[st]) == lps {
    if lps {
      self.a = mqc_qe[st]
    }
    d = st & 1
    self.cx_states[cx] = mqc_nmps[st]
  } else {
    if lps {
      self.a = mqc_qe[st]
    }
    d = 1 - (st & 1)
    self.cx_states[cx] = mqc_nlps[st]
  }
  // RENORMD, ISO/IEC 15444-1:2002 C.3.3
  while true {
    if (self.c & 0xff) == 0 {
      self.c = self.c - 0x100
      self.bytein()
    }
    self.a = self.a + self.a
    self.c = self.c + self.c
    if (self.a & 0x8000) != 0 {
      break
    }
  }
  d
}

///|
/// `ff_mqc_decode`: one decision of the context `cx` (0 or 1).
fn J2kMqc::decode(self : J2kMqc, cx : Int) -> Int {
  if self.raw {
    let bit = if (self.c & 0x40000000) == 0 { 1 } else { 0 }
    if (self.c & 0xff) == 0 {
      self.c = self.c - 0x100
      self.bytein()
    }
    self.c = self.c + self.c
    return bit
  }
  self.a = self.a - mqc_qe[self.cx_states[cx]]
  // both are compared unsigned
  if (self.c.reinterpret_as_uint() >> 16) < self.a.reinterpret_as_uint() {
    if (self.a & 0x8000) != 0 {
      return self.cx_states[cx] & 1
    }
    return self.exchange(cx, false)
  }
  self.c = self.c - (self.a << 16)
  self.exchange(cx, true)
}

///|
/// `getsigctxno`: the context label (0 to 8) of an insignificant coefficient
/// for the significance propagation and cleanup passes.
fn j2k_getsigctxno(flag : Int, bandno : Int) -> Int {
  let mut h = (if (flag & t1_sig_e) != 0 { 1 } else { 0 }) +
    (if (flag & t1_sig_w) != 0 { 1 } else { 0 })
  let mut v = (if (flag & t1_sig_n) != 0 { 1 } else { 0 }) +
    (if (flag & t1_sig_s) != 0 { 1 } else { 0 })
  let d = (if (flag & t1_sig_ne) != 0 { 1 } else { 0 }) +
    (if (flag & t1_sig_nw) != 0 { 1 } else { 0 }) +
    (if (flag & t1_sig_se) != 0 { 1 } else { 0 }) +
    (if (flag & t1_sig_sw) != 0 { 1 } else { 0 })
  if bandno < 3 {
    if bandno == 1 {
      let t = h
      h = v
      v = t
    }
    if h == 2 {
      return 8
    }
    if h == 1 {
      if v >= 1 {
        return 7
      }
      if d >= 1 {
        return 6
      }
      return 5
    }
    if v == 2 {
      return 4
    }
    if v == 1 {
      return 3
    }
    if d >= 2 {
      return 2
    }
    if d == 1 {
      return 1
    }
  } else {
    if d >= 3 {
      return 8
    }
    if d == 2 {
      if h + v >= 1 {
        return 7
      }
      return 6
    }
    if d == 1 {
      if h + v >= 2 {
        return 5
      }
      if h + v == 1 {
        return 4
      }
      return 3
    }
    if h + v >= 2 {
      return 2
    }
    if h + v == 1 {
      return 1
    }
  }
  0
}

///|
let sigctxno_contribtab : Array[Int] = [0, -1, 1, -1, -1, 0, 1, 0, 1]

let sgnctxno_ctxlbltab : Array[Int] = [13, 12, 11, 10, 9, 10, 11, 12, 13]

let sgnctxno_xorbittab : Array[Int] = [1, 1, 1, 1, 0, 0, 0, 0, 0]

///|
/// `getsgnctxno`: the context label (9 to 13) of a newly significant
/// coefficient and the bit that flips its decoded sign.
fn j2k_getsgnctxno(flag : Int) -> (Int, Int) {
  let e = if (flag & t1_sig_e) != 0 {
    if (flag & t1_sgn_e) != 0 { 1 } else { 2 }
  } else {
    0
  }
  let w = if (flag & t1_sig_w) != 0 {
    if (flag & t1_sgn_w) != 0 { 1 } else { 2 }
  } else {
    0
  }
  let s = if (flag & t1_sig_s) != 0 {
    if (flag & t1_sgn_s) != 0 { 1 } else { 2 }
  } else {
    0
  }
  let n = if (flag & t1_sig_n) != 0 {
    if (flag & t1_sgn_n) != 0 { 1 } else { 2 }
  } else {
    0
  }
  let hcontrib = sigctxno_contribtab[e * 3 + w] + 1
  let vcontrib = sigctxno_contribtab[s * 3 + n] + 1
  let at = hcontrib * 3 + vcontrib
  (sgnctxno_ctxlbltab[at], sgnctxno_xorbittab[at])
}

///|
/// `ff_jpeg2000_getrefctxno`: the context label (14 to 16) of a significant
/// coefficient in the magnitude refinement pass.
fn j2k_getrefctxno(flag : Int) -> Int {
  if ((flag >> 14) & 1) == 0 {
    if (flag & 0xff) != 0 { 15 } else { 14 }
  } else {
    16
  }
}

///|
/// `ff_jpeg2000_set_significance`: the coefficient at `x`, `y` is
/// significant, with the sign of a negative `negative`; its neighbors learn
/// it.
fn j2k_set_significance(
  flags : Array[Int],
  stride : Int,
  x : Int,
  y : Int,
  negative : Bool,
) -> Unit {
  let x = x + 1
  let y = y + 1
  let at = y * stride + x
  flags[at] = flags[at] | t1_sig
  if negative {
    flags[at + 1] = flags[at + 1] | t1_sig_w | t1_sgn_w
    flags[at - 1] = flags[at - 1] | t1_sig_e | t1_sgn_e
    flags[at + stride] = flags[at + stride] | t1_sig_n | t1_sgn_n
    flags[at - stride] = flags[at - stride] | t1_sig_s | t1_sgn_s
  } else {
    flags[at + 1] = flags[at + 1] | t1_sig_w
    flags[at - 1] = flags[at - 1] | t1_sig_e
    flags[at + stride] = flags[at + stride] | t1_sig_n
    flags[at - stride] = flags[at - stride] | t1_sig_s
  }
  flags[at + stride + 1] = flags[at + stride + 1] | t1_sig_nw
  flags[at + stride - 1] = flags[at + stride - 1] | t1_sig_ne
  flags[at - stride + 1] = flags[at - stride + 1] | t1_sig_sw
  flags[at - stride - 1] = flags[at - stride - 1] | t1_sig_se
}

///|
/// A node of a tag tree, held in the flat array of the whole tree;
/// `parent` is the index of the parent node, -1 for the root.
priv struct J2kTgtNode {
  mut val : Int
  mut vis : Int
  mut parent : Int
}

///|
/// `tag_tree_size`: the number of nodes of a tag tree with `w` x `h` leaves.
fn j2k_tag_tree_size(w : Int, h : Int) -> Int {
  let mut w = w
  let mut h = h
  let mut res = 0
  while w > 1 || h > 1 {
    res = res + w * h
    w = (w + 1) >> 1
    h = (h + 1) >> 1
  }
  res + 1
}

///|
/// `ff_jpeg2000_tag_tree_init`: a tag tree with `w` x `h` leaves, all zero.
fn j2k_tag_tree_init(w : Int, h : Int) -> Array[J2kTgtNode] {
  let mut w = w
  let mut h = h
  let nodes = Array::makei(j2k_tag_tree_size(w, h), _ => {
    val: 0,
    vis: 0,
    parent: -1,
  })
  let mut t = 0
  while w > 1 || h > 1 {
    let pw = w
    let ph = h
    w = (w + 1) >> 1
    h = (h + 1) >> 1
    let t2 = t + pw * ph
    for i in 0..<(ph) {
      for j in 0..<(pw) {
        nodes[t + i * pw + j].parent = t2 + (i >> 1) * w + (j >> 1)
      }
    }
    t = t2
  }
  nodes
}

///|
/// 9/7 lifting parameters, as the single-precision values of `jpeg2000dwt.c`
/// held in doubles.
let f_lftg_alpha : Double = j2k_f32(1.586134342059924)

let f_lftg_beta : Double = j2k_f32(0.052980118572961)

let f_lftg_gamma : Double = j2k_f32(0.882911075530934)

let f_lftg_delta : Double = j2k_f32(0.443506852043971)

let f_lftg_k : Double = j2k_f32(1.230174104914001)

let f_lftg_x : Double = j2k_f32(0.812893066115961)

///|
/// Round a double to the nearest single-precision value (ties to even), kept
/// as a double. The 9/7 transform and the irreversible multiple component
/// transform of FFmpeg work in single precision; a double holds every
/// single-precision sum and product exactly, so rounding after every
/// operation repeats the arithmetic of the reference.
fn j2k_f32(x : Double) -> Double {
  Float::from_double(x).to_double()
}

///|
fn f32_add(a : Double, b : Double) -> Double {
  j2k_f32(a + b)
}

///|
fn f32_sub(a : Double, b : Double) -> Double {
  j2k_f32(a - b)
}

///|
fn f32_mul(a : Double, b : Double) -> Double {
  j2k_f32(a * b)
}

///|
fn f32_div(a : Double, b : Double) -> Double {
  j2k_f32(a / b)
}

///|
/// The inverse discrete wavelet transform of one tile component
/// (`DWTContext`): the line lengths and the parities of the coordinates of
/// the consecutive decomposition levels. `linelen[lev]` is the size the
/// component still had after `lev` halvings.
priv struct J2kDwt {
  linelen : Array[Int]
  parity : Array[Int]
  ndeclevels : Int
  maxlen : Int
}

///|
/// `ff_jpeg2000_dwt_init`
fn j2k_dwt_init(
  x0 : Int,
  y0 : Int,
  x1 : Int,
  y1 : Int,
  decomp_levels : Int,
) -> J2kDwt {
  let dwt = J2kDwt::{
    linelen: Array::make(2 * max_declevels, 0),
    parity: Array::make(2 * max_declevels, 0),
    ndeclevels: decomp_levels,
    maxlen: (if x1 - x0 > y1 - y0 { x1 - x0 } else { y1 - y0 }),
  }
  let bx = [x0, x1]
  let by = [y0, y1]
  let mut lev = decomp_levels
  while {
    lev = lev - 1
    lev >= 0
  } {
    dwt.linelen[2 * lev] = bx[1] - bx[0]
    dwt.parity[2 * lev] = bx[0] & 1
    dwt.linelen[2 * lev + 1] = by[1] - by[0]
    dwt.parity[2 * lev + 1] = by[0] & 1
    bx[0] = (bx[0] + 1) >> 1
    bx[1] = (bx[1] + 1) >> 1
    by[0] = (by[0] + 1) >> 1
    by[1] = (by[1] + 1) >> 1
  }
  dwt
}

///|
/// `extend53`: the line `p` from `i0` to `i1` is extended by two samples at
/// both ends. `off` is where index 0 of the line lies in `p`.
fn j2k_extend53(p : Array[Int32], off : Int, i0 : Int, i1 : Int) -> Unit {
  p[off + i0 - 1] = p[off + i0 + 1]
  p[off + i1] = p[off + i1 - 2]
  p[off + i0 - 2] = p[off + i0 + 2]
  p[off + i1 + 1] = p[off + i1 - 3]
}

///|
/// `sr_1d53`: the inverse 5/3 lifting of one line
fn j2k_sr_1d53(p : Array[Int32], off : Int, i0 : Int, i1 : Int) -> Unit {
  if i1 <= i0 + 1 {
    if i0 == 1 {
      p[off + 1] = p[off + 1] >> 1
    }
    return
  }
  j2k_extend53(p, off, i0, i1)
  for i in ((i0 >> 1))..<(((i1 >> 1) + 1)) {
    p[off + 2 * i] = p[off + 2 * i] -
      ((p[off + 2 * i - 1] + p[off + 2 * i + 1] + 2) >> 2)
  }
  for i in ((i0 >> 1))..<(((i1 >> 1))) {
    p[off + 2 * i + 1] = p[off + 2 * i + 1] +
      ((p[off + 2 * i] + p[off + 2 * i + 2]) >> 1)
  }
}

///|
/// `extend97_float`
fn j2k_extend97(p : Array[Double], off : Int, i0 : Int, i1 : Int) -> Unit {
  for i in 1..=4 {
    p[off + i0 - i] = p[off + i0 + i]
    p[off + i1 + i - 1] = p[off + i1 - i - 1]
  }
}

///|
/// `sr_1d97_float`: the inverse 9/7 lifting of one line
fn j2k_sr_1d97(p : Array[Double], off : Int, i0 : Int, i1 : Int) -> Unit {
  if i1 <= i0 + 1 {
    if i0 == 1 {
      p[off + 1] = f32_mul(p[off + 1], f32_div(f_lftg_k, 2.0))
    } else {
      p[off] = f32_mul(p[off], f_lftg_x)
    }
    return
  }
  j2k_extend97(p, off, i0, i1)
  for i in ((i0 >> 1) - 1)..<(((i1 >> 1) + 2)) {
    p[off + 2 * i] = f32_sub(
      p[off + 2 * i],
      f32_mul(f_lftg_delta, f32_add(p[off + 2 * i - 1], p[off + 2 * i + 1])),
    )
  }

  // step 4
  for i in ((i0 >> 1) - 1)..<(((i1 >> 1) + 1)) {
    p[off + 2 * i + 1] = f32_sub(
      p[off + 2 * i + 1],
      f32_mul(f_lftg_gamma, f32_add(p[off + 2 * i], p[off + 2 * i + 2])),
    )
  }

  // step 5
  for i in ((i0 >> 1))..<(((i1 >> 1) + 1)) {
    p[off + 2 * i] = f32_add(
      p[off + 2 * i],
      f32_mul(f_lftg_beta, f32_add(p[off + 2 * i - 1], p[off + 2 * i + 1])),
    )
  }

  // step 6
  for i in ((i0 >> 1))..<(((i1 >> 1))) {
    p[off + 2 * i + 1] = f32_add(
      p[off + 2 * i + 1],
      f32_mul(f_lftg_alpha, f32_add(p[off + 2 * i], p[off + 2 * i + 2])),
    )
  }
}

///|
/// `dwt_decode53`: the inverse 5/3 transform of a tile component. `t` holds
/// `w` samples per line, the lines of every level are stored in its corner.
fn j2k_dwt_decode53(dwt : J2kDwt, t : Array[Int32], w : Int) -> Unit {
  if dwt.ndeclevels == 0 {
    return
  }
  // index 0 of the line lies five samples into the buffer
  let off = 5
  let line = Array::make(dwt.maxlen + 12, 0)
  for lev in 0..<(dwt.ndeclevels) {
    let lh = dwt.linelen[2 * lev]
    let lv = dwt.linelen[2 * lev + 1]
    let mh = dwt.parity[2 * lev]
    let mv = dwt.parity[2 * lev + 1]

    // the horizontal transform, one line after the other
    for lp in 0..<(lv) {
      // copy with interleaving
      let mut j = 0
      for i = mh; i < lh; i = i + 2 {
        line[off + mh + i] = t[w * lp + j]
        j = j + 1
      }
      for i = 1 - mh; i < lh; i = i + 2 {
        line[off + mh + i] = t[w * lp + j]
        j = j + 1
      }
      j2k_sr_1d53(line, off, mh, mh + lh)
      for i in 0..<(lh) {
        t[w * lp + i] = line[off + mh + i]
      }
    }

    // the vertical transform, one column after the other
    for lp in 0..<(lh) {
      let mut j = 0
      for i = mv; i < lv; i = i + 2 {
        line[off + mv + i] = t[w * j + lp]
        j = j + 1
      }
      for i = 1 - mv; i < lv; i = i + 2 {
        line[off + mv + i] = t[w * j + lp]
        j = j + 1
      }
      j2k_sr_1d53(line, off, mv, mv + lv)
      for i in 0..<(lv) {
        t[w * i + lp] = line[off + mv + i]
      }
    }
  }
}

///|
/// `dwt_decode97_float`: the inverse 9/7 transform of a tile component, as
/// `dwt_decode53` with single-precision samples.
fn j2k_dwt_decode97(dwt : J2kDwt, t : Array[Double], w : Int) -> Unit {
  if dwt.ndeclevels == 0 {
    return
  }
  let off = 5
  let line = Array::make(dwt.maxlen + 12, 0.0)
  for lev in 0..<(dwt.ndeclevels) {
    let lh = dwt.linelen[2 * lev]
    let lv = dwt.linelen[2 * lev + 1]
    let mh = dwt.parity[2 * lev]
    let mv = dwt.parity[2 * lev + 1]
    for lp in 0..<(lv) {
      let mut j = 0
      for i = mh; i < lh; i = i + 2 {
        line[off + mh + i] = t[w * lp + j]
        j = j + 1
      }
      for i = 1 - mh; i < lh; i = i + 2 {
        line[off + mh + i] = t[w * lp + j]
        j = j + 1
      }
      j2k_sr_1d97(line, off, mh, mh + lh)
      for i in 0..<(lh) {
        t[w * lp + i] = line[off + mh + i]
      }
    }
    for lp in 0..<(lh) {
      let mut j = 0
      for i = mv; i < lv; i = i + 2 {
        line[off + mv + i] = t[w * j + lp]
        j = j + 1
      }
      for i = 1 - mv; i < lv; i = i + 2 {
        line[off + mv + i] = t[w * j + lp]
        j = j + 1
      }
      j2k_sr_1d97(line, off, mv, mv + lv)
      for i in 0..<(lv) {
        t[w * i + lp] = line[off + mv + i]
      }
    }
  }
}

///|
/// `ceil(a / 2^b)`: the shift of a negative number rounds down, so the
/// negation of `-a >> b` rounds up.
fn j2k_ceildivpow2(a : Int, b : Int) -> Int {
  let neg = -(a.to_int64())
  -((neg >> b)).to_int()
}

///|
/// `(a + b - 1) / b`
fn j2k_ceildiv(a : Int, b : Int) -> Int {
  ((a.to_int64() + b.to_int64() - 1) / b.to_int64()).to_int()
}

///|
/// `av_log2`: the position of the highest set bit of `v` (`v` is at least 1).
fn j2k_log2(v : Int) -> Int {
  let mut v = v
  let mut n = -1
  while v > 0 {
    v = v >> 1
    n = n + 1
  }
  n
}
