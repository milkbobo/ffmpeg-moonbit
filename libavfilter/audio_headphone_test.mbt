// Unit tests for the port of libavfilter/af_headphone.c.
// Analytic impulse responses verify both the time-domain dot product and
// the frequency-domain FFT convolution, plus layout, LFE, gain and warning
// behavior. Reference vectors were not generated this round.

///|
fn hp_options(map : String) -> @libavfilter.AudioHeadphoneOptions {
  let options = @libavfilter.audio_headphone_default_options()
  {
    map,
    gain: options.gain,
    lfe_gain: options.lfe_gain,
    kind: options.kind,
    size: options.size,
    hrir_format: options.hrir_format,
  }
}

///|
fn hp_abs(value : Double) -> Double {
  if value < 0.0 {
    -value
  } else {
    value
  }
}

///|
fn hp_gain(nb_in : Int, gain_db : Double, lfe_db : Double) -> Double {
  @math.pow(10.0, (gain_db - 3.0 * nb_in.to_double() + lfe_db) / 20.0)
}

///|
fn hp_identity_stream() -> Array[Array[Double]] {
  [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
}

///|
fn hp_zero_stream() -> Array[Array[Double]] {
  [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
}

///|
fn hp_impulse_stream(index : Int, length : Int) -> Array[Array[Double]] {
  let left = Array::make(length, 0.0)
  let right = Array::make(length, 0.0)
  left[index] = 1.0
  [left, right]
}

///|
fn hp_assert_channel_delayed(
  actual : Array[Double],
  input : Array[Double],
  delay : Int,
  scale : Double,
  tolerance : Double,
) -> Unit raise {
  for i in 0..<actual.length() {
    let expected = if i >= delay && i - delay < input.length() {
      input[i - delay] * scale
    } else {
      0.0
    }
    if hp_abs(actual[i] - expected) > tolerance {
      fail(
        "sample \{i}: got \{actual[i]}, expected \{expected}",
      )
    }
  }
}

///|
test "audio_headphone rejects invalid inputs, options and HRIRs" {
  let mono : Array[Array[Double]] = [[0.0, 0.0, 0.0, 0.0]]
  let stereo : Array[Array[Double]] = [
    [0.0, 0.0, 0.0, 0.0],
    [0.0, 0.0, 0.0, 0.0],
  ]
  let identity = hp_identity_stream()
  let options = hp_options("FC")
  assert_true(
    @libavfilter.audio_headphone(
      [[0.0, 0.0], [0.0]],
      [identity],
      options~,
      channel_mask=0x4U,
    )
    is Err(_),
  )
  let options = hp_options("")
  assert_true(
    @libavfilter.audio_headphone(mono, [identity], options~, channel_mask=0x4U)
    is Err(_),
  )
  let options = hp_options("bogus")
  assert_true(
    @libavfilter.audio_headphone(mono, [identity], options~, channel_mask=0x4U)
    is Err(_),
  )
  let options = hp_options("FL")
  assert_true(
    @libavfilter.audio_headphone(
      stereo,
      [identity, identity],
      options~,
      channel_mask=0x3U,
    )
    is Err(_),
  )
  let options = hp_options("FL|FR")
  assert_true(
    @libavfilter.audio_headphone(stereo, [identity], options~, channel_mask=0x3U)
    is Err(_),
  )
  let options = hp_options("FL|FR")
  assert_true(
    @libavfilter.audio_headphone(
      stereo,
      [identity, identity, identity],
      options~,
      channel_mask=0x3U,
    )
    is Err(_),
  )
  let options = hp_options("FL|FR")
  assert_true(
    @libavfilter.audio_headphone(
      stereo,
      [identity, identity],
      options~,
      channel_mask=0x4U,
    )
    is Err(_),
  )
  let options = hp_options("FC")
  assert_true(
    @libavfilter.audio_headphone(
      mono,
      [[[1.0], [0.0], [0.0]]],
      options~,
      channel_mask=0x4U,
    )
    is Err(_),
  )
  let options = hp_options("FC")
  assert_true(
    @libavfilter.audio_headphone(
      mono,
      [[[1.0]]],
      options~,
      channel_mask=0x4U,
    )
    is Err(_),
  )
  let options = hp_options("FC")
  assert_true(
    @libavfilter.audio_headphone(
      mono,
      [[[], []]],
      options~,
      channel_mask=0x4U,
    )
    is Err(_),
  )
  let options = hp_options("FC")
  let long_left = Array::make(65537, 0.0)
  let long_right = Array::make(65537, 0.0)
  assert_true(
    @libavfilter.audio_headphone(
      mono,
      [[long_left, long_right]],
      options~,
      channel_mask=0x4U,
    )
    is Err(_),
  )
  let options = hp_options("FC")
  {
    let options : @libavfilter.AudioHeadphoneOptions = {
      map: options.map,
      gain: Float::from_double(-21.0),
      lfe_gain: options.lfe_gain,
      kind: options.kind,
      size: options.size,
      hrir_format: options.hrir_format,
    }
    assert_true(
      @libavfilter.audio_headphone(mono, [identity], options~, channel_mask=0x4U)
      is Err(_),
    )
  }
  {
    let options : @libavfilter.AudioHeadphoneOptions = {
      map: options.map,
      gain: options.gain,
      lfe_gain: Float::from_double(41.0),
      kind: options.kind,
      size: options.size,
      hrir_format: options.hrir_format,
    }
    assert_true(
      @libavfilter.audio_headphone(mono, [identity], options~, channel_mask=0x4U)
      is Err(_),
    )
  }
  {
    let options : @libavfilter.AudioHeadphoneOptions = {
      map: options.map,
      gain: options.gain,
      lfe_gain: options.lfe_gain,
      kind: options.kind,
      size: 1023,
      hrir_format: options.hrir_format,
    }
    assert_true(
      @libavfilter.audio_headphone(mono, [identity], options~, channel_mask=0x4U)
      is Err(_),
    )
  }
  let options = hp_options("FC")
  let multich_options : @libavfilter.AudioHeadphoneOptions = {
    map: options.map,
    gain: options.gain,
    lfe_gain: options.lfe_gain,
    kind: options.kind,
    size: options.size,
    hrir_format: @libavfilter.HrirMultiChannel,
  }
  assert_true(
    @libavfilter.audio_headphone(
      stereo,
      [[Array::make(3, 0.0), Array::make(3, 0.0), Array::make(3, 0.0)]],
      options=multich_options,
      channel_mask=0x3U,
    )
    is Err(_),
  )
  let large_options : @libavfilter.AudioHeadphoneOptions = {
    map: options.map,
    gain: options.gain,
    lfe_gain: options.lfe_gain,
    kind: @libavfilter.HeadphoneFrequency,
    size: 96000,
    hrir_format: options.hrir_format,
  }
  let long_stream = hp_impulse_stream(0, 40000)
  assert_true(
    @libavfilter.audio_headphone(
      mono,
      [long_stream],
      options=large_options,
      channel_mask=0x4U,
    )
    is Err(_),
  )
}

///|
test "headphone identity and delayed impulse match in both domains" {
  let length = 2500
  let input : Array[Double] = Array::makei(length, i => {
    @math.sin(i.to_double() * 0.017) * 0.5 + 0.1
  })
  for kind in [@libavfilter.HeadphoneTime, @libavfilter.HeadphoneFrequency] {
    let gains = hp_gain(1, 0.0, 0.0)
    let options = hp_options("FC")
    let identity_options : @libavfilter.AudioHeadphoneOptions = {
      map: options.map,
      gain: options.gain,
      lfe_gain: options.lfe_gain,
      kind,
      size: options.size,
      hrir_format: options.hrir_format,
    }
    let result = @libavfilter
      .audio_headphone([input], [hp_identity_stream()], options=identity_options, channel_mask=0x4U)
      .unwrap()
    assert_eq(result.pcm.length(), 2)
    assert_eq(result.pcm[0].length(), length)
    assert_eq(result.pcm[1].length(), length)
    assert_true(result.warnings.is_empty())
    hp_assert_channel_delayed(result.pcm[0], input, 0, gains, 0.0005)
    for value in result.pcm[1] {
      assert_true(hp_abs(value) < 0.0000001)
    }
    let delayed_options : @libavfilter.AudioHeadphoneOptions = {
      map: options.map,
      gain: options.gain,
      lfe_gain: options.lfe_gain,
      kind,
      size: options.size,
      hrir_format: options.hrir_format,
    }
    let delayed = @libavfilter
      .audio_headphone(
        [input],
        [hp_impulse_stream(2, 4)],
        options=delayed_options,
        channel_mask=0x4U,
      )
      .unwrap()
    hp_assert_channel_delayed(delayed.pcm[0], input, 2, gains, 0.0005)
    for value in delayed.pcm[1] {
      assert_true(hp_abs(value) < 0.0000001)
    }
  }
  let options = hp_options("FC")
  let time_options : @libavfilter.AudioHeadphoneOptions = {
    map: options.map,
    gain: options.gain,
    lfe_gain: options.lfe_gain,
    kind: @libavfilter.HeadphoneTime,
    size: options.size,
    hrir_format: options.hrir_format,
  }
  let defaults = @libavfilter
    .audio_headphone([input], [hp_identity_stream()], options=time_options)
    .unwrap()
  let explicit = @libavfilter
    .audio_headphone(
      [input],
      [hp_identity_stream()],
      options=time_options,
      channel_mask=0x4U,
    )
    .unwrap()
  assert_eq(defaults.pcm, explicit.pcm)
}

///|
test "headphone frequency convolution wraps a long IR across frames" {
  let length = 3000
  let input : Array[Double] = Array::makei(length, i => {
    @math.sin(i.to_double() * 0.013) * 0.4
  })
  let delay = 1050
  let stream = hp_impulse_stream(delay, 1100)
  let base = hp_options("FC")
  let options : @libavfilter.AudioHeadphoneOptions = {
    map: base.map,
    gain: base.gain,
    lfe_gain: base.lfe_gain,
    kind: @libavfilter.HeadphoneFrequency,
    size: 1024,
    hrir_format: base.hrir_format,
  }
  let result = @libavfilter
    .audio_headphone([input], [stream], options~, channel_mask=0x4U)
    .unwrap()
  assert_eq(result.pcm[0].length(), length)
  hp_assert_channel_delayed(
    result.pcm[0],
    input,
    delay,
    hp_gain(1, 0.0, 0.0),
    0.001,
  )
  for value in result.pcm[1] {
    assert_true(hp_abs(value) < 0.0000001)
  }
}

///|
test "headphone stereo mode and multich HRIR mode agree" {
  let length = 600
  let left = Array::makei(length, i => {
    @math.sin(i.to_double() * 0.021) * 0.4
  })
  let right = Array::makei(length, i => {
    @math.cos(i.to_double() * 0.031) * 0.3
  })
  let gains = hp_gain(2, 0.0, 0.0)
  for kind in [@libavfilter.HeadphoneTime, @libavfilter.HeadphoneFrequency] {
    let base = hp_options("FL|FR")
    let stereo_options : @libavfilter.AudioHeadphoneOptions = {
      map: base.map,
      gain: base.gain,
      lfe_gain: base.lfe_gain,
      kind,
      size: base.size,
      hrir_format: @libavfilter.HrirStereo,
    }
    let stereo_result = @libavfilter
      .audio_headphone(
        [left, right],
        [hp_impulse_stream(0, 3), [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0]]],
        options=stereo_options,
        channel_mask=0x3U,
      )
      .unwrap()
    hp_assert_channel_delayed(stereo_result.pcm[0], left, 0, gains, 0.0005)
    hp_assert_channel_delayed(stereo_result.pcm[1], right, 0, gains, 0.0005)
    let multich_options : @libavfilter.AudioHeadphoneOptions = {
      map: base.map,
      gain: base.gain,
      lfe_gain: base.lfe_gain,
      kind,
      size: base.size,
      hrir_format: @libavfilter.HrirMultiChannel,
    }
    let multich_stream : Array[Array[Double]] = [
      [1.0, 0.0, 0.0],
      [0.0, 0.0, 0.0],
      [0.0, 0.0, 0.0],
      [1.0, 0.0, 0.0],
    ]
    let multich_result = @libavfilter
      .audio_headphone(
        [left, right],
        [multich_stream],
        options=multich_options,
        channel_mask=0x3U,
      )
      .unwrap()
    hp_assert_channel_delayed(multich_result.pcm[0], left, 0, gains, 0.0005)
    hp_assert_channel_delayed(multich_result.pcm[1], right, 0, gains, 0.0005)
    for ch in 0..<2 {
      for i in 0..<length {
        if hp_abs(stereo_result.pcm[ch][i] - multich_result.pcm[ch][i]) > 0.00001 {
          fail("stereo and multich differ at ch \{ch} sample \{i}")
        }
      }
    }
  }
}

///|
test "headphone ignores invalid and duplicate map entries" {
  let length = 400
  let left = Array::makei(length, i => 0.25 * @math.sin(i.to_double() * 0.05))
  let right = Array::makei(length, i => 0.25 * @math.cos(i.to_double() * 0.04))
  let options = hp_options("FL|bogus|FR|FL")
  let result = @libavfilter
    .audio_headphone(
      [left, right],
      [
        hp_impulse_stream(0, 4),
        [[0.0, 0.0, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0]],
      ],
      options~,
      channel_mask=0x3U,
    )
    .unwrap()
  let gains = hp_gain(2, 0.0, 0.0)
  hp_assert_channel_delayed(result.pcm[0], left, 0, gains, 0.0005)
  hp_assert_channel_delayed(result.pcm[1], right, 0, gains, 0.0005)
}

///|
test "headphone LFE bypasses HRIRs and uses the lfe gain" {
  let length = 500
  let lfe = Array::makei(length, i => {
    @math.sin(i.to_double() * 0.03) * 0.6
  })
  let zero = Array::make(length, 0.0)
  for kind in [@libavfilter.HeadphoneTime, @libavfilter.HeadphoneFrequency] {
    let base = hp_options("FL|FR|LFE")
    let options : @libavfilter.AudioHeadphoneOptions = {
      map: base.map,
      gain: base.gain,
      lfe_gain: base.lfe_gain,
      kind,
      size: base.size,
      hrir_format: @libavfilter.HrirStereo,
    }
    let result = @libavfilter
      .audio_headphone(
        [zero, zero, lfe],
        [hp_zero_stream(), hp_zero_stream(), hp_zero_stream()],
        options~,
        channel_mask=0xBU,
      )
      .unwrap()
    let gains = hp_gain(3, 0.0, 0.0)
    hp_assert_channel_delayed(result.pcm[0], lfe, 0, gains, 0.0005)
    hp_assert_channel_delayed(result.pcm[1], lfe, 0, gains, 0.0005)
  }
  let base = hp_options("FL|FR|LFE")
  let lfe_gain_options : @libavfilter.AudioHeadphoneOptions = {
    map: base.map,
    gain: base.gain,
    lfe_gain: Float::from_double(6.0),
    kind: @libavfilter.HeadphoneTime,
    size: base.size,
    hrir_format: @libavfilter.HrirStereo,
  }
  let result = @libavfilter
    .audio_headphone(
      [zero, zero, lfe],
      [hp_zero_stream(), hp_zero_stream(), hp_zero_stream()],
      options=lfe_gain_options,
      channel_mask=0xBU,
    )
    .unwrap()
  let gains = hp_gain(3, 0.0, 6.0)
  hp_assert_channel_delayed(result.pcm[0], lfe, 0, gains, 0.0005)
  hp_assert_channel_delayed(result.pcm[1], lfe, 0, gains, 0.0005)
}

///|
test "headphone gain and clipping warnings follow upstream" {
  let length = 100
  let input = Array::make(length, 0.5)
  let base = hp_options("FC")
  let loud_options : @libavfilter.AudioHeadphoneOptions = {
    map: base.map,
    gain: Float::from_double(0.0),
    lfe_gain: base.lfe_gain,
    kind: @libavfilter.HeadphoneTime,
    size: base.size,
    hrir_format: base.hrir_format,
  }
  let loud_stream : Array[Array[Double]] = [[10.0], [0.0]]
  let loud = @libavfilter
    .audio_headphone([input], [loud_stream], options=loud_options, channel_mask=0x4U)
    .unwrap()
  assert_eq(loud.warnings.length(), 1)
  assert_eq(
    loud.warnings[0],
    "100 of 200 samples clipped. Please reduce gain.",
  )
  let quiet_options : @libavfilter.AudioHeadphoneOptions = {
    map: base.map,
    gain: Float::from_double(-20.0),
    lfe_gain: base.lfe_gain,
    kind: @libavfilter.HeadphoneTime,
    size: base.size,
    hrir_format: base.hrir_format,
  }
  let quiet = @libavfilter
    .audio_headphone(
      [input],
      [hp_identity_stream()],
      options=quiet_options,
      channel_mask=0x4U,
    )
    .unwrap()
  assert_true(quiet.warnings.is_empty())
  let gains = hp_gain(1, -20.0, 0.0)
  hp_assert_channel_delayed(quiet.pcm[0], input, 0, gains, 0.0005)
}

///|
test "headphone leaves channel layout default and empty input alone" {
  let base = hp_options("FC")
  let options : @libavfilter.AudioHeadphoneOptions = {
    map: base.map,
    gain: base.gain,
    lfe_gain: base.lfe_gain,
    kind: @libavfilter.HeadphoneTime,
    size: base.size,
    hrir_format: base.hrir_format,
  }
  let result = @libavfilter
    .audio_headphone([[]], [hp_identity_stream()], options~, channel_mask=0x4U)
    .unwrap()
  assert_eq(result.pcm.length(), 2)
  assert_true(result.pcm[0].is_empty())
  assert_true(result.pcm[1].is_empty())
  assert_true(result.warnings.is_empty())
  let input = Array::makei(128, i => 0.2 * @math.sin(i.to_double() * 0.1))
  let implicit = @libavfilter
    .audio_headphone([input], [hp_identity_stream()], options~)
    .unwrap()
  let explicit = @libavfilter
    .audio_headphone(
      [input],
      [hp_identity_stream()],
      options~,
      channel_mask=0x4U,
    )
    .unwrap()
  assert_eq(implicit.pcm, explicit.pcm)
}
