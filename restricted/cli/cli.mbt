///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn write_frames(prefix : String, frames : Array[Bytes], suffix : String) -> Unit raise {
  for i, frame in frames {
    @fs.write_bytes_to_file(prefix + "." + i.to_string() + suffix, frame)
  }
}

///|
/// The output format for a path's extension of the restricted `ffmpeg`
/// command, matching the container names `audio_convert` takes.
fn cli_ffmpeg_path_format(path : String) -> String {
  let lower = path.to_lower()
  if lower.has_suffix(".flac") {
    "flac"
  } else if lower.has_suffix(".mp3") {
    "mp3"
  } else if lower.has_suffix(".mp2") {
    "mp2"
  } else if lower.has_suffix(".ogg") || lower.has_suffix(".oga") {
    "ogg"
  } else if lower.has_suffix(".wav") {
    "wav"
  } else if lower.has_suffix(".mkv") || lower.has_suffix(".mka") {
    "matroska"
  } else if lower.has_suffix(".m4a") {
    "m4a"
  } else if lower.has_suffix(".mov") {
    "mov"
  } else if lower.has_suffix(".mp4") {
    "mp4"
  } else if lower.has_suffix(".m4v") {
    "m4v"
  } else if lower.has_suffix(".avi") {
    "avi"
  } else if lower.has_suffix(".webm") {
    "webm"
  } else if lower.has_suffix(".ivf") {
    "ivf"
  } else if lower.has_suffix(".mjpeg") || lower.has_suffix(".mjpg") {
    "mjpeg"
  } else if lower.has_suffix(".lxf") {
    "lxf"
  } else if lower.has_suffix(".png") {
    "png"
  } else if lower.has_suffix(".caf") {
    "caf"
  } else {
    ""
  }
}

///|
/// Whether an output format is a video container the restricted `ffmpeg`
/// can copy video elementary streams into.
fn cli_ffmpeg_video_format(format : String) -> Bool {
  format is "matroska" ||
  format is "mkv" ||
  format is "m4v" ||
  format is "mp4" ||
  format is "avi" ||
  format is "mjpeg" ||
  format is "lxf" ||
  format is "webm" ||
  format is "ivf" ||
  format is "png"
}

///|
fn cli_parse_bitrate(text : String) -> Int32 raise {
  let lower = text.to_lower()
  if lower.has_suffix("k") && lower.length() > 1 {
    @string.parse_int(lower[:lower.length() - 1]) * 1000
  } else if lower.has_suffix("m") && lower.length() > 1 {
    @string.parse_int(lower[:lower.length() - 1]) * 1000000
  } else {
    @string.parse_int(lower)
  }
}

///|
/// `restricted ffmpeg -i INPUT [-c:a CODEC] [-c:v copy|mjpeg] [-af FILTER]
/// [-vf FILTER] [-ss SEC] [-t SEC] [-ar RATE] [-b:a BITRATE] [-q:a QUALITY]
/// [-r FPS] [-frames:v N] [-f FORMAT] [-y] OUTPUT`: decode a common audio or
/// video input and write it in an audio/video output format.
fn cli_ffmpeg(args : Array[String]) -> Unit raise {
  let mut input = ""
  let mut output = ""
  let mut format = ""
  let mut codec = ""
  let mut video_codec = ""
  let mut audio_filter = ""
  let mut video_filter = ""
  let mut audio_bit_rate = 0
  let mut audio_quality = -1
  let mut start_seconds = -1.0
  let mut duration_seconds = -1.0
  let mut sample_rate = 0
  let mut frame_ms = 40
  let mut max_frames = 0
  let mut overwrite = false
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg == "-i" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: -i needs an input file") }
      input = args[i]
    } else if arg == "-f" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: -f needs an output format") }
      format = args[i]
    } else if arg == "-c:v" ||
      arg == "-codec:v" ||
      arg == "-vcodec" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a codec") }
      video_codec = args[i]
    } else if arg == "-c:a" ||
      arg == "-c" ||
      arg == "-codec:a" ||
      arg == "-acodec" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a codec") }
      codec = args[i]
    } else if arg == "-af" || arg == "-filter:a" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a filter graph") }
      audio_filter = args[i]
    } else if arg == "-vf" || arg == "-filter:v" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a filter graph") }
      video_filter = args[i]
    } else if arg == "-ss" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: -ss needs a time") }
      start_seconds = @string.parse_double(args[i])
    } else if arg == "-t" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: -t needs a duration") }
      duration_seconds = @string.parse_double(args[i])
    } else if arg == "-ar" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: -ar needs a sample rate") }
      sample_rate = @string.parse_int(args[i])
    } else if arg == "-b:a" || arg == "-b" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a bitrate") }
      audio_bit_rate = cli_parse_bitrate(args[i])
    } else if arg == "-q:a" || arg == "-q" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a quality") }
      audio_quality = @string.parse_int(args[i])
    } else if arg == "-r" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: -r needs a frame rate") }
      let fps = @string.parse_double(args[i])
      guard fps > 0.0 else { fail("ffmpeg: -r must be positive") }
      frame_ms = (1000.0 / fps + 0.5).to_int()
      guard frame_ms > 0 else { fail("ffmpeg: -r is too high") }
    } else if arg == "-frames:v" || arg == "-vframes" {
      i += 1
      guard i < args.length() else { fail("ffmpeg: \{arg} needs a frame count") }
      max_frames = @string.parse_int(args[i])
    } else if arg == "-y" {
      overwrite = true
    } else if arg == "-vn" || arg == "-hide_banner" {
      ()
    } else if arg.has_prefix("-") {
      fail("ffmpeg: unsupported option \{arg}")
    } else {
      guard output == "" else {
        fail("ffmpeg: more than one output file is not supported")
      }
      output = arg
    }
    i += 1
  }
  guard input != "" else { fail("ffmpeg: no input file; use -i INPUT") }
  guard output != "" else { fail("ffmpeg: no output file") }
  let fmt = if format != "" {
    format
  } else {
    cli_ffmpeg_path_format(output)
  }
  guard fmt != "" else {
    fail("ffmpeg: Unable to find a suitable output format for '\{output}'")
  }
  if @fs.path_exists(output) && !overwrite {
    fail(
      "\{output} already exists. Overwrite? [y/N] Not overwriting - exiting",
    )
  }
  let data = @fs.read_file_to_bytes(input)
  let use_video = video_codec != "" ||
    (codec == "copy" && cli_ffmpeg_video_format(fmt))
  let out = if use_video {
    let vcodec = if video_codec != "" { video_codec } else { codec }
    @media.video_convert_filtered(
      data,
      fmt,
      vcodec,
      video_filter,
      frame_ms=frame_ms,
      max_frames=max_frames,
    )
  } else {
    @media.audio_convert_filtered(
      data,
      fmt,
      codec,
      audio_filter,
      bit_rate=audio_bit_rate,
      quality=audio_quality,
      start=start_seconds,
      duration=duration_seconds,
      sample_rate=sample_rate,
    )
  }
  @fs.write_bytes_to_file(output, out)
}

///|
/// Whether a probe envelope has a video stream.
fn cli_ffplay_has_video(envelope : Json) -> Bool {
  match envelope {
    Object(report) =>
      match report.get("probe") {
        Some(Object(probe)) =>
          match probe.get("streams") {
            Some(Array(streams)) => {
              let mut found = false
              for stream in streams {
                match stream {
                  Object(object) =>
                    match object.get("codec_type") {
                      Some(String(kind)) =>
                        if kind == "video" {
                          found = true
                        }
                      _ => ()
                    }
                  _ => ()
                }
              }
              found
            }
            _ => false
          }
        _ => false
      }
    _ => false
  }
}

///|
/// `restricted ffplay INPUT [OUTPUT_PREFIX]`: headless ffplay stand-in. Prints
/// the probe envelope; with OUTPUT_PREFIX exports decoded video frames as
/// `PREFIX.N.raw` or, for audio-only input, decodes to `PREFIX.wav`.
fn cli_ffplay(args : Array[String]) -> Unit raise {
  let mut input = ""
  let mut prefix = ""
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg == "-autoexit" || arg == "-nodisp" || arg == "-an" ||
      arg == "-sn" || arg == "-hide_banner" {
      ()
    } else if arg == "-v" || arg == "-loglevel" {
      i += 1
    } else if arg.length() > 1 && arg[0] == '-' {
      fail("ffplay: unsupported option \{arg}")
    } else if input == "" {
      input = arg
    } else if prefix == "" {
      prefix = arg
    } else {
      fail("ffplay: too many arguments")
    }
    i += 1
  }
  guard input != "" else {
    fail("ffplay: An input file must be specified")
  }
  let bytes = @fs.read_file_to_bytes(input)
  let envelope = @media.probe_media(bytes)
  match envelope {
    Some(info) => println(info.stringify())
    None => ()
  }
  guard prefix != "" else {
    println(
      "ffplay: headless build (no display); pass OUTPUT_PREFIX to export decoded frames or audio",
    )
    return
  }
  let has_video = match envelope {
    Some(info) => cli_ffplay_has_video(info)
    None => true
  }
  if has_video {
    let (info, frames) = @media.video_decode_frames(bytes) catch {
      _ => fail("ffplay: no supported video decoder for input")
    }
    write_frames(prefix, frames, ".raw")
    println(info.stringify())
  } else {
    let wav = @media.audio_decode_to_wav(bytes)
    @fs.write_bytes_to_file(prefix + ".wav", wav)
    println("ffplay: wrote audio WAV " + prefix + ".wav")
  }
}

