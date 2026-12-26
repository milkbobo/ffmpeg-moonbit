///|
/// SIMD (`@v128`) version of the H.264 chroma motion-compensation
/// kernel (`libavcodec/h264chroma_template.c`: `put_h264_chroma_mc8`;
/// the scalar port is `h264_mc_chroma` in `libavcodec/h264_mc.mbt`).
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2005 Zoltan Hidvegi <hzoli -a- hzoli -d- com>,
///
/// Port of the vectorised formulation used by FFmpeg's x86 SIMD path
/// (`libavcodec/x86/h264_chromamc.asm`: `ff_put_h264_chroma_mc8_ssse3`
/// & family): the 2x2 bilinear tap
///
///   out = (A·(8−dx)(8−dy) + B·dx(8−dy) + C·(8−dx)dy + D·dx·dy + 32) >> 6
///
/// runs lane-wise over output pixels: two consecutive `i32x4` loads per
/// staged row (offset by one pixel) multiply by the four precomputed
/// weight splats. The scalar port reads its taps through edge-replicating
/// clamps; each source row (and its +1 neighbour) is staged once into
/// `Int32` scratch through the same clamps, preserving 10/12-bit samples.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernel.
/// Equal outputs are asserted in `h264_chromamc_v128_wbtest.mbt`
/// against a verbatim transcription of the scalar kernel.

///|
/// `h264_mc_clamp`: edge replication. */
#cfg(any(target="native", target="wasm"))
fn hcm_clamp(v : Int32, limit : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v >= limit {
    limit - 1
  } else {
    v
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn hcm_load4(buf : FixedArray[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    buf[at].reinterpret_as_uint(),
    buf[at + 1].reinterpret_as_uint(),
    buf[at + 2].reinterpret_as_uint(),
    buf[at + 3].reinterpret_as_uint(),
  )
}

///|
/// `h264_mc_chroma` with the bilinear tap carried by `@v128`.
#cfg(any(target="native", target="wasm"))
pub fn h264_mc_chroma_v128(
  dst : Array[Int32],
  dstoff : Int32,
  dstride : Int32,
  src : Array[Int32],
  src_x : Int32,
  src_y : Int32,
  mx : Int32,
  my : Int32,
  sstride : Int32,
  w : Int32,
  h : Int32,
  pic_w : Int32,
  pic_h : Int32,
  sbase~ : Int32 = 0,
  vshift~ : Int32 = 1,
) -> Unit {
  let ysh = 2 + vshift
  let fy = src_y + (my >> ysh)
  let dx = mx & 7
  let dy = if vshift == 1 { my & 7 } else { (my << 1) & 7 }
  let ax = 8 - dx
  let ay = 8 - dy
  let wab = ax * ay // weight of A (row0, col+0)
  let wbb = dx * ay // B (row0, col+1)
  let wcb = ax * dy // C (row1, col+0)
  let wdb = dx * dy // D (row1, col+1)
  let sw_ab = @simd.i32x4_splat(wab.reinterpret_as_uint())
  let sw_bb = @simd.i32x4_splat(wbb.reinterpret_as_uint())
  let sw_cb = @simd.i32x4_splat(wcb.reinterpret_as_uint())
  let sw_db = @simd.i32x4_splat(wdb.reinterpret_as_uint())
  let rnd = @simd.i32x4_splat(32)
  // Staged rows keep full-depth samples for 10/12-bit chroma MC.
  let ra : FixedArray[Int32] = FixedArray::make(w + 1, 0)
  let rb : FixedArray[Int32] = FixedArray::make(w + 1, 0)
  let fx0 = src_x + (mx >> 3)
  for row = 0; row < h; row = row + 1 {
    let y0 = hcm_clamp(fy + row, pic_h)
    let y1 = hcm_clamp(fy + row + 1, pic_h)
    let r0 = sbase + y0 * sstride
    let r1 = sbase + y1 * sstride
    for col = 0; col <= w; col = col + 1 {
      let xc = hcm_clamp(fx0 + col, pic_w)
      ra[col] = src[r0 + xc]
      rb[col] = src[r1 + xc]
    }
    let mut col = 0
    while col + 4 <= w {
      let a = hcm_load4(ra, col)
      let b = hcm_load4(ra, col + 1)
      let c = hcm_load4(rb, col)
      let d = hcm_load4(rb, col + 1)
      let acc = @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_mul(a, sw_ab), @simd.i32x4_mul(b, sw_bb)),
        @simd.i32x4_add(@simd.i32x4_mul(c, sw_cb), @simd.i32x4_mul(d, sw_db)),
      )
      let o = @simd.i32x4_shr_s(@simd.i32x4_add(acc, rnd), 6)
      let p = dstoff + row * dstride + col
      dst[p] = @simd.i32x4_extract_lane(o, 0).reinterpret_as_int()
      dst[p + 1] = @simd.i32x4_extract_lane(o, 1).reinterpret_as_int()
      dst[p + 2] = @simd.i32x4_extract_lane(o, 2).reinterpret_as_int()
      dst[p + 3] = @simd.i32x4_extract_lane(o, 3).reinterpret_as_int()
      col = col + 4
    }
    // scalar tail (w % 4)
    while col < w {
      let a = ra[col]
      let b = ra[col + 1]
      let c = rb[col]
      let d = rb[col + 1]
      dst[dstoff + row * dstride + col] = (
          a * wab + b * wbb + c * wcb + d * wdb + 32
        ) >>
        6
      col = col + 1
    }
  }
}
