///|
/// Raw Annex B H.264 probe, access-unit framing and facade decoding.

///|
let rawh264_inter64_b64 : Bytes = b"AAAAAWdNQAraE7AWoEBAqAAAAwAIAAADABB4kTUAAAABaO4PLIAAAAEGBf//aNxF6b3m2Ui3lizYINkj7u94MjY0IC0gY29yZSAxNjUgLSBILjI2" +
  b"NC9NUEVHLTQgQVZDIGNvZGVjIC0gQ29weWxlZnQgMjAwMy0yMDI1IC0gaHR0cDovL3d3dy52aWRlb2xhbi5vcmcveDI2NC5odG1sIC0gb3B0aW9u" +
  b"czogY2FiYWM9MSByZWY9MSBkZWJsb2NrPTE6MDowIGFuYWx5c2U9MHgxOjB4MTExIG1lPWhleCBzdWJtZT03IHBzeT0xIHBzeV9yZD0xLjAwOjAu" +
  b"MDAgbWl4ZWRfcmVmPTAgbWVfcmFuZ2U9MTYgY2hyb21hX21lPTEgdHJlbGxpcz0xIDh4OGRjdD0wIGNxbT0wIGRlYWR6b25lPTIxLDExIGZhc3Rf" +
  b"cHNraXA9MCBjaHJvbWFfcXBfb2Zmc2V0PS0yIHRocmVhZHM9MSBsb29rYWhlYWRfdGhyZWFkcz0xIHNsaWNlZF90aHJlYWRzPTAgc2xpY2VzPTEg" +
  b"bnI9MCBkZWNpbWF0ZT0xIGludGVybGFjZWQ9MCBibHVyYXlfY29tcGF0PTAgY29uc3RyYWluZWRfaW50cmE9MCBiZnJhbWVzPTAgd2VpZ2h0cD0w" +
  b"IGtleWludD05OTkga2V5aW50X21pbj01MDAgc2NlbmVjdXQ9MCBpbnRyYV9yZWZyZXNoPTAgcmNfbG9va2FoZWFkPTQwIHJjPWNyZiBtYnRyZWU9" +
  b"MSBjcmY9MjMuMCBxY29tcD0wLjYwIHFwbWluPTAgcXBtYXg9NjkgcXBzdGVwPTQgaXBfcmF0aW89MS40MCBhcT0xOjEuMDAAgAAAAWWIhBP/994F" +
  b"rdP4E+qw/WL90FyG1piXXf1NncXcldfVpDWcj8Bb0Jp9GhV2YOjn52pWvRQsrhIlr5CzzOiWjcR3W221EwN2iQstY+8QpjxVoCTkBniKxGP2Cw7L" +
  b"Vs+4ikRo70x36hPd3m8AJmg26RGisrAnVcxxf1nk8WqMOYccnh0jxMf8nYcOHPb8c+pygbilDYHOUWJPw9SiBW1LX2LTd252uyjl0L0ewoXsyz29" +
  b"JLPbIy3UFeDK5QJyc1YIUeidHVWU19SQBZJA+c1lmXmJqHMbAmUg7QFCbjnHUN2vOkqxZil8TaIQZ4ztpZVDT7cAMGxNyXXSVoXRtVSu+ZzAHl65" +
  b"vxSFix64FEaXNCdbDeypRip0TDaz/w5k96OBQGFDyEYHvAApmmyc75m7/wEkkfW8RK5M4naDx0fh5UwJHfoSe5vf4AF0XuEAAAABQZoif/EYAAAA" +
  b"AUGaQl+YMQAAAAFBmmP/HDA="

///|
test "raw h264: probe, packetise and decode a four-frame Annex B stream" {
  let data = @libavutil.av_base64_decode(rawh264_inter64_b64, 65536).unwrap()
  let (format, score) = @libavformat.av_probe_input_format(
    @libavformat.ProbeData::new(data, filename="clip.h264"),
  )
  assert_true(format is Some(@libavformat.FormatId::H264))
  assert_eq(score, @libavformat.probe_score_extension + 1)

  let track = @libavformat.av_h264_open(data).unwrap()
  assert_eq(track.width, 64)
  assert_eq(track.height, 16)
  assert_eq(track.packets.length(), 4)
  assert_true(track.packets[0].is_keyframe)
  assert_false(track.packets[1].is_keyframe)
  assert_eq(track.packets.map(p => p.pts), [0L, 48000L, 96000L, 144000L])

  let media = @libavformat.MediaFile::open(data, filename="clip.h264")
  assert_eq(media.format_name(), "h264")
  assert_eq(media.streams()[0].codec_id, "h264")
  assert_eq(media.duration_seconds(), Some(0.16))
  let dump_media = @libavformat.MediaFile::open(data, filename="clip.h264")
  let dump = dump_media.dump_packets_json(limit=10)
  assert_true(dump.contains("\"pts_ms\": 120"))
  assert_true(dump.contains("\"flags\": \"K\""))

  let decoder = @libavformat.VideoDecoder::open(media.streams()[0])
  let mut frames = 0
  while true {
    match media.next_packet() {
      None => break
      Some(packet) => {
        for _ in decoder.decode(packet) {
          frames = frames + 1
        }
      }
    }
  }
  for _ in decoder.finish_video() {
    frames = frames + 1
  }
  assert_eq(frames, 4)
}
