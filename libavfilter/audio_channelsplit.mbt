// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_channelsplit.c.
// Copyright (c) 2016 Marton Balint <blintmarton@gmail.com>.
// MoonBit port by the project contributors, 2026-12-13: split complete
// planar PCM buffers into one mono buffer per output; the filter only
// selects planes, so no arithmetic is involved.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
let channel_names : ReadOnlyArray[String] = [
  "FL", "FR", "FC", "LFE", "BL", "BR", "FLC", "FRC", "BC", "SL", "SR", "TC", "TFL",
  "TFC", "TFR", "TBL", "TBC", "TBR",
]

///|
/// `av_channel_name` of a channel bit, as the output pads of
/// `channelsplit` are named. Bits without a name read `UNK`.
pub fn av_channel_name(bit : Int) -> String {
  match channel_names.get(bit) {
    Some(name) => name
    None => "UNK"
  }
}

///|
/// The channel bits of `av_channel_layout_from_string`, in layout order:
/// a layout name, a list of channel names joined by `+` (a channel may
/// repeat), a nonzero mask such as `0x3` or `3`, or a channel count with
/// a `c` suffix for the default layout. Names are case-sensitive, as
/// upstream. `None` for anything else, including an empty list.
pub fn av_channel_list_from_string(text : String) -> Array[Int]? {
  if av_channel_layout_from_name(text) is Some(mask) {
    return Some(channel_bits(mask))
  }
  let mask_of = fn(digits : String, radix : Int) -> UInt32? {
    // A `0x` prefix is read in hex, as `strtoull` with base 0 does.
    let hex = digits.has_prefix("0x") || digits.has_prefix("0X")
    let digits = if hex { digits[2:].to_owned() } else { digits }
    let radix = if hex { 16 } else { radix }
    let mut value = 0
    for char in digits {
      let digit = match char {
        '0'..='9' => char.to_int() - 48
        'a'..='f' => char.to_int() - 87
        'A'..='F' => char.to_int() - 55
        _ => return None
      }
      if digit >= radix || value > (0x7fffffff - digit) / radix {
        return None
      }
      value = value * radix + digit
    }
    if value == 0 { None } else { Some(value.reinterpret_as_uint()) }
  }
  if text.has_prefix("0x") || text.has_prefix("0X") ||
    text.all(char => char >= '0' && char <= '9') {
    return match mask_of(text, 10) {
      Some(mask) => Some(channel_bits(mask))
      None => None
    }
  }
  if text.has_suffix("c") {
    let count = text[:text.length() - 1].to_owned()
    if !count.all(char => char >= '0' && char <= '9') {
      return None
    }
    let mask = av_channel_layout_default(channel_bits_count(count))
    return if mask == 0U { None } else { Some(channel_bits(mask)) }
  }
  let bits = []
  for name in text.split("+") {
    match channel_names.search(name.to_owned()) {
      Some(bit) => bits.push(bit)
      None => return None
    }
  }
  Some(bits)
}

///|
/// The channel count a `2c` style layout string names, 0 when the
/// default layout of that count is unknown.
fn channel_bits_count(text : String) -> Int32 {
  let mut count = 0
  for char in text {
    count = count * 10 + char.to_int() - 48
  }
  count
}

///|
/// The channel bits of a native layout mask, lowest first.
fn channel_bits(mask : UInt32) -> Array[Int] {
  let bits = []
  for bit in 0..<32 {
    if ((mask >> bit) & 1U) == 1U {
      bits.push(bit)
    }
  }
  bits
}

///|
/// `init` of `channelsplit`: for every requested channel, the index of
/// the input plane that carries it. A channel outside the layout fails
/// with the message upstream logs.
pub fn av_channelsplit_map(
  layout : UInt32,
  channels : ArrayView[Int],
) -> Result[Array[Int], String] {
  let inputs = channel_bits(layout)
  let map = []
  for channel in channels {
    let index = inputs.search(channel)
    if index is Some(position) {
      map.push(position)
    } else {
      return Err(
        "Channel name '\{av_channel_name(channel)}' not present in channel layout '\{av_channel_layout_describe(layout, inputs.length())}'.",
      )
    }
  }
  Ok(map)
}

///|
/// Split planar PCM into one mono buffer per entry of `map`, each the
/// input plane of that index.
pub fn audio_channelsplit(
  samples : Array[Array[Double]],
  map~ : ArrayView[Int],
) -> Result[Array[Array[Double]], String] {
  let outputs = []
  for index in map {
    match samples.get(index) {
      Some(plane) => outputs.push(plane)
      None => return Err("channelsplit needs a plane for every output")
    }
  }
  Ok(outputs)
}

///|
test "channelsplit selects the planes of the requested channels" {
  let samples = [[1.0, 2.0], [3.0, 4.0], [5.0, 6.0]]
  let map = av_channelsplit_map(0x7U, [1, 1, 2]).unwrap()
  assert_eq(map, [1, 1, 2])
  assert_eq(audio_channelsplit(samples, map~).unwrap(), [[3.0, 4.0], [3.0, 4.0], [5.0, 6.0]])
}

///|
test "channelsplit rejects a channel outside its layout" {
  let error = av_channelsplit_map(0x3U, [2]).unwrap_err()
  assert_eq(
    error,
    "Channel name 'FC' not present in channel layout 'stereo'.",
  )
}

///|
test "channelsplit reads the channel layout strings of the reference" {
  assert_eq(av_channel_list_from_string("stereo"), Some([0, 1]))
  assert_eq(av_channel_list_from_string("FR+FL"), Some([1, 0]))
  assert_eq(av_channel_list_from_string("FR+FR"), Some([1, 1]))
  assert_eq(av_channel_list_from_string("0x603"), Some([0, 1, 9, 10]))
  assert_eq(av_channel_list_from_string("3"), Some([0, 1]))
  assert_eq(av_channel_list_from_string("1"), Some([0]))
  assert_eq(av_channel_list_from_string("2c"), Some([0, 1]))
  assert_eq(av_channel_list_from_string("5.1"), Some([0, 1, 2, 3, 4, 5]))
  assert_eq(av_channel_list_from_string("fr+fl"), None)
  assert_eq(av_channel_list_from_string("xyz"), None)
  assert_eq(av_channel_list_from_string("0"), None)
  assert_eq(av_channel_list_from_string(""), None)
  assert_eq(av_channel_name(3), "LFE")
}
