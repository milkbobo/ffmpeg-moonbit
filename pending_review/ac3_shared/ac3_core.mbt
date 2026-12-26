// Moved to the restricted shared package on 2026-12-08.
///|
/// AC-3 / E-AC-3 bit-allocation core shared by both decoder and encoder,
/// ported from FFmpeg 9.0.3 `libavcodec/ac3.c` (LGPL-2.1-or-later).
/// Copyright (c) 2000 Fabrice Bellard

///|
pub let ac3_critical_bands : Int32 = 50

///|
pub let ac3_max_coefs : Int32 = 256

///|
pub fn ac3_clip_uintp2(v : Int32, p : Int32) -> Int32 {
  let max = (1 << p) - 1
  if v < 0 {
    0
  } else if v > max {
    max
  } else {
    v
  }
}

///|
/// `ff_ac3_bit_alloc_calc_psd`.
pub fn ac3_bit_alloc_calc_psd(
  exp : FixedArray[Int32],
  start : Int32,
  end : Int32,
  psd : FixedArray[Int32],
  band_psd : FixedArray[Int32],
) -> Unit {
  for bin = start; bin < end; bin = bin + 1 {
    psd[bin] = 3072 - (exp[bin] << 7)
  }
  let mut bin = start
  let mut band = ac3_bin_to_band_tab[start]
  while true {
    let mut v = psd[bin]
    bin = bin + 1
    let band_end = if ac3_band_start_tab[band + 1] < end {
      ac3_band_start_tab[band + 1]
    } else {
      end
    }
    while bin < band_end {
      let mx = if v > psd[bin] { v } else { psd[bin] }
      let adr = if mx - ((v + psd[bin] + 1) >> 1) < 255 {
        mx - ((v + psd[bin] + 1) >> 1)
      } else {
        255
      }
      v = mx + ac3_log_add_tab[adr]
      bin = bin + 1
    }
    band_psd[band] = v
    band = band + 1
    if end <= ac3_band_start_tab[band] {
      break
    }
  }
}

///|
pub fn ac3_calc_lowcomp1(a : Int32, b0 : Int32, b1 : Int32, c : Int32) -> Int32 {
  if b0 + 256 == b1 {
    c
  } else if b0 > b1 {
    if a - 64 > 0 {
      a - 64
    } else {
      0
    }
  } else {
    a
  }
}

///|
pub fn ac3_calc_lowcomp(a : Int32, b0 : Int32, b1 : Int32, bin : Int32) -> Int32 {
  if bin < 7 {
    ac3_calc_lowcomp1(a, b0, b1, 384)
  } else if bin < 20 {
    ac3_calc_lowcomp1(a, b0, b1, 320)
  } else if a - 128 > 0 {
    a - 128
  } else {
    0
  }
}

///|
/// `ac3_bit_alloc_calc_bap_c`.
pub fn ac3_bit_alloc_calc_bap(
  mask : FixedArray[Int32],
  psd : FixedArray[Int32],
  start : Int32,
  end : Int32,
  snr_offset : Int32,
  floor : Int32,
  bap : FixedArray[Int32],
) -> Unit {
  if snr_offset == -960 {
    for i = 0; i < ac3_max_coefs; i = i + 1 {
      bap[i] = 0
    }
    return
  }
  let mut bin = start
  let mut band = ac3_bin_to_band_tab[start]
  while true {
    let t = mask[band] - snr_offset - floor
    let m = ((if t > 0 { t } else { 0 }) & 0x1FE0) + floor
    band = band + 1
    let band_end0 = ac3_band_start_tab[band]
    let band_end = if band_end0 < end { band_end0 } else { end }
    while bin < band_end {
      let address = ac3_clip_uintp2((psd[bin] - m) >> 5, 6)
      bap[bin] = ac3_bap_tab[address]
      bin = bin + 1
    }
    if end <= band_end {
      break
    }
  }
}
