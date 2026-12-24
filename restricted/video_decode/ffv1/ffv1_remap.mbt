/// MoonBit port of FFmpeg 9.0.3 libavcodec/ffv1dec.c, Copyright (c) 2003-2016
/// Michael Niedermayer <michaelni@gmx.at>, LGPL-2.1-or-later. Distributed
/// without warranty. See LICENSE.md.

///|
pub fn remap_bits(count : Int) -> Int {
  ceil_log2_u32(count.reinterpret_as_uint())
}

///|
fn Ffv1Slice::read_float_maps(
  self : Ffv1Slice,
  count : Int,
  depth : Int,
) -> Array[Array[Int]]? {
  let limit = (1L << depth) - 1L
  let pixels = self.slice_width * self.slice_height
  let sign = 1L << (depth - 1)
  let flip = if self.remap == 2 { sign - 1L } else { 0L }
  let maps : Array[Array[Int]] = []
  let coder = self.rac
  for _ in 0..<count {
    let header = FixedArray::make(CONTEXT_SIZE, 128)
    let slots = get_symbol(coder, header, 0, false)
    if slots < 0 || slots > 4096 {
      return None
    }
    let multipliers = FixedArray::make(slots + 1, -1L)
    multipliers[slots] = 1L
    let states = FixedArray::make(CONTEXT_SIZE * 6, 128)
    let map : Array[Int] = []
    let mut position = 0L
    let mut consecutive = false
    let mut multiplier = 1L
    while position <= limit {
      let slot = if consecutive { CONTEXT_SIZE * 3 } else { 0 }
      let run = get_symbol(coder, states, slot, false).reinterpret_as_uint().to_int64()
      if coder.overread > MAX_OVERREAD {
        return None
      }
      if !consecutive {
        position += run * multiplier
      }
      let length = if consecutive { run } else { 1L }
      for _ in 0L..<length {
        if multiplier > 1L {
          let delta = get_symbol(coder, states, slot + CONTEXT_SIZE, true).to_int64()
          if delta <= -multiplier || delta > multiplier / 2L {
            return None
          }
          position += multiplier - 1L + delta
        }
        if position > limit {
          break
        }
        if map.length() >= pixels || coder.overread > MAX_OVERREAD {
          return None
        }
        let value = if (position & sign) == 0L { position ^ flip } else { position }
        map.push(value.to_int())
        position += 1L
        let index = ((position * slots.to_int64()) >> 32).to_int()
        if multipliers[index] < 0L {
          multipliers[index] =
            (get_symbol(coder, states, CONTEXT_SIZE * 2, false) & 0x3fffffff).to_int64()
          if multipliers[index] == 0L {
            return None
          }
        }
        multiplier = multipliers[index]
      }
      if consecutive {
        position += multiplier
      }
      if run == 0L {
        consecutive = !consecutive
      }
    }
    if map.is_empty() {
      return None
    }
    maps.push(map)
  }
  Some(maps)
}
