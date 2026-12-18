// Ported from FFmpeg n9.0.3 libavcodec/atrac3.c.
// Copyright (c) 2006-2008 Maxim Poliakovski and Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
priv suberror At3SyntaxError {
  At3SyntaxError(String)
}

///|
fn at3_read(bits : BitReader, width : Int32) -> Int32 raise At3SyntaxError {
  guard bits.bits_left() >= width else {
    raise At3SyntaxError("truncated sound unit")
  }
  bits.read(width).reinterpret_as_int()
}

///|
fn at3_mantissas(
  bits : BitReader,
  selector : Int32,
  clc : Bool,
  count : Int32,
) -> Array[Int32] raise At3SyntaxError {
  let width = at3_clc_width[selector]
  let result = Array::make(count, 0)
  let codes = if selector == 1 { count / 2 } else { count }
  for i in 0..<codes {
    let code = if clc {
      at3_read(bits, width)
    } else {
      let value = at3_books[selector - 1].decode(bits)
      guard bits.bits_left() >= 0 else {
        raise At3SyntaxError("truncated spectral code at bit \{bits.count()} of \{bits.size_bits()}")
      }
      value
    }
    if selector == 1 {
      let (a, b) = if clc {
        (at3_clc_pair[code >> 2], at3_clc_pair[code & 3])
      } else {
        at3_vlc_pairs[code]
      }
      result[2 * i] = a
      result[2 * i + 1] = b
    } else {
      result[i] = if clc { code << (32 - width) >> (32 - width) } else { code }
    }
  }
  result
}

///|
priv struct At3Tonal {
  start : Int32
  coefficients : Array[Float]
}

///|
fn at3_parse_tonal(
  bits : BitReader,
  bands : Int32,
) -> Array[At3Tonal] raise At3SyntaxError {
  let groups = at3_read(bits, 5)
  let components : Array[At3Tonal] = []
  if groups == 0 {
    return components
  }
  let mode = at3_read(bits, 2)
  guard mode != 2 else { raise At3SyntaxError("invalid tonal coding mode") }
  for _ in 0..<groups {
    let flags = []
    for _ in 0..<bands {
      flags.push(at3_read(bits, 1) == 1)
    }
    let count = at3_read(bits, 3) + 1
    let selector = at3_read(bits, 3)
    guard selector > 1 else { raise At3SyntaxError("invalid tonal selector") }
    let clc = if mode == 3 { at3_read(bits, 1) == 1 } else { mode == 1 }
    for b in 0..<(bands * 4) {
      if !flags[b / 4] {
        continue
      }
      let entries = at3_read(bits, 3)
      for _ in 0..<entries {
        guard components.length() < 64 else {
          raise At3SyntaxError("too many tonal components")
        }
        let scale = atrac_sf_table[at3_read(bits, 6)] * at3_inv_quant[selector]
        let start = b * 64 + at3_read(bits, 6)
        let values = at3_mantissas(bits, selector, clc, count.min(1024 - start))
        components.push({
          start,
          coefficients: values.map(v => {
            Float::from_double(v.to_double()) * scale
          }),
        })
      }
    }
  }
  components
}

///|
priv struct At3SoundUnit {
  spectrum : Array[Float]
  gain : Array[Array[(Int32, Int32)]]
  last_band : Int32
}

///|
fn at3_parse_unit(
  bits : BitReader,
  second : Bool,
) -> At3SoundUnit raise At3SyntaxError {
  let id = at3_read(bits, if second { 2 } else { 6 })
  guard id == (if second { 3 } else { 0x28 }) else {
    raise At3SyntaxError("invalid sound unit ID")
  }
  let bands = at3_read(bits, 2) + 1
  let gain : Array[Array[(Int32, Int32)]] = Array::makei(4, _ => [])
  for band in 0..<bands {
    let points = at3_read(bits, 3)
    let mut previous = -1
    for _ in 0..<points {
      let level = at3_read(bits, 4)
      let location = at3_read(bits, 5)
      guard location > previous else {
        raise At3SyntaxError("gain locations are out of order")
      }
      gain[band].push((location, level))
      previous = location
    }
  }
  let tones = at3_parse_tonal(bits, bands)
  let subbands = at3_read(bits, 5) + 1
  let clc = at3_read(bits, 1) == 1
  let selectors = []
  for _ in 0..<subbands {
    selectors.push(at3_read(bits, 3))
  }
  let scales : Array[Float] = Array::make(subbands, 0.0)
  for i in 0..<subbands {
    if selectors[i] != 0 {
      scales[i] = atrac_sf_table[at3_read(bits, 6)] *
        at3_inv_quant[selectors[i]]
    }
  }
  let spectrum : Array[Float] = Array::make(1024, 0.0)
  for i in 0..<subbands {
    let selector = selectors[i]
    if selector != 0 {
      let start = at3_subbands[i]
      let values = at3_mantissas(
        bits,
        selector,
        clc,
        at3_subbands[i + 1] - start,
      )
      for j in 0..<values.length() {
        spectrum[start + j] = Float::from_double(values[j].to_double()) *
          scales[i]
      }
    }
  }
  let mut last_band = (at3_subbands[subbands] - 1) >> 8
  for component in tones {
    for i in 0..<component.coefficients.length() {
      spectrum[component.start + i] += component.coefficients[i]
    }
    last_band = last_band.max(
      (component.start + component.coefficients.length() + 256) >> 8,
    )
  }
  { spectrum, gain, last_band, }
}
