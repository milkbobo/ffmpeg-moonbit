/// MoonBit port of the Ut Video decoder from FFmpeg 9.0.3
/// `libavcodec/utvideodec.c`, `libavcodec/utvideodsp.c` and the prediction
/// helpers of `libavcodec/lossless_videodsp.c` (LGPL-2.1-or-later).
/// Copyright (c) 2011 Konstantin Shishkov. This port keeps the same license.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Canonical Huffman table construction and symbol decoding. The canonical
/// assignment matches FFmpeg's `build_huff` plus
/// `ff_vlc_init_multi_from_lengths` in `libavcodec/vlc.c`; a binary decode tree
/// is used instead of the multi-level VLC lookup tables.

///|
/// Decoder tree. `left[node]`/`right[node]` are child node indices for bit 0
/// and bit 1, `sym[node] >= 0` marks a leaf carrying that symbol value, and
/// `fsym >= 0` requests the single-symbol fill shortcut, which bypasses the
/// tree entirely.
priv struct UtHuff {
  left : Array[Int32]
  right : Array[Int32]
  sym : Array[Int32]
  fsym : Int32
}

///|
/// Build the Huffman tree from `nb_elems` code-length bytes. Returns
/// `Some` with `fsym == i` when `src[i] == 0` triggers the fill shortcut,
/// `None` when the table is invalid or incomplete.
fn ut_build_huff(src : BytesView, nb_elems : Int32) -> UtHuff? {
  if src.length() < nb_elems {
    return None
  }
  let lens = FixedArray::make(nb_elems, 0)
  for i in 0..<nb_elems {
    let b = src[i].to_int()
    if b == 0 {
      return Some({ left: [], right: [], sym: [], fsym: i, })
    } else if b == 255 {
      lens[i] = 0
    } else if b <= 32 {
      lens[i] = b
    } else {
      return None
    }
  }
  let counts = FixedArray::make(33, 0)
  let mut positive = 0
  for i in 0..<nb_elems {
    let l = lens[i]
    if l > 0 {
      counts[l] += 1
      positive += 1
    }
  }
  // FFmpeg rejects tables where every code length is zero; a zero-length
  // symbol is stored as 0xFF (0x00 is the single-symbol marker).
  if positive == 0 {
    return None
  }
  // counts[i] becomes the number of codes with length >= i.
  for i = 31; i >= 0; i = i - 1 {
    counts[i] += counts[i + 1]
  }
  // Place symbols exactly like build_huff: longer codes sit in front, equal
  // lengths are ordered by descending symbol index.
  let he_len = FixedArray::make(positive, 0)
  let he_sym = FixedArray::make(positive, 0)
  for i in 0..<nb_elems {
    let l = lens[i]
    if l > 0 {
      counts[l] -= 1
      let p = counts[l]
      he_len[p] = l
      he_sym[p] = i
    }
  }
  let left : Array[Int32] = [-1]
  let right : Array[Int32] = [-1]
  let sym : Array[Int32] = [-1]
  let mut code : UInt64 = 0UL
  for p in 0..<positive {
    let l = he_len[p]
    if l <= 0 || l > 32 {
      return None
    }
    let shift = 32 - l
    let low_mask = if shift == 0 { 0UL } else { (1UL << shift) - 1UL }
    if (code & low_mask) != 0UL {
      return None
    }
    if code > 0xFFFFFFFFUL {
      return None
    }
    let word : UInt64 = code >> shift
    let mut node = 0
    for k in 0..<l {
      if sym[node] >= 0 {
        // A shorter code already ended here: prefix collision.
        return None
      }
      let bit = ((word >> (l - 1 - k)) & 1UL).to_int()
      let mut nxt = if bit == 0 { left[node] } else { right[node] }
      if nxt < 0 {
        nxt = sym.length()
        if bit == 0 {
          left[node] = nxt
        } else {
          right[node] = nxt
        }
        left.push(-1)
        right.push(-1)
        sym.push(-1)
      }
      node = nxt
    }
    if sym[node] >= 0 || left[node] >= 0 || right[node] >= 0 {
      return None
    }
    sym[node] = he_sym[p]
    code = code + (1UL << shift)
    if code > 0x100000000UL {
      return None
    }
  }
  Some({ left, right, sym, fsym: -1, })
}

///|
/// Decode one symbol from an MSB-first reader. Returns -1 when the consumed
/// bits do not reach a leaf within 32 bits. Reads past the logical end yield
/// zero bits (matching FFmpeg's padded unchecked reader); callers enforce
/// `bits_left() > 0` before each symbol as `READ_PLANE` does.
fn UtHuff::decode(self : UtHuff, reader : @shared.BitReader) -> Int32 {
  let mut node = 0
  let mut steps = 0
  while self.sym[node] < 0 {
    if steps >= 32 {
      return -1
    }
    let bit = reader.read1().reinterpret_as_int()
    let nxt = if bit == 0 { self.left[node] } else { self.right[node] }
    if nxt < 0 {
      return -1
    }
    node = nxt
    steps += 1
  }
  self.sym[node]
}
