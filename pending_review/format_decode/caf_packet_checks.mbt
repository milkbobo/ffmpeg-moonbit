///|
/// Check one CAF AC-3 packet and return its consistent channel mask.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn caf_ac3_packet_mask(
  prefix : Bytes,
  size : Int32,
  rate : Int32,
  channel_count : Int32,
  frames : Int32,
  previous_mask : UInt32,
) -> Result[UInt32, String] {
  guard @ac3_shared.ac3_parse_header(prefix) is Ok(header) &&
    header.bitstream_id <= 10 &&
    header.frame_size == size &&
    header.sample_rate == rate &&
    header.channels == channel_count &&
    frames == 1536 else {
    return Err("caf: AC-3 frame does not match its packet description")
  }
  let mask = @ac3_shared.ac3_channel_mask(header)
  guard previous_mask == 0U || previous_mask == mask else {
    return Err("caf: changing AC-3 channel layout")
  }
  Ok(mask)
}

///|
/// Check the timing declared in a CAF Opus packet table.
pub fn caf_check_opus_packet(
  packet : Bytes,
  frames : Int32,
) -> Result[Unit, String] {
  guard @opus_shared.opus_parse_packet(packet) is Ok(parsed) &&
    parsed.total_samples() == frames else {
    return Err("caf: Opus packet duration does not match its description")
  }
  Ok(())
}
