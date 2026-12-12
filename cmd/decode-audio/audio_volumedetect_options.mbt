// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_volumedetect.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_volumedetect(name : String, options : String) -> PcmEdit raise {
  guard options == "" else {
    fail("decode-audio: \{name} takes no options")
  }
  VolumeDetect
}

///|
test "volumedetect parses bare and rejects options" {
  assert_true(decode_audio_parse_edits("volumedetect")[:] is [VolumeDetect])
  let invalid = try {
    ignore(decode_audio_parse_edits("volumedetect=foo=1"))
    false
  } catch {
    _ => true
  }
  assert_true(invalid)
}
