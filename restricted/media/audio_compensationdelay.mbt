// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_compensationdelay.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald
// Johansen, Vladimir Sadovnikov and others
// Copyright (c) 2015 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: delay a complete
// planar PCM buffer by the sound travel time of the configured distance,
// in the double precision the upstream filter negotiates.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Audio compensation delay line: mix the dry input with the same signal
/// delayed by the time sound needs for the given distance at the given air
/// temperature. The delay reads zero-filled history before the first
/// sample.
pub fn audio_compensationdelay(
  samples : Array[Array[Double]],
  mm~ : Int = 0,
  cm~ : Int = 0,
  m~ : Int = 0,
  dry~ : Double = 0.0,
  wet~ : Double = 1.0,
  temp~ : Int = 20,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("compensationdelay requires equally sized PCM planes")
  }
  // COMP_DELAY_SOUND_FRONT_DELAY(temp), the seconds sound needs per cm.
  let speed_km_h = 1.85325 * (643.95 * ((temp.to_double() + 273.15) / 273.15).sqrt())
  let speed_cm_s = speed_km_h * (1000.0 * 100.0) / (60.0 * 60.0)
  let front_delay = 1.0 / speed_cm_s
  // The distance converts to whole samples; upstream stores it in an
  // unsigned, so the double product truncates.
  let delay = (m.to_double() * 100.0 + cm.to_double() * 1.0 + mm.to_double() * 0.1) *
    front_delay *
    sample_rate.to_double()
  guard delay >= 0.0 && delay < 9223372036854775808.0 else {
    return Err("compensationdelay delay is out of range")
  }
  let delay = delay.to_int64()
  let back = delay.to_int()
  Ok(
    samples.map(plane => {
      plane.mapi((n, sample) => {
        let past = if n >= back { plane[n - back] } else { 0.0 }
        dry * sample + wet * past
      })
    }),
  )
}
