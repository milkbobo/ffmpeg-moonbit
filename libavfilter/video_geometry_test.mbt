///|
fn geometry_pixels(length : Int32) -> Bytes {
  Bytes::makei(length, i => (197 * i + 23 * i * i + 3).to_byte())
}

///|
fn geometry_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, (0 : Byte))
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char(byte.to_int() >> 4).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
fn geometry_check(
  input_size : Int32,
  dimensions : (Int32, Int32),
  layout : @libavfilter.VideoLayout,
  chain : ArrayView[@libavfilter.VideoTransform],
  expected : (Int32, Int32),
  md5 : String,
) -> Unit raise {
  let (width, height) = dimensions
  let result = @libavfilter.video_transform(
    geometry_pixels(input_size),
    width,
    height,
    layout,
    chain,
  ).unwrap()
  assert_eq((result.width, result.height), expected)
  assert_eq(geometry_md5(result.data), md5)
}

///|
test "video geometry: packed RGB and alpha match FFmpeg 9.0.3" {
  geometry_check(
    105,
    (7, 5),
    @libavfilter.Packed(3),
    [HorizontalFlip],
    (7, 5),
    "c1edce5ce0c3d5f46e0ab9fa7a38da3a",
  )
  geometry_check(
    105,
    (7, 5),
    @libavfilter.Packed(3),
    [VerticalFlip],
    (7, 5),
    "f676388056d8d7dfe8096541638ea55b",
  )
  geometry_check(
    105,
    (7, 5),
    @libavfilter.Packed(3),
    [Transpose(Clockwise)],
    (5, 7),
    "769c58d6b9b3b5d138548807d3193e0a",
  )
  geometry_check(
    105,
    (7, 5),
    @libavfilter.Packed(3),
    [Transpose(Counterclockwise)],
    (5, 7),
    "50668b972093f873c9ee870586db30f4",
  )
  geometry_check(
    105,
    (7, 5),
    @libavfilter.Packed(3),
    [Transpose(ClockwiseFlip)],
    (5, 7),
    "37aa7cc9df07361639db983e06892738",
  )
  geometry_check(
    105,
    (7, 5),
    @libavfilter.Packed(3),
    [Transpose(CounterclockwiseFlip)],
    (5, 7),
    "7fd5f453c8b5a8a4ce11b45b4d4d5cf2",
  )
  geometry_check(
    140,
    (7, 5),
    @libavfilter.Packed(4),
    [Crop(width=5, height=3, x=99, y=1), HorizontalFlip],
    (5, 3),
    "e21ea624b6f25a6187293658983f898a",
  )
}

///|
test "video geometry: chroma planes and high depth match FFmpeg 9.0.3" {
  let yuv420 = @libavfilter.PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let yuv422 = @libavfilter.PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=1,
    chroma_h_shift=0,
    alpha=false,
  )
  let yuv444 = @libavfilter.PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=0,
    chroma_h_shift=0,
    alpha=false,
  )
  geometry_check(
    103,
    (9, 7),
    yuv420,
    [HorizontalFlip],
    (9, 7),
    "696ad0a263dbfd4c6c61585a9f3266e9",
  )
  geometry_check(
    103,
    (9, 7),
    yuv420,
    [VerticalFlip, Transpose(Clockwise)],
    (7, 9),
    "6d6be8df914c5963f825877e3b2fffaa",
  )
  geometry_check(
    103,
    (9, 7),
    yuv420,
    [Crop(width=7, height=5, x=3, y=3), HorizontalFlip, Transpose(Clockwise)],
    (4, 6),
    "4a7e7602f2051ad28e59c361af509f71",
  )
  geometry_check(
    190,
    (9, 5),
    yuv422,
    [Crop(width=7, height=4, x=999, y=-2), VerticalFlip, HorizontalFlip],
    (6, 4),
    "cd288698916ff3a4dd0d2f90ded16b3c",
  )
  geometry_check(
    210,
    (7, 5),
    yuv444,
    [Transpose(Counterclockwise), Crop(width=3, height=5, x=1, y=1)],
    (3, 5),
    "5e8562b55aad8f8396b632ec63d28e31",
  )
  geometry_check(
    1059,
    (7, 5),
    @libavfilter.Indexed,
    [HorizontalFlip, Crop(width=5, height=3, x=1, y=1), VerticalFlip],
    (5, 3),
    "64454e7613a8883121444edaa0f16b09",
  )
  geometry_check(
    280,
    (7, 5),
    @libavfilter.PlanarRgb(sample_bytes=2, alpha=true),
    [Crop(width=5, height=3, x=1, y=1), Transpose(ClockwiseFlip)],
    (3, 5),
    "82e1ffc5d8ee63095515b1576e45ba74",
  )
}

///|
test "video geometry: indexed palette is kept on crop and flips" {
  let source = geometry_pixels(35 + 1024)
  let result = @libavfilter.video_transform(source, 7, 5, Indexed, [
    Crop(width=3, height=2, x=2, y=2),
    HorizontalFlip,
    VerticalFlip,
  ]).unwrap()
  assert_eq(result.data[6:], source[35:])
  assert_true(
    @libavfilter.video_transform(source, 7, 5, Indexed, [Transpose(Clockwise)])
    is Err(_),
  )
}

///|
test "video geometry: bad layouts and crops fail before reading planes" {
  let yuv422 = @libavfilter.PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=1,
    chroma_h_shift=0,
    alpha=false,
  )
  assert_true(
    @libavfilter.video_transform(geometry_pixels(190), 9, 5, yuv422, [
      Transpose(Clockwise),
    ])
    is Err(_),
  )
  assert_true(
    @libavfilter.video_transform(geometry_pixels(23), 4, 2, Packed(3), [
      VerticalFlip,
    ])
    is Err(_),
  )
  assert_true(
    @libavfilter.video_transform(b"", 2147483647, 2147483647, Packed(16), [])
    is Err(_),
  )
  assert_true(
    @libavfilter.video_transform(geometry_pixels(190), 9, 5, yuv422, [
      Crop(width=1, height=4, x=0, y=0),
    ])
    is Err(_),
  )
}
