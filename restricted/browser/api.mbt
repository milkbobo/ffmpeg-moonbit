///|
#export_name("ff_edition")
pub fn ff_edition() -> String {
  "restricted"
}

///|
fn media_bytes(data : String) -> Bytes {
  Bytes::makei(data.length(), i => (data[i].to_int() - 0x100).to_byte())
}

///|
fn media_string(data : Bytes) -> String {
  let out = StringBuilder()
  for byte in data {
    out.write_char((byte.to_int() + 0x100).unsafe_to_char())
  }
  out.to_string()
}

///|
fn media_error(code : String, message : String) -> String {
  let envelope : Json = {
    "ok": false,
    "error": { "code": code, "message": message },
  }
  envelope.stringify()
}

///|
fn wav_integer_codec(bits : Int32) -> String {
  match bits {
    8 => "pcm_u8"
    16 => "pcm_s16le"
    24 => "pcm_s24le"
    _ => "pcm_s32le"
  }
}

///|
fn audio_probe(
  format_name : String,
  codec : String,
  rate : Int32,
  channels : Int32,
  frames : Int64,
) -> String {
  let format : Json = {
    "format_name": format_name,
    "nb_streams": 1,
    "duration": frames.to_double() / rate.to_double(),
  }
  let stream : Json = {
    "index": 0,
    "codec_type": "audio",
    "codec_name": codec,
    "sample_rate": rate,
    "channels": channels,
    "has_extradata": false,
  }
  let envelope : Json = {
    "ok": true,
    "probe": { "format": format, "streams": [stream] },
  }
  envelope.stringify()
}

///|
#export_name("ff_probe")
pub fn ff_probe(data : String) -> String {
  let bytes = media_bytes(data)
  if bytes.has_prefix(@format_shared.w64_guid_riff) {
    return match @format_decode.w64_pcm_open(bytes) {
      Ok(track) =>
        audio_probe(
          "w64",
          track.codec,
          track.sample_rate,
          track.channels,
          track.total_samples,
        )
      Err(error) => media_error("DECODE_ERROR", error)
    }
  }
  match @wav_decode.pcm_wav_read(bytes) {
    Ok(wave) => {
      let frames = wave.samples.length() /
        (wave.channels * (wave.bits_per_sample / 8))
      audio_probe(
        "wav",
        wav_integer_codec(wave.bits_per_sample),
        wave.sample_rate,
        wave.channels,
        frames.to_int64(),
      )
    }
    Err(error) =>
      if bytes.has_prefix(b"RIFF") {
        media_error("DECODE_ERROR", error)
      } else {
        let (info, _) = @media.decode(bytes) catch {
          failure => return media_error("DECODE_ERROR", failure.to_string())
        }
        guard info is Object(fields) else {
          return media_error("DECODE_ERROR", "Missing image metadata")
        }
        guard (
            fields.get("format"),
            fields.get("width"),
            fields.get("height"),
            fields.get("pixel_format"),
          )
          is (Some(codec), Some(width), Some(height), Some(pixel_format)) else {
          return media_error("DECODE_ERROR", "Incomplete image metadata")
        }
        let stream : Json = {
          "index": 0,
          "codec_type": "video",
          "codec_name": codec,
          "width": width,
          "height": height,
          "pix_fmt": pixel_format,
        }
        let format : Json = {
          "format_name": codec,
          "nb_streams": 1,
          "duration": 0,
        }
        let envelope : Json = {
          "ok": true,
          "probe": { "format": format, "streams": [stream] },
        }
        envelope.stringify()
      }
  }
}

///|
#export_name("ff_decode")
pub fn ff_decode(data : String) -> String {
  let (info, bytes) = @media.decode(media_bytes(data)) catch {
    failure => return media_error("DECODE_ERROR", failure.to_string())
  }
  let envelope : Json = {
    "ok": true,
    "info": info,
    "data": media_string(bytes.to_owned()),
  }
  envelope.stringify()
}

///|
#export_name("ff_encode_image")
pub fn ff_encode_image(
  data : String,
  format : String,
  pixel_format : String,
  width : Int32,
  height : Int32,
) -> String {
  let bytes = @media.encode_image(
    format,
    pixel_format,
    width,
    height,
    media_bytes(data),
  ) catch {
    failure => return media_error("ENCODE_ERROR", failure.to_string())
  }
  let envelope : Json = { "ok": true, "data": media_string(bytes) }
  envelope.stringify()
}

