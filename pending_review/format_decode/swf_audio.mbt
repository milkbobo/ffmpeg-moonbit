///|
/// Read SWF audio, including the Nellymoser sound-format tag.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
