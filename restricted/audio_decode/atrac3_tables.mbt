// Ported from FFmpeg n9.0.3 libavcodec/atrac3data.h and atrac3.c.
// Copyright (c) 2006-2007 Maxim Poliakovski and Benjamin Larsson (atrac3data.h).
// Copyright (c) 2006-2008 Maxim Poliakovski and Benjamin Larsson (atrac3.c).
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
let at3_books : Array[VlcBook] = {
  let data : FixedArray[Int32] = [
    31, 1, 32, 3, 33, 3, 34, 4, 35, 4, 36, 5, 37, 5, 38, 5, 39, 5, 31, 1, 32, 3,
    30, 3, 33, 3, 29, 3, 31, 1, 32, 3, 30, 3, 33, 4, 29, 4, 34, 4, 28, 4, 31, 1,
    32, 3, 30, 3, 33, 4, 29, 4, 34, 5, 28, 5, 35, 5, 27, 5, 31, 2, 32, 3, 30, 3,
    33, 4, 29, 4, 34, 4, 28, 4, 38, 4, 24, 4, 35, 5, 27, 5, 36, 6, 26, 6, 37, 6,
    25, 6, 31, 3, 32, 4, 30, 4, 33, 4, 29, 4, 34, 4, 28, 4, 46, 4, 16, 4, 35, 5,
    27, 5, 36, 5, 26, 5, 37, 5, 25, 5, 38, 6, 24, 6, 39, 6, 23, 6, 40, 6, 22, 6,
    41, 6, 21, 6, 42, 7, 20, 7, 43, 7, 19, 7, 44, 7, 18, 7, 45, 7, 17, 7, 31, 3,
    62, 4, 0, 4, 32, 5, 30, 5, 33, 5, 29, 5, 34, 5, 28, 5, 35, 5, 27, 5, 36, 5, 26,
    5, 37, 6, 25, 6, 38, 6, 24, 6, 39, 6, 23, 6, 40, 6, 22, 6, 41, 6, 21, 6, 42,
    6, 20, 6, 43, 6, 19, 6, 44, 6, 18, 6, 45, 7, 17, 7, 46, 7, 16, 7, 47, 7, 15,
    7, 48, 7, 14, 7, 49, 7, 13, 7, 50, 7, 12, 7, 51, 7, 11, 7, 52, 8, 10, 8, 53,
    8, 9, 8, 54, 8, 8, 8, 55, 8, 7, 8, 56, 8, 6, 8, 57, 8, 5, 8, 58, 8, 4, 8, 59,
    8, 3, 8, 60, 8, 2, 8, 61, 8, 1, 8,
  ]
  let books = []
  let mut offset = 0
  for size in [9, 5, 7, 9, 15, 31, 63] {
    books.push(@shared.vlc_book_build(data, offset, size, -31))
    offset += size
  }
  books
}

///|
let at3_clc_width : FixedArray[Int32] = [0, 4, 3, 3, 4, 4, 5, 6]

///|
let at3_clc_pair : FixedArray[Int32] = [0, 1, -2, -1]

///|
let at3_vlc_pairs : FixedArray[(Int32, Int32)] = [
  (0, 0),
  (0, 1),
  (0, -1),
  (1, 0),
  (-1, 0),
  (1, 1),
  (1, -1),
  (-1, 1),
  (-1, -1),
]

///|
let at3_inv_quant : Array[Float] = [
  0.0,
  1.0 / 1.5,
  1.0 / 2.5,
  1.0 / 3.5,
  1.0 / 4.5,
  1.0 / 7.5,
  1.0 / 15.5,
  1.0 / 31.5,
]

///|
let at3_subbands : FixedArray[Int32] = [
  0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256,
  288, 320, 352, 384, 416, 448, 480, 512, 576, 640, 704, 768, 896, 1024,
]

///|
let at3_window : Array[Float] = {
  let w : Array[Float] = Array::make(512, 0.0)
  for i in 0..<128 {
    let j = 255 - i
    let wi = Float::from_double(
      @math.sin(((i.to_double() + 0.5) / 256.0 - 0.5) * @math.PI) + 1.0,
    )
    let wj = Float::from_double(
      @math.sin(((j.to_double() + 0.5) / 256.0 - 0.5) * @math.PI) + 1.0,
    )
    let norm : Float = 0.5 * (wi * wi + wj * wj)
    w[i] = wi / norm
    w[511 - i] = w[i]
    w[j] = wj / norm
    w[511 - j] = w[j]
  }
  w
}
