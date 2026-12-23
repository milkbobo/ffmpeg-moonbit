///|
/// WMA encoding sanity tests.

///|
///|
test "wma encoding: rejects invalid inputs and produces xWMA output" {
  let pcm = Bytes::makei(16 * 2 * 2, i => ((i * 37) & 0xff).to_byte())
  let wav = require(
    @wav_encoder.pcm_wav_write({
      channels: 2,
      sample_rate: 44100,
      bits_per_sample: 16,
      samples: pcm[:],
    }),
  )
  let out = wav_to_wma(wav, 2, 128000)
  assert_true(out.has_prefix(b"RIFF"))
  assert_eq(out[8:12], b"XWMA")
  try wav_to_wma(wav, 3, 128000) catch {
    _ => ()
  } noraise {
    _ => fail("expected WMA v3 to be rejected")
  }
  try wav_to_wma(wav, 2, 8000) catch {
    _ => ()
  } noraise {
    _ => fail("expected too-low bitrate to be rejected")
  }
}