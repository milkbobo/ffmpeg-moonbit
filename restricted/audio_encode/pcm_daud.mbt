///|
/// D-Cinema PCM packing from FFmpeg 9.0.3 pcm.c (LGPL-2.1-or-later).
/// Copyright (c) 2001 Fabrice Bellard
/// Each signed 16-bit sample occupies a 24-bit word with room for sync bits.
/// Moved to the restricted encoder package on 2026-12-08; the bit-reversal
/// table is copied from `dsd.mbt`, which stays in the full build.

///|
let reverse_byte_bits : FixedArray[Int32] = FixedArray::makei(256, byte => {
  let mut b = byte
  b = ((b & 0x55) << 1) | ((b >> 1) & 0x55)
  b = ((b & 0x33) << 2) | ((b >> 2) & 0x33)
  b = ((b & 0x0f) << 4) | ((b >> 4) & 0x0f)
  b
})

///|
/// D-Cinema PCM packing: each signed 16-bit sample occupies a 24-bit word.
pub fn encode_pcm_daud(samples : ArrayView[Int32]) -> Bytes {
  let out : Array[Byte] = Array(capacity=samples.length() * 3)
  for sample in samples {
    let low = reverse_byte_bits[sample & 0xff]
    let high = reverse_byte_bits[(sample >> 8) & 0xff]
    out.push((low >> 4).to_byte())
    out.push(((low << 4) | (high >> 4)).to_byte())
    out.push((high << 4).to_byte())
  }
  Bytes::from_array(out)
}