///|
#export_name("ff_encode_wav")
pub fn ff_encode_wav(
  data : String,
  channels : Int32,
  rate : Int32,
  bits : Int32,
) -> String {
  let bytes = @media.encode_wav(channels, rate, bits, media_bytes(data)) catch {
    failure => return media_error("ENCODE_ERROR", failure.to_string())
  }
  let envelope : Json = { "ok": true, "data": media_string(bytes) }
  envelope.stringify()
}

///|
fn wav_sample_s16(samples : BytesView, offset : Int32, width : Int32) -> Int32 {
  if width == 1 {
    return (samples[offset].to_int() - 128) << 8
  }
  let high = samples[offset + width - 2].to_int() |
    (samples[offset + width - 1].to_int() << 8)
  let signed = high << 16 >> 16
  if width == 2 {
    return signed
  }
  let round_byte = samples[offset + width - 3].to_int()
  let tail_nonzero = width == 4 && samples[offset] != 0
  if round_byte > 128 ||
    (round_byte == 128 && (tail_nonzero || (signed & 1) != 0)) {
    (signed + 1).min(32767)
  } else {
    signed
  }
}

///|
/// Convert integer PCM RIFF/WAVE to a 16-bit WAV at the source rate.
#export_name("ff_decode_audio")
pub fn ff_decode_audio(data : String, rate : Int32) -> String {
  let wave = match @wav_decode.pcm_wav_read(media_bytes(data)) {
    Ok(value) => value
    Err(error) => return media_error("DECODE_ERROR", error)
  }
  if rate != 0 && rate != wave.sample_rate {
    return media_error(
      "UNSUPPORTED_OPERATION", "Restricted WAV export keeps the source sample rate",
    )
  }
  let width = wave.bits_per_sample / 8
  let count = wave.samples.length() / width
  guard count <= (0x7fffffff - 44) / 2 else {
    return media_error("DECODE_ERROR", "WAV exceeds RIFF capacity")
  }
  let pcm = if width == 2 {
    wave.samples
  } else {
    Bytes::makei(count * 2, i => {
      let sample = wav_sample_s16(wave.samples, i / 2 * width, width)
      (sample >> (i % 2 * 8)).to_byte()
    })[:]
  }
  let data = match
    @wav_encode.pcm_wav_write({ ..wave, samples: pcm, bits_per_sample: 16, }) {
    Ok(value) => value
    Err(error) => return media_error("DECODE_ERROR", error)
  }
  let envelope : Json = {
    "ok": true,
    "wav": media_string(data),
    "sample_rate": wave.sample_rate,
    "channels": wave.channels,
    "duration_seconds": (count / wave.channels).to_double() /
    wave.sample_rate.to_double(),
  }
  envelope.stringify()
}

///|
fn tool_output(data : Bytes) -> String {
  let result : Json = { "ok": true, "data": media_string(data) }
  result.stringify()
}

///|
#export_name("ff_convert_subtitles")
pub fn ff_convert_subtitles(
  data : String,
  from : String,
  to : String,
) -> String {
  tool_output(@media.convert_subtitles(media_bytes(data), from, to)) catch {
    error => media_error("SUBTITLE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_faststart")
pub fn ff_faststart(data : String) -> String {
  tool_output(@media.faststart(media_bytes(data))) catch {
    error => media_error("FASTSTART_ERROR", error.to_string())
  }
}

///|
#export_name("ff_zlib_compress")
pub fn ff_zlib_compress(data : String) -> String {
  tool_output(@media.zlib_compress(media_bytes(data)))
}

///|
#export_name("ff_zlib_decompress")
pub fn ff_zlib_decompress(data : String, max_output : Int32) -> String {
  tool_output(@media.zlib_decompress(media_bytes(data), max_output)) catch {
    error => media_error("ZLIB_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_flac")
pub fn ff_wav_to_flac(data : String) -> String {
  tool_output(@media.wav_to_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_flac_to_wav")
pub fn ff_flac_to_wav(data : String) -> String {
  tool_output(@media.flac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_decode_video_frame")
pub fn ff_decode_video_frame(data : String, index : Int) -> String {
  let (info, frame) = @media.decode_ogg_theora_frame(media_bytes(data), index) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  let result : Json = { "ok": true, "info": info, "data": media_string(frame) }
  result.stringify()
}