///|
pub fn run() -> Unit raise {
  match @env.args()[:] {
    [_] | [_, "--help"] => {
      println("restricted probe INPUT")
      println("restricted decode INPUT OUTPUT.raw")
      println("restricted decode-image-as tga INPUT OUTPUT.raw")
      println("restricted image2-split auto|png|mjpeg|dpx INPUT OUTPUT_PREFIX")
      println("restricted decode-video-frame INPUT.ogv INDEX OUTPUT.yuv")
      println("restricted decode-video-frames INPUT.ogv OUTPUT_PREFIX")
      println("restricted h263-decode-frames INPUT.h263 OUTPUT_PREFIX")
      println("restricted h261-decode-frames INPUT.h261 OUTPUT_PREFIX")
      println("restricted h261-encode INPUT.yuv WIDTH HEIGHT OUTPUT.h261 [QSCALE [GOP]] [--motion-search | --motion-range PIXELS] [--loop-filter] [--skip-unchanged] [--bitrate BPS] [--fps NUM[/DEN]]")
      println("restricted wmv-decode-frames INPUT.asf OUTPUT_PREFIX")
      println("restricted mov-decode-frames INPUT.mov OUTPUT_PREFIX")
      println("restricted avi-decode-frames INPUT.avi OUTPUT_PREFIX")
      println("restricted rm-decode-frames INPUT.rm OUTPUT_PREFIX")
      println("restricted dv-decode-frames INPUT.dv OUTPUT_PREFIX")
      println("restricted flv-decode-frames INPUT.flv OUTPUT_PREFIX")
      println("restricted mpeg4-decode-frames INPUT.m4v OUTPUT_PREFIX")
      println("restricted ffv1-decode-frames INPUT.mkv OUTPUT_PREFIX")
      println("restricted ffv1-y4m-to-mkv INPUT.y4m OUTPUT.mkv [VERSION CODER GOP_SIZE [--two-pass]]")
      println("restricted ffv1-raw-to-mkv PIX_FMT WIDTH HEIGHT FPS_NUM FPS_DEN INPUT.raw OUTPUT.mkv [CODER GOP_SIZE [--two-pass]]")
      println("restricted mpeg4-to-mkv INPUT.m4v OUTPUT.mkv")
      println("restricted mkv-to-m4v INPUT.mkv OUTPUT.m4v")
      println("restricted mkv-decode-frames INPUT.mkv OUTPUT_PREFIX")
      println("restricted mkv-to-mjpeg INPUT.mkv OUTPUT.mjpeg")
      println("restricted mjpeg-to-mkv FRAME_MS INPUT.mjpeg OUTPUT.mkv")
      println("restricted mjpeg-to-avi FRAME_MS INPUT.mjpeg OUTPUT.avi")
      println("restricted mpeg4-to-avi INPUT.m4v OUTPUT.avi")
      println("restricted mjpeg-to-lxf INPUT.mjpeg OUTPUT.lxf")
      println("restricted argb-to-lxf WIDTH HEIGHT INPUT.argb OUTPUT.lxf [AUDIO.wav]")
      println("restricted lxf-decode-argb-frames WIDTH HEIGHT INPUT.lxf OUTPUT_PREFIX")
      println("restricted dv-to-lxf INPUT.dv OUTPUT.lxf")
      println("restricted dv-to-avi INPUT.dv OUTPUT.avi")
      println("restricted mpeg-to-avi INPUT.m1v|m2v OUTPUT.avi")
      println("restricted mpeg-to-lxf INPUT.m1v|m2v OUTPUT.lxf")
      println("restricted mpeg-to-mkv INPUT.m1v|m2v OUTPUT.mkv")
      println("restricted wav-video-to-lxf INPUT.wav INPUT_VIDEO OUTPUT.lxf")
      println("restricted wav-video-to-avi INPUT.wav INPUT_VIDEO OUTPUT.avi [KEY=VALUE ...]")
      println("restricted mkv-to-png INPUT.mkv OUTPUT.png")
      println("restricted png-to-mkv FRAME_MS INPUT.png OUTPUT.mkv")
      println("restricted siff-decode-frames INPUT.vb OUTPUT_PREFIX")
      println("restricted lxf-decode-frames INPUT.lxf OUTPUT_PREFIX")
      println("restricted wsvqa-decode-frames INPUT.vqa OUTPUT_PREFIX")
      println("restricted mjpeg-decode-frames INPUT.mjpeg OUTPUT_PREFIX")
      println("restricted tiff-decode-pages INPUT.tif OUTPUT_PREFIX")
      println("restricted ogg-theora-remux INPUT.ogv OUTPUT.ogv [KEY=VALUE ...]")
      println(
        "restricted encode-image png|qoi|bmp|pcx|dpx|tga|sunrast|sgi|tiff|pnm|hdr|jpeg PIX_FMT WIDTH HEIGHT INPUT.raw OUTPUT [QUALITY [COMPRESSION DPI SOFTWARE [RLE [PALETTE]]]]",
      )
      println("restricted to-wav16 INPUT.wav OUTPUT.wav")
      println("restricted encode-wav CHANNELS RATE BITS INPUT.pcm OUTPUT.wav")
      println("restricted convert-subtitles srt|vtt srt|vtt INPUT OUTPUT")
      println("restricted images-to-mp4 png|mjpeg WIDTH HEIGHT FRAME_MS FRAMES_PACKED OUTPUT")
      println("restricted images-to-mkv png|mjpeg WIDTH HEIGHT FRAME_MS FRAMES_PACKED OUTPUT")
      println("restricted subtitles-to-mp4 srt|vtt INPUT OUTPUT [LANGUAGE]")
      println("restricted subtitles-to-mkv srt|vtt INPUT OUTPUT [LANGUAGE]")
      println("restricted caf-alac-to-wav INPUT.caf OUTPUT.wav")
      println("restricted caf-alac-to-m4a INPUT.caf OUTPUT.m4a")
      println("restricted caf-alac-to-mkv INPUT.caf OUTPUT.mka")
      println("restricted caf-ima4-to-wav INPUT.caf OUTPUT.wav")
      println("restricted caf-ima4-to-mov INPUT.caf OUTPUT.mov")
      println("restricted caf-ima4-to-aiff INPUT.caf OUTPUT.aiff")
      println("restricted caf-pcm-to-mov INPUT.caf OUTPUT.mov")
      println("restricted caf-pcm-to-aiff INPUT.caf OUTPUT.aiff")
      println("restricted caf-pcm-to-mkv INPUT.caf OUTPUT.mka")
      println("restricted aiff-ima4-to-mov INPUT.aif OUTPUT.mov")
      println("restricted aiff-ima4-to-caf INPUT.aif OUTPUT.caf")
      println("restricted aiff-pcm-to-caf INPUT.aif OUTPUT.caf")
      println("restricted aiff-pcm-to-mov INPUT.aif OUTPUT.mov")
      println("restricted aiff-pcm-to-mkv INPUT.aif OUTPUT.mka")
      println("restricted caf-pcm-to-wav INPUT.caf OUTPUT.wav")
      println("restricted wav-to-caf-alac INPUT.wav OUTPUT.caf")
      println("restricted wav-to-m4a-alac INPUT.wav OUTPUT.m4a")
      println("restricted wav-to-mov-ima4 INPUT.wav OUTPUT.mov")
      println("restricted wav-to-mov-pcm INPUT.wav OUTPUT.mov")
      println("restricted wav-to-mov-flac INPUT.wav OUTPUT.mov")
      println("restricted wav-to-mov-alac INPUT.wav OUTPUT.mov")
      println("restricted wav-to-caf-pcm INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-ima4 INPUT.wav OUTPUT.caf")
      println("restricted mp4-alac-to-wav INPUT.m4a OUTPUT.wav")
      println("restricted mp4-alac-to-caf INPUT.m4a OUTPUT.caf")
      println("restricted mp4-alac-to-m4a INPUT.m4a OUTPUT.m4a")
      println("restricted mp4-alac-to-mkv INPUT.m4a OUTPUT.mka")
      println("restricted mov-ima4-to-wav INPUT.mov OUTPUT.wav")
      println("restricted mov-pcm-to-wav INPUT.mov OUTPUT.wav")
      println("restricted mov-pcm-to-caf INPUT.mov OUTPUT.caf")
      println("restricted mov-pcm-to-aiff INPUT.mov OUTPUT.aiff")
      println("restricted mov-pcm-to-mkv INPUT.mov OUTPUT.mka")
      println("restricted mov-mp3-to-wav INPUT.mov OUTPUT.wav")
      println("restricted mov-mp3-to-raw INPUT.mov OUTPUT.mp3")
      println("restricted mov-flac-to-wav INPUT.mov OUTPUT.wav")
      println("restricted mov-flac-to-flac INPUT.mov OUTPUT.flac")
      println("restricted mov-flac-to-mkv INPUT.mov OUTPUT.mka")
      println("restricted mov-flac-to-ogg-flac INPUT.mov OUTPUT.oga")
      println("restricted mov-gsm-to-wav INPUT.mov OUTPUT.wav")
      println("restricted mov-gsm-to-raw INPUT.mov OUTPUT.gsm")
      println("restricted mov-ima4-to-caf INPUT.mov OUTPUT.caf")
      println("restricted mov-ima4-to-aiff INPUT.mov OUTPUT.aiff")
      println("restricted mkv-alac-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-alac-to-caf INPUT.mka OUTPUT.caf")
      println("restricted mkv-alac-to-m4a INPUT.mka OUTPUT.m4a")
      println("restricted mkv-flac-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-flac-to-flac INPUT.mka OUTPUT.flac")
      println("restricted mkv-flac-to-ogg-flac INPUT.mka OUTPUT.oga")
      println("restricted mkv-flac-to-mov INPUT.mka OUTPUT.mov")
      println("restricted mkv-vorbis-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-vorbis-to-ogg INPUT.mka OUTPUT.ogg")
      println("restricted mkv-mp3-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-pcm-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-pcm-to-caf INPUT.mka OUTPUT.caf")
      println("restricted mkv-pcm-to-mov INPUT.mka OUTPUT.mov")
      println("restricted mkv-pcm-to-aiff INPUT.mka OUTPUT.aiff")
      println("restricted mkv-mpeg-audio-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-mpeg-audio-to-raw INPUT.mka OUTPUT.mp3")
      println("restricted mkv-speex-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-speex-to-ogg INPUT.mka OUTPUT.spx")
      println("restricted mkv-tta-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-tta-to-tta INPUT.mka OUTPUT.tta")
      println("restricted mkv-wavpack-to-wav INPUT.mka OUTPUT.wav")
      println("restricted mkv-wavpack-to-wavpack INPUT.mka OUTPUT.wv")
      println("restricted wma-to-wav INPUT.asf OUTPUT.wav")
      println("restricted wmavoice-to-wav INPUT.asf OUTPUT.wav")
      println("restricted wmapro-to-wav INPUT.asf OUTPUT.wav")
      println("restricted wmalossless-to-wav INPUT.asf OUTPUT.wav")
      println("restricted wav-to-swf BIT_RATE [avm2] INPUT.wav OUTPUT.swf")
      println("restricted wav-to-swf adpcm [avm2] INPUT.wav OUTPUT.swf")
      println("restricted wav-to-lxf INPUT.wav OUTPUT.lxf")
      println("restricted wav-to-flv BIT_RATE INPUT.wav OUTPUT.flv")
      println("restricted wav-to-flv adpcm INPUT.wav OUTPUT.flv")
      println("restricted flv-audio-to-wav INPUT.flv OUTPUT.wav")
      println("restricted spdif-to-wav INPUT.spdif OUTPUT.wav")
      println("restricted ircam-to-wav INPUT OUTPUT.wav")
      println("restricted sox-to-wav INPUT OUTPUT.wav")
      println("restricted sphere-to-wav INPUT OUTPUT.wav")
      println("restricted avr-to-wav INPUT OUTPUT.wav")
      println("restricted wve-to-wav INPUT OUTPUT.wav")
      println("restricted mmf-to-wav INPUT OUTPUT.wav")
      println("restricted msnsiren-to-wav INPUT OUTPUT.wav")
      println("restricted ra144-to-wav SAMPLE_RATE INPUT OUTPUT.wav")
      println("restricted ra288-to-wav SAMPLE_RATE INPUT OUTPUT.wav")
      println("restricted atrac3-to-wav INPUT OUTPUT.wav")
      println("restricted oma-atrac3-to-wav INPUT.oma OUTPUT.wav")
      println("restricted oma-to-wav INPUT.oma OUTPUT.wav")
      println("restricted realmedia-atrac3-to-wav INPUT.rm OUTPUT.wav")
      println("restricted realmedia-ra144-to-wav INPUT.rm OUTPUT.wav")
      println("restricted sol-to-wav INPUT OUTPUT.wav")
      println("restricted apc-to-wav INPUT OUTPUT.wav")
      println("restricted maud-to-wav INPUT OUTPUT.wav")
      println("restricted derf-to-wav INPUT OUTPUT.wav")
      println("restricted wady-to-wav INPUT OUTPUT.wav")
      println("restricted flac-to-mkv INPUT.flac OUTPUT.mkv")
      println("restricted flac-to-mov INPUT.flac OUTPUT.mov")
      println("restricted wav-to-mkv-flac INPUT.wav OUTPUT.mkv")
      println("restricted vorbis-to-mkv INPUT.ogg OUTPUT.mkv")
      println("restricted wav-to-mkv-vorbis INPUT.wav OUTPUT.mkv")
      println("restricted mp3-to-mkv INPUT.mp3 OUTPUT.mkv")
      println("restricted mp2-to-mkv INPUT.mp2 OUTPUT.mkv")
      println("restricted wav-to-mkv-mp3 BIT_RATE INPUT.wav OUTPUT.mkv")
      println("restricted wav-to-mkv-mp2 BIT_RATE INPUT.wav OUTPUT.mkv")
      println("restricted wav-to-mkv-alac INPUT.wav OUTPUT.mkv")
      println("restricted wav-to-mkv-pcm INPUT.wav OUTPUT.mkv")
      println("restricted speex-to-mkv INPUT.spx OUTPUT.mkv")
      println("restricted tta-to-mkv INPUT.tta OUTPUT.mkv")
      println("restricted wav-to-mkv-tta INPUT.wav OUTPUT.mkv")
      println("restricted wavpack-to-mkv INPUT.wv OUTPUT.mkv")
      println("restricted wav-to-mkv-wavpack INPUT.wav OUTPUT.mkv")
      println("restricted xwma-to-mkv INPUT.xwma OUTPUT.mkv")
      println("restricted wav-to-mkv-wma VERSION BIT_RATE INPUT.wav OUTPUT.mkv")
      println("restricted mkv-wma-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted wav-to-mkv-alaw INPUT.wav OUTPUT.mkv")
     println("restricted wav-to-mkv-mulaw INPUT.wav OUTPUT.mkv")
     println("restricted wav-to-mkv-adpcm-ms [BLOCK_SIZE] INPUT.wav OUTPUT.mkv")
     println("restricted mkv-alaw-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted mkv-mulaw-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted mkv-adpcm-ms-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted wav-to-mkv-g722 INPUT.wav OUTPUT.mkv")
     println("restricted mkv-g722-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted wav-to-mkv-g726 BITS INPUT.wav OUTPUT.mkv")
     println("restricted mkv-g726-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted wav-to-mkv-gsm INPUT.wav OUTPUT.mkv")
     println("restricted mkv-gsm-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted wav-to-mkv-adpcm-ima [BLOCK_SIZE] INPUT.wav OUTPUT.mkv")
     println("restricted mkv-adpcm-ima-to-wav INPUT.mkv OUTPUT.wav")
     println("restricted wav-to-mkv-adpcm CODEC [BLOCK_SIZE] INPUT.wav OUTPUT.mkv")
     println("restricted mkv-adpcm-to-wav INPUT.mkv OUTPUT.wav")
      println("restricted wav-to-ircam CODEC INPUT.wav OUTPUT")
      println("restricted wav-to-sox be|le INPUT.wav OUTPUT")
      println("restricted wav-to-sphere CODEC INPUT.wav OUTPUT")
      println("restricted wav-to-wve INPUT.wav OUTPUT")
      println("restricted wav-to-rm INPUT.wav OUTPUT.rm")
      println("restricted xwma-to-wav INPUT.xwma OUTPUT.wav")
      println("restricted wav-to-wma VERSION BIT_RATE INPUT.wav OUTPUT.xwma")
      println("restricted aea-to-wav INPUT.aea OUTPUT.wav")
      println("restricted md5 INPUT")
      println("restricted mxf-primer-tags")
     println("restricted mxf-metadata INPUT.mxf")
     println("restricted mxf-to-wav INPUT.mxf OUTPUT.wav")
     println("restricted dv-to-mxf INPUT.dv OUTPUT.mxf [AUDIO.wav]")
     println("restricted mpeg2-to-mxf INPUT.m2v OUTPUT.mxf [AUDIO.wav]")
      println("restricted crc32 INPUT")
      println("restricted ogg-vorbis-to-wav INPUT.ogg OUTPUT.wav")
     println("restricted ogg-vorbis-remux INPUT.ogg OUTPUT.ogg [KEY=VALUE ...]")
      println("restricted ogg-speex-remux INPUT.spx OUTPUT.spx [KEY=VALUE ...]")
      println("restricted mpeg-audio-to-wav INPUT.mp3 OUTPUT.wav")
      println("restricted wav-to-flac INPUT.wav OUTPUT.flac")
     println("restricted flac-set-tags INPUT.flac OUTPUT.flac [KEY=VALUE ...]")
     println("restricted flac-read-tags INPUT.flac")
     println("restricted mp3-set-tags INPUT.mp3 OUTPUT.mp3 [--id3v1] [KEY=VALUE ...]")
     println("restricted mp3-read-tags INPUT.mp3")
     println("restricted mp3-read-id3v1 INPUT.mp3")
     println("restricted mp3-set-id3v1 INPUT.mp3 OUTPUT.mp3 [KEY=VALUE ...]")
     println("restricted mkv-add-tags INPUT.mkv OUTPUT.mkv [KEY=VALUE ...]")
     println("restricted mkv-set-tags INPUT.mkv OUTPUT.mkv [KEY=VALUE ...]")
     println("restricted mkv-read-tags INPUT.mkv")
      println("restricted flac-to-wav INPUT.flac OUTPUT.wav")
      println("restricted faststart INPUT.mp4 OUTPUT.mp4")
      println("restricted zlib-compress INPUT OUTPUT.zlib")
      println("restricted zlib-decompress MAX_BYTES INPUT.zlib OUTPUT")
      println("restricted decode-animation INPUT.gif|apng OUTPUT_PREFIX")
      println("restricted encode-apng PIX_FMT WIDTH HEIGHT LOOP_COUNT DELAYS INPUT.raw OUTPUT.apng")
      println("restricted encode-gif WIDTH HEIGHT LOOP_COUNT DELAYS INPUT.rgba OUTPUT.gif")
      println("restricted ogg-flac-to-wav INPUT.oga OUTPUT.wav")
      println("restricted ogg-flac-to-flac INPUT.oga OUTPUT.flac")
      println("restricted ogg-flac-to-mkv INPUT.oga OUTPUT.mkv")
      println("restricted ogg-flac-to-mov INPUT.oga OUTPUT.mov")
      println("restricted wav-to-ogg-flac INPUT.wav OUTPUT.oga")
     println("restricted flac-to-ogg-flac INPUT.flac OUTPUT.oga")
      println("restricted ogg-speex-to-wav INPUT.spx OUTPUT.wav")
      println("restricted wav-to-ogg-vorbis [QUALITY] INPUT.wav OUTPUT.ogg")
      println("restricted wav-to-ogg-speex [QUALITY] INPUT.wav OUTPUT.spx")
      println("restricted w64-to-wav INPUT.w64 OUTPUT.wav")
      println("restricted wav-to-w64 INPUT.wav OUTPUT.w64")
     println("restricted wav-set-tags INPUT.wav OUTPUT.wav [KEY=VALUE ...]")
     println("restricted wav-read-tags INPUT.wav")
     println("restricted wav-read-bext INPUT.wav")
     println("restricted wav-set-bext INPUT.wav OUTPUT.wav [KEY=VALUE ...]")
     println("restricted w64-set-tags INPUT.w64 OUTPUT.w64 [KEY=VALUE ...]")
     println("restricted w64-read-tags INPUT.w64")
      println("restricted aiff-to-wav INPUT.aiff OUTPUT.wav")
      println("restricted wav-to-aiff INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-ima4 INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-adp4 INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-gsm INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-g722 INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-g726 INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-alaw INPUT.wav OUTPUT.aiff")
      println("restricted wav-to-aiff-mulaw INPUT.wav OUTPUT.aiff")
      println("restricted au-to-wav INPUT.au OUTPUT.wav")
      println("restricted wav-to-au INPUT.wav OUTPUT.au")
      println("restricted decode-y4m INPUT.y4m OUTPUT_PREFIX")
      println("restricted encode-y4m PIX_FMT WIDTH HEIGHT FPS_NUM FPS_DEN INPUT.raw OUTPUT.y4m")
      println("restricted y4m-filter INPUT.y4m OUTPUT.y4m FILTERS")
      println("restricted filter-video-frame PIX_FMT WIDTH HEIGHT INPUT.raw OUTPUT.raw FILTERS")
      println("restricted remux ROUTE INPUT OUTPUT")
      println("restricted dump-packets FORMAT INPUT")
      println("restricted extract-cover INPUT OUTPUT")
      println("restricted wav-filter INPUT.wav OUTPUT.wav FILTERS [SIDECHAIN.wav ...]")
      println("restricted decode-ivf INPUT.ivf OUTPUT_PREFIX")
      println("restricted encode-ivf CODEC WIDTH HEIGHT TB_NUM TB_DEN PTS_CSV INPUT.pack OUTPUT.ivf")
      println("restricted ivf-to-webm INPUT.ivf OUTPUT.webm")
      println("restricted webm-to-ivf INPUT.webm OUTPUT.ivf")
      println("restricted wavpack-to-wav INPUT.wv OUTPUT.wav")
      println("restricted wavpack-read-tags INPUT.wv")
      println("restricted wavpack-set-tags INPUT.wv OUTPUT.wv [KEY=VALUE ...]")
      println("restricted tta-to-wav INPUT.tta OUTPUT.wav")
      println("restricted shorten-to-wav INPUT.shn OUTPUT.wav")
      println("restricted qoa-to-wav INPUT.qoa OUTPUT.wav")
      println("restricted ape-to-wav INPUT.ape OUTPUT.wav")
      println("restricted mpc7-to-wav INPUT.mpc OUTPUT.wav")
      println("restricted mpc8-to-wav INPUT.mpc OUTPUT.wav")
      println("restricted alaw-to-wav CHANNELS RATE INPUT.alaw OUTPUT.wav")
      println("restricted mulaw-to-wav CHANNELS RATE INPUT.mulaw OUTPUT.wav")
      println("restricted wav-to-alaw INPUT.wav OUTPUT.alaw")
      println("restricted wav-to-mulaw INPUT.wav OUTPUT.mulaw")
      println("restricted g722-to-wav INPUT.g722 OUTPUT.wav")
      println("restricted wav-to-g722 INPUT.wav OUTPUT.g722")
      println("restricted g726-to-wav BITS RATE LITTLE_ENDIAN INPUT.g726 OUTPUT.wav")
      println("restricted wav-to-g726 BITS LITTLE_ENDIAN INPUT.wav OUTPUT.g726")
      println("restricted gsm-to-wav INPUT.gsm OUTPUT.wav")
      println("restricted gsm49-to-wav INPUT.gsm OUTPUT.wav")
      println("restricted wav-to-gsm INPUT.wav OUTPUT.gsm")
      println("restricted wav-to-gsm49 INPUT.wav OUTPUT.gsm")
      println("restricted dfpwm-to-wav RATE INPUT.dfpwm OUTPUT.wav")
      println("restricted wav-to-dfpwm INPUT.wav OUTPUT.dfpwm")
      println("restricted sbc-to-wav INPUT.sbc OUTPUT.wav")
      println("restricted wav-to-sbc [BIT_RATE MAX_DELAY BITPOOL] INPUT.wav OUTPUT.sbc")
      println("restricted wav-to-msbc INPUT.wav OUTPUT.sbc")
      println("restricted aptx-to-wav SAMPLE_RATE INPUT.aptx OUTPUT.wav")
      println("restricted wav-to-aptx INPUT.wav OUTPUT.aptx")
      println("restricted s302m-to-wav INPUT.s302 OUTPUT.wav")
      println("restricted wav-to-s302m BITS INPUT.wav OUTPUT.s302")
      println("restricted dvd-lpcm-to-wav INPUT.pcm OUTPUT.wav")
      println("restricted bluray-lpcm-to-wav INPUT.lpcm OUTPUT.wav")
      println("restricted wav-to-bluray-lpcm BITS INPUT.wav OUTPUT.lpcm")
      println("restricted daud-to-wav CHANNELS RATE INPUT.daud OUTPUT.wav")
      println("restricted wav-to-daud INPUT.wav OUTPUT.daud")
      println("restricted planar-s16le-to-wav CHANNELS RATE INPUT.raw OUTPUT.wav")
      println("restricted planar-s16be-to-wav CHANNELS RATE INPUT.raw OUTPUT.wav")
      println("restricted wav-to-tta INPUT.wav OUTPUT.tta")
      println("restricted wav-to-wavpack INPUT.wav OUTPUT.wv [KEY=VALUE ...]")
      println("restricted wav-to-avi INPUT.wav OUTPUT.avi [KEY=VALUE ...]")
      println("restricted wav-to-qoa INPUT.wav OUTPUT.qoa")
      println("restricted roq-dpcm-to-wav CHANNELS RATE INPUT.roq OUTPUT.wav")
      println("restricted wav-to-roq-dpcm INPUT.wav OUTPUT.roq")
      println("restricted wav-to-adpcm-wav CODEC BLOCK_SIZE INPUT.wav OUTPUT.wav")
      println("restricted wav-to-w64-adpcm CODEC BLOCK_SIZE INPUT.wav OUTPUT.w64")
      println("restricted adpcm-wav-to-wav INPUT.wav OUTPUT.wav")
      println("restricted wav-to-voc CODEC INPUT.wav OUTPUT.voc")
      println("restricted wav-to-svx BITS INPUT.wav OUTPUT.svx")
      println("restricted wav-to-avr BITS SIGNED INPUT.wav OUTPUT.avr")
      println("restricted wav-to-maud CODEC INPUT.wav OUTPUT.maud")
      println("restricted wav-to-mmf INPUT.wav OUTPUT.mmf")
      println("restricted wav-to-wav-gsm49 INPUT.wav OUTPUT.wav")
      println("restricted wav-to-w64-gsm49 INPUT.wav OUTPUT.w64")
      println("restricted wav-to-wav-g722 INPUT.wav OUTPUT.wav")
      println("restricted wav-to-wav-g726 BITS INPUT.wav OUTPUT.wav")
      println("restricted wav-to-au-g722 INPUT.wav OUTPUT.au")
      println("restricted wav-to-au-g726le BITS INPUT.wav OUTPUT.au")
      println("restricted wav-to-caf-gsm INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-gsm49 INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-flac BITS INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-mp2 INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-mp3 INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-adpcm CODEC INPUT.wav OUTPUT.caf")
      println("restricted wav-to-caf-samples CODEC INPUT.wav OUTPUT.caf")
      println("restricted wav-to-mov-gsm INPUT.wav OUTPUT.mov")
      println("restricted wav-to-wav-flac BITS INPUT.wav OUTPUT.wav")
      println("restricted wav-to-w64-flac BITS INPUT.wav OUTPUT.w64")
      println("restricted wav-to-w64-samples CODEC INPUT.wav OUTPUT.w64")
      println("restricted wav-to-wav-dfpwm INPUT.wav OUTPUT.wav")
      println("restricted wav-to-w64-dfpwm INPUT.wav OUTPUT.w64")
      println("restricted h263-decode INPUT.h263 INDEX OUTPUT.raw")
      println("restricted h261-decode INPUT.h261 INDEX OUTPUT.raw")
      println("restricted ffprobe INPUT [-of FORMAT] [-show_entries SPEC] [-show_format] [-show_streams]")
      println("restricted ffmpeg -i INPUT [-c:a CODEC] [-c:v copy|mjpeg] [-af FILTER] [-vf FILTER] [-ss SEC] [-t SEC] [-ar RATE] [-b:a BITRATE] [-q:a QUALITY] [-r FPS] [-frames:v N] [-f FORMAT] [-y] OUTPUT")
      println("restricted ffplay INPUT [OUTPUT_PREFIX]")
      println("restricted voc-to-wav INPUT.voc OUTPUT.wav")
      println("restricted swf-audio-to-wav INPUT.swf OUTPUT.wav")
      println("restricted siff-audio-to-wav INPUT.siff OUTPUT.wav")
      println("restricted lxf-audio-to-wav INPUT.lxf OUTPUT.wav")
      println("restricted wsvqa-audio-to-wav INPUT.vqa OUTPUT.wav")
      println("restricted pvf-to-wav INPUT.pvf OUTPUT.wav")
      println("restricted epaf-to-wav INPUT.epaf OUTPUT.wav")
      println("restricted svx-to-wav INPUT.svx OUTPUT.wav")
      println("restricted wsd-to-wav INPUT.wsd OUTPUT.wav")
      println("restricted sds-to-wav INPUT.sds OUTPUT.wav")
      println("restricted wav-to-mp3 BIT_RATE INPUT.wav OUTPUT.mp3")
      println("restricted wav-to-mp3-tagged BIT_RATE XING TITLE ARTIST ALBUM INPUT.wav OUTPUT.mp3")
      println("restricted wav-to-mp3-vbr QUALITY INPUT.wav OUTPUT.mp3")
      println("restricted wav-to-mp3-vbr-tagged QUALITY XING TITLE ARTIST ALBUM INPUT.wav OUTPUT.mp3")
      println("restricted wav-to-mp2 BIT_RATE INPUT.wav OUTPUT.mp2")
      println("restricted mlp-to-wav INPUT.mlp OUTPUT.wav")
      println("restricted truehd-to-wav INPUT.thd OUTPUT.wav")
      println("restricted g7231-to-wav INPUT.g723 OUTPUT.wav")
      println("restricted dsf-to-wav INPUT.dsf OUTPUT.wav")
      println("restricted dff-to-wav INPUT.dff OUTPUT.wav")
    }
    [_, "ffprobe", ..args] => cli_ffprobe(args.to_owned())
    [_, "ffmpeg", ..args] => cli_ffmpeg(args.to_owned())
    [_, "ffplay", ..args] => cli_ffplay(args.to_owned())
    [_, "probe", input] => {
      let bytes = @fs.read_file_to_bytes(input)
      let info = match @media.probe_media(bytes) {
        Some(envelope) => envelope
        None => {
          let (info, _) = @media.decode(bytes)
          info
        }
      }
      println(info.stringify())
    }
    [_, "decode", input, output] => {
      let (info, raw) = @media.decode(@fs.read_file_to_bytes(input))
      @fs.write_bytes_to_file(output, raw.to_owned())
      println(info.stringify())
    }
    [_, "decode-image-as", format, input, output] => {
      let (info, pixels) = @media.decode_image_as(@fs.read_file_to_bytes(input), format)
      @fs.write_bytes_to_file(output, pixels.to_owned())
      println(info.stringify())
    }
    [_, "image2-split", codec, input, output] => {
      let (info, frames) = @media.image2_split(@fs.read_file_to_bytes(input), codec)
      write_frames(output, frames, ".img")
      println(info.stringify())
    }
    [_, "ogg-theora-remux", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("ogg-theora-remux: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.ogg_theora_remux(
          @fs.read_file_to_bytes(input),
          if tags.is_empty() {
            None
          } else {
            Some(tags)
          },
        ),
      )
    }
    [_, "decode-video-frame", input, index, output] => {
      let (info, frame) = @media.decode_ogg_theora_frame(
        @fs.read_file_to_bytes(input), @string.parse_int(index),
      )
      @fs.write_bytes_to_file(output, frame)
      println(info.stringify())
    }
    [_, "decode-video-frames", input, output] => {
      let (info, frames) = @media.decode_ogg_theora_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "h263-decode-frames", input, output] => {
      let (info, frames) = @media.h263_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "h261-decode-frames", input, output] => {
      let (info, frames) = @media.h261_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "h261-encode", input, width, height, output, ..args] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let mut qscale = 4
      let mut gop = 1
      let mut motion_search = false
      let mut motion_range = 4
      let mut filtered = false
      let mut skip_unchanged = false
      let mut bitrate = 0
      let mut fps = 30
      let mut fps_den = 1
      let mut positional = 0
      let mut i = 0
      let mut motion_seen = false
      let mut rate_seen = false
      let mut fps_seen = false
      while i < args.length() {
        match args[i] {
          "--motion-search" => {
            if motion_seen { fail("restricted: duplicate H.261 motion option") }
            motion_seen = true
            motion_search = true
          }
          "--motion-range" => {
            if motion_seen || i + 1 >= args.length() { fail("restricted: invalid H.261 motion range option") }
            motion_seen = true
            motion_search = true
            i += 1
            motion_range = @string.parse_int(args[i])
          }
          "--loop-filter" => {
            if filtered { fail("restricted: duplicate H.261 loop filter option") }
            filtered = true
          }
          "--skip-unchanged" => {
            if skip_unchanged { fail("restricted: duplicate H.261 skip option") }
            skip_unchanged = true
          }
          "--bitrate" => {
            if rate_seen || i + 1 >= args.length() { fail("restricted: invalid H.261 bitrate option") }
            rate_seen = true
            i += 1
            bitrate = @string.parse_int(args[i])
            if bitrate <= 0 { fail("restricted: H.261 bitrate must be positive") }
          }
          "--fps" => {
            if fps_seen || i + 1 >= args.length() { fail("restricted: invalid H.261 fps option") }
            fps_seen = true
            i += 1
            let parts = args[i].split("/").collect()
            match parts {
              [num] => fps = @string.parse_int(num)
              [num, den] => {
                fps = @string.parse_int(num)
                fps_den = @string.parse_int(den)
              }
              _ => fail("restricted: H.261 fps must be NUM or NUM/DEN")
            }
          }
          value => {
            if positional == 0 { qscale = @string.parse_int(value) }
            else if positional == 1 { gop = @string.parse_int(value) }
            else { fail("restricted: too many H.261 positional arguments") }
            positional += 1
          }
        }
        i += 1
      }
      let data = @fs.read_file_to_bytes(input)
      let (info, packet) = @media.h261_encode_frames(w, h, qscale, data, gop=gop, motion_search=motion_search, motion_range=motion_range, loop_filter=filtered, skip_unchanged=skip_unchanged, bitrate=bitrate, fps=fps, fps_den=fps_den)
      @fs.write_bytes_to_file(output, packet)
      println(info.stringify())
    }
    [_, "wmv-decode-frames", input, output] => {
      let (info, frames) = @media.wmv_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "mov-decode-frames", input, output] => {
      let (info, frames) = @media.mov_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "avi-decode-frames", input, output] => {
      let (info, frames) = @media.avi_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "rm-decode-frames", input, output] => {
      let (info, frames) = @media.realmedia_video_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "dv-decode-frames", input, output] => {
      let (info, frames) = @media.dv_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "flv-decode-frames", input, output] => {
      let (info, frames) = @media.flv_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "mpeg4-decode-frames", input, output] => {
      let (info, frames) = @media.mpeg4_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "ffv1-decode-frames", input, output] => {
      let (info, frames) = @media.ffv1_mkv_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "ffv1-y4m-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ffv1_y4m_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "ffv1-y4m-to-mkv", input, output, version, coder, gop_size, ..flags] => {
      let two_pass = match flags {
        [] => false
        ["--two-pass"] => true
        _ => fail("restricted: expected --two-pass after FFV1 GOP size")
      }
      @fs.write_bytes_to_file(
        output,
        @media.ffv1_y4m_to_mkv(
          @fs.read_file_to_bytes(input),
          options={
            version: @string.parse_int(version),
            ac: @string.parse_int(coder),
            gop_size: @string.parse_int(gop_size),
          },
          two_pass~,
        ),
      )
    }
    [_, "ffv1-raw-to-mkv", pix_fmt, width, height, fps_num, fps_den, input, output, ..args] => {
      let (coder, gop_size, two_pass) = match args {
        [] => (0, 12, false)
        [coder, gop] => (@string.parse_int(coder), @string.parse_int(gop), false)
        [coder, gop, "--two-pass"] => (@string.parse_int(coder), @string.parse_int(gop), true)
        _ => fail("restricted: expected FFV1 coder and GOP size, optionally followed by --two-pass")
      }
      @fs.write_bytes_to_file(output, @media.ffv1_raw_to_mkv(
        @fs.read_file_to_bytes(input), pix_fmt, @string.parse_int(width),
        @string.parse_int(height), @string.parse_int(fps_num), @string.parse_int(fps_den),
        coder~, gop_size~, two_pass~,
      ))
    }
    [_, "mpeg4-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpeg4_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-decode-frames", input, output] => {
      let (info, frames) = @media.mkv_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "mkv-to-m4v", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_to_m4v(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-to-mjpeg", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_to_mjpeg(@fs.read_file_to_bytes(input)),
      )
    [_, "mjpeg-to-mkv", frame_ms, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mjpeg_to_mkv(
          @fs.read_file_to_bytes(input),
          @string.parse_int(frame_ms),
        ),
      )
    [_, "mjpeg-to-avi", frame_ms, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mjpeg_to_avi(
          @fs.read_file_to_bytes(input),
          @string.parse_int(frame_ms),
        ),
      )
    [_, "mpeg4-to-avi", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpeg4_to_avi(@fs.read_file_to_bytes(input)),
      )
    [_, "mjpeg-to-lxf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mjpeg_to_lxf(@fs.read_file_to_bytes(input)),
      )
    [_, "dv-to-lxf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.dv_to_lxf(@fs.read_file_to_bytes(input)),
      )
    [_, "dv-to-avi", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.dv_to_avi(@fs.read_file_to_bytes(input)),
      )
    [_, "mpeg-to-lxf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpeg_to_lxf(@fs.read_file_to_bytes(input)),
      )
    [_, "mpeg-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpeg_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "mpeg-to-avi", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpeg_to_avi(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-video-to-lxf", wav, video, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_video_to_lxf(
          @fs.read_file_to_bytes(wav),
          @fs.read_file_to_bytes(video),
        ),
      )
    [_, "wav-video-to-avi", wav, video, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) => tags.push((key.to_owned(), value.to_owned()))
          None => fail("wav-video-to-avi: expected KEY=VALUE")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.wav_video_to_avi_tagged(
          @fs.read_file_to_bytes(wav),
          @fs.read_file_to_bytes(video),
          tags,
        ),
      )
    }
    [_, "mkv-to-png", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_to_png(@fs.read_file_to_bytes(input)),
      )
    [_, "png-to-mkv", frame_ms, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.png_to_mkv(
          @fs.read_file_to_bytes(input),
          @string.parse_int(frame_ms),
        ),
      )
    [_, "siff-decode-frames", input, output] => {
      let (info, frames) = @media.siff_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "lxf-decode-frames", input, output] => {
      let (info, frames) = @media.lxf_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "argb-to-lxf", width, height, input, output, ..args] => {
      let wav = match args {
        [] => None
        [path] => Some(@fs.read_file_to_bytes(path))
        _ => fail("restricted: expected at most one PCM WAV input")
      }
      @fs.write_bytes_to_file(output, @media.argb_to_lxf(
        @fs.read_file_to_bytes(input), @string.parse_int(width), @string.parse_int(height), wav?,
      ))
    }
    [_, "lxf-decode-argb-frames", width, height, input, output] => {
      let (info, frames) = @media.lxf_decode_argb_frames(
        @fs.read_file_to_bytes(input), @string.parse_int(width), @string.parse_int(height),
      )
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "wsvqa-decode-frames", input, output] => {
      let (info, frames) = @media.wsvqa_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "mjpeg-decode-frames", input, output] => {
      let (info, frames) = @media.mjpeg_decode_frames(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "tiff-decode-pages", input, output] => {
      let (info, frames) = @media.tiff_decode_pages(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "encode-image", format, pixel_format, width, height, input, output] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(format, pixel_format, w, h, data)
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-image", format, pixel_format, width, height, input, output, quality] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(
        format,
        pixel_format,
        w,
        h,
        data,
        quality=@string.parse_int(quality),
      )
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-image", format, pixel_format, width, height, input, output, quality, compression] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(
        format,
        pixel_format,
        w,
        h,
        data,
        quality=@string.parse_int(quality),
        compression~,
      )
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-image", format, pixel_format, width, height, input, output, quality, compression, dpi] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(
        format,
        pixel_format,
        w,
        h,
        data,
        quality=@string.parse_int(quality),
        compression~,
        dpi=@string.parse_int(dpi),
      )
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-image", format, pixel_format, width, height, input, output, quality, compression, dpi, software] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(
        format,
        pixel_format,
        w,
        h,
        data,
        quality=@string.parse_int(quality),
        compression~,
        dpi=@string.parse_int(dpi),
        software~,
      )
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-image", format, pixel_format, width, height, input, output, quality, compression, dpi, software, rle] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(
        format,
        pixel_format,
        w,
        h,
        data,
        quality=@string.parse_int(quality),
        compression~,
        dpi=@string.parse_int(dpi),
        software~,
        rle=rle != "0",
      )
      @fs.write_bytes_to_file(output, image)
    }
    [_, "encode-image", format, pixel_format, width, height, input, output, quality, compression, dpi, software, rle, palette] => {
      let w = @string.parse_int(width)
      let h = @string.parse_int(height)
      let data = @fs.read_file_to_bytes(input)
      let image = @media.encode_image(
        format,
        pixel_format,
        w,
        h,
        data,
        quality=@string.parse_int(quality),
        compression~,
        dpi=@string.parse_int(dpi),
        software~,
        rle=rle != "0",
        palette=@fs.read_file_to_bytes(palette),
      )
      @fs.write_bytes_to_file(output, image)
    }
    [_, "to-wav16", input, output] =>
      @fs.write_bytes_to_file(output, @media.wav_to_wav16(@fs.read_file_to_bytes(input)))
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
    [_, "ogg-vorbis-to-wav", input, output] =>
      @fs.write_bytes_to_file(output, @media.ogg_vorbis_to_wav(@fs.read_file_to_bytes(input)))
    [_, "ogg-vorbis-remux", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("ogg-vorbis-remux: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.ogg_vorbis_remux(
          @fs.read_file_to_bytes(input),
          if tags.is_empty() {
            None
          } else {
            Some(tags)
          },
        ),
      )
    }
    [_, "ogg-speex-remux", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("ogg-speex-remux: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.ogg_speex_remux(
          @fs.read_file_to_bytes(input),
          if tags.is_empty() {
            None
          } else {
            Some(tags)
          },
        ),
      )
    }
    [_, "mpeg-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output, @media.mpeg_audio_to_wav(@fs.read_file_to_bytes(input)),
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
    [_, "decode-animation", input, output] => {
      let (info, frames) = @media.decode_animation(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "encode-apng", pixel_format, width, height, loop_count, delays, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.encode_apng_concat(
          @fs.read_file_to_bytes(input),
          pixel_format,
          @string.parse_int(width),
          @string.parse_int(height),
          @string.parse_int(loop_count),
          delays,
        ),
      )
    [_, "encode-gif", width, height, loop_count, delays, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.encode_gif_concat(
          @fs.read_file_to_bytes(input),
          @string.parse_int(width),
          @string.parse_int(height),
          @string.parse_int(loop_count),
          delays,
        ),
      )
    [_, "ogg-flac-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ogg_flac_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "ogg-flac-to-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ogg_flac_to_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "ogg-flac-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ogg_flac_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "ogg-flac-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ogg_flac_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-ogg-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_ogg_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "flac-to-ogg-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.flac_to_ogg_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "ogg-speex-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ogg_speex_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-ogg-vorbis", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_ogg_vorbis(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-ogg-vorbis", quality, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_ogg_vorbis(
          @fs.read_file_to_bytes(input),
          quality=@string.parse_int(quality).to_int(),
        ),
      )
    [_, "wav-to-ogg-speex", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_ogg_speex(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-ogg-speex", quality, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_ogg_speex(
          @fs.read_file_to_bytes(input),
          quality=@string.parse_int(quality).to_int(),
        ),
      )
    [_, "w64-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.w64_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-w64", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_w64(@fs.read_file_to_bytes(input)),
      )
    [_, "aiff-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aiff_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff-ima4", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_ima4(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff-adp4", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_adp4(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff-gsm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_gsm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff-g722", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_g722(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff-g726", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_g726le(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-aiff-alaw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_g711(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-aiff-mulaw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aiff_g711(@fs.read_file_to_bytes(input), true),
      )
    [_, "au-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.au_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-au", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_au(@fs.read_file_to_bytes(input)),
      )
    [_, "decode-y4m", input, output] => {
      let (info, frames) = @media.y4m_decode(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".raw")
      println(info.stringify())
    }
    [_, "encode-y4m", pixel_format, width, height, fps_num, fps_den, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.y4m_encode_concat(
          @fs.read_file_to_bytes(input),
          pixel_format,
          @string.parse_int(width),
          @string.parse_int(height),
          @string.parse_int(fps_num),
          @string.parse_int(fps_den),
        ),
      )
    [_, "y4m-filter", input, output, filters] => {
      let (info, filtered) = @media.filter_y4m(
        @fs.read_file_to_bytes(input), filters,
      )
      @fs.write_bytes_to_file(output, filtered)
      println(info.stringify())
    }
    [_, "wav-filter", input, output, filters, ..sidechain_paths] => {
      let extras : Array[Bytes] = []
      for path in sidechain_paths {
        extras.push(@fs.read_file_to_bytes(path))
      }
      let (info, outputs) = @media.filter_wav_multi(
        @fs.read_file_to_bytes(input), filters, extras,
      )
      if outputs.length() == 1 && outputs[0].0 == "" {
        @fs.write_bytes_to_file(output, outputs[0].1)
      } else {
        for pair in outputs {
          let (name, bytes) = pair
          @fs.write_bytes_to_file(wav_split_output_path(output, name), bytes)
        }
      }
      println(info.stringify())
    }
    [_, "remux", route, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.remux(@fs.read_file_to_bytes(input), route),
      )
    [_, "dump-packets", format, input] =>
      println(@media.dump_packets(@fs.read_file_to_bytes(input), format).stringify())
    [_, "extract-cover", input, output] => {
      let (info, image) = @media.extract_cover(@fs.read_file_to_bytes(input))
      @fs.write_bytes_to_file(output, image)
      println(info.stringify())
    }
    [_, "filter-video-frame", pixel_format, width, height, input, output, filters] => {
      let (info, filtered) = @media.filter_video_frame(
        @fs.read_file_to_bytes(input),
        @string.parse_int(width),
        @string.parse_int(height),
        pixel_format,
        filters,
      )
      @fs.write_bytes_to_file(output, filtered)
      println(info.stringify())
    }
    [_, "decode-ivf", input, output] => {
      let (info, frames) = @media.ivf_decode(@fs.read_file_to_bytes(input))
      write_frames(output, frames, ".bin")
      println(info.stringify())
    }
    [_, "encode-ivf", codec, width, height, tb_num, tb_den, pts, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ivf_encode_packed(
          codec,
          @string.parse_int(width),
          @string.parse_int(height),
          @string.parse_int(tb_num),
          @string.parse_int(tb_den),
          pts,
          @fs.read_file_to_bytes(input),
        ),
      )
    [_, "ivf-to-webm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ivf_to_webm(@fs.read_file_to_bytes(input)),
      )
    [_, "webm-to-ivf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.webm_to_ivf(@fs.read_file_to_bytes(input)),
      )
    [_, "wavpack-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wavpack_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "tta-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.tta_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "shorten-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.shorten_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "qoa-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.qoa_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "ape-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ape_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mpc7-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpc7_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mpc8-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mpc8_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "alaw-to-wav", channels, rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.alaw_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(channels),
          @string.parse_int(rate),
        ),
      )
    [_, "mulaw-to-wav", channels, rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mulaw_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(channels),
          @string.parse_int(rate),
        ),
      )
    [_, "wav-to-alaw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_alaw(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mulaw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mulaw(@fs.read_file_to_bytes(input)),
      )
    [_, "g722-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.g722_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-g722", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_g722(@fs.read_file_to_bytes(input)),
      )
    [_, "g726-to-wav", bits, rate, le, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.g726_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
          @string.parse_int(rate),
          @string.parse_int(le) != 0,
        ),
      )
    [_, "wav-to-g726", bits, le, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_g726(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
          @string.parse_int(le) != 0,
        ),
      )
    [_, "gsm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.gsm_to_wav(@fs.read_file_to_bytes(input), 8000, false),
      )
    [_, "gsm49-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.gsm_to_wav(@fs.read_file_to_bytes(input), 8000, true),
      )
    [_, "wav-to-gsm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_gsm(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-gsm49", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_gsm(@fs.read_file_to_bytes(input), true),
      )
    [_, "dfpwm-to-wav", rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.dfpwm_to_wav(@fs.read_file_to_bytes(input), @string.parse_int(rate)),
      )
    [_, "wav-to-dfpwm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_dfpwm(@fs.read_file_to_bytes(input)),
      )
    [_, "sbc-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.sbc_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-sbc", bit_rate, max_delay, bitpool, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_sbc(
          @fs.read_file_to_bytes(input),
          false,
          bit_rate=@string.parse_int(bit_rate).to_int(),
          max_delay=@string.parse_int(max_delay).to_int(),
          bitpool=@string.parse_int(bitpool).to_int(),
        ),
      )
    [_, "wav-to-sbc", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_sbc(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-msbc", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_sbc(@fs.read_file_to_bytes(input), true),
      )
    [_, "aptx-to-wav", rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aptx_to_wav(@fs.read_file_to_bytes(input), @string.parse_int(rate)),
      )
    [_, "wav-to-aptx", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_aptx(@fs.read_file_to_bytes(input)),
      )
    [_, "s302m-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.s302m_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-s302m", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_s302m(@fs.read_file_to_bytes(input), @string.parse_int(bits)),
      )
    [_, "dvd-lpcm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.dvd_lpcm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "bluray-lpcm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.bluray_lpcm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-bluray-lpcm", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_bluray_lpcm(@fs.read_file_to_bytes(input), @string.parse_int(bits)),
      )
    [_, "daud-to-wav", channels, rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.daud_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(channels),
          @string.parse_int(rate),
        ),
      )
    [_, "wav-to-daud", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_daud(@fs.read_file_to_bytes(input)),
      )
    [_, "planar-s16le-to-wav", channels, rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.planar_s16le_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(channels),
          @string.parse_int(rate),
        ),
      )
    [_, "planar-s16be-to-wav", channels, rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.planar_s16be_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(channels),
          @string.parse_int(rate),
        ),
      )
    [_, "wav-to-tta", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_tta(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-wavpack", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("wav-to-wavpack: expected KEY=VALUE, got \{pair}")
        }
      }
      let bytes = @fs.read_file_to_bytes(input)
      @fs.write_bytes_to_file(
        output,
        if tags.is_empty() {
          @media.wav_to_wavpack(bytes)
        } else {
          @media.wav_to_wavpack_tagged(bytes, tags)
        },
      )
    }
    [_, "wav-to-avi", input, output, ..pairs] => {
     let tags : Array[(String, String)] = []
     for pair in pairs {
       match pair.split_once("=") {
         Some((key, value)) =>
           tags.push((key.to_owned(), value.to_owned()))
         None => fail("wav-to-avi: expected KEY=VALUE")
       }
     }
     let bytes = @fs.read_file_to_bytes(input)
     @fs.write_bytes_to_file(
       output,
       if tags.is_empty() {
         @media.wav_to_avi(bytes)
       } else {
         @media.wav_to_avi_tagged(bytes, tags)
       },
     )
   }
   [_, "wavpack-read-tags", input] => {
      let tags = @media.wavpack_read_tags(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "wavpack-set-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("wavpack-set-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.wavpack_set_tags(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "wav-to-qoa", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_qoa(@fs.read_file_to_bytes(input)),
      )
    [_, "roq-dpcm-to-wav", channels, rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.roq_dpcm_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(channels),
          @string.parse_int(rate),
        ),
      )
    [_, "wav-to-roq-dpcm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_roq_dpcm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-adpcm-wav", codec, block_size, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_adpcm_wav(
          @fs.read_file_to_bytes(input),
          codec,
          @string.parse_int(block_size),
        ),
      )
    [_, "adpcm-wav-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.adpcm_wav_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mp3", bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mp3(@fs.read_file_to_bytes(input), @string.parse_int(bit_rate)),
      )
    [_, "wav-to-mp3-vbr", quality, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mp3_vbr(
          @fs.read_file_to_bytes(input),
          @string.parse_int(quality).to_int(),
        ),
      )
    [_, "wav-to-mp2", bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mp2(@fs.read_file_to_bytes(input), @string.parse_int(bit_rate)),
      )
    [_, "mlp-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mlp_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "truehd-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.truehd_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "g7231-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.g7231_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "dsf-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.dsf_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "dff-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.dff_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "h263-decode", input, index, output] => {
      let (info, frame) = @media.h263_decode_frame(
        @fs.read_file_to_bytes(input), @string.parse_int(index).to_int(),
      )
      @fs.write_bytes_to_file(output, frame)
      println(info.stringify())
    }
    [_, "h261-decode", input, index, output] => {
      let (info, frame) = @media.h261_decode_frame(
        @fs.read_file_to_bytes(input), @string.parse_int(index).to_int(),
      )
      @fs.write_bytes_to_file(output, frame)
      println(info.stringify())
    }
    [_, "voc-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.voc_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "pvf-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.pvf_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "epaf-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.epaf_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "svx-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.svx_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wsd-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wsd_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "sds-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.sds_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "swf-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.swf_audio_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "siff-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.siff_audio_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "lxf-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.lxf_audio_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wsvqa-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wsvqa_audio_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "md5", input] => {
      let result : Json = {
        "ok": true,
        "md5": @media.md5_hex(@fs.read_file_to_bytes(input)),
      }
      println(result.stringify())
    }
    [_, "mxf-primer-tags"] => println(@media.mxf_primer_tags().stringify())
    [_, "mxf-metadata", input] =>
      println(@media.mxf_metadata(@fs.read_file_to_bytes(input)).stringify())
    [_, "mxf-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mxf_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "dv-to-mxf", input, output, ..args] => {
      let wav = match args {
        [] => None
        [path] => Some(@fs.read_file_to_bytes(path))
        _ => fail("mxf: expected at most one PCM WAV input")
      }
      @fs.write_bytes_to_file(output, @media.dv_to_mxf(@fs.read_file_to_bytes(input), wav?))
    }
    [_, "mpeg2-to-mxf", input, output, ..args] => {
      let wav = match args {
        [] => None
        [path] => Some(@fs.read_file_to_bytes(path))
        _ => fail("mxf: expected at most one PCM WAV input")
      }
      @fs.write_bytes_to_file(output, @media.mpeg2_to_mxf(@fs.read_file_to_bytes(input), wav?))
    }
    [_, "crc32", input] => {
      let result : Json = {
        "ok": true,
        "crc32": @media.crc32_hex(@fs.read_file_to_bytes(input)),
      }
      println(result.stringify())
    }
    [_, "images-to-mp4", codec, width, height, frame_ms, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.images_to_mp4(
          codec,
          @string.parse_int(width).to_int(),
          @string.parse_int(height).to_int(),
          @fs.read_file_to_bytes(input),
          @string.parse_int(frame_ms).to_int(),
        ),
      )
    [_, "images-to-mkv", codec, width, height, frame_ms, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.images_to_mkv(
          codec,
          @string.parse_int(width).to_int(),
          @string.parse_int(height).to_int(),
          @fs.read_file_to_bytes(input),
          @string.parse_int(frame_ms).to_int(),
        ),
      )
    [_, "subtitles-to-mp4", from, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.subtitles_to_mp4(@fs.read_file_to_bytes(input), from, "eng"),
      )
    [_, "subtitles-to-mkv", from, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.subtitles_to_mkv(@fs.read_file_to_bytes(input), from, "und"),
      )
    [_, "aea-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aea_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-wma", version, bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wma(
          @fs.read_file_to_bytes(input),
          @string.parse_int(version).to_int(),
          @string.parse_int(bit_rate).to_int(),
        ),
      )
    [_, "xwma-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.xwma_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "xwma-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.xwma_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-wma", version, bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_wma(
          @fs.read_file_to_bytes(input),
          @string.parse_int(version).to_int(),
          @string.parse_int(bit_rate).to_int(),
        ),
      )
    [_, "mkv-wma-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_wma_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-alaw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_alaw(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-mulaw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_mulaw(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-adpcm-ms", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_adpcm_ms(@fs.read_file_to_bytes(input), 1024),
      )
    [_, "wav-to-mkv-adpcm-ms", block_size, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_adpcm_ms(
          @fs.read_file_to_bytes(input),
          @string.parse_int(block_size).to_int(),
        ),
      )
    [_, "mkv-alaw-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_alaw_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-mulaw-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_mulaw_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-adpcm-ms-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_adpcm_ms_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-g722", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_g722(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-g722-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_g722_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-g726", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_g726(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits).to_int(),
        ),
      )
    [_, "mkv-g726-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_g726_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-gsm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_gsm(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-gsm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_gsm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-adpcm-ima", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_adpcm_ima(@fs.read_file_to_bytes(input), 1024),
      )
    [_, "wav-to-mkv-adpcm-ima", block_size, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_adpcm_ima(
          @fs.read_file_to_bytes(input),
          @string.parse_int(block_size).to_int(),
        ),
      )
    [_, "mkv-adpcm-ima-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_adpcm_ima_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-adpcm", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_adpcm(
          @fs.read_file_to_bytes(input),
          codec,
          1024,
        ),
      )
    [_, "wav-to-mkv-adpcm", codec, block_size, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_adpcm(
          @fs.read_file_to_bytes(input),
          codec,
          @string.parse_int(block_size).to_int(),
        ),
      )
    [_, "mkv-adpcm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_adpcm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-alac-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_alac_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-alac-to-m4a", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_alac_to_m4a(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-alac-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_alac_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-ima4-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_ima4_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-ima4-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_ima4_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-ima4-to-aiff", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_ima4_to_aiff(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-pcm-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_pcm_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-pcm-to-aiff", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_pcm_to_aiff(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-pcm-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_pcm_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "aiff-ima4-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aiff_ima4_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "aiff-ima4-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aiff_ima4_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "aiff-pcm-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aiff_pcm_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "aiff-pcm-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aiff_pcm_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "aiff-pcm-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.aiff_pcm_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "caf-pcm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.caf_pcm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-caf-alac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_alac(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-m4a-alac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_m4a_alac(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mov-ima4", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mov_ima4(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mov-pcm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mov_pcm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mov-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mov_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mov-alac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mov_alac(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-caf-pcm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_pcm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-caf-ima4", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_ima4(@fs.read_file_to_bytes(input)),
      )
    [_, "mp4-alac-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mp4_alac_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mp4-alac-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mp4_alac_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "mp4-alac-to-m4a", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mp4_alac_to_m4a(@fs.read_file_to_bytes(input)),
      )
    [_, "mp4-alac-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mp4_alac_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-ima4-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_ima4_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-pcm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_pcm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-pcm-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_pcm_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-pcm-to-aiff", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_pcm_to_aiff(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-pcm-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_pcm_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-mp3-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_mp3_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-mp3-to-raw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_mp3_to_raw(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-flac-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_flac_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-flac-to-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_flac_to_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-flac-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_flac_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-flac-to-ogg-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_flac_to_ogg_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-gsm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_gsm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-gsm-to-raw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_gsm_to_raw(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-ima4-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_ima4_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "mov-ima4-to-aiff", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mov_ima4_to_aiff(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-alac-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_alac_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-alac-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_alac_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-alac-to-m4a", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_alac_to_m4a(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-flac-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_flac_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-flac-to-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_flac_to_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-flac-to-ogg-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_flac_to_ogg_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-flac-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_flac_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-vorbis-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_vorbis_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-vorbis-to-ogg", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_vorbis_to_ogg(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-mp3-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_mp3_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-pcm-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_pcm_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-pcm-to-caf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_pcm_to_caf(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-pcm-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_pcm_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-pcm-to-aiff", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_pcm_to_aiff(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-mpeg-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_mpeg_audio_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-mpeg-audio-to-raw", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_mpeg_audio_to_raw(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-speex-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_speex_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-speex-to-ogg", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_speex_to_ogg(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-tta-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_tta_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-tta-to-tta", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_tta_to_tta(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-wavpack-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_wavpack_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mkv-wavpack-to-wavpack", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mkv_wavpack_to_wavpack(@fs.read_file_to_bytes(input)),
      )
    [_, "wma-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wma_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wmavoice-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wmavoice_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wmapro-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wmapro_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wmalossless-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wmalossless_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-swf", "adpcm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_swf_adpcm(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-swf", "adpcm", "avm2", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_swf_adpcm(@fs.read_file_to_bytes(input), true),
      )
    [_, "wav-to-swf", bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_swf(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bit_rate).to_int(),
          false,
        ),
      )
    [_, "wav-to-swf", bit_rate, "avm2", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_swf(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bit_rate).to_int(),
          true,
        ),
      )
    [_, "wav-to-lxf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_lxf(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-flv", "adpcm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_flv_adpcm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-flv", bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_flv(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bit_rate).to_int(),
        ),
      )
    [_, "flv-audio-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.flv_audio_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "spdif-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.spdif_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "ircam-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ircam_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "sox-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.sox_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "sphere-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.sphere_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "avr-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.avr_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wve-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wve_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "mmf-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mmf_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "msnsiren-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.msnsiren_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "ra144-to-wav", sample_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ra144_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(sample_rate).to_int(),
        ),
      )
    [_, "ra288-to-wav", sample_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.ra288_to_wav(
          @fs.read_file_to_bytes(input),
          @string.parse_int(sample_rate).to_int(),
        ),
      )
    [_, "atrac3-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.atrac3_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "oma-atrac3-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.oma_atrac3_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "oma-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.oma_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "realmedia-atrac3-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.realmedia_atrac3_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "realmedia-ra144-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.realmedia_ra144_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "sol-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.sol_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "apc-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.apc_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "maud-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.maud_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "derf-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.derf_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "wady-to-wav", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wady_to_wav(@fs.read_file_to_bytes(input)),
      )
    [_, "flac-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.flac_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "flac-to-mov", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.flac_to_mov(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-flac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_flac(@fs.read_file_to_bytes(input)),
      )
    [_, "vorbis-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.vorbis_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-vorbis", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_vorbis(@fs.read_file_to_bytes(input)),
      )
    [_, "mp3-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mp3_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "mp2-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.mp2_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-mp3", bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_mp3(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bit_rate).to_int(),
        ),
      )
    [_, "wav-to-mkv-mp2", bit_rate, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_mp2(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bit_rate).to_int(),
        ),
      )
    [_, "wav-to-mkv-alac", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_alac(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-pcm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_pcm(@fs.read_file_to_bytes(input)),
      )
    [_, "speex-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.speex_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "tta-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.tta_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-tta", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_tta(@fs.read_file_to_bytes(input)),
      )
    [_, "wavpack-to-mkv", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wavpack_to_mkv(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mkv-wavpack", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mkv_wavpack(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-mp3-vbr-tagged", quality, xing, title, artist, album, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mp3_vbr_tagged(
          @fs.read_file_to_bytes(input),
          @string.parse_int(quality).to_int(),
          xing != "0",
          if title == "-" {
            ""
          } else {
            title
          },
          if artist == "-" {
            ""
          } else {
            artist
          },
          if album == "-" {
            ""
          } else {
            album
          },
        ),
      )
    [_, "wav-to-mp3-tagged", bit_rate, xing, title, artist, album, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mp3_tagged(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bit_rate).to_int(),
          xing != "0",
          if title == "-" {
            ""
          } else {
            title
          },
          if artist == "-" {
            ""
          } else {
            artist
          },
          if album == "-" {
            ""
          } else {
            album
          },
        ),
      )
    [_, "wav-to-ircam", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_ircam(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-sox", endian, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_sox(@fs.read_file_to_bytes(input), endian == "be"),
      )
    [_, "wav-to-sphere", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_sphere(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-wve", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wve(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-rm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_rm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-read-tags", input] => {
      let tags = @media.wav_read_tags(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "wav-read-bext", input] => {
      let bext = @media.wav_read_bext(@fs.read_file_to_bytes(input))
      let value : Json = match bext {
        Some(b) => @media.wav_bext_json(b)
        None => null
      }
      println(value.stringify())
    }
    [_, "wav-set-bext", input, output, ..pairs] => {
      let bytes = @fs.read_file_to_bytes(input)
      if pairs.is_empty() {
        @fs.write_bytes_to_file(output, @media.wav_remove_bext(bytes))
      } else {
        let mut description = ""
        let mut originator = ""
        let mut originator_reference = ""
        let mut origination_date = ""
        let mut origination_time = ""
        let mut time_reference = "0"
        let mut umid = ""
        let mut coding_history = ""
        for pair in pairs {
          match pair.split_once("=") {
            Some((key, value)) => {
              let value = value.to_owned()
              match key {
                "description" => description = value
                "originator" => originator = value
                "originator_reference" => originator_reference = value
                "origination_date" => origination_date = value
                "origination_time" => origination_time = value
                "time_reference" => time_reference = value
                "umid" => umid = value
                "coding_history" => coding_history = value
                _ => fail("wav-set-bext: unknown key '\{key}'")
              }
            }
            None => fail("wav-set-bext: expected KEY=VALUE, got \{pair}")
          }
        }
        @fs.write_bytes_to_file(
          output,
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
        )
      }
    }
    [_, "flac-read-tags", input] => {
      let tags = @media.flac_read_tags(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "mp3-read-tags", input] => {
      let tags = @media.mp3_read_tags(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "mp3-set-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      let mut write_id3v1 = false
      for pair in pairs {
        if pair == "--id3v1" {
          write_id3v1 = true
          continue
        }
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("mp3-set-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      let bytes = @fs.read_file_to_bytes(input)
      let tagged = @media.mp3_set_tags(bytes, tags)
      @fs.write_bytes_to_file(
        output,
        if write_id3v1 {
          @media.mp3_set_id3v1(tagged, tags)
        } else {
          tagged
        },
      )
    }
    [_, "mp3-read-id3v1", input] => {
      let tags = @media.mp3_read_id3v1(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "mp3-set-id3v1", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("mp3-set-id3v1: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.mp3_set_id3v1(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "mkv-read-tags", input] => {
      let tags = @media.mkv_read_tags(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "mkv-add-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("mkv-add-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.mkv_add_tags(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "mkv-set-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("mkv-set-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.mkv_set_tags(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "flac-set-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("flac-set-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.flac_set_tags(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "wav-set-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("wav-set-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.wav_set_tags(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "w64-set-tags", input, output, ..pairs] => {
      let tags : Array[(String, String)] = []
      for pair in pairs {
        match pair.split_once("=") {
          Some((key, value)) =>
            tags.push((key.to_owned(), value.to_owned()))
          None => fail("w64-set-tags: expected KEY=VALUE, got \{pair}")
        }
      }
      @fs.write_bytes_to_file(
        output,
        @media.w64_set_tags(@fs.read_file_to_bytes(input), tags),
      )
    }
    [_, "w64-read-tags", input] => {
      let tags = @media.w64_read_tags(@fs.read_file_to_bytes(input))
      println(@media.tags_json(tags).stringify())
    }
    [_, "wav-to-w64-adpcm", codec, block_size, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_w64_adpcm(
          @fs.read_file_to_bytes(input),
          codec,
          @string.parse_int(block_size),
        ),
      )
    [_, "wav-to-voc", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_voc(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-svx", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_svx(@fs.read_file_to_bytes(input), @string.parse_int(bits)),
      )
    [_, "wav-to-avr", bits, signed, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_avr(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
          @string.parse_int(signed) != 0,
        ),
      )
    [_, "wav-to-maud", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_maud(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-mmf", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mmf(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-wav-gsm49", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_gsm49(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-w64-gsm49", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_gsm49(@fs.read_file_to_bytes(input), true),
      )
    [_, "wav-to-wav-g722", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_g722(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-wav-g726", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_g726(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
        ),
      )
    [_, "wav-to-au-g722", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_au_g722(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-au-g726le", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_au_g726le(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
        ),
      )
    [_, "wav-to-caf-gsm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_gsm(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-caf-gsm49", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_gsm(@fs.read_file_to_bytes(input), true),
      )
    [_, "wav-to-caf-flac", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_flac(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
        ),
      )
    [_, "wav-to-caf-mp2", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_mp2(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-caf-mp3", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_mp3(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-caf-adpcm", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_adpcm(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-caf-samples", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_caf_samples(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-mov-gsm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_mov_gsm(@fs.read_file_to_bytes(input)),
      )
    [_, "wav-to-wav-flac", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_flac(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
          false,
        ),
      )
    [_, "wav-to-w64-flac", bits, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_flac(
          @fs.read_file_to_bytes(input),
          @string.parse_int(bits),
          true,
        ),
      )
    [_, "wav-to-w64-samples", codec, input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_w64_samples(@fs.read_file_to_bytes(input), codec),
      )
    [_, "wav-to-wav-dfpwm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_dfpwm(@fs.read_file_to_bytes(input), false),
      )
    [_, "wav-to-w64-dfpwm", input, output] =>
      @fs.write_bytes_to_file(
        output,
        @media.wav_to_wav_dfpwm(@fs.read_file_to_bytes(input), true),
      )
    _ => fail("restricted: invalid arguments; use --help")
  }
}
///|
fn wav_split_output_path(output : String, name : String) -> String {
  let mut cut = output.length()
  for i in 0..<output.length() {
    if output[i] == '.' {
      cut = i
    } else if output[i] == '/' || output[i] == '\\' {
      cut = output.length()
    }
  }
  "\{output[:cut]}_\{name}\{output[cut:]}"
}
