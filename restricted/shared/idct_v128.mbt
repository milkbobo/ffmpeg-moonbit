///|
/// SIMD (`@v128`) SIMPLE-C IDCT, on a compact byte-buffer block representation.
/// Moved to the restricted common package on 2026-12-08.
///
/// This is the "representation change" the plain `idct.mbt` port needs before
/// it can be vectorised: `@v128` loads/stores are byte addressed, so an 8x8
/// `int16` block is held as the same 128-byte little-endian layout C uses
/// (`int16_t block[64]`), which lets `v128_load`/`v128_store` read whole rows
/// as `i16x8` lanes.
///
/// Structure (mirrors FFmpeg's `libavcodec/x86/simple_idct.asm` approach):
///   1. load the 8 rows (`i16x8` each);
///   2. transpose -> 8 column vectors whose lanes are the rows;
///   3. row pass: lane-wise butterfly across the 8 element vectors
///      (`i32x4` accumulate, `pmaddwd`-free but the same arithmetic);
///   4. transpose back -> row-major, then the column pass is lane-wise over
///      rows with lanes = columns (no third transpose needed);
///   5. narrow `i32x4 -> i16x8` and store.
/// Copyright (C) 2009 Dylan Yudaken
/// Copyright (c) 2001 Fabrice Bellard
/// Copyright DCT test (c) 2001 Fabrice Bellard
/// Copyright (c) 2001, 2002 Michael Niedermayer <michaelni@gmx.at>
///
/// The 8x8 `int16` transpose is the classic three-stage unpack (16 -> 32 -> 64
/// bit granularity) expressed with `i8x16_shuffle`; only six distinct index
/// vectors are needed.
///
/// Deviation (documented in README): the scalar port's per-row DC-only
/// shortcut in `idctRowCondDC` is *not* reproduced, exactly as the x86 asm
/// variants do; correctness is therefore asserted against the double-precision
/// reference `dctref.c` with the `libavcodec/tests/dct.c` tolerances.
///
/// Gated to `native`/`wasm`. Only the 8-bit variant is vectorised here; the
/// 10/12-bit and `int32` variants remain scalar.

///|
/// Convert a row-major `int16` block (`Array[Int]`) into the 128-byte
/// little-endian buffer used by the SIMD paths.
pub fn idct_block_to_bytes(block : Array[Int32]) -> FixedArray[Byte] {
  let buf : FixedArray[Byte] = FixedArray::make(128, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    buf[2 * i] = (block[i] & 0xFF).to_byte()
    buf[2 * i + 1] = ((block[i] >> 8) & 0xFF).to_byte()
  }
  buf
}

///|
/// Convert the 128-byte little-endian buffer back into a row-major block. */
pub fn idct_bytes_to_block(buf : FixedArray[Byte]) -> Array[Int32] {
  let out : Array[Int32] = Array::make(64, 0)
  for i = 0; i < 64; i = i + 1 {
    let u = buf[2 * i].to_uint() | (buf[2 * i + 1].to_uint() << 8)
    out[i] = u.reinterpret_as_int() << 16 >> 16
  }
  out
}

///|
/// Apply one `i8x16_shuffle` from a 16-entry index vector. */
#cfg(any(target="native", target="wasm"))
fn idct_sh(a : V128, b : V128, idx : Array[Int32]) -> V128 {
  @simd.i8x16_shuffle(
    a,
    b,
    idx[0],
    idx[1],
    idx[2],
    idx[3],
    idx[4],
    idx[5],
    idx[6],
    idx[7],
    idx[8],
    idx[9],
    idx[10],
    idx[11],
    idx[12],
    idx[13],
    idx[14],
    idx[15],
  )
}

