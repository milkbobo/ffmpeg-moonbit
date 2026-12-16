///|
fn fade_reference_inputs() -> (Array[Array[Double]], Array[Array[Double]]) {
  let left = [
    Array::makei(11, i => (i + 1).to_double() / 32.0),
    Array::makei(11, i => -(i + 3).to_double() / 64.0),
  ]
  let right = [
    Array::makei(7, i => -(i + 2).to_double() / 32.0),
    Array::makei(7, i => (i + 1).to_double() / 64.0),
  ]
  (left, right)
}

///|
fn assert_fade_reference(
  samples : Array[Array[Double]],
  encoded : Bytes,
  name : String,
) -> Unit raise {
  let reference = @libavutil.av_base64_decode(encoded, 1024).unwrap()
  let channels = samples.length()
  assert_eq(samples[0].length() * channels * 8, reference.length(), msg=name)
  for ch, plane in samples {
    for i, sample in plane {
      let expected = reference
        .unsafe_read_uint64_le((i * channels + ch) * 8)
        .reinterpret_as_double()
      assert_true((sample - expected).abs() < 1.0e-12, msg=name)
    }
  }
}

///|
test "afade: all 24 curves match FFmpeg 9.0.3" {
  let references = [
    (
      "nofade", b"zczMzMzM3D/NzMzMzMzcP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "tri", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/3t3d3d3dvT94d3d3d3fHPwAAAAAAANA/RERERERE1D+JiIiIiIjYP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "qsin", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/pmtCAcumwz8AAAAAAADQPz2WMoVLTdU/VT3guche2T/emKDSfe3bP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "esin", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak//czr5a8LvD/QIRipxFvEP4XTmvVoZcU/wnQ9w+R2xj+SA9yAoLjOP8zMzMzMzNw/zMzMzMzM3D/MzMzMzMzcPw==",
    ),
    (
      "hsin", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/vOul8tSosz8yMzMzMzPDPwAAAAAAANA/ZmZmZmZm1j8ShVbDyhXbP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "log", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/uX5dkdzQ2D9IVRh5bVvaPz72EeU7Qts/1yvTYP7l2z9ILY77A2XcP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "ipar", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/tWALtmALxj/BFmzBFmzRP2dmZmZmZtY/Sp/0SZ/02T9swRZswRbcP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "qua", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/oPRJn/RJrz/Ygi3Ygi24PzQzMzMzM8M/ftInfdInzT+mT/qkT/rUP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "cub", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/xqjhb1OMqj98Ce0ltJewP5qZmZmZmbk/IFnnygOSxT8+IFnnygPSP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "squ", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/mFajWWRNyz9Kj6Y37PrRPz6WMoVLTdU/ZSNwJjEa2D/M49N5ypHaP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "cbr", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/H15U+shJ0T/EAvdiNvPUPzFYZLfLhNc/lMDYA0yQ2T/FSAqsX0rbP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "par", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/0HCwGNa4tT9tcj9mO5e/P4XTmvVoZcU/bOGykCcKzD+1VC7TTVnSP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "exp", b"SZ9W0R+aqT9Jn1bRH5qpP0mfVtEfmqk/Tb/FAyydqT/uHGFv77GpP2yw5/hkP6o/b2Th7SQDrj9pdtw2jNS7P83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "iqsin", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/jJ6qYEa3tz/g/O0eGnrBP3h3d3d3d8c/yiSK63cvzj8+kNU0O0HTP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "ihsin", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/ziBuPXcbxD/ENLwjJnbKPwAAAAAAANA/nuUh7uzE0j+a70hhRPLVP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "dese", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/+DUqlmkmyD/I8ws3f8PMPwAAAAAAANA/HQZ6ZECe0T8F5eo0y+zTP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "desi", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/SNa58oBkrT+Hv00xavi7PwAAAAAAANA/H5Csc+UB2T83xajhb1PcP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "losi", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/FKv+Us+isj+MHBvCMEDBPwEAAAAAANA/u3Hynudf1z87VUArTFfbP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "sinc", b"nJmZmZmZqT+cmZmZmZmpP5yZmZmZmak/4tCJ2LAtwD98LK3+LpLLPwI6bvFZf9M/S/l5y/te2D9qvYtQbaXbP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "isinc", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/WgrRvUpqsT/UGhjSEIS+P/yLIx1MAck/wGmpgOg20j+PF7uTJ+nXP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "quat", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/d/H65w3CqT9kF69/3iCsPzQzMzMzM7M/jV28/nmDwD/ORlA9YxfPP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "quatr", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/lM7f2JOO0z/vgTjx26bWP4vce0cZutg/hEWczAtV2j8HjMU1yqjbP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "qsin2", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/vOul8tSosz8yMzMzMzPDP/7//////88/ZmZmZmZm1j8ShVbDyhXbP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
    (
      "hsin2", b"mpmZmZmZqT+amZmZmZmpP5qZmZmZmak/rAp/GN2Eqj8zMzMzMzOzPzIzMzMzM8M/mZmZmZmZ0T9567wpMXzZP83MzMzMzNw/zczMzMzM3D/NzMzMzMzcPw==",
    ),
  ]
  for entry in references {
    let (name, reference) = entry
    let curve = @libavfilter.FadeCurve::from_name(name).unwrap()
    let samples = [Array::make(11, 0.5)]
    @libavfilter.audio_fade_curve(
      samples,
      FadeIn,
      start=2,
      duration=6,
      curve~,
      silence=0.1,
      unity=0.9,
    ).unwrap()
    assert_fade_reference(samples, reference, name)
  }
}

///|
test "acrossfade: overlap, short and nonoverlapping inputs match FFmpeg 9.0.3" {
  let (first, second) = fade_reference_inputs()
  let cases : Array[
    (String, Int32, @libavfilter.FadeCurve, @libavfilter.FadeCurve, Bool, Bytes),
  ] = [
    (
      "join",
      5,
      QuarterSine,
      SquareRoot,
      true,
      b"AAAAAAAAoD8AAAAAAACovwAAAAAAALA/AAAAAAAAsL8AAAAAAAC4PwAAAAAAALS/AAAAAAAAwD8AAAAAAAC4vwAAAAAAAMQ/AAAAAAAAvL8AAAAAAADIPwAAAAAAAMC/X8rbUCyhyj/Pb9bqdx7Bvw/4g4aghcQ/F/TFyXDIvL9Fwr9n+xS2P9xARuHoRbK/3KxNsc4Mmb+4riF6n4ODv2PyT1Rcd8W/qPSXm3fjsT8AAAAAAADMvwAAAAAAALg/AAAAAAAA0L8AAAAAAAC8Pw==",
    ),
    (
      "short",
      20,
      ExponentialSine,
      Logarithmic,
      true,
      b"AAAAAAAAoD8AAAAAAACovwAAAAAAALA/AAAAAAAAsL8AAAAAAAC4PwAAAAAAALS/AAAAAAAAwD8AAAAAAAC4v39k2Zca2rQ/flkwblgxrb9QSiaZNciNv7YT2/38qZC/QLuvAuMMqL8A3dPjU3s3P2CmvVAearK/pAs/ChpfiT8u9a4WeKC7v148Jea9AaA/jJySsgFNxr/auTFmCHGxP8D4MntQks+/qJnMawaguz8=",
    ),
    (
      "separate",
      20,
      Exponential,
      HalfSine,
      false,
      b"SwO2jbx4hj94gkhqjdqQv2k6sJqVj38/aTqwmpWPf7+qQgRyWJ9wPxpvXBM+tGu/m2OHH7YgXz+0iqWXiFhXv3IXVR3rUks/AypVYXEgQ78kr2QahQY3P4XpMCNcsy6/edl6PEDdIj93zlRyCUEYv4fmYU2CRw4/FDBdcLHsAr/Cngst1ev3PtEzDjevPO2+gehdFzaq4j6asHCC2mXWvliwOJz51cw+S8U4fxMKwb4AAAAAAAAAgAAAAAAAAAAAWtU7BZQDc794HKWxGlpZP1wk6Dq+GJi/RRsurI4Sgj9HSg+5Yhmvv59uP8cb4Zg/CG2QKitXvb/cWnijTnOoPws4HWOWusa/Lnn0VFx7sz84ruVUXmrOv3H4SIoSnbo/",
    ),
    (
      "one",
      1,
      Linear,
      Linear,
      true,
      b"AAAAAAAAoD8AAAAAAACovwAAAAAAALA/AAAAAAAAsL8AAAAAAAC4PwAAAAAAALS/AAAAAAAAwD8AAAAAAAC4vwAAAAAAAMQ/AAAAAAAAvL8AAAAAAADIPwAAAAAAAMC/AAAAAAAAzD8AAAAAAADCvwAAAAAAANA/AAAAAAAAxL8AAAAAAADSPwAAAAAAAMa/AAAAAAAA1D8AAAAAAADIvwAAAAAAAAAAAAAAAAAAAAAAAAAAAAC4vwAAAAAAAKA/AAAAAAAAwL8AAAAAAACoPwAAAAAAAMS/AAAAAAAAsD8AAAAAAADIvwAAAAAAALQ/AAAAAAAAzL8AAAAAAAC4PwAAAAAAANC/AAAAAAAAvD8=",
    ),
  ]
  for entry in cases {
    let (name, duration, out_curve, in_curve, overlap, reference) = entry
    let joined = @libavfilter.audio_crossfade(
      first,
      second,
      duration~,
      out_curve~,
      in_curve~,
      overlap~,
    ).unwrap()
    assert_fade_reference(joined, reference, name)
  }
  let (first_copy, second_copy) = fade_reference_inputs()
  assert_eq(first, first_copy)
  assert_eq(second, second_copy)
}

///|
test "afade and acrossfade: linear endpoints and invalid planes" {
  let samples = [Array::make(8, 1.0)]
  @libavfilter.audio_fade_curve(samples, FadeOut, start=2, duration=4).unwrap()
  assert_eq(samples[0], [1.0, 1.0, 1.0, 0.75, 0.5, 0.25, 0.0, 0.0])
  let untouched = [[0.5], []]
  assert_true(
    @libavfilter.audio_fade_curve(untouched, FadeIn, start=0, duration=2)
    is Err(_),
  )
  assert_eq(untouched[0], [0.5])
  assert_true(
    @libavfilter.audio_crossfade([[1.0]], [[1.0], [1.0]], duration=1) is Err(_),
  )
  assert_true(
    @libavfilter.audio_crossfade([[1.0]], [[1.0]], duration=0) is Err(_),
  )
  assert_eq(
    @libavfilter.audio_crossfade([[]], [[0.25, 0.5]], duration=2).unwrap(),
    [[0.25, 0.5]],
  )
}

///|
fn fade_assert_plane_near(
  actual : Array[Double],
  expected : Array[Double],
  tolerance : Double,
) -> Unit raise {
  if actual.length() != expected.length() {
    fail(
      "length mismatch: got \{actual.length()}, expected \{expected.length()}",
    )
  }
  for i in 0..<actual.length() {
    if (actual[i] - expected[i]).abs() > tolerance {
      fail(
        "sample \{i}: got \{actual[i]}, expected \{expected[i]}",
      )
    }
  }
}

///|
test "audio_acrossfade matches two-input crossfade for every mode" {
  let (first, second) = fade_reference_inputs()
  let cases : Array[(Int32, @libavfilter.FadeCurve, @libavfilter.FadeCurve, Bool)] = [
    (5, QuarterSine, SquareRoot, true),
    (20, ExponentialSine, Logarithmic, true),
    (20, Exponential, HalfSine, false),
    (1, Linear, Linear, true),
  ]
  for entry in cases {
    let (duration, out_curve, in_curve, overlap) = entry
    let multi = match
      @libavfilter.audio_acrossfade(
        [first, second],
        duration~,
        overlap~,
        out_curve~,
        in_curve~,
      ) {
      Ok(value) => value
      Err(message) => fail(message)
    }
    let pair = @libavfilter.audio_crossfade(
      first,
      second,
      duration~,
      out_curve~,
      in_curve~,
      overlap~,
    ).unwrap()
    assert_eq(multi.length(), pair.length())
    for channel in 0..<pair.length() {
      assert_eq(multi[channel], pair[channel])
    }
  }
  let single = @libavfilter.audio_acrossfade([first], duration=4).unwrap()
  assert_eq(single, first)
  assert_true(@libavfilter.audio_acrossfade([], duration=2) is Err(_))
  assert_true(
    @libavfilter.audio_acrossfade(
      [first, [Array::make(7, 1.0), Array::make(8, 1.0)]],
      duration=2,
    )
    is Err(_),
  )
  assert_true(@libavfilter.audio_acrossfade([first], duration=0) is Err(_))
}

///|
test "audio_acrossfade chains three inputs including short middle clips" {
  let ones : Array[Array[Double]] = [Array::make(10, 1.0)]
  let twos : Array[Array[Double]] = [Array::make(10, 2.0)]
  let threes : Array[Array[Double]] = [Array::make(10, 3.0)]
  let full = @libavfilter.audio_acrossfade(
    [ones, twos, threes],
    duration=4,
  ).unwrap()
  let expected : Array[Double] = [
    1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
    0.75, 1.0, 1.25, 1.5,
    2.0, 2.0,
    1.5, 1.75, 2.0, 2.25,
    3.0, 3.0, 3.0, 3.0, 3.0, 3.0,
  ]
  fade_assert_plane_near(full[0], expected, 1.0e-12)
  let short_middle : Array[Array[Double]] = [Array::make(6, 2.0)]
  let short = @libavfilter.audio_acrossfade(
    [ones, short_middle, threes],
    duration=4,
  ).unwrap()
  let expected_short : Array[Double] = [
    1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
    2.0 / 3.0, 1.0, 4.0 / 3.0,
    4.0 / 3.0, 5.0 / 3.0, 2.0,
    3.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0,
  ]
  fade_assert_plane_near(short[0], expected_short, 1.0e-12)
  let separate = @libavfilter.audio_acrossfade(
    [[Array::make(4, 1.0)], [Array::make(4, 2.0)], [Array::make(4, 3.0)]],
    duration=2,
    overlap=false,
  ).unwrap()
  fade_assert_plane_near(
    separate[0],
    [1.0, 1.0, 0.5, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.5, 3.0, 3.0],
    1.0e-12,
  )
}
