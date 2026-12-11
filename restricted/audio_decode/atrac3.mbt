// Ported from FFmpeg n9.0.3 libavcodec/atrac3.c.
// Copyright (c) 2006-2008 Maxim Poliakovski and Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
priv enum At3Mode {
  Independent
  JointStereo
  AdvancedLossless
}

///|
priv struct At3Channel {
  overlap : Array[Float]
  mut gain : Array[Array[(Int32, Int32)]]
  delay : Array[Float]
}

///|
priv struct At3StereoSideInfo {
  weights : (Int32, Int32)
  matrix : FixedArray[Int32]
}

///|
priv struct At3Stereo {
  mut previous : At3StereoSideInfo
  mut current : At3StereoSideInfo
}

///|
/// Stateful ATRAC3 and ATRAC3 Advanced Lossless base-layer decoder. Use a fresh
/// decoder at a stream boundary where overlap and filter history are reset.
pub struct Atrac3Decoder {
  priv block_align : Int32
  priv mode : At3Mode
  priv scrambled : Bool
  priv channels : Array[At3Channel]
  priv stereo : Array[At3Stereo]
  priv mdct : @tx_float.TxMdctInv
  priv imdct : Array[Float]
  priv temp : Array[Float]
}

///|
/// Open with 14-byte WAV/OMA or 10/12-byte RealMedia codec extradata.
/// For ATRAC3 Advanced Lossless, set `advanced_lossless=true`.
pub fn Atrac3Decoder::new(
  channels : Int32,
  block_align : Int32,
  extra : Bytes,
  advanced_lossless~ : Bool = false,
) -> Result[Atrac3Decoder, String] {
  guard channels >= 1 && channels <= 8 && block_align > 0 && block_align <= 4096 else {
    return Err("atrac3: invalid channel count or block alignment")
  }
  let scrambled = !advanced_lossless &&
    (extra.length() == 10 || extra.length() == 12)
  let mode = if advanced_lossless {
    AdvancedLossless
  } else if extra.length() == 14 {
    let factor = @shared.adpcm_le16(extra, 10)
    let base = channels * factor
    guard block_align == 96 * base ||
      block_align == 152 * base ||
      block_align == 192 * base else {
      return Err("atrac3: invalid WAV frame configuration")
    }
    if @shared.adpcm_le16(extra, 6) == 0 {
      Independent
    } else {
      JointStereo
    }
  } else if scrambled {
    guard extra[0] == b'\x00' &&
      extra[1] == b'\x00' &&
      at3_be16(extra, 2) == 4 &&
      at3_be16(extra, 4) == 1024 * channels &&
      at3_be16(extra, 6) == 0x88e else {
      return Err("atrac3: invalid RealMedia codec data")
    }
    match at3_be16(extra, 8) {
      2 => Independent
      0x12 => JointStereo
      _ => return Err("atrac3: invalid RealMedia coding mode")
    }
  } else {
    return Err("atrac3: invalid codec data size")
  }
  guard !(mode is JointStereo) || channels % 2 == 0 else {
    return Err("atrac3: joint stereo requires a channel pair")
  }
  let initial = { weights: (0, 7), matrix: [3, 3, 3, 3], }
  Ok({
    block_align,
    mode,
    scrambled,
    channels: Array::makei(channels, _ => {
      overlap: Array::make(1024, 0.0),
      gain: Array::makei(4, _ => []),
      delay: Array::make(46 * 3, 0.0),
    }),
    stereo: Array::makei(channels / 2, _ => {
      previous: initial,
      current: initial,
    }),
    mdct: @tx_float.TxMdctInv::new(256, 1.0 / 32768.0),
    imdct: Array::make(512, 0.0),
    temp: Array::make(1070, 0.0),
  })
}

///|
fn at3_be16(bytes : Bytes, offset : Int32) -> Int32 {
  (bytes[offset].to_int() << 8) | bytes[offset + 1].to_int()
}

///|
fn Atrac3Decoder::synthesize(
  self : Atrac3Decoder,
  channel : At3Channel,
  unit : At3SoundUnit,
) -> Array[Float] {
  let output : Array[Float] = Array::make(1024, 0.0)
  let imdct = self.imdct
  for band in 0..<4 {
    let offset = band * 256
    if band <= unit.last_band {
      if band % 2 == 1 {
        for i in 0..<128 {
          let left = offset + i
          let right = offset + 255 - i
          let value = unit.spectrum[left]
          unit.spectrum[left] = unit.spectrum[right]
          unit.spectrum[right] = value
        }
      }
      self.mdct.run(imdct, 128, unit.spectrum, offset)
      // AV_TX_FULL_IMDCT reconstructs the outer two quarters by symmetry.
      for i in 0..<128 {
        imdct[i] = -imdct[255 - i]
        imdct[511 - i] = imdct[256 + i]
      }
      for i in 0..<512 {
        imdct[i] *= at3_window[i]
      }
    } else {
      for i in 0..<512 {
        imdct[i] = 0.0
      }
    }
    atrac_gain_overlap(
      imdct,
      channel.overlap,
      offset,
      channel.gain[band],
      unit.gain[band],
      output,
    )
  }
  channel.gain = unit.gain
  output
}

