// Moved to the restricted shared package on 2026-12-08.
///|
/// `ff_kbd_window_init` (`libavcodec/kbdwin.c`): the Kaiser-Bessel-derived
/// window of `n` points with sharpness `alpha`, through `av_bessel_i0`.
/// Upstream libavcodec/kbdwin.c carries no copyright line (LGPL-2.1-or-later only).
/// Original FFmpeg code is LGPL-2.1-or-later.
pub fn kbd_window(alpha : Double, n : Int32) -> Array[Double] {
  let half = n / 2
  let temp : Array[Double] = Array::make(half + 1, 0.0)
  let pi = 3.14159265358979323846
  let alpha2 = 4.0 * (alpha * pi / n.to_double()) * (alpha * pi / n.to_double())
  let mut scale = 0.0
  for i = 0; i <= half; i = i + 1 {
    let t = i.to_double() * (n - i).to_double() * alpha2
    temp[i] = av_bessel_i0(t.sqrt())
    let w = if i > 0 && i < half { 2.0 } else { 1.0 }
    scale = scale + temp[i] * w
  }
  scale = 1.0 / (scale + 1.0)
  let win : Array[Double] = Array::make(n, 0.0)
  let mut sum = 0.0
  for i = 0; i <= half; i = i + 1 {
    sum = sum + temp[i]
    win[i] = (sum * scale).sqrt()
  }
  for i = half + 1; i < n; i = i + 1 {
    sum = sum + temp[n - i]
    win[i] = (sum * scale).sqrt()
  }
  win
}