///|
/// 8x8 `int16` transpose: 8 row vectors in, 8 column vectors out.
/// Three unpack stages at 16/32/64-bit granularity.
#cfg(any(target="native", target="wasm"))
pub fn idct_transpose(rows : Array[V128]) -> Array[V128] {
  let s1lo = [0, 1, 16, 17, 2, 3, 18, 19, 4, 5, 20, 21, 6, 7, 22, 23]
  let s1hi = [8, 9, 24, 25, 10, 11, 26, 27, 12, 13, 28, 29, 14, 15, 30, 31]
  let s2lo = [0, 1, 2, 3, 16, 17, 18, 19, 4, 5, 6, 7, 20, 21, 22, 23]
  let s2hi = [8, 9, 10, 11, 24, 25, 26, 27, 12, 13, 14, 15, 28, 29, 30, 31]
  let s3lo = [0, 1, 2, 3, 4, 5, 6, 7, 16, 17, 18, 19, 20, 21, 22, 23]
  let s3hi = [8, 9, 10, 11, 12, 13, 14, 15, 24, 25, 26, 27, 28, 29, 30, 31]
  let t0 = idct_sh(rows[0], rows[1], s1lo)
  let t1 = idct_sh(rows[0], rows[1], s1hi)
  let t2 = idct_sh(rows[2], rows[3], s1lo)
  let t3 = idct_sh(rows[2], rows[3], s1hi)
  let t4 = idct_sh(rows[4], rows[5], s1lo)
  let t5 = idct_sh(rows[4], rows[5], s1hi)
  let t6 = idct_sh(rows[6], rows[7], s1lo)
  let t7 = idct_sh(rows[6], rows[7], s1hi)
  let u0 = idct_sh(t0, t2, s2lo)
  let u1 = idct_sh(t0, t2, s2hi)
  let u2 = idct_sh(t1, t3, s2lo)
  let u3 = idct_sh(t1, t3, s2hi)
  let u4 = idct_sh(t4, t6, s2lo)
  let u5 = idct_sh(t4, t6, s2hi)
  let u6 = idct_sh(t5, t7, s2lo)
  let u7 = idct_sh(t5, t7, s2hi)
  [
    idct_sh(u0, u4, s3lo),
    idct_sh(u0, u4, s3hi),
    idct_sh(u1, u5, s3lo),
    idct_sh(u1, u5, s3hi),
    idct_sh(u2, u6, s3lo),
    idct_sh(u2, u6, s3hi),
    idct_sh(u3, u7, s3lo),
    idct_sh(u3, u7, s3hi),
  ]
}

///|
/// Emulate a C store into `int16_t`: keep the low 16 bits and sign-extend,
/// i.e. *truncate* rather than saturate (the scalar port stores `(int)...` back
/// into the `int16_t` block, so out-of-range intermediates wrap).
#cfg(any(target="native", target="wasm"))
fn idct_i16(x : V128) -> V128 {
  @simd.i32x4_shr_s(@simd.i32x4_shl(x, 16), 16)
}

///|
/// Multiply an `i32x4` vector by the constant `c` (32-bit wrapping). */
#cfg(any(target="native", target="wasm"))
fn idct_mul(c : Int32, v : V128) -> V128 {
  @simd.i32x4_mul(@simd.i32x4_splat(c.reinterpret_as_uint()), v)
}

