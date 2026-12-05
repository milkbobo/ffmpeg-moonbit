///|
/// image2 against FFmpeg 9.0.3. The references were made with
///   -f lavfi -i testsrc2=size=64x48:rate=5:duration=0.6,format=yuv420p
/// and, from it, `-c:v png -f image2pipe`, `-c:v mjpeg -q:v 3 -f image2pipe`,
/// and PNG sequences written with `-start_number`. Frame MD5s are FFmpeg's
/// `-f framemd5` of each stream (rgb24 for the PNG one, yuvj420p for MJPEG).

///|
let img2_ref_png_pipe_b64 = b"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"

let img2_ref_mjpeg_pipe_b64 = b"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"

let img2_ref_png_md5 : Array[String] = ["84cf7e4fa6b4f5e6c037b2f465ce8199", "0c3628e2ca20200c19ddc5aa68d13b12", "f39699bf73850d08e5dce159c42c80d9"]

let img2_ref_mjpeg_md5 : Array[String] = ["165c0e0814efb9df232c034768399071", "0264ac27f08179e7719c784c588d7a6e", "ebd054e3f0d2ea18be04d87da5ece5cf"]


///|
fn img2_ref(name : String) -> Bytes raise {
  let b64 = match name {
    "png" => img2_ref_png_pipe_b64
    "mjpeg" => img2_ref_mjpeg_pipe_b64
    _ => fail("no such reference: \{name}")
  }
  @libavutil.av_base64_decode(b64, 65536).unwrap()
}

///|
fn img2_ref_md5(name : String) -> Array[String] {
  if name == "png" {
    img2_ref_png_md5
  } else {
    img2_ref_mjpeg_md5
  }
}

///|
fn img2_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
fn img2_check_names(
  pattern : String,
  numbers : Array[Int],
  names : Array[String],
) -> Unit raise {
  for i, n in numbers {
    assert_eq(av_get_frame_filename(pattern, n.to_int64()).unwrap(), names[i])
  }
}

///|
test "image2: file names of a sequence match the ones FFmpeg wrote" {
  img2_check_names("s_%02d.png", [98, 99, 100], ["s_98.png", "s_99.png", "s_100.png"])
  img2_check_names("m_%%03d-%d-out-%%d.png", [5, 6], ["m_%03d-5-out-%d.png", "m_%03d-6-out-%d.png"])
  // padding, a minus sign inside the width, several patterns, %% for a percent
  assert_eq(av_get_frame_filename("a-%d.png", 7L).unwrap(), "a-7.png")
  assert_eq(av_get_frame_filename("a-%d.png", 123456L).unwrap(), "a-123456.png")
  assert_eq(av_get_frame_filename("a-%03d.png", -5L).unwrap(), "a--005.png")
  assert_eq(av_get_frame_filename("a-%d.png", -5L).unwrap(), "a--5.png")
  assert_eq(
    av_get_frame_filename("a-%03%02d-b-%d.png", 1L).unwrap(),
    "a-%02d-b-1.png",
  )
  assert_eq(av_get_frame_filename("100%%%d.png", 1L).unwrap(), "100%1.png")
  assert_true(av_filename_number_test("a-%d.png"))
  assert_true(av_filename_number_test("a-%03d.png"))
  assert_false(av_filename_number_test("a-%d-%d.png"))
  assert_false(av_filename_number_test("a-%s.png"))
  assert_false(av_filename_number_test("a.png"))
  assert_true(av_get_frame_filename("a-%d-%d.png", 1L, multiple=false) is Err(_))
  assert_true(av_get_frame_filename("a-%x.png", 1L) is Err(_))
  assert_true(av_get_frame_filename("a-%03.png", 1L) is Err(_))
  assert_true(av_get_frame_filename("a-%", 1L) is Err(_))
}

///|
test "image2: the codec of a file extension is the one FFmpeg guesses" {
  assert_eq(av_guess_image2_codec("img.JPG"), "mjpeg")
  assert_eq(av_guess_image2_codec("/dir.y/frame.png"), "png")
  assert_eq(av_guess_image2_codec("frame.y"), "rawvideo")
  assert_eq(av_guess_image2_codec("frame"), "")
  assert_eq(av_guess_image2_codec("frame."), "")
  assert_eq(av_guess_image2_codec("frame.xyz"), "")
}

///|
/// Split a reference stream, then play it through `MediaFile`.
fn img2_check_pipe(name : String, codec : String, rgb : Bool) -> Unit raise {
  let data = img2_ref(name)
  let images = av_image2_split(data, codec).unwrap()
  assert_eq(images.length(), 3)
  assert_eq(av_image2_sniff(images[0]), codec)
  // the pictures cover the stream exactly
  assert_eq(images[0] + images[1] + images[2], data)
  // junk in front of the first one is skipped
  assert_eq(av_image2_split(Bytes::make(8, b'\xff') + data, codec).unwrap().length(), 3)
  assert_true(av_image2_split(data, "gif") is Err(_))
  let mf = MediaFile::open_images(images)
  assert_eq(mf.format_name, "image2pipe")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, codec)
  assert_eq(MediaFile::open_images(images).duration_seconds(), Some(3.0 / 25.0))
  assert_eq(MediaFile::open_images(images).streams[0].width, 64)
  assert_eq(MediaFile::open_images(images).streams[0].height, 48)
  let dec = VideoDecoder::open(mf.streams[0])
  let md5 : Array[String] = []
  let mut index = 0
  while mf.next_packet() is Some(packet) {
    assert_eq(packet.pts, index.to_int64())
    assert_true(packet.keyframe)
    for frame in dec.decode(packet) {
      assert_eq(frame.width(), 64)
      assert_eq(frame.height(), 48)
      let pixels = if rgb {
        frame.image_rgb24().unwrap()
      } else {
        assert_eq(frame.image_pixel_format(), Some("yuvj420p"))
        frame.pixel_bytes()
      }
      md5.push(img2_md5(pixels))
    }
    index = index + 1
  }
  assert_eq(index, 3)
  assert_eq(md5, img2_ref_md5(name))
}

///|
test "image2: FFmpeg's PNG stream splits and plays to FFmpeg's frames" {
  img2_check_pipe("png", "png", true)
}

///|
test "image2: FFmpeg's MJPEG stream splits and plays to FFmpeg's frames" {
  img2_check_pipe("mjpeg", "mjpeg", false)
}

///|
test "image2: an image sequence needs a PNG or JPEG picture" {
  for images in [[], [b"not an image"], [b""]] {
    let mut raised = false
    try ignore(MediaFile::open_images(images)) catch {
      DemuxError(_) => raised = true
      _ => ()
    }
    assert_true(raised)
  }
}
