///|
/// Bit reader, VLC tables and integer helpers for the RealVideo RV10 / RV20
/// decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv10.c`, `libavcodec/h263data.c`,
/// `libavcodec/rl.c`, `libavcodec/vlc.c`, `libavcodec/get_bits.h` and the
/// H.263 tables of `libavcodec/h263dec.c`, `libavcodec/ituh263dec.c` and
/// `libavcodec/h263.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000,2001 Fabrice Bellard,
/// Copyright (c) 2001 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>,
/// Copyright (c) 2000, 2001 Fabrice Bellard.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
/// MSB-first bit reader with FFmpeg's unchecked-reader behaviour: reads past
/// the end return zero bits and `pos` may run past `size` (callers check it).
priv struct RvBits {
  buf : Bytes
  mut pos : Int
  size : Int
}

///|
fn RvBits::new(data : Bytes) -> RvBits {
  { buf: data, pos: 0, size: data.length() * 8 }
}

///|
fn RvBits::peek(self : RvBits, n : Int) -> Int {
  if n == 0 {
    return 0
  }
  let p = self.pos >> 3
  let sh = self.pos & 7
  let mut v : UInt64 = 0
  for i in 0..<8 {
    let b = if p + i < self.buf.length() {
      self.buf[p + i].to_int()
    } else {
      0
    }
    v = (v << 8) | b.to_uint64()
  }
  ((v << sh) >> (64 - n)).to_int()
}

///|
fn RvBits::skip(self : RvBits, n : Int) -> Unit {
  self.pos = self.pos + n
}

///|
fn RvBits::bit(self : RvBits) -> Int {
  let v = self.peek(1)
  self.pos = self.pos + 1
  v
}

///|
fn RvBits::bits(self : RvBits, n : Int) -> Int {
  let v = self.peek(n)
  self.pos = self.pos + n
  v
}

///|
fn RvBits::sbits(self : RvBits, n : Int) -> Int {
  if n == 0 {
    return 0
  }
  let v = self.peek(n)
  self.pos = self.pos + n
  (v << (32 - n)) >> (32 - n)
}

///|
fn RvBits::bits_left(self : RvBits) -> Int {
  self.size - self.pos
}

///|
fn rv_i16(x : Int) -> Int32 {
  (x << 16) >> 16
}

///|
fn rv_clip_int(a : Int, lo : Int, hi : Int) -> Int {
  if a < lo {
    lo
  } else if a > hi {
    hi
  } else {
    a
  }
}

///|
fn rv_mid_pred(a : Int, b : Int, c : Int) -> Int {
  if a > b {
    if b > c {
      b
    } else if a > c {
      c
    } else {
      a
    }
  } else if a > c {
    a
  } else if b > c {
    c
  } else {
    b
  }
}

///|
/// Flat lookup VLC (codes of up to 13 bits), the same scheme as the H.263
/// port: each entry holds `(length << 16) | (symbol + 1)`, or 0 when the
/// prefix is not a code.
priv struct RvVlc {
  width : Int
  lut : Array[Int]
}

///|
fn rv_vlc_build(codes : Array[Int], lens : Array[Int]) -> RvVlc {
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
fn rv_vlc_from_pairs(rows : Array[Int], count : Int) -> RvVlc {
  let codes = Array::make(count, 0)
  let lens = Array::make(count, 0)
  for i in 0..<count {
    codes[i] = rows[i * 2]
    lens[i] = rows[i * 2 + 1]
  }
  rv_vlc_build(codes, lens)
}

///|
fn RvBits::vlc(self : RvBits, table : RvVlc) -> Int {
  let e = table.lut[self.peek(table.width)]
  if e == 0 {
    return -1
  }
  let len = e >> 16
  let sym = (e & 0xFFFF) - 1
  self.pos = self.pos + len
  sym
}

///|
/// Run-length VLC table, built exactly like `ff_rl_init_vlc`: entry `n` is
/// the escape, entries `>= last` carry the `192` last-coefficient marker in
/// `run`.
priv struct RvRl {
  width : Int
  len : Array[Int]
  run : Array[Int]
  level : Array[Int]
  esc : Array[Bool]
}

///|
fn rv_rl_build(
  vlc : Array[Int],
  n : Int,
  last : Int,
  runs : Array[Int],
  levels : Array[Int],
) -> RvRl {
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
  let esc = Array::make(size, false)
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
        esc[base + k] = true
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
  { width, len: lens, run: run_lut, level: level_lut, esc }
}

///|
/// RV10 DC differential code table: canonical codes built from the generated
/// `(length count, symbol run)` description of `rv10_build_vlc`, with the
/// `ff_rv_decode_dc` table patch that turns the all-ones prefix (lum) or
/// index `0x1FE` (chrom) into symbol 255 with an 18-bit skip.
priv struct RvDcVlc {
  left : Array[Int]
  right : Array[Int]
  sym : Array[Int]
  override_bits : Int
  override_prefix : Int
  override_len : Int
  override_sym : Int
}

///|
fn rv_dc_vlc_build(
  len_counts : Array[Int],
  sym_rl : Array[Int],
  sym_elems : Int,
  override_bits : Int,
  override_prefix : Int,
  override_len : Int,
  override_sym : Int,
) -> RvDcVlc {
  let syms : Array[Int] = []
  for i in 0..<sym_elems {
    let mut cur = sym_rl[i * 2] & 0xFF
    let count = sym_rl[i * 2 + 1]
    for _ in 0..<(count + 1) {
      syms.push(cur & 0xFF)
      cur = (cur - 1) & 0xFF
    }
  }
  let lens : Array[Int] = []
  for i in 0..<15 {
    let cnt = len_counts[i]
    let len = i + 2
    for _ in 0..<cnt {
      lens.push(len)
    }
  }
  let left : Array[Int] = [-1]
  let right : Array[Int] = [-1]
  let leaves : Array[Int] = [-1]
  let mut code = 0
  let mut prev_len = 0
  for i in 0..<lens.length() {
    let len = lens[i]
    if len <= 0 {
      continue
    }
    if len != prev_len {
      code = code << (len - prev_len)
      prev_len = len
    }
    let c = code
    code += 1
    let mut node = 0
    for b in 0..<len {
      let bit = (c >> (len - 1 - b)) & 1
      let next = if bit == 0 { left[node] } else { right[node] }
      if next < 0 {
        let idx = left.length()
        left.push(-1)
        right.push(-1)
        leaves.push(-1)
        if bit == 0 {
          left[node] = idx
        } else {
          right[node] = idx
        }
        node = idx
      } else {
        node = next
      }
    }
    leaves[node] = syms[i]
  }
  {
    left,
    right,
    sym: leaves,
    override_bits,
    override_prefix,
    override_len,
    override_sym,
  }
}

///|
fn RvDcVlc::decode(self : RvDcVlc, gb : RvBits) -> Int {
  if self.override_bits > 0 &&
    gb.peek(self.override_bits) == self.override_prefix {
    gb.skip(self.override_len)
    return self.override_sym
  }
  let start = gb.pos
  let mut node = 0
  let mut depth = 0
  while depth < 18 {
    let s = self.sym[node]
    if s >= 0 {
      return s
    }
    let bit = gb.bit()
    node = if bit == 0 { self.left[node] } else { self.right[node] }
    if node < 0 {
      gb.pos = start
      return -1
    }
    depth += 1
  }
  let s = self.sym[node]
  if s >= 0 {
    s
  } else {
    gb.pos = start
    -1
  }
}
