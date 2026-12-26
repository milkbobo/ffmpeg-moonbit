// Moved to the restricted image_decode package on 2026-12-08.
///|
/// G.722 decoder with persistent sub-band and QMF state.
///
/// Copyright (c) CMU 1993 Computer Science, Speech Group
/// Copyright (c) 2005 Steve Underwood <steveu at coppice.org>
/// Copyright (c) 2009 Kenan Gillet
/// Copyright (c) 2010 Martin Storsjo
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub struct G722Decoder {
  band0 : @shared.G722Band
  band1 : @shared.G722Band
  prev : FixedArray[Int32]
  mut prev_pos : Int32
  priv unused_bits : Int32
  priv low_inv_quant : FixedArray[Int32]
}

///|
pub fn g722_decoder_new() -> G722Decoder {
  g722_init_decoder(0, @shared.g722_low_inv_quant6)
}

///|
/// Set the number of significant bits in each byte. Any unused low bits are
/// ignored. The sample rate and packet size are independent of the mode.
pub fn G722Decoder::with_codeword_bits(
  bits : Int32,
) -> Result[G722Decoder, String] {
  match bits {
    8 => Ok(g722_decoder_new())
    7 => Ok(g722_init_decoder(1, @shared.g722_low_inv_quant5))
    6 => Ok(g722_init_decoder(2, @shared.g722_low_inv_quant4))
    _ => Err("g722: codeword width must be 6, 7 or 8 bits")
  }
}

///|
fn g722_init_decoder(
  unused_bits : Int32,
  low_inv_quant : FixedArray[Int32],
) -> G722Decoder {
  let band0 = @shared.g722_band_new()
  let band1 = @shared.g722_band_new()
  band0.scale_factor = 8
  band1.scale_factor = 2
  {
    band0,
    band1,
    prev: FixedArray::make(1024, 0),
    prev_pos: 22,
    unused_bits,
    low_inv_quant,
  }
}


///|
/// Decode byte-aligned G.722 codewords into 16-bit PCM.
pub fn G722Decoder::decode(self : G722Decoder, data : Bytes) -> Array[Int32] {
  let out : Array[Int32] = []
  for byte in data {
    let v = byte.to_int()
    let ihigh = (v >> 6) & 0x03
    let ilow = (v & 0x3F) >> self.unused_bits
    let rlow = @shared.g722_clip_intp2(
      ((self.band0.scale_factor * self.low_inv_quant[ilow]) >> 10) +
      self.band0.s_predictor,
      14,
    )
    @shared.g722_update_low_predictor(self.band0, ilow >> (2 - self.unused_bits))
    let dhigh = (self.band1.scale_factor * @shared.g722_high_inv_quant[ihigh]) >> 10
    let rhigh = @shared.g722_clip_intp2(dhigh + self.band1.s_predictor, 14)
    @shared.g722_update_high_predictor(self.band1, dhigh, ihigh)
    let (x0, x1, next_pos) = @shared.g722_qmf_pair(
      self.prev,
      self.prev_pos,
      rlow + rhigh,
      rlow - rhigh,
    )
    self.prev_pos = next_pos
    out.push(@shared.g722_clip_int16(x0 >> 11))
    out.push(@shared.g722_clip_int16(x1 >> 11))
  }
  out
}
