///|
/// Bit reader, canonical VLC tree and Theora setup Huffman table for the
/// VP3/Theora decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/get_bits.h` (MSB-first bit reader),
/// `libavcodec/vlc.c` (`ff_vlc_init_from_lengths` canonical code assignment)
/// and `libavcodec/vp3.c` (`read_huffman_tree`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project
/// Copyright (C) 2003-2004 The FFmpeg project
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
/// Sentinel returned by `Vlc::decode` when the bit pattern is not a valid
/// code. Valid VP3 motion-vector symbols are in [-31, 31], so this is safe.
let vlc_invalid : Int = -1000000

///|
/// MSB-first bit reader matching the bit order of FFmpeg's `GetBitContext`.
/// Bits past the declared slice read as zero (the padding FFmpeg's unchecked
/// reader sees), while `left()` reports the remaining declared bits.
priv struct TheoraBits {
  data : Bytes
  mut pos : Int
  size_bits : Int
}

///|
fn TheoraBits::new(data : Bytes) -> TheoraBits {
  { data, pos: 0, size_bits: data.length() * 8 }
}

///|
/// A bit sub-reader over `[byte_offset, byte_offset + byte_len)` of `data`,
/// used for Xiph-packed Theora headers held in extradata.
fn TheoraBits::slice(
  data : Bytes,
  byte_offset : Int,
  byte_len : Int,
) -> TheoraBits {
  {
    data,
    pos: byte_offset * 8,
    size_bits: (byte_offset + byte_len) * 8,
  }
}

///|
fn TheoraBits::left(self : TheoraBits) -> Int {
  self.size_bits - self.pos
}

///|
fn TheoraBits::skip(self : TheoraBits, n : Int) -> Unit {
  self.pos += n
}

///|
/// Peek `n` bits (1..=32) without consuming them, MSB first.
fn TheoraBits::peek(self : TheoraBits, n : Int) -> Int {
  if n <= 0 {
    return 0
  }
  let p = self.pos >> 3
  let sh = self.pos & 7
  let mut v : UInt64 = 0UL
  for i in 0..<8 {
    let b = if p + i < self.data.length() {
      self.data[p + i].to_int()
    } else {
      0
    }
    v = (v << 8) | (b.to_uint64() & 0xFFUL)
  }
  let shifted = (v << sh) >> (64 - n)
  let low = (shifted & 0xFFFFFFFFUL).to_uint()
  low.reinterpret_as_int()
}

///|
fn TheoraBits::bits(self : TheoraBits, n : Int) -> Int {
  let v = self.peek(n)
  self.pos += n
  v
}

///|
fn TheoraBits::bit(self : TheoraBits) -> Int {
  let v = self.peek(1)
  self.pos += 1
  v
}

///|
/// Binary prefix tree built from canonical Huffman code lengths. Semantics
/// match FFmpeg's VLC tables for the `get_vlc2` depths used by VP3/Theora.
priv struct Vlc {
  c0 : Array[Int]
  c1 : Array[Int]
  sym : Array[Int]
}

///|
fn Vlc::new() -> Vlc {
  { c0: [-1], c1: [-1], sym: [vlc_invalid] }
}

///|
fn Vlc::add_leaf(
  self : Vlc,
  code : UInt64,
  len : Int,
  symbol : Int,
) -> Bool {
  let mut node = 0
  for i in 0..<len {
    if self.sym[node] != vlc_invalid {
      return false
    }
    let bit = ((code >> (len - 1 - i)) & 1UL).to_int()
    let next = if bit == 0 { self.c0[node] } else { self.c1[node] }
    if next < 0 {
      let nn = self.sym.length()
      self.c0.push(-1)
      self.c1.push(-1)
      self.sym.push(vlc_invalid)
      if bit == 0 {
        self.c0[node] = nn
      } else {
        self.c1[node] = nn
      }
      node = nn
    } else {
      node = next
    }
  }
  if self.sym[node] != vlc_invalid {
    return false
  }
  self.sym[node] = symbol
  true
}

