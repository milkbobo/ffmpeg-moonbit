///|
fn dpx_encoder_cases() -> Array[(String, String, Int32, Int32)] {
  [
    ("gray", "gray", 8, 1),
    ("rgb24", "rgb24", 8, 3),
    ("rgba", "rgba", 8, 4),
    ("abgr", "abgr", 8, 4),
    ("gray16le", "gray16le", 16, 1),
    ("gray16be", "gray16be", 16, 1),
    ("rgb48le", "rgb48le", 16, 3),
    ("rgb48be", "rgb48be", 16, 3),
    ("rgba64le", "rgba64le", 16, 4),
    ("rgba64be", "rgba64be", 16, 4),
    ("gbrp10le", "gbrp10le", 10, 3),
    ("gbrp10be", "gbrp10le", 10, 3),
    ("gbrp12le", "gbrp12le", 12, 3),
    ("gbrp12be", "gbrp12le", 12, 3),
  ]
}

///|
fn dpx_decode_cases() -> Array[(String, String, Int32, Int32, Int32, Bool)] {
  [
    ("gray10a_le", "gray10le", 6, 10, 1, false),
    ("gray10b_be", "gray10le", 6, 10, 2, true),
    ("gray12p_be", "gray12le", 6, 12, 0, true),
    ("gray12b_le", "gray12le", 6, 12, 2, false),
    ("rgb12p_be", "gbrp12le", 50, 12, 0, true),
    ("rgb12p_le", "gbrp12le", 50, 12, 0, false),
    ("rgb10b_be", "gbrp10le", 50, 10, 2, true),
    ("rgba10a_le", "gbrap10le", 51, 10, 1, false),
    ("rgba10b_be", "gbrap10le", 51, 10, 2, true),
    ("rgba12a_be", "gbrap12le", 51, 12, 1, true),
    ("rgba12p_le", "gbrap12le", 51, 12, 0, false),
  ]
}

///|
fn dpx_sample(i : Int32, depth : Int32) -> Int32 {
  (19 + 181 * i + 47 * i * i) & ((1 << depth) - 1)
}

///|
fn dpx_input_fixture(format : String, depth : Int32, channels : Int32) -> Bytes {
  let samples = 7 * 5 * channels
  if depth == 8 {
    Bytes::makei(samples, i => dpx_sample(i, depth).to_byte())
  } else {
    let big = format.has_suffix("be")
    Bytes::makei(samples * 2, i => {
      let shift = (if big { 1 - i % 2 } else { i % 2 }) * 8
      (dpx_sample(i / 2, depth) >> shift).to_byte()
    })
  }
}

///|
fn dpx_header_field(
  bytes : FixedArray[Byte],
  at : Int32,
  value : Int32,
  size : Int32,
  big : Bool,
) -> Unit {
  for i in 0..<size {
    let shift = (if big { size - 1 - i } else { i }) * 8
    bytes[at + i] = (value >> shift).to_byte()
  }
}

///|
fn dpx_hand_fixture(
  descriptor : Int32,
  depth : Int32,
  packing : Int32,
  big : Bool,
) -> Bytes {
  let width = 7
  let height = 5
  let channels = if descriptor == 6 {
    1
  } else if descriptor == 50 {
    3
  } else {
    4
  }
  let samples = width * channels
  let words = if depth == 10 {
    (samples + 2) / 3
  } else if packing == 0 {
    (samples * 12 + 31) / 32
  } else {
    (samples + 1) / 2
  }
  let start = 1664
  let file = FixedArray::make(start + height * words * 4, (0 : Byte))
  let magic = if big { b"SDPX" } else { b"XPDS" }
  for i, byte in magic {
    file[i] = byte
  }
  for i, byte in b"V1.0" {
    file[8 + i] = byte
  }
  dpx_header_field(file, 4, start, 4, big)
  dpx_header_field(file, 16, file.length(), 4, big)
  dpx_header_field(file, 24, start, 4, big)
  dpx_header_field(file, 660, -1, 4, big)
  dpx_header_field(file, 770, 1, 2, big)
  dpx_header_field(file, 772, width, 4, big)
  dpx_header_field(file, 776, height, 4, big)
  file[800] = descriptor.to_byte()
  file[801] = 4
  file[802] = 4
  file[803] = depth.to_byte()
  dpx_header_field(file, 804, packing, 2, big)
  dpx_header_field(file, 808, start, 4, big)
  for y in 0..<height {
    let row = start + y * words * 4
    if depth == 12 && packing != 0 {
      for i in 0..<samples {
        let value = dpx_sample(y * samples + i, depth)
        dpx_header_field(
          file,
          row + 2 * i,
          value << (if packing == 1 { 4 } else { 0 }),
          2,
          big,
        )
      }
    } else {
      let packed = FixedArray::make(words, 0)
      for i in 0..<samples {
        let value = dpx_sample(y * samples + i, depth)
        let bit = if depth == 12 {
          i * 12
        } else {
          let slot = if channels == 1 { i % 3 } else { 2 - i % 3 }
          i / 3 * 32 + slot * 10 + (if packing == 1 { 2 } else { 0 })
        }
        for b in 0..<depth {
          let at = bit + b
          packed[at / 32] = packed[at / 32] | (((value >> b) & 1) << (at % 32))
        }
      }
      for i, word in packed {
        dpx_header_field(file, row + i * 4, word, 4, big)
      }
    }
  }
  Bytes::from_array(file[:])
}

