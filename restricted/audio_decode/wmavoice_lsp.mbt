// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// WMA Voice LSP dequantization and LSP-to-LPC conversion.

///|
/// `dequant_lsps`: double precision.
///
/// Copyright (c) 2009 Ronald S. Bultje
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn wmavoice_dequant_lsps(
  out : Array[Double],
  out_off : Int32,
  num : Int32,
  values : FixedArray[Int32],
  value_off : Int32,
  sizes : FixedArray[Int32],
  size_off : Int32,
  stages : Int32,
  table : Array[Int32],
  table_off : Int32,
  mul : FixedArray[Double],
  mul_off : Int32,
  base : FixedArray[Double],
  base_off : Int32,
) -> Unit {
  for i in out_off..<(out_off + num) {
    out[i] = 0.0
  }
  let mut offset = table_off
  for stage in 0..<stages {
    let vector = values[value_off + stage]
    let scale = mul[mul_off + stage]
    let bias = base[base_off + stage]
    for i in 0..<num {
      out[out_off + i] = out[out_off + i] +
        (bias + scale * table[offset + vector * num + i].to_double())
    }
    offset += sizes[size_off + stage] * num
  }
}

///|
fn wmavoice_dequant_lsp10i(gb : BitReader, out : Array[Double]) -> Unit {
  let values = FixedArray::make(4, 0)
  values[0] = gb.read(8).reinterpret_as_int()
  values[1] = gb.read(6).reinterpret_as_int()
  values[2] = gb.read(5).reinterpret_as_int()
  values[3] = gb.read(5).reinterpret_as_int()
  let sizes : FixedArray[Int32] = [256, 64, 32, 32]
  let mul : FixedArray[Double] = [
    5.2187144800e-3, 1.4626986422e-3, 9.6179549166e-4, 1.1325736225e-3,
  ]
  let pi = wmavoice_pi
  let base : FixedArray[Double] = [
    pi * -2.15522e-1,
    pi * -6.1646e-2,
    pi * -3.3486e-2,
    pi * -5.7408e-2,
  ]
  wmavoice_dequant_lsps(
    out, 0, 10, values, 0, sizes, 0, 4, wmavoice_dq_lsp10i, 0, mul, 0, base, 0,
  )
}

///|
fn wmavoice_dequant_lsp10r(
  gb : BitReader,
  independent : Array[Double],
  old : Array[Double],
  a1 : Array[Double],
  a2 : Array[Double],
  q_mode : Bool,
) -> Unit {
  wmavoice_dequant_lsp10i(gb, independent)
  let interpol = gb.read(5).reinterpret_as_int()
  let values = FixedArray::make(3, 0)
  values[0] = gb.read(7).reinterpret_as_int()
  values[1] = gb.read(6).reinterpret_as_int()
  values[2] = gb.read(6).reinterpret_as_int()
  let table = if q_mode {
    wmavoice_lsp10_intercoeff_b
  } else {
    wmavoice_lsp10_intercoeff_a
  }
  for i in 0..<10 {
    let delta = old[i] - independent[i]
    a1[i] = table[interpol * 20 + i].to_double() * delta + independent[i]
    a1[10 + i] = table[interpol * 20 + 10 + i].to_double() * delta +
      independent[i]
  }
  let sizes : FixedArray[Int32] = [128, 64, 64]
  let mul : FixedArray[Double] = [
    2.5807601174e-3, 1.2354460219e-3, 1.1763821673e-3,
  ]
  let pi = wmavoice_pi
  let base : FixedArray[Double] = [
    pi * -1.07448e-1,
    pi * -5.2706e-2,
    pi * -5.1634e-2,
  ]
  wmavoice_dequant_lsps(
    a2, 0, 20, values, 0, sizes, 0, 3, wmavoice_dq_lsp10r, 0, mul, 0, base, 0,
  )
}

///|
fn wmavoice_dequant_lsp16i(gb : BitReader, out : Array[Double]) -> Unit {
  let values = FixedArray::make(5, 0)
  values[0] = gb.read(8).reinterpret_as_int()
  values[1] = gb.read(6).reinterpret_as_int()
  values[2] = gb.read(7).reinterpret_as_int()
  values[3] = gb.read(6).reinterpret_as_int()
  values[4] = gb.read(7).reinterpret_as_int()
  let sizes : FixedArray[Int32] = [256, 64, 128, 64, 128]
  let mul : FixedArray[Double] = [
    3.3439586280e-3, 6.9908173703e-4, 3.3216608306e-3, 1.0334960326e-3, 3.1899104283e-3,
  ]
  let pi = wmavoice_pi
  let base : FixedArray[Double] = [
    pi * -1.27576e-1,
    pi * -2.4292e-2,
    pi * -1.28094e-1,
    pi * -3.2128e-2,
    pi * -1.29816e-1,
  ]
  wmavoice_dequant_lsps(
    out, 0, 5, values, 0, sizes, 0, 2, wmavoice_dq_lsp16i1, 0, mul, 0, base, 0,
  )
  wmavoice_dequant_lsps(
    out, 5, 5, values, 2, sizes, 2, 2, wmavoice_dq_lsp16i2, 0, mul, 2, base, 2,
  )
  wmavoice_dequant_lsps(
    out, 10, 6, values, 4, sizes, 4, 1, wmavoice_dq_lsp16i3, 0, mul, 4, base, 4,
  )
}

