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
fn pcm_parse_drmeter(options : String) -> PcmEdit raise {
  let filter = "drmeter"
  let mut length = 3.0
  for pair in pcm_effect_options(filter, options, ["length"]) {
    let (key, value) = pair
    match key {
      "length" =>
        length = pcm_filter_number(filter, key, value, 0.01, 10.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  DrMeter(length~)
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

///|
test "drmeter parses its length" {
  guard decode_audio_parse_edits("drmeter")[:] is [DrMeter(length~)] else {
    fail("expected drmeter")
  }
  assert_eq(length, 3.0)
  guard
    decode_audio_parse_edits("drmeter=length=0.25")[:] is [DrMeter(length~)] else {
    fail("expected drmeter")
  }
  assert_eq(length, 0.25)
  for options in ["drmeter=length=0", "drmeter=length=11", "drmeter=length=abc", "drmeter=win=1"] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid)
  }
}
