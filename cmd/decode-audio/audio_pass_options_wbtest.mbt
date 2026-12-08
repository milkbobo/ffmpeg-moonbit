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
test "pass filters reject unsupported transforms and invalid parameters" {
  for
    spec in [
      "lowpass=f=-1", "lowpass=t=foo", "highpass=p=3", "highpass=m=2", "lowpass=r=s16",
      "highpass=b=32", "highpass=a=tdii", "equalizer=g=901", "equalizer=p=1", "bandreject=g=2",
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
