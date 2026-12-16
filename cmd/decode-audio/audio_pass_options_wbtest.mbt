///|
test "bandpass and allpass parse their positional options in FFmpeg order" {
  guard decode_audio_parse_edits(
      "bandpass=1500:h:800:1:0.5,allpass=1000:q:0.707:1:all:0:1",
    )[:]
    is [Biquad(band), Biquad(phase)] else {
    fail("expected bandpass and allpass")
  }
  assert_true(band.kind is BandPass(constant_skirt_gain=true))
  assert_eq(band.frequency, 1500.0)
  assert_eq(band.width, 800.0)
  assert_true(band.width_type is Hertz)
  assert_eq(band.mix, 0.5)
  assert_true(phase.kind is AllPass(1))
  assert_eq(phase.frequency, 1000.0)
}

///|
test "bass and treble parse shelf gain and pole count" {
  guard decode_audio_parse_edits("bass,treble=3500:q:0.6:-3:1:0.5")[:]
    is [Biquad(low), Biquad(high)] else {
    fail("expected two shelf filters")
  }
  guard low.kind is Bass(2, bass_gain) else { fail("expected a bass filter") }
  guard high.kind is Treble(1, treble_gain) else {
    fail("expected a treble filter")
  }
  assert_eq(low.frequency, 100.0)
  assert_eq(low.width, 0.5)
  assert_eq(bass_gain, 0.0)
  assert_eq(high.frequency, 3500.0)
  assert_eq(treble_gain, -3.0)
  assert_eq(high.mix, 0.5)
}

///|
test "pass filters support the default cutoff and option aliases" {
  guard decode_audio_parse_edits("highpass,lowpass=1200:h:400:1:0.25:n=1:r=f64")[:]
    is [Biquad(high), Biquad(low)] else {
    fail("expected two pass filters")
  }
  assert_true(high.kind is HighPass(2))
  assert_eq(high.frequency, 3000.0)
  assert_true(low.kind is LowPass(1))
  assert_eq(low.frequency, 1200.0)
  assert_true(low.width_type is Hertz)
  assert_eq(low.width, 400.0)
  assert_eq(low.mix, 0.25)
  assert_true(low.normalize)
}

///|
test "equalizer gain and bandreject use their own positional options" {
  guard decode_audio_parse_edits("equalizer=2500:q:1:-4,bandreject=50:h:8:0.5")[:]
    is [Biquad(eq), Biquad(notch)] else {
    fail("expected two biquads")
  }
  guard eq.kind is Peaking(gain) else { fail("expected a peaking filter") }
  assert_eq(gain, -4.0)
  assert_eq(eq.frequency, 2500.0)
  assert_true(notch.kind is BandReject)
  assert_true(notch.width_type is Hertz)
  assert_eq(notch.width, 8.0)
  assert_eq(notch.mix, 0.5)
}

///|
test "lowshelf and highshelf parse like bass and treble" {
  guard decode_audio_parse_edits("lowshelf=g=-6:p=1,highshelf=f=2500:w=0.7:g=3")[:]
    is [Biquad(low), Biquad(high)] else {
    fail("expected two shelf filters")
  }
  guard low.kind is LowShelf(1, low_gain) &&
    high.kind is HighShelf(2, high_gain) else {
    fail("expected a low and a high shelf")
  }
  assert_eq(low_gain, -6.0)
  assert_eq(high.frequency, 2500.0)
  assert_eq(high.width, 0.7)
  assert_eq(high_gain, 3.0)
}

