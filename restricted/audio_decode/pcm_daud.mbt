///|
/// D-Cinema PCM packing from FFmpeg 9.0.3 pcm.c (LGPL-2.1-or-later).
/// Copyright (c) 2001 Fabrice Bellard
/// Each signed 16-bit sample occupies a 24-bit word with room for sync bits.
/// Moved to the restricted audio_decode package on 2026-12-08; uses
/// `reverse_byte_bits` from `dsd.mbt` in the same package.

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
