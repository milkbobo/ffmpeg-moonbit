// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_amerge.c and libavfilter/af_join.c.
// Copyright (c) 2011-2012 Mina Naguib <mina@minaguib.com> (af_amerge.c).
// Copyright (c) 2012 Marton Balint <blintmarton@gmail.com> (af_join.c).
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR THE PARTICULAR PURPOSE.

///|
/// The bit of a channel name in the PCM layout mask.
fn pcm_channel_bit(filter : String, name : String) -> Int raise {
  let names = [
    "FL", "FR", "FC", "LFE", "BL", "BR", "FLC", "FRC", "BC", "SL", "SR", "TC",
    "TFL", "TFC", "TFR", "TBL", "TBC", "TBR",
  ]
  let position = names.search(name.to_upper())
  guard position is Some(bit) else {
    fail("decode-audio: unsupported \{filter} channel \{name}")
  }
  bit.to_int()
}

///|
/// Parse a layout name such as `5.1` or a list of speakers such as `FL+FR+FC`.
fn pcm_parse_channel_mask(filter : String, value : String) -> UInt32 raise {
  if @avfilter.av_channel_layout_from_name(value) is Some(mask) {
    mask
  } else {
    let mut mask = 0U
    for name in value.split("+") {
      let bit = 1U << pcm_channel_bit(filter, name.to_owned())
      guard (mask & bit) == 0U else {
        fail("decode-audio: duplicate \{filter} channel \{name}")
      }
      mask = mask | bit
    }
    mask
  }
}

///|
fn pcm_parse_merge(filter : String, options : String) -> PcmEdit raise {
  let mut inputs = 2
  let mut mode = "legacy"
  let mut layout = ""
  let mut map = ""
  let mappings : Array[@avfilter.AudioJoinMap] = []
  let keys = if filter == "amerge" {
    ["inputs", "layout_mode"]
  } else {
    ["inputs", "channel_layout", "map"]
  }
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "inputs" => {
        let count = pcm_count(value)
        guard count >= 1L && count <= 64L else {
          fail("decode-audio: \{filter} inputs must be from 1 to 64")
        }
        inputs = count.to_int()
      }
      "layout_mode" if filter == "amerge" => mode = value
      "channel_layout" if filter == "join" => layout = value
      "map" if filter == "join" => map = value
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  if filter == "amerge" {
    let mode = match mode {
      "legacy" | "0" => @avfilter.AudioMergeLayout::Legacy
      "reset" | "1" => @avfilter.AudioMergeLayout::Reset
      "normal" | "2" => @avfilter.AudioMergeLayout::Normal
      _ => fail("decode-audio: unsupported amerge layout_mode \{mode}")
    }
    Merge(inputs, mode)
  } else {
    let mask = if layout == "" {
      @avfilter.AV_CH_LAYOUT_STEREO
    } else {
      pcm_parse_channel_mask(filter, layout)
    }
    for entry in map.split("|") {
      if entry.is_empty() {
        continue
      }
      guard entry.split_once("-") is Some((source, output)) else {
        fail("decode-audio: join map needs input_channel-output_channel, got \{entry}")
      }
      guard source.rev_split_once(".") is Some((stream, channel)) else {
        fail(
          "decode-audio: join map needs input_stream.input_channel, got \{source}",
        )
      }
      guard stream.length() > 0 &&
        stream.all(char => char >= '0' && char <= '9') else {
        fail("decode-audio: invalid join input stream \{stream}")
      }
      let input = pcm_count(stream.to_owned())
      guard input < 64L else {
        fail("decode-audio: invalid join input stream \{stream}")
      }
      mappings.push({
        input: input.to_int(),
        channel: channel.to_owned(),
        output: output.to_owned(),
      })
    }
    Join(inputs, mask, mappings)
  }
}

///|
fn pcm_parse_channelmap(options : String) -> PcmEdit raise {
  let mut map = ""
  let mut mask = 0U
  for (key, value) in pcm_effect_options("channelmap", options, ["map", "channel_layout"]) {
    match key {
      "map" => map = value
      "channel_layout" => mask = pcm_parse_channel_mask("channelmap", value)
      _ => fail("decode-audio: unsupported channelmap option \{key}")
    }
  }
  guard map != "" || mask != 0U else {
    fail("decode-audio: channelmap requires map or channel_layout")
  }
  ChannelMap(map, mask)
}

