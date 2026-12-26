///|
/// SIMD (`@v128`) version of MLP / TrueHD channel rematrixing
/// (`libavcodec/mlpdsp.c`: `ff_mlp_rematrix_channel`), against
/// `libavcodec/x86/mlpdsp.asm`.
/// Copyright (c) 2007-2008 Ian Caulfield
/// Copyright (c) 2014 James Almer <jamrial@gmail.com>
///
/// The scalar port is the matrix loop in `MlpDecoder::output_data`
/// (`libavcodec/mlp_decode.mbt`). Each sample's inner channel sum is a
/// 64-bit dot product (`i64x2` paired products, order-independent in 64
/// bits), so outputs are bit-identical to the scalar loop.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loop.

///|
#cfg(any(target="native", target="wasm"))
pub fn mlp_rematrix_channel_v128(
  sample_buffer : FixedArray[Int32],
  matrix_coeff : FixedArray[Int32],
  coeff_base : Int32,
  noise_buffer : FixedArray[Int32],
  bypassed_lsbs : FixedArray[Int32],
  blockpos : Int32,
  maxchan : Int32,
  stride : Int32,
  dest_ch : Int32,
  mat : Int32,
  mask : Int32,
  noise_shift : Int32,
  au_mask : Int32,
  init_index : Int32,
  index2 : Int32,
) -> Unit {
  let mask64 = mask.to_int64()
  let noise_mul = if noise_shift != 0 {
    (1 << (noise_shift + 7)).to_int64()
  } else {
    0L
  }
  let mut index = init_index
  let count = maxchan + 1
  for i = 0; i < blockpos; i = i + 1 {
    let base = i * stride
    let mut acc = @simd.i64x2_splat(0UL)
    let mut src = 0
    while src + 2 <= count {
      let sv = @simd.i64x2_extend_low_i32x4_s(
        @simd.i32x4_const(
          sample_buffer[base + src].reinterpret_as_uint(),
          sample_buffer[base + src + 1].reinterpret_as_uint(),
          0U,
          0U,
        ),
      )
      let cv = @simd.i64x2_extend_low_i32x4_s(
        @simd.i32x4_const(
          matrix_coeff[coeff_base + src].reinterpret_as_uint(),
          matrix_coeff[coeff_base + src + 1].reinterpret_as_uint(),
          0U,
          0U,
        ),
      )
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(sv, cv))
      src = src + 2
    }
    let mut accum : Int64 = @simd.i64x2_extract_lane(acc, 0).reinterpret_as_int64() +
      @simd.i64x2_extract_lane(acc, 1).reinterpret_as_int64()
    while src < count {
      accum += sample_buffer[base + src].to_int64() *
        matrix_coeff[coeff_base + src].to_int64()
      src = src + 1
    }
    if noise_shift != 0 {
      index = index & au_mask
      accum += noise_buffer[index].to_int64() * noise_mul
      index += index2
    }
    sample_buffer[base + dest_ch] = (((accum >> 14) & mask64) +
    bypassed_lsbs[base + mat].to_int64()).to_int()
  }
}