///|
/// Horizontal lane-wise 1-D butterfly over 8 `i16x8` element vectors. */
#cfg(any(target="native", target="wasm"))
fn idct_1d(v : Array[V128], cfg : SimpleIdct, is_col : Bool) -> Array[V128] {
  let shift = if is_col { cfg.col_shift } else { cfg.row_shift }
  // low/high halves: four lanes per group (rows 0..3 / 4..7)
  let g0 : Array[V128] = []
  let g1 : Array[V128] = []
  for k = 0; k < 8; k = k + 1 {
    g0.push(@simd.i32x4_extend_low_i16x8_s(v[k]))
    g1.push(@simd.i32x4_extend_high_i16x8_s(v[k]))
  }
  let res : Array[V128] = []
  for grp = 0; grp < 2; grp = grp + 1 {
    let x = if grp == 0 { g0 } else { g1 }
    // a0 initial: row pass adds the rounding constant after *W4, the column
    // pass adds (1<<(COL_SHIFT-1))/W4 to the input before *W4 (see simple_idct.c).
    let mut a0 = if is_col {
      idct_mul(
        cfg.w4,
        @simd.i32x4_add(
          x[0],
          @simd.i32x4_splat(((1 << (shift - 1)) / cfg.w4).reinterpret_as_uint()),
        ),
      )
    } else {
      @simd.i32x4_add(
        idct_mul(cfg.w4, x[0]),
        @simd.i32x4_splat((1 << (shift - 1)).reinterpret_as_uint()),
      )
    }
    let mut a1 = a0
    let mut a2 = a0
    let mut a3 = a0
    a0 = @simd.i32x4_add(a0, idct_mul(cfg.w2, x[2]))
    a1 = @simd.i32x4_add(a1, idct_mul(cfg.w6, x[2]))
    a2 = @simd.i32x4_add(a2, idct_mul(0 - cfg.w6, x[2]))
    a3 = @simd.i32x4_add(a3, idct_mul(0 - cfg.w2, x[2]))
    let mut b0 = @simd.i32x4_add(idct_mul(cfg.w1, x[1]), idct_mul(cfg.w3, x[3]))
    let mut b1 = @simd.i32x4_add(
      idct_mul(cfg.w3, x[1]),
      idct_mul(0 - cfg.w7, x[3]),
    )
    let mut b2 = @simd.i32x4_add(
      idct_mul(cfg.w5, x[1]),
      idct_mul(0 - cfg.w1, x[3]),
    )
    let mut b3 = @simd.i32x4_add(
      idct_mul(cfg.w7, x[1]),
      idct_mul(0 - cfg.w5, x[3]),
    )
    a0 = @simd.i32x4_add(
      a0,
      @simd.i32x4_add(idct_mul(cfg.w4, x[4]), idct_mul(cfg.w6, x[6])),
    )
    a1 = @simd.i32x4_add(
      a1,
      @simd.i32x4_sub(idct_mul(0 - cfg.w4, x[4]), idct_mul(cfg.w2, x[6])),
    )
    a2 = @simd.i32x4_add(
      a2,
      @simd.i32x4_add(idct_mul(0 - cfg.w4, x[4]), idct_mul(cfg.w2, x[6])),
    )
    a3 = @simd.i32x4_add(
      a3,
      @simd.i32x4_sub(idct_mul(cfg.w4, x[4]), idct_mul(cfg.w6, x[6])),
    )
    b0 = @simd.i32x4_add(
      b0,
      @simd.i32x4_add(idct_mul(cfg.w5, x[5]), idct_mul(cfg.w7, x[7])),
    )
    b1 = @simd.i32x4_add(
      b1,
      @simd.i32x4_sub(idct_mul(0 - cfg.w1, x[5]), idct_mul(cfg.w5, x[7])),
    )
    b2 = @simd.i32x4_add(
      b2,
      @simd.i32x4_add(idct_mul(cfg.w7, x[5]), idct_mul(cfg.w3, x[7])),
    )
    b3 = @simd.i32x4_add(
      b3,
      @simd.i32x4_add(idct_mul(cfg.w3, x[5]), idct_mul(0 - cfg.w1, x[7])),
    )
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_add(a0, b0), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_add(a1, b1), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_add(a2, b2), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_add(a3, b3), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_sub(a3, b3), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_sub(a2, b2), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_sub(a1, b1), shift)))
    res.push(idct_i16(@simd.i32x4_shr_s(@simd.i32x4_sub(a0, b0), shift)))
  }
  // combine the two 4-lane groups into one 8-lane vector per output element
  let out : Array[V128] = []
  for k = 0; k < 8; k = k + 1 {
    out.push(@simd.i16x8_narrow_i32x4_s(res[k], res[8 + k]))
  }
  out
}

///|
/// Run the full 8x8 SIMD transform and return the 8 result rows (`i16x8`). */
#cfg(any(target="native", target="wasm"))
fn idct_rows_v128(buf : FixedArray[Byte], cfg : SimpleIdct) -> Array[V128] {
  let rows : Array[V128] = []
  for r = 0; r < 8; r = r + 1 {
    rows.push(@simd.v128_load(buf, r * 16))
  }
  // row pass: transpose so lanes are rows, butterfly, transpose back
  let after_row = idct_transpose(idct_1d(idct_transpose(rows), cfg, false))
  // column pass: lanes are columns already
  idct_1d(after_row, cfg, true)
}

///|
/// `simple_idct` (in place) on the compact byte buffer. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_v128(buf : FixedArray[Byte]) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_8bit)
  for r = 0; r < 8; r = r + 1 {
    @simd.v128_store(buf, r * 16, out[r])
  }
}

///|
/// Store the low 8 bytes of `v` (a saturated row) at `dest[off..off+8)`. */
#cfg(any(target="native", target="wasm"))
fn idct_store8(dest : FixedArray[Byte], off : Int32, v : V128) -> Unit {
  let scratch : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  @simd.v128_store(scratch, 0, v)
  for j = 0; j < 8; j = j + 1 {
    dest[off + j] = scratch[j]
  }
}

///|
/// `ff_simple_idct_put_int16_8bit` on a byte pixel plane of the given stride. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_put_v128(
  dest : FixedArray[Byte],
  stride : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_8bit)
  for r = 0; r < 8; r = r + 1 {
    idct_store8(dest, r * stride, @simd.i8x16_narrow_i16x8_u(out[r], out[r]))
  }
}

