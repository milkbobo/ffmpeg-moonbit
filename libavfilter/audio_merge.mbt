// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_amerge.c and
// libavfilter/af_join.c.
// Copyright (c) 2011-2012 Mina Naguib <mina@minaguib.com> (af_amerge.c).
// Copyright (c) 2012 Marton Balint <blintmarton@gmail.com> (af_join.c).
// MoonBit port by the project contributors, 2026-12-11: combine complete
// planar PCM buffers; the filters copy samples, so no arithmetic is involved.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR THE PARTICULAR PURPOSE.

///|
/// How `amerge` names the channels of its output.
pub(all) enum AudioMergeLayout {
  /// Keep distinct input channels in place and order them by channel id;
  /// overlapping ids fall back to the default layout of the channel count.
  Legacy
  /// Leave the output layout unspecified.
  Reset
  /// Keep the concatenation order and use the input ids when distinct.
  Normal
}

///|
let merge_channel_names : ReadOnlyArray[String] = [
  "FL", "FR", "FC", "LFE", "BL", "BR", "FLC", "FRC", "BC", "SL", "SR", "TC", "TFL",
  "TFC", "TFR", "TBL", "TBC", "TBR",
]

///|
/// The first position of `value` in `items`, -1 if absent.
fn merge_index(items : ArrayView[Int], value : Int) -> Int {
  let position = items.search(value)
  if position is Some(index) { index } else { -1 }
}

///|
/// The channel ids of a layout in index order; -1 marks a channel without a
/// known id.
fn merge_channel_ids(mask : UInt32, channels : Int) -> Array[Int] {
  Array::makei(channels, index => {
    if mask == 0U {
      -1
    } else {
      let mut seen = -1
      let mut bit = 0
      let mut found = -1
      while bit < 32 && found < 0 {
        if ((mask >> bit) & 1U) == 1U {
          seen += 1
          if seen == index {
            found = bit
          }
        }
        bit += 1
      }
      found
    }
  })
}

///|
fn merge_check(
  inputs : Array[Array[Array[Double]]],
  masks : ArrayView[UInt32],
) -> Result[Int, String] {
  guard inputs.get(0) is Some(first) &&
    !first.is_empty() &&
    inputs.length() <= 64 &&
    masks.length() == inputs.length() else {
    return Err("expected up to 64 inputs, each with a channel layout")
  }
  let mut channels = 0
  for input in inputs {
    guard !input.is_empty() else {
      return Err("each input must have at least one channel")
    }
    let size = input[0].length()
    guard input.all(plane => plane.length() == size) else {
      return Err("each input must have equally sized planes")
    }
    channels += input.length()
  }
  if channels > 64 {
    return Err("too many channels (max 64)")
  }
  Ok(channels)
}

///|
/// Whether the channel ids of the inputs rise; FFmpeg only describes such a
/// layout as a native one.
fn merge_ids_rise(ids : Array[Int]) -> Bool {
  let mut previous = -1
  for id in ids {
    if id <= previous {
      return false
    }
    previous = id
  }
  true
}

///|
/// Merge several streams into one multi-channel stream by concatenating
/// their channels. Each input pairs its planes with a channel mask, 0 for
/// an unknown layout. The output lasts as long as the shortest input and
/// comes with its channel mask.
///
/// ```mbt check
/// test {
///   // Mono is the front center, so it lands after the stereo pair.
///   let (merged, mask) = @libavfilter.audio_merge(
///     [[[0.25, 0.5]], [[0.75, -0.5], [-0.125, 0.0]]],
///     masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_STEREO],
///   ).unwrap()
///   assert_eq(merged, [[0.75, -0.5], [-0.125, 0.0], [0.25, 0.5]])
///   assert_eq(mask, 0x7U)
/// }
/// ```
pub fn audio_merge(
  inputs : Array[Array[Array[Double]]],
  masks~ : ArrayView[UInt32],
  layout~ : AudioMergeLayout = Legacy,
) -> Result[(Array[Array[Double]], UInt32), String] {
  let channels = match merge_check(inputs, masks) {
    Ok(channels) => channels
    Err(error) => return Err("amerge: " + error)
  }
  let ids = []
  for i, input in inputs {
    for id in merge_channel_ids(masks[i], input.length()) {
      ids.push(id)
    }
  }
  let mut out_mask = 0U
  for id in ids {
    if id >= 0 {
      out_mask = out_mask | (1U << id)
    }
  }
  // routes[input channel] is the output channel it lands in.
  let routes = Array::makei(channels, index => index)
  let distinct = out_mask.popcnt() == channels
  match layout {
    Reset => out_mask = 0U
    Normal =>
      // FFmpeg describes the output as a native layout only when the
      // channel ids rise; otherwise it stays a custom layout without a
      // mask.
      if !merge_ids_rise(ids) {
        out_mask = 0U
      }
    Legacy =>
      if distinct {
        let mut next = 0
        for bit in 0..<32 {
          if ((out_mask >> bit) & 1U) == 1U {
            let position = merge_index(ids, bit)
            if position >= 0 {
              routes[position] = next
            }
            next += 1
          }
        }
      } else {
        out_mask = av_channel_layout_default(channels.to_int())
        if out_mask == 0U && channels > 0 {
          out_mask = if channels >= 32 {
            0xffffffffU
          } else {
            (1U << channels) - 1U
          }
        }
      }
  }
  let mut length = inputs[0][0].length()
  for input in inputs {
    length = length.min(input[0].length())
  }
  let output = Array::make(channels, [])
  let mut index = 0
  for input in inputs {
    for plane in input {
      output[routes[index]] = plane[:length].to_owned()
      index += 1
    }
  }
  Ok((output, out_mask))
}

