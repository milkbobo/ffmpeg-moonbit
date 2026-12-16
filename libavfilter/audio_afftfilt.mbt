// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_afftfilt.c.
// Copyright (c) 2016 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: arbitrary frequency
// domain expressions over the float FFT, window and expression evaluator.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn afftfilt_sqrtf(x : Float) -> Float {
  Float::from_double(x.to_double().sqrt())
}

///|
/// `av_clip` on the integer a double converts to.
fn afftfilt_clip_index(x : Double, low : Int, high : Int) -> Int {
  let a = if x >= -2147483648.0 && x <= 2147483647.0 {
    x.to_int()
  } else {
    -2147483648
  }
  if a < low {
    low
  } else if a > high {
    high
  } else {
    a
  }
}

///|
/// `av_strtok` with `|`: consecutive delimiters are one and empty tokens
/// are skipped.
fn afftfilt_tokens(text : String) -> Array[String] {
  text
  .split("|")
  .filter(part => part.length() > 0)
  .map(part => part.to_owned())
  .collect()
}

///|
fn afftfilt_parse_expressions(
  text : String,
  channels : Int,
  const_names : Array[String],
  func2_names : Array[String],
) -> Result[Array[@libavutil.AvExpr], String] {
  let tokens = afftfilt_tokens(text)
  let exprs : Array[@libavutil.AvExpr] = []
  let mut last = "1"
  for ch in 0..<channels {
    let source = match tokens.get(ch) {
      Some(token) => {
        last = token
        token
      }
      None => last
    }
    match
      @libavutil.av_expr_parse(
        source,
        const_names~,
        func2_names~,
      ) {
      Ok(expr) => exprs.push(expr)
      Err(message) => return Err(message)
    }
  }
  Ok(exprs)
}

