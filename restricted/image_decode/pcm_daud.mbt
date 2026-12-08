///|
/// D-Cinema PCM packing from FFmpeg 9.0.3 pcm.c (LGPL-2.1-or-later).
/// Each signed 16-bit sample occupies a 24-bit word with room for sync bits.
/// Moved to the restricted decoder package on 2026-12-08; the bit-reversal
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
/// Decode 24-bit D-Cinema words to signed 16-bit PCM, ignoring sync bits.
pub fn decode_pcm_daud(data : BytesView) -> Result[Array[Int32], String] {
  guard data.length() % 3 == 0 else { return Err("daud: incomplete PCM word") }
  Ok(
    Array::makei(data.length() / 3, i => {
      let pos = i * 3
      let middle = data[pos + 1].to_int()
      let low = reverse_byte_bits[((data[pos].to_int() & 15) << 4) |
        (middle >> 4)]
      let high = reverse_byte_bits[((middle & 15) << 4) |
        (data[pos + 2].to_int() >> 4)]
      ((high << 8) | low) << 16 >> 16
    }),
  )
}
