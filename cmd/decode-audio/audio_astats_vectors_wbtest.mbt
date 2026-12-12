// Reference statistics of a deterministic 16-bit signal, produced by
// scratch/vd/gen_astats_vec.py from the n9.0.3 binary.

///|
fn astats_vec_signal() -> Array[Array[Double]] {
  let left = Array::make(2400, 0.0)
  let right = Array::make(2400, 0.0)
  let mut a = 12345L
  let mut b = 777L
  let mut previous = 0L
  for n in 0..<2400 {
    a = (a * 1103515245L + 12345L) & 0x7fffffffL
    left[n] = (((a >> 8) & 0xffffL) - 32768L).to_double() / 32768.0
    b = (b * 214013L + 2531011L) & 0x7fffffffL
    let mut v = (((b >> 16) % 97L) - 48L) * 600L
    v = if v < -32768L { -32768L } else if v > 32767L { 32767L } else { v }
    if n % 500 < 100 {
      v = 0L
    }
    if n % 7 == 0 && n != 0 {
      v = previous
    }
    previous = v
    right[n] = v.to_double() / 32768.0
  }
  [left, right]
}

///|
test "astats vector 1" {
  let lines = @avfilter.audio_astats(
    astats_vec_signal(),
    S16,
    8000,
    length=0.05, measure_perchannel=0xffffffffffffffffUL, measure_overall=0xffffffffffffffffUL,
  )
  let text = lines.map(fn(line) {
    match line.value {
      None => line.text
      Some(@avfilter.Fixed(v)) => "\{line.text}\{pcm_fixed_any(v, 6)}"
      Some(@avfilter.Count(n)) => "\{line.text}\{n}"
      Some(@avfilter.Depth(a, b, c, d)) =>
        "\{line.text}\{a}/\{b}/\{c}/\{d}"
    }
  })
  let expected : Array[String] = [
    "Channel: 1",
    "DC offset: 0.007859",
    "Min level: -32744.000000",
    "Max level: 32765.000000",
    "Min difference: 8.000000",
    "Max difference: 63769.000000",
    "Mean difference: 21982.408920",
    "RMS difference: 26761.038211",
    "Peak level dB: -0.000530",
    "RMS level dB: -4.824244",
    "RMS peak dB: -4.862594",
    "RMS through dB: -6.539602",
    "Crest factor: 1.742552",
    "Flat factor: 0.000000",
    "Peak count: 2",
    "Abs Peak count: 1",
    "Noise floor dB: -0.045980",
    "Noise floor count: 31",
    "Entropy: 0.841876",
    "Bit depth: 15/16/16/16",
    "Dynamic range: 76.328803",
    "Zero crossings: 1219",
    "Zero crossings rate: 0.507917",
    "Channel: 2",
    "DC offset: 0.016030",
    "Min level: -28800.000000",
    "Max level: 28800.000000",
    "Min difference: 0.000000",
    "Max difference: 55800.000000",
    "Mean difference: 13665.193831",
    "RMS difference: 20054.153446",
    "Peak level dB: -1.120884",
    "RMS level dB: -6.775681",
    "RMS peak dB: -6.271031",
    "RMS through dB: -8.612005",
    "Crest factor: 1.917520",
    "Flat factor: 1.548244",
    "Peak count: 41",
    "Abs Peak count: 41",
    "Noise floor dB: -12.466842",
    "Noise floor count: 1",
    "Entropy: 0.392996",
    "Bit depth: 12/13/13/13",
    "Dynamic range: 39.645425",
    "Zero crossings: 831",
    "Zero crossings rate: 0.346250",
    "Overall",
    "DC offset: 0.016030",
    "Min level: -32744.000000",
    "Max level: 32765.000000",
    "Min difference: 0.000000",
    "Max difference: 63769.000000",
    "Mean difference: 17823.801376",
    "RMS difference: 23646.587878",
    "Peak level dB: -0.000530",
    "RMS level dB: -5.691266",
    "RMS peak dB: -4.862594",
    "RMS through dB: -8.612005",
    "Flat factor: 1.482034",
    "Peak count: 21.500000",
    "Abs Peak count: 21.000000",
    "Noise floor dB: -0.045980",
    "Noise floor count: 16.000000",
    "Entropy: 0.617436",
    "Bit depth: 15/16/16/16",
    "Number of samples: 2400",
  ]
  assert_eq(text, expected)
}

