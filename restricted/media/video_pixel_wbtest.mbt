///|
fn pixel_frame(values : Array[Int]) -> Bytes {
  Bytes::from_array(values.map(value => (value & 0xFF).to_byte()))
}

///|
fn pixel_values(data : Bytes) -> Array[Int] {
  Array::makei(data.length(), i => data[i].to_int() & 0xFF)
}

///|
fn pixel_negate(components : Int32, negate_alpha : Bool) -> VideoTransform {
  Negate({ components: components, negate_alpha: negate_alpha })
}

///|
fn pixel_limiter(min_value : Int32, max_value : Int32, planes : Int32) -> VideoTransform {
  Limiter({ min: min_value, max: max_value, planes: planes })
}

///|
fn pixel_lumakey(threshold : Double, tolerance : Double, softness : Double) -> VideoTransform {
  LumaKey({
    threshold: threshold,
    tolerance: tolerance,
    softness: softness,
  })
}

///|
fn pixel_hue(
  h : String?,
  s : String?,
  big_h : String?,
  b : String?,
) -> VideoTransform {
  Hue({
    hue_deg: h,
    hue_rad: big_h,
    saturation: s,
    brightness: b,
  })
}

///|
fn pixel_yuv420(_width : Int32, _height : Int32) -> VideoLayout {
  PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
}

///|
fn pixel_yuva420(_width : Int32, _height : Int32) -> VideoLayout {
  PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=true,
  )
}

