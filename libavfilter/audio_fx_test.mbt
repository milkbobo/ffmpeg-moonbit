///|
test "volume: float-domain gain, unity is a no-op" {
  let pcm = [[0.25, -0.5, 1.0]]
  @libavfilter.audio_volume(pcm, 0.5)
  assert_eq(pcm, [[0.125, -0.25, 0.5]])
  // One float rounding of the product, not a double one.
  let fine = [[0.1]]
  @libavfilter.audio_volume(fine, 0.7)
  assert_eq(fine, [[0.07000000029802322]])
  let before = pcm.copy()
  @libavfilter.audio_volume(pcm, 1.0)
  assert_eq(pcm, before)
}

///|
test "remap: integer stereo to mono carries the rounding bit" {
  let unit = 1.0 / 32768.0
  let pcm = [[unit, 0.25, 0.5, unit], [unit, -0.25, 0.5, -unit]]
  let mono = @libavfilter.audio_remap(
    pcm,
    in_mask=0x3U,
    out_mask=0x4U,
    domain=Int16,
  ).unwrap()
  assert_eq(mono, [[unit, 0.0, 0.5, 0.0]])
  // The float domain keeps -3 dB per side unless it is normalized.
  let wide = @libavfilter.audio_remap(
    [[0.5, -0.25]],
    in_mask=0x4U,
    out_mask=0x3U,
    domain=Float,
  ).unwrap()
  let loss = (Float::from_double(0.5) * Float::from_double(0.7071067811865476)).to_double()
  assert_eq(wide, [[loss, -loss / 2.0], [loss, -loss / 2.0]])
  let flat = @libavfilter.audio_remap(
    [[0.5, -0.25], [0.5, 0.25]],
    in_mask=0x3U,
    out_mask=0x4U,
    domain=Float,
    normalize=true,
  ).unwrap()
  assert_eq(flat, [[0.5, 0.0]])
}

///|
test "remap: 5.1 to stereo uses the dedicated mixers" {
  let five = 0x60FU
  let stereo = 0x3U
  let unit = 1.0 / 32768.0
  let only = fn(channel : Int) {
    Array::makei(6, fn(c) {
      if c == channel { [0.5, -0.5] } else { [0.0, 0.0] }
    })
  }
  let front = @libavfilter.audio_remap(
    only(0),
    in_mask=five,
    out_mask=stereo,
    domain=Int16,
  ).unwrap()
  // Normalized row: 0.4142 front, 0.2929 center, 0.2929 side; the
  // rounding bit rounds a half up, so the negatives differ by one.
  assert_eq(front[0], [
    0.207122802734375,
    -0.20709228515625,
  ])
  assert_eq(front[1], [0.0, 0.0])
  let center = @libavfilter.audio_remap(
    only(2),
    in_mask=five,
    out_mask=stereo,
    domain=Int16,
  ).unwrap()
  // The dedicated mixer keeps the remainder-carrying 9598.
  assert_eq(center[0], [
    4799.0 * unit,
    -4798.0 * unit,
  ])
  assert_eq(center[1], center[0])
  let side = @libavfilter.audio_remap(
    only(4),
    in_mask=five,
    out_mask=stereo,
    domain=Float,
    normalize=true,
  ).unwrap()
  let level = (Float::from_double(0.5) * Float::from_double(0.2928932188134524)).to_double()
  assert_eq(side, [[level, -level], [0.0, 0.0]])
  // The LFE is dropped.
  let lfe = @libavfilter.audio_remap(
    only(3),
    in_mask=five,
    out_mask=stereo,
    domain=Int16,
  ).unwrap()
  assert_eq(lfe, [[0.0, 0.0], [0.0, 0.0]])
}

