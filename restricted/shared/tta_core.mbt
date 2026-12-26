// Moved to the restricted shared package on 2026-12-08.
///|
/// TTA (The Lossless True Audio) hybrid filter, Rice state, and CRC helpers
/// shared by both decoder and encoder, ported from FFmpeg 9.0.3
/// `libavcodec/tta.c`, `ttadata.c` and `ttadsp.c` (LGPL-2.1-or-later).
/// Copyright (c) 2006 Alex Beregszaszi

///|
/// `ff_tta_shift_1`.
pub let tta_shift_1 : FixedArray[UInt32] = [
  0x00000001U, 0x00000002U, 0x00000004U, 0x00000008U, 0x00000010U, 0x00000020U, 0x00000040U,
  0x00000080U, 0x00000100U, 0x00000200U, 0x00000400U, 0x00000800U, 0x00001000U, 0x00002000U,
  0x00004000U, 0x00008000U, 0x00010000U, 0x00020000U, 0x00040000U, 0x00080000U, 0x00100000U,
  0x00200000U, 0x00400000U, 0x00800000U, 0x01000000U, 0x02000000U, 0x04000000U, 0x08000000U,
  0x10000000U, 0x20000000U, 0x40000000U, 0x80000000U, 0x80000000U, 0x80000000U, 0x80000000U,
  0x80000000U, 0x80000000U, 0x80000000U, 0x80000000U, 0x80000000U, 0xFFFFFFFFU,
]

///|
/// `ff_tta_shift_16` (`ff_tta_shift_1 + 4`).
pub fn tta_shift16(k : Int32) -> UInt32 {
  let idx = k + 4
  if idx < 0 || idx >= tta_shift_1.length() {
    0xFFFFFFFFU
  } else {
    tta_shift_1[idx]
  }
}

///|
/// `ff_tta_shift_1` with a bounds guard for corrupt adaptive states.
pub fn tta_shift1(k : Int32) -> UInt32 {
  if k < 0 || k >= tta_shift_1.length() {
    0xFFFFFFFFU
  } else {
    tta_shift_1[k]
  }
}

///|
/// `ff_tta_filter_configs` indexed by `bps - 1`.
pub let tta_filter_configs : FixedArray[Int32] = [10, 9, 10, 12]

///|
/// Per-channel hybrid filter state (`TTAFilter`).
pub(all) struct TtaFilter {
  qm : FixedArray[Int32]
  dx : FixedArray[Int32]
  dl : FixedArray[Int32]
  mut error : Int32
  round : Int32
}

///|
pub fn tta_filter_new(shift : Int32) -> TtaFilter {
  {
    qm: FixedArray::make(8, 0),
    dx: FixedArray::make(8, 0),
    dl: FixedArray::make(8, 0),
    error: 0,
    round: tta_shift1(shift - 1).reinterpret_as_int(),
  }
}

///|
/// Per-channel Rice state (`TTARice`).
pub(all) struct TtaRice {
  mut k0 : Int32
  mut k1 : Int32
  mut sum0 : UInt32
  mut sum1 : UInt32
}

///|
pub fn tta_rice_new() -> TtaRice {
  { k0: 10, k1: 10, sum0: tta_shift16(10), sum1: tta_shift16(10), }
}

///|
pub fn tta_rice_adjust(
  k : Int32,
  sum : UInt32,
  value : UInt32,
) -> (Int32, UInt32) {
  let sum = sum + value - (sum >> 4)
  let k = if k > 0 && sum < tta_shift16(k) {
    k - 1
  } else if sum > tta_shift16(k + 1) {
    k + 1
  } else {
    k
  }
  (k, sum)
}

///|
/// Hybrid filter shared by TTA decoding and encoding. Native/wasm run the
/// SIMD port (`ttadsp_v128`, upstream `x86/ttadsp.asm` / `ttaencdsp.asm`).
#cfg(any(target="native", target="wasm"))
pub fn tta_filter_process(
  f : TtaFilter,
  input : Int32,
  shift : Int32,
  round : Int32,
  encode~ : Bool = false,
) -> Int32 {
  let (out, error) = @ttadsp_v128.tta_filter_process_v128(
    f.qm,
    f.dx,
    f.dl,
    f.error,
    input,
    shift,
    round,
    encode,
  )
  f.error = error
  out
}

///|
#cfg(not(any(target="native", target="wasm")))
pub fn tta_filter_process(
  f : TtaFilter,
  input : Int32,
  shift : Int32,
  round : Int32,
  encode~ : Bool = false,
) -> Int32 {
  if f.error < 0 {
    for i = 0; i < 8; i = i + 1 {
      f.qm[i] = f.qm[i] - f.dx[i]
    }
  } else if f.error > 0 {
    for i = 0; i < 8; i = i + 1 {
      f.qm[i] = f.qm[i] + f.dx[i]
    }
  }
  let mut r = round
  for i = 0; i < 8; i = i + 1 {
    r = r + f.dl[i] * f.qm[i]
  }
  f.dx[0] = f.dx[1]
  f.dx[1] = f.dx[2]
  f.dx[2] = f.dx[3]
  f.dx[3] = f.dx[4]
  f.dl[0] = f.dl[1]
  f.dl[1] = f.dl[2]
  f.dl[2] = f.dl[3]
  f.dl[3] = f.dl[4]
  f.dx[4] = (f.dl[4] >> 30) | 1
  f.dx[5] = ((f.dl[5] >> 30) | 2) & -2
  f.dx[6] = ((f.dl[6] >> 30) | 2) & -2
  f.dx[7] = ((f.dl[7] >> 30) | 4) & -4
  let correction = r >> shift
  let signal = if encode { input } else { input + correction }
  let residual = if encode { input - correction } else { input }
  f.error = residual
  f.dl[4] = -f.dl[5]
  f.dl[5] = -f.dl[6]
  f.dl[6] = signal - f.dl[7]
  f.dl[7] = signal
  f.dl[5] = f.dl[5] + f.dl[6]
  f.dl[4] = f.dl[4] + f.dl[5]
  if encode {
    residual
  } else {
    signal
  }
}

///|
/// `PRED(x, k)` from the C.
pub fn tta_pred(x : Int32, k : Int32) -> Int32 {
  ((x.to_int64() * ((1L << k) - 1)) >> k).to_int()
}

///|
let tta_crc_table : FixedArray[UInt32] = av_crc_init(
  true, 32, 0xEDB88320U,
).unwrap()

///|
pub fn tta_crc32(data : Bytes) -> UInt32 {
  av_crc(tta_crc_table, 0xFFFFFFFFU, data) ^ 0xFFFFFFFFU
}