///|
/// `ff_simple_idct_add_int16_8bit` on a byte pixel plane of the given stride. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_add_v128(
  dest : FixedArray[Byte],
  stride : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_8bit)
  for r = 0; r < 8; r = r + 1 {
    // load the current 8 destination bytes through a scratch (no OOB read)
    let scratch : FixedArray[Byte] = FixedArray::make(16, b'\x00')
    for j = 0; j < 8; j = j + 1 {
      scratch[j] = dest[r * stride + j]
    }
    let d = @simd.i16x8_extend_low_i8x16_u(@simd.v128_load(scratch, 0))
    let sum = @simd.i8x16_narrow_i16x8_u(
      @simd.i16x8_add(d, out[r]),
      @simd.i16x8_add(d, out[r]),
    )
    idct_store8(dest, r * stride, sum)
  }
}

// ---------------------------------------------------------------------------
// 10-bit / 12-bit (`pixel = uint16_t`) variants
// ---------------------------------------------------------------------------

///|
/// Clamp an `i16x8` row to `[0, max_val]` (`av_clip_uintp2`) and store it as
/// 16 little-endian bytes (8 `uint16` pixels).
#cfg(any(target="native", target="wasm"))
fn idct_store16_clamped(
  dest : FixedArray[Byte],
  off : Int32,
  v : V128,
  max_val : Int32,
) -> Unit {
  let hi = @simd.i16x8_splat(max_val.to_uint16())
  let zero = @simd.i16x8_splat(0)
  @simd.v128_store(dest, off, @simd.i16x8_max_s(@simd.i16x8_min_s(v, hi), zero))
}

///|
/// `ff_simple_idct_int16_10bit` (in place) on the compact byte buffer. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_v128_10bit(buf : FixedArray[Byte]) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_10bit)
  for r = 0; r < 8; r = r + 1 {
    @simd.v128_store(buf, r * 16, out[r])
  }
}

///|
/// `ff_simple_idct_int16_12bit` (in place) on the compact byte buffer. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_v128_12bit(buf : FixedArray[Byte]) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_12bit)
  for r = 0; r < 8; r = r + 1 {
    @simd.v128_store(buf, r * 16, out[r])
  }
}

///|
/// `ff_simple_idct_put_int16_10bit` writing 16-bit pixels; `stride_bytes` is
/// the row stride in bytes (8 pixels = 16 bytes per row).
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_put_v128_10bit(
  dest : FixedArray[Byte],
  stride_bytes : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_10bit)
  for r = 0; r < 8; r = r + 1 {
    idct_store16_clamped(dest, r * stride_bytes, out[r], 1023)
  }
}

///|
/// `ff_simple_idct_put_int16_12bit` writing 16-bit pixels. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_put_v128_12bit(
  dest : FixedArray[Byte],
  stride_bytes : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_12bit)
  for r = 0; r < 8; r = r + 1 {
    idct_store16_clamped(dest, r * stride_bytes, out[r], 4095)
  }
}

///|
/// `ff_simple_idct_add_int16_10bit` writing 16-bit pixels. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_add_v128_10bit(
  dest : FixedArray[Byte],
  stride_bytes : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_10bit)
  for r = 0; r < 8; r = r + 1 {
    let off = r * stride_bytes
    let cur = @simd.v128_load(dest, off)
    idct_store16_clamped(dest, off, @simd.i16x8_add(cur, out[r]), 1023)
  }
}

///|
/// `ff_simple_idct_add_int16_12bit` writing 16-bit pixels. */
#cfg(any(target="native", target="wasm"))
pub fn ff_simple_idct_add_v128_12bit(
  dest : FixedArray[Byte],
  stride_bytes : Int32,
  buf : FixedArray[Byte],
) -> Unit {
  let out = idct_rows_v128(buf, idct_int16_12bit)
  for r = 0; r < 8; r = r + 1 {
    let off = r * stride_bytes
    let cur = @simd.v128_load(dest, off)
    idct_store16_clamped(dest, off, @simd.i16x8_add(cur, out[r]), 4095)
  }
}

