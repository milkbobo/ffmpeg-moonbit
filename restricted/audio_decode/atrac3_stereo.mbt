// Ported from FFmpeg n9.0.3 libavcodec/atrac3.c.
// Copyright (c) 2006-2008 Maxim Poliakovski and Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
let at3_matrix : FixedArray[(Float, Float)] = [
  (0.0, 2.0),
  (2.0, 2.0),
  (0.0, 0.0),
  (1.0, 1.0),
]

///|
fn at3_interpolate(old : Float, new : Float, sample : Int32) -> Double {
  old.to_double() + sample.to_double() * 0.125 * (new - old).to_double()
}

///|
fn at3_weights(flag : Int32, index : Int32) -> (Float, Float) {
  if index == 7 {
    return (1.0, 1.0)
  }
  let left = Float::from_double(index.to_double() / 7.0)
  let square : Float = 2.0 - left * left
  let right = Float::from_double(square.to_double().sqrt())
  if flag == 1 {
    (right, left)
  } else {
    (left, right)
  }
}

///|
fn at3_uncouple(
  first : Array[Float],
  second : Array[Float],
  previous : At3StereoSideInfo,
  current : At3StereoSideInfo,
) -> Unit {
  for band in 0..<4 {
    let old = previous.matrix[band]
    let new = current.matrix[band]
    let start = band * 256
    let mut i = start
    if old != new {
      let (old_l, old_r) = at3_matrix[old]
      let (new_l, new_r) = at3_matrix[new]
      while i < start + 8 {
        let a = first[i].to_double()
        let b = second[i].to_double()
        let left = Float::from_double(
          a * at3_interpolate(old_l, new_l, i - start) +
          b * at3_interpolate(old_r, new_r, i - start),
        )
        first[i] = left
        second[i] = Float::from_double(a * 2.0 - left.to_double())
        i += 1
      }
    }
    while i < start + 256 {
      let a = first[i]
      let b = second[i]
      let (left, right) = match new {
        0 => (b * 2.0, (a - b) * 2.0)
        1 => ((a + b) * 2.0, b * -2.0)
        _ => (a + b, a - b)
      }
      first[i] = left
      second[i] = right
      i += 1
    }
  }
  let (old_flag, old_index) = previous.weights
  let (new_flag, new_index) = current.weights
  if old_index == 7 && new_index == 7 {
    return
  }
  let (old_l, old_r) = at3_weights(old_flag, old_index)
  let (new_l, new_r) = at3_weights(new_flag, new_index)
  for band in 1..<4 {
    let start = band * 256
    for i in 0..<8 {
      first[start + i] = Float::from_double(
        first[start + i].to_double() * at3_interpolate(old_l, old_r, i),
      )
      second[start + i] = Float::from_double(
        second[start + i].to_double() * at3_interpolate(new_l, new_r, i),
      )
    }
    for i in (start + 8)..<(start + 256) {
      first[i] *= new_l
      second[i] *= new_r
    }
  }
}
