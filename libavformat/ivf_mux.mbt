///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn ivf_muxer_new(
  codec : String,
  width : Int32,
  height : Int32,
  time_base_num~ : Int32 = 1,
  time_base_den~ : Int32 = 30,
) -> Result[IvfMuxer, String] {
  let prepare_packet = if codec == "av1" {
    @patented_format_encode.ivf_av1_prepare_packet
  } else {
    packet => packet
  }
  @format_encode.ivf_muxer_new(
    codec,
    width,
    height,
    time_base_num~,
    time_base_den~,
    prepare_packet~,
  )
}
