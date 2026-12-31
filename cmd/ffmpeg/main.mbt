// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffmpeg.c and
// fftools/ffmpeg_opt.c (the command line: `-i`, `-c`, `-f`, `-y` and the
// output format guessed from the file name): the `ffmpeg` command line on
// top of the facade's stream-copy dispatcher `av_remux_to`, and its
// `-c:v h264` re-encode path (`transcode.mbt`).
// Copyright (c) 2000-2003 Fabrice Bellard
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The command line options this build of the ffmpeg tool reads.
priv struct FfmpegOptions {
  mut input : String
  mut output : String
  mut format : String
  mut overwrite : Bool
  mut output_given : Bool
  /// The codecs asked for by `-c`, `-c:v`, `-codec:a`..., with their
  /// stream specifier ("" for all streams).
  codecs : Array[(String, String)]
  /// `-c:v` (or `-c`) names a video encoder: "h264" or "mjpeg".
  mut video_codec : String
  /// `-c:a` (or `-c`) names an audio encoder.
  mut audio_codec : String
  mut copy_audio : Bool
  mut audio_filter : String?
  /// `-vn`, `-an`: leave the video, the audio out.
  mut no_video : Bool
  mut no_audio : Bool
}

///|
fn ffmpeg_new_options() -> FfmpegOptions {
  { input: "", output: "", format: "", overwrite: false, output_given: false, codecs: [], video_codec: "", audio_codec: "", copy_audio: false, audio_filter: None, no_video: false, no_audio: false }
}

///|
fn ffmpeg_usage() -> Unit {
  println("Hyper fast Audio and Video encoder")
  println("usage: ffmpeg [OPTIONS] -i INPUT [OUTPUT]")
  println("")
  println("Main options:")
  println("  -i FILE           input file")
  println("  -c[:SPEC] CODEC   codec for the streams SPEC selects (copy, or a codec name)")
  println("  -f FMT            force the output format (mp4, matroska, webm, flv, mpegts,")
  println("                    avi, asf, ogg, opus, mpegvideo); by default it is guessed")
  println("                    from OUTPUT")
  println("  -vn / -an         leave the video, the audio out")
  println("  -af FILTERS       apply a single-input audio filter chain for audio-only output")
  println("  -y                overwrite the output without asking")
  println("  -v / -loglevel L  set logging level")
  println("")
  println("Video can be re-encoded into an MP4 output: H.264 (-c:v h264, also")
  println("spelled libx264; audio copied), MPEG-2 (-c:v mpeg2video) or MPEG-1")
  println("(-c:v mpeg1video; audio copied), or MJPEG (-c:v mjpeg; video only, add")
  println("-an). MPEG-2/MPEG-1 can also be written as an elementary stream")
  println("(.m2v/.m1v, -f mpegvideo; video only, add -an). The output follows the")
  println("source frame rate. Audio can be")
  println("re-encoded (-c:a flac|mp3|mp2|vorbis|alac|pcm_s16le) into an audio")
  println("file (flac, ogg, mp3, mp2, wav, mka, caf). Every other codec must be")
  println("copy (the default). -ss, -t, -map and other encoders are not")
  println("supported yet.")
}

///|
/// The ffmpeg command line:
///
///   moon run cmd/ffmpeg -- [-y] [-c copy] [-c:v h264] [-f FORMAT] -i INPUT [OUTPUT]
///
/// The input is rewritten into the output container with its streams
/// copied, or (`-c:v h264` into MP4) with its video re-encoded. A file that cannot be converted is reported on stderr and
/// makes the exit fail.
fn main raise {
  let args = @env.args()
  let opts = match ffmpeg_parse(args) {
    Ok(o) => o
    Err(e) => {
      eprintln("ffmpeg: \{e}")
      ffmpeg_usage()
      fail("ffmpeg: invalid argument")
    }
  }
  if opts.input is "" || !opts.output_given {
    ffmpeg_usage()
    return
  }
  match ffmpeg_one(opts) {
    Ok(text) => eprintln(text)
    Err(msg) => {
      eprintln("ffmpeg: \{msg}")
      fail("ffmpeg: conversion failed")
    }
  }
}

