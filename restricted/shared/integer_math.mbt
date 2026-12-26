///|
/// Floor of the unsigned integer square root.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn integer_sqrt(value : UInt32) -> UInt32 {
  // Floor square root by a bounded binary search; no floating-point rounding.
  for low = 0U, high = 65536U; low + 1U < high; {
    let mid = (low + high) >> 1
    if mid <= value / mid {
      continue mid, high
    } else {
      continue low, mid
    }
  } nobreak {
    low
  }
}