///|
fn dpx_check_playback(
  file : Bytes,
  format : String,
  depth : Int32,
  hash : String,
) -> Unit raise {
  assert_eq(av_dpx_probe(file), probe_score_extension + 1)
  let media = MediaFile::open(file)
  assert_eq(media.format_name, "dpx_pipe")
  assert_eq(media.streams.length(), 1)
  assert_eq(media.streams[0].codec_id, "dpx")
  let decoder = VideoDecoder::open(media.streams[0])
  let pictures = decoder.decode(media.next_packet().unwrap())
  assert_eq(pictures.length(), 1)
  let frame = pictures[0]
  assert_eq(frame.width(), 7)
  assert_eq(frame.height(), 5)
  assert_eq(frame.bit_depth(), depth)
  assert_eq(frame.image_pixel_format(), Some(format))
  assert_eq(img2_md5(frame.pixel_bytes()), hash, msg=format)
}

///|
test "dpx: FFmpeg 9.0.3 encoder bytes and native decoded pixels" {
  let hashes = {
    "gray": (
      "95be700250dd7b71a1bd1e04a2be7c38", "340600bc0b98909da52ce97fb4a9b4a8",
    ),
    "rgb24": (
      "db06a0b3ccbe82a8ebe396880c8d124d", "602248ea1bc52ba4771c33a6cc9b214e",
    ),
    "rgba": (
      "485116af4530037e63f51ca5980aa0f4", "a3dd788870df9ef2646ed8ee0e4e8496",
    ),
    "abgr": (
      "67986e2c0019ddb1c532033b3bf84732", "a3dd788870df9ef2646ed8ee0e4e8496",
    ),
    "gray16le": (
      "a234528c5b7d9b235c8db132f7339e8d", "f026bca79f710ce5b59954483f4baff1",
    ),
    "gray16be": (
      "df644d0ea4ba37371efda3e25a17578a", "e95edf9f1f4f2183c65cd2c7a6d00960",
    ),
    "rgb48le": (
      "1dc4547de6105b0b8fdf0ce65b5cdec1", "57f09b0838b8b3c9c406486b5e92196e",
    ),
    "rgb48be": (
      "96132511fb9b79f560d21fa7f537561a", "c91764ad4f0d7311d647bb587024c9d1",
    ),
    "rgba64le": (
      "36ba7909d02416c233a15580aea8a258", "2a95140166277141ee58e3f7ea46dbcd",
    ),
    "rgba64be": (
      "78213768bb03377c4c292bdfec70672e", "b6d2bbab7df9f753458f824e75c98a3c",
    ),
    "gbrp10le": (
      "9809fd3e6a838a69d3cff1439ad39019", "a87cf91d1b195eaca431239f30e27b4d",
    ),
    "gbrp10be": (
      "8cb1af7ace46c57b56ced4427c2e6a8c", "a87cf91d1b195eaca431239f30e27b4d",
    ),
    "gbrp12le": (
      "514867536f3d24625a6ea9f2aef74c46", "a428675599174a501dfcc4ff06249e03",
    ),
    "gbrp12be": (
      "76cf4ecd4e1a4c3c55a6640940bc1d84", "a428675599174a501dfcc4ff06249e03",
    ),
  }
  for entry in dpx_encoder_cases() {
    let (format, native, depth, channels) = entry
    let input = dpx_input_fixture(format, depth, channels)
    let image = @libavcodec.av_dpx_encode(7, 5, input, format~).unwrap()
    let (encoded_hash, decoded_hash) = hashes[format]
    assert_eq(img2_md5(image), encoded_hash, msg=format)
    dpx_check_playback(image, native, depth, decoded_hash)
  }
}

