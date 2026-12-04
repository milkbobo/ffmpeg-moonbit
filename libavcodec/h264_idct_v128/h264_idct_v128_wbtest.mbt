///|
/// Whitebox tests for the SIMD (`@v128`) H.264 inverse-transform add
/// kernels (`h264_idct_v128.mbt`).
///
/// The `hr_*` functions are verbatim transcriptions of the scalar port
/// (`libavcodec/h264_idct.mbt`) — the parent package's privates are
/// not visible from a subpackage, so the reference is carried here and
/// the SIMD kernels must match it (dst region, coefficient clearing
/// and all) on every input.

///|
fn hr_u(x : Int32) -> UInt32 {
  x.reinterpret_as_uint()
}

///|
fn hr_s(x : UInt32) -> Int32 {
  x.reinterpret_as_int()
}

///|
fn hr_store(value : Int32, bit_depth : Int32) -> Int32 {
  if bit_depth == 8 {
    value << 16 >> 16
  } else {
    value
  }
}

///|
fn hr_storeu(value : UInt32, bit_depth : Int32) -> Int32 {
  hr_store(value.reinterpret_as_int(), bit_depth)
}

///|
fn hr_clip8(x : Int32, bit_depth : Int32) -> Int32 {
  if x < 0 {
    0
  } else if x > (1 << bit_depth) - 1 {
    (1 << bit_depth) - 1
  } else {
    x
  }
}

///|
/// Verbatim `h264_idct_add`. */
fn hr_idct_add(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth : Int32,
) -> Unit {
  block[bo] = hr_store(block[bo] + 32, bit_depth)
  for i = 0; i < 4; i = i + 1 {
    let b = bo + i
    let z0 = hr_u(block[b]) + hr_u(block[b + 8])
    let z1 = hr_u(block[b]) - hr_u(block[b + 8])
    let z2 = hr_u(block[b + 4] >> 1) - hr_u(block[b + 12])
    let z3 = hr_u(block[b + 4]) + hr_u(block[b + 12] >> 1)
    block[b] = hr_storeu(z0 + z3, bit_depth)
    block[b + 4] = hr_storeu(z1 + z2, bit_depth)
    block[b + 8] = hr_storeu(z1 - z2, bit_depth)
    block[b + 12] = hr_storeu(z0 - z3, bit_depth)
  }
  for i = 0; i < 4; i = i + 1 {
    let b = bo + 4 * i
    let z0 = hr_u(block[b]) + hr_u(block[b + 2])
    let z1 = hr_u(block[b]) - hr_u(block[b + 2])
    let z2 = hr_u(block[b + 1] >> 1) - hr_u(block[b + 3])
    let z3 = hr_u(block[b + 1]) + hr_u(block[b + 3] >> 1)
    let p = dst_off + i
    dst[p] = hr_clip8(dst[p] + (hr_s(z0 + z3) >> 6), bit_depth)
    dst[p + stride] = hr_clip8(
      dst[p + stride] + (hr_s(z1 + z2) >> 6),
      bit_depth,
    )
    dst[p + 2 * stride] = hr_clip8(
      dst[p + 2 * stride] + (hr_s(z1 - z2) >> 6),
      bit_depth,
    )
    dst[p + 3 * stride] = hr_clip8(
      dst[p + 3 * stride] + (hr_s(z0 - z3) >> 6),
      bit_depth,
    )
  }
  for i = 0; i < 16; i = i + 1 {
    block[bo + i] = 0
  }
}

///|
/// Verbatim `h264_idct_dc_add`. */
fn hr_idct_dc_add(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth : Int32,
) -> Unit {
  let dc = (block[bo] + 32) >> 6
  block[bo] = 0
  for j = 0; j < 4; j = j + 1 {
    for i = 0; i < 4; i = i + 1 {
      let p = dst_off + j * stride + i
      dst[p] = hr_clip8(dst[p] + dc, bit_depth)
    }
  }
}

