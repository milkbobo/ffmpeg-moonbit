// Pan expression syntax adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_pan.c.
// Copyright (c) 2002 Anders Johansson (original MPlayer implementation).
// Copyright (c) 2011 Clément Bœsch and Nicolas George.
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct PcmPan {
  out_mask : UInt32
  terms : Array[Array[(Int32, Double)]]
  normalize : Array[Bool]
  named : Bool
}

///|
fn pcm_pan_layout(name : String) -> UInt32 raise {
  let mask = match name {
    "3.0(back)" => Some(0x103U)
    "4.1" => Some(0x10FU)
    "5.0" | "5c" => Some(@avfilter.AV_CH_LAYOUT_5POINT0_BACK)
    "5.0(side)" => Some(@avfilter.AV_CH_LAYOUT_5POINT0)
    "5.1" | "6c" => Some(@avfilter.AV_CH_LAYOUT_5POINT1_BACK)
    "5.1(side)" => Some(@avfilter.AV_CH_LAYOUT_5POINT1)
    "1c" | "2c" | "3c" | "4c" | "7c" | "8c" =>
      Some(
        @avfilter.av_channel_layout_default(
          @string.parse_int(name[:1].to_owned()),
        ),
      )
    _ => @avfilter.av_channel_layout_from_name(name)
  }
  match mask {
    Some(mask) => mask
    None => fail("decode-audio: unsupported pan output layout \{name}")
  }
}

///|
fn pcm_pan_bits(mask : UInt32) -> Array[Int32] {
  let bits = []
  for i in 0..<32 {
    if ((mask >> i) & 1U) != 0U {
      bits.push(i)
    }
  }
  bits
}

///|
fn pcm_pan_index(bits : Array[Int32], channel : Int32) -> Int32? {
  for i in 0..<bits.length() {
    if bits[i] == channel {
      return Some(i)
    }
  }
  None
}

///|
fn pcm_pan_channel(text : String) -> (Bool, Int32) raise {
  if text.has_prefix("c") {
    let channel = @string.parse_int(text[1:].to_owned()) catch {
      _ => fail("decode-audio: invalid pan channel \{text}")
    }
    guard channel >= 0 && channel < 64 else {
      fail("decode-audio: pan channel number must be between 0 and 63")
    }
    return (false, channel)
  }
  let channel = match text {
    "FL" => 0
    "FR" => 1
    "FC" => 2
    "LFE" => 3
    "BL" => 4
    "BR" => 5
    "FLC" => 6
    "FRC" => 7
    "BC" => 8
    "SL" => 9
    "SR" => 10
    _ => fail("decode-audio: unsupported pan channel \{text}")
  }
  (true, channel)
}

///|
fn pcm_pan_term(term : ArrayView[Char]) -> (Bool, Int32, Double) raise {
  guard term.get(0) is Some(first) else { fail("decode-audio: empty pan term") }
  let sign = if first == '-' { -1.0 } else { 1.0 }
  let body = String::from_array(
    if first == '-' || first == '+' {
      term[1:]
    } else {
      term
    },
  )
  let (gain, channel) = match body.find("*") {
    Some(at) => {
      let value = @string.parse_double(body[:at].to_owned()) catch {
        _ => fail("decode-audio: invalid pan coefficient \{body}")
      }
      guard value.is_finite() else {
        fail("decode-audio: pan gain must be finite")
      }
      (value * sign, body[at + 1:].to_owned())
    }
    None => (sign, body)
  }
  let (named, index) = pcm_pan_channel(channel)
  (named, index, gain)
}

///|
fn pcm_pan_terms(expression : String) -> Array[(Bool, Int32, Double)] raise {
  let chars = expression.to_array()
  let terms = []
  let mut start = 0
  for i in 1..<chars.length() {
    let exponent = i >= 2 &&
      (chars[i - 1] == 'e' || chars[i - 1] == 'E') &&
      (chars[i - 2] == '.' || (chars[i - 2] >= '0' && chars[i - 2] <= '9'))
    if (chars[i] == '+' || chars[i] == '-') && !exponent {
      terms.push(pcm_pan_term(chars[start:i]))
      start = i
    }
  }
  terms.push(pcm_pan_term(chars[start:]))
  terms
}

///|
fn pcm_parse_pan(options : String) -> PcmEdit raise {
  let parts = options.split("|").map(part => part.to_owned()).collect()
  guard parts.get(0) is Some(layout) else {
    fail("decode-audio: pan requires an output layout")
  }
  let mask = pcm_pan_layout(layout.trim().to_owned())
  let output_bits = pcm_pan_bits(mask)
  let rows : Array[Array[(Int32, Double)]] = Array::makei(
    output_bits.length(),
    _ => [],
  )
  let normalize = Array::make(rows.length(), false)
  let mut input_named = None
  for part in parts[1:] {
    let chars = []
    for ch in part {
      if ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r' {
        chars.push(ch)
      }
    }
    let spec = String::from_array(chars)
    let (separator, renormalize) = match spec.find("=") {
      Some(at) => (Some(at), false)
      None => (spec.find("<"), true)
    }
    guard separator is Some(at) else {
      fail("decode-audio: pan expected a channel assignment in \{part}")
    }
    let (named, channel) = pcm_pan_channel(spec[:at].to_owned())
    let output = if named {
      match pcm_pan_index(output_bits, channel) {
        Some(index) => index
        None =>
          fail("decode-audio: pan output channel is absent from the layout")
      }
    } else {
      channel
    }
    guard output < rows.length() && rows[output].is_empty() else {
      fail("decode-audio: invalid or repeated pan output channel \{channel}")
    }
    normalize[output] = renormalize
    let used = Array::make(64, false)
    for term in pcm_pan_terms(spec[at + 1:].to_owned()) {
      let (named, channel, gain) = term
      guard input_named.unwrap_or(named) == named else {
        fail("decode-audio: pan cannot mix named and numbered input channels")
      }
      guard !used[channel] else {
        fail("decode-audio: repeated pan input channel \{channel}")
      }
      used[channel] = true
      input_named = Some(named)
      rows[output].push((channel, gain))
    }
  }
  Pan({
    out_mask: mask,
    terms: rows,
    normalize,
    named: input_named.unwrap_or(false),
  })
}

///|
fn PcmPan::apply(
  self : PcmPan,
  samples : Array[Array[Double]],
  in_mask : UInt32,
  domain : @avfilter.RematrixDomain,
) -> Result[Array[Array[Double]], String] {
  if self.named && in_mask == 0U {
    return Err("Pan needs a known input layout for named channels")
  }
  let bits = pcm_pan_bits(in_mask)
  let gains = self.terms.map(terms => {
    let row = Array::make(samples.length(), 0.0)
    for term in terms {
      let (channel, gain) = term
      let index = if self.named {
        pcm_pan_index(bits, channel)
      } else {
        Some(channel)
      }
      if index is Some(input) && input < row.length() {
        row[input] = gain
      }
    }
    row
  })
  @avfilter.audio_pan(
    samples,
    gains,
    self.normalize,
    domain~,
    in_mask~,
    out_mask=self.out_mask,
  )
}
