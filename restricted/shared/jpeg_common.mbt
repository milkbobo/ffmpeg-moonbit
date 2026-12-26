///|
/// Common JPEG pieces shared by the decoder (`image_decode`) and the encoder
/// (`image_encode`) of the restricted build: the baseline zigzag order and
/// the derived Huffman decoding table.
/// FFmpeg's JPEG codec is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2003 Alex Beregszaszi
/// Copyright (c) 2003-2004 Michael Niedermayer
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Moved to the restricted common package on 2026-12-08.

///|
pub let jpeg_zigzag : FixedArray[Int32] = [
  0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48,
  41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15,
  23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62,
  63,
]

///|
pub(all) struct JpegHuffman {
  mincode : Array[Int32]
  maxcode : Array[Int32]
  valptr : Array[Int32]
  vals : Array[Int32]
}

///|
/// `jpeg_huffman_build`: the derived Huffman table of one scan from the
/// code counts and the symbol values.
pub fn jpeg_huffman_build(
  counts : Array[Int32],
  vals : Array[Int32],
) -> JpegHuffman {
  let mincode : Array[Int32] = []
  let maxcode : Array[Int32] = []
  let valptr : Array[Int32] = []
  for _ in 0..<17 {
    mincode.push(0)
    maxcode.push(-1)
    valptr.push(0)
  }
  let mut code = 0
  let mut k = 0
  for len in 1..<=16 {
    let count = counts[len - 1]
    valptr[len] = k
    mincode[len] = code
    code = code + count
    k = k + count
    maxcode[len] = code - 1
    code = code * 2
  }
  { mincode, maxcode, valptr, vals, }
}
