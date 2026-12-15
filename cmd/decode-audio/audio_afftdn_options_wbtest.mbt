// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afftdn.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR THE PURPOSE.

///|
test "afftdn defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("afftdn")[0]
    is AFftDn(
      noise_reduction~,
      noise_floor~,
      noise_type~,
      band_noise~,
      residual_floor~,
      track_noise~,
      track_residual~,
      output_mode~,
      ratio~,
      floor_offset~,
      noise_floor_link~,
      band_multiplier~,
      sample_noise_mode~,
      gain_smooth~,
    ) else {
    fail("expected afftdn")
  }
  assert_eq(noise_reduction, 12.0)
  assert_eq(noise_floor, -50.0)
  assert_eq(noise_type, FftDnWhite)
  assert_eq(band_noise, "")
  assert_eq(residual_floor, -38.0)
  assert_false(track_noise)
  assert_false(track_residual)
  assert_eq(output_mode, FftDnOut)
  assert_eq(ratio, 0.5)
  assert_eq(floor_offset, 1.0)
  assert_eq(noise_floor_link, FftDnLinkMin)
  assert_eq(band_multiplier, 1.25)
  assert_eq(sample_noise_mode, FftDnSampleNone)
  assert_eq(gain_smooth, 0)
  guard decode_audio_parse_edits(
      "afftdn=nr=30:nf=-60:nt=custom:bn=1|2|3:rf=-25:tn=true:tr=on:om=noise:ad=0.25:fo=-1.5:nl=max:bm=2.5:sn=start:gs=7",
    )[0]
    is AFftDn(
      noise_reduction~,
      noise_floor~,
      noise_type~,
      band_noise~,
      residual_floor~,
      track_noise~,
      track_residual~,
      output_mode~,
      ratio~,
      floor_offset~,
      noise_floor_link~,
      band_multiplier~,
      sample_noise_mode~,
      gain_smooth~,
    ) else {
    fail("expected afftdn")
  }
  assert_eq(noise_reduction, 30.0)
  assert_eq(noise_floor, -60.0)
  assert_eq(noise_type, FftDnCustom)
  assert_eq(band_noise, "1|2|3")
  assert_eq(residual_floor, -25.0)
  assert_true(track_noise)
  assert_true(track_residual)
  assert_eq(output_mode, FftDnNoise)
  assert_eq(ratio, 0.25)
  assert_eq(floor_offset, -1.5)
  assert_eq(noise_floor_link, FftDnLinkMax)
  assert_eq(band_multiplier, 2.5)
  assert_eq(sample_noise_mode, FftDnSampleStart)
  assert_eq(gain_smooth, 7)
}

///|
test "afftdn float options narrow to the float the option stores" {
  guard decode_audio_parse_edits("afftdn=nr=0.01:nf=-50.5:bm=1.1:ad=0.1")[0]
    is AFftDn(noise_reduction~, noise_floor~, band_multiplier~, ratio~, ..) else {
    fail("expected afftdn")
  }
  // The range holds for the parsed value, 0.01 included; the filter then
  // runs on the nearest float, which is below 0.01.
  assert_eq(noise_reduction, Float::from_double(0.01).to_double())
  assert_true(noise_reduction < 0.01)
  assert_eq(noise_floor, -50.5)
  assert_eq(band_multiplier, Float::from_double(1.1).to_double())
  assert_eq(ratio, Float::from_double(0.1).to_double())
  guard decode_audio_parse_edits("afftdn=nr=12.34567:nf=-50.123456")[0]
    is AFftDn(noise_reduction~, noise_floor~, ..) else {
    fail("expected afftdn")
  }
  assert_eq(noise_reduction, Float::from_double(12.34567).to_double())
  assert_eq(noise_floor, Float::from_double(-50.123456).to_double())
}

///|
test "afftdn positional arguments fill the upstream order" {
  guard decode_audio_parse_edits(
      "afftdn=25:-45:vinyl:-30:-25:1:1:i:0.25:-1.5:max:2.5:start:10",
    )[0]
    is AFftDn(
      noise_reduction~,
      noise_floor~,
      noise_type~,
      band_noise~,
      residual_floor~,
      track_noise~,
      track_residual~,
      output_mode~,
      ratio~,
      floor_offset~,
      noise_floor_link~,
      band_multiplier~,
      sample_noise_mode~,
      gain_smooth~,
    ) else {
    fail("expected afftdn")
  }
  assert_eq(noise_reduction, 25.0)
  assert_eq(noise_floor, -45.0)
  assert_eq(noise_type, FftDnVinyl)
  assert_eq(band_noise, "-30")
  assert_eq(residual_floor, -25.0)
  assert_true(track_noise)
  assert_true(track_residual)
  assert_eq(output_mode, FftDnIn)
  assert_eq(ratio, 0.25)
  assert_eq(floor_offset, -1.5)
  assert_eq(noise_floor_link, FftDnLinkMax)
  assert_eq(band_multiplier, 2.5)
  assert_eq(sample_noise_mode, FftDnSampleStart)
  assert_eq(gain_smooth, 10)
  // Numeric constants and the short names work too.
  guard decode_audio_parse_edits("afftdn=nt=2:om=0:nl=3:sn=end")[0]
    is AFftDn(
      noise_type~,
      output_mode~,
      noise_floor_link~,
      sample_noise_mode~,
      ..
    ) else {
    fail("expected afftdn")
  }
  assert_eq(noise_type, FftDnShellac)
  assert_eq(output_mode, FftDnIn)
  assert_eq(noise_floor_link, FftDnLinkAverage)
  assert_eq(sample_noise_mode, FftDnSampleStop)
}

///|
test "afftdn rejects out-of-range and unknown options" {
  let bad = [
    "afftdn=nr=0.0099999", "afftdn=nr=97.1", "afftdn=nf=-81", "afftdn=nf=-19", "afftdn=nt=4",
    "afftdn=nt=x", "afftdn=rf=-81", "afftdn=rf=-19", "afftdn=tn=2", "afftdn=tr=maybe",
    "afftdn=om=3", "afftdn=ad=-0.1", "afftdn=ad=1.1", "afftdn=fo=-2.5", "afftdn=fo=2.5",
    "afftdn=nl=4", "afftdn=bm=0.19", "afftdn=bm=5.1", "afftdn=sn=3", "afftdn=sn=x",
    "afftdn=gs=-1", "afftdn=gs=51", "afftdn=bogus=1", "afftdn=1:2:3:4:5:6:7:8:9:10:11:12:13:14:15",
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
