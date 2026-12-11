// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_channelmap.c.
// Copyright (c) 2012 Google, Inc.
// MoonBit port by the project contributors, 2026-12-11: route complete
// planar PCM buffers with the project's UInt32 channel masks.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Select, reorder, or duplicate PCM channels. Map entries use `|` and are
/// either input channels in output order or `input-output` pairs. A channel
/// can be a zero-based index or a name such as `FL`. An empty map with an
/// explicit layout takes the first channels in input order.
///
/// ```mbt check
/// test {
///   let (planes, mask) = @libavfilter.audio_channelmap(
///     [[0.25], [0.75]],
///     in_mask=@libavfilter.AV_CH_LAYOUT_STEREO,
///     map="FR|FL",
///   ).unwrap()
///   assert_eq(planes, [[0.75], [0.25]])
///   assert_eq(mask, @libavfilter.AV_CH_LAYOUT_STEREO)
/// }
/// ```
pub fn audio_channelmap(
  samples : Array[Array[Double]],
  in_mask~ : UInt32 = 0U,
  out_mask~ : UInt32 = 0U,
  map~ : String = "",
) -> Result[(Array[Array[Double]], UInt32), String] {
  guard samples.length() <= 64 && audio_plane_length(samples) is Some(_) else {
    return Err("channelmap: expected 1 to 64 equally sized input planes")
  }
  if map == "" {
    let count = out_mask.popcnt().to_int()
    guard count > 0 && count <= samples.length() else {
      return Err("channelmap: output layout must select available channels")
    }
    return Ok((samples[:count].map(plane => plane.copy()), out_mask))
  }

  let entries = map.strip_suffix("|").unwrap_or(map[:]).split("|").collect()
  guard entries.length() <= 64 else {
    return Err("channelmap: at most 64 channels can be mapped")
  }
  let mut inferred_mask = 0U
  let sources : Array[(Int32, String?)] = []
  let mut mode : (Bool, Bool?)? = None
  for entry in entries {
    let (source, target) = match entry.split_once("-") {
      Some((source, target)) => (source.to_owned(), Some(target.to_owned()))
      None => (entry.to_owned(), None)
    }
    let entry_mode = (channel_is_index(source), target.map(channel_is_index))
    if mode is Some(previous) && previous != entry_mode {
      return Err("channelmap: inconsistent mapping syntax")
    }
    mode = Some(entry_mode)
    let index = match merge_channel_index(in_mask, samples.length(), source) {
      Ok(index) => index
      Err(error) => return Err("channelmap: " + error)
    }
    if target is Some(name) && !channel_is_index(name) {
      let id = merge_channel_from_name(name)
      guard id >= 0 else {
        return Err("channelmap: invalid output channel \{name}")
      }
      inferred_mask = inferred_mask | (1U << id)
    }
    sources.push((index, target))
  }
  let count = sources.length()
  let mask = if out_mask != 0U {
    out_mask
  } else if inferred_mask != 0U {
    inferred_mask
  } else {
    av_channel_layout_default(count)
  }
  guard mask == 0U || mask.popcnt().to_int() == count else {
    return Err(
      "channelmap: output layout does not match the mapped channel count",
    )
  }
  let output = Array::make(count, [])
  let assigned = Array::make(count, false)
  for position, (source, target) in sources {
    let index = match target {
      None => position
      Some(channel) =>
        match merge_channel_index(mask, count, channel) {
          Ok(index) => index
          Err(error) => return Err("channelmap: " + error)
        }
    }
    if assigned[index] {
      return Err("channelmap: output channel \{index} is assigned twice")
    }
    assigned[index] = true
    output[index] = samples[source].copy()
  }
  Ok((output, mask))
}