///|
/// Verbatim `h264_idct8_dc_add`. */
fn hr_idct8_dc_add(
  dst : Array[Int32],
  dst_off : Int32,
  stride : Int32,
  block : Array[Int32],
  bo : Int32,
  bit_depth : Int32,
) -> Unit {
  let dc = (block[bo] + 32) >> 6
  block[bo] = 0
  for j = 0; j < 8; j = j + 1 {
    for i = 0; i < 8; i = i + 1 {
      let p = dst_off + j * stride + i
      dst[p] = hr_clip8(dst[p] + dc, bit_depth)
    }
  }
}

///|
/// Deterministic int16-domain coefficient generator (LCG). */
fn h4_gen_i16(seed : UInt32, n : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1103515245U + 12345U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() << 16 >> 16
  }
  a
}

///|
/// Deterministic pixel-plane generator (LCG). */
fn h4_gen_px(seed : UInt32, n : Int32, max : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1103515245U + 12345U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() % (max + 1)
  }
  a
}

///|
test "h264 idct v128: FFmpeg h264_idct golden vectors" {
  // Generated independently from FFmpeg 9.0.3 libavcodec_ref.a
  // (`ff_h264_idct_add_{8,10}_c`, `ff_h264_idct8_add_{8,10}_c`,
  // `ff_h264_luma_dc_dequant_idct_{8,16}_c`) via `.scratch/h264_idct_golden.c`.
  let sparse : Array[Int32] = Array::make(16, 0)
  sparse[0] = 1024
  sparse[1] = -257
  sparse[9] = 511
  sparse[2] = -33
  sparse[11] = 7
  sparse[4] = -4096
  sparse[13] = 2047
  sparse[15] = -1
  let ramp : Array[Int32] = Array::make(16, 0)
  ramp[0] = 32767
  ramp[1] = -32768
  ramp[2] = 16384
  ramp[3] = -8192
  ramp[4] = 4096
  ramp[5] = -2048
  ramp[6] = 1024
  ramp[7] = -512
  let cases4 : Array[(Array[Int32], Int32, Array[Int32])] = [
    (
      sparse,
      8,
      [
        65, 70, 235, 255, 170, 208, 85, 137, 9, 109, 178, 255, 111, 245, 255, 126,
      ],
    ),
    (
      sparse,
      10,
      [
        833, 838, 1003, 1023, 170, 208, 341, 393, 521, 621, 690, 776, 879, 1013,
        1023, 126,
      ],
    ),
    (
      ramp,
      8,
      [255, 255, 255, 255, 0, 0, 134, 151, 0, 0, 255, 255, 0, 0, 255, 255],
    ),
  ]
  for item in cases4 {
    let (input, bd, golden) = item
    let max = (1 << bd) - 1
    let got = Array::makei(100, i => (i * 37 + 11) & max)
    let expected = Array::makei(100, i => (i * 37 + 11) & max)
    let block = input.copy()
    for y in 0..<4 {
      for x in 0..<4 {
        expected[(y + 2) * 10 + x + 3] = golden[y * 4 + x]
      }
    }
    h264_idct_add_v128(got, 23, 10, block, 0, bit_depth=bd)
    assert_eq(got, expected)
    assert_eq(block, Array::make(16, 0))
  }

  // 8x8 idct8_add (8-bit and 10-bit)
  let seed_vals : Array[Int32] = [
    1500, -900, 420, -310, 777, -1234, 88, -55, 2047, -1024,
  ]
  let seed_pos : Array[Int32] = [0, 1, 7, 8, 9, 17, 29, 36, 51, 63]
  let b8 : Array[Int32] = Array::make(64, 0)
  let b10 : Array[Int32] = Array::make(64, 0)
  for i in 0..<10 {
    b8[seed_pos[i]] = seed_vals[i]
    b10[seed_pos[i]] = seed_vals[i] * 4
  }
  let cases8 : Array[(Array[Int32], Int32, Array[Int32])] = [
    (
      b8,
      8,
      [
        152, 139, 255, 251, 254, 86, 0, 61, 21, 66, 116, 138, 192, 151, 201, 189,
        165, 255, 197, 105, 71, 73, 141, 113, 75, 116, 150, 152, 255, 183, 255, 1,
        255, 255, 53, 109, 71, 209, 156, 255, 171, 101, 255, 160, 255, 59, 54, 146,
        59, 71, 84, 127, 138, 237, 250, 255, 181, 255, 202, 255, 73, 50, 212, 195,
      ],
    ),
    (
      b10,
      10,
      [
        962, 823, 1023, 1023, 1021, 264, 0, 0, 244, 336, 450, 452, 582, 330, 443,
        308, 626, 1023, 580, 1023, 927, 847, 1023, 833, 72, 147, 198, 120, 448, 67,
        444, 189, 609, 615, 641, 778, 537, 1004, 705, 1014, 1023, 725, 1023, 788,
        1023, 210, 104, 384, 450, 412, 376, 460, 417, 728, 692, 908, 742, 963, 655,
        825, 989, 808, 1023, 1023,
      ],
    ),
  ]
  for item in cases8 {
    let (input, bd, golden) = item
    let max = (1 << bd) - 1
    let got = Array::makei(14 * 14, i => (i * 29 + 7) & max)
    let expected = Array::makei(14 * 14, i => (i * 29 + 7) & max)
    let block = input.copy()
    for y in 0..<8 {
      for x in 0..<8 {
        expected[(y + 2) * 14 + x + 3] = golden[y * 8 + x]
      }
    }
    h264_idct8_add_v128(got, 2 * 14 + 3, 14, block, 0, bit_depth=bd)
    assert_eq(got, expected)
    assert_eq(block, Array::make(64, 0))
  }

  // 4x4 luma DC Hadamard dequant + IDCT (8-bit and 10-bit)
  let dc_in8 : Array[Int32] = [
    100, -45, 22, -13, 60, -8, 17, -90, 5, 31, -19, 44, -7, 12, -3, 28,
  ]
  let dc_in10 : Array[Int32] = Array::makei(16, i => dc_in8[i] * 3)
  let dc_gold8 : Array[Int32] = [
    21, -7, 25, 28, 8, 18, -17, -7, 19, 3, 34, 77, 19, 27, 7, -5,
  ]
  let dc_gold10 : Array[Int32] = [
    63, -22, 76, 84, 25, 54, -52, -22, 56, 10, 101, 232, 58, 82, 21, -16,
  ]
  let dc_out8 : Array[Int32] = Array::make(256, 0)
  h264_luma_dc_dequant_idct_v128(dc_out8, 0, dc_in8, 0, 40, bit_depth=8)
  for i in 0..<16 {
    assert_eq(dc_out8[i * 16], dc_gold8[i])
  }
  let dc_out10 : Array[Int32] = Array::make(256, 0)
  h264_luma_dc_dequant_idct_v128(dc_out10, 0, dc_in10, 0, 40, bit_depth=10)
  for i in 0..<16 {
    assert_eq(dc_out10[i * 16], dc_gold10[i])
  }
}

