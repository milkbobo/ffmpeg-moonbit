// Moved to the restricted shared package on 2026-12-08.
///|
/// Lagged Fibonacci PRNG (`AVLFG`), ported from FFmpeg `libavutil/lfg.c`
/// (LGPL-2.1-or-later). Generic arithmetic reused by AC-3, AMR-WB and Cook.
/// Copyright (c) 2008 Michael Niedermayer
pub struct Ac3Lfg {
  state : FixedArray[UInt32]
  mut index : Int32
}

///|
/// `av_lfg_init(c, seed)`.
pub fn ac3_lfg_new(seed : UInt32) -> Ac3Lfg {
  let state = FixedArray::make(64, 0U)
  let tmp : Array[Byte] = Array::make(16, b'\x00')
  let mut i = 8
  while i < 64 {
    tmp[0] = (seed & 0xFFU).to_byte()
    tmp[1] = ((seed >> 8) & 0xFFU).to_byte()
    tmp[2] = ((seed >> 16) & 0xFFU).to_byte()
    tmp[3] = ((seed >> 24) & 0xFFU).to_byte()
    tmp[4] = i.to_byte()
    let digest = FixedArray::make(16, b'\x00')
    av_md5_sum(digest, Bytes::from_array(tmp), 16)
    for k = 0; k < 16; k = k + 1 {
      tmp[k] = digest[k]
    }
    for w = 0; w < 4; w = w + 1 {
      let p = w * 4
      state[i + w] = tmp[p].to_uint() |
        (tmp[p + 1].to_uint() << 8) |
        (tmp[p + 2].to_uint() << 16) |
        (tmp[p + 3].to_uint() << 24)
    }
    i = i + 4
  }
  { state, index: 0, }
}

///|
/// `av_lfg_get`.
pub fn Ac3Lfg::get(self : Ac3Lfg) -> UInt32 {
  let a = self.state[(self.index - 24) & 63] +
    self.state[(self.index - 55) & 63]
  self.state[self.index & 63] = a
  self.index = self.index + 1
  a
}
