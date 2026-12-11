// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_speechnorm.c and libavfilter/af_dynaudnorm.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "speechnorm parses its options" {
  guard decode_audio_parse_edits("speechnorm=p=0.8:e=3:c=1.5:t=0.05:r=0.01:f=0.02:i=1:l=1:m=0.1:h=all")[:]
    is [SpeechNorm(norm)] else {
    fail("expected speechnorm")
  }
  assert_eq(norm.peak, 0.8)
  assert_eq(norm.expansion, 3.0)
  assert_eq(norm.compression, 1.5)
  assert_eq(norm.threshold, 0.05)
  assert_eq(norm.raise_amount, 0.01)
  assert_eq(norm.fall, 0.02)
  assert_true(norm.invert)
  assert_true(norm.link)
  assert_eq(norm.rms, 0.1)
  // The defaults of FFmpeg.
  guard decode_audio_parse_edits("speechnorm")[:] is [SpeechNorm(defaults)] else {
    fail("expected the default options")
  }
  assert_eq(defaults.peak, 0.95)
  assert_eq(defaults.expansion, 2.0)
  assert_eq(defaults.compression, 2.0)
  assert_eq(defaults.threshold, 0.0)
  assert_eq(defaults.raise_amount, 0.001)
  assert_eq(defaults.fall, 0.001)
  assert_false(defaults.invert)
  assert_false(defaults.link)
  assert_eq(defaults.rms, 0.0)
  // The positional order is the one of FFmpeg's option table.
  guard decode_audio_parse_edits("speechnorm=0.7:3:1.1:0.1")[:]
    is [SpeechNorm(positional)] else {
    fail("expected positional speechnorm options")
  }
  assert_eq(positional.peak, 0.7)
  assert_eq(positional.expansion, 3.0)
  assert_eq(positional.compression, 1.1)
  assert_eq(positional.threshold, 0.1)
}

///|
test "dynaudnorm parses its options" {
  guard decode_audio_parse_edits("dynaudnorm=f=250:g=15:p=0.8:m=5:r=0.1:n=0:c=1:b=1:s=1.5:t=0.1:o=0.25")[:]
    is [Dynaudnorm(norm)] else {
    fail("expected dynaudnorm")
  }
  assert_eq(norm.frame_length, 250)
  assert_eq(norm.gaussian_size, 15)
  assert_eq(norm.peak, 0.8)
  assert_eq(norm.max_gain, 5.0)
  assert_eq(norm.target_rms, 0.1)
  assert_false(norm.coupling)
  assert_true(norm.dc_correction)
  assert_true(norm.alt_boundary)
  assert_eq(norm.compress, 1.5)
  assert_eq(norm.threshold, 0.1)
  assert_eq(norm.overlap, 0.25)
  // The defaults of FFmpeg.
  guard decode_audio_parse_edits("dynaudnorm")[:] is [Dynaudnorm(defaults)] else {
    fail("expected the default options")
  }
  assert_eq(defaults.frame_length, 500)
  assert_eq(defaults.gaussian_size, 31)
  assert_eq(defaults.peak, 0.95)
  assert_eq(defaults.max_gain, 10.0)
  assert_eq(defaults.target_rms, 0.0)
  assert_true(defaults.coupling)
  assert_false(defaults.dc_correction)
  assert_false(defaults.alt_boundary)
  assert_eq(defaults.compress, 0.0)
  assert_eq(defaults.threshold, 0.0)
  assert_eq(defaults.overlap, 0.0)
  // The positional order is the one of FFmpeg's option table.
  guard decode_audio_parse_edits("dynaudnorm=250:15:0.8:5")[:]
    is [Dynaudnorm(positional)] else {
    fail("expected positional dynaudnorm options")
  }
  assert_eq(positional.frame_length, 250)
  assert_eq(positional.gaussian_size, 15)
  assert_eq(positional.peak, 0.8)
  assert_eq(positional.max_gain, 5.0)
}

///|
test "speechnorm and dynaudnorm reject invalid parameters" {
  for
    spec in [
      "speechnorm=peak=2",
      "speechnorm=e=0.5",
      "speechnorm=c=51",
      "speechnorm=t=-1",
      "speechnorm=r=2",
      "speechnorm=i=2",
      "speechnorm=h=FL",
      "speechnorm=unknown=1",
      "dynaudnorm=f=5",
      "dynaudnorm=framelen=8001",
      "dynaudnorm=g=2",
      "dynaudnorm=gausssize=302",
      "dynaudnorm=g=abc",
      "dynaudnorm=m=0.5",
      "dynaudnorm=r=2",
      "dynaudnorm=s=31",
      "dynaudnorm=o=1.5",
      "dynaudnorm=n=2",
      "dynaudnorm=h=FL",
      "dynaudnorm=v=1",
      "dynaudnorm=unknown=1",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=spec)
  }
}

///|
test "anull, acopy and asetnsamples parse their options" {
  guard decode_audio_parse_edits("anull,acopy")[:] is [Null, Null] else {
    fail("expected pass-through filters")
  }
  // The defaults of FFmpeg: 1024 samples, and the last frame is padded.
  guard decode_audio_parse_edits("asetnsamples")[:]
    is [SetSamples(count=1024L, pad=true)] else {
    fail("expected the default asetnsamples options")
  }
  guard decode_audio_parse_edits("asetnsamples=n=1000:p=0")[:]
    is [SetSamples(count=1000L, pad=false)] else {
    fail("expected named asetnsamples options")
  }
  guard decode_audio_parse_edits("asetnsamples=1000:1")[:]
    is [SetSamples(count=1000L, pad=true)] else {
    fail("expected positional asetnsamples options")
  }
  for
    spec in ["anull=x=1", "acopy=1", "asetnsamples=n=0", "asetnsamples=p=2", "asetnsamples=unknown=1"] {
    let invalid = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=spec)
  }
}
