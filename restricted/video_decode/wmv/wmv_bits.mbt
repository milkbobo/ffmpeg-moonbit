///|
/// Bit reader and VLC/RL table helpers for the MSMPEG4 v1-v3, WMV1 and
/// WMV2 video decoder port.
///
/// Follows the bitstream access patterns of FFmpeg 9.0.3
/// `libavcodec/get_bits.h`, `libavcodec/vlc.c`, `libavcodec/rl.c`,
/// `libavcodec/msmpeg4.c` and `libavcodec/msmpeg4dec.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000-2002 Fabrice Bellard,
/// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
/// and Copyright (c) 2002 The FFmpeg Project.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
/// MSB-first bit reader over one packet.
priv struct WmvBits {
  data : Bytes
  mut pos : Int
  size : Int
}

///|
fn WmvBits::new(data : Bytes) -> WmvBits {
  { data, pos: 0, size: data.length() * 8 }
}

///|
fn WmvBits::left(self : WmvBits) -> Int {
  self.size - self.pos
}

///|
fn WmvBits::peek(self : WmvBits, n : Int) -> Int {
  if n <= 0 {
    return 0
  }
  let p = self.pos >> 3
  let sh = self.pos & 7
  let mut v : UInt64 = 0
  for i in 0..<8 {
    let b = if p + i < self.data.length() {
      self.data[p + i].to_int()
    } else {
      0
    }
    v = (v << 8) | b.to_uint64()
  }
  ((v << sh) >> (64 - n)).to_int()
}

///|
fn WmvBits::skip(self : WmvBits, n : Int) -> Unit {
  self.pos = self.pos + n
}

///|
fn WmvBits::bit(self : WmvBits) -> Int {
  let v = self.peek(1)
  self.pos = self.pos + 1
  v
}

///|
fn WmvBits::bits(self : WmvBits, n : Int) -> Int {
  if n <= 0 {
    return 0
  }
  let v = self.peek(n)
  self.pos = self.pos + n
  v
}

///|
fn WmvBits::sbits(self : WmvBits, n : Int) -> Int {
  if n <= 0 {
    return 0
  }
  let v = self.bits(n)
  (v << (32 - n)) >> (32 - n)
}

///|
/// `decode012`: a prefix-coded ternary value (1 bit for 0, 2 bits for 1/2).
fn WmvBits::decode012(self : WmvBits) -> Int {
  let n = self.bit()
  if n == 0 {
    0
  } else {
    self.bit() + 1
  }
}

///|
/// A prefix-tree VLC. The tree handles code lengths up to 32 bits, which the
/// MSMPEG4 DC and motion-vector tables need (their tables use up to 26 bits).
priv struct WmvVlc {
  child0 : Array[Int]
  child1 : Array[Int]
  sym : Array[Int]
}

///|
fn WmvVlc::new() -> WmvVlc {
  { child0: [-1], child1: [-1], sym: [-1] }
}

///|
fn WmvVlc::new_node(self : WmvVlc) -> Int {
  let idx = self.sym.length()
  self.child0.push(-1)
  self.child1.push(-1)
  self.sym.push(-1)
  idx
}

///|
fn WmvVlc::insert(self : WmvVlc, code : Int, len : Int, symbol : Int) -> Unit {
  if len <= 0 || len > 32 {
    return
  }
  let mut node = 0
  for k in 0..<len {
    let shift = len - 1 - k
    let b = (code >> shift) & 1
    let next = if b == 0 { self.child0[node] } else { self.child1[node] }
    if next < 0 {
      let created = self.new_node()
      if b == 0 {
        self.child0[node] = created
      } else {
        self.child1[node] = created
      }
      node = created
    } else {
      node = next
    }
  }
  self.sym[node] = symbol
}

///|
/// Build a VLC from flat `(code, len)` pairs with symbols `0..<count`.
fn wmv_vlc_from_pairs(tab : Array[Int], count : Int) -> WmvVlc {
  let vlc = WmvVlc::new()
  for i in 0..<count {
    let len = tab[i * 2 + 1]
    if len > 0 {
      vlc.insert(tab[i * 2], len, i)
    }
  }
  vlc
}