///|
/// `channelsplit` options. The channel layout defaults to stereo and
/// `channels` to all of it; positional values fill them in that order.
fn pcm_parse_channelsplit(options : String) -> PcmEdit raise {
  let mut layout = @avfilter.AV_CH_LAYOUT_STEREO
  let mut channels = "all"
  let pairs = pcm_effect_options("channelsplit", options, ["channel_layout", "channels"])
  guard pairs.length() <= 2 else {
    fail("decode-audio: too many channelsplit arguments")
  }
  for pair in pairs {
    let (key, value) = pair
    match key {
      "channel_layout" =>
        layout = match @avfilter.av_channel_list_from_string(value) {
          Some(bits) => {
            let mut mask = 0U
            for bit in bits {
              mask = mask | (1U << bit)
            }
            mask
          }
          None =>
            fail(
              "decode-audio: unable to parse channelsplit \"channel_layout\" option value \"\{value}\" as channel layout",
            )
        }
      "channels" => channels = value
      _ => fail("decode-audio: unsupported channelsplit option \{key}")
    }
  }
  let requested = if channels == "all" {
    None
  } else {
    match @avfilter.av_channel_list_from_string(channels) {
      Some(bits) => Some(bits)
      None =>
        fail(
          "decode-audio: unable to parse channelsplit \"channels\" option value \"\{channels}\" as channel layout",
        )
    }
  }
  let map = match requested {
    Some(bits) =>
      match @avfilter.av_channelsplit_map(layout, bits) {
        Ok(map) => map
        Err(error) => fail("decode-audio: channelsplit: \{error}")
      }
    None => Array::makei(layout_channels(layout).length(), i => i)
  }
  // The channel every output carries: the mapped input plane's.
  let channels = layout_channels(layout)
  let outputs = Array::makei(map.length(), i => channels[map[i]])
  // One file is written per output and its name carries the channel,
  // so a channel asked for twice would overwrite its own file.
  for i in 0..<outputs.length() {
    guard outputs.search(outputs[i]) is Some(first) && first == i else {
      fail(
        "decode-audio: channelsplit: \{@avfilter.av_channel_name(outputs[i])} is requested more than once; the output files would collide",
      )
    }
  }
  ChannelSplit(layout, map, outputs)
}

///|
/// The channel bits of a layout mask, lowest first.
fn layout_channels(layout : UInt32) -> Array[Int] {
  let bits = []
  for bit in 0..<32 {
    if ((layout >> bit) & 1U) == 1U {
      bits.push(bit)
    }
  }
  bits
}

///|
/// Combine the main file and the `--mix` files as the inputs of an `amerge`
/// or `join` filter, in place of the mix. Inputs resample to the rate of
/// the main file.
fn decode_audio_merge_tracks(
  first : @avf.DecodedAudio,
  overlays : Array[@avf.DecodedAudio],
  edit : PcmEdit,
) -> @avf.DecodedAudio raise {
  let layout = fn(audio : @avf.DecodedAudio) {
    let mask = audio.channel_mask()
    if mask != 0U {
      mask
    } else {
      @avfilter.av_channel_layout_default(audio.channels())
    }
  }
  let tracks = [first]
  let masks = [layout(first)]
  let errors = []
  if first.read_error() != "" {
    errors.push("input 1: " + first.read_error())
  }
  for i, track in overlays {
    let track = track.resample_to(first.sample_rate()) catch {
      error => fail("decode-audio: merge input \{i + 2}: \{error.message()}")
    }
    tracks.push(track)
    masks.push(layout(track))
    if track.read_error() != "" {
      errors.push("input \{i + 2}: " + track.read_error())
    }
  }
  let inputs = tracks.map(track => track.samples())
  let joined = match edit {
    Merge(_, mode) => @avfilter.audio_merge(inputs, masks~, layout=mode)
    Join(_, out_mask, map) => @avfilter.audio_join(inputs, masks~, out_mask~, map~)
    _ => fail("decode-audio: expected amerge or join")
  }
  let (samples, mask) = match joined {
    Ok(joined) => joined
    Err(error) => fail("decode-audio: \{error}")
  }
  let audio = first.with_pcm_layout(
    samples,
    sample_rate=first.sample_rate(),
    channel_mask=mask,
  ) catch {
    error => fail("decode-audio: \{error.message()}")
  }
  audio.with_pcm_samples(samples, read_error=errors.join("\n")) catch {
    error => fail("decode-audio: \{error.message()}")
  }
}
