///|
// Base I/P pictures from FFmpeg n9.0.3:
// -f lavfi -i color=blue:s=16x16:r=25 -frames:v 2 -bf 0 -c:v mpeg2video -f mpeg2video
// Set High Profile and chroma_format=3 in the sequence extension. Append
// six zero-differential chroma DC blocks (00 10 each) to the intra macroblock.
// The P picture uses prediction without residuals.
let m2_444 : Bytes = b"\x00\x00\x01\xb3\x01\x00\x10\x13\xff\xff\xe0\x18" +
  b"\x00\x00\x01\xb5\x11\x8e\x00\x01\x00\x00" +
  b"\x00\x00\x01\xb8\x00\x08\x00\x40\x00\x00\x01\x00\x00\x0f\xff\xf8" +
  b"\x00\x00\x01\xb5\x8f\xff\xf3\x41\x80" +
  b"\x00\x00\x01\x01\x13\xf9\x45\x29\x4b\xf7\x0b\xcd\x88\x88\x88\x80" +
  b"\x00\x00\x01\x00\x00\x57\xff\xfb\x80\x00\x00\x01\xb5\x81\x1f\xf3\x41\x80" +
  b"\x00\x00\x01\x01\x12\x70"

///|
test "MPEG-2 High Profile 4:4:4 I/P pictures match FFmpeg" {
  let decoder = @mpeg12.Mpeg12Decoder::new()
  let frames = []
  for picture in @mpeg12.split_pictures(m2_444) {
    for frame in decoder.decode(picture.1) {
      frames.push(frame)
    }
  }
  for frame in decoder.flush() {
    frames.push(frame)
  }
  assert_eq(decoder.error_count(), 0)
  assert_eq(frames.map(frame => frame.pict_type), [1, 2])
  for frame in frames {
    assert_eq(frame.pix_fmt, "yuv444p")
    assert_eq((frame.width, frame.height, frame.data.length()), (16, 16, 768))
    let digest = FixedArray::make(16, b'\x00')
    @libavutil.av_md5_sum(digest, frame.data, frame.data.length())
    assert_eq(
      Bytes::from_array(digest[:]),
      b"\xce\x2b\xb2\xdb\x91\xe9\xd8\x56\xdb\x89\x88\xca\x1c\x25\x27\xc2",
    )
  }
}
