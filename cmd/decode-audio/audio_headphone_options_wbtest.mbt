// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_headphone.c, for the CLI's headphone parsing.
// Copyright (C) 2017 Paul B Mahol
// Copyright (C) 2013-2015 Andreas Fuchs, Wolfgang Hrauda
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "headphone defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("headphone=map=FL|FR")
    is [Headphone(options)] else {
    fail("expected headphone")
  }
  assert_eq(options.map, "FL|FR")
  assert_eq(options.gain, 0.0)
  assert_eq(options.lfe_gain, 0.0)
  assert_true(options.kind is @avfilter.HeadphoneFrequency)
  assert_eq(options.size, 1024)
  assert_true(options.hrir_format is @avfilter.HrirStereo)
  guard
    decode_audio_parse_edits(
      "headphone=map=FL|FR|FC:gain=6:lfe=-3:type=time:size=2048:hrir=multich",
    )
    is [Headphone(options)] else {
    fail("expected headphone")
  }
  assert_eq(options.map, "FL|FR|FC")
  assert_eq(options.gain, 6.0)
  assert_eq(options.lfe_gain, -3.0)
  assert_true(options.kind is @avfilter.HeadphoneTime)
  assert_eq(options.size, 2048)
  assert_true(options.hrir_format is @avfilter.HrirMultiChannel)
  guard
    decode_audio_parse_edits(
      "headphone=map=FL|bogus:gain=-20:lfe=40:type=1:size=96000:hrir=0",
    )
    is [Headphone(options)] else {
    fail("expected headphone")
  }
  assert_eq(options.map, "FL|bogus")
  assert_eq(options.gain, -20.0)
  assert_eq(options.lfe_gain, 40.0)
  assert_true(options.kind is @avfilter.HeadphoneFrequency)
  assert_eq(options.size, 96000)
  assert_true(options.hrir_format is @avfilter.HrirStereo)
}

///|
test "headphone positional arguments fill the upstream order" {
  guard
    decode_audio_parse_edits("headphone=FL|FR:6:-3:time:2048:multich")
    is [Headphone(options)] else {
    fail("expected headphone")
  }
  assert_eq(options.map, "FL|FR")
  assert_eq(options.gain, 6.0)
  assert_eq(options.lfe_gain, -3.0)
  assert_true(options.kind is @avfilter.HeadphoneTime)
  assert_eq(options.size, 2048)
  assert_true(options.hrir_format is @avfilter.HrirMultiChannel)
  guard decode_audio_parse_edits("headphone=map=FL|FR:type=0:hrir=1")
    is [Headphone(options)] else {
    fail("expected headphone")
  }
  assert_true(options.kind is @avfilter.HeadphoneTime)
  assert_true(options.hrir_format is @avfilter.HrirMultiChannel)
}

///|
test "headphone rejects missing map, out-of-range and unknown options" {
  let bad = [
    "headphone", "headphone=map=", "headphone=gain=0:map=",
    "headphone=map=FL|FR:gain=-20.1", "headphone=map=FL|FR:gain=40.1",
    "headphone=map=FL|FR:lfe=-20.1", "headphone=map=FL|FR:lfe=40.1",
    "headphone=map=FL|FR:type=bogus", "headphone=map=FL|FR:type=2",
    "headphone=map=FL|FR:size=1023", "headphone=map=FL|FR:size=96001",
    "headphone=map=FL|FR:size=big", "headphone=map=FL|FR:hrir=bogus",
    "headphone=map=FL|FR:hrir=2", "headphone=map=FL|FR:unknown=1",
    "headphone=FL|FR:0:0:freq:1024:stereo:extra",
  ]
  for chain in bad {
    let mut rejected = false
    ignore(decode_audio_parse_edits(chain)) catch {
      _ => rejected = true
    }
    if !rejected {
      fail("\{chain} should have been rejected")
    }
  }
}

///|
test "headphone apply takes repeated sidechain HRIRs and writes stereo" {
  let main_mux = @avf.wav_muxer_new(8000, 2, 16).unwrap()
  let main_samples : Array[Int32] = Array::makei(128, i => {
    if i % 2 == 0 {
      8192
    } else {
      -4096
    }
  })
  main_mux.write_samples(main_samples[:])
  let audio = @avf.decode_audio_file(main_mux.finish())

  let hrir0_mux = @avf.wav_muxer_new(8000, 2, 16).unwrap()
  let hrir0_samples : Array[Int32] = [32767, 0, 0, 0, 0, 0, 0, 0]
  hrir0_mux.write_samples(hrir0_samples[:])
  let hrir0 = @avf.decode_audio_file(hrir0_mux.finish())
  let hrir1_mux = @avf.wav_muxer_new(8000, 2, 16).unwrap()
  let hrir1_samples : Array[Int32] = [0, 32767, 0, 0, 0, 0, 0, 0]
  hrir1_mux.write_samples(hrir1_samples[:])
  let hrir1 = @avf.decode_audio_file(hrir1_mux.finish())

  let result = decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits("headphone=map=FL|FR:type=time"),
    integer_output=true,
    sidechains=[hrir0, hrir1],
  )
  assert_eq(result.channels(), 2)
  assert_eq(result.channel_mask(), 0x3U)
  assert_eq(result.samples()[0].length(), 64)
  let gain = 0.5011872336272722 * 32767.0 / 32768.0
  for i in 0..<64 {
    let expected_left = 0.25 * gain
    let expected_right = -0.125 * gain
    if (result.samples()[0][i] - expected_left).abs() > 0.0005 {
      fail(
        "left sample \{i}: got \{result.samples()[0][i]}, expected \{expected_left}",
      )
    }
    if (result.samples()[1][i] - expected_right).abs() > 0.0005 {
      fail(
        "right sample \{i}: got \{result.samples()[1][i]}, expected \{expected_right}",
      )
    }
  }
}