///|
/// Separable 8x8 FDCT + quantization for `mjpeg_encode.mbt` (against
/// `libavcodec/x86/fdct.c`). Uses `f64x2` paired products while preserving the
/// exact scalar left-to-right summation order for bit-exact output.
#cfg(any(target="native", target="wasm"))
pub fn jpeg_fdct_1d_row_v128(
  samples : FixedArray[Double],
  basis : FixedArray[Double],
  row : FixedArray[Double],
  row_off : Int32,
) -> Unit {
  let s01 = @simd.f64x2_const(samples[0], samples[1])
  let s23 = @simd.f64x2_const(samples[2], samples[3])
  let s45 = @simd.f64x2_const(samples[4], samples[5])
  let s67 = @simd.f64x2_const(samples[6], samples[7])
  for u in 0..<8 {
    let b = u * 8
    let p01 = @simd.f64x2_mul(s01, @simd.f64x2_const(basis[b], basis[b + 1]))
    let p23 = @simd.f64x2_mul(
      s23,
      @simd.f64x2_const(basis[b + 2], basis[b + 3]),
    )
    let p45 = @simd.f64x2_mul(
      s45,
      @simd.f64x2_const(basis[b + 4], basis[b + 5]),
    )
    let p67 = @simd.f64x2_mul(
      s67,
      @simd.f64x2_const(basis[b + 6], basis[b + 7]),
    )
    let mut sum = 0.0
    sum += @simd.f64x2_extract_lane(p01, 0)
    sum += @simd.f64x2_extract_lane(p01, 1)
    sum += @simd.f64x2_extract_lane(p23, 0)
    sum += @simd.f64x2_extract_lane(p23, 1)
    sum += @simd.f64x2_extract_lane(p45, 0)
    sum += @simd.f64x2_extract_lane(p45, 1)
    sum += @simd.f64x2_extract_lane(p67, 0)
    sum += @simd.f64x2_extract_lane(p67, 1)
    row[row_off + u] = sum
  }
}

///|
/// Column pass + quantization of the 8x8 MJPEG FDCT block in `f64x2`.
#cfg(any(target="native", target="wasm"))
pub fn jpeg_fdct_col_quant_v128(
  row : FixedArray[Double],
  basis : FixedArray[Double],
  quant : FixedArray[Int32],
  levels : FixedArray[Int32],
) -> Unit {
  for v in 0..<8 {
    let b = v * 8
    let b01 = @simd.f64x2_const(basis[b], basis[b + 1])
    let b23 = @simd.f64x2_const(basis[b + 2], basis[b + 3])
    let b45 = @simd.f64x2_const(basis[b + 4], basis[b + 5])
    let b67 = @simd.f64x2_const(basis[b + 6], basis[b + 7])
    for u in 0..<8 {
      let p01 = @simd.f64x2_mul(@simd.f64x2_const(row[u], row[8 + u]), b01)
      let p23 = @simd.f64x2_mul(
        @simd.f64x2_const(row[16 + u], row[24 + u]),
        b23,
      )
      let p45 = @simd.f64x2_mul(
        @simd.f64x2_const(row[32 + u], row[40 + u]),
        b45,
      )
      let p67 = @simd.f64x2_mul(
        @simd.f64x2_const(row[48 + u], row[56 + u]),
        b67,
      )
      let mut sum = 0.0
      sum += @simd.f64x2_extract_lane(p01, 0)
      sum += @simd.f64x2_extract_lane(p01, 1)
      sum += @simd.f64x2_extract_lane(p23, 0)
      sum += @simd.f64x2_extract_lane(p23, 1)
      sum += @simd.f64x2_extract_lane(p45, 0)
      sum += @simd.f64x2_extract_lane(p45, 1)
      sum += @simd.f64x2_extract_lane(p67, 0)
      sum += @simd.f64x2_extract_lane(p67, 1)
      let index = v * 8 + u
      let scaled = sum / quant[index].to_double()
      levels[index] = (if scaled < 0.0 {
          (scaled - 0.5).to_int()
        } else {
          (scaled + 0.5).to_int()
        })
        .max(-1023)
        .min(1023)
    }
  }
}

