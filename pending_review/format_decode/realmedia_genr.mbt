// RealMedia `genr` interleaver, moved out of libavformat on 2026-12-09: the
// parameter check that `realmedia_header.mbt` runs while reading the stream
// header, and the sub-packet placement that `realmedia_packets.mbt` runs per
// record. Cook and ATRAC3 share this interleaver, so both keep their own
// regression on top of the same routine.
//
// FFmpeg n9.0.3 libavformat/rmdec.c (`ff_rm_parse_packet`). LGPL-2.1-or-later.
// Copyright (c) 2000, 2001 Fabrice Bellard
// Distributed WITHOUT ANY WARRANTY.

///|
/// `genr` interleaver parameters: the sub-packet size must be a positive
/// divisor of the audio frame size, otherwise the sub-packet grid does not
/// tile the interleave buffer.
pub fn rm_check_genr_params(
  sub_packet_size : Int32,
  audio_framesize : Int32,
) -> Result[Unit, String] {
  if sub_packet_size <= 0 || sub_packet_size > audio_framesize {
    return Err("realmedia: invalid genr interleaver parameters")
  }
  if audio_framesize % sub_packet_size != 0 {
    return Err("realmedia: genr interleaver sizes do not divide")
  }
  Ok(())
}

///|
/// Read one record of a `genr` interleaved audio group into the group buffer.
/// Records arrive in sub-packet rows of `sub_packet_size` bytes; row `y` is
/// split across the two halves of the `sub_packet_h` rows, so chunk `x` lands
/// at `sub_packet_size * (h * x + half * (y & 1) + (y >> 1))` with
/// `half = (h + 1) / 2`. `read_full(dest_offset, size)` performs the read.
pub fn rm_deinterleave_genr(
  sub_packet_h : Int32,
  audio_framesize : Int32,
  sub_packet_size : Int32,
  sub_packet_cnt : Int32,
  read_full : (Int32, Int32) -> Unit,
) -> Unit {
  let half = (sub_packet_h + 1) / 2
  let y = sub_packet_cnt
  for x = 0; x < audio_framesize / sub_packet_size; x = x + 1 {
    read_full(
      sub_packet_size * (sub_packet_h * x + half * (y & 1) + (y >> 1)),
      sub_packet_size,
    )
  }
}