///|
test "h264 idct v128: idct_add equality across depths and strides" {
  let stride : Int32 = 37
  let plane_n = 37 * 24
  for bit_depth in [8, 10] {
    for k = 0; k < 60; k = k + 1 {
      let px = 1 << bit_depth
      let d1 = h4_gen_px(0x9E3779B9U + k.reinterpret_as_uint(), plane_n, px - 1)
      let d2 = Array::make(plane_n, 0)
      for i = 0; i < plane_n; i = i + 1 {
        d2[i] = d1[i]
      }
      let b1 = h4_gen_i16(0xDEADBEEFU + k.reinterpret_as_uint() * 7U, 16)
      let b2 = Array::make(16, 0)
      for i = 0; i < 16; i = i + 1 {
        b2[i] = b1[i]
      }
      let off = 3 * stride + 5
      hr_idct_add(d1, off, stride, b1, 0, bit_depth)
      h264_idct_add_v128(d2, off, stride, b2, 0, bit_depth~)
      for i = 0; i < plane_n; i = i + 1 {
        assert_eq(d2[i], d1[i])
      }
      for i = 0; i < 16; i = i + 1 {
        assert_eq(b2[i], b1[i])
      }
    }
  }
}

///|
test "h264 idct v128: dc adds, extremes and coefficient boundaries" {
  let stride : Int32 = 16
  let plane_n = 16 * 16
  // dc_add / idct8_dc_add equality incl. clamping both sides
  let dcs : Array[Int32] = [0, 32, 32 * 63, -32, -4096, 32767, -32768]
  for dc in dcs {
    let d1 = h4_gen_px(0xA5A5A5A5U, plane_n, 255)
    let d2 = Array::make(plane_n, 0)
    for i = 0; i < plane_n; i = i + 1 {
      d2[i] = d1[i]
    }
    let b1 = [dc, 0, 0, 0]
    let b2 = [dc, 0, 0, 0]
    hr_idct_dc_add(d1, 4 * stride + 4, stride, b1, 0, 8)
    h264_idct_dc_add_v128(d2, 4 * stride + 4, stride, b2, 0, bit_depth=8)
    for i = 0; i < plane_n; i = i + 1 {
      assert_eq(d2[i], d1[i])
    }
    assert_eq(b2[0], b1[0])
    let b3 = [dc]
    let b4 = [dc]
    hr_idct8_dc_add(d1, 4 * stride + 4, stride, b3, 0, 8)
    h264_idct8_dc_add_v128(d2, 4 * stride + 4, stride, b4, 0, bit_depth=8)
    for i = 0; i < plane_n; i = i + 1 {
      assert_eq(d2[i], d1[i])
    }
  }
  // extreme 4x4 coefficients (int16 corners) through the full transform
  let corners : Array[Int32] = [32767, -32768, 0]
  for c in corners {
    for k = 0; k < 8; k = k + 1 {
      let b1 = h4_gen_i16(0x12345678U + k.reinterpret_as_uint(), 16)
      for j = 0; j < 16; j = j + 1 {
        if (j + k) % 3 == 0 {
          b1[j] = c
        }
      }
      let b2 = Array::make(16, 0)
      for i = 0; i < 16; i = i + 1 {
        b2[i] = b1[i]
      }
      let d1 = h4_gen_px(0x5A5A5A5AU + k.reinterpret_as_uint(), plane_n, 255)
      let d2 = Array::make(plane_n, 0)
      for i = 0; i < plane_n; i = i + 1 {
        d2[i] = d1[i]
      }
      hr_idct_add(d1, 17, stride, b1, 0, 8)
      h264_idct_add_v128(d2, 17, stride, b2, 0, bit_depth=8)
      for i = 0; i < plane_n; i = i + 1 {
        assert_eq(d2[i], d1[i])
      }
    }
  }
  // zero coefficients leave the plane untouched
  let z1 = h4_gen_px(0xC0FFEE01U, plane_n, 255)
  let z2 = Array::make(plane_n, 0)
  for i = 0; i < plane_n; i = i + 1 {
    z2[i] = z1[i]
  }
  let bz1 = Array::make(16, 0)
  let bz2 = Array::make(16, 0)
  hr_idct_add(z1, 17, stride, bz1, 0, 8)
  h264_idct_add_v128(z2, 17, stride, bz2, 0, bit_depth=8)
  for i = 0; i < plane_n; i = i + 1 {
    assert_eq(z2[i], z1[i])
  }
}