///|
test "video negate: packed RGB formats and component flags" {
  let rgb = pixel_frame([1, 2, 3, 10, 20, 30])
  let out = video_filter(
    rgb,
    2,
    1,
    Packed(3),
    "rgb24",
    [pixel_negate(0x77, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [254, 253, 252, 245, 235, 225])

  let rgba = pixel_frame([10, 20, 30, 40])
  let out = video_filter(
    rgba,
    1,
    1,
    Packed(4),
    "rgba",
    [pixel_negate(0x77, false)],
  ).unwrap()
  // Default components exclude alpha; negate_alpha is applied to plane
  // masks only and does not alter the packed component mask upstream.
  assert_eq(pixel_values(out.data), [245, 235, 225, 40])
  let out = video_filter(
    rgba,
    1,
    1,
    Packed(4),
    "rgba",
    [pixel_negate(0x77, true)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [245, 235, 225, 40])

  let bgra = pixel_frame([10, 20, 30, 40])
  let out = video_filter(
    bgra,
    1,
    1,
    Packed(4),
    "bgra",
    [pixel_negate(0x03, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [10, 235, 225, 40])
  let out = video_filter(
    bgra,
    1,
    1,
    Packed(4),
    "bgra",
    [pixel_negate(0x0F, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [245, 235, 225, 215])

  let argb = pixel_frame([100, 1, 2, 3])
  let out = video_filter(
    argb,
    1,
    1,
    Packed(4),
    "argb",
    [pixel_negate(0x77, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [100, 254, 253, 252])

  assert_true(
    video_filter(
      rgb,
      2,
      1,
      Packed(3),
      "rgb24",
      [pixel_negate(0x08, false)],
    )
    is Err(_),
  )

  let rgb48 = pixel_frame([2, 1, 4, 3, 255, 255])
  let out = video_filter(
    rgb48,
    1,
    1,
    Packed(6),
    "rgb48le",
    [pixel_negate(0x77, false)],
  ).unwrap()
  // 0x0102 and 0x0304 negate within 16 bits; 0xFFFF becomes 0.
  assert_eq(pixel_values(out.data), [0xFD, 0xFE, 0xFB, 0xFC, 0, 0])
}

///|
test "video negate: planar YUV, GBRP and gray planes" {
  let yuv = pixel_frame([
    0, 1, 2, 3, 4, 5, 6, 7, 100, 150, 200, 50,
  ])
  let out = video_filter(
    yuv,
    4,
    2,
    pixel_yuv420(4, 2),
    "yuv420p",
    [pixel_negate(0x77, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    255, 254, 253, 252, 251, 250, 249, 248, 155, 105, 55, 205,
  ])

  let yuva = pixel_frame([
    10, 20, 30, 40, 0, 0, 128, 128, 7, 9,
  ])
  let out = video_filter(
    yuva,
    2,
    2,
    pixel_yuva420(2, 2),
    "yuva420p",
    [pixel_negate(0x77, true)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    245, 235, 225, 215, 255, 255, 127, 127, 248, 246,
  ])
  let out = video_filter(
    yuva,
    2,
    2,
    pixel_yuva420(2, 2),
    "yuva420p",
    [pixel_negate(0x10, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    245, 235, 225, 215, 0, 0, 128, 128, 7, 9,
  ])

  let gbrp = pixel_frame([10, 20, 30, 40, 50, 60])
  let layout = PlanarRgb(sample_bytes=1, alpha=false)
  let out = video_filter(
    gbrp,
    2,
    1,
    layout,
    "gbrp",
    [pixel_negate(0x77, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [245, 235, 225, 215, 205, 195])
  // components=r selects the third plane (R in GBRP).
  let out = video_filter(
    gbrp,
    2,
    1,
    layout,
    "gbrp",
    [pixel_negate(0x01, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [10, 20, 30, 40, 205, 195])
  assert_true(
    video_filter(
      gbrp,
      2,
      1,
      layout,
      "gbrp",
      [pixel_negate(0x20, false)],
    )
    is Err(_),
  )

  let gray16 = pixel_frame([2, 1, 255, 255])
  let out = video_filter(
    gray16,
    2,
    1,
    Packed(2),
    "gray16le",
    [pixel_negate(0x77, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [0xFD, 0xFE, 0, 0])
}

///|
test "video limiter: planar planes, range clipping and high depth" {
  let yuv = pixel_frame([
    0, 50, 200, 255, 10, 220,
  ])
  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_limiter(40, 200, 1)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    40, 50, 200, 200, 10, 220,
  ])
  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_limiter(40, 200, 7)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    40, 50, 200, 200, 40, 200,
  ])
  // The defaults clamp to the format maximum and leave 8-bit unchanged.
  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_limiter(0, 65535, 15)],
  ).unwrap()
  assert_eq(out.data, yuv)

  // 10-bit samples are 16-bit little-endian words; min/max clamp to 1023.
  let yuv10 = pixel_frame([
    0, 0, 244, 1, 255, 3, 208, 7, 50, 0, 80, 0,
  ])
  let layout = PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let out = video_filter(
    yuv10,
    2,
    2,
    layout,
    "yuv420p10le",
    [pixel_limiter(100, 900, 1)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    100, 0, 244, 1, 132, 3, 132, 3, 50, 0, 80, 0,
  ])

  let gray = pixel_frame([0, 128, 255])
  let out = video_filter(
    gray,
    3,
    1,
    Packed(1),
    "gray8",
    [pixel_limiter(50, 200, 1)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [50, 128, 200])

  let gray16 = pixel_frame([100, 0, 96, 234])
  let out = video_filter(
    gray16,
    2,
    1,
    Packed(2),
    "gray16le",
    [pixel_limiter(1000, 50000, 1)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [232, 3, 80, 195])

  assert_true(
    video_filter(
      yuv,
      2,
      2,
      pixel_yuv420(2, 2),
      "yuv420p",
      [pixel_limiter(200, 100, 7)],
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      pixel_frame([1, 2, 3]),
      1,
      1,
      Packed(3),
      "rgb24",
      [pixel_limiter(0, 255, 1)],
    )
    is Err(_),
  )
}

///|
test "video lumakey: hard key, soft edge and 10-bit" {
  let yuva = pixel_frame([0, 64, 128, 192, 0, 0, 7, 7, 7, 7])
  let out = video_filter(
    yuva,
    2,
    2,
    pixel_yuva420(2, 2),
    "yuva420p",
    [pixel_lumakey(0.5, 0.25, 0.0)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    0, 64, 128, 192, 0, 0, 7, 0, 0, 7,
  ])

  let soft = pixel_frame([77, 127, 128, 76, 0, 0, 7, 7, 7, 7])
  let out = video_filter(
    soft,
    2,
    2,
    pixel_yuva420(2, 2),
    "yuva420p",
    [pixel_lumakey(0.5, 0.0, 0.2)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    77, 127, 128, 76, 0, 0, 250, 0, 5, 7,
  ])

  let yuv10 = pixel_frame([
    0, 0, 244, 1, 0, 2, 255, 3, 0, 0, 0, 0,
    7, 0, 7, 0, 7, 0, 7, 0,
  ])
  let layout = PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=true,
  )
  let out = video_filter(
    yuv10,
    2,
    2,
    layout,
    "yuva420p10le",
    [pixel_lumakey(0.5, 0.1, 0.0)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    0, 0, 244, 1, 0, 2, 255, 3, 0, 0, 0, 0,
    7, 0, 0, 0, 0, 0, 7, 0,
  ])

  assert_true(
    video_filter(
      pixel_frame([0, 0, 0, 0, 0, 0]),
      2,
      2,
      pixel_yuv420(2, 2),
      "yuv420p",
      [pixel_lumakey(0.5, 0.1, 0.0)],
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      pixel_frame([1, 2, 3]),
      1,
      1,
      Packed(3),
      "rgb24",
      [pixel_lumakey(0.5, 0.1, 0.0)],
    )
    is Err(_),
  )
}

///|
test "video hue: identity, brightness, saturation and rotation" {
  let yuv = pixel_frame([0, 100, 200, 255, 100, 150])
  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_hue(None, None, None, None)],
  ).unwrap()
  assert_eq(out.data, yuv)

  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_hue(None, None, None, Some("1"))],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    25, 125, 225, 255, 100, 150,
  ])

  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_hue(None, Some("0"), None, None)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    0, 100, 200, 255, 128, 128,
  ])

  let out = video_filter(
    yuv,
    2,
    2,
    pixel_yuv420(2, 2),
    "yuv420p",
    [pixel_hue(Some("180"), None, None, None)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    0, 100, 200, 255, 156, 106,
  ])

  let yuv10 = pixel_frame([
    0, 0, 0, 2, 255, 3, 255, 3, 144, 1, 144, 1,
  ])
  let layout = PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let out = video_filter(
    yuv10,
    2,
    2,
    layout,
    "yuv420p10le",
    [pixel_hue(None, Some("0"), None, None)],
  ).unwrap()
  // U and V both become the 10-bit midpoint 512 (0x0200).
  assert_eq(pixel_values(out.data), [
    0, 0, 0, 2, 255, 3, 255, 3, 0, 2, 0, 2,
  ])

  let yuva = pixel_frame([10, 20, 30, 40, 0, 0, 128, 128, 9, 11])
  let out = video_filter(
    yuva,
    2,
    2,
    pixel_yuva420(2, 2),
    "yuva420p",
    [pixel_hue(None, Some("0"), None, None)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    10, 20, 30, 40, 128, 128, 128, 128, 9, 11,
  ])

  assert_true(
    video_filter(
      yuv,
      2,
      2,
      pixel_yuv420(2, 2),
      "yuv420p",
      [pixel_hue(Some("90"), None, Some("1"), None)],
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      yuv,
      2,
      2,
      pixel_yuv420(2, 2),
      "yuv420p",
      [pixel_hue(Some("bad("), None, None, None)],
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      pixel_frame([1, 2, 3]),
      1,
      1,
      Packed(3),
      "rgb24",
      [pixel_hue(Some("90"), None, None, None)],
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      pixel_frame([0, 0, 0, 0]),
      1,
      1,
      PlanarYuv(
        sample_bytes=2,
        chroma_w_shift=1,
        chroma_h_shift=1,
        alpha=false,
      ),
      "yuv420p12le",
      [pixel_hue(Some("90"), None, None, None)],
    )
    is Err(_),
  )
}

///|
test "video filters interleave with geometry transforms" {
  let rgb = pixel_frame([1, 2, 3, 4, 5, 6])
  let out = video_filter(
    rgb,
    2,
    1,
    Packed(3),
    "rgb24",
    [pixel_negate(0x77, false), HorizontalFlip],
  ).unwrap()
  assert_eq(pixel_values(out.data), [251, 250, 249, 254, 253, 252])
  assert_eq((out.width, out.height), (2, 1))
  let out = video_filter(
    rgb,
    2,
    1,
    Packed(3),
    "rgb24",
    [HorizontalFlip, pixel_negate(0x77, false)],
  ).unwrap()
  assert_eq(pixel_values(out.data), [251, 250, 249, 254, 253, 252])
  assert_true(
    video_transform(rgb, 2, 1, Packed(3), [
      pixel_negate(0x77, false),
    ])
    is Err(_),
  )
}


///|
test "video vignette: forward, backward, dither and RGB" {
  let yuv = pixel_frame([1, 2, 3, 4, 5, 6, 7, 8, 100, 150, 200, 50])
  let out = video_filter(
    yuv,
    4,
    2,
    pixel_yuv420(4, 2),
    "yuv420p",
    [
      Vignette({
        angle: "1",
        x0: "w/2",
        y0: "h/2",
        backward: false,
        eval_frame: false,
        dither: true,
        aspect: 1.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    0, 1, 2, 2, 1, 4, 7, 5, 125, 142, 133, 76,
  ])

  let out = video_filter(
    yuv,
    4,
    2,
    pixel_yuv420(4, 2),
    "yuv420p",
    [
      Vignette({
        angle: "1",
        x0: "w/2",
        y0: "h/2",
        backward: true,
        eval_frame: false,
        dither: false,
        aspect: 1.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    11, 4, 4, 9, 32, 9, 7, 12, 0, 161, 255, 10,
  ])

  let rgb = pixel_frame([10, 100, 250, 200, 30, 128])
  let out = video_filter(
    rgb,
    2,
    1,
    Packed(3),
    "rgb24",
    [
      Vignette({
        angle: "0.5",
        x0: "w/2",
        y0: "h/2",
        backward: false,
        eval_frame: false,
        dither: false,
        aspect: 1.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [6, 66, 165, 200, 30, 128])

  assert_true(
    video_filter(
      pixel_frame([1, 2, 3, 4]),
      1,
      1,
      Packed(4),
      "rgba",
      [
        Vignette({
          angle: "1",
          x0: "w/2",
          y0: "h/2",
          backward: false,
          eval_frame: false,
          dither: false,
          aspect: 1.0,
        }),
      ],
    )
    is Err(_),
  )
}

///|
test "video colorbalance: shadows, midtones, highlights and packed RGB" {
  let rgb = pixel_frame([
    0, 0, 0, 64, 96, 160, 128, 200, 32, 255, 128, 64,
  ])
  let out = video_filter(
    rgb,
    2,
    2,
    Packed(3),
    "rgb24",
    [
      ColorBalance({
        rs: 0.5,
        gs: -0.5,
        bs: 0.25,
        rm: 0.4,
        gm: -0.4,
        bm: 0.2,
        rh: 0.3,
        gh: -0.3,
        bh: 0.1,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    129, 0, 44, 255, 51, 195, 250, 147, 88, 255, 56, 126,
  ])

  // The default identity leaves packed RGB0 pixels untouched, including
  // the padding byte.
  let rgb0 = pixel_frame([10, 20, 30, 40])
  let out = video_filter(
    rgb0,
    1,
    1,
    Packed(4),
    "rgb0",
    [
      ColorBalance({
        rs: 0.0,
        gs: 0.0,
        bs: 0.0,
        rm: 0.0,
        gm: 0.0,
        bm: 0.0,
        rh: 0.0,
        gh: 0.0,
        bh: 0.0,
      }),
    ],
  ).unwrap()
  assert_eq(out.data, rgb0)
  assert_true(
    video_filter(
      pixel_frame([1, 2, 3]),
      1,
      1,
      Packed(3),
      "rgb24",
      [
        ColorBalance({
          rs: 2.0,
          gs: 0.0,
          bs: 0.0,
          rm: 0.0,
          gm: 0.0,
          bm: 0.0,
          rh: 0.0,
          gh: 0.0,
          bh: 0.0,
        }),
      ],
    )
    is Err(_),
  )
}

///|
test "video colorchannelmixer: packed RGB, alpha and 16-bit" {
  let rgb = pixel_frame([
    10, 20, 30, 100, 150, 200, 250, 5, 128, 0, 255, 64,
  ])
  let out = video_filter(
    rgb,
    2,
    2,
    Packed(3),
    "rgb24",
    [
      ColorChannelMixer({
        rr: 1.1,
        rg: 0.2,
        rb: -0.1,
        ra: 0.0,
        gr: 0.0,
        gg: 0.9,
        gb: 0.1,
        ga: 0.0,
        br: 0.3,
        bg: -0.2,
        bb: 1.2,
        ba: 0.0,
        ar: 0.0,
        ag: 0.0,
        ab: 0.0,
        aa: 1.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    12, 21, 35, 120, 155, 240, 255, 17, 228, 45, 236, 26,
  ])

  let rgba = pixel_frame([200, 100, 50, 40])
  let out = video_filter(
    rgba,
    1,
    1,
    Packed(4),
    "rgba",
    [
      ColorChannelMixer({
        rr: 0.8,
        rg: 0.0,
        rb: 0.0,
        ra: 0.1,
        gr: 0.0,
        gg: 0.9,
        gb: 0.0,
        ga: -0.1,
        br: 0.0,
        bg: 0.0,
        bb: 1.1,
        ba: 0.2,
        ar: 0.3,
        ag: 0.1,
        ab: -0.2,
        aa: 0.8,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [164, 86, 63, 92])

  let rgb48 = pixel_frame([
    1, 0, 2, 0, 3, 0, 250, 255, 100, 0, 200, 0,
  ])
  let out = video_filter(
    rgb48,
    1,
    2,
    Packed(6),
    "rgb48le",
    [
      ColorChannelMixer({
        rr: 0.5,
        rg: 0.5,
        rb: 0.0,
        ra: 0.0,
        gr: 0.0,
        gg: 0.75,
        gb: 0.0,
        ga: 0.0,
        br: 0.0,
        bg: 0.0,
        bb: 1.5,
        ba: 0.0,
        ar: 0.0,
        ag: 0.0,
        ab: 0.0,
        aa: 1.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [1, 0, 2, 0, 4, 0, 47, 128, 75, 0, 44, 1])

  // RGB0 zeroes its padding byte, matching FFmpeg's non-writable output.
  let rgb0 = pixel_frame([10, 20, 30, 40])
  let out = video_filter(
    rgb0,
    1,
    1,
    Packed(4),
    "rgb0",
    [
      ColorChannelMixer({
        rr: 0.5,
        rg: 0.0,
        rb: 0.0,
        ra: 0.0,
        gr: 0.0,
        gg: 0.5,
        gb: 0.0,
        ga: 0.0,
        br: 0.0,
        bg: 0.0,
        bb: 0.5,
        ba: 0.0,
        ar: 0.0,
        ag: 0.0,
        ab: 0.0,
        aa: 1.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [5, 10, 15, 0])
}

///|
test "video colorkey: similarity, blend and hard threshold" {
  let rgba = pixel_frame([
    255, 0, 0, 255, 200, 0, 0, 255, 0, 255, 0, 255, 128, 0, 0, 255,
  ])
  let out = video_filter(
    rgba,
    2,
    2,
    Packed(4),
    "rgba",
    [
      ColorKey({
        red: 255,
        green: 0,
        blue: 0,
        similarity: 0.2,
        blend: 0.5,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    255, 0, 0, 0, 200, 0, 0, 7, 0, 255, 0, 255, 128, 0, 0, 151,
  ])

  let out = video_filter(
    rgba,
    2,
    2,
    Packed(4),
    "rgba",
    [
      ColorKey({
        red: 255,
        green: 0,
        blue: 0,
        similarity: 0.2,
        blend: 0.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [
    255, 0, 0, 0, 200, 0, 0, 255, 0, 255, 0, 255, 128, 0, 0, 255,
  ])

  let bgra = pixel_frame([255, 0, 0, 255, 99, 102, 51, 200])
  let out = video_filter(
    bgra,
    1,
    2,
    Packed(4),
    "bgra",
    [
      ColorKey({
        red: 51,
        green: 102,
        blue: 153,
        similarity: 0.1,
        blend: 0.0,
      }),
    ],
  ).unwrap()
  assert_eq(pixel_values(out.data), [255, 0, 0, 255, 99, 102, 51, 255])

  assert_true(
    video_filter(
      pixel_frame([1, 2, 3, 4]),
      1,
      1,
      Packed(4),
      "rgb0",
      [
        ColorKey({
          red: 0,
          green: 0,
          blue: 0,
          similarity: 0.1,
          blend: 0.0,
        }),
      ],
    )
    is Err(_),
  )
}