///|
fn Atrac3Decoder::parse_frame(
  self : Atrac3Decoder,
  data : Bytes,
) -> (Array[At3SoundUnit], Array[At3StereoSideInfo]) raise At3SyntaxError {
  let channels = self.channels.length()
  let units = []
  let stereo = []
  match self.mode {
    AdvancedLossless => {
      let bits = BitReader::new(data)
      for ch in 0..<channels {
        if ch > 0 {
          while bits.bits_left() > 6 && bits.show(6) != 0x28U {
            bits.skip(1)
          }
        }
        units.push(at3_parse_unit(bits, false))
      }
    }
    Independent =>
      for ch in 0..<channels {
        let offset = ch * self.block_align / channels
        let bits : BitReader = {
          bytes: data,
          byte_offset: offset,
          pos: 0,
          // FFmpeg's cached bit reader allows a final look past the logical
          // unit length. Some RealMedia sound units end in that padding.
          size_bits: self.block_align * 8 / channels + 8,
        }
        units.push(at3_parse_unit(bits, false))
      }
    JointStereo => {
      let pair_size = self.block_align / channels * 2
      for pair in 0..<(channels / 2) {
        let start = pair * pair_size
        let end = start + pair_size
        units.push(
          at3_parse_unit(BitReader::new(data[start:end].to_owned()), false),
        )
        let mut first = end - 1
        while first >= start && data[first] == b'\xf8' {
          first -= 1
        }
        guard first >= start else {
          raise At3SyntaxError("missing joint stereo sound unit")
        }
        let reversed : Array[Byte] = []
        for i in 0..<(first - start + 1) {
          reversed.push(data[first - i])
        }
        let bits = BitReader::new(Bytes::from_array(reversed))
        let flag = at3_read(bits, 1)
        let index = at3_read(bits, 3)
        let matrix : FixedArray[Int32] = FixedArray::make(4, 0)
        for i in 0..<4 {
          matrix[i] = at3_read(bits, 2)
        }
        stereo.push({ weights: (flag, index), matrix, })
        units.push(at3_parse_unit(bits, true))
      }
    }
  }
  (units, stereo)
}

///|
/// Decode one sound-unit group to 1024 normalized PCM samples per channel.
/// An error leaves the overlap, joint stereo and synthesis history intact,
/// so a subsequent call can retry with a complete packet.
pub fn Atrac3Decoder::decode_frame(
  self : Atrac3Decoder,
  packet : Bytes,
) -> Result[Array[Array[Double]], String] {
  guard self.mode is AdvancedLossless || packet.length() >= self.block_align else {
    return Err("atrac3: truncated packet")
  }
  let data = if self.scrambled {
    let key = b"\x53\x7f\x61\x03"
    let bytes : Array[Byte] = Array::makei(self.block_align, i => {
      packet[i] ^ key[i % 4]
    })
    Bytes::from_array(bytes)
  } else {
    packet
  }
  // Validate all channels before changing the overlap or coupling history.
  let (units, stereo) = self.parse_frame(data) catch {
    At3SyntaxError(message) => return Err("atrac3: " + message)
  }
  let rows = Array::makei(units.length(), i => {
    self.synthesize(self.channels[i], units[i])
  })
  for i in 0..<stereo.length() {
    let state = self.stereo[i]
    at3_uncouple(rows[2 * i], rows[2 * i + 1], state.previous, state.current)
    state.previous = state.current
    state.current = stereo[i]
  }
  Ok(
    Array::makei(rows.length(), i => {
      let row = rows[i]
      let delay = self.channels[i].delay
      atrac_iqmf(row, row, 0, 256, 256, row, 0, delay, 0, self.temp)
      atrac_iqmf(row, row, 768, 512, 256, row, 512, delay, 46, self.temp)
      atrac_iqmf(row, row, 0, 512, 512, row, 0, delay, 92, self.temp)
      row.map(x => x.to_double())
    }),
  )
}
