// Moved to the restricted shared package on 2026-12-08.
///|
/// Canonical MSB bit-tree VLC table builder (`ff_vlc_init_from_lengths`
/// semantics), ported from FFmpeg 9.0.3 (LGPL-2.1-or-later).
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2010 Loren Merritt
/// Shared by patent-free audio decoders (Musepack SV7/SV8).
pub struct VlcBook {
  nodes : FixedArray[Int32]
  syms : FixedArray[Int32]
}

///|
/// Build a bit-tree VLC book from `(symbol, bit_length)` pairs in `src`.
pub fn vlc_book_build(
  src : FixedArray[Int32],
  off : Int32,
  n : Int32,
  offset : Int32,
) -> VlcBook {
  let children : Array[Int32] = [-1, -1]
  let syms : Array[Int32] = []
  let mut acc = 0
  for i = 0; i < n; i = i + 1 {
    let len = src[(off + i) * 2 + 1]
    let mut node = 0
    let last = 32 - len
    let mut sh = 31
    while sh > last {
      let slot = node + node + ((acc >> sh) & 1)
      if children[slot] == -1 {
        children[slot] = children.length() / 2
        children.push(-1)
        children.push(-1)
      }
      node = children[slot]
      sh = sh - 1
    }
    let slot = node + node + ((acc >> sh) & 1)
    children[slot] = -2 - syms.length()
    syms.push(src[(off + i) * 2] + offset)
    acc = acc + (1 << (32 - len))
  }
  {
    nodes: FixedArray::from_array(children),
    syms: FixedArray::from_array(syms),
  }
}

///|
/// Walk the bit tree until a leaf resolves, returning the offset symbol.
pub fn VlcBook::decode(self : VlcBook, gb : BitReader) -> Int32 {
  let nodes = self.nodes
  let mut node = 0
  let mut res = 0
  while true {
    let v = nodes[node + node + gb.read1().reinterpret_as_int()]
    if v <= -2 {
      res = self.syms[-2 - v]
      break
    }
    node = v
  }
  res
}
