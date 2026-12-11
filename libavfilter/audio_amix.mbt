// Audio mixing and EOF normalization adapted from FFmpeg n9.0.3 libavfilter/af_amix.c.
// Copyright (c) 2012 Justin Ruggles <justin.ruggles@gmail.com>.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub(all) enum AudioMixDuration {
  Longest
  Shortest
  First
}

///|
pub(all) struct AudioMixOptions {
  mut duration : AudioMixDuration
  mut weights : Array[Double]
  mut dropout_transition : Double
  mut normalize : Bool
}

///|
pub fn AudioMixOptions::new() -> AudioMixOptions {
  {
    duration: Longest,
    weights: [1.0],
    dropout_transition: 2.0,
    normalize: true,
  }
}

///|
/// Mix aligned planar PCM inputs with a common sample rate and layout.
/// Missing weights repeat the last supplied weight. With normalization,
/// the active absolute weights set the gain divisor, and negative weights
/// invert the input. Without normalization, weights are applied by magnitude.
/// Gain moves along the EOF transition once per PCM sample. FFmpeg updates
/// the gain once per output frame.
///
/// ```mbt check
/// test {
///   let options = @libavfilter.AudioMixOptions::new()
///   let mixed = options.apply([[[0.25]], [[0.75]]], sample_rate=48000).unwrap()
///   assert_eq(mixed, [[0.5]])
/// }
/// ```
pub fn AudioMixOptions::apply(
  self : AudioMixOptions,
  inputs : Array[Array[Array[Double]]],
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard inputs.get(0) is Some(first) &&
    !first.is_empty() &&
    inputs.length() <= 32767 &&
    sample_rate > 0 else {
    return Err("amix: expected 1 to 32767 inputs and a positive sample rate")
  }
  guard self.dropout_transition >= 0.0 &&
    self.dropout_transition <= 2147483647.0 else {
    return Err("amix: invalid dropout transition")
  }
  let channels = first.length()
  let lengths = []
  for input in inputs {
    guard input.length() == channels else {
      return Err("amix: all inputs must have the same channel count")
    }
    let length = input[0].length()
    guard input.all(plane => plane.length() == length) else {
      return Err("amix: each input must have equally sized planes")
    }
    lengths.push(length)
  }
  guard !self.weights.is_empty() && self.weights.length() <= inputs.length() else {
    return Err("amix: expected between one weight and one weight per input")
  }
  let weights = Array::makei(inputs.length(), i => {
    let weight = self.weights[i.min(self.weights.length() - 1)]
    Float::from_double(weight).to_double()
  })
  let mut total_weight : Float = 0.0
  for weight in weights {
    total_weight += Float::from_double(weight.abs())
  }
  guard total_weight.to_double().is_finite() else {
    return Err("amix: weights must have a finite float32 sum")
  }
  let length = match self.duration {
    First => lengths[0]
    Longest => lengths.fold(init=0, (longest, size) => longest.max(size))
    Shortest =>
      lengths.fold(init=lengths[0], (shortest, size) => shortest.min(size))
  }
  let output : Array[Array[Double]] = Array::makei(channels, _ => {
    Array::make(length, 0.0)
  })
  let transition_samples = self.dropout_transition * sample_rate.to_double()
  let divisor_step = if transition_samples == 0.0 {
    0.0
  } else {
    total_weight.to_double() /
    (inputs.length().to_double() * transition_samples)
  }

  let mut start = 0
  let mut divisor = total_weight.to_double()
  while start < length {
    let active = []
    let mut end = length
    let mut weight_sum : Float = 0.0
    for i, input_length in lengths {
      if start < input_length {
        active.push(i)
        end = end.min(input_length)
        weight_sum += Float::from_double(weights[i].abs())
      }
    }
    let target = weight_sum.to_double()
    if transition_samples == 0.0 {
      divisor = target
    }
    let scale : Array[Float] = Array::make(inputs.length(), 0.0)
    for sample in start..<end {
      if self.normalize && divisor > target {
        divisor = (divisor - divisor_step).max(target)
      }
      for i in active {
        scale[i] = Float::from_double(
          if !self.normalize {
            weights[i].abs()
          } else if divisor > 0.0 {
            weights[i] / divisor
          } else {
            0.0
          },
        )
      }
      for ch in 0..<channels {
        let mut sum : Float = 0.0
        for i in active {
          if scale[i] != 0.0 {
            let value = Float::from_double(inputs[i][ch][sample])
            // Round the multiply-accumulate once as in FFmpeg's FMA path.
            sum = Float::from_double(
              value.to_double() * scale[i].to_double() + sum.to_double(),
            )
          }
        }
        output[ch][sample] = sum.to_double()
      }
    }
    start = end
  }
  Ok(output)
}
