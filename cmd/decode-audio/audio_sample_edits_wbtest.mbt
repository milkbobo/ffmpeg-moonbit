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

///|
test "volume, rate and tempo filters parse like FFmpeg options" {
  let filters = decode_audio_parse_edits(
    "volume=0.5,volume=-6dB,volume=volume=2,asetrate=22050,asetrate=r=44100,atempo=1.5,atempo=tempo=0.5",
  )
  let gains = []
  let rates = []
  let tempos = []
  for filter in filters {
    match filter {
      Volume(gain) => gains.push(gain)
      SetRate(rate) => rates.push(rate)
      Tempo(tempo) => tempos.push(tempo)
      _ => fail("unexpected filter")
    }
  }
  assert_eq(gains, [0.5, 0.5011872336272722, 2.0])
  assert_eq(rates, [22050, 44100])
  assert_eq(tempos, [1.5, 0.5])
}

///|
test "areverse and finite aloop accept filter chain options" {
  match
    decode_audio_parse_edits(
      "areverse,aloop=2:8:3,aloop=size=4:start=2:loop=1,aloop",
    )[:] {
    [Reverse, Loop(2L, 8L, 3L), Loop(1L, 4L, 2L), Loop(0L, 0L, 0L)] => ()
    _ => fail("unexpected reverse and loop filters")
  }
  for
    spec in [
      "areverse=1", "aloop=-1:2", "aloop=1:-2", "aloop=1:2:-1", "aloop=1:2:0:1",
      "aloop=size=2147483648", "aloop=time=2s",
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
test "aformat takes the first layout and aresample takes a rate" {
  match decode_audio_parse_edits(
    "aformat=channel_layouts=5.1|stereo,aformat=cl=quad,aresample=16000,aresample=sample_rate=8000,aresample=r=48000,aresample",
  )[:] {
    [Remap(five), Remap(quad), Resample(a), Resample(b), Resample(c), Resample(d)] => {
      assert_eq(five, 0x60FU)
      assert_eq(quad, 0x33U)
      assert_eq([a, b, c, d], [16000, 8000, 48000, 0])
    }
    _ => fail("unexpected layout and resample filters")
  }
}

///|
test "the source domain follows the decoder's sample format" {
  assert_true(pcm_source_domain("pcm_s16le") is Signed16)
  assert_true(pcm_source_domain("pcm_u8") is Unsigned8)
  assert_true(pcm_source_domain("pcm_s24le") is Signed32)
  assert_true(pcm_source_domain("aac") is Floating)
  assert_true(pcm_source_domain("mp3") is Floating)
  assert_true(pcm_source_domain("flac") is Signed16)
  assert_true(pcm_source_domain("wmalossless") is Signed16)
}

///|
test "output formats that keep float samples" {
  assert_false(decode_audio_integer_output("mp3"))
  assert_false(decode_audio_integer_output("caf_f32le"))
  assert_true(decode_audio_integer_output("wav"))
  assert_true(decode_audio_integer_output("flac"))
}

///|
test "level and layout filters reject what they do not support" {
  for
    spec in [
      "volume=0.5*2", "volume=precision=fixed", "volume", "asetrate=0", "asetrate=r=abc",
      "atempo=0.25", "atempo=101", "atempo=2.0:tempo=2.0", "aformat=sample_fmts=s16",
      "aformat=channel_layouts=3", "aformat=channel_layouts", "aresample=osf=s16",
      "aresample=abc",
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
