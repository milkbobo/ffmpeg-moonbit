// Reference values of the deterministic 16-bit signal of the astats
// vectors, produced by scratch/vd/gen_astats_vec.py and scanned by the
// n9.0.3 binary.

///|
test "replaygain vector" {
  // The reference reports `track_gain = -16.20 dB` and
  // `track_peak = 0.999908` for this signal at 8000 Hz.
  let (gain, peak) =
    @avfilter.audio_replaygain(astats_vec_signal(), 8000).unwrap()
  let sign = if gain < Float::from_double(0.0) { "" } else { "+" }
  assert_eq("track_gain = \{sign}\{pcm_fixed(gain.to_double(), 2)} dB", "track_gain = -16.20 dB")
  assert_eq("track_peak = \{pcm_fixed(peak.to_double(), 6)}", "track_peak = 0.999908")
}
