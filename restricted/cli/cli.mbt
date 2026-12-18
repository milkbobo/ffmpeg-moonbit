///|
pub fn run() -> Unit raise {
  match @env.args()[:] {
    [_] | [_, "--help"] => {
      println("restricted probe INPUT")
      println("restricted decode INPUT OUTPUT.raw")
      println("restricted decode-video-frame INPUT.ogv INDEX OUTPUT.yuv")
      println(
        "restricted encode-image png|qoi|bmp|pcx|dpx|tga|sunrast|sgi|tiff|pnm|hdr PIX_FMT WIDTH HEIGHT INPUT.raw OUTPUT",
      )
      println("restricted encode-wav CHANNELS RATE BITS INPUT.pcm OUTPUT.wav")
      println("restricted convert-subtitles srt|vtt srt|vtt INPUT OUTPUT")
      println("restricted wav-to-flac INPUT.wav OUTPUT.flac")
      println("restricted flac-to-wav INPUT.flac OUTPUT.wav")
      println("restricted faststart INPUT.mp4 OUTPUT.mp4")
      println("restricted zlib-compress INPUT OUTPUT.zlib")
      println("restricted zlib-decompress MAX_BYTES INPUT.zlib OUTPUT")
    }
    [_, "probe", input] => {
      let (info, _) = @media.decode(@fs.read_file_to_bytes(input))
      println(info.stringify())
    }
    [_, "decode", input, output] => {
      let (info, raw) = @media.decode(@fs.read_file_to_bytes(input))
      @fs.write_bytes_to_file(output, raw.to_owned())
      println(info.stringify())
    }
    [_, "decode-video-frame", input, index, output] => {
      let (info, frame) = @media.decode_ogg_theora_frame(
        @fs.read_file_to_bytes(input), @string.parse_int(index),
      )
      @fs.write_bytes_to_file(output, frame)
      println(info.stringify())
    }
    [_, "encode-image", format, pixel_format, width, height, input, output] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(format, pixel_format, w, h, data)
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-wav", channels, rate, bits, input, output] => {
      let samples = @fs.read_file_to_bytes(input)
      let wave = @media.encode_wav(
        @string.parse_int(channels),
        @string.parse_int(rate),
        @string.parse_int(bits),
        samples,
      )
      @fs.write_bytes_to_file(output, wave)
    }
    [_, "convert-subtitles", from, to, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.convert_subtitles(@fs.read_file_to_bytes(input), from, to),
      )
    [_, "wav-to-flac", input, output] =>
      @fs.write_bytes_to_file(output, @media.wav_to_flac(@fs.read_file_to_bytes(input)))
    [_, "flac-to-wav", input, output] =>
      @fs.write_bytes_to_file(output, @media.flac_to_wav(@fs.read_file_to_bytes(input)))
    [_, "faststart", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.faststart(@fs.read_file_to_bytes(input)),
      )
    [_, "zlib-compress", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.zlib_compress(@fs.read_file_to_bytes(input)),
      )
    [_, "zlib-decompress", limit, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.zlib_decompress(
          @fs.read_file_to_bytes(input),
          @string.parse_int(limit),
        ),
      )
    _ => fail("restricted: invalid arguments; use --help")
  }
}