///|
/// Exact 1-D column butterfly returning 16 `i32x4` vectors:
/// `res[r]` is row `r` lanes 0..3, `res[8 + r]` is row `r` lanes 4..7,
/// preserving full 32-bit signed outputs before clamping or `i16` narrowing.
#cfg(any(target="native", target="wasm"))
fn idct_1d_col_i32x4(v : Array[V128], cfg : SimpleIdct) -> Array[V128] {
  let shift = cfg.col_shift
  let g0 : Array[V128] = []
  let g1 : Array[V128] = []
  for k = 0; k < 8; k = k + 1 {
    g0.push(@simd.i32x4_extend_low_i16x8_s(v[k]))
    g1.push(@simd.i32x4_extend_high_i16x8_s(v[k]))
  }
  let res : Array[V128] = []
  let col_rnd = @simd.i32x4_splat(
    ((1 << (shift - 1)) / cfg.w4).reinterpret_as_uint(),
  )
  for grp = 0; grp < 2; grp = grp + 1 {
    let x = if grp == 0 { g0 } else { g1 }
    let mut a0 = idct_mul(cfg.w4, @simd.i32x4_add(x[0], col_rnd))
    let mut a1 = a0
    let mut a2 = a0
    let mut a3 = a0
    a0 = @simd.i32x4_add(a0, idct_mul(cfg.w2, x[2]))
    a1 = @simd.i32x4_add(a1, idct_mul(cfg.w6, x[2]))
    a2 = @simd.i32x4_add(a2, idct_mul(0 - cfg.w6, x[2]))
    a3 = @simd.i32x4_add(a3, idct_mul(0 - cfg.w2, x[2]))
    let mut b0 = @simd.i32x4_add(idct_mul(cfg.w1, x[1]), idct_mul(cfg.w3, x[3]))
    let mut b1 = @simd.i32x4_add(
      idct_mul(cfg.w3, x[1]),
      idct_mul(0 - cfg.w7, x[3]),
    )
    let mut b2 = @simd.i32x4_add(
      idct_mul(cfg.w5, x[1]),
      idct_mul(0 - cfg.w1, x[3]),
    )
    let mut b3 = @simd.i32x4_add(
      idct_mul(cfg.w7, x[1]),
      idct_mul(0 - cfg.w5, x[3]),
    )
    a0 = @simd.i32x4_add(
      a0,
      @simd.i32x4_add(idct_mul(cfg.w4, x[4]), idct_mul(cfg.w6, x[6])),
    )
    a1 = @simd.i32x4_add(
      a1,
      @simd.i32x4_sub(idct_mul(0 - cfg.w4, x[4]), idct_mul(cfg.w2, x[6])),
    )
    a2 = @simd.i32x4_add(
      a2,
      @simd.i32x4_add(idct_mul(0 - cfg.w4, x[4]), idct_mul(cfg.w2, x[6])),
    )
    a3 = @simd.i32x4_add(
      a3,
      @simd.i32x4_sub(idct_mul(cfg.w4, x[4]), idct_mul(cfg.w6, x[6])),
    )
    b0 = @simd.i32x4_add(
      b0,
      @simd.i32x4_add(idct_mul(cfg.w5, x[5]), idct_mul(cfg.w7, x[7])),
    )
    b1 = @simd.i32x4_add(
      b1,
      @simd.i32x4_sub(idct_mul(0 - cfg.w1, x[5]), idct_mul(cfg.w5, x[7])),
    )
    b2 = @simd.i32x4_add(
      b2,
      @simd.i32x4_add(idct_mul(cfg.w7, x[5]), idct_mul(cfg.w3, x[7])),
    )
    b3 = @simd.i32x4_add(
      b3,
      @simd.i32x4_add(idct_mul(cfg.w3, x[5]), idct_mul(0 - cfg.w1, x[7])),
    )
    res.push(@simd.i32x4_shr_s(@simd.i32x4_add(a0, b0), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_add(a1, b1), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_add(a2, b2), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_add(a3, b3), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_sub(a3, b3), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_sub(a2, b2), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_sub(a1, b1), shift))
    res.push(@simd.i32x4_shr_s(@simd.i32x4_sub(a0, b0), shift))
  }
  res
}

///|
/// Exact row pass matching `idct.mbt:idct_rows` (including the per-row
/// `idctRowCondDC` shortcut), returning 8 `i16x8` rows ready for column pass.
#cfg(any(target="native", target="wasm"))
fn idct_exact_rows_v128(block : Array[Int32], cfg : SimpleIdct) -> Array[V128] {
  let rows : Array[V128] = []
  for r = 0; r < 8; r = r + 1 {
    let b = r * 8
    rows.push(
      @simd.i16x8_const(
        block[b].to_uint16(),
        block[b + 1].to_uint16(),
        block[b + 2].to_uint16(),
        block[b + 3].to_uint16(),
        block[b + 4].to_uint16(),
        block[b + 5].to_uint16(),
        block[b + 6].to_uint16(),
        block[b + 7].to_uint16(),
      ),
    )
  }
  let cols = idct_transpose(rows)
  let ac_or = @simd.v128_or_(
    @simd.v128_or_(
      @simd.v128_or_(cols[1], cols[2]),
      @simd.v128_or_(cols[3], cols[4]),
    ),
    @simd.v128_or_(@simd.v128_or_(cols[5], cols[6]), cols[7]),
  )
  let dc_mask = @simd.i16x8_eq(ac_or, @simd.i16x8_splat(0))
  let dc_val = if cfg.dc_shift >= 0 {
    @simd.i16x8_shl(cols[0], cfg.dc_shift)
  } else {
    let sh = 0 - cfg.dc_shift
    let rnd = @simd.i32x4_splat((1 << (sh - 1)).reinterpret_as_uint())
    let lo = @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_extend_low_i16x8_s(cols[0]), rnd),
      sh,
    )
    let hi = @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_extend_high_i16x8_s(cols[0]), rnd),
      sh,
    )
    @simd.i16x8_narrow_i32x4_s(idct_i16(lo), idct_i16(hi))
  }
  let row_out = idct_1d(cols, cfg, false)
  let blended : Array[V128] = []
  for k = 0; k < 8; k = k + 1 {
    blended.push(@simd.v128_bitselect(dc_val, row_out[k], dc_mask))
  }
  idct_transpose(blended)
}

