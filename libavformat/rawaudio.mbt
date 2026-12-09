///|
/// Parse single-channel AMR-NB or AMR-WB storage frames.
pub fn av_amr_open(data : Bytes) -> Result[RawAudioTrack, String] {
  @patented_format_decode.amr_open_with_frame_sizes(
    data,
    @libavcodec.amrnb_frame_size,
    @libavcodec.amrwb_frame_size,
  )
}
