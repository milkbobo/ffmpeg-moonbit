///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
  tags~ : Array[(String, String)] = [],
) -> String {
  let format : Json = if tags.is_empty() {
    {
      "format_name": format_name,
      "nb_streams": 1,
      "duration": frames.to_double() / rate.to_double(),
    }
  } else {
    {
      "format_name": format_name,
      "nb_streams": 1,
      "duration": frames.to_double() / rate.to_double(),
      "tags": @media.tags_json(tags),
    }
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
      Ok(track) => {
        let tags = @media.w64_read_tags(bytes) catch { _ => [] }
        audio_probe(
          "w64",
          track.codec,
          track.sample_rate,
          track.channels,
          track.total_samples,
          tags=tags,
        )
      }
      Err(error) => media_error("DECODE_ERROR", error)
    }
  }
  match @wav_decode.pcm_wav_read(bytes) {
    Ok(wave) => {
      let frames = wave.samples.length() /
        (wave.channels * (wave.bits_per_sample / 8))
      let tags = @media.wav_probe_tags(bytes) catch { _ => [] }
      audio_probe(
        "wav",
        wav_integer_codec(wave.bits_per_sample),
        wave.sample_rate,
        wave.channels,
        frames.to_int64(),
        tags=tags,
      )
    }
    Err(error) => {
      match @media.probe_media(bytes) {
        Some(result) => return result.stringify()
        None => ()
      }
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
  quality : Int32,
  compression : String,
  dpi : Int32,
  software : String,
  rle : Int32,
  palette : String,
) -> String {
  let bytes = @media.encode_image(
    format,
    pixel_format,
    width,
    height,
    media_bytes(data),
    quality=quality,
    compression=compression,
    dpi=dpi,
    software=software,
    rle=rle != 0,
    palette=media_bytes(palette),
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
  let data = match @media.pcm_wave_to_wav16(wave) {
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

///|
#export_name("ff_mpeg_audio_to_wav")
pub fn ff_mpeg_audio_to_wav(data : String) -> String {
  tool_output(@media.mpeg_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_decode_image_as")
pub fn ff_decode_image_as(data : String, format : String) -> String {
  let (info, pixels) = @media.decode_image_as(media_bytes(data), format) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  let result : Json = { "ok": true, "info": info, "data": media_string(pixels.to_owned()) }
  result.stringify()
}

///|
#export_name("ff_ogg_vorbis_to_wav")
pub fn ff_ogg_vorbis_to_wav(data : String) -> String {
  tool_output(@media.ogg_vorbis_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
fn frames_output(info : Json, frames : Array[Bytes]) -> String {
  let encoded : Array[Json] = []
  for frame in frames {
    encoded.push(Json::string(media_string(frame)))
  }
  let result : Json = { "ok": true, "info": info, "frames": Json::array(encoded) }
  result.stringify()
}

///|
#export_name("ff_decode_animation")
pub fn ff_decode_animation(data : String) -> String {
  let (info, frames) = @media.decode_animation(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_encode_apng")
pub fn ff_encode_apng(
  data : String,
  pixel_format : String,
  width : Int32,
  height : Int32,
  loop_count : Int32,
  delays : String,
) -> String {
  tool_output(
    @media.encode_apng_concat(
      media_bytes(data),
      pixel_format,
      width,
      height,
      loop_count,
      delays,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_encode_gif")
pub fn ff_encode_gif(
  data : String,
  width : Int32,
  height : Int32,
  loop_count : Int32,
  delays : String,
) -> String {
  tool_output(
    @media.encode_gif_concat(media_bytes(data), width, height, loop_count, delays),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_ogg_flac_to_wav")
pub fn ff_ogg_flac_to_wav(data : String) -> String {
  tool_output(@media.ogg_flac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_ogg_flac")
pub fn ff_wav_to_ogg_flac(data : String) -> String {
  tool_output(@media.wav_to_ogg_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_ogg_speex_to_wav")
pub fn ff_ogg_speex_to_wav(data : String) -> String {
  tool_output(@media.ogg_speex_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_ogg_vorbis")
pub fn ff_wav_to_ogg_vorbis(data : String) -> String {
  tool_output(@media.wav_to_ogg_vorbis(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_ogg_vorbis_opts")
pub fn ff_wav_to_ogg_vorbis_opts(data : String, quality : Int32) -> String {
  tool_output(@media.wav_to_ogg_vorbis(media_bytes(data), quality~)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_ogg_speex")
pub fn ff_wav_to_ogg_speex(data : String) -> String {
  tool_output(@media.wav_to_ogg_speex(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_ogg_speex_opts")
pub fn ff_wav_to_ogg_speex_opts(data : String, quality : Int32) -> String {
  tool_output(@media.wav_to_ogg_speex(media_bytes(data), quality~)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_w64_to_wav")
pub fn ff_w64_to_wav(data : String) -> String {
  tool_output(@media.w64_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_w64")
pub fn ff_wav_to_w64(data : String) -> String {
  tool_output(@media.wav_to_w64(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_aiff_to_wav")
pub fn ff_aiff_to_wav(data : String) -> String {
  tool_output(@media.aiff_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_aiff")
pub fn ff_wav_to_aiff(data : String) -> String {
  tool_output(@media.wav_to_aiff(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_au_to_wav")
pub fn ff_au_to_wav(data : String) -> String {
  tool_output(@media.au_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_au")
pub fn ff_wav_to_au(data : String) -> String {
  tool_output(@media.wav_to_au(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_y4m_decode")
pub fn ff_y4m_decode(data : String) -> String {
  let (info, frames) = @media.y4m_decode(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_y4m_encode")
pub fn ff_y4m_encode(
  data : String,
  pixel_format : String,
  width : Int32,
  height : Int32,
  fps_num : Int32,
  fps_den : Int32,
) -> String {
  tool_output(
    @media.y4m_encode_concat(
      media_bytes(data),
      pixel_format,
      width,
      height,
      fps_num,
      fps_den,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_ivf_decode")
pub fn ff_ivf_decode(data : String) -> String {
  let (info, frames) = @media.ivf_decode(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_ivf_encode")
pub fn ff_ivf_encode(
  codec : String,
  width : Int32,
  height : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
  pts_csv : String,
  packed : String,
) -> String {
  tool_output(
    @media.ivf_encode_packed(
      codec,
      width,
      height,
      time_base_num,
      time_base_den,
      pts_csv,
      media_bytes(packed),
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wavpack_to_wav")
pub fn ff_wavpack_to_wav(data : String) -> String {
  tool_output(@media.wavpack_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_tta_to_wav")
pub fn ff_tta_to_wav(data : String) -> String {
  tool_output(@media.tta_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_shorten_to_wav")
pub fn ff_shorten_to_wav(data : String) -> String {
  tool_output(@media.shorten_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_qoa_to_wav")
pub fn ff_qoa_to_wav(data : String) -> String {
  tool_output(@media.qoa_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_ape_to_wav")
pub fn ff_ape_to_wav(data : String) -> String {
  tool_output(@media.ape_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mpc7_to_wav")
pub fn ff_mpc7_to_wav(data : String) -> String {
  tool_output(@media.mpc7_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mpc8_to_wav")
pub fn ff_mpc8_to_wav(data : String) -> String {
  tool_output(@media.mpc8_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_alaw_to_wav")
pub fn ff_alaw_to_wav(data : String, channels : Int32, sample_rate : Int32) -> String {
  tool_output(@media.alaw_to_wav(media_bytes(data), channels, sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mulaw_to_wav")
pub fn ff_mulaw_to_wav(data : String, channels : Int32, sample_rate : Int32) -> String {
  tool_output(@media.mulaw_to_wav(media_bytes(data), channels, sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_alaw")
pub fn ff_wav_to_alaw(data : String) -> String {
  tool_output(@media.wav_to_alaw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mulaw")
pub fn ff_wav_to_mulaw(data : String) -> String {
  tool_output(@media.wav_to_mulaw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_g722_to_wav")
pub fn ff_g722_to_wav(data : String) -> String {
  tool_output(@media.g722_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_g722")
pub fn ff_wav_to_g722(data : String) -> String {
  tool_output(@media.wav_to_g722(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_g726_to_wav")
pub fn ff_g726_to_wav(
  data : String,
  bits : Int32,
  sample_rate : Int32,
  little_endian : Int32,
) -> String {
  tool_output(
    @media.g726_to_wav(media_bytes(data), bits, sample_rate, little_endian != 0),
  ) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_g726")
pub fn ff_wav_to_g726(data : String, bits : Int32, little_endian : Int32) -> String {
  tool_output(@media.wav_to_g726(media_bytes(data), bits, little_endian != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_gsm_to_wav")
pub fn ff_gsm_to_wav(data : String, sample_rate : Int32, wav49 : Int32) -> String {
  tool_output(@media.gsm_to_wav(media_bytes(data), sample_rate, wav49 != 0)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_gsm")
pub fn ff_wav_to_gsm(data : String, wav49 : Int32) -> String {
  tool_output(@media.wav_to_gsm(media_bytes(data), wav49 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_dfpwm_to_wav")
pub fn ff_dfpwm_to_wav(data : String, sample_rate : Int32) -> String {
  tool_output(@media.dfpwm_to_wav(media_bytes(data), sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_dfpwm")
pub fn ff_wav_to_dfpwm(data : String) -> String {
  tool_output(@media.wav_to_dfpwm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_sbc_to_wav")
pub fn ff_sbc_to_wav(data : String) -> String {
  tool_output(@media.sbc_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_sbc")
pub fn ff_wav_to_sbc(data : String, msbc : Int32) -> String {
  tool_output(@media.wav_to_sbc(media_bytes(data), msbc != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_aptx_to_wav")
pub fn ff_aptx_to_wav(data : String, sample_rate : Int32) -> String {
  tool_output(@media.aptx_to_wav(media_bytes(data), sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_aptx")
pub fn ff_wav_to_aptx(data : String) -> String {
  tool_output(@media.wav_to_aptx(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_s302m_to_wav")
pub fn ff_s302m_to_wav(data : String) -> String {
  tool_output(@media.s302m_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_s302m")
pub fn ff_wav_to_s302m(data : String, bits : Int32) -> String {
  tool_output(@media.wav_to_s302m(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_bluray_lpcm_to_wav")
pub fn ff_bluray_lpcm_to_wav(data : String) -> String {
  tool_output(@media.bluray_lpcm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_dvd_lpcm_to_wav")
pub fn ff_dvd_lpcm_to_wav(data : String) -> String {
  tool_output(@media.dvd_lpcm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_bluray_lpcm")
pub fn ff_wav_to_bluray_lpcm(data : String, bits : Int32) -> String {
  tool_output(@media.wav_to_bluray_lpcm(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_daud_to_wav")
pub fn ff_daud_to_wav(data : String, channels : Int32, sample_rate : Int32) -> String {
  tool_output(@media.daud_to_wav(media_bytes(data), channels, sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_daud")
pub fn ff_wav_to_daud(data : String) -> String {
  tool_output(@media.wav_to_daud(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_planar_s16le_to_wav")
pub fn ff_planar_s16le_to_wav(
  data : String,
  channels : Int32,
  sample_rate : Int32,
) -> String {
  tool_output(@media.planar_s16le_to_wav(media_bytes(data), channels, sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_planar_s16be_to_wav")
pub fn ff_planar_s16be_to_wav(
  data : String,
  channels : Int32,
  sample_rate : Int32,
) -> String {
  tool_output(@media.planar_s16be_to_wav(media_bytes(data), channels, sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_tta")
pub fn ff_wav_to_tta(data : String) -> String {
  tool_output(@media.wav_to_tta(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_wavpack")
pub fn ff_wav_to_wavpack(data : String) -> String {
  tool_output(@media.wav_to_wavpack(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_avi")
pub fn ff_wav_to_avi(data : String) -> String {
  tool_output(@media.wav_to_avi(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_avi_tagged")
pub fn ff_wav_to_avi_tagged(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.wav_to_avi_tagged(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_qoa")
pub fn ff_wav_to_qoa(data : String) -> String {
  tool_output(@media.wav_to_qoa(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_roq_dpcm_to_wav")
pub fn ff_roq_dpcm_to_wav(data : String, channels : Int32, sample_rate : Int32) -> String {
  tool_output(@media.roq_dpcm_to_wav(media_bytes(data), channels, sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_roq_dpcm")
pub fn ff_wav_to_roq_dpcm(data : String) -> String {
  tool_output(@media.wav_to_roq_dpcm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_adpcm_wav")
pub fn ff_wav_to_adpcm_wav(data : String, codec : String, block_size : Int32) -> String {
  tool_output(@media.wav_to_adpcm_wav(media_bytes(data), codec, block_size)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_adpcm_wav_to_wav")
pub fn ff_adpcm_wav_to_wav(data : String) -> String {
  tool_output(@media.adpcm_wav_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mp3")
pub fn ff_wav_to_mp3(data : String, bit_rate : Int32) -> String {
  tool_output(@media.wav_to_mp3(media_bytes(data), bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mp2")
pub fn ff_wav_to_mp2(data : String, bit_rate : Int32) -> String {
  tool_output(@media.wav_to_mp2(media_bytes(data), bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mlp_to_wav")
pub fn ff_mlp_to_wav(data : String) -> String {
  tool_output(@media.mlp_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_truehd_to_wav")
pub fn ff_truehd_to_wav(data : String) -> String {
  tool_output(@media.truehd_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_g7231_to_wav")
pub fn ff_g7231_to_wav(data : String) -> String {
  tool_output(@media.g7231_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_dsf_to_wav")
pub fn ff_dsf_to_wav(data : String) -> String {
  tool_output(@media.dsf_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_dff_to_wav")
pub fn ff_dff_to_wav(data : String) -> String {
  tool_output(@media.dff_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_h263_decode_frame")
pub fn ff_h263_decode_frame(data : String, index : Int) -> String {
  let (info, frame) = @media.h263_decode_frame(media_bytes(data), index) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  let result : Json = { "ok": true, "info": info, "data": media_string(frame) }
  result.stringify()
}

///|
#export_name("ff_h261_decode_frame")
pub fn ff_h261_decode_frame(data : String, index : Int) -> String {
  let (info, frame) = @media.h261_decode_frame(media_bytes(data), index) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  let result : Json = { "ok": true, "info": info, "data": media_string(frame) }
  result.stringify()
}

///|
#export_name("ff_voc_to_wav")
pub fn ff_voc_to_wav(data : String) -> String {
  tool_output(@media.voc_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_pvf_to_wav")
pub fn ff_pvf_to_wav(data : String) -> String {
  tool_output(@media.pvf_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_epaf_to_wav")
pub fn ff_epaf_to_wav(data : String) -> String {
  tool_output(@media.epaf_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_svx_to_wav")
pub fn ff_svx_to_wav(data : String) -> String {
  tool_output(@media.svx_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wsd_to_wav")
pub fn ff_wsd_to_wav(data : String) -> String {
  tool_output(@media.wsd_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_sds_to_wav")
pub fn ff_sds_to_wav(data : String) -> String {
  tool_output(@media.sds_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_swf_audio_to_wav")
pub fn ff_swf_audio_to_wav(data : String) -> String {
  tool_output(@media.swf_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_siff_audio_to_wav")
pub fn ff_siff_audio_to_wav(data : String) -> String {
  tool_output(@media.siff_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_lxf_audio_to_wav")
pub fn ff_lxf_audio_to_wav(data : String) -> String {
  tool_output(@media.lxf_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wsvqa_audio_to_wav")
pub fn ff_wsvqa_audio_to_wav(data : String) -> String {
  tool_output(@media.wsvqa_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_md5")
pub fn ff_md5(data : String) -> String {
  let result : Json = { "ok": true, "md5": @media.md5_hex(media_bytes(data)) }
  result.stringify()
}

///|
#export_name("ff_crc32")
pub fn ff_crc32(data : String) -> String {
  let result : Json = { "ok": true, "crc32": @media.crc32_hex(media_bytes(data)) }
  result.stringify()
}
///|
#export_name("ff_images_to_mp4")
pub fn ff_images_to_mp4(
  data : String,
  codec : String,
  width : Int,
  height : Int,
  frame_duration_ms : Int,
) -> String {
  let frames = data
  tool_output(@media.images_to_mp4(codec, width, height, media_bytes(frames), frame_duration_ms)) catch {
    error => media_error("MUX_ERROR", error.to_string())
  }
}

///|
#export_name("ff_images_to_mkv")
pub fn ff_images_to_mkv(
  data : String,
  codec : String,
  width : Int,
  height : Int,
  frame_duration_ms : Int,
) -> String {
  let frames = data
  tool_output(@media.images_to_mkv(codec, width, height, media_bytes(frames), frame_duration_ms)) catch {
    error => media_error("MUX_ERROR", error.to_string())
  }
}

///|
#export_name("ff_subtitles_to_mp4")
pub fn ff_subtitles_to_mp4(data : String, from : String, language : String) -> String {
  tool_output(@media.subtitles_to_mp4(media_bytes(data), from, language)) catch {
    error => media_error("MUX_ERROR", error.to_string())
  }
}

///|
#export_name("ff_subtitles_to_mkv")
pub fn ff_subtitles_to_mkv(data : String, from : String, language : String) -> String {
  tool_output(@media.subtitles_to_mkv(media_bytes(data), from, language)) catch {
    error => media_error("MUX_ERROR", error.to_string())
  }
}
///|
#export_name("ff_aea_to_wav")
pub fn ff_aea_to_wav(data : String) -> String {
  tool_output(@media.aea_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wma")
pub fn ff_wav_to_wma(data : String, version : Int, bit_rate : Int) -> String {
  tool_output(@media.wav_to_wma(media_bytes(data), version, bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_xwma_to_wav")
pub fn ff_xwma_to_wav(data : String) -> String {
  tool_output(@media.xwma_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_xwma_to_mkv")
pub fn ff_xwma_to_mkv(data : String) -> String {
  tool_output(@media.xwma_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_wma")
pub fn ff_wav_to_mkv_wma(
  data : String,
  version : Int,
  bit_rate : Int,
) -> String {
  tool_output(@media.wav_to_mkv_wma(media_bytes(data), version, bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_wma_to_wav")
pub fn ff_mkv_wma_to_wav(data : String) -> String {
  tool_output(@media.mkv_wma_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_alac_to_wav")
pub fn ff_caf_alac_to_wav(data : String) -> String {
  tool_output(@media.caf_alac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_ima4_to_wav")
pub fn ff_caf_ima4_to_wav(data : String) -> String {
  tool_output(@media.caf_ima4_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_pcm_to_wav")
pub fn ff_caf_pcm_to_wav(data : String) -> String {
  tool_output(@media.caf_pcm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_alac")
pub fn ff_wav_to_caf_alac(data : String) -> String {
  tool_output(@media.wav_to_caf_alac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_pcm")
pub fn ff_wav_to_caf_pcm(data : String) -> String {
  tool_output(@media.wav_to_caf_pcm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_swf")
pub fn ff_wav_to_swf(
  data : String,
  bit_rate : Int32,
  avm2 : Int32,
) -> String {
  tool_output(@media.wav_to_swf(media_bytes(data), bit_rate, avm2 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_lxf")
pub fn ff_wav_to_lxf(data : String) -> String {
  tool_output(@media.wav_to_lxf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ircam_to_wav")
pub fn ff_ircam_to_wav(data : String) -> String {
  tool_output(@media.ircam_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_sox_to_wav")
pub fn ff_sox_to_wav(data : String) -> String {
  tool_output(@media.sox_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_sphere_to_wav")
pub fn ff_sphere_to_wav(data : String) -> String {
  tool_output(@media.sphere_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_avr_to_wav")
pub fn ff_avr_to_wav(data : String) -> String {
  tool_output(@media.avr_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wve_to_wav")
pub fn ff_wve_to_wav(data : String) -> String {
  tool_output(@media.wve_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_ircam")
pub fn ff_wav_to_ircam(data : String, codec : String) -> String {
  tool_output(@media.wav_to_ircam(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_sox")
pub fn ff_wav_to_sox(data : String, big_endian : Int32) -> String {
  tool_output(@media.wav_to_sox(media_bytes(data), big_endian != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_sphere")
pub fn ff_wav_to_sphere(data : String, codec : String) -> String {
  tool_output(@media.wav_to_sphere(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wve")
pub fn ff_wav_to_wve(data : String) -> String {
  tool_output(@media.wav_to_wve(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mmf_to_wav")
pub fn ff_mmf_to_wav(data : String) -> String {
  tool_output(@media.mmf_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_msnsiren_to_wav")
pub fn ff_msnsiren_to_wav(data : String) -> String {
  tool_output(@media.msnsiren_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ra144_to_wav")
pub fn ff_ra144_to_wav(data : String, sample_rate : Int32) -> String {
  tool_output(@media.ra144_to_wav(media_bytes(data), sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ra288_to_wav")
pub fn ff_ra288_to_wav(data : String, sample_rate : Int32) -> String {
  tool_output(@media.ra288_to_wav(media_bytes(data), sample_rate)) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_atrac3_to_wav")
pub fn ff_atrac3_to_wav(data : String) -> String {
  tool_output(@media.atrac3_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_oma_atrac3_to_wav")
pub fn ff_oma_atrac3_to_wav(data : String) -> String {
  tool_output(@media.oma_atrac3_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_oma_to_wav")
pub fn ff_oma_to_wav(data : String) -> String {
  tool_output(@media.oma_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_realmedia_atrac3_to_wav")
pub fn ff_realmedia_atrac3_to_wav(data : String) -> String {
  tool_output(@media.realmedia_atrac3_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_realmedia_ra144_to_wav")
pub fn ff_realmedia_ra144_to_wav(data : String) -> String {
  tool_output(@media.realmedia_ra144_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_rm")
pub fn ff_wav_to_rm(data : String) -> String {
  tool_output(@media.wav_to_rm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_sol_to_wav")
pub fn ff_sol_to_wav(data : String) -> String {
  tool_output(@media.sol_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_apc_to_wav")
pub fn ff_apc_to_wav(data : String) -> String {
  tool_output(@media.apc_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_maud_to_wav")
pub fn ff_maud_to_wav(data : String) -> String {
  tool_output(@media.maud_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_derf_to_wav")
pub fn ff_derf_to_wav(data : String) -> String {
  tool_output(@media.derf_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wady_to_wav")
pub fn ff_wady_to_wav(data : String) -> String {
  tool_output(@media.wady_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_flac_to_mkv")
pub fn ff_flac_to_mkv(data : String) -> String {
  tool_output(@media.flac_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_flac_to_mov")
pub fn ff_flac_to_mov(data : String) -> String {
  tool_output(@media.flac_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_flac")
pub fn ff_wav_to_mkv_flac(data : String) -> String {
  tool_output(@media.wav_to_mkv_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_vorbis_to_mkv")
pub fn ff_vorbis_to_mkv(data : String) -> String {
  tool_output(@media.vorbis_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_vorbis")
pub fn ff_wav_to_mkv_vorbis(data : String) -> String {
  tool_output(@media.wav_to_mkv_vorbis(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mp3_to_mkv")
pub fn ff_mp3_to_mkv(data : String) -> String {
  tool_output(@media.mp3_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_mp3")
pub fn ff_wav_to_mkv_mp3(data : String, bit_rate : Int32) -> String {
  tool_output(@media.wav_to_mkv_mp3(media_bytes(data), bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mp2_to_mkv")
pub fn ff_mp2_to_mkv(data : String) -> String {
  tool_output(@media.mp2_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_mp2")
pub fn ff_wav_to_mkv_mp2(data : String, bit_rate : Int32) -> String {
  tool_output(@media.wav_to_mkv_mp2(media_bytes(data), bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_speex_to_mkv")
pub fn ff_speex_to_mkv(data : String) -> String {
  tool_output(@media.speex_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_tta_to_mkv")
pub fn ff_tta_to_mkv(data : String) -> String {
  tool_output(@media.tta_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_tta")
pub fn ff_wav_to_mkv_tta(data : String) -> String {
  tool_output(@media.wav_to_mkv_tta(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wavpack_to_mkv")
pub fn ff_wavpack_to_mkv(data : String) -> String {
  tool_output(@media.wavpack_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_wavpack")
pub fn ff_wav_to_mkv_wavpack(data : String) -> String {
  tool_output(@media.wav_to_mkv_wavpack(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_alac")
pub fn ff_wav_to_mkv_alac(data : String) -> String {
  tool_output(@media.wav_to_mkv_alac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mkv_pcm")
pub fn ff_wav_to_mkv_pcm(data : String) -> String {
  tool_output(@media.wav_to_mkv_pcm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mp3_vbr")
pub fn ff_wav_to_mp3_vbr(data : String, quality : Int32) -> String {
  tool_output(@media.wav_to_mp3_vbr(media_bytes(data), quality)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mp3_vbr_tagged")
pub fn ff_wav_to_mp3_vbr_tagged(
  data : String,
  quality : Int32,
  xing : Int32,
  title : String,
  artist : String,
  album : String,
) -> String {
  tool_output(
    @media.wav_to_mp3_vbr_tagged(
      media_bytes(data), quality, xing != 0, title, artist, album,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mp3_tagged")
pub fn ff_wav_to_mp3_tagged(
  data : String,
  bit_rate : Int32,
  xing : Int32,
  title : String,
  artist : String,
  album : String,
) -> String {
  tool_output(
    @media.wav_to_mp3_tagged(
      media_bytes(data), bit_rate, xing != 0, title, artist, album,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_flac_set_tags")
pub fn ff_flac_set_tags(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.flac_set_tags(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mp3_set_tags")
pub fn ff_mp3_set_tags(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.mp3_set_tags(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mp3_set_id3v1")
pub fn ff_mp3_set_id3v1(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.mp3_set_id3v1(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_add_tags")
pub fn ff_mkv_add_tags(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.mkv_add_tags(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_set_tags")
pub fn ff_mkv_set_tags(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.mkv_set_tags(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wavpack_read_tags")
pub fn ff_wavpack_read_tags(data : String) -> String {
  let tags = @media.wavpack_read_tags(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_wavpack_set_tags")
pub fn ff_wavpack_set_tags(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.wavpack_set_tags(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_wavpack_tagged")
pub fn ff_wav_to_wavpack_tagged(data : String, tags_text : String) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(@media.wav_to_wavpack_tagged(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
fn tags_nul_parse(text : String) -> Array[(String, String)] raise {
  let out : Array[(String, String)] = []
  if text != "" {
    for entry in text.split("\u{0}") {
      let line = entry.to_owned()
      match line.split_once("=") {
        Some((key, value)) => out.push((key.to_owned(), value.to_owned()))
        None => fail("invalid tag entry")
      }
    }
  }
  out
}

///|
#export_name("ff_ogg_theora_remux")
pub fn ff_ogg_theora_remux(
  data : String,
  tags_text : String,
  replace_tags : Int32,
) -> String {
  let tags : Array[(String, String)]? = if replace_tags != 0 {
    Some(
      tags_nul_parse(tags_text) catch {
        error => return media_error("ENCODE_ERROR", error.to_string())
      },
    )
  } else {
    None
  }
  tool_output(@media.ogg_theora_remux(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_set_tags")
pub fn ff_wav_set_tags(
  data : String,
  title : String,
  artist : String,
  album : String,
  comment : String,
  date : String,
  genre : String,
  copyright : String,
  language : String,
  track : String,
  encoder : String,
  encoded_by : String,
  timecode : String,
) -> String {
  tool_output(
    @media.wav_set_tags(media_bytes(data), [
      ("title", title),
      ("artist", artist),
      ("album", album),
      ("comment", comment),
      ("date", date),
      ("genre", genre),
      ("copyright", copyright),
      ("language", language),
      ("track", track),
      ("encoder", encoder),
      ("encoded_by", encoded_by),
      ("timecode", timecode),
    ]),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_read_bext")
pub fn ff_wav_read_bext(data : String) -> String {
  let bext = @media.wav_read_bext(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  let value : Json = match bext {
    Some(b) => @media.wav_bext_json(b)
    None => null
  }
  let result : Json = { "ok": true, "bext": value }
  result.stringify()
}

///|
#export_name("ff_wav_set_bext")
pub fn ff_wav_set_bext(
  data : String,
  description : String,
  originator : String,
  originator_reference : String,
  origination_date : String,
  origination_time : String,
  time_reference : String,
  umid : String,
  coding_history : String,
  remove : Int32,
) -> String {
  let bytes = media_bytes(data)
  if remove != 0 {
    return tool_output(@media.wav_remove_bext(bytes)) catch {
      error => media_error("ENCODE_ERROR", error.to_string())
    }
  }
  tool_output(
    @media.wav_set_bext_strings(
      bytes,
      description,
      originator,
      originator_reference,
      origination_date,
      origination_time,
      time_reference,
      umid,
      coding_history,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}


///|
#export_name("ff_decode_video_frames")
pub fn ff_decode_video_frames(data : String) -> String {
  let (info, frames) = @media.decode_ogg_theora_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_h263_decode_frames")
pub fn ff_h263_decode_frames(data : String) -> String {
  let (info, frames) = @media.h263_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_h261_decode_frames")
pub fn ff_h261_decode_frames(data : String) -> String {
  let (info, frames) = @media.h261_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_ogg_vorbis_remux")
pub fn ff_ogg_vorbis_remux(
  data : String,
  tags_text : String,
  replace_tags : Int32,
) -> String {
  let tags : Array[(String, String)]? = if replace_tags != 0 {
    Some(
      tags_nul_parse(tags_text) catch {
        error => return media_error("ENCODE_ERROR", error.to_string())
      },
    )
  } else {
    None
  }
  tool_output(@media.ogg_vorbis_remux(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_sbc_opts")
pub fn ff_wav_to_sbc_opts(
  data : String,
  msbc : Int32,
  bit_rate : Int32,
  max_delay : Int32,
  bitpool : Int32,
) -> String {
  tool_output(
    @media.wav_to_sbc(
      media_bytes(data),
      msbc != 0,
      bit_rate=bit_rate,
      max_delay=max_delay,
      bitpool=bitpool,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_image2_split")
pub fn ff_image2_split(data : String, codec : String) -> String {
  let (info, frames) = @media.image2_split(media_bytes(data), codec) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}

///|
#export_name("ff_flac_to_ogg_flac")
pub fn ff_flac_to_ogg_flac(data : String) -> String {
  tool_output(@media.flac_to_ogg_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
fn tags_output(tags : Array[(String, String)]) -> String {
  let result : Json = { "ok": true, "tags": @media.tags_json(tags) }
  result.stringify()
}

///|
#export_name("ff_w64_set_tags")
pub fn ff_w64_set_tags(
  data : String,
  title : String,
  artist : String,
  album : String,
  comment : String,
  date : String,
  genre : String,
  copyright : String,
  language : String,
  track : String,
  encoder : String,
  encoded_by : String,
  timecode : String,
) -> String {
  tool_output(
    @media.w64_set_tags(media_bytes(data), [
      ("title", title),
      ("artist", artist),
      ("album", album),
      ("comment", comment),
      ("date", date),
      ("genre", genre),
      ("copyright", copyright),
      ("language", language),
      ("track", track),
      ("encoder", encoder),
      ("encoded_by", encoded_by),
      ("timecode", timecode),
    ]),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_w64_read_tags")
pub fn ff_w64_read_tags(data : String) -> String {
  let tags = @media.w64_read_tags(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_wav_read_tags")
pub fn ff_wav_read_tags(data : String) -> String {
  let tags = @media.wav_read_tags(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_mp3_read_tags")
pub fn ff_mp3_read_tags(data : String) -> String {
  let tags = @media.mp3_read_tags(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_mp3_read_id3v1")
pub fn ff_mp3_read_id3v1(data : String) -> String {
  let tags = @media.mp3_read_id3v1(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_flac_read_tags")
pub fn ff_flac_read_tags(data : String) -> String {
  let tags = @media.flac_read_tags(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_mkv_read_tags")
pub fn ff_mkv_read_tags(data : String) -> String {
  let tags = @media.mkv_read_tags(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  tags_output(tags)
}

///|
#export_name("ff_wav_to_swf_adpcm")
pub fn ff_wav_to_swf_adpcm(data : String, avm2 : Int32) -> String {
  tool_output(@media.wav_to_swf_adpcm(media_bytes(data), avm2 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mp4_alac_to_wav")
pub fn ff_mp4_alac_to_wav(data : String) -> String {
  tool_output(@media.mp4_alac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mov_ima4_to_wav")
pub fn ff_mov_ima4_to_wav(data : String) -> String {
  tool_output(@media.mov_ima4_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_alac_to_wav")
pub fn ff_mkv_alac_to_wav(data : String) -> String {
  tool_output(@media.mkv_alac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_flac_to_wav")
pub fn ff_mkv_flac_to_wav(data : String) -> String {
  tool_output(@media.mkv_flac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_vorbis_to_wav")
pub fn ff_mkv_vorbis_to_wav(data : String) -> String {
  tool_output(@media.mkv_vorbis_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_mp3_to_wav")
pub fn ff_mkv_mp3_to_wav(data : String) -> String {
  tool_output(@media.mkv_mp3_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_mpeg_audio_to_wav")
pub fn ff_mkv_mpeg_audio_to_wav(data : String) -> String {
  tool_output(@media.mkv_mpeg_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_speex_to_wav")
pub fn ff_mkv_speex_to_wav(data : String) -> String {
  tool_output(@media.mkv_speex_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_tta_to_wav")
pub fn ff_mkv_tta_to_wav(data : String) -> String {
  tool_output(@media.mkv_tta_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_wavpack_to_wav")
pub fn ff_mkv_wavpack_to_wav(data : String) -> String {
  tool_output(@media.mkv_wavpack_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_pcm_to_wav")
pub fn ff_mkv_pcm_to_wav(data : String) -> String {
  tool_output(@media.mkv_pcm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_pcm_to_caf")
pub fn ff_mkv_pcm_to_caf(data : String) -> String {
  tool_output(@media.mkv_pcm_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_pcm_to_mov")
pub fn ff_mkv_pcm_to_mov(data : String) -> String {
  tool_output(@media.mkv_pcm_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_pcm_to_aiff")
pub fn ff_mkv_pcm_to_aiff(data : String) -> String {
  tool_output(@media.mkv_pcm_to_aiff(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wma_to_wav")
pub fn ff_wma_to_wav(data : String) -> String {
  tool_output(@media.wma_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wmavoice_to_wav")
pub fn ff_wmavoice_to_wav(data : String) -> String {
  tool_output(@media.wmavoice_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wmapro_to_wav")
pub fn ff_wmapro_to_wav(data : String) -> String {
  tool_output(@media.wmapro_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wmalossless_to_wav")
pub fn ff_wmalossless_to_wav(data : String) -> String {
  tool_output(@media.wmalossless_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wmv_decode_frames")
pub fn ff_wmv_decode_frames(data : String) -> String {
  let (info, frames) = @media.wmv_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_mov_decode_frames")
pub fn ff_mov_decode_frames(data : String) -> String {
  let (info, frames) = @media.mov_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_avi_decode_frames")
pub fn ff_avi_decode_frames(data : String) -> String {
  let (info, frames) = @media.avi_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_rm_decode_frames")
pub fn ff_rm_decode_frames(data : String) -> String {
  let (info, frames) = @media.realmedia_video_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_dv_decode_frames")
pub fn ff_dv_decode_frames(data : String) -> String {
  let (info, frames) = @media.dv_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_flv_decode_frames")
pub fn ff_flv_decode_frames(data : String) -> String {
  let (info, frames) = @media.flv_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_mpeg4_decode_frames")
pub fn ff_mpeg4_decode_frames(data : String) -> String {
  let (info, frames) = @media.mpeg4_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_ffv1_decode_frames")
pub fn ff_ffv1_decode_frames(data : String) -> String {
  let (info, frames) = @media.ffv1_mkv_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_ffv1_y4m_to_mkv")
pub fn ff_ffv1_y4m_to_mkv(
  data : String,
  version : Int,
  coder : Int,
  gop_size : Int,
  two_pass : Int,
) -> String {
  tool_output(
    @media.ffv1_y4m_to_mkv(
      media_bytes(data),
      options={ version, ac: coder, gop_size },
      two_pass=two_pass != 0,
    ),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ffv1_raw_to_mkv")
pub fn ff_ffv1_raw_to_mkv(
  data : String,
  pix_fmt : String,
  width : Int,
  height : Int,
  fps_num : Int,
  fps_den : Int,
  coder : Int,
  gop_size : Int,
  two_pass : Int,
) -> String {
  tool_output(@media.ffv1_raw_to_mkv(
    media_bytes(data), pix_fmt, width, height, fps_num, fps_den,
    coder~, gop_size~, two_pass=two_pass != 0,
  )) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_siff_decode_frames")
pub fn ff_siff_decode_frames(data : String) -> String {
  let (info, frames) = @media.siff_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_lxf_decode_frames")
pub fn ff_lxf_decode_frames(data : String) -> String {
  let (info, frames) = @media.lxf_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_wsvqa_decode_frames")
pub fn ff_wsvqa_decode_frames(data : String) -> String {
  let (info, frames) = @media.wsvqa_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_argb_to_lxf")
pub fn ff_argb_to_lxf(data : String, width : Int, height : Int, wav : String) -> String {
  let wav = if wav == "" { None } else { Some(media_bytes(wav)) }
  tool_output(@media.argb_to_lxf(media_bytes(data), width, height, wav?)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_lxf_decode_argb_frames")
pub fn ff_lxf_decode_argb_frames(data : String, width : Int, height : Int) -> String {
  let (info, frames) = @media.lxf_decode_argb_frames(media_bytes(data), width, height) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_mjpeg_decode_frames")
pub fn ff_mjpeg_decode_frames(data : String) -> String {
  let (info, frames) = @media.mjpeg_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_tiff_decode_pages")
pub fn ff_tiff_decode_pages(data : String) -> String {
  let (info, frames) = @media.tiff_decode_pages(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_mpeg4_to_mkv")
pub fn ff_mpeg4_to_mkv(data : String) -> String {
  tool_output(@media.mpeg4_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_decode_frames")
pub fn ff_mkv_decode_frames(data : String) -> String {
  let (info, frames) = @media.mkv_decode_frames(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  frames_output(info, frames)
}
///|
#export_name("ff_ivf_to_webm")
pub fn ff_ivf_to_webm(data : String) -> String {
  tool_output(@media.ivf_to_webm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_aiff_ima4")
pub fn ff_wav_to_aiff_ima4(data : String) -> String {
  tool_output(@media.wav_to_aiff_ima4(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_ima4")
pub fn ff_wav_to_caf_ima4(data : String) -> String {
  tool_output(@media.wav_to_caf_ima4(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_webm_to_ivf")
pub fn ff_webm_to_ivf(data : String) -> String {
  tool_output(@media.webm_to_ivf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_to_m4v")
pub fn ff_mkv_to_m4v(data : String) -> String {
  tool_output(@media.mkv_to_m4v(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_to_mjpeg")
pub fn ff_mkv_to_mjpeg(data : String) -> String {
  tool_output(@media.mkv_to_mjpeg(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mjpeg_to_mkv")
pub fn ff_mjpeg_to_mkv(data : String, frame_duration_ms : Int) -> String {
  tool_output(@media.mjpeg_to_mkv(media_bytes(data), frame_duration_ms)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mjpeg_to_avi")
pub fn ff_mjpeg_to_avi(data : String, frame_duration_ms : Int) -> String {
  tool_output(@media.mjpeg_to_avi(media_bytes(data), frame_duration_ms)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mpeg4_to_avi")
pub fn ff_mpeg4_to_avi(data : String) -> String {
  tool_output(@media.mpeg4_to_avi(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mjpeg_to_lxf")
pub fn ff_mjpeg_to_lxf(data : String) -> String {
  tool_output(@media.mjpeg_to_lxf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_dv_to_lxf")
pub fn ff_dv_to_lxf(data : String) -> String {
  tool_output(@media.dv_to_lxf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_dv_to_avi")
pub fn ff_dv_to_avi(data : String) -> String {
  tool_output(@media.dv_to_avi(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mpeg_to_lxf")
pub fn ff_mpeg_to_lxf(data : String) -> String {
  tool_output(@media.mpeg_to_lxf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mpeg_to_avi")
pub fn ff_mpeg_to_avi(data : String) -> String {
  tool_output(@media.mpeg_to_avi(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mpeg_to_mkv")
pub fn ff_mpeg_to_mkv(data : String) -> String {
  tool_output(@media.mpeg_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_video_to_lxf")
pub fn ff_wav_video_to_lxf(data : String, video : String) -> String {
  tool_output(@media.wav_video_to_lxf(media_bytes(data), media_bytes(video))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_video_to_avi")
pub fn ff_wav_video_to_avi(
  data : String,
  video : String,
  tags_text : String,
) -> String {
  let tags = tags_nul_parse(tags_text) catch {
    error => return media_error("ENCODE_ERROR", error.to_string())
  }
  tool_output(
    @media.wav_video_to_avi_tagged(media_bytes(data), media_bytes(video), tags),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_to_png")
pub fn ff_mkv_to_png(data : String) -> String {
  tool_output(@media.mkv_to_png(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_png_to_mkv")
pub fn ff_png_to_mkv(data : String, frame_duration_ms : Int) -> String {
  tool_output(@media.png_to_mkv(media_bytes(data), frame_duration_ms)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_aiff_adp4")
pub fn ff_wav_to_aiff_adp4(data : String) -> String {
  tool_output(@media.wav_to_aiff_adp4(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ogg_speex_remux")
pub fn ff_ogg_speex_remux(
  data : String,
  tags_text : String,
  replace_tags : Int32,
) -> String {
  let tags : Array[(String, String)]? = if replace_tags != 0 {
    Some(
      tags_nul_parse(tags_text) catch {
        error => return media_error("ENCODE_ERROR", error.to_string())
      },
    )
  } else {
    None
  }
  tool_output(@media.ogg_speex_remux(media_bytes(data), tags)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ogg_flac_to_flac")
pub fn ff_ogg_flac_to_flac(data : String) -> String {
  tool_output(@media.ogg_flac_to_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ogg_flac_to_mkv")
pub fn ff_ogg_flac_to_mkv(data : String) -> String {
  tool_output(@media.ogg_flac_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_ogg_flac_to_mov")
pub fn ff_ogg_flac_to_mov(data : String) -> String {
  tool_output(@media.ogg_flac_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_flac_to_flac")
pub fn ff_mkv_flac_to_flac(data : String) -> String {
  tool_output(@media.mkv_flac_to_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_flac_to_ogg_flac")
pub fn ff_mkv_flac_to_ogg_flac(data : String) -> String {
  tool_output(@media.mkv_flac_to_ogg_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_flac_to_mov")
pub fn ff_mkv_flac_to_mov(data : String) -> String {
  tool_output(@media.mkv_flac_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_vorbis_to_ogg")
pub fn ff_mkv_vorbis_to_ogg(data : String) -> String {
  tool_output(@media.mkv_vorbis_to_ogg(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_wavpack_to_wavpack")
pub fn ff_mkv_wavpack_to_wavpack(data : String) -> String {
  tool_output(@media.mkv_wavpack_to_wavpack(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_tta_to_tta")
pub fn ff_mkv_tta_to_tta(data : String) -> String {
  tool_output(@media.mkv_tta_to_tta(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_mpeg_audio_to_raw")
pub fn ff_mkv_mpeg_audio_to_raw(data : String) -> String {
  tool_output(@media.mkv_mpeg_audio_to_raw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_speex_to_ogg")
pub fn ff_mkv_speex_to_ogg(data : String) -> String {
  tool_output(@media.mkv_speex_to_ogg(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_alac_to_caf")
pub fn ff_mkv_alac_to_caf(data : String) -> String {
  tool_output(@media.mkv_alac_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_aiff_g711")
pub fn ff_wav_to_aiff_g711(data : String, mulaw : Int32) -> String {
  tool_output(@media.wav_to_aiff_g711(media_bytes(data), mulaw != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_aiff_g722")
pub fn ff_wav_to_aiff_g722(data : String) -> String {
  tool_output(@media.wav_to_aiff_g722(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_aiff_g726le")
pub fn ff_wav_to_aiff_g726le(data : String) -> String {
  tool_output(@media.wav_to_aiff_g726le(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_aiff_gsm")
pub fn ff_wav_to_aiff_gsm(data : String) -> String {
  tool_output(@media.wav_to_aiff_gsm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mp4_alac_to_caf")
pub fn ff_mp4_alac_to_caf(data : String) -> String {
  tool_output(@media.mp4_alac_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_ima4_to_caf")
pub fn ff_mov_ima4_to_caf(data : String) -> String {
  tool_output(@media.mov_ima4_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_m4a_alac")
pub fn ff_wav_to_m4a_alac(data : String) -> String {
  tool_output(@media.wav_to_m4a_alac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_alac_to_m4a")
pub fn ff_caf_alac_to_m4a(data : String) -> String {
  tool_output(@media.caf_alac_to_m4a(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_alac_to_mkv")
pub fn ff_caf_alac_to_mkv(data : String) -> String {
  tool_output(@media.caf_alac_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_ima4_to_mov")
pub fn ff_caf_ima4_to_mov(data : String) -> String {
  tool_output(@media.caf_ima4_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mov_ima4")
pub fn ff_wav_to_mov_ima4(data : String) -> String {
  tool_output(@media.wav_to_mov_ima4(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mp4_alac_to_m4a")
pub fn ff_mp4_alac_to_m4a(data : String) -> String {
  tool_output(@media.mp4_alac_to_m4a(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mp4_alac_to_mkv")
pub fn ff_mp4_alac_to_mkv(data : String) -> String {
  tool_output(@media.mp4_alac_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_pcm_to_wav")
pub fn ff_mov_pcm_to_wav(data : String) -> String {
  tool_output(@media.mov_pcm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mov_pcm")
pub fn ff_wav_to_mov_pcm(data : String) -> String {
  tool_output(@media.wav_to_mov_pcm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mov_flac")
pub fn ff_wav_to_mov_flac(data : String) -> String {
  tool_output(@media.wav_to_mov_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mov_alac")
pub fn ff_wav_to_mov_alac(data : String) -> String {
  tool_output(@media.wav_to_mov_alac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_mp3_to_wav")
pub fn ff_mov_mp3_to_wav(data : String) -> String {
  tool_output(@media.mov_mp3_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_flac_to_wav")
pub fn ff_mov_flac_to_wav(data : String) -> String {
  tool_output(@media.mov_flac_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_gsm_to_wav")
pub fn ff_mov_gsm_to_wav(data : String) -> String {
  tool_output(@media.mov_gsm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_pcm_to_mov")
pub fn ff_caf_pcm_to_mov(data : String) -> String {
  tool_output(@media.caf_pcm_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_pcm_to_aiff")
pub fn ff_caf_pcm_to_aiff(data : String) -> String {
  tool_output(@media.caf_pcm_to_aiff(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_pcm_to_mkv")
pub fn ff_caf_pcm_to_mkv(data : String) -> String {
  tool_output(@media.caf_pcm_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_aiff_ima4_to_mov")
pub fn ff_aiff_ima4_to_mov(data : String) -> String {
  tool_output(@media.aiff_ima4_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_aiff_ima4_to_caf")
pub fn ff_aiff_ima4_to_caf(data : String) -> String {
  tool_output(@media.aiff_ima4_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_aiff_pcm_to_caf")
pub fn ff_aiff_pcm_to_caf(data : String) -> String {
  tool_output(@media.aiff_pcm_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_aiff_pcm_to_mov")
pub fn ff_aiff_pcm_to_mov(data : String) -> String {
  tool_output(@media.aiff_pcm_to_mov(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_aiff_pcm_to_mkv")
pub fn ff_aiff_pcm_to_mkv(data : String) -> String {
  tool_output(@media.aiff_pcm_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_caf_ima4_to_aiff")
pub fn ff_caf_ima4_to_aiff(data : String) -> String {
  tool_output(@media.caf_ima4_to_aiff(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_ima4_to_aiff")
pub fn ff_mov_ima4_to_aiff(data : String) -> String {
  tool_output(@media.mov_ima4_to_aiff(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_pcm_to_caf")
pub fn ff_mov_pcm_to_caf(data : String) -> String {
  tool_output(@media.mov_pcm_to_caf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_pcm_to_aiff")
pub fn ff_mov_pcm_to_aiff(data : String) -> String {
  tool_output(@media.mov_pcm_to_aiff(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_pcm_to_mkv")
pub fn ff_mov_pcm_to_mkv(data : String) -> String {
  tool_output(@media.mov_pcm_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_flac_to_flac")
pub fn ff_mov_flac_to_flac(data : String) -> String {
  tool_output(@media.mov_flac_to_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_flac_to_mkv")
pub fn ff_mov_flac_to_mkv(data : String) -> String {
  tool_output(@media.mov_flac_to_mkv(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_flac_to_ogg_flac")
pub fn ff_mov_flac_to_ogg_flac(data : String) -> String {
  tool_output(@media.mov_flac_to_ogg_flac(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_mp3_to_raw")
pub fn ff_mov_mp3_to_raw(data : String) -> String {
  tool_output(@media.mov_mp3_to_raw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mov_gsm_to_raw")
pub fn ff_mov_gsm_to_raw(data : String) -> String {
  tool_output(@media.mov_gsm_to_raw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mkv_alac_to_m4a")
pub fn ff_mkv_alac_to_m4a(data : String) -> String {
  tool_output(@media.mkv_alac_to_m4a(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mxf_primer_tags")
pub fn ff_mxf_primer_tags() -> String {
  let result : Json = { "ok": true, "tags": @media.mxf_primer_tags() }
  result.stringify()
}

///|
#export_name("ff_mxf_metadata")
pub fn ff_mxf_metadata(data : String) -> String {
  let metadata = @media.mxf_metadata(media_bytes(data)) catch {
    error => return media_error("DECODE_ERROR", error.to_string())
  }
  let result : Json = { "ok": true, "metadata": metadata }
  result.stringify()
}

///|
#export_name("ff_mxf_to_wav")
pub fn ff_mxf_to_wav(data : String) -> String {
  tool_output(@media.mxf_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_dv_to_mxf")
pub fn ff_dv_to_mxf(data : String, wav : String) -> String {
  let wav = if wav == "" { None } else { Some(media_bytes(wav)) }
  tool_output(@media.dv_to_mxf(media_bytes(data), wav?)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_mpeg2_to_mxf")
pub fn ff_mpeg2_to_mxf(data : String, wav : String) -> String {
  let wav = if wav == "" { None } else { Some(media_bytes(wav)) }
  tool_output(@media.mpeg2_to_mxf(media_bytes(data), wav?)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_flv")
pub fn ff_wav_to_flv(data : String, bit_rate : Int32) -> String {
  tool_output(@media.wav_to_flv(media_bytes(data), bit_rate)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_flv_adpcm")
pub fn ff_wav_to_flv_adpcm(data : String) -> String {
  tool_output(@media.wav_to_flv_adpcm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_flv_audio_to_wav")
pub fn ff_flv_audio_to_wav(data : String) -> String {
  tool_output(@media.flv_audio_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}///|
#export_name("ff_spdif_to_wav")
pub fn ff_spdif_to_wav(data : String) -> String {
  tool_output(@media.spdif_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_voc")
pub fn ff_wav_to_voc(data : String, codec : String) -> String {
  tool_output(@media.wav_to_voc(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_svx")
pub fn ff_wav_to_svx(data : String, bits : Int32) -> String {
  tool_output(@media.wav_to_svx(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_avr")
pub fn ff_wav_to_avr(data : String, bits : Int32, signed : Int32) -> String {
  tool_output(@media.wav_to_avr(media_bytes(data), bits, signed != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_maud")
pub fn ff_wav_to_maud(data : String, codec : String) -> String {
  tool_output(@media.wav_to_maud(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mmf")
pub fn ff_wav_to_mmf(data : String) -> String {
  tool_output(@media.wav_to_mmf(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wav_gsm49")
pub fn ff_wav_to_wav_gsm49(data : String, wave64 : Int32) -> String {
  tool_output(@media.wav_to_wav_gsm49(media_bytes(data), wave64 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wav_g722")
pub fn ff_wav_to_wav_g722(data : String) -> String {
  tool_output(@media.wav_to_wav_g722(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wav_g726")
pub fn ff_wav_to_wav_g726(data : String, bits : Int32) -> String {
  tool_output(@media.wav_to_wav_g726(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_au_g722")
pub fn ff_wav_to_au_g722(data : String) -> String {
  tool_output(@media.wav_to_au_g722(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_au_g726le")
pub fn ff_wav_to_au_g726le(data : String, bits : Int32) -> String {
  tool_output(@media.wav_to_au_g726le(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_gsm")
pub fn ff_wav_to_caf_gsm(data : String, wav49 : Int32) -> String {
  tool_output(@media.wav_to_caf_gsm(media_bytes(data), wav49 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_flac")
pub fn ff_wav_to_caf_flac(data : String, bits : Int32) -> String {
  tool_output(@media.wav_to_caf_flac(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_mp2")
pub fn ff_wav_to_caf_mp2(data : String) -> String {
  tool_output(@media.wav_to_caf_mp2(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_mp3")
pub fn ff_wav_to_caf_mp3(data : String) -> String {
  tool_output(@media.wav_to_caf_mp3(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_adpcm")
pub fn ff_wav_to_caf_adpcm(data : String, codec : String) -> String {
  tool_output(@media.wav_to_caf_adpcm(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_caf_samples")
pub fn ff_wav_to_caf_samples(data : String, codec : String) -> String {
  tool_output(@media.wav_to_caf_samples(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_mov_gsm")
pub fn ff_wav_to_mov_gsm(data : String) -> String {
  tool_output(@media.wav_to_mov_gsm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wav_flac")
pub fn ff_wav_to_wav_flac(data : String, bits : Int32, wave64 : Int32) -> String {
  tool_output(@media.wav_to_wav_flac(media_bytes(data), bits, wave64 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_w64_samples")
pub fn ff_wav_to_w64_samples(data : String, codec : String) -> String {
  tool_output(@media.wav_to_w64_samples(media_bytes(data), codec)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_w64_adpcm")
pub fn ff_wav_to_w64_adpcm(
  data : String,
  codec : String,
  block_size : Int32,
) -> String {
  tool_output(
    @media.wav_to_w64_adpcm(media_bytes(data), codec, block_size),
  ) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
#export_name("ff_wav_to_wav_dfpwm")
pub fn ff_wav_to_wav_dfpwm(data : String, wave64 : Int32) -> String {
  tool_output(@media.wav_to_wav_dfpwm(media_bytes(data), wave64 != 0)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}
///|
/// Apply a comma-separated video filter chain to one packed raw frame and
/// return metadata and the filtered frame bytes.
#export_name("ff_filter_video_frame")
pub fn ff_filter_video_frame(
  data : String,
  width : Int32,
  height : Int32,
  pixel_format : String,
  filters : String,
) -> String {
  let (info, output) = @media.filter_video_frame(
    media_bytes(data), width, height, pixel_format, filters,
  ) catch {
    error => return media_error("FILTER_ERROR", error.to_string())
  }
  let envelope : Json = {
    "ok": true,
    "info": info,
    "data": media_string(output),
  }
  envelope.stringify()
}

///|
/// Apply a comma-separated video filter chain to every picture of a Y4M
/// stream and return metadata and the filtered Y4M bytes.
#export_name("ff_filter_y4m")
pub fn ff_filter_y4m(data : String, filters : String) -> String {
  let (info, output) = @media.filter_y4m(media_bytes(data), filters) catch {
    error => return media_error("FILTER_ERROR", error.to_string())
  }
  let envelope : Json = {
    "ok": true,
    "info": info,
    "data": media_string(output),
  }
  envelope.stringify()
}

///|
#export_name("ff_remux")
pub fn ff_remux(data : String, route : String) -> String {
  tool_output(@media.remux(media_bytes(data), route)) catch {
    error => media_error("REMUX_ERROR", error.to_string())
  }
}

///|
#export_name("ff_dump_packets")
pub fn ff_dump_packets(data : String, format : String) -> String {
  let info = @media.dump_packets(media_bytes(data), format) catch {
    error => return media_error("PACKETS_ERROR", error.to_string())
  }
  let envelope : Json = { "ok": true, "info": info }
  envelope.stringify()
}

///|
/// Extract embedded cover art (Matroska attachment, MP4 covr or FLAC PICTURE).
#export_name("ff_extract_cover")
pub fn ff_extract_cover(data : String) -> String {
  let (info, image) = @media.extract_cover(media_bytes(data)) catch {
    error => return media_error("COVER_ERROR", error.to_string())
  }
  let envelope : Json = {
    "ok": true,
    "info": info,
    "data": media_string(image),
  }
  envelope.stringify()
}

///|
fn wav_filter_envelope(
  data : Bytes,
  filters : String,
  sidechains : Array[Bytes],
) -> Json raise {
  let (info, outputs) = @media.filter_wav_multi(data, filters, sidechains)
  let single = outputs.length() == 1 && outputs[0].0 == ""
  if single {
    let (_, output) = outputs[0]
    let envelope : Json = {
      "ok": true,
      "info": info,
      "data": media_string(output),
    }
    envelope
  } else {
    let items : Array[Json] = []
    for pair in outputs {
      let (_, output) = pair
      items.push(Json::string(media_string(output)))
    }
    let envelope : Json = {
      "ok": true,
      "info": info,
      "outputs": Json::array(items),
    }
    envelope
  }
}

///|
/// Apply an audio filter chain to an integer PCM WAV and return metadata and WAV bytes.
#export_name("ff_wav_filter")
pub fn ff_wav_filter(data : String, filters : String) -> String {
  let envelope = wav_filter_envelope(media_bytes(data), filters, []) catch {
    error => return media_error("AUDIO_FILTER_ERROR", error.to_string())
  }
  envelope.stringify()
}

///|
/// Apply an audio filter chain with sidechain inputs (separated by a
/// newline in the media-string alphabet) and return metadata and WAV bytes.
#export_name("ff_wav_filter_sidechains")
pub fn ff_wav_filter_sidechains(data : String, filters : String, sidechains : String) -> String {
  let list : Array[Bytes] = []
  if sidechains != "" {
    for item in sidechains.split("\n") {
      list.push(media_bytes(item.to_owned()))
    }
  }
  let envelope = wav_filter_envelope(media_bytes(data), filters, list) catch {
    error => return media_error("AUDIO_FILTER_ERROR", error.to_string())
  }
  envelope.stringify()
}

///|
#export_name("ff_wav_to_mkv_alaw")
pub fn ff_wav_to_mkv_alaw(data : String) -> String {
  tool_output(@media.wav_to_mkv_alaw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_mulaw")
pub fn ff_wav_to_mkv_mulaw(data : String) -> String {
  tool_output(@media.wav_to_mkv_mulaw(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_adpcm_ms")
pub fn ff_wav_to_mkv_adpcm_ms(data : String, block_size : Int) -> String {
  tool_output(@media.wav_to_mkv_adpcm_ms(media_bytes(data), block_size)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_alaw_to_wav")
pub fn ff_mkv_alaw_to_wav(data : String) -> String {
  tool_output(@media.mkv_alaw_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_mulaw_to_wav")
pub fn ff_mkv_mulaw_to_wav(data : String) -> String {
  tool_output(@media.mkv_mulaw_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_adpcm_ms_to_wav")
pub fn ff_mkv_adpcm_ms_to_wav(data : String) -> String {
  tool_output(@media.mkv_adpcm_ms_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_g722")
pub fn ff_wav_to_mkv_g722(data : String) -> String {
  tool_output(@media.wav_to_mkv_g722(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_g726")
pub fn ff_wav_to_mkv_g726(data : String, bits : Int) -> String {
  tool_output(@media.wav_to_mkv_g726(media_bytes(data), bits)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_gsm")
pub fn ff_wav_to_mkv_gsm(data : String) -> String {
  tool_output(@media.wav_to_mkv_gsm(media_bytes(data))) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_adpcm_ima")
pub fn ff_wav_to_mkv_adpcm_ima(data : String, block_size : Int) -> String {
  tool_output(@media.wav_to_mkv_adpcm_ima(media_bytes(data), block_size)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_g722_to_wav")
pub fn ff_mkv_g722_to_wav(data : String) -> String {
  tool_output(@media.mkv_g722_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_g726_to_wav")
pub fn ff_mkv_g726_to_wav(data : String) -> String {
  tool_output(@media.mkv_g726_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_gsm_to_wav")
pub fn ff_mkv_gsm_to_wav(data : String) -> String {
  tool_output(@media.mkv_gsm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_adpcm_ima_to_wav")
pub fn ff_mkv_adpcm_ima_to_wav(data : String) -> String {
  tool_output(@media.mkv_adpcm_ima_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_wav_to_mkv_adpcm")
pub fn ff_wav_to_mkv_adpcm(
  data : String,
  codec : String,
  block_size : Int,
) -> String {
  tool_output(@media.wav_to_mkv_adpcm(media_bytes(data), codec, block_size)) catch {
    error => media_error("ENCODE_ERROR", error.to_string())
  }
}

///|
#export_name("ff_mkv_adpcm_to_wav")
pub fn ff_mkv_adpcm_to_wav(data : String) -> String {
  tool_output(@media.mkv_adpcm_to_wav(media_bytes(data))) catch {
    error => media_error("DECODE_ERROR", error.to_string())
  }
}