///|
/// Apply arbitrary expressions to each STFT bin (`afftfilt`). The input is
/// interleaved only in the sense of `samples` being planar PCM; each value
/// is narrowed to float as the filter's FLTP link does. `real` and `imag`
/// hold one expression per channel separated by `|`; channels beyond the
/// last expression reuse it. Expressions see `sr`, `b`, `nb`, `ch`, `chs`,
/// `pts`, `re`, `im` and the functions `real(x, ch)` / `imag(x, ch)`.
pub fn audio_afftfilt(
  samples : Array[Array[Double]],
  real~ : String = "re",
  imag~ : String = "im",
  win_size~ : Int32 = 4096,
  win_func~ : WindowFunc = WFUNC_HANNING,
  overlap~ : Float = Float::from_double(0.75),
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("afftfilt requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("afftfilt requires a positive sample rate")
  }
  guard win_size >= 16 && win_size <= 131072 else {
    return Err("afftfilt window size must be between 16 and 131072")
  }
  guard (win_size & (win_size - 1)) == 0 else {
    return Err("afftfilt window size must be a power of two")
  }
  guard overlap >= Float::from_double(0.0) &&
    overlap <= Float::from_double(1.0) else {
    return Err("afftfilt overlap must be between 0 and 1")
  }
  let channels = samples.length()
  let const_names : Array[String] = [
    "sr", "b", "nb", "ch", "chs", "pts", "re", "im",
  ]
  let func2_names : Array[String] = ["real", "imag"]
  let reals = match
    afftfilt_parse_expressions(real, channels, const_names, func2_names) {
    Ok(exprs) => exprs
    Err(message) => return Err(message)
  }
  let imags = match
    afftfilt_parse_expressions(imag, channels, const_names, func2_names) {
    Ok(exprs) => exprs
    Err(message) => return Err(message)
  }
  let (raw_window, default_overlap) = generate_window_func(win_size, win_func)
  let one = Float::from_double(1.0)
  let zero = Float::from_double(0.0)
  let mut overlap_value = overlap
  if overlap_value == one {
    overlap_value = default_overlap
  }
  let window_lut = Array::makei(win_size, i => {
    afftfilt_sqrtf(raw_window[i] / Float::from_int(win_size))
  })
  let hop_size = (Float::from_int(win_size) * (one - overlap_value)).to_int()
  guard hop_size > 0 else {
    return Err("afftfilt overlap leaves no samples per hop")
  }
  let f = afftfilt_sqrtf(one - overlap_value)
  // Each channel has its own transform context, as upstream's `fft[ch]`.
  let ffts = Array::makei(channels, _ => {
    @libavutil.AvTxFloat::init(kind=AvTxFFT, inv=false, len=win_size).unwrap()
  })
  let iffts = Array::makei(channels, _ => {
    @libavutil.AvTxFloat::init(kind=AvTxFFT, inv=true, len=win_size).unwrap()
  })
  let fft_ins = Array::makei(channels, _ => Array::make(2 * win_size, zero))
  let fft_outs = Array::makei(channels, _ => Array::make(2 * win_size, zero))
  let fft_temps = Array::makei(channels, _ => Array::make(2 * win_size, zero))
  let windows = Array::makei(channels, _ => Array::make(win_size, zero))
  let buffers = Array::makei(channels, _ => Array::make(win_size, zero))
  let outputs = Array::makei(channels, _ => {
    let plane : Array[Double] = []
    plane
  })
  let none_func1 = fn(_index : Int32, x : Double) -> Double { x }
  let num_channels = channels
  let func2 = fn(index : Int32, x : Double, ch : Double) -> Double {
    let ich = afftfilt_clip_index(ch, 0, num_channels - 1)
    let ix = afftfilt_clip_index(x, 0, (win_size / 2).to_int())
    if index == 0 {
      fft_outs[ich][2 * ix].to_double()
    } else {
      fft_outs[ich][2 * ix + 1].to_double()
    }
  }
  let values : Array[Double] = Array::make(8, 0.0)
  values[0] = sample_rate.to_double()
  values[2] = (win_size / 2).to_double()
  values[4] = channels.to_double()
  let offset = win_size - hop_size
  let mut start = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < hop_size { remaining } else { hop_size }
    for ch in 0..<channels {
      let src = windows[ch]
      for i in 0..<offset {
        src[i] = src[i + hop_size]
      }
      let input = samples[ch]
      for i in 0..<nb_samples {
        src[offset + i] = Float::from_double(input[start + i])
      }
      for i in nb_samples..<hop_size {
        src[offset + i] = zero
      }
      let fin = fft_ins[ch]
      for n in 0..<win_size {
        fin[2 * n] = src[n] * window_lut[n]
        fin[2 * n + 1] = zero
      }
    }
    for ch in 0..<channels {
      ffts[ch].run(fft_outs[ch], fft_ins[ch])
    }
    values[5] = start.to_double()
    for ch in 0..<channels {
      values[3] = ch.to_double()
      let temp = fft_temps[ch]
      for n in 0..=(win_size / 2) {
        values[1] = n.to_double()
        values[6] = fft_outs[ch][2 * n].to_double()
        values[7] = fft_outs[ch][2 * n + 1].to_double()
        let fr = reals[ch].eval(values, func1=none_func1, func2~)
        let fi = imags[ch].eval(values, func1=none_func1, func2~)
        temp[2 * n] = Float::from_double(fr)
        temp[2 * n + 1] = Float::from_double(fi)
      }
      let mut n = win_size / 2 + 1
      let mut x = win_size / 2 - 1
      while n < win_size {
        temp[2 * n] = temp[2 * x]
        temp[2 * n + 1] = -temp[2 * x + 1]
        n += 1
        x -= 1
      }
      iffts[ch].run(fft_outs[ch], temp)
      let buf = buffers[ch]
      for i in 0..<offset {
        buf[i] = buf[i + hop_size]
      }
      for i in offset..<win_size {
        buf[i] = zero
      }
      let transformed = fft_outs[ch]
      for i in 0..<win_size {
        let scaled = transformed[2 * i] * window_lut[i] * f
        buf[i] = buf[i] + scaled
      }
    }
    for ch in 0..<channels {
      let buf = buffers[ch]
      let out = outputs[ch]
      for i in 0..<nb_samples {
        out.push(buf[i].to_double())
      }
    }
    start += nb_samples
  }
  Ok(outputs)
}