///|
test "dpx: alternate packing and planar alpha match FFmpeg 9.0.3" {
  let hashes = {
    "gray10a_le": "7a8cdb51a1b5d865a2e058a0ab67caf8",
    "gray10b_be": "7a8cdb51a1b5d865a2e058a0ab67caf8",
    "gray12p_be": "fe56d14fc8f015c726238e52aad36e16",
    "gray12b_le": "fe56d14fc8f015c726238e52aad36e16",
    "rgb12p_be": "2cb8147085bb225a6a4dd33303303118",
    "rgb12p_le": "2cb8147085bb225a6a4dd33303303118",
    "rgb10b_be": "c7231e486e1af2bb98e0a6924b7e2a09",
    "rgba10a_le": "aa0464c9eaa11f2119caddc05350b832",
    "rgba10b_be": "aa0464c9eaa11f2119caddc05350b832",
    "rgba12a_be": "3537f6c520ef1270235a035154176141",
    "rgba12p_le": "3537f6c520ef1270235a035154176141",
  }
  for entry in dpx_decode_cases() {
    let (name, format, descriptor, depth, packing, big) = entry
    let file = dpx_hand_fixture(descriptor, depth, packing, big)
    dpx_check_playback(file, format, depth, hashes[name])
  }
}

///|
test "dpx: declared scanline padding and legacy unaligned rows" {
  let pixels = b"\x01\x02\x03\x04\x05\x06"
  let encoded = @libavcodec.av_dpx_encode(1, 2, pixels, format="rgb24").unwrap()
  let unpadded = encoded[:1664].to_owned() + pixels
  assert_eq(@libavcodec.av_dpx_decode(unpadded).unwrap().data, pixels)
  let header = Bytes::makei(1664, i => if i == 812 { 2 } else { encoded[i] })
  let padded = header + b"\x01\x02\x03\xaa\xaa\x04\x05\x06\xbb\xbb"
  assert_eq(@libavcodec.av_dpx_decode(padded).unwrap().data, pixels)
  assert_true(@libavcodec.av_dpx_decode(padded[:padded.length() - 1]) is Err(_))
}

///|
test "dpx: image2pipe and a two-frame image sequence" {
  let first = dpx_hand_fixture(50, 10, 1, true)
  let second = dpx_hand_fixture(50, 10, 2, false)
  let frames = av_image2_split(first + second, "dpx").unwrap()
  assert_eq(frames, [first, second])
  let media = MediaFile::open_images(frames)
  assert_eq(media.streams[0].codec_id, "dpx")
  assert_eq(media.streams[0].width, 7)
  let decoder = VideoDecoder::open(media.streams[0])
  let first_packet = media.next_packet().unwrap()
  let second_packet = media.next_packet().unwrap()
  assert_eq(first_packet.pts, 0L)
  assert_eq(second_packet.pts, 1L)
  assert_eq(
    decoder.decode(first_packet)[0].pixel_bytes(),
    decoder.decode(second_packet)[0].pixel_bytes(),
  )
  assert_true(media.next_packet() is None)
  assert_true(av_image2_split(first + b"SDPX", "dpx") is Err(_))
}

///|
test "dpx: truncated and unsupported inputs are rejected" {
  let file = dpx_hand_fixture(50, 12, 0, true)
  for size in [0, 780, 1664, file.length() - 1] {
    assert_true(@libavcodec.av_dpx_decode(file[:size]) is Err(_))
  }
  let rle = Bytes::makei(file.length(), i => if i == 807 { 1 } else { file[i] })
  assert_true(@libavcodec.av_dpx_decode(rle) is Err(_))
  let signed = Bytes::makei(file.length(), i => {
    if i == 783 {
      1
    } else {
      file[i]
    }
  })
  assert_true(@libavcodec.av_dpx_decode(signed) is Err(_))
  let unspecified = Bytes::makei(file.length(), i => {
    if i >= 780 && i < 784 {
      255
    } else {
      file[i]
    }
  })
  assert_eq(
    @libavcodec.av_dpx_decode(unspecified).unwrap().data,
    @libavcodec.av_dpx_decode(file).unwrap().data,
  )
  let bad_offset = file[:4].to_owned() +
    b"\xff\xff\xff\xff" +
    file[8:].to_owned()
  assert_true(@libavcodec.av_dpx_decode(bad_offset) is Err(_))
  assert_true(
    @libavcodec.av_dpx_encode(1, 1, b"\x00", format="rgb24") is Err(_),
  )
}
