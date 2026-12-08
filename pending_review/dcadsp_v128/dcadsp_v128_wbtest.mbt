///|
fn dcr_gen(seed : UInt32, n : Int32, mask : Int32) -> FixedArray[Int32] {
  let a : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    let v = (s >> 8).reinterpret_as_int() & mask
    a[i] = v - (mask >> 1)
  }
  a
}

///|
fn dcr_copy(a : FixedArray[Int32]) -> FixedArray[Int32] {
  let b : FixedArray[Int32] = FixedArray::make(a.length(), 0)
  for i = 0; i < a.length(); i = i + 1 {
    b[i] = a[i]
  }
  b
}

///|
test "dcadsp v128: synth_filter_window_v128 bit-exact across offsets" {
  let window = dcr_gen(0x44434101U, 512, 0x3FFFFF)
  for offset in [0, 32, 64, 192, 480] {
    let hist1 = dcr_gen(0x123456U + offset.reinterpret_as_uint(), 1024, 0x7FFFFF)
    let h2_ref = dcr_gen(0x654321U + offset.reinterpret_as_uint(), 32, 0x7FFFFF)
    let h2_simd = dcr_copy(h2_ref)
    let out_ref : FixedArray[Int32] = FixedArray::make(40, 0)
    let out_simd : FixedArray[Int32] = FixedArray::make(40, 0)
    for i = 0; i < 16; i = i + 1 {
      let mut a : Int64 = h2_ref[i].to_int64() * (1L << 21)
      let mut b : Int64 = h2_ref[i + 16].to_int64() * (1L << 21)
      let mut c : Int64 = 0
      let mut d : Int64 = 0
      let mut j = 0
      while j < 512 - offset {
        a += window[i + j].to_int64() * hist1[offset + i + j].to_int64()
        b += window[i + j + 16].to_int64() * hist1[offset + 15 - i + j].to_int64()
        c += window[i + j + 32].to_int64() * hist1[offset + 16 + i + j].to_int64()
        d += window[i + j + 48].to_int64() * hist1[offset + 31 - i + j].to_int64()
        j += 64
      }
      while j < 512 {
        a += window[i + j].to_int64() * hist1[offset + i + j - 512].to_int64()
        b += window[i + j + 16].to_int64() * hist1[offset + 15 - i + j - 512].to_int64()
        c += window[i + j + 32].to_int64() * hist1[offset + 16 + i + j - 512].to_int64()
        d += window[i + j + 48].to_int64() * hist1[offset + 31 - i + j - 512].to_int64()
        j += 64
      }
      out_ref[4 + i] = dcv_clip23(dcv_norm(a, 21))
      out_ref[4 + i + 16] = dcv_clip23(dcv_norm(b, 21))
      h2_ref[i] = dcv_norm(c, 21)
      h2_ref[i + 16] = dcv_norm(d, 21)
    }
    dca_synth_filter_window_v128(hist1, offset, h2_simd, window, out_simd, 4)
    assert_eq(out_simd, out_ref)
    assert_eq(h2_simd, h2_ref)
  }
}

///|
test "dcadsp v128: lfe_fir, decode_hf, core_dequantize bit-exact" {
  // LFE FIR
  let coeff = dcr_gen(0x4C464501U, 256, 0x3FFFFF)
  let lfe = dcr_gen(0x4C464502U, 32, 0x7FFFFF)
  let pcm1 : FixedArray[Int32] = FixedArray::make(256, 0)
  let pcm2 : FixedArray[Int32] = FixedArray::make(256, 0)
  for i = 0; i < 4; i = i + 1 {
    for j = 0; j < 32; j = j + 1 {
      let mut a : Int64 = 0
      let mut b : Int64 = 0
      for k = 0; k < 8; k = k + 1 {
        a += coeff[j * 8 + k].to_int64() * lfe[10 + i - k].to_int64()
        b += coeff[255 - j * 8 - k].to_int64() * lfe[10 + i - k].to_int64()
      }
      pcm1[i * 64 + j] = dcv_clip23(dcv_norm(a, 23))
      pcm1[i * 64 + 32 + j] = dcv_clip23(dcv_norm(b, 23))
    }
  }
  dca_lfe_fir_fixed_v128(pcm2, 0, lfe, 10, coeff, 8)
  assert_eq(pcm2, pcm1)

  // decode_hf
  let vq = dcr_gen(0x484601U, 128, 0x7FFF)
  let vq_idx : FixedArray[Int32] = [0, 1, 2, 3]
  let sf : FixedArray[Int32] = [120, 0, -450, 0, 900, 0, 1500, 0]
  let d1 : Array[FixedArray[Int32]] = Array::makei(4, _ => FixedArray::make(40, 0))
  let d2 : Array[FixedArray[Int32]] = Array::makei(4, _ => FixedArray::make(40, 0))
  for i = 1; i < 4; i = i + 1 {
    for j = 0; j < 11; j = j + 1 {
      d1[i][4 + 2 + j] = dcv_clip23((vq[vq_idx[i] * 32 + j] * sf[i * 2] + 8) >> 4)
    }
  }
  dca_decode_hf_v128(d2, vq, vq_idx, sf, 0, 1, 4, 4, 2, 11)
  for i = 0; i < 4; i = i + 1 {
    assert_eq(d2[i], d1[i])
  }

  // core_dequantize
  let inp = dcr_gen(0x445101U, 19, 0x7FFF)
  for residual in [false, true] {
    for bits in [0, 15, 22] {
      let o1 = dcr_gen(0x445102U, 24, 0xFFFFF)
      let o2 = dcr_copy(o1)
      let ss : Int64 = 1234567L
      for n = 0; n < 19; n = n + 1 {
        let q = dcv_norm(inp[n].to_int64() * ss, bits)
        o1[3 + n] = if residual { dcv_clip23(o1[3 + n] + q) } else { dcv_clip23(q) }
      }
      dca_core_dequantize_v128(o2, 3, inp, ss, bits, residual, 19)
      assert_eq(o2, o1)
    }
  }
}
