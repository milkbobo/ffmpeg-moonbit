// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/aeval.c.
// Copyright (c) 2011 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-15: the `aeval` audio
// filter (the `aevalsrc` audio source is not used by `decode-audio --af`).
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
const AEVAL_VAR_CH : Int = 0

///|
const AEVAL_VAR_N : Int = 1

///|
const AEVAL_VAR_NB_IN_CHANNELS : Int = 2

///|
const AEVAL_VAR_NB_OUT_CHANNELS : Int = 3

///|
const AEVAL_VAR_T : Int = 4

///|
const AEVAL_VAR_S : Int = 5

///|
fn aeval_var_names() -> Array[String] {
  ["ch", "n", "nb_in_channels", "nb_out_channels", "t", "s"]
}

///|
/// Parse a layout name, channel list, mask or `Nc` spelling as
/// `av_channel_layout_from_string` accepts it.
fn aeval_parse_layout(name : String) -> (UInt32, Int)? {
  match av_channel_list_from_string(name) {
    Some(bits) => {
      if bits.is_empty() {
        return None
      }
      let mut mask = 0U
      for bit in bits {
        if bit < 0 || bit >= 32 {
          return None
        }
        mask = mask | (1U << bit)
      }
      Some((mask, bits.length()))
    }
    None => None
  }
}

///|
fn aeval_parse_expressions(
  tokens : Array[String],
) -> Result[Array[@libavutil.AvExpr], String] {
  let expressions = []
  for token in tokens {
    match
      @libavutil.av_expr_parse(
        token,
        const_names=aeval_var_names(),
        func1_names=["val"],
      ) {
      Ok(expr) => expressions.push(expr)
      Err(message) => return Err(message)
    }
  }
  Ok(expressions)
}

///|
/// Apply the `aeval` filter to planar PCM. `exprs` is the `|`-separated list
/// of expressions; variables are `ch`, `n`, `nb_in_channels`,
/// `nb_out_channels`, `t` and `s`, and the function `val(ch)` reads an input
/// channel with upstream's clamping. `channel_layout` is empty to guess the
/// default layout from the expression count, `"same"` to keep the input
/// layout, or a layout name/list/mask/`Nc`. Returns the new planes and their
/// channel mask; the input planes are not modified.
pub fn audio_aeval(
  samples : Array[Array[Double]],
  exprs~ : String,
  channel_layout~ : String = "",
  input_mask~ : UInt32 = 0U,
  sample_rate~ : Int32,
) -> Result[(Array[Array[Double]], UInt32), String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("aeval requires equally sized PCM planes")
  }
  let nb_in_channels = samples.length()
  guard nb_in_channels > 0 else {
    return Err("aeval requires at least one input channel")
  }
  guard sample_rate > 0 else {
    return Err("aeval requires a positive sample rate")
  }

  let tokens : Array[String] = []
  for token in exprs.split("|") {
    if !token.is_empty() {
      tokens.push(token.to_owned())
    }
  }
  guard tokens.length() > 0 else {
    return Err("Channels expressions list is empty")
  }

  let mut out_channels = 0
  let mut out_mask = 0U
  let mut expected = -1
  if channel_layout == "same" {
    expected = nb_in_channels
    out_channels = nb_in_channels
    out_mask = input_mask
  } else if channel_layout == "" {
    out_channels = tokens.length()
  } else {
    guard aeval_parse_layout(channel_layout) is Some(value) else {
      return Err("Invalid channel layout: \{channel_layout}")
    }
    let (mask, count) = value
    out_mask = mask
    out_channels = count
    expected = count
  }
  guard out_channels > 0 else {
    return Err("Invalid number of channels '\{out_channels}' provided")
  }
  if expected > 0 {
    if tokens.length() > expected {
      return Err(
        "Mismatch between the specified number of channel expressions '\{tokens.length()}' " +
        "and the number of expected output channels '\{expected}' for the specified channel layout",
      )
    }
    while tokens.length() < expected {
      tokens.push(tokens[tokens.length() - 1])
    }
  } else if channel_layout == "" {
    out_mask = av_channel_layout_default(out_channels)
  }
  let expressions = match aeval_parse_expressions(tokens) {
    Ok(value) => value
    Err(message) => return Err(message)
  }

  let output : Array[Array[Double]] = Array::makei(
    out_channels,
    _ => Array::make(length, 0.0),
  )
  let var_values = Array::make(6, 0.0)
  var_values[AEVAL_VAR_NB_IN_CHANNELS] = nb_in_channels.to_double()
  var_values[AEVAL_VAR_NB_OUT_CHANNELS] = out_channels.to_double()
  var_values[AEVAL_VAR_S] = sample_rate.to_double()
  let channel_values : Array[Double] = Array::make(nb_in_channels, 0.0)
  let val_func = fn(_index : Int32, x : Double) -> Double {
    let truncated = x.trunc()
    let idx = if !(truncated >= 0.0) ||
      truncated >= nb_in_channels.to_double() {
      nb_in_channels - 1
    } else {
      let i = truncated.to_int()
      if i >= nb_in_channels {
        nb_in_channels - 1
      } else {
        i
      }
    }
    channel_values[idx]
  }
  for i in 0..<length {
    var_values[AEVAL_VAR_N] = i.to_double()
    var_values[AEVAL_VAR_T] = i.to_double() / sample_rate.to_double()
    for channel in 0..<nb_in_channels {
      channel_values[channel] = samples[channel][i]
    }
    for j in 0..<out_channels {
      var_values[AEVAL_VAR_CH] = j.to_double()
      output[j][i] = expressions[j].eval(var_values, func1=val_func)
    }
  }
  Ok((output, out_mask))
}
