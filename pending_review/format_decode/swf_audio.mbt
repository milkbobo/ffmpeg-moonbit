///|
/// Read SWF audio, including the Nellymoser sound-format tag.
pub fn av_swf_open(
  data : Bytes,
) -> Result[@restricted_format_decode.SwfDemux, String] {
  @restricted_format_decode.swf_open_with_audio_codec(data, tag => {
    if tag == 6 {
      Some("nellymoser")
    } else {
      None
    }
  })
}