///|
#cfg(any(target="native", target="wasm"))
fn idct_store_i32x4_to_arr(dst : Array[Int32], off : Int32, v : V128) -> Unit {
  dst[off] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  dst[off + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  dst[off + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  dst[off + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
/// Bit-exact V128 backend for `idct.mbt:simple_idct_put` (8/10/12-bit, used by
/// `mjpeg_idct_put`).
#cfg(any(target="native", target="wasm"))
fn simple_idct_put_arr_v128(
  dest : Array[Int32],
  stride : Int32,
  block : Array[Int32],
  cfg : SimpleIdct,
) -> Unit {
  let after_row = idct_exact_rows_v128(block, cfg)
  let cols = idct_1d_col_i32x4(after_row, cfg)
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(cfg.max_val.reinterpret_as_uint())
  for r = 0; r < 8; r = r + 1 {
    let off = r * stride
    let lo_v = @simd.i32x4_min_s(@simd.i32x4_max_s(cols[r], zero), hi)
    let hi_v = @simd.i32x4_min_s(@simd.i32x4_max_s(cols[8 + r], zero), hi)
    idct_store_i32x4_to_arr(dest, off, lo_v)
    idct_store_i32x4_to_arr(dest, off + 4, hi_v)
  }
}

///|
/// Bit-exact V128 backend for `idct.mbt:simple_idct_add` (8/10/12-bit).
#cfg(any(target="native", target="wasm"))
fn simple_idct_add_arr_v128(
  dest : Array[Int32],
  stride : Int32,
  block : Array[Int32],
  cfg : SimpleIdct,
) -> Unit {
  let after_row = idct_exact_rows_v128(block, cfg)
  let cols = idct_1d_col_i32x4(after_row, cfg)
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(cfg.max_val.reinterpret_as_uint())
  for r = 0; r < 8; r = r + 1 {
    let off = r * stride
    let cur_lo = @simd.i32x4_const(
      dest[off].reinterpret_as_uint(),
      dest[off + 1].reinterpret_as_uint(),
      dest[off + 2].reinterpret_as_uint(),
      dest[off + 3].reinterpret_as_uint(),
    )
    let cur_hi = @simd.i32x4_const(
      dest[off + 4].reinterpret_as_uint(),
      dest[off + 5].reinterpret_as_uint(),
      dest[off + 6].reinterpret_as_uint(),
      dest[off + 7].reinterpret_as_uint(),
    )
    let lo_v = @simd.i32x4_min_s(
      @simd.i32x4_max_s(@simd.i32x4_add(cur_lo, cols[r]), zero),
      hi,
    )
    let hi_v = @simd.i32x4_min_s(
      @simd.i32x4_max_s(@simd.i32x4_add(cur_hi, cols[8 + r]), zero),
      hi,
    )
    idct_store_i32x4_to_arr(dest, off, lo_v)
    idct_store_i32x4_to_arr(dest, off + 4, hi_v)
  }
}

///|
/// Bit-exact V128 backend for `idct.mbt:simple_idct` (8/10/12-bit in-place).
#cfg(any(target="native", target="wasm"))
fn simple_idct_arr_v128(block : Array[Int32], cfg : SimpleIdct) -> Unit {
  let after_row = idct_exact_rows_v128(block, cfg)
  let cols = idct_1d_col_i32x4(after_row, cfg)
  for r = 0; r < 8; r = r + 1 {
    let off = r * 8
    idct_store_i32x4_to_arr(block, off, idct_i16(cols[r]))
    idct_store_i32x4_to_arr(block, off + 4, idct_i16(cols[8 + r]))
  }
}

///|
/// V128 backend for `ff_put_pixels_clamped_c` / `ff_add_pixels_clamped_c` /
/// `put_signed_pixels_clamped_c` (against `libavcodec/x86/idctdsp.asm`).
#cfg(any(target="native", target="wasm"))
fn put_pixels_clamped_v128(
  block : Array[Int32],
  pixels : Array[Int32],
  line_size : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(255U)
  for i = 0; i < 8; i = i + 1 {
    let b = i * 8
    let p = i * line_size
    let lo = @simd.i32x4_const(
      block[b].reinterpret_as_uint(),
      block[b + 1].reinterpret_as_uint(),
      block[b + 2].reinterpret_as_uint(),
      block[b + 3].reinterpret_as_uint(),
    )
    let hi4 = @simd.i32x4_const(
      block[b + 4].reinterpret_as_uint(),
      block[b + 5].reinterpret_as_uint(),
      block[b + 6].reinterpret_as_uint(),
      block[b + 7].reinterpret_as_uint(),
    )
    idct_store_i32x4_to_arr(
      pixels,
      p,
      @simd.i32x4_min_s(@simd.i32x4_max_s(lo, zero), hi),
    )
    idct_store_i32x4_to_arr(
      pixels,
      p + 4,
      @simd.i32x4_min_s(@simd.i32x4_max_s(hi4, zero), hi),
    )
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn add_pixels_clamped_v128(
  block : Array[Int32],
  pixels : Array[Int32],
  line_size : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(255U)
  for i = 0; i < 8; i = i + 1 {
    let b = i * 8
    let p = i * line_size
    let lo = @simd.i32x4_add(
      @simd.i32x4_const(
        pixels[p].reinterpret_as_uint(),
        pixels[p + 1].reinterpret_as_uint(),
        pixels[p + 2].reinterpret_as_uint(),
        pixels[p + 3].reinterpret_as_uint(),
      ),
      @simd.i32x4_const(
        block[b].reinterpret_as_uint(),
        block[b + 1].reinterpret_as_uint(),
        block[b + 2].reinterpret_as_uint(),
        block[b + 3].reinterpret_as_uint(),
      ),
    )
    let hi4 = @simd.i32x4_add(
      @simd.i32x4_const(
        pixels[p + 4].reinterpret_as_uint(),
        pixels[p + 5].reinterpret_as_uint(),
        pixels[p + 6].reinterpret_as_uint(),
        pixels[p + 7].reinterpret_as_uint(),
      ),
      @simd.i32x4_const(
        block[b + 4].reinterpret_as_uint(),
        block[b + 5].reinterpret_as_uint(),
        block[b + 6].reinterpret_as_uint(),
        block[b + 7].reinterpret_as_uint(),
      ),
    )
    idct_store_i32x4_to_arr(
      pixels,
      p,
      @simd.i32x4_min_s(@simd.i32x4_max_s(lo, zero), hi),
    )
    idct_store_i32x4_to_arr(
      pixels,
      p + 4,
      @simd.i32x4_min_s(@simd.i32x4_max_s(hi4, zero), hi),
    )
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn put_signed_pixels_clamped_v128(
  block : Array[Int32],
  pixels : Array[Int32],
  line_size : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(255U)
  let bias = @simd.i32x4_splat(128U)
  for i = 0; i < 8; i = i + 1 {
    let b = i * 8
    let p = i * line_size
    let lo = @simd.i32x4_add(
      @simd.i32x4_const(
        block[b].reinterpret_as_uint(),
        block[b + 1].reinterpret_as_uint(),
        block[b + 2].reinterpret_as_uint(),
        block[b + 3].reinterpret_as_uint(),
      ),
      bias,
    )
    let hi4 = @simd.i32x4_add(
      @simd.i32x4_const(
        block[b + 4].reinterpret_as_uint(),
        block[b + 5].reinterpret_as_uint(),
        block[b + 6].reinterpret_as_uint(),
        block[b + 7].reinterpret_as_uint(),
      ),
      bias,
    )
    idct_store_i32x4_to_arr(
      pixels,
      p,
      @simd.i32x4_min_s(@simd.i32x4_max_s(lo, zero), hi),
    )
    idct_store_i32x4_to_arr(
      pixels,
      p + 4,
      @simd.i32x4_min_s(@simd.i32x4_max_s(hi4, zero), hi),
    )
  }
}
