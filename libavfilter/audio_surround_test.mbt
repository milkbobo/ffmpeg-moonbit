// Unit tests for the port of libavfilter/af_surround.c.
// Without a generated reference vector, these check the layout dispatch,
// the 5.0 center / 5.1 LFE pass-through reconstruction, per-channel gain
// mapping, LFE extraction, spread/smoothing transforms and tail handling.

///|
fn asurround_options() -> @libavfilter.AudioSurroundOptions {
  @libavfilter.audio_surround_default_options()
}

///|
fn asurround_abs(value : Double) -> Double {
  if value < 0.0 {
    -value
  } else {
    value
  }
}

///|
fn asurround_max_abs(plane : Array[Double]) -> Double {
  let mut max = 0.0
  for value in plane {
    let a = asurround_abs(value)
    if a > max {
      max = a
    }
  }
  max
}

///|
fn asurround_rms(plane : Array[Double]) -> Double {
  if plane.is_empty() {
    return 0.0
  }
  let mut sum = 0.0
  for value in plane {
    sum += value * value
  }
  (sum / plane.length().to_double()).sqrt()
}

///|
fn asurround_assert_finite(planes : Array[Array[Double]]) -> Unit raise {
  for plane in planes {
    for value in plane {
      if value != value || asurround_abs(value) >= 1.0e30 {
        fail("surround produced a non-finite sample: \{value}")
      }
    }
  }
}

///|
fn asurround_assert_near(
  actual : Array[Array[Double]],
  expected : Array[Array[Double]],
  tolerance : Double,
) -> Unit raise {
  assert_eq(actual.length(), expected.length())
  for ch in 0..<actual.length() {
    assert_eq(actual[ch].length(), expected[ch].length())
    for i in 0..<actual[ch].length() {
      if asurround_abs(actual[ch][i] - expected[ch][i]) > tolerance {
        fail(
          "sample ch=\{ch} i=\{i}: got \{actual[ch][i]}, expected \{expected[ch][i]}",
        )
      }
    }
  }
}

///|
fn asurround_rich_planes(count : Int, length : Int) -> Array[Array[Double]] {
  Array::makei(count, ch => {
    Array::makei(length, i => {
      let value = (i * (37 + 16 * ch) + 11 + 7 * ch) % 97
      value.to_double() / 48.5 - 1.0
    })
  })
}