///|
test "pass filters reject unsupported transforms and invalid parameters" {
  for
    spec in [
      "lowpass=f=-1", "lowpass=t=foo", "highpass=p=3", "highpass=m=2", "lowpass=r=s8", "lowpass=r=4",
      "highpass=b=-1", "highpass=b=40000", "allpass=b=16", "highpass=a=foo", "equalizer=g=901", "equalizer=p=1", "bandreject=g=2",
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
test "biquads parse their precision" {
  let cases : Array[(String, @avfilter.AudioBiquadPrecision?)] = [
    ("lowpass=r=auto", None),
    ("lowpass=r=-1", None),
    ("lowpass=r=s16", Some(Int16)),
    ("lowpass=r=i16", Some(Int16)),
    ("lowpass=r=0", Some(Int16)),
    ("lowpass=r=s32", Some(Int32)),
    ("lowpass=r=i32", Some(Int32)),
    ("lowpass=r=1", Some(Int32)),
    ("lowpass=r=f32", Some(Float)),
    ("lowpass=r=2", Some(Float)),
    ("lowpass=r=f64", Some(Double)),
    ("lowpass=r=3", Some(Double)),
  ]
  for entry in cases {
    let (spec, expected) = entry
    guard decode_audio_parse_edits(spec)[:] is [Biquad(filter)] else {
      fail("expected one biquad for \{spec}")
    }
    assert_eq(filter.precision, expected)
  }
  // Unset means auto.
  guard decode_audio_parse_edits("highshelf=g=3")[:] is [Biquad(filter)] else {
    fail("expected one biquad")
  }
  assert_eq(filter.precision, None)
}

///|
test "biquads parse their transform" {
  let cases : Array[(String, @avfilter.AudioBiquadTransform)] = [
    ("lowpass=a=di", DirectFormI),
    ("lowpass=a=0", DirectFormI),
    ("lowpass=a=dii", DirectFormII),
    ("lowpass=a=1", DirectFormII),
    ("lowpass=a=tdi", TransposedDirectFormI),
    ("lowpass=a=2", TransposedDirectFormI),
    ("lowpass=a=tdii", TransposedDirectFormII),
    ("lowpass=a=3", TransposedDirectFormII),
    ("lowpass=a=latt", Lattice),
    ("lowpass=a=4", Lattice),
    ("lowpass=a=svf", StateVariable),
    ("lowpass=a=5", StateVariable),
    ("lowpass=a=zdf", ZeroDelay),
    ("lowpass=a=6", ZeroDelay),
    ("lowpass=transform=zdf:r=s16", ZeroDelay),
  ]
  for entry in cases {
    let (spec, expected) = entry
    guard decode_audio_parse_edits(spec)[:] is [Biquad(filter)] else {
      fail("expected one biquad for \{spec}")
    }
    assert_eq(filter.transform, expected)
  }
  // The default of FFmpeg.
  guard decode_audio_parse_edits("highshelf=g=3")[:] is [Biquad(filter)] else {
    fail("expected one biquad")
  }
  assert_eq(filter.transform, DirectFormI)
}

///|
test "biquads parse their block size" {
  for
    entry in [
      ("lowpass=b=256", 256),
      ("lowpass=blocksize=256", 256),
      ("bass=g=3:b=0", 0),
      ("highshelf=g=3:b=32768", 32768),
    ] {
    let (spec, expected) = entry
    guard decode_audio_parse_edits(spec)[:] is [Biquad(filter)] else {
      fail("expected one biquad for \{spec}")
    }
    assert_eq(filter.block_size, expected)
  }
  // The default of FFmpeg.
  guard decode_audio_parse_edits("highshelf=g=3")[:] is [Biquad(filter)] else {
    fail("expected one biquad")
  }
  assert_eq(filter.block_size, 0)
}

///|
test "tiltshelf parses its shelf options and default settings" {
  guard decode_audio_parse_edits(
      "tiltshelf=3000:q:0.5:6:1:0.75:n=1:r=f64:transform=zdf:blocksize=16",
    )[:]
    is [Biquad(tilt)] else {
    fail("expected a tiltshelf filter")
  }
  guard tilt.kind is TiltShelf(1, tilt_gain) else {
    fail("expected a tiltshelf filter")
  }
  assert_eq(tilt_gain, 6.0)
  assert_eq(tilt.frequency, 3000.0)
  assert_true(tilt.width_type is QFactor)
  assert_eq(tilt.width, 0.5)
  assert_eq(tilt.mix, 0.75)
  assert_true(tilt.normalize)
  assert_true(tilt.precision is Some(Double))
  assert_true(tilt.transform is ZeroDelay)
  assert_eq(tilt.block_size, 16)
  guard decode_audio_parse_edits("tiltshelf")[:] is [Biquad(default_tilt)] else {
    fail("expected a default tiltshelf filter")
  }
  assert_true(default_tilt.kind is TiltShelf(2, 0.0))
  assert_eq(default_tilt.frequency, 3000.0)
  assert_eq(default_tilt.width, 0.5)
  assert_eq(default_tilt.mix, 1.0)
  assert_true(!default_tilt.normalize)
  assert_true(default_tilt.precision is None)
  assert_true(default_tilt.transform is DirectFormI)
  assert_eq(default_tilt.block_size, 0)
}

///|
test "biquad parses raw coefficients and positional options" {
  guard decode_audio_parse_edits(
      "biquad=a0=2:a1=-0.5:a2=0.25:b0=1:b1=-0.25:b2=0.125:mix=0.75:normalize=1:transform=svf:precision=f32:blocksize=8",
    )[:]
    is [Biquad(raw)] else {
    fail("expected a raw biquad filter")
  }
  guard raw.kind is Biquad(a0~, a1~, a2~, b0~, b1~, b2~) else {
    fail("expected a raw biquad filter")
  }
  assert_eq(a0, 2.0)
  assert_eq(a1, -0.5)
  assert_eq(a2, 0.25)
  assert_eq(b0, 1.0)
  assert_eq(b1, -0.25)
  assert_eq(b2, 0.125)
  assert_eq(raw.mix, 0.75)
  assert_true(raw.normalize)
  assert_true(raw.transform is StateVariable)
  assert_true(raw.precision is Some(Float))
  assert_eq(raw.block_size, 8)
  guard decode_audio_parse_edits("biquad=2:-0.5:0.25:1:-0.25:0.125:0.75:all:0:latt:f64:4")[:]
    is [Biquad(pos)] else {
    fail("expected a positional raw biquad filter")
  }
  guard pos.kind is Biquad(a0~, a1~, a2~, b0~, b1~, b2~) else {
    fail("expected a raw biquad filter")
  }
  assert_eq(a0, 2.0)
  assert_eq(a1, -0.5)
  assert_eq(a2, 0.25)
  assert_eq(b0, 1.0)
  assert_eq(b1, -0.25)
  assert_eq(b2, 0.125)
  assert_eq(pos.mix, 0.75)
  assert_true(!pos.normalize)
  assert_true(pos.transform is Lattice)
  assert_true(pos.precision is Some(Double))
  assert_eq(pos.block_size, 4)
  guard decode_audio_parse_edits("biquad")[:] is [Biquad(default_raw)] else {
    fail("expected a default raw biquad filter")
  }
  guard default_raw.kind is Biquad(a0~, a1~, a2~, b0~, b1~, b2~) else {
    fail("expected a raw biquad filter")
  }
  assert_eq(a0, 1.0)
  assert_eq(a1, 0.0)
  assert_eq(a2, 0.0)
  assert_eq(b0, 0.0)
  assert_eq(b1, 0.0)
  assert_eq(b2, 0.0)
}

///|
test "tiltshelf and biquad reject bad options" {
  let bad = [
    "tiltshelf=p=3", "tiltshelf=g=901", "tiltshelf=unknown=1",
    "biquad=a0=2147483648", "biquad=unknown=1", "biquad=a0=bad",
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