///|
/// The option table. A malformed option fails with ffmpeg's wording.
fn ffmpeg_parse(args : Array[String]) -> Result[FfmpegOptions, String] {
  let opts = ffmpeg_new_options()
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    i = i + 1
    let take = fn() -> Result[String, String] {
      if i >= args.length() {
        Err("Argument '\{a}' requires a parameter")
      } else {
        let v = args[i]
        i = i + 1
        Ok(v)
      }
    }
    if a is "-h" || a is "-help" || a is "--help" || a is "-?" {
      ffmpeg_usage()
      return Ok(opts)
    } else if a is "-i" {
      match take() {
        Ok(v) => opts.input = v
        Err(e) => return Err(e)
      }
    } else if a is "-y" || a is "-hide_banner" || a is "-nostats" || a is "-stats" {
      if a is "-y" {
        opts.overwrite = true
      }
    } else if a is "-v" || a is "-loglevel" {
      match take() {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if a is "-f" || a is "-format" {
      match take() {
        Ok(v) => opts.format = v
        Err(e) => return Err(e)
      }
    } else if a is "-c" || a is "-codec" {
      match take() {
        Ok(v) => opts.codecs.push(("", v))
        Err(e) => return Err(e)
      }
    } else if (a.has_prefix("-c:") || a.has_prefix("-codec:")) &&
      a.length() > 3 {
      let spec = if a.has_prefix("-c:") { a[3:] } else { a[7:] }
      match take() {
        Ok(v) => opts.codecs.push((spec.to_owned(), v))
        Err(e) => return Err(e)
      }
    } else if a is "-vn" {
      opts.no_video = true
    } else if a is "-an" {
      opts.no_audio = true
    } else if a is "-af" || a is "-filter:a" {
      match take() {
        Ok("") => return Err("Option \{a} requires a non-empty filter chain")
        Ok(v) => opts.audio_filter = Some(v)
        Err(e) => return Err(e)
      }
    } else if a is "-vf" || a is "-map" || a is "-b:v" ||
      a is "-b:a" ||
      a is "-r" ||
      a is "-s" {
      // options that take a value and need stream selection or encoding
      let _ = take()
      return Err("Option \{a} is not supported by this build yet")
    } else if a is "-ss" || a is "-t" || a is "-to" || a is "-sn" ||
      a is "-dn" {
      return Err("Option \{a} is not supported by this build yet")
    } else if a.length() > 1 && a[0] == '-' {
      return Err("Unrecognized option '\{a}'")
    } else {
      opts.output = a
      opts.output_given = true
    }
  }
  for (spec, codec) in opts.codecs {
    let encoder = codec == "h264" ||
      codec == "libx264" ||
      codec == "mjpeg" ||
      codec == "mpeg2video" ||
      codec == "mpeg1video"
    if encoder && (spec.is_empty() || spec == "v") {
      opts.video_codec = if codec is "libx264" { "h264" } else { codec }
    } else if ffmpeg_audio_encoder(codec) && (spec.is_empty() || spec == "a") {
      opts.audio_codec = codec
      opts.copy_audio = false
    } else if codec == "copy" && (spec.is_empty() || spec == "a" || spec == "v") {
      if spec.is_empty() || spec == "a" {
        opts.audio_codec = ""
        opts.copy_audio = true
      }
      if spec.is_empty() || spec == "v" {
        opts.video_codec = ""
      }
    } else if codec != "copy" {
      return Err(
        "Re-encoding to '\{codec}' is not supported by this build yet; use -c copy",
      )
    }
  }
  Ok(opts)
}

///|
/// `av_guess_format` on the output file name: the container its
/// extension names, as `av_remux_to` spells it.
fn ffmpeg_output_format(path : String) -> String {
  let lower = path.to_lower()
  if lower.has_suffix(".wmv") ||
    lower.has_suffix(".wma") ||
    lower.has_suffix(".asf") ||
    lower.has_suffix(".asx") {
    "asf"
  } else if lower.has_suffix(".ts") || lower.has_suffix(".m2ts") {
    "mpegts"
  } else if lower.has_suffix(".mkv") || lower.has_suffix(".mka") {
    "matroska"
  } else if lower.has_suffix(".mp4") ||
    lower.has_suffix(".m4v") ||
    lower.has_suffix(".m4a") ||
    lower.has_suffix(".mov") ||
    lower.has_suffix(".3gp") {
    "mp4"
  } else if lower.has_suffix(".webm") {
    "webm"
  } else if lower.has_suffix(".flv") {
    "flv"
  } else if lower.has_suffix(".avi") {
    "avi"
  } else if lower.has_suffix(".flac") {
    "flac"
  } else if lower.has_suffix(".mp3") {
    "mp3"
  } else if lower.has_suffix(".mp2") {
    "mp2"
  } else if lower.has_suffix(".wav") {
    "wav"
  } else if lower.has_suffix(".caf") {
    "caf"
  } else if lower.has_suffix(".ogg") || lower.has_suffix(".oga") {
    "ogg"
  } else if lower.has_suffix(".opus") {
    "opus"
  } else if lower.has_suffix(".m2v") ||
    lower.has_suffix(".m1v") ||
    lower.has_suffix(".mpv") {
    "mpegvideo"
  } else {
    ""
  }
}

///|
/// Whether only audio goes into a container.
fn ffmpeg_audio_only(format : String) -> Bool {
  for entry in ffmpeg_audio_formats() {
    let (container, _) = entry
    if container == format && container != "matroska" {
      return true
    }
  }
  false
}

///|
/// The audio encoder of an audio output: `-c:a`'s, else the container's
/// default. A container that takes none, or video that `-vn` does not drop,
/// is refused.
fn ffmpeg_audio_format(
  format : String,
  codec : String,
  no_video : Bool,
  data : Bytes,
) -> Result[String, String] {
  if codec != "" {
    // the encoder writes its own container: the output must be one of them
    for entry in ffmpeg_audio_formats() {
      let (container, encoder) = entry
      if container == format && encoder == codec {
        return Ok(codec)
      }
    }
    return Err("\{codec} audio cannot be written into \{format}")
  }
  let default = fn() -> String {
    for entry in ffmpeg_audio_formats() {
      let (container, encoder) = entry
      if container == format {
        return encoder
      }
    }
    ""
  }
  let encoder = default()
  if encoder is "" {
    return Err("Unable to find a suitable output format for '\{format}'")
  }
  if !no_video {
    let source = try @avf.MediaFile::open(data) catch {
      _ => return Ok(encoder)
    }
    for stream in source.streams() {
      if stream.media_type is @avf.MediaType::Video {
        return Err("The output is an audio file; add -vn to drop the video")
      }
    }
  }
  Ok(encoder)
}

///|
/// Convert one file: resolve the output format, refuse to clobber without
/// `-y`, and rewrite the input into the output container.
fn ffmpeg_one(opts : FfmpegOptions) -> Result[String, String] raise {
  let data = try @fs.read_file_to_bytes(opts.input) catch {
    _ => return Err("\{opts.input}: No such file or directory")
  }
  let format = if opts.format != "" {
    opts.format
  } else {
    ffmpeg_output_format(opts.output)
  }
  if format is "" {
    return Err(
      "Unable to find a suitable output format for '\{opts.output}'",
    )
  }
  if @fs.path_exists(opts.output) && !opts.overwrite {
    return Err(
      "\{opts.output} already exists. Overwrite? [y/N] Not overwriting - exiting",
    )
  }
  let mpeg_video = opts.video_codec == "mpeg2video" ||
    opts.video_codec == "mpeg1video"
  if opts.video_codec != "" &&
    format != "mp4" &&
    !(mpeg_video && format == "mpegvideo") {
    if mpeg_video {
      return Err(
        "MPEG-2/MPEG-1 video can only be re-encoded into an MP4 output or an elementary stream (-f mpegvideo)",
      )
    }
    return Err("Video can only be re-encoded into an MP4 output")
  }
  if opts.video_codec != "" && opts.audio_codec != "" {
    return Err("Re-encoding the audio of a video output is not supported yet")
  }
  if opts.audio_filter is Some(_) {
    if opts.copy_audio {
      return Err("Audio filtering cannot be combined with audio stream copy")
    }
    if opts.video_codec != "" ||
      !(opts.audio_codec != "" || opts.no_video || ffmpeg_audio_only(format)) {
      return Err("Audio filtering requires an audio-only output")
    }
  }
  // an audio output: the container's encoder unless `-c:a` names one
  let (bytes, how) = if opts.video_codec != "" {
    if opts.no_video {
      return Err("Video encoding cannot be combined with -vn")
    }
    if mpeg_video && format == "mpegvideo" {
      match
        transcode_to_mpegvideo(
          data,
          drop_audio=opts.no_audio,
          video_codec=opts.video_codec,
        ) {
        Ok(v) => (v, "video \{opts.video_codec} elementary stream")
        Err(e) => return Err("\{opts.input}: \{e}")
      }
    } else {
      match
        transcode_to_mp4(
          data,
          drop_audio=opts.no_audio,
          video_codec=opts.video_codec,
        ) {
        Ok(v) =>
          (
            v,
            if opts.video_codec is "mjpeg" {
              "video mjpeg"
            } else if opts.no_audio {
              "video \{opts.video_codec}"
            } else if opts.video_codec is "h264" {
              "video h264, audio copy"
            } else {
              "video \{opts.video_codec}, audio copy"
            },
          )
        Err(e) => return Err("\{opts.input}: \{e}")
      }
    }
  } else if !opts.copy_audio && (opts.audio_codec != "" ||
    opts.no_video ||
    ffmpeg_audio_only(format)) {
    if opts.no_audio {
      return Err("Audio-only output cannot be combined with -an")
    }
    let codec = match
      ffmpeg_audio_format(format, opts.audio_codec, opts.no_video, data) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    match ffmpeg_audio_transcode(data, codec, format, opts.audio_filter) {
      Ok(v) => (v, "audio \{codec}")
      Err(e) => return Err("\{opts.input}: \{e}")
    }
  } else {
    if opts.no_video || opts.no_audio {
      return Err("Dropping streams during stream copy is not supported yet")
    }
    match @avf.av_remux_to(data, output_format=format) {
      Ok(v) => (v, "stream copy")
      Err(e) => return Err("\{opts.input}: \{e}")
    }
  }
  if @fs.path_exists(opts.output) && !opts.overwrite {
    return Err(
      "\{opts.output} already exists. Overwrite? [y/N] Not overwriting - exiting",
    )
  }
  @fs.write_bytes_to_file(opts.output, bytes)
  Ok(
    "Input #0: \{opts.input}\nOutput #0: \{opts.output} (format=\{format}, \{how})\nWrote \{bytes.length()} bytes",
  )
}
