// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// 9.0.3: the SV7 header's last-frame length cannot exceed the frame size
/// (32 bands x 36 samples = 1152).
test "MPC7: last frame length above 1152 is rejected" {
  let bad : Array[Byte] = Array::make(16, 0)
  // bits 97..107 (last_samples) all ones = 2047
  bad[12] = 254
  bad[13] = 240
  assert_true(
    Mpc7Decoder::new(mpc7_word_swap(Bytes::from_array(bad))) is Err(_),
  )
  let good : Array[Byte] = Array::make(16, 0)
  // bits 97..107 = 10010000000 = 1152
  good[12] = 144
  assert_true(
    Mpc7Decoder::new(mpc7_word_swap(Bytes::from_array(good))) is Ok(_),
  )
}
