// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffmpeg_demux.c,
// fftools/ffmpeg_filter.c and fftools/ffmpeg_enc.c (`demux_packet`,
// `encode_frame`): the audio re-encode path. The input's audio is decoded to
// PCM and written by one of the encoders this port has (`DecodedAudio::to_*`,
// each writing its own container).
// Copyright (c) 2001-2003 Fabrice Bellard
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The output containers of the audio encoders, and the encoder each one
/// takes by default.
fn ffmpeg_audio_formats() -> Array[(String, String)] {
  [
    ("flac", "flac"),
    ("caf", "flac"),
    ("ogg", "vorbis"),
    ("oga", "vorbis"),
    ("mp3", "mp3"),
    ("mp2", "mp2"),
    ("wav", "pcm_s16le"),
    ("matroska", "alac"),
  ]
}

///|
/// Whether a codec name is an audio encoder this build has.
fn ffmpeg_audio_encoder(codec : String) -> Bool {
  codec is "flac" ||
  codec is "vorbis" ||
  codec is "mp3" ||
  codec is "mp2" ||
  codec is "alac" ||
  codec is "pcm_s16le"
}

///|
/// Decode the input's audio and write it with `codec`.
fn ffmpeg_audio_transcode(
  data : Bytes,
  codec : String,
  format : String,
  filters : String?,
) -> Result[Bytes, String] {
  let out = try ffmpeg_encode_audio(data, codec, format, filters) catch {
    e => return Err(e.to_string())
  }
  Ok(out)
}

///|
fn ffmpeg_encode_audio(
  data : Bytes,
  codec : String,
  format : String,
  filters : String?,
) -> Bytes raise {
  let decoded = @avf.decode_audio_file(data)
  let audio = if filters is Some(chain) {
    let (_, filtered) = @media.filter_wav(decoded.to_wav_s16(), chain)
    if codec == "pcm_s16le" {
      return filtered
    }
    @avf.decode_audio_file(filtered)
  } else {
    decoded
  }
  match codec {
    "flac" =>
      if format == "caf" { audio.to_caf_flac(bits=16) } else { audio.to_flac() }
    "vorbis" => audio.to_ogg_vorbis()
    "mp3" => audio.to_mp3()
    "mp2" => audio.to_mp2()
    "alac" => audio.to_mkv_alac()
    _ => audio.to_wav_s16()
  }
}
