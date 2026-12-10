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
pub fn decode(data : Bytes) -> (Json, BytesView) raise {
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
pub fn encode_image(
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
pub fn encode_wav(
  channels : Int32,
  rate : Int32,
  bits : Int32,
  data : Bytes,
) -> Bytes raise {
  let wave : @shared.PcmWave = {
    channels,
    sample_rate: rate,
    bits_per_sample: bits,
    samples: data[:],
  }
  require(@wav_encoder.pcm_wav_write(wave))
}
