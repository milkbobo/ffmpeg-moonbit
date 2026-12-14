///|
test "acrossover options parse splits, order, gains and precision" {
  let edit = decode_audio_parse_edits("acrossover")[0]
  guard edit is ACrossover(options) else { fail("not an acrossover") }
  assert_eq(options.splits, [500.0])
  assert_eq(options.order, 1)
  assert_eq(options.level_in.to_double(), 1.0)
  assert_eq(options.gains.length(), 2)
  assert_true(options.precision is None)

  let edit = decode_audio_parse_edits(
      "acrossover=200|1e3:20th:0.5:1|2x|-3dB:double",
    )[0]
  guard edit is ACrossover(options) else { fail("not an acrossover") }
  assert_eq(options.splits, [200.0, 1000.0])
  assert_eq(options.order, 9)
  assert_eq(options.level_in.to_double(), 0.5)
  // A gain without a band is dropped; `2x` reads as 2.
  assert_eq(options.gains.length(), 3)
  assert_eq(options.gains[0].to_double(), 1.0)
  assert_eq(options.gains[1].to_double(), 2.0)
  // `expf(-3 dB)`.
  assert_eq(options.gains[2].to_double(), 0.7079457640647888)
  assert_true(options.precision is Some(Double))
}

///|
test "acrossover options reject what the reference rejects" {
  for
    chain in [
      "acrossover=split=0", "acrossover=split=-5", "acrossover=split=1000|500", "acrossover=split=1000|1000.000001",
      "acrossover=split=1e39", "acrossover=split=1e-50", "acrossover=split=abc",
      "acrossover=split=500:gain=abc", "acrossover=split=500:order=3rd", "acrossover=split=500:order=11",
      "acrossover=split=500:precision=quad", "acrossover=split=500:level=2", "acrossover=split=500:bogus=1",
      "acrossover,volume=2", "acrossover=split=500:gain=nandB",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(chain))
      false
    } catch {
      _ => true
    }
    assert_true(invalid)
  }
}

///|
test "acrossover reads the syntax the reference accepts" {
  // Extra splits and gains beyond the limits are ignored; an empty
  // split list is one band.
  for
    chain in [
      "acrossover=split=500|1000:gain=1|2|3|4|5|6|7|8|9|10|11|12|13|14|15|16|17|18",
      "acrossover=split=", "acrossover=split=1e9|2e9", "acrossover=500|1e3:4th",
    ] {
    assert_true(decode_audio_parse_edits(chain)[:] is [ACrossover(_)])
  }
}
