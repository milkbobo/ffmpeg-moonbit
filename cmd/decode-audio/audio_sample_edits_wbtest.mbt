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
      Volume(gain, _) => gains.push(gain)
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
      assert_eq(five, 0x3FU)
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
      "volume=0.5*2", "volume", "asetrate=0", "asetrate=r=abc",
      "atempo=0.25", "atempo=101", "atempo=2.0:tempo=2.0",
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
///|
test "volume precision and aformat array options parse" {
  match
    decode_audio_parse_edits(
      "volume=precision=double:0.5,volume=0.333:precision=fixed,volume=1:precision=2,volume=1:2,volume=0.5",
    )[:] {
    [
      Volume(g0, p0),
      Volume(g1, p1),
      Volume(g2, p2),
      Volume(g3, p3),
      Volume(g4, p4),
    ] => {
      assert_eq([g0, g1, g2, g3, g4], [0.5, 0.333, 1.0, 1.0, 0.5])
      assert_true(p0 is VolumeDouble)
      assert_true(p1 is VolumeFixed)
      assert_true(p2 is VolumeDouble)
      assert_true(p3 is VolumeDouble)
      assert_true(p4 is VolumeFloat)
    }
    _ => fail("unexpected volume precision parse")
  }
  match
    decode_audio_parse_edits(
      "aformat=sample_fmts=s16|fltp:sample_rates=48000|44100:channel_layouts=stereo|mono",
    )[:] {
    [AFormat(formats~, rates~, layout~)] => {
      match formats {
        Some(list) => {
          assert_eq(list.length(), 2)
          assert_true(list[0] is S16)
          assert_true(list[1] is FltP)
        }
        None => fail("missing aformat sample_fmts")
      }
      match rates {
        Some(list) => assert_eq(list, [48000, 44100])
        None => fail("missing aformat sample_rates")
      }
      assert_eq(layout, Some(0x3U))
    }
    _ => fail("unexpected aformat parse")
  }
  match decode_audio_parse_edits("aformat=s16:22050:stereo")[:] {
    [AFormat(formats~, rates~, layout~)] => {
      match formats {
        Some(list) => {
          assert_eq(list.length(), 1)
          assert_true(list[0] is S16)
        }
        None => fail("missing positional sample_fmts")
      }
      match rates {
        Some(list) => assert_eq(list, [22050])
        None => fail("missing positional sample_rates")
      }
      assert_eq(layout, Some(0x3U))
    }
    _ => fail("unexpected positional aformat parse")
  }
  match decode_audio_parse_edits("aformat=cl=quad,aformat=f=s32|dblp:r=8000")[:] {
    [Remap(mask), AFormat(formats~, rates~, layout~)] => {
      assert_eq(mask, 0x33U)
      match formats {
        Some(list) => {
          assert_eq(list.length(), 2)
          assert_true(list[0] is S32)
          assert_true(list[1] is DblP)
        }
        None => fail("missing aformat sample_fmts")
      }
      match rates {
        Some(list) => assert_eq(list, [8000])
        None => fail("missing aformat sample_rates")
      }
      assert_eq(layout, None)
    }
    _ => fail("unexpected layout-only aformat parse")
  }
}

