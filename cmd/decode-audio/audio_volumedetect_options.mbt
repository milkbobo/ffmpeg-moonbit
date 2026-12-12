// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_volumedetect.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_sdr(name : String, options : String) -> PcmEdit raise {
  guard options == "" else {
    fail("decode-audio: \{name} takes no options")
  }
  Sdr(
    match name {
      "asdr" => @avfilter.Sdr
      "asisdr" => @avfilter.SiSdr
      _ => @avfilter.Psnr
    },
  )
}

///|
fn pcm_sdr_name(measure : @avfilter.AudioSdrMeasure) -> String {
  match measure {
    Sdr => "asdr"
    SiSdr => "asisdr"
    Psnr => "apsnr"
  }
}

///|
/// What upstream logs before the channel number.
fn pcm_sdr_label(measure : @avfilter.AudioSdrMeasure) -> String {
  match measure {
    Sdr => "SDR"
    SiSdr => "SI-SDR"
    Psnr => "PSNR"
  }
}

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

///|
test "asdr, asisdr and apsnr parse bare and reject options" {
  assert_true(decode_audio_parse_edits("asdr")[:] is [Sdr(@avfilter.Sdr)])
  assert_true(
    decode_audio_parse_edits("asisdr")[:] is [Sdr(@avfilter.SiSdr)],
  )
  assert_true(
    decode_audio_parse_edits("apsnr")[:] is [Sdr(@avfilter.Psnr)],
  )
  for options in ["asdr=1", "asisdr=foo", "apsnr=win=1"] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid)
  }
}
