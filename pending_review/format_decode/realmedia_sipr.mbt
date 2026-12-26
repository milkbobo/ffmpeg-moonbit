// SIPR packet deinterleaving from FFmpeg libavformat/rmsipr.c.
// Upstream libavformat/rmsipr.c carries no copyright line (LGPL-2.1-or-later only).
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// `ff_sipr_subpk_size` (`rmsipr.c`), indexed by the SIPR flavor.
pub let realmedia_sipr_subpk_size : FixedArray[Int32] = [29, 19, 37, 20]

///|
/// `sipr_swaps` (`rmsipr.c`).
let realmedia_sipr_swaps : FixedArray[(Int32, Int32)] = [
  (0, 63),
  (1, 22),
  (2, 44),
  (3, 90),
  (5, 81),
  (7, 31),
  (8, 86),
  (9, 58),
  (10, 36),
  (12, 68),
  (13, 39),
  (14, 73),
  (15, 53),
  (16, 69),
  (17, 57),
  (19, 88),
  (20, 34),
  (21, 71),
  (24, 46),
  (25, 94),
  (26, 54),
  (28, 75),
  (29, 50),
  (32, 70),
  (33, 92),
  (35, 74),
  (38, 85),
  (40, 56),
  (42, 87),
  (43, 65),
  (45, 59),
  (48, 79),
  (49, 93),
  (51, 89),
  (55, 95),
  (61, 76),
  (67, 83),
  (77, 80),
]

///|
/// `ff_rm_reorder_sipr_data` (`rmsipr.c`): swap 4-bit nibble blocks of the
/// `sub_packet_h` sub-packets that make up one group.
pub fn realmedia_reorder_sipr(
  buf : Array[Byte],
  h : Int32,
  framesize : Int32,
) -> Unit {
  // nibbles per sub-packet
  let bs = h * framesize * 2 / 96
  for n = 0; n < realmedia_sipr_swaps.length(); n = n + 1 {
    let swap = realmedia_sipr_swaps[n]
    let mut i = bs * swap.0
    let mut o = bs * swap.1
    for _j = 0; _j < bs; _j = _j + 1 {
      let bi = i >> 1
      let bo = o >> 1
      let xi = i & 1
      let xo = o & 1
      let x = (buf[bi].to_int() >> (4 * xi)) & 0xF
      let y = (buf[bo].to_int() >> (4 * xo)) & 0xF
      let keep_o = buf[bo].to_int() & (0xF << (4 * (1 - xo)))
      let keep_i = buf[bi].to_int() & (0xF << (4 * (1 - xi)))
      buf[bo] = ((x << (4 * xo)) | keep_o).to_byte()
      buf[bi] = ((y << (4 * xi)) | keep_i).to_byte()
      i += 1
      o += 1
    }
  }
}