///|
/// One `join` mapping: an input stream and one of its channels, named
/// (`FR`) or by index (`1`).
pub(all) struct AudioJoinMap {
  input : Int32
  channel : String
  output : String
}

///|
fn merge_channel_from_name(name : String) -> Int {
  let position = merge_channel_names.search(name.to_upper())
  if position is Some(index) { index } else { -1 }
}

///|
fn merge_channel_index(input_mask : UInt32, input_channels : Int, channel : String) -> Result[Int, String] {
  if channel.length() > 0 && channel.all(char => char >= '0' && char <= '9') {
    let index = channel.fold(init=0, (value, digit) => value * 10 + digit.to_int() - 48)
    if index < 0 || index >= input_channels {
      return Err("invalid input channel index: \{channel}")
    }
    return Ok(index)
  }
  let id = merge_channel_from_name(channel)
  if id < 0 || input_mask == 0U || ((input_mask >> id) & 1U) != 1U {
    return Err("invalid input channel: \{channel}")
  }
  Ok(merge_index(merge_channel_ids(input_mask, input_channels), id))
}

///|
/// Join channels from several streams into one output layout. Each input
/// pairs its planes with a channel mask, 0 for an unknown layout. Outputs
/// without a mapping take the unused input channel of the same name, then
/// the first unused channel. The output lasts as long as the shortest
/// input.
///
/// ```mbt check
/// test {
///   let (joined, mask) = @libavfilter.audio_join(
///     [[[0.25, 0.5]], [[0.75, -0.5]]],
///     masks=[@libavfilter.AV_CH_LAYOUT_MONO, @libavfilter.AV_CH_LAYOUT_MONO],
///     out_mask=@libavfilter.AV_CH_LAYOUT_STEREO,
///     map=[{ input: 1, channel: "0", output: "FR" }, { input: 0, channel: "0", output: "FL" }],
///   ).unwrap()
///   assert_eq(joined, [[0.25, 0.5], [0.75, -0.5]])
///   assert_eq(mask, 0x3U)
/// }
/// ```
pub fn audio_join(
  inputs : Array[Array[Array[Double]]],
  masks~ : ArrayView[UInt32],
  out_mask~ : UInt32 = AV_CH_LAYOUT_STEREO,
  map~ : ArrayView[AudioJoinMap] = [],
) -> Result[(Array[Array[Double]], UInt32), String] {
  match merge_check(inputs, masks) {
    Ok(_) => ()
    Err(error) => return Err("join: " + error)
  }
  let output_ids = merge_channel_ids(out_mask, out_mask.popcnt().to_int())
  let outputs = output_ids.length()
  guard outputs > 0 else { return Err("join: the output layout has no channels") }
  let ids = inputs.mapi((i, input) => merge_channel_ids(masks[i], input.length()))
  // sources[output] is the (input, channel index) feeding that output.
  let sources : Array[(Int, Int)?] = Array::make(outputs, None)
  for entry in map {
    let output = merge_channel_from_name(entry.output)
    if output < 0 || ((out_mask >> output) & 1U) != 1U {
      return Err("join: invalid output channel: \{entry.output}")
    }
    let target = merge_index(output_ids, output)
    if sources[target] is Some(_) {
      return Err("join: multiple maps for output channel '\{entry.output}'")
    }
    if entry.input < 0 || entry.input.to_int() >= inputs.length() {
      return Err("join: invalid input stream index: \{entry.input}")
    }
    let input = entry.input.to_int()
    match merge_channel_index(masks[input], inputs[input].length(), entry.channel) {
      Ok(index) => sources[target] = Some((input, index))
      Err(error) => return Err("join: " + error)
    }
  }
  // The channel ids of each input that no mapping uses, in index order.
  // An input without a layout has no named channels to guess from.
  let unused = Array::makei(inputs.length(), i => {
    if masks[i] == 0U { [] } else { ids[i].copy() }
  })
  // Remove the channel an input still holds at `position`.
  let take = fn(input : Int, position : Int) -> Unit {
    unused[input] = unused[input][:position].to_owned() +
      unused[input][position + 1:].to_owned()
  }
  // The first index of `id` among the unused ids of `input`, -1 if absent.
  let holding = fn(input : Int, id : Int) -> Int {
    let position = merge_index(unused[input], id)
    if position < 0 {
      -1
    } else {
      merge_index(ids[input], id)
    }
  }
  for source in sources {
    if source is Some((input, index)) {
      let position = merge_index(unused[input], ids[input][index])
      if position >= 0 {
        take(input, position)
      }
    }
  }
  for channel in 0..<outputs {
    if sources[channel] is None {
      // First an unused channel with the output's name, in input order,
      // then the first unused channel.
      let mut found = None
      for input in 0..<inputs.length() {
        let index = holding(input, output_ids[channel])
        if index >= 0 {
          found = Some((input, index))
          take(input, unused[input].search(output_ids[channel]).unwrap_or(0).to_int())
          break
        }
      }
      if found is None {
        for input in 0..<inputs.length() {
          if !unused[input].is_empty() {
            let index = holding(input, unused[input][0])
            found = Some((input, index))
            take(input, 0)
            break
          }
        }
      }
      guard found is Some(_) else {
        return Err(
          "join: could not find input channel for output channel \{merge_channel_names[output_ids[channel]]}",
        )
      }
      sources[channel] = found
    }
  }
  let mut length = inputs[0][0].length()
  for input in inputs {
    length = length.min(input[0].length())
  }
  Ok((sources.map(source => {
    let (input, index) = source.unwrap()
    inputs[input][index][:length].to_owned()
  }), out_mask))
}
