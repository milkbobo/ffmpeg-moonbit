// FLV audio tag reads that belong to the pending-review direction, moved out
// of libavformat/flv_audio.mbt on 2026-12-09: the Dolby frame size / bitstream
// id / duration check and the Nellymoser sample rate and block duration. The
// tag walk, the sequence-header bookkeeping and the stream parameter table
// stay in the facade.
//
// FFmpeg n9.0.3 libavformat/flvdec.c. LGPL-2.1-or-later.
// Copyright (c) 2003 The FFmpeg Project
// Distributed WITHOUT ANY WARRANTY.

///|
/// Parameters of one AC-3 / E-AC-3 audio tag: `(sample_rate, channels,
/// samples)`. The tag length must match the frame the header announces, and
/// the Dolby bitstream id decides which of the two codecs the tag may carry
/// (`bitstream_id > 10` is E-AC-3). A frame holds 256 samples per syncframe
/// block.
pub fn flv_dolby_parameters(
  codec : String,
  payload : Bytes,
) -> Result[(Int32, Int32, Int32), String] {
  let header = match @ac3_shared.ac3_parse_header(payload) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if header.frame_size != payload.length() ||
    (header.bitstream_id > 10) != (codec == "eac3") {
    return Err("invalid Dolby audio frame")
  }
  Ok((header.sample_rate, header.channels, 256 * header.num_blocks))
}

///|
/// Sample rate and sample count of one Nellymoser audio tag. Sound formats 4
/// and 5 fix the rate (16 kHz and 8 kHz); format 6 takes the rate bits from
/// the tag flags. A tag holds a whole number of 64-byte blocks of 256 samples,
/// and a partial block is a truncated tag rather than a short frame.
pub fn flv_nellymoser_parameters(
  format : Int32,
  flags : Int32,
  payload_size : Int32,
) -> Result[(Int32, Int32), String] {
  let blocks = payload_size / 64
  if blocks == 0 {
    return Err("incomplete Nellymoser block")
  }
  let rate = match format {
    4 => 16000
    5 => 8000
    _ => 44100 << ((flags >> 2) & 3) >> 3
  }
  Ok((rate, blocks * 256))
}