///|
test "astats vector 2" {
  let lines = @avfilter.audio_astats(
    astats_vec_signal(),
    S16,
    8000,
    length=0.2, measure_perchannel=0xffffffffffffffffUL, measure_overall=0xffffffffffffffffUL,
  )
  let text = lines.map(fn(line) {
    match line.value {
      None => line.text
      Some(@avfilter.Fixed(v)) => "\{line.text}\{pcm_fixed_any(v, 6)}"
      Some(@avfilter.Count(n)) => "\{line.text}\{n}"
      Some(@avfilter.Depth(a, b, c, d)) =>
        "\{line.text}\{a}/\{b}/\{c}/\{d}"
    }
  })
  let expected : Array[String] = [
    "Channel: 1",
    "DC offset: 0.007859",
    "Min level: -32744.000000",
    "Max level: 32765.000000",
    "Min difference: 8.000000",
    "Max difference: 63769.000000",
    "Mean difference: 21982.408920",
    "RMS difference: 26761.038211",
    "Peak level dB: -0.000530",
    "RMS level dB: -4.824244",
    "RMS peak dB: -5.976101",
    "RMS through dB: -6.806541",
    "Crest factor: 1.742552",
    "Flat factor: 0.000000",
    "Peak count: 2",
    "Abs Peak count: 1",
    "Noise floor dB: -0.003712",
    "Noise floor count: 145",
    "Entropy: 0.841876",
    "Bit depth: 15/16/16/16",
    "Dynamic range: 76.328803",
    "Zero crossings: 1219",
    "Zero crossings rate: 0.507917",
    "Channel: 2",
    "DC offset: 0.016030",
    "Min level: -28800.000000",
    "Max level: 28800.000000",
    "Min difference: 0.000000",
    "Max difference: 55800.000000",
    "Mean difference: 13665.193831",
    "RMS difference: 20054.153446",
    "Peak level dB: -1.120884",
    "RMS level dB: -6.775681",
    "RMS peak dB: -7.777867",
    "RMS through dB: -8.973739",
    "Crest factor: 1.917520",
    "Flat factor: 1.548244",
    "Peak count: 41",
    "Abs Peak count: 41",
    "Noise floor dB: -inf",
    "Noise floor count: 51",
    "Entropy: 0.392996",
    "Bit depth: 12/13/13/13",
    "Dynamic range: 39.645425",
    "Zero crossings: 831",
    "Zero crossings rate: 0.346250",
    "Overall",
    "DC offset: 0.016030",
    "Min level: -32744.000000",
    "Max level: 32765.000000",
    "Min difference: 0.000000",
    "Max difference: 63769.000000",
    "Mean difference: 17823.801376",
    "RMS difference: 23646.587878",
    "Peak level dB: -0.000530",
    "RMS level dB: -5.691266",
    "RMS peak dB: -5.976101",
    "RMS through dB: -8.973739",
    "Flat factor: 1.482034",
    "Peak count: 21.500000",
    "Abs Peak count: 21.000000",
    "Noise floor dB: -0.003712",
    "Noise floor count: 98.000000",
    "Entropy: 0.617436",
    "Bit depth: 15/16/16/16",
    "Number of samples: 2400",
  ]
  assert_eq(text, expected)
}

///|
test "astats vector 3" {
  let lines = @avfilter.audio_astats(
    astats_vec_signal(),
    S16,
    8000,
    length=0.05, measure_perchannel=(1UL << 1) | (1UL << 2), measure_overall=1UL << 7,
  )
  let text = lines.map(fn(line) {
    match line.value {
      None => line.text
      Some(@avfilter.Fixed(v)) => "\{line.text}\{pcm_fixed_any(v, 6)}"
      Some(@avfilter.Count(n)) => "\{line.text}\{n}"
      Some(@avfilter.Depth(a, b, c, d)) =>
        "\{line.text}\{a}/\{b}/\{c}/\{d}"
    }
  })
  let expected : Array[String] = [
    "Channel: 1",
    "Min level: -32744.000000",
    "Max level: 32765.000000",
    "Channel: 2",
    "Min level: -28800.000000",
    "Max level: 28800.000000",
    "Overall",
    "Peak level dB: -0.000530",
  ]
  assert_eq(text, expected)
}
