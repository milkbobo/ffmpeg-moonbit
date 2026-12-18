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
fn with_palette(pixels : Bytes, palette : Bytes, format : String) -> Bytes {
  if format == "pal8" {
    pixels + palette
  } else {
    pixels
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
  } else if @format_decode.av_pcx_probe(data) > 0 {
    let image = require(@image.av_pcx_decode(data[:]))
    (image_info("pcx", image.width, image.height, image.pix_fmt), image.data[:])
  } else if data.has_prefix(b"GIF87a") || data.has_prefix(b"GIF89a") {
    let gif = require(@image.av_gif_open(data))
    let packets = gif.packets()
    guard !packets.is_empty() else { fail("restricted: GIF contains no frames") }
    let decoder = @image.gif_decoder_new()
    let pixels = require(decoder.decode(packets[0]))
    (image_info("gif", gif.width(), gif.height(), "bgra"), pixels[:])
  } else if data.has_prefix(b"\xff\xd8") {
    let image = require(@image.av_mjpeg_decode(data))
    let pixels : Array[Byte] = []
    for plane in image.planes { pixels.append(plane.to_array()) }
    let format = if @format_decode.av_jpegls_probe(data) > 0 { "jpegls" } else { "jpeg" }
    (
      image_info(format, image.width, image.height, image.pix_fmt),
      Bytes::from_array(pixels)[:],
    )
  } else if data.has_prefix(b"BM") {
    let image = require(@image.av_bmp_decode(data))
    let pixels = with_palette(image.pixels, image.palette, image.pix_fmt)
    (image_info("bmp", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"SDPX") || data.has_prefix(b"XPDS") {
    let image = require(@image.av_dpx_decode(data[:]))
    let pixels = image.data
    (image_info("dpx", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"\x01\xda") {
    let image = require(@image.av_sgi_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (image_info("sgi", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"\x59\xa6\x6a\x95") {
    let image = require(@image.av_sunrast_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (image_info("sunrast", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"II*\x00") || data.has_prefix(b"MM\x00*") {
    let image = require(@image.av_tiff_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (image_info("tiff", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"DDS ") {
    let image = require(@image.av_dds_decode(data[:]))
    let pixels = image.data()
    (
      image_info("dds", image.width(), image.height(), image.pix_fmt()),
      pixels[:],
    )
  } else if data.has_prefix(b"#?RADIANCE") || data.has_prefix(b"#?RGBE") {
    let image = require(@image.av_hdr_decode(data))
    (image_info("hdr", image.width, image.height, "gbrpf32le"), image.data[:])
  } else if data.has_prefix(b"\xff\x4f\xff\x51") ||
    data.has_prefix(b"\x00\x00\x00\x0cjP  \r\n\x87\n") {
    let image = require(@image.av_jpeg2000_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (
      image_info("jpeg2000", image.width, image.height, image.pix_fmt),
      pixels[:],
    )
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
    fail("restricted: unsupported image or integer PCM WAV input")
  }
}

///|
pub fn encode_image(
  format : String,
  pixel_format : String,
  width : Int32,
  height : Int32,
  data : Bytes,
  quality~ : Int32 = 85,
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
    "jpeg" | "mjpeg" =>
      require(
        @encoder.av_mjpeg_encode(
          width,
          height,
          data,
          format=pixel_format,
          quality=quality,
        ),
      )
    "bmp" => require(@encoder.av_bmp_encode(data, width, height, pixel_format))
    "pcx" =>
      require(
        @encoder.av_pcx_encode(width, height, data[:], format=pixel_format),
      )
    "dpx" =>
      require(
        @encoder.av_dpx_encode(width, height, data[:], format=pixel_format),
      )
    "tga" =>
      require(
        @encoder.av_targa_encode({
          width,
          height,
          pix_fmt: pixel_format,
          palette: b"",
          data,
        }),
      )
    "sunrast" =>
      require(
        @encoder.av_sunrast_encode({
          width,
          height,
          pix_fmt: pixel_format,
          palette: b"",
          data,
        }),
      )
    "sgi" =>
      require(
        @encoder.av_sgi_encode({
          width,
          height,
          pix_fmt: pixel_format,
          palette: b"",
          data,
        }),
      )
    "tiff" =>
      require(
        @encoder.av_tiff_encode({
          width,
          height,
          pix_fmt: pixel_format,
          palette: b"",
          data,
        }),
      )
    "pnm" =>
      require(
        @encoder.av_pnm_encode({
          width,
          height,
          pix_fmt: pixel_format,
          bit_depth: 8,
          data,
        }),
      )
    "hdr" => {
      guard pixel_format == "gbrpf32le" else {
        fail("restricted: Radiance HDR requires gbrpf32le")
      }
      require(@encoder.av_hdr_encode({ width, height, data, }))
    }
    _ => fail("restricted: unsupported output image format")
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

///|
pub fn convert_subtitles(
  data : Bytes,
  from : String,
  to : String,
) -> Bytes raise {
  let cues = match from {
    "srt" => require(@format_decode.av_srt_parse(data))
    "vtt" => require(@format_decode.av_webvtt_parse(data))
    _ => fail("restricted: input subtitle format must be srt or vtt")
  }
  let output = match to {
    "srt" => @format_encode.av_srt_write(cues)
    "vtt" => @format_encode.av_webvtt_write(cues)
    _ => fail("restricted: output subtitle format must be srt or vtt")
  }
  @utf8.encode(output)
}

///|
pub fn faststart(data : Bytes) -> Bytes raise {
  require(@format_encode.mp4_faststart(data))
}

///|
pub fn zlib_compress(data : Bytes) -> Bytes {
  @encoder.av_zlib_compress(data)
}

///|
pub fn zlib_decompress(data : Bytes, max_output : Int32) -> Bytes raise {
  guard max_output > 0 else {
    fail("restricted: output limit must be positive")
  }
  require(@image.inflate_zlib(data, max_output))
}

///|
pub fn wav_to_flac(input : Bytes) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(input))
  let width = wave.bits_per_sample / 8
  let samples = Array::makei(wave.samples.length() / width, i => {
    let pos = i * width
    if width == 1 {
      wave.samples[pos].to_int() - 128
    } else {
      let mut sample = 0
      for j in 0..<width {
        sample = sample | (wave.samples[pos + j].to_int() << (8 * j))
      }
      let shift = 32 - 8 * width
      sample << shift >> shift
    }
  })
  let encoded = require(
    @audio_encode.flac_encode(
      samples,
      wave.channels,
      wave.sample_rate,
      wave.bits_per_sample,
    ),
  )
  let out = b"fLaC\x80\x00\x00\x22".to_array()
  out.append(encoded.streaminfo.to_array())
  for packet in encoded.frames {
    out.append(packet.to_array())
  }
  Bytes::from_array(out)
}

///|
pub fn flac_to_wav(input : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_flac_decode(input))
  let width = (audio.bits + 7) / 8
  guard audio.samples.length() <= (0x7fffffff - 44) / width else {
    fail("restricted: decoded PCM exceeds WAV capacity")
  }
  let storage_bits = if audio.bits <= 16 { 16 } else { 32 }
  let pcm = Bytes::makei(audio.samples.length() * width, i => {
    let aligned = audio.samples[i / width] >> (storage_bits - width * 8)
    if width == 1 {
      (aligned + 128).to_byte()
    } else {
      (aligned >> (8 * (i % width))).to_byte()
    }
  })
  encode_wav(audio.channels, audio.sample_rate, width * 8, pcm)
}

///|
pub fn decode_ogg_theora_frame(data : Bytes, index : Int) -> (Json, Bytes) raise {
  guard index >= 0 else { fail("restricted: frame index must be nonnegative") }
  let stream = require(@format_decode.av_ogg_theora_open(data))
  let decoder = @theora.TheoraDecoder::new()
  decoder.parse_extradata(stream.extradata)
  guard decoder.is_initialized() && decoder.error_count() == 0 else {
    fail("restricted: invalid Theora headers")
  }
  let mut current = 0
  for packet in stream.packets {
    let frames = decoder.decode(packet.data)
    guard decoder.error_count() == 0 else {
      fail("restricted: Theora frame decoding failed")
    }
    for frame in frames {
      if current == index {
        let info : Json = {
          "format": "theora",
          "width": frame.width,
          "height": frame.height,
          "pixel_format": frame.pix_fmt,
          "frame_index": index,
          "fps_num": stream.fps_num,
          "fps_den": stream.fps_den,
          "keyframe": frame.keyframe,
        }
        return (info, frame.data)
      }
      current += 1
    }
  }
  fail("restricted: Theora frame index is outside the stream")
}

///|
/// Decode every frame of an Ogg/Theora stream in one pass. Returns the
/// stream summary (`format`, visible `width`/`height`, `pixel_format`,
/// `fps_num`/`fps_den`, `frame_count`) and each frame's tightly packed
/// planar Y/Cb/Cr bytes.
pub fn decode_ogg_theora_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let stream = require(@format_decode.av_ogg_theora_open(data))
  let decoder = @theora.TheoraDecoder::new()
  decoder.parse_extradata(stream.extradata)
  guard decoder.is_initialized() && decoder.error_count() == 0 else {
    fail("restricted: invalid Theora headers")
  }
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""
  for packet in stream.packets {
    let decoded = decoder.decode(packet.data)
    guard decoder.error_count() == 0 else {
      fail("restricted: Theora frame decoding failed")
    }
    for frame in decoded {
      width = frame.width
      height = frame.height
      pix_fmt = frame.pix_fmt
      frames.push(frame.data)
    }
  }
  guard !frames.is_empty() else {
    fail("restricted: Theora stream has no frames")
  }
  let info : Json = {
    "format": "theora",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "fps_num": stream.fps_num,
    "fps_den": stream.fps_den,
    "frame_count": frames.length(),
  }
  (info, frames)
}

///|
/// Decode an MPEG audio elementary stream to signed 16-bit WAV.
pub fn mpeg_audio_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_shared.av_mp3_open(data))
  let decoder = @audio_decode.new_mp3_decoder()
  let samples : Array[Byte] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    let pcm = require(decoder.decode_frame(data[start:start + frame.size].to_owned()))
    guard pcm.sample_rate == track.sample_rate && pcm.channels == track.channels else {
      fail("restricted: MPEG audio stream parameters change")
    }
    samples.append(pcm.pcm_bytes().to_array())
  }
  guard !samples.is_empty() else { fail("restricted: MPEG audio stream has no frames") }
  encode_wav(track.channels, track.sample_rate, 16, Bytes::from_array(samples))
}

///|
/// Decode an image with an explicitly specified format.
pub fn decode_image_as(data : Bytes, format : String) -> (Json, BytesView) raise {
  if format == "tga" {
    let image = require(@image.av_targa_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    return (image_info("tga", image.width, image.height, image.pix_fmt), pixels[:])
  }
  let (info, pixels) = decode(data)
  guard info is Object(fields) && fields.get("format") is Some(String(found)) && found == format else {
    fail("restricted: input does not match the selected image format")
  }
  (info, pixels)
}

///|
///|
/// Build a 16-bit WAV from decoded Vorbis channel planes (FFmpeg native
/// channel order). Shared by the Ogg and Matroska Vorbis entry points.
fn vorbis_planes_to_wav(
  planes : Array[Array[Double]],
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard planes.length() == channels && !planes.is_empty() else {
    fail("restricted: invalid Vorbis channel data")
  }
  let frames = planes[0].length()
  guard frames <= (0x7fffffff - 44) / (2 * channels) else {
    fail("restricted: decoded audio exceeds WAV capacity")
  }
  for plane in planes {
    guard plane.length() == frames else {
      fail("restricted: inconsistent Vorbis channel data")
    }
  }
  let pcm = Bytes::makei(frames * channels * 2, i => {
    let channel = (i / 2) % channels
    let frame = i / (2 * channels)
    let sample = (planes[channel][frame] * 32768.0)
      .round()
      .to_int()
      .clamp(min=-32768, max=32767)
    (sample >> (8 * (i % 2))).to_byte()
  })
  encode_wav(channels, sample_rate, 16, pcm)
}

///|
/// Decode a single Ogg Vorbis stream to signed 16-bit WAV.
pub fn ogg_vorbis_to_wav(data : Bytes) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_vorbis_open(data))
  let decoder = require(
    @audio_decode.vorbis_decoder_new(
      stream.id_header,
      stream.setup_header,
    ),
  )
  let planes = require(
    decoder.decode_stream_trimmed(
      stream.packets.map(packet => packet.data),
      stream.total_samples,
    ),
  )
  vorbis_planes_to_wav(planes, stream.channels, stream.sample_rate)
}
