///|
pub fn run() -> Unit raise {
  match @env.args()[:] {
    [_] | [_, "--help"] => {
      println("restricted probe INPUT")
      println("restricted decode INPUT OUTPUT.raw")
      println(
        "restricted encode-image png|qoi PIX_FMT WIDTH HEIGHT INPUT.raw OUTPUT",
      )
      println("restricted encode-wav CHANNELS RATE BITS INPUT.pcm OUTPUT.wav")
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
    _ => fail("restricted: invalid arguments; use --help")
  }
}