///|
fn wmavoice_dequant_lsp16r(
  gb : BitReader,
  independent : Array[Double],
  old : Array[Double],
  a1 : Array[Double],
  a2 : Array[Double],
  q_mode : Bool,
) -> Unit {
  wmavoice_dequant_lsp16i(gb, independent)
  let interpol = gb.read(5).reinterpret_as_int()
  let values = FixedArray::make(3, 0)
  values[0] = gb.read(7).reinterpret_as_int()
  values[1] = gb.read(7).reinterpret_as_int()
  values[2] = gb.read(7).reinterpret_as_int()
  let table = if q_mode {
    wmavoice_lsp16_intercoeff_b
  } else {
    wmavoice_lsp16_intercoeff_a
  }
  for i in 0..<16 {
    let delta = old[i] - independent[i]
    a1[i] = table[interpol * 32 + i].to_double() * delta + independent[i]
    a1[16 + i] = table[interpol * 32 + 16 + i].to_double() * delta +
      independent[i]
  }
  let sizes : FixedArray[Int32] = [128, 128, 128]
  let mul : FixedArray[Double] = [
    1.2232979501e-3, 1.4062241527e-3, 1.6114744851e-3,
  ]
  let pi = wmavoice_pi
  let base : FixedArray[Double] = [
    pi * -5.5830e-2,
    pi * -5.2908e-2,
    pi * -5.4776e-2,
  ]
  wmavoice_dequant_lsps(
    a2, 0, 10, values, 0, sizes, 0, 1, wmavoice_dq_lsp16r1, 0, mul, 0, base, 0,
  )
  wmavoice_dequant_lsps(
    a2, 10, 10, values, 1, sizes, 1, 1, wmavoice_dq_lsp16r2, 0, mul, 1, base, 1,
  )
  wmavoice_dequant_lsps(
    a2, 20, 12, values, 2, sizes, 2, 1, wmavoice_dq_lsp16r3, 0, mul, 2, base, 2,
  )
}

///|
/// `stabilize_lsps`.
fn wmavoice_stabilize_lsps(lsps : Array[Double], num : Int32) -> Unit {
  let pi = wmavoice_pi
  lsps[0] = if lsps[0] > 0.0015 * pi { lsps[0] } else { 0.0015 * pi }
  for i in 1..<num {
    let min = lsps[i - 1] + 0.0125 * pi
    lsps[i] = if lsps[i] > min { lsps[i] } else { min }
  }
  let last = lsps[num - 1]
  lsps[num - 1] = if last < 0.9985 * pi { last } else { 0.9985 * pi }
  // one-time insertion sort, only if unordered
  for n in 1..<num {
    if lsps[n] < lsps[n - 1] {
      for m in 1..<num {
        let tmp = lsps[m]
        let mut l = m - 1
        while l >= 0 {
          if lsps[l] <= tmp {
            break
          }
          lsps[l + 1] = lsps[l]
          l -= 1
        }
        lsps[l + 1] = tmp
      }
      break
    }
  }
}

///|
/// `lsp2polyf` of `lsp.c`.
fn wmavoice_lsp2polyf(
  lsp : Array[Double],
  lsp_off : Int32,
  f : Array[Double],
  lp_half_order : Int32,
) -> Unit {
  f[0] = 1.0
  f[1] = -2.0 * lsp[lsp_off]
  // the C moves its pointer back by two before the recurrence
  for i in 2..<=lp_half_order {
    let val = -2.0 * lsp[lsp_off + 2 * i - 2]
    f[i] = val * f[i - 1] + 2.0 * f[i - 2]
    for j = i - 1; j > 1; j = j - 1 {
      f[j] = f[j] + (f[j - 1] * val + f[j - 2])
    }
    f[1] = f[1] + val
  }
}

///|
/// `ff_acelp_lspd2lpc`: cosine-domain LSPs (double) to float LP
/// coefficients of order `2 * lp_half_order`.
fn wmavoice_lspd2lpc(
  lsp : Array[Double],
  lpc : Array[Float],
  lp_half_order : Int32,
) -> Unit {
  let pa = Array::make(lp_half_order + 1, 0.0)
  let qa = Array::make(lp_half_order + 1, 0.0)
  wmavoice_lsp2polyf(lsp, 0, pa, lp_half_order)
  wmavoice_lsp2polyf(lsp, 1, qa, lp_half_order)
  let mut h = lp_half_order - 1
  while h >= 0 {
    let paf = pa[h + 1] + pa[h]
    let qaf = qa[h + 1] - qa[h]
    lpc[h] = Float::from_double(0.5 * (paf + qaf))
    lpc[lp_half_order * 2 - 1 - h] = Float::from_double(0.5 * (paf - qaf))
    h -= 1
  }
}
