// Ported from FFmpeg libavcodec/gsmdec_template.c and libavcodec/msgsmdec.c:
// Copyright (c) 2010 Reimar Döffinger <Reimar.Doeffinger@gmx.de>
// Moved to the restricted image_decode package on 2026-12-08.
///|
/// GSM 06.10 synthesis, ported from FFmpeg's gsmdec_template.c and
/// msgsmdec.c (copyright 2010 Reimar Döffinger, LGPL-2.1-or-later).
/// Handles the 13 kb/s mode in native GSM and 65-byte WAV49 packing.
pub struct GsmDecoder {
  reference : FixedArray[Int32]
  previous_lar : FixedArray[Int32]
  lattice : FixedArray[Int32]
  mut deemphasis : Int32
}

///|
/// Create a decoder with zeroed GSM predictor history.
///
/// ```mbt check
/// test {
///   assert_true(gsm_decoder_new().decode_packet(b"") is Err(_))
/// }
/// ```
pub fn gsm_decoder_new() -> GsmDecoder {
  {
    reference: FixedArray::make(280, 0),
    previous_lar: FixedArray::make(8, 0),
    lattice: FixedArray::make(9, 0),
    deemphasis: 0,
  }
}


///|
fn GsmDecoder::synthesize(
  self : GsmDecoder,
  lar : FixedArray[Int32],
  samples : Array[Int32],
) -> Unit {
  for segment in 0..<4 {
    let coefficients = FixedArray::makei(8, i => {
      @shared.gsm_reflection_coefficient(
        @shared.gsm_lar_interpolate(self.previous_lar[i], lar[i], segment),
      )
    })
    for i in @shared.gsm_lar_boundaries[segment]..<@shared.gsm_lar_boundaries[segment + 1] {
      let mut value = self.reference[120 + i]
      for j = 7; j >= 0; j = j - 1 {
        value -= @shared.gsm_mult(coefficients[j], self.lattice[j])
        self.lattice[j + 1] = self.lattice[j] + @shared.gsm_mult(coefficients[j], value)
      }
      self.lattice[0] = value
      // FFmpeg stores the lattice output in int16_t before deemphasis.
      let short_term = value << 16 >> 16
      self.deemphasis = @shared.clip_int16(
        short_term + @shared.gsm_mult(self.deemphasis, 28180),
      )
      samples.push(@shared.clip_int16(self.deemphasis * 2) & -8)
    }
  }
  for i in 0..<8 {
    self.previous_lar[i] = lar[i]
  }
}

///|
fn GsmDecoder::decode_block(
  self : GsmDecoder,
  read : (Int32) -> Int32,
  samples : Array[Int32],
) -> Unit {
  let lar = FixedArray::makei(8, i => {
    let (width, _, _) = @shared.gsm_lar_parameters[i]
    @shared.gsm_lar_decode(i, read(width))
  })
  for subframe in 0..<4 {
    let lag = read(7).max(40).min(120)
    let gain = @shared.gsm_long_term_gains[read(2)]
    let grid = read(2)
    let pulses = @shared.gsm_apcm_rows[read(6)]
    let base = 120 + subframe * 40
    for i in 0..<40 {
      self.reference[base + i] = @shared.gsm_mult(gain, self.reference[base + i - lag])
    }
    for i in 0..<13 {
      let pos = base + grid + 3 * i
      self.reference[pos] = (self.reference[pos] + pulses[read(3)]) << 16 >> 16
    }
  }
  self.synthesize(lar, samples)
  for i in 0..<120 {
    self.reference[i] = self.reference[160 + i]
  }
}

///|
/// Decode complete GSM blocks in order, preserving history between packets.
/// Native blocks are 33 bytes and WAV49 blocks contain two frames in 65 bytes.
pub fn GsmDecoder::decode_packet(
  self : GsmDecoder,
  data : Bytes,
  wav49~ : Bool = false,
) -> Result[Array[Int32], String] {
  let stride = if wav49 { 65 } else { 33 }
  if data.is_empty() || data.length() % stride != 0 {
    return Err("gsm: incomplete block")
  }
  if !wav49 {
    for start = 0; start < data.length(); start = start + stride {
      if (data[start].to_int() & 0xf0) != 0xd0 {
        return Err("gsm: missing frame magic")
      }
    }
  }
  let samples : Array[Int32] = []
  for start = 0; start < data.length(); start = start + stride {
    let block = data[start:start + stride]
    if wav49 {
      let bits = @shared.TtaBits::new(block)
      let read = n => bits.read(n).reinterpret_as_int()
      self.decode_block(read, samples)
      self.decode_block(read, samples)
    } else {
      let bits = @shared.BitReader::new(block.to_owned())
      bits.skip(4)
      self.decode_block(n => bits.read(n).reinterpret_as_int(), samples)
    }
  }
  Ok(samples)
}
