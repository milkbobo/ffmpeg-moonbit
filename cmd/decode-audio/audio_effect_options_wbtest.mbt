///|
test "afade honors time bounds and keeps earlier PCM reusable" {
  guard decode_audio_parse_edits("afade=t=out:ss=3:ns=4:st=1ms:d=2ms:c=tri")[0]
    is Fade(fade) else {
    fail("expected afade")
  }
  let input = [[0.5, 0.5, 0.5, 0.5]]
  assert_eq(fade.apply(input, 1000).unwrap(), [[0.5, 0.5, 0.25, 0.0]])
  assert_eq(input, [[0.5, 0.5, 0.5, 0.5]])
}

///|
test "afade multiplies in the sample format of the chain" {
  guard decode_audio_parse_edits("afade=t=in:ns=3:c=tri")[0] is Fade(fade) else {
    fail("expected afade")
  }
  let unit = 12346.0 / 32768.0
  let input = [[unit, unit, unit], [-unit, -unit, -unit]]
  // s16 and s32 truncate toward zero: 12346/3 is 4115, -12346/3 is -4115.
  assert_eq(
    fade.apply(input, 1000, domain=Signed16).unwrap(),
    [
      [0.0, 4115.0 / 32768.0, 8230.0 / 32768.0],
      [-0.0, -4115.0 / 32768.0, -8230.0 / 32768.0],
    ],
  )
  assert_eq(
    fade.apply(input, 1000, domain=Signed32).unwrap()[0],
    [
      0.0,
      269702485.0 / 2147483648.0,
      539404970.0 / 2147483648.0,
    ],
  )
  // The float path rounds each product to float; the double path keeps it.
  guard decode_audio_parse_edits("afade=t=in:ns=2:c=tri")[0] is Fade(half) else {
    fail("expected afade")
  }
  let small = [[0.1, 0.1]]
  assert_eq(
    half.apply(small, 1000, domain=Floating).unwrap(),
    [[0.0, Float::from_double(0.05).to_double()]],
  )
  assert_eq(
    half.apply(small, 1000, domain=Floating, double=true).unwrap(),
    [[0.0, 0.05]],
  )
}

///|
test "aecho parses positional gains and tap pairs" {
  guard decode_audio_parse_edits("aecho=0.5:1:1|2:0.25|0.5")[0]
    is Echo(taps, in_gain~, out_gain~) else {
    fail("expected aecho")
  }
  assert_eq(taps, [(1.0, 0.25), (2.0, 0.5)])
  assert_eq(in_gain, 0.5)
  assert_eq(out_gain, 1.0)
}

///|
test "audio effect options reject invalid input" {
  for
    spec in [
      "afade=t=side", "afade=ns=0", "afade=c=bad", "aecho=in_gain=2", "aecho=delays=1|2:decays=0.5",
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
