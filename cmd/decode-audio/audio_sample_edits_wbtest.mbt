///|
test "audio filter time units match FFmpeg sample conversion" {
  assert_eq(pcm_edit_seconds("0.0001875").samples(8000), 1L)
  assert_eq(pcm_edit_seconds("0.375ms").samples(8000), 3L)
  assert_eq(pcm_edit_seconds("875us").samples(8000), 7L)
  assert_eq(pcm_edit_seconds("1.25s").samples(48000), 60000L)
  assert_eq(pcm_delay_amount("0.2").samples(8000), 1L)
  assert_eq(pcm_delay_amount("0.5ms").samples(8000), 4L)
  assert_eq(pcm_delay_amount("7S").samples(8000), 7L)
  assert_eq(pcm_delay_amount("1s").samples(8000), 8000L)
}

///|
test "audio filter options retain order and independent channel delays" {
  let filters = decode_audio_parse_edits(
    "atrim=start_sample=2:end_sample=9,adelay=delays=3S|1S:all=1,apad=whole_len=13",
  )
  match filters[:] {
    [
      Trim(Some(first), Some(EndAt(last))),
      Delay(delays, repeat_last~),
      Pad(length, minimum~),
    ] => {
      assert_eq(first.samples(8000), 2L)
      assert_eq(last.samples(8000), 9L)
      assert_eq(delays.map(delay => delay.samples(8000)), [3L, 1L])
      assert_true(repeat_last)
      assert_eq(length.samples(8000), 13L)
      assert_true(minimum)
    }
    _ => fail("unexpected audio filter chain")
  }
}

///|
test "audio filter chains reject conflicting and unbounded options" {
  for
    spec in [
      "atrim=start=1:start_sample=8", "atrim=end=2:duration=1", "adelay=2S|", "adelay=3S:all=2",
      "apad", "apad=pad_len=2:whole_len=5", "apad=pad_len=-1",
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
