///|
test "loudnorm histogram metrics match the FFmpeg 9.0.3 linear pass" {
  let rate = 48000
  let signal = Array::makei(9 * rate, i => {
    let t = i.to_double() / rate.to_double()
    let level = if i < 3 * rate {
      0.04
    } else if i < 6 * rate {
      0.24
    } else {
      0.1
    }
    let raw = @math.sin(2.0 * @math.PI * 997.0 * t) * level
    (raw * 32768.0 + 0.5).floor() / 32768.0
  })
  let stats = @libavfilter.audio_loudness_stats([signal], rate).unwrap()
  assert_true((stats.integrated_lufs.unwrap() + 17.79).abs() < 0.01)
  assert_eq(stats.range_lu, 7.6)
  assert_true((stats.threshold_lufs + 29.31).abs() < 0.01)
  let dual = @libavfilter.audio_loudness_stats([signal], rate, dual_mono=true).unwrap()
  let stereo = @libavfilter.audio_loudness_stats([signal, signal], rate).unwrap()
  assert_true(
    (dual.integrated_lufs.unwrap() - stereo.integrated_lufs.unwrap()).abs() <
    0.000001,
  )
  assert_true(
    (dual.integrated_lufs.unwrap() - stats.integrated_lufs.unwrap() - 3.01).abs() <
    0.08,
  )
}

///|
test "loudness reports no integrated value for silence and short input" {
  for samples in [Array::make(4800, 0.5), Array::make(48000, 0.0)] {
    let stats = @libavfilter.audio_loudness_stats([samples], 48000).unwrap()
    assert_eq(stats.integrated_lufs, None)
    assert_eq(stats.threshold_lufs, -70.0)
    assert_eq(stats.range_lu, 0.0)
  }
}

///|
test "loudnorm applies a common gain and rejects infeasible peaks and ranges" {
  let samples = [[0.125, -0.125], [0.0, 0.25]]
  let output = @libavfilter.audio_loudnorm_linear(
    samples,
    measured_i=-30.020599913279625,
    measured_tp=-12.0,
    measured_lra=4.0,
  ).unwrap()
  assert_true((output[0][0] - 0.25).abs() < 1.0e-12)
  assert_true((output[0][1] + 0.25).abs() < 1.0e-12)
  assert_eq(output[1][0], 0.0)
  assert_true((output[1][1] - 0.5).abs() < 1.0e-12)
  assert_eq(samples[0], [0.125, -0.125])
  assert_true(
    @libavfilter.audio_loudnorm_linear(
      samples,
      measured_i=-30.0,
      measured_tp=-6.0,
      measured_lra=4.0,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_loudnorm_linear(
      samples,
      measured_i=-30.0,
      measured_tp=-12.0,
      measured_lra=8.0,
    )
    is Err(_),
  )
}

///|
test "dynamic loudnorm matches FFmpeg through burst limiting and the partial tail" {
  // FFmpeg 9.0.3, 192 kHz s16 mono. A 512-sample triangle at level 0.04
  // rises to 0.9 for samples 580000..594000 and 651000..653000, inclusive.
  let length = 705293
  let input = Array::makei(length, i => {
    let triangle = (i % 512 - 256).abs().to_double() / 128.0 - 1.0
    let level = if (i >= 580000 && i <= 594000) || (i >= 651000 && i <= 653000) {
      0.9
    } else {
      0.04
    }
    let scaled = triangle * level * 32768.0
    let base = scaled.floor().to_int()
    let fraction = scaled - base.to_double()
    let code = if fraction > 0.5 || (fraction == 0.5 && base % 2 != 0) {
      base + 1
    } else {
      base
    }
    code.to_double() / 32768.0
  })
  let output = @libavfilter.audio_loudnorm_dynamic(
    [input],
    target_i=-18.0,
    target_tp=-3.0,
    target_lra=5.0,
  ).unwrap()
  assert_eq(output[0].length(), length)
  let ceiling = @math.pow(10.0, -3.0 / 20.0)
  assert_true(
    (@libavfilter.audio_sample_peak(output) - ceiling).abs() < 0.0000001,
  )
  for
    (i, expected) in [
      (0, 7771),
      (12345, 4309),
      (575938, 4007),
      (579014, 2640),
      (580000, 7676),
      (580100, 22473),
      (581104, 20299),
      (586121, 1631),
      (593900, 19573),
      (594120, -619),
      (603001, -232),
      (649934, -2925),
      (652128, -5800),
      (652482, -11961),
      (653000, -13049),
      (653500, -565),
      (691001, -4309),
      (705280, -7771),
      (705292, -7042),
    ] {
    let sample = (output[0][i] * 32768.0 + 0.5).floor().to_int()
    assert_true((sample - expected).abs() <= 1, msg="loudnorm sample \{i}")
  }
}

///|
test "dynamic loudnorm handles short input and silence without losing samples" {
  let silent = [[0.0, 0.0], [0.0, 0.0]]
  assert_eq(@libavfilter.audio_loudnorm_dynamic(silent).unwrap(), silent)
  let output = @libavfilter.audio_loudnorm_dynamic(
    [[0.1, -0.2]],
    target_tp=-6.0,
  ).unwrap()
  assert_eq(output[0].length(), 2)
  assert_true(
    (@libavfilter.audio_sample_peak(output) - @math.pow(10.0, -6.0 / 20.0)).abs() <
    1.0e-12,
  )
}
