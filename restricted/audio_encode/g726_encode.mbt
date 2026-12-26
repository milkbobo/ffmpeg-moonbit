// Moved to the restricted image_encode package on 2026-12-08.
// (`G726Decoder::quantize_sample` went with the decoder side, made `pub`.)

///|
/// Encode mono signed 16-bit PCM as a continuous G.726 stream.
/// The default is MSB-first. Select LSB-first for G.726LE.
/// Up to seven zero bits pad the final byte, as in FFmpeg.
/// Copyright (c) 2004 Roman Shaposhnik
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn encode_g726(
  samples : ArrayView[Int32],
  code_size : Int32,
  little_endian~ : Bool = false,
) -> Result[Bytes, String] {
  let state = match @shared.g726_state_new(code_size, little_endian~) {
    Ok(state) => state
    Err(error) => return Err(error)
  }
  let output : Array[Byte] = []
  let mut pending = 0
  let mut pending_bits = 0
  for sample in samples {
    let code = state.quantize_sample(sample)
    let _ = state.step(code)
    if little_endian {
      pending = pending | (code << pending_bits)
      pending_bits += code_size
      if pending_bits >= 8 {
        output.push(pending.to_byte())
        pending = pending >> 8
        pending_bits -= 8
      }
    } else {
      pending = (pending << code_size) | code
      pending_bits += code_size
      if pending_bits >= 8 {
        pending_bits -= 8
        output.push((pending >> pending_bits).to_byte())
        pending = pending & ((1 << pending_bits) - 1)
      }
    }
  }
  if pending_bits != 0 {
    output.push(
      (if little_endian { pending } else { pending << (8 - pending_bits) }).to_byte(),
    )
  }
  Ok(Bytes::from_array(output))
}
