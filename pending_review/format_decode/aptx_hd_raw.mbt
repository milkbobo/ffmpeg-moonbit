///|
pub fn aptx_hd_open(
  data : Bytes,
  sample_rate : Int32,
) -> Result[RawAudioTrack, String] {
  @format_shared.aptx_index_blocks(data, "aptx_hd", sample_rate, 6)
}