///|
test "remap: identical layouts, copies and rejections" {
  let pcm = [[0.25], [-0.25]]
  assert_eq(
    @libavfilter.audio_remap(pcm, in_mask=0x3U, out_mask=0x3U, domain=Int16).unwrap(),
    pcm,
  )
  // A center reaches both sides of quad(side) at -3 dB, the side pair
  // is silent.
  let unit = 1.0 / 32768.0
  let quad = @libavfilter.audio_remap(
    [[0.5, -0.5]],
    in_mask=0x4U,
    out_mask=0x603U,
    domain=Int16,
  ).unwrap()
  let side = [
    ((16384 * 23170 + 16384) >> 15).to_double() * unit,
    ((-16384 * 23170 + 16384) >> 15).to_double() * unit,
  ]
  assert_eq(quad, [side, side, [0.0, 0.0], [0.0, 0.0]])
  assert_true(
    @libavfilter.audio_remap(
      pcm,
      in_mask=0x3U,
      out_mask=0x800U,
      domain=Int16,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_remap(pcm, in_mask=0x4U, out_mask=0x3U, domain=Int16)
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_remap([[0.5], []], in_mask=0x3U, out_mask=0x4U, domain=Int16)
    is Err(_),
  )
}

///|
test "channel layouts: names, defaults and counts" {
  // FFmpeg names the back layouts `5.1` and `5.0`; the side ones need a suffix.
  assert_eq(@libavfilter.av_channel_layout_from_name("5.1"), Some(0x3FU))
  assert_eq(@libavfilter.av_channel_layout_from_name("5.1(side)"), Some(0x60FU))
  assert_eq(@libavfilter.av_channel_layout_from_name("5.0"), Some(0x37U))
  assert_eq(@libavfilter.av_channel_layout_from_name("quad"), Some(0x33U))
  assert_eq(@libavfilter.av_channel_layout_from_name("mono"), Some(0x4U))
  assert_eq(@libavfilter.av_channel_layout_from_name("FL+FR+FC"), None)
  assert_eq(@libavfilter.av_channel_layout_default(4), 0x107U)
  assert_eq(@libavfilter.av_channel_layout_default(9), 0U)
}

///|
test "tempo: unity passes a signal through, bounds are checked" {
  let rate = 8000
  // Deterministic noise from a hash-like sine: unlike a ramp, it has one
  // clear alignment per fragment.
  let signal = [
    Array::makei(3000, fn(i) {
      let x = @math.sin(i.to_double() * 12.9898) * 43758.5453
      let value = ((x - x.floor()) - 0.5) * 32767.0
      value.round().clamp(min=-32768.0, max=32767.0) / 32768.0
    }),
  ]
  let same = @libavfilter.audio_tempo(
    signal,
    tempo=1.0,
    format=Int16,
    sample_rate=rate,
  ).unwrap()
  // Unity tempo keeps the whole signal, as FFmpeg does.
  assert_eq(same[0].length(), 3000)
  let mut worst = 0.0
  for i in 0..<3000 {
    worst = worst.max((same[0][i] - signal[0][i]).abs())
  }
  // WSOLA still re-aligns fragments at unity tempo, so a few samples
  // land a step away; the signal stays within a few milli.
  assert_true(worst < (0.01))
  // FFmpeg 9.0.3 lengths of the same signal (scratch/audio_fx/mk_sig.py),
  // where it has a reference.
  let halves = fn(
    format : @libavfilter.TempoFormat,
    expected : (Int, Int)?,
  ) raise {
    let faster = @libavfilter.audio_tempo(
      signal,
      tempo=2.0,
      format~,
      sample_rate=rate,
    ).unwrap()
    let slower = @libavfilter.audio_tempo(
      signal,
      tempo=0.5,
      format~,
      sample_rate=rate,
    ).unwrap()
    assert_true(faster[0].length() < 1800)
    assert_true(faster[0].length() > 1200)
    assert_true(slower[0].length() > 5000)
    assert_true(slower[0].length() < 6300)
    if expected is Some((fast, slow)) {
      assert_eq(faster[0].length(), fast)
      assert_eq(slower[0].length(), slow)
    }
  }
  halves(Float, None)
  halves(Int16, Some((1489, 5366)))
  halves(Int32, None)
  halves(Uint8, None)  // 8-bit exactness is covered by the vector test
  for bad in [0.25, 150.0] {
    assert_true(
      @libavfilter.audio_tempo(signal, tempo=bad, format=Float, sample_rate=rate)
      is Err(_),
    )
  }
  assert_true(
    @libavfilter.audio_tempo(
      [[0.5], []],
      tempo=1.5,
      format=Float,
      sample_rate=rate,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_tempo(
      [[0.5]],
      tempo=1.5,
      format=Float,
      sample_rate=100,
    )
    is Err(_),
  )
  let silent = @libavfilter.audio_tempo(
    [[]],
    tempo=1.5,
    format=Float,
    sample_rate=rate,
  ).unwrap()
  assert_eq(silent, [[]])
}
///|
test "volume: fixed and double precisions follow af_volume" {
  // Fixed point rounds the gain to 1/256 and scales with +128 >> 8.
  let s16 = [[0.5, -0.5, 16384.0 / 32768.0, 255.0 / 32768.0]]
  @libavfilter.audio_volume_fixed(s16, 0.5, @libavfilter.Int16)
  assert_eq(s16, [[0.25, -0.25, 0.25, 128.0 / 32768.0]])
  let coarse = [[0.5]]
  @libavfilter.audio_volume_fixed(coarse, 0.333, @libavfilter.Int16)
  // volume_i = trunc(0.333 * 256 + 0.5) = 85.
  assert_eq(coarse, [[5440.0 / 32768.0]])
  let u8 = [[0.5, -0.5]]
  @libavfilter.audio_volume_fixed(u8, 0.5, @libavfilter.UInt8)
  assert_eq(u8, [[0.25, -0.25]])
  let s32 = [[0.5]]
  @libavfilter.audio_volume_fixed(s32, 0.5, @libavfilter.Int32)
  assert_eq(s32, [[0.25]])
  // gain 1.001 rounds to volume_i 256, which is skipped as unity.
  let unity = [[0.5]]
  @libavfilter.audio_volume_fixed(unity, 1.001, @libavfilter.Int16)
  assert_eq(unity, [[0.5]])
  // A non-positive fixed volume_i is skipped upstream, leaving silence.
  let muted = [[0.5, -0.25]]
  @libavfilter.audio_volume_fixed(muted, -1.0, @libavfilter.Int16)
  assert_eq(muted, [[0.0, 0.0]])
  // Double precision is one unrounded double multiplication.
  let dbl = [[0.1, -0.5]]
  @libavfilter.audio_volume_double(dbl, 0.7)
  assert_eq(dbl, [[0.1 * 0.7, -0.5 * 0.7]])
  let dbl_unity = [[0.5]]
  @libavfilter.audio_volume_double(dbl_unity, 1.0)
  assert_eq(dbl_unity, [[0.5]])
}