///|
test "h264 idct v128: idct8_add and luma_dc_dequant_idct bit-exact across bit depths" {
  let stride : Int32 = 16
  let plane_n = 16 * 16
  for bd in [8, 10, 12] {
    let mx = (1 << bd) - 1
    for k = 0; k < 4; k = k + 1 {
      let seed = 0x88442200U +
        bd.reinterpret_as_uint() * 31U +
        k.reinterpret_as_uint()
      let b1 = h4_gen_i16(seed, 64)
      let b2 = Array::makei(64, i => b1[i])
      let d1 = h4_gen_px(seed + 99U, plane_n, mx)
      let d2 = Array::makei(plane_n, i => d1[i])
      let off = 3 * stride + 5
      // Reference h264_idct8_add
      b1[0] = h264v_store(b1[0] + 32, bd)
      for i = 0; i < 8; i = i + 1 {
        let a0 = b1[i].reinterpret_as_uint() + b1[i + 32].reinterpret_as_uint()
        let a2 = b1[i].reinterpret_as_uint() - b1[i + 32].reinterpret_as_uint()
        let a4 = (b1[i + 16] >> 1).reinterpret_as_uint() -
          b1[i + 48].reinterpret_as_uint()
        let a6 = (b1[i + 48] >> 1).reinterpret_as_uint() +
          b1[i + 16].reinterpret_as_uint()
        let b0 = a0 + a6
        let b2c = a2 + a4
        let b4 = a2 - a4
        let b6 = a0 - a6
        let a1 = (0U -
        b1[i + 24].reinterpret_as_uint() +
        b1[i + 40].reinterpret_as_uint() -
        b1[i + 56].reinterpret_as_uint() -
        (b1[i + 56] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let a3 = (b1[i + 8].reinterpret_as_uint() +
        b1[i + 56].reinterpret_as_uint() -
        b1[i + 24].reinterpret_as_uint() -
        (b1[i + 24] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let a5 = (0U -
        b1[i + 8].reinterpret_as_uint() +
        b1[i + 56].reinterpret_as_uint() +
        b1[i + 40].reinterpret_as_uint() +
        (b1[i + 40] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let a7 = (b1[i + 24].reinterpret_as_uint() +
        b1[i + 40].reinterpret_as_uint() +
        b1[i + 8].reinterpret_as_uint() +
        (b1[i + 8] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let b1c = ((a7 >> 2).reinterpret_as_uint() + a1.reinterpret_as_uint()).reinterpret_as_int()
        let b3 = (a3.reinterpret_as_uint() + (a5 >> 2).reinterpret_as_uint()).reinterpret_as_int()
        let b5 = ((a3 >> 2).reinterpret_as_uint() - a5.reinterpret_as_uint()).reinterpret_as_int()
        let b7 = (a7.reinterpret_as_uint() - (a1 >> 2).reinterpret_as_uint()).reinterpret_as_int()
        b1[i] = h264v_store(
          (b0 + b7.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 56] = h264v_store(
          (b0 - b7.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 8] = h264v_store(
          (b2c + b5.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 48] = h264v_store(
          (b2c - b5.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 16] = h264v_store(
          (b4 + b3.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 40] = h264v_store(
          (b4 - b3.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 24] = h264v_store(
          (b6 + b1c.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
        b1[i + 32] = h264v_store(
          (b6 - b1c.reinterpret_as_uint()).reinterpret_as_int(),
          bd,
        )
      }
      for i = 0; i < 8; i = i + 1 {
        let b = i * 8
        let a0 = b1[b].reinterpret_as_uint() + b1[b + 4].reinterpret_as_uint()
        let a2 = b1[b].reinterpret_as_uint() - b1[b + 4].reinterpret_as_uint()
        let a4 = (b1[b + 2] >> 1).reinterpret_as_uint() -
          b1[b + 6].reinterpret_as_uint()
        let a6 = (b1[b + 6] >> 1).reinterpret_as_uint() +
          b1[b + 2].reinterpret_as_uint()
        let b0 = a0 + a6
        let b2c = a2 + a4
        let b4 = a2 - a4
        let b6 = a0 - a6
        let a1 = (0U -
        b1[b + 3].reinterpret_as_uint() +
        b1[b + 5].reinterpret_as_uint() -
        b1[b + 7].reinterpret_as_uint() -
        (b1[b + 7] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let a3 = (b1[b + 1].reinterpret_as_uint() +
        b1[b + 7].reinterpret_as_uint() -
        b1[b + 3].reinterpret_as_uint() -
        (b1[b + 3] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let a5 = (0U -
        b1[b + 1].reinterpret_as_uint() +
        b1[b + 7].reinterpret_as_uint() +
        b1[b + 5].reinterpret_as_uint() +
        (b1[b + 5] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let a7 = (b1[b + 3].reinterpret_as_uint() +
        b1[b + 5].reinterpret_as_uint() +
        b1[b + 1].reinterpret_as_uint() +
        (b1[b + 1] >> 1).reinterpret_as_uint()).reinterpret_as_int()
        let b1c = ((a7 >> 2).reinterpret_as_uint() + a1.reinterpret_as_uint()).reinterpret_as_int()
        let b3 = (a3.reinterpret_as_uint() + (a5 >> 2).reinterpret_as_uint()).reinterpret_as_int()
        let b5 = ((a3 >> 2).reinterpret_as_uint() - a5.reinterpret_as_uint()).reinterpret_as_int()
        let b7 = (a7.reinterpret_as_uint() - (a1 >> 2).reinterpret_as_uint()).reinterpret_as_int()
        let p = off + i
        d1[p] = h264v_clip(
          d1[p] + ((b0 + b7.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + stride] = h264v_clip(
          d1[p + stride] +
          ((b2c + b5.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + 2 * stride] = h264v_clip(
          d1[p + 2 * stride] +
          ((b4 + b3.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + 3 * stride] = h264v_clip(
          d1[p + 3 * stride] +
          ((b6 + b1c.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + 4 * stride] = h264v_clip(
          d1[p + 4 * stride] +
          ((b6 - b1c.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + 5 * stride] = h264v_clip(
          d1[p + 5 * stride] +
          ((b4 - b3.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + 6 * stride] = h264v_clip(
          d1[p + 6 * stride] +
          ((b2c - b5.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
        d1[p + 7 * stride] = h264v_clip(
          d1[p + 7 * stride] +
          ((b0 - b7.reinterpret_as_uint()).reinterpret_as_int() >> 6),
          mx,
        )
      }
      for i = 0; i < 64; i = i + 1 {
        b1[i] = 0
      }
      h264_idct8_add_v128(d2, off, stride, b2, 0, bit_depth=bd)
      assert_eq(d2, d1)
      assert_eq(b2, b1)

      // luma_dc_dequant_idct
      let inp = h4_gen_i16(seed + 7U, 16)
      let o1 = Array::make(256, 0)
      let o2 = Array::make(256, 0)
      let temp = Array::make(16, 0)
      for i = 0; i < 4; i = i + 1 {
        let z0 = inp[4 * i] + inp[4 * i + 1]
        let z1 = inp[4 * i] - inp[4 * i + 1]
        let z2 = inp[4 * i + 2] - inp[4 * i + 3]
        let z3 = inp[4 * i + 2] + inp[4 * i + 3]
        temp[4 * i] = z0 + z3
        temp[4 * i + 1] = z0 - z3
        temp[4 * i + 2] = z1 - z2
        temp[4 * i + 3] = z1 + z2
      }
      let qmul = 40
      let uq = qmul.reinterpret_as_uint()
      let x_off : Array[Int32] = [0, 32, 128, 160]
      for i = 0; i < 4; i = i + 1 {
        let xo = x_off[i]
        let z0 = temp[i].reinterpret_as_uint() +
          temp[8 + i].reinterpret_as_uint()
        let z1 = temp[i].reinterpret_as_uint() -
          temp[8 + i].reinterpret_as_uint()
        let z2 = temp[4 + i].reinterpret_as_uint() -
          temp[12 + i].reinterpret_as_uint()
        let z3 = temp[4 + i].reinterpret_as_uint() +
          temp[12 + i].reinterpret_as_uint()
        o1[xo] = h264v_store(
          ((z0 + z3) * uq + 128U).reinterpret_as_int() >> 8,
          bd,
        )
        o1[16 + xo] = h264v_store(
          ((z1 + z2) * uq + 128U).reinterpret_as_int() >> 8,
          bd,
        )
        o1[64 + xo] = h264v_store(
          ((z1 - z2) * uq + 128U).reinterpret_as_int() >> 8,
          bd,
        )
        o1[80 + xo] = h264v_store(
          ((z0 - z3) * uq + 128U).reinterpret_as_int() >> 8,
          bd,
        )
      }
      h264_luma_dc_dequant_idct_v128(o2, 0, inp, 0, qmul, bit_depth=bd)
      assert_eq(o2, o1)
    }
  }
}