///|
test "volume precision and aformat reject malformed options" {
  for
    spec in [
      "volume=precision=3", "volume=precision=bogus", "volume=0.5:precision=fixed:extra",
      "volume=0.5:0.5:0.5", "volume=", "aformat=sample_fmts=s16x",
      "aformat=sample_fmts=", "aformat=sample_rates=0", "aformat=sample_rates=abc",
      "aformat=sample_rates=22050|", "aformat=channel_layouts=stereo|bogus",
      "aformat=sample_fmts=s16:unknown=1", "aformat=sample_fmts=s16:22050:stereo:extra",
    ] {
    let mut rejected = false
    ignore(decode_audio_parse_edits(spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}

///|
test "volume precision fixed and double follow the link sample format" {
  let mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  mux.write_samples([16384, -16384, 8192])
  let wav = mux.finish()
  let audio = @avf.decode_audio_file(wav)
  let fixed = decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits("volume=0.333:precision=fixed"),
    integer_output=true,
  )
  assert_eq(fixed.samples(), [
    [5440.0 / 32768.0, -5440.0 / 32768.0, 2720.0 / 32768.0],
  ])
  let doubled = decode_audio_apply_edits(
    @avf.decode_audio_file(wav),
    decode_audio_parse_edits("volume=0.333:precision=double"),
    integer_output=true,
  )
  assert_eq(doubled.samples(), [[0.5 * 0.333, -0.5 * 0.333, 0.25 * 0.333]])
  // A float source is converted to s16 before the fixed-point path.
  let fmux = @avf.wav_muxer_new(8000, 1, 32, float=true).unwrap()
  fmux.write_float_samples([
    Float::from_double(0.5), Float::from_double(-0.25),
  ])
  let faudio = @avf.decode_audio_file(fmux.finish())
  let from_float = decode_audio_apply_edits(
    faudio,
    decode_audio_parse_edits("volume=0.5:precision=fixed"),
    integer_output=true,
  )
  assert_eq(from_float.samples(), [[0.25, -0.125]])
  // s32 input stays s32 through the negotiation.
  let smux = @avf.wav_muxer_new(8000, 1, 32).unwrap()
  smux.write_samples([1073741824, -1073741824])
  let saudio = @avf.decode_audio_file(smux.finish())
  let s32_fixed = decode_audio_apply_edits(
    saudio,
    decode_audio_parse_edits("volume=0.333:precision=fixed"),
    integer_output=true,
  )
  assert_eq(s32_fixed.samples(), [
    [0.166015625, -0.166015625],
  ])
}

///|
test "aformat converts sample formats and picks the nearest rate" {
  let smux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  smux.write_samples([255, 256, -1, 32767])
  let saudio = @avf.decode_audio_file(smux.finish())
  let u8 = decode_audio_apply_edits(
    saudio,
    decode_audio_parse_edits("aformat=sample_fmts=u8"),
    integer_output=true,
  )
  assert_eq(u8.samples(), [
    [0.0, 1.0 / 128.0, -1.0 / 128.0, 127.0 / 128.0],
  ])
  // Float to s16 uses lrintf rounding (halves to even).
  let fmux = @avf.wav_muxer_new(8000, 1, 32, float=true).unwrap()
  fmux.write_float_samples([
    Float::from_double(0.5),
    Float::from_double(-0.25),
    Float::from_double(0.5 / 32768.0),
    Float::from_double(1.5 / 32768.0),
  ])
  let faudio = @avf.decode_audio_file(fmux.finish())
  let s16 = decode_audio_apply_edits(
    faudio,
    decode_audio_parse_edits("aformat=sample_fmts=s16"),
    integer_output=true,
  )
  assert_eq(s16.samples(), [[0.5, -0.25, 0.0, 2.0 / 32768.0]])
  // sample_rates picks the allowed rate closest to the input rate.
  let rmux = @avf.wav_muxer_new(44100, 1, 16).unwrap()
  rmux.write_samples(Array::make(4410, 1000))
  let raudio = @avf.decode_audio_file(rmux.finish())
  let nearest = decode_audio_apply_edits(
    raudio,
    decode_audio_parse_edits("aformat=sample_rates=8000|22050"),
    integer_output=true,
  )
  assert_eq(nearest.sample_rate(), 22050)
  let kept = decode_audio_apply_edits(
    raudio,
    decode_audio_parse_edits("aformat=sample_rates=8000|44100"),
    integer_output=true,
  )
  assert_eq(kept.sample_rate(), 44100)
  assert_eq(kept.samples()[0].length(), 4410)
}
