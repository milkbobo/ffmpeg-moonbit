// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// G.726 ADPCM decoder, ported from FFmpeg 9.0.3 `libavcodec/g726.c`.
/// Copyright (c) 2004 Roman Shaposhnik
///
/// Supports 16/24/32/40 kbit/s (2-5 bits per sample, MSB-first packing) and
/// keeps the adaptive predictor/quantizer state across packets, like the C.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// G.726 decoder with persistent predictor/quantizer state.
pub struct G726Decoder {
  code_size : Int32
  little_endian : Bool
  state : @shared.G726State
}

///|
/// Create a decoder for `code_size` bits per sample (2/3/4/5, i.e.
/// 16/24/32/40 kbit/s at 8 kHz).
pub fn g726_decoder_new(
  code_size : Int32,
  little_endian~ : Bool = false,
) -> Result[G726Decoder, String] {
  match @shared.g726_state_new(code_size, little_endian~) {
    Ok(state) => Ok({ code_size, little_endian, state })
    Err(e) => Err(e)
  }
}

///|
/// `g726_decode`: decode one codeword to a 16-bit sample.
pub fn G726Decoder::step(self : G726Decoder, code : Int32) -> Int32 {
  self.state.step(code)
}

///|
/// Decode a packet of G.726 codewords. The default packing is MSB-first;
/// `little_endian` selects the `g726le`/AU layout (first bit is the LSB).
pub fn G726Decoder::decode(self : G726Decoder, data : Bytes) -> Array[Int32] {
  let out : Array[Int32] = []
  let total_bits = data.length() * 8
  let mut bitpos = 0
  while bitpos + self.code_size <= total_bits {
    let mut code = 0
    for i = 0; i < self.code_size; i = i + 1 {
      let bit = if self.little_endian {
        (data[bitpos / 8].to_int() >> (bitpos % 8)) & 1
      } else {
        (data[bitpos / 8].to_int() >> (7 - bitpos % 8)) & 1
      }
      if self.little_endian {
        code = code | (bit << i)
      } else {
        code = (code << 1) | bit
      }
      bitpos = bitpos + 1
    }
    out.push(self.step(code))
  }
  out
}
