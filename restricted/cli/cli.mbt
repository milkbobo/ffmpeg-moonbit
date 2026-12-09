///|
fn[T] require(result : Result[T, String]) -> T raise {
  match result {
    Ok(value) => value
    Err(message) => fail(message)
  }
}

///|
fn image_info(
  format : String,
  width : Int32,
  height : Int32,
  pixel_format : String,
) -> Json {
  {
    "format": format,
    "width": width,
    "height": height,
    "pixel_format": pixel_format,
  }
}

///|
fn restricted_decode(data : Bytes) -> (Json, BytesView) raise {
  if data.has_prefix(b"\x89PNG\r\n\x1a\n") {
    let image = require(@image.av_png_decode_ex(data, true))
    // Indexed PNG uses the codec's native layout: indices followed by RGBA.
    let pixels = if image.palette.length() == 0 {
      image.pixels
    } else {
      let bytes = image.pixels.to_array()
      bytes.append(image.palette.to_array()[:])
      Bytes::from_array(bytes)
    }
    (image_info("png", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"qoif") {
    let image = require(@image.av_qoi_decode(data))
    let pixels = image.data()
    (
      image_info("qoi", image.width(), image.height(), image.pix_fmt()),
      pixels[:],
    )
  } else if data.length() >= 2 &&
    data[0] == b'P' &&
    b'1' <= data[1] &&
    data[1] <= b'7' {
    let image = require(@image.av_pnm_decode(data))
    let pixels = image.data()
    (
      image_info("pnm", image.width(), image.height(), image.pix_fmt()),
      pixels[:],
    )
  } else if data.has_prefix(b"RIFF") &&
    data.length() >= 12 &&
    data[8:12] == b"WAVE"[:] {
    let wav = require(@wav.pcm_wav_read(data))
    let info : Json = {
      "format": "wav",
      "encoding": "pcm",
      "sample_rate": wav.sample_rate,
      "channels": wav.channels,
      "bits_per_sample": wav.bits_per_sample,
      "sample_frames": wav.samples.length() /
      (wav.channels * (wav.bits_per_sample / 8)),
    }
    (info, wav.samples)
  } else {
    fail(
      "restricted: supported inputs are PNG, QOI, PNM and RIFF/WAVE integer PCM",
    )
  }
}

///|
fn restricted_encode_image(
  format : String,
  pixel_format : String,
  width : Int32,
  height : Int32,
  data : Bytes,
) -> Bytes raise {
  match format {
    "png" =>
      require(@encoder.av_png_encode(width, height, data, format=pixel_format))
    "qoi" => {
      if pixel_format != "rgb24" && pixel_format != "rgba" {
        fail("restricted: QOI requires rgb24 or rgba")
      }
      let image : @shared.QoiImage = {
        width,
        height,
        pix_fmt: pixel_format,
        data,
      }
      require(@encoder.av_qoi_encode(image))
    }
    _ => fail("restricted: output image format must be png or qoi")
  }
}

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
      let (info, _) = restricted_decode(@fs.read_file_to_bytes(input))
      println(info.stringify())
    }
    [_, "decode", input, output] => {
      let (info, raw) = restricted_decode(@fs.read_file_to_bytes(input))
      @fs.write_bytes_to_file(output, raw.to_owned())
      println(info.stringify())
    }
    [_, "encode-image", format, pixel_format, width, height, input, output] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = restricted_encode_image(format, pixel_format, w, h, data)
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-wav", channels, rate, bits, input, output] => {
      let samples = @fs.read_file_to_bytes(input)
      let wave : @shared.PcmWave = {
        channels: @string.parse_int(channels),
        sample_rate: @string.parse_int(rate),
        bits_per_sample: @string.parse_int(bits),
        samples: samples[:],
      }
      @fs.write_bytes_to_file(output, require(@wav_encoder.pcm_wav_write(wave)))
    }
    _ => fail("restricted: invalid arguments; use --help")
  }
}
