///|
test "afwtdn defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("afwtdn")[0]
    is AFwtdn(
      sigma~,
      levels~,
      wavelet~,
      percent~,
      profile~,
      adaptive~,
      nb_samples~,
      softness~,
    ) else {
    fail("expected afwtdn")
  }
  assert_eq(sigma, 0.0)
  assert_eq(levels, 10)
  assert_true(wavelet is Sym10)
  assert_eq(percent, 85.0)
  assert_false(profile)
  assert_false(adaptive)
  assert_eq(nb_samples, 8192)
  assert_eq(softness, 1.0)

  guard decode_audio_parse_edits(
      "afwtdn=sigma=0.25:levels=6:wavet=coif5:percent=50:profile=1:adaptive=1:samples=2048:softness=3.5",
    )[0]
    is AFwtdn(
      sigma=s2,
      levels=l2,
      wavelet=w2,
      percent=p2,
      profile=pr2,
      adaptive=ad2,
      nb_samples=n2,
      softness=so2,
    ) else {
    fail("expected afwtdn")
  }
  assert_eq(s2, 0.25)
  assert_eq(l2, 6)
  assert_true(w2 is Coif5)
  assert_eq(p2, 50.0)
  assert_true(pr2)
  assert_true(ad2)
  assert_eq(n2, 2048)
  assert_eq(so2, 3.5)
}

///|
test "afwtdn positional arguments and wavelet aliases parse" {
  guard decode_audio_parse_edits("afwtdn=0.05:4:bl3:90:1:0:1024:2")[0]
    is AFwtdn(
      sigma~,
      levels~,
      wavelet~,
      percent~,
      profile~,
      adaptive~,
      nb_samples~,
      softness~,
    ) else {
    fail("expected afwtdn")
  }
  assert_eq(sigma, 0.05)
  assert_eq(levels, 4)
  assert_true(wavelet is Bl3)
  assert_eq(percent, 90.0)
  assert_true(profile)
  assert_false(adaptive)
  assert_eq(nb_samples, 1024)
  assert_eq(softness, 2.0)

  for name in ["sym2", "sym4", "rbior68", "deb10", "sym10", "coif5", "bl3", "0", "6"] {
    assert_true(
      decode_audio_parse_edits("afwtdn=wavet=" + name)[0] is AFwtdn(..),
    )
  }
}

///|
test "afwtdn rejects out-of-range and unknown options" {
  for
    spec in [
      "afwtdn=sigma=-0.1", "afwtdn=sigma=1.1", "afwtdn=levels=0",
      "afwtdn=levels=13", "afwtdn=wavet=haar", "afwtdn=percent=101",
      "afwtdn=samples=256", "afwtdn=samples=65537", "afwtdn=softness=11",
      "afwtdn=bogus=1",
    ] {
    let rejected = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
