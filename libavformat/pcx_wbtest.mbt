///|
fn pcx_encode_fixture(width : Int32, height : Int32, format : String) -> Bytes {
  let size = match format {
    "rgb24" => 3 * width * height
    "monob" => (width + 7) / 8 * height
    "pal8" => width * height + 1024
    _ => width * height
  }
  Bytes::makei(size, i => {
    if (format == "rgb24" || format == "gray") && i < 130 && i % width < 65 {
      0
    } else {
      (19 * i + 13 * i * i + 193).to_byte()
    }
  })
}

///|
fn pcx_decode_fixture(bits : Int32, planes : Int32, compressed : Bool) -> Bytes {
  let width = 9
  let stride = (width * bits + 15) / 16 * 2
  let header = Array::make(128, (0 : Byte))
  header[0] = 10
  header[1] = 3
  header[2] = if compressed { 1 } else { 0 }
  header[3] = bits.to_byte()
  // Nonzero origin, two rows, and a padded plane stride.
  header[4] = 3
  header[6] = 5
  header[8] = 11
  header[10] = 6
  header[65] = planes.to_byte()
  header[66] = stride.to_byte()
  for i in 0..<48 {
    header[16 + i] = (7 * i + 9).to_byte()
  }
  for i in 0..<(stride * planes * 2) {
    let byte = (i * 83 + 213).to_byte()
    if compressed && byte >= 0xc0 {
      header.push(0xc1)
    }
    header.push(byte)
  }
  Bytes::from_array(header)
}

///|
fn pcx_encoding_cases() -> Array[(String, Int32, Int32)] {
  [
    ("rgb24", 67, 3),
    ("gray", 67, 3),
    ("pal8", 9, 3),
    ("monob", 17, 3),
    ("rgb8", 9, 5),
    ("bgr8", 10, 5),
    ("rgb4_byte", 9, 5),
    ("bgr4_byte", 10, 5),
  ]
}

///|
fn pcx_decoding_cases() -> Array[(String, Int32, Int32, Bool)] {
  [
    ("packed1", 1, 1, false),
    ("packed2", 2, 1, true),
    ("packed4", 4, 1, false),
    ("planar2", 1, 2, true),
    ("planar3", 1, 3, false),
    ("planar4", 1, 4, true),
  ]
}

///|
fn pcx_check_playback(
  file : Bytes,
  width : Int32,
  height : Int32,
  format : String,
  hash : String,
) -> Unit raise {
  assert_eq(av_pcx_probe(file), probe_score_extension + 1)
  let media = MediaFile::open(file)
  assert_eq(media.format_name, "pcx_pipe")
  assert_eq(media.streams.length(), 1)
  assert_eq(media.streams[0].codec_id, "pcx")
  let decoder = VideoDecoder::open(media.streams[0])
  let frames = decoder.decode(media.next_packet().unwrap())
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), width)
  assert_eq(frames[0].height(), height)
  assert_eq(frames[0].image_pixel_format(), Some(format))
  assert_eq(img2_md5(frames[0].pixel_bytes()), hash)
  assert_true(media.next_packet() is None)
}

///|
test "pcx: encoder and playback match FFmpeg 9.0.3" {
  let expected = {
    "rgb24": (
      "20bd8335d740b25ef9aba5e3bd128090", "71ae4753adc679eb7be8fe9938bff6ad",
    ),
    "gray": (
      "f625d6bf1875e5bd422c76b4c9cf5131", "8f875cc36dd4a550e6f68b7c308cfda5",
    ),
    "pal8": (
      "32ed971c44831ffbece2cdf2747dcc20", "d7564255636dbc1f5c78e2643b6a3017",
    ),
    "monob": (
      "a04a59cfeef814200f1229194c79455d", "7936cdfbc7a3728626bff9d509b7237d",
    ),
    "rgb8": (
      "1ca12cc595dfe53a7ab619da9d3ae40a", "e813fb9fb6748976823ac6cbac63a52d",
    ),
    "bgr8": (
      "dbeec146f4e76cb82f16565a7bca8403", "905fa780082526791c11e6f5728b35b3",
    ),
    "rgb4_byte": (
      "b870fe051cc2a38fe9ccf2200f89596b", "b0f3c580e823b936979ecf75acad6fd6",
    ),
    "bgr4_byte": (
      "e96b9a4ba44ecf7df1efc3e8abdb00b5", "36a08bcc170d8d4d8368a77cf89ab032",
    ),
  }
  for entry in pcx_encoding_cases() {
    let (format, width, height) = entry
    let input = pcx_encode_fixture(width, height, format)
    let encoded = @libavcodec.av_pcx_encode(width, height, input, format~).unwrap()
    let (file_hash, pixel_hash) = expected[format]
    assert_eq(img2_md5(encoded), file_hash, msg=format)
    let decoded_format = if format == "rgb24" { "rgb24" } else { "pal8" }
    pcx_check_playback(encoded, width, height, decoded_format, pixel_hash)
  }
}

///|
test "pcx: packed and planar indices match FFmpeg 9.0.3" {
  let expected = {
    "packed1": "33a403dd14794088ff0f31e997f620b1",
    "packed2": "09792a20c49fe1e690304c040db607c6",
    "packed4": "d2b3505a05b20023a17753d26eae6f26",
    "planar2": "0605c2e8b8eab605ebcc7038e123dec7",
    "planar3": "8e3d8782303cd28bbbea7c9ed5386833",
    "planar4": "33195d23b394fe5918f073d27fb6cc76",
  }
  for entry in pcx_decoding_cases() {
    let (name, bits, planes, compressed) = entry
    let file = pcx_decode_fixture(bits, planes, compressed)
    pcx_check_playback(file, 9, 2, "pal8", expected[name])
  }
}

///|
test "pcx: incomplete input and malformed scanlines are rejected" {
  let uncompressed = pcx_decode_fixture(2, 1, false)
  assert_true(@libavcodec.av_pcx_decode(uncompressed[:127]) is Err(_))
  assert_true(
    @libavcodec.av_pcx_decode(uncompressed[:uncompressed.length() - 1])
    is Err(_),
  )
  let compressed = pcx_decode_fixture(2, 1, true)
  for raster in [b"\xc0\x01\x00\x00", b"\xc5\x01\x00\x00", b"\x00\xc1"] {
    assert_true(
      @libavcodec.av_pcx_decode(compressed[:128].to_owned() + raster) is Err(_),
    )
  }
  let indexed = @libavcodec.av_pcx_encode(1, 1, b"\x04", format="gray").unwrap()
  assert_true(
    @libavcodec.av_pcx_decode(indexed[:indexed.length() - 1]) is Err(_),
  )
  assert_true(@libavcodec.av_pcx_encode(1, 1, b"\x04", format="pal8") is Err(_))
}
