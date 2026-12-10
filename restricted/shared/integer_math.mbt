///|
/// Floor of the unsigned integer square root.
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