///|
test "audio_surround rejects invalid layouts and options" {
  let stereo_zeros : Array[Array[Double]] = [
    Array::make(32, 0.0),
    Array::make(32, 0.0),
  ]
  assert_true(
    @libavfilter.audio_surround(
      [[0.0, 0.0], [0.0]],
      options=@libavfilter.audio_surround_default_options(),
      sample_rate=48000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_surround(
      stereo_zeros,
      options=@libavfilter.audio_surround_default_options(),
      sample_rate=0,
    )
    is Err(_),
  )
  let options = asurround_options()
  options.lfe_low = 128
  options.lfe_high = 128
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.win_size = 512
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.win_size = 1500
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.overlap = Float::from_double(1.5)
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.level_in = Float::from_double(-1.0)
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.focus = Float::from_double(2.0)
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.chl_out = 0x40U
  assert_true(
    @libavfilter.audio_surround(stereo_zeros, options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.chl_in = 0x4U
  assert_true(
    @libavfilter.audio_surround([[0.0, 0.0]], options~, sample_rate=48000)
    is Err(_),
  )
  let options = asurround_options()
  options.chl_in = 0x607U
  let five = Array::make(5, Array::make(32, 0.0))
  assert_true(
    @libavfilter.audio_surround(five, options~, sample_rate=48000) is Err(_),
  )
  options.chl_out = 0x63FU
  assert_true(
    @libavfilter.audio_surround(five, options~, sample_rate=48000) is Ok(_),
  )
}

///|
test "audio_surround silence and empty input stay silent across layouts" {
  let layouts : Array[(UInt32, UInt32, Int, Int)] = [
    (0x3U, 0x3FU, 2, 6),
    (0xBU, 0x3FU, 3, 6),
    (0x7U, 0x3FU, 3, 6),
    (0x607U, 0x63FU, 5, 8),
    (0x60FU, 0x63FU, 6, 8),
    (0x3FU, 0x63FU, 6, 8),
  ]
  for entry in layouts {
    let (in_mask, out_mask, in_ch, out_ch) = entry
    let options = asurround_options()
    options.chl_in = in_mask
    options.chl_out = out_mask
    options.win_size = 1024
    let input = Array::make(in_ch, Array::make(300, 0.0))
    let output = @libavfilter
      .audio_surround(input, options~, sample_rate=48000)
      .unwrap()
    assert_eq(output.length(), out_ch)
    for plane in output {
      assert_eq(plane.length(), 300)
      assert_eq(asurround_max_abs(plane), 0.0)
    }
  }
  let empty = Array::make(2, Array::make(0, 0.0))
  let options = asurround_options()
  let output = @libavfilter
    .audio_surround(empty, options~, sample_rate=48000)
    .unwrap()
  assert_eq(output.length(), 6)
  assert_true(output.all(plane => plane.is_empty()))
}

///|
test "surround 5.0 center-only input reconstructs on center" {
  let options = asurround_options()
  options.chl_in = 0x607U
  options.chl_out = 0x63FU
  options.win_size = 1024
  options.lfe = false
  let input : Array[Array[Double]] = Array::makei(5, ch => {
    if ch == 2 {
      Array::makei(1024, i => {
        let x = i.to_double() / 1024.0
        0.5 * x - 0.25
      })
    } else {
      Array::make(1024, 0.0)
    }
  })
  let output = @libavfilter
    .audio_surround(input, options~, sample_rate=48000)
    .unwrap()
  assert_eq(output.length(), 8)
  asurround_assert_finite(output)
  for ch in 0..<8 {
    assert_eq(output[ch].length(), 1024)
    if ch != 2 {
      assert_true(asurround_max_abs(output[ch]) < 0.000001)
    }
  }
  for i in 0..<512 {
    assert_true(asurround_abs(output[2][i]) < 0.000001)
  }
  for i in 512..<1024 {
    let expected = input[2][i - 512] * 0.7071067811865476
    if asurround_abs(output[2][i] - expected) > 0.002 {
      fail(
        "center sample \{i}: got \{output[2][i]}, expected \{expected}",
      )
    }
  }
}

///|
test "surround 5.1 side and back inputs pass LFE through to 7.1" {
  for in_mask in [0x60FU, 0x3FU] {
    let options = asurround_options()
    options.chl_in = in_mask
    options.chl_out = 0x63FU
    options.win_size = 1024
    options.lfe = false
    let lfe = Array::makei(1024, i => {
      let x = i.to_double() / 1024.0
      0.6 * x - 0.3
    })
    let input : Array[Array[Double]] = Array::makei(6, ch => {
      if ch == 3 {
        lfe
      } else {
        Array::make(1024, 0.0)
      }
    })
    let output = @libavfilter
      .audio_surround(input, options~, sample_rate=48000)
      .unwrap()
    assert_eq(output.length(), 8)
    asurround_assert_finite(output)
    for ch in 0..<8 {
      if ch != 3 {
        assert_true(asurround_max_abs(output[ch]) < 0.000001)
      }
    }
    for i in 0..<512 {
      assert_true(asurround_abs(output[3][i]) < 0.000001)
    }
    for i in 512..<1024 {
      let expected = lfe[i - 512] * 0.7071067811865476
      if asurround_abs(output[3][i] - expected) > 0.002 {
        fail(
          "LFE sample \{i}: got \{output[3][i]}, expected \{expected}",
        )
      }
    }
  }
}

///|
test "surround stereo output channel levels map onto 7.1 order" {
  let input = asurround_rich_planes(2, 1024)
  let options = asurround_options()
  options.chl_out = 0x63FU
  options.win_size = 1024
  options.lfe = false
  let baseline = @libavfilter
    .audio_surround(input, options~, sample_rate=48000)
    .unwrap()
  assert_eq(baseline.length(), 8)
  asurround_assert_finite(baseline)
  let planes = [0, 1, 2, 4, 5, 6, 7]
  let slots = [0, 1, 2, 4, 5, 7, 8]
  for plane in planes {
    assert_true(asurround_max_abs(baseline[plane]) > 0.0001)
  }
  for which in 0..<planes.length() {
    let options = asurround_options()
    options.chl_out = 0x63FU
    options.win_size = 1024
    options.lfe = false
    for slot in 0..<9 {
      options.f_o[slot] = 0.0
    }
    options.f_o[slots[which]] = 1.0
    let output = @libavfilter
      .audio_surround(input, options~, sample_rate=48000)
      .unwrap()
    for plane in 0..<8 {
      if plane == planes[which] {
        assert_true(
          asurround_abs(
            asurround_max_abs(output[plane]) - asurround_max_abs(baseline[plane]),
          ) < 0.000001,
        )
        for i in 0..<1024 {
          if asurround_abs(output[plane][i] - baseline[plane][i]) > 0.000001 {
            fail(
              "channel \{plane} sample \{i}: got \{output[plane][i]}, expected \{baseline[plane][i]}",
            )
          }
        }
      } else {
        assert_true(asurround_max_abs(output[plane]) < 0.000001)
      }
    }
  }
}

///|
test "surround input channel levels map onto input layout planes" {
  let options = asurround_options()
  options.chl_out = 0x63FU
  options.win_size = 1024
  options.lfe = false
  let stereo = asurround_rich_planes(2, 1024)
  let muted_left = asurround_options()
  muted_left.chl_out = options.chl_out
  muted_left.win_size = options.win_size
  muted_left.lfe = false
  muted_left.f_i[0] = 0.0
  let muted = @libavfilter
    .audio_surround(stereo, options=muted_left, sample_rate=48000)
    .unwrap()
  let zeroed = @libavfilter
    .audio_surround(
      [Array::make(1024, 0.0), stereo[1]],
      options~,
      sample_rate=48000,
    )
    .unwrap()
  asurround_assert_near(muted, zeroed, 0.000001)

  let five = asurround_rich_planes(5, 1024)
  let surround_options = asurround_options()
  surround_options.chl_in = 0x607U
  surround_options.chl_out = 0x63FU
  surround_options.win_size = 1024
  surround_options.lfe = false
  let muted_sl = asurround_options()
  muted_sl.chl_in = 0x607U
  muted_sl.chl_out = 0x63FU
  muted_sl.win_size = 1024
  muted_sl.lfe = false
  muted_sl.f_i[7] = 0.0
  let muted = @libavfilter
    .audio_surround(five, options=muted_sl, sample_rate=48000)
    .unwrap()
  let zeroed_planes = five.copy()
  zeroed_planes[3] = Array::make(1024, 0.0)
  let zeroed = @libavfilter
    .audio_surround(zeroed_planes, options=surround_options, sample_rate=48000)
    .unwrap()
  asurround_assert_near(muted, zeroed, 0.000001)
}

///|
test "surround LFE extraction follows lfe and lfe_mode" {
  let length = 2048
  let left = Array::makei(length, i => {
    let phase = (i % 256).to_double() / 128.0
    phase - 1.0
  })
  let right = Array::makei(length, i => {
    let phase = ((i + 16) % 256).to_double() / 128.0
    phase - 1.0
  })
  let input = [left, right]

  let with_lfe = asurround_options()
  with_lfe.win_size = 1024
  let output_lfe = @libavfilter
    .audio_surround(input, options=with_lfe, sample_rate=48000)
    .unwrap()
  asurround_assert_finite(output_lfe)
  assert_eq(output_lfe.length(), 6)
  assert_true(asurround_max_abs(output_lfe[3]) > 0.0001)

  let without_lfe = asurround_options()
  without_lfe.win_size = 1024
  without_lfe.lfe = false
  let output_no_lfe = @libavfilter
    .audio_surround(input, options=without_lfe, sample_rate=48000)
    .unwrap()
  assert_eq(asurround_max_abs(output_no_lfe[3]), 0.0)

  let subtract = asurround_options()
  subtract.win_size = 1024
  subtract.lfe_mode = 1
  let output_sub = @libavfilter
    .audio_surround(input, options=subtract, sample_rate=48000)
    .unwrap()
  asurround_assert_finite(output_sub)
  asurround_assert_near([output_sub[3]], [output_lfe[3]], 0.000001)
  let rms_lfe = asurround_rms(output_lfe[0])
  let rms_sub = asurround_rms(output_sub[0])
  assert_true(rms_sub < rms_lfe)
  assert_true(rms_lfe - rms_sub > 0.000001)
}

///|
test "surround transforms, spreads and smoothing affect the upmix" {
  let length = 2048
  let left_a = asurround_rich_planes(2, length)
  let input : Array[Array[Double]] = Array::makei(2, ch => {
    Array::makei(length, i => {
      if i < 1024 {
        if ch == 0 {
          left_a[0][i]
        } else {
          left_a[1][i]
        }
      } else if ch == 0 {
        left_a[1][i - 1024]
      } else {
        left_a[0][i - 1024]
      }
    })
  })
  let base = asurround_options()
  base.chl_out = 0x63FU
  base.win_size = 1024
  base.lfe = false
  let baseline = @libavfilter
    .audio_surround(input, options=base, sample_rate=48000)
    .unwrap()
  asurround_assert_finite(baseline)

  let angle = asurround_options()
  angle.chl_out = 0x63FU
  angle.win_size = 1024
  angle.lfe = false
  angle.angle = 0.0
  let angle_out = @libavfilter
    .audio_surround(input, options=angle, sample_rate=48000)
    .unwrap()
  assert_true(asurround_max_abs(angle_out[0]) != asurround_max_abs(baseline[0]))
  let mut angle_diff = 0.0
  for i in 0..<length {
    let d = asurround_abs(angle_out[0][i] - baseline[0][i])
    if d > angle_diff {
      angle_diff = d
    }
  }
  assert_true(angle_diff > 0.0001)

  let focus = asurround_options()
  focus.chl_out = 0x63FU
  focus.win_size = 1024
  focus.lfe = false
  focus.focus = 0.5
  let focus_out = @libavfilter
    .audio_surround(input, options=focus, sample_rate=48000)
    .unwrap()
  let mut focus_diff = 0.0
  for i in 0..<length {
    let d = asurround_abs(focus_out[0][i] - baseline[0][i])
    if d > focus_diff {
      focus_diff = d
    }
  }
  assert_true(focus_diff > 0.0001)

  let all_spread = asurround_options()
  all_spread.chl_out = 0x63FU
  all_spread.win_size = 1024
  all_spread.lfe = false
  all_spread.all_x = 1.5
  all_spread.all_y = 1.5
  let all_out = @libavfilter
    .audio_surround(input, options=all_spread, sample_rate=48000)
    .unwrap()
  let per_channel = asurround_options()
  per_channel.chl_out = 0x63FU
  per_channel.win_size = 1024
  per_channel.lfe = false
  for slot in 0..<9 {
    per_channel.f_x[slot] = 1.5
    per_channel.f_y[slot] = 1.5
  }
  let per_out = @libavfilter
    .audio_surround(input, options=per_channel, sample_rate=48000)
    .unwrap()
  asurround_assert_near(all_out, per_out, 0.000001)

  let changed_spread = asurround_options()
  changed_spread.chl_out = 0x63FU
  changed_spread.win_size = 1024
  changed_spread.lfe = false
  changed_spread.f_x[0] = 2.0
  let spread_out = @libavfilter
    .audio_surround(input, options=changed_spread, sample_rate=48000)
    .unwrap()
  let mut spread_diff = 0.0
  for i in 0..<length {
    let d = asurround_abs(spread_out[0][i] - baseline[0][i])
    if d > spread_diff {
      spread_diff = d
    }
  }
  assert_true(spread_diff > 0.0001)

  let half_smooth = asurround_options()
  half_smooth.chl_out = 0x63FU
  half_smooth.win_size = 1024
  half_smooth.lfe = false
  half_smooth.smooth = 0.5
  let smooth_out = @libavfilter
    .audio_surround(input, options=half_smooth, sample_rate=48000)
    .unwrap()
  let mut smooth_diff = 0.0
  for i in 0..<length {
    let d = asurround_abs(smooth_out[0][i] - baseline[0][i])
    if d > smooth_diff {
      smooth_diff = d
    }
  }
  assert_true(smooth_diff > 0.0001)

  let full_smooth = asurround_options()
  full_smooth.chl_out = 0x63FU
  full_smooth.win_size = 1024
  full_smooth.lfe = false
  full_smooth.smooth = 1.0
  let smooth_full_out = @libavfilter
    .audio_surround(input, options=full_smooth, sample_rate=48000)
    .unwrap()
  asurround_assert_near(smooth_full_out, baseline, 0.000001)
}

///|
test "surround 2.1 and 3.0 inputs upmix and preserve length" {
  let two_one = asurround_rich_planes(3, 1024)
  let options = asurround_options()
  options.chl_in = 0xBU
  options.win_size = 1024
  let output = @libavfilter
    .audio_surround(two_one, options~, sample_rate=48000)
    .unwrap()
  assert_eq(output.length(), 6)
  asurround_assert_finite(output)
  assert_true(output.all(plane => plane.length() == 1024))
  assert_true(output.any(plane => asurround_max_abs(plane) > 0.0001))

  let three_zero = asurround_rich_planes(3, 1024)
  let options = asurround_options()
  options.chl_in = 0x7U
  options.win_size = 1024
  let output = @libavfilter
    .audio_surround(three_zero, options~, sample_rate=48000)
    .unwrap()
  assert_eq(output.length(), 6)
  asurround_assert_finite(output)
  assert_true(output.any(plane => asurround_max_abs(plane) > 0.0001))

  let center_only : Array[Array[Double]] = Array::makei(3, ch => {
    if ch == 2 {
      Array::makei(1024, i => 0.4 * (i.to_double() / 1024.0) - 0.2)
    } else {
      Array::make(1024, 0.0)
    }
  })
  let options = asurround_options()
  options.chl_in = 0x7U
  options.win_size = 1024
  options.lfe = false
  let center_out = @libavfilter
    .audio_surround(center_only, options~, sample_rate=48000)
    .unwrap()
  asurround_assert_finite(center_out)
  assert_true(asurround_max_abs(center_out[2]) > 0.0001)
  for ch in [0, 1, 3, 4, 5] {
    assert_true(asurround_max_abs(center_out[ch]) < 0.000001)
  }
}

///|
test "surround tail, overlap defaults and window selection" {
  let options = asurround_options()
  options.chl_in = 0x607U
  options.chl_out = 0x63FU
  options.win_size = 1024
  options.lfe = false
  let center = Array::makei(3 * 400, i => 0.3 * (i.to_double() / 1200.0) - 0.15)
  let input : Array[Array[Double]] = Array::makei(5, ch => {
    if ch == 2 {
      center
    } else {
      Array::make(1200, 0.0)
    }
  })
  let output = @libavfilter
    .audio_surround(input, options~, sample_rate=48000)
    .unwrap()
  asurround_assert_finite(output)
  assert_eq(output.length(), 8)
  assert_true(output.all(plane => plane.length() == 1200))
  assert_true(asurround_max_abs(output[2]) > 0.0001)
  for i in 0..<512 {
    assert_true(asurround_abs(output[2][i]) < 0.000001)
  }

  let options = asurround_options()
  options.chl_out = 0x63FU
  options.win_size = 1024
  options.win_func = WFUNC_BLACKMAN
  options.overlap = 1.0
  let input = asurround_rich_planes(2, 1024)
  let output = @libavfilter
    .audio_surround(input, options~, sample_rate=48000)
    .unwrap()
  asurround_assert_finite(output)
  assert_eq(output.length(), 8)
  assert_true(output.all(plane => plane.length() == 1024))
  assert_true(output.any(plane => asurround_max_abs(plane) > 0.0001))
}