///|
fn Vlc::decode(self : Vlc, gb : TheoraBits) -> Int {
  let mut node = 0
  for _ in 0..<32 {
    let s = self.sym[node]
    if s != vlc_invalid {
      return s
    }
    let b = gb.bit()
    let next = if b == 0 { self.c0[node] } else { self.c1[node] }
    if next < 0 {
      return vlc_invalid
    }
    node = next
  }
  let s = self.sym[node]
  if s != vlc_invalid {
    s
  } else {
    vlc_invalid
  }
}

///|
/// Port of `ff_vlc_init_from_lengths` with the subset of flags used by
/// vp3.c: positive lengths are assigned canonical codes in table order
/// (the accumulator starts at zero and advances by `1 << (32 - len)`),
/// negative lengths advance the accumulator without adding a symbol, and
/// zero-length entries are skipped. `nb_bits` selects FFmpeg's `len_max =
/// min(32, 3 * nb_bits)` validity bound. Returns `None` on the same
/// overlong / unaligned / overdetermined conditions FFmpeg rejects.
fn vlc_init_from_lens(
  lens : Array[Int],
  lens_base : Int,
  lens_stride : Int,
  syms : Array[Int],
  sym_base : Int,
  sym_stride : Int,
  count : Int,
  offset : Int,
  nb_bits : Int,
) -> Vlc? {
  let vlc = Vlc::new()
  let mut code : UInt64 = 0UL
  let mut len_max = 3 * nb_bits
  if len_max > 32 {
    len_max = 32
  }
  for i in 0..<count {
    let len = lens[lens_base + i * lens_stride]
    if len > 0 {
      if len > len_max || len > 32 {
        return None
      }
      let shift = 32 - len
      if shift > 0 {
        let mask = (1UL << shift) - 1UL
        if (code & mask) != 0UL {
          return None
        }
      }
      let prefix = code >> shift
      let symbol = syms[sym_base + i * sym_stride] + offset
      if !vlc.add_leaf(prefix, len, symbol) {
        return None
      }
      code += 1UL << shift
      if code > 0x100000000UL {
        return None
      }
    } else if len < 0 {
      let alen = -len
      if alen > len_max || alen > 32 {
        return None
      }
      let shift = 32 - alen
      if shift > 0 {
        let mask = (1UL << shift) - 1UL
        if (code & mask) != 0UL {
          return None
        }
      }
      code += 1UL << shift
      if code > 0x100000000UL {
        return None
      }
    }
  }
  Some(vlc)
}

///|
/// Convenience wrapper for length arrays whose symbol is the array index
/// plus `offset` (the superblock/fragment/mode code tables).
fn vlc_init_simple(
  lens : Array[Int],
  count : Int,
  offset : Int,
  nb_bits : Int,
) -> Vlc? {
  let syms = Array::make(count, 0)
  for i in 0..<count {
    syms[i] = i
  }
  vlc_init_from_lens(lens, 0, 1, syms, 0, 1, count, offset, nb_bits)
}

///|
/// Port of FFmpeg's `HuffTable` for Theora setup headers.
priv struct HuffTable {
  lens : Array[Int]
  syms : Array[Int]
  mut nb_entries : Int
}

///|
fn HuffTable::new() -> HuffTable {
  {
    lens: Array::make(32, 0),
    syms: Array::make(32, 0),
    nb_entries: 0,
  }
}

///|
/// Port of `read_huffman_tree`: DFS over the setup-header tree (1 bit chooses
/// a leaf with a 5-bit token, 0 bit splits into two children), filling the
/// entry list in traversal order.
fn read_huffman_tree(
  huff : HuffTable,
  gb : TheoraBits,
  length : Int,
) -> Bool {
  if gb.bit() != 0 {
    if huff.nb_entries >= 32 {
      return false
    }
    let token = gb.bits(5)
    huff.lens[huff.nb_entries] = length
    huff.syms[huff.nb_entries] = token
    huff.nb_entries += 1
    true
  } else {
    if length >= 31 {
      return false
    }
    let next_len = length + 1
    if !read_huffman_tree(huff, gb, next_len) {
      return false
    }
    if !read_huffman_tree(huff, gb, next_len) {
      return false
    }
    true
  }
}