///|
/// Build a VLC from parallel code/length/symbol arrays.
fn wmv_vlc_from_codes(
  codes : Array[Int],
  lens : Array[Int],
  symbols : Array[Int],
  count : Int,
) -> WmvVlc {
  let vlc = WmvVlc::new()
  for i in 0..<count {
    let len = lens[i]
    if len > 0 {
      let sym = if symbols.length() > i { symbols[i] } else { i }
      vlc.insert(codes[i], len, sym)
    }
  }
  vlc
}

///|
/// Build a canonical VLC from code lengths and explicit symbol values, as
/// `ff_vlc_init_from_lengths` does for the MSMPEG4 motion-vector tables.
fn wmv_vlc_from_lengths(
  lens : Array[Int],
  symbols : Array[Int],
  count : Int,
) -> WmvVlc {
  let vlc = WmvVlc::new()
  let mut code : UInt64 = 0UL
  for i in 0..<count {
    let len = lens[i]
    if len <= 0 {
      continue
    }
    let c = (code >> (32 - len)).to_int()
    let sym = if symbols.length() > i { symbols[i] } else { i }
    vlc.insert(c, len, sym)
    code = code + (1UL << (32 - len))
  }
  vlc
}

///|
fn WmvBits::vlc(self : WmvBits, table : WmvVlc) -> Int {
  let mut node = 0
  while true {
    if self.pos >= self.size {
      return -1
    }
    let b = self.bit()
    let next = if b == 0 { table.child0[node] } else { table.child1[node] }
    if next < 0 {
      return -1
    }
    node = next
    let s = table.sym[node]
    if s >= 0 {
      return s
    }
  }
  -1
}

///|
/// One run-level VLC table: original entries `0..<n`, plus escape symbol `n`.
priv struct WmvRl {
  vlc : WmvVlc
  n : Int
  last : Int
  runs : Array[Int]
  levels : Array[Int]
  max_level : Array[Int]
  max_run : Array[Int]
}

///|
fn wmv_rl_build(
  tab : Array[Int],
  n : Int,
  last : Int,
  runs : Array[Int],
  levels : Array[Int],
) -> WmvRl {
  let vlc = wmv_vlc_from_pairs(tab, n + 1)
  let max_level = Array::make(128, 0)
  let max_run = Array::make(128, 0)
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
  { vlc, n, last, runs, levels, max_level, max_run }
}

///|
/// Build the `ff_v2_dc_*` tables used by MSMPEG4 v1/v2 DC coefficients.
/// `dc_tab` is the 13-pair H.263 DC table (`ff_mpeg4_DCtab_*`).
fn wmv_build_v2_dc_vlc(dc_tab : Array[Int]) -> WmvVlc {
  let codes = Array::make(512, 0)
  let lens = Array::make(512, 0)
  for level in -256..<256 {
    let mut size = 0
    let mut v = if level < 0 { -level } else { level }
    while v != 0 {
      v = v >> 1
      size += 1
    }
    let l = if level < 0 {
      (-level) ^ ((1 << size) - 1)
    } else {
      level
    }
    let mut uni_code = dc_tab[size * 2]
    let mut uni_len = dc_tab[size * 2 + 1]
    uni_code = uni_code ^ ((1 << uni_len) - 1)
    if size > 0 {
      uni_code = (uni_code << size) | l
      uni_len += size
      if size > 8 {
        uni_code = (uni_code << 1) | 1
        uni_len += 1
      }
    }
    codes[level + 256] = uni_code
    lens[level + 256] = uni_len
  }
  let symbols = Array::makei(512, fn(i : Int) -> Int { i })
  wmv_vlc_from_codes(codes, lens, symbols, 512)
}

///|
fn wmv_i16(x : Int) -> Int32 {
  (x << 16) >> 16
}

///|
fn wmv_clip_int(x : Int, lo : Int, hi : Int) -> Int {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn wmv_mid_pred(a : Int, b : Int, c : Int) -> Int {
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
fn wmv_rounded_div(a : Int, b : Int) -> Int {
  if a >= 0 {
    (a + (b >> 1)) / b
  } else {
    (a - (b >> 1)) / b
  }
}
