///|
/// Siren MLT synthesis. The inverse MDCT is evaluated directly with double
/// accumulation and f32 storage; the overlap window follows the C operation
/// order. The FATE sample differs from FFmpeg by at most 1 s16 LSB.

///|
fn SirenDecoder::synthesize(self : SirenDecoder) -> Array[Double] {
  let half = siren_frame_size / 2
  let phase = 3.14159265358979323846 / (4.0 * siren_frame_size.to_double())
  for i in 0..<half {
    let angle_down = phase * (4 * half - 2 * i - 1).to_double()
    let angle_up = phase * (3 * siren_frame_size + 2 * i + 1).to_double()
    let mut sum_down = 0.0
    let mut sum_up = 0.0
    for j in 0..<siren_frame_size {
      let angle = (2 * j + 1).to_double()
      sum_down += self.imdct_in[j] * @math.cos(angle * angle_down)
      sum_up += self.imdct_in[j] * @math.cos(angle * angle_up)
    }
    self.imdct_out[i] = siren_f32(sum_down * self.tx_scale)
    self.imdct_out[half + i] = siren_f32(-sum_up * self.tx_scale)
  }
  let samples = Array::make(siren_frame_size, 0.0)
  for k in 0..<half {
    let reverse = half - 1 - k
    // The C call pre-shifts src0 by half, and vector_fmul_window shifts it again.
    let previous = self.imdct_prev[half + k]
    let transformed = self.imdct_out[reverse]
    let window_forward = self.window[k]
    let window_reverse = self.window[half + reverse]
    samples[k] = siren_sub(
      siren_mul(previous, window_reverse),
      siren_mul(transformed, window_forward),
    )
    samples[half + reverse] = siren_add(
      siren_mul(previous, window_forward),
      siren_mul(transformed, window_reverse),
    )
  }
  samples
}
