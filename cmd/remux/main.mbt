///|
/// `remux` - rewrite a media file without re-encoding.
///
///   moon run cmd/remux -- input --output output [--format FORMAT]
///
/// ASF supports H.264/MJPEG + WMA; MPEG-TS supports H.264/HEVC +
/// AAC/AC-3/E-AC-3/MP3/Opus and accepts Matroska H.264/HEVC + AAC/AC-3/
/// E-AC-3/MP3/Opus, audio-only Matroska/WebM AAC/AC-3/E-AC-3/MP3/Opus,
/// FLV H.264/HEVC + AAC/MP3/Opus, audio-only FLV
/// AAC/MP3/Opus, AVI H.264 + optional AAC/MP3 (or video-only H.264 /
/// audio-only AAC/MP3), audio-only MPEG-TS AAC/AC-3/E-AC-3/MP3/Opus, or
/// audio-only Ogg Opus input;
/// Matroska supports H.264/HEVC/VP9/AV1 +
/// AAC/AC-3/E-AC-3/MP3/Opus/FLAC/Vorbis and also accepts audio-only
/// Matroska/WebM AAC/AC-3/E-AC-3/MP3/Opus/Vorbis/FLAC, MP4 input with one
/// H.264/HEVC/VP9/AV1 video track and optional AAC/Opus/MP3/AC-3/E-AC-3
/// audio or audio-only MP4 AAC/Opus/MP3/AC-3/E-AC-3 audio,
/// FLV input with one H.264/HEVC/VP9/AV1 video track and optional
/// AAC/MP3/Opus audio or audio-only FLV AAC/MP3/Opus,
/// MPEG-TS input with one H.264/HEVC video track and
/// optional AAC/AC-3/E-AC-3/MP3/Opus audio (or audio-only
/// Opus/AAC/AC-3/E-AC-3/MP3), or AVI input with H.264 + optional
/// AAC/MP3 (or video-only H.264 / audio-only AAC/MP3);
/// MP4 same-container rewrite supports H.264/HEVC/VP9/AV1 +
/// AAC/Opus/MP3/AC-3/E-AC-3, audio-only AAC/Opus/MP3/AC-3/E-AC-3 or
/// video-only H.264/HEVC/VP9/AV1, also accepts
/// Matroska/WebM with one H.264/HEVC/VP9/AV1 video track and optional AAC/Opus/MP3/
/// AC-3/E-AC-3 audio, audio-only Matroska/WebM AAC/Opus/MP3/AC-3/E-AC-3 or
/// video-only H.264/HEVC/VP9/AV1, FLV H.264/HEVC/VP9/AV1 + AAC/MP3/Opus,
/// audio-only FLV AAC/MP3/Opus or video-only FLV H.264/HEVC/VP9/AV1,
/// MPEG-TS H.264/HEVC +
/// AAC/AC-3/E-AC-3/MP3/Opus (or audio-only Opus/AAC/AC-3/E-AC-3/MP3, or
/// video-only H.264/HEVC), AVI H.264 + optional AAC/MP3 (or video-only
/// H.264 / audio-only AAC/MP3), and
/// audio-only Ogg Opus
/// input; WebM accepts MP4
/// or Matroska/WebM with one VP9/AV1 video track and optional Opus or
/// Vorbis audio (audio-only Matroska/WebM audio accepts Opus or Vorbis), and
/// both WebM and Matroska accept audio-only Ogg Opus/Vorbis input, and Matroska
/// also accepts audio-only Ogg FLAC input; WebM also
/// accepts audio-only Opus MP4 input, Enhanced FLV VP9/AV1 + optional Opus
/// input, or audio-only Enhanced FLV Opus. The output
/// container is inferred from the extension unless `--format` is supplied.
/// MP4 to MPEG-TS accepts one H.264/HEVC video track with optional
/// AAC-LC, AC-3, E-AC-3 or Opus audio, or audio-only AAC-LC, AC-3, E-AC-3
/// or Opus. FLV output
/// supports one H.264/HEVC video track (or H.264/HEVC/VP9/AV1 from MP4,
/// Matroska, FLV or AVI, the AVI audio being mono/stereo AAC/MP3) with
/// optional mono/stereo AAC/MP3/Opus audio (Opus and VP9/AV1 use Enhanced
/// FLV) from MP4, Matroska, MPEG-TS, FLV or AVI, audio-only mono/stereo
/// AAC/MP3/Opus from MP4, Matroska, MPEG-TS, FLV or AVI, plus audio-only Ogg
/// Opus input; FLV input may also be video-only H.264/HEVC/VP9/AV1.
/// AVI output supports one H.264 video
/// track with optional one AAC/MP3
/// audio track, a video-only H.264 track, or an audio-only AAC/MP3 track,
/// from MP4, Matroska, MPEG-TS, FLV or AVI. Ogg Opus output accepts
/// audio-only Opus MP4, Matroska/WebM, audio-only Enhanced FLV Opus,
/// audio-only MPEG-TS Opus or Ogg Opus input; Ogg Vorbis output accepts
/// audio-only Vorbis Matroska/WebM or Ogg Vorbis input; Ogg FLAC output
/// accepts native FLAC, audio-only Matroska FLAC or Ogg FLAC input.
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println("usage: remux <input> --output <output> [--format asf|mpegts|matroska|mp4|webm|flv|avi|ogg|opus]")
    return
  }
  let mut input = ""
  let mut output = ""
  let mut format = ""
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if (a == "--output" || a == "--format") && i + 1 < args.length() {
      if a == "--output" { output = args[i + 1] } else { format = args[i + 1] }
      i += 2
    } else if a == "--output" || a == "--format" {
      fail("remux: \{a} requires a value")
    } else if input == "" {
      input = a
      i += 1
    } else {
      fail("remux: unexpected extra argument \{a}")
    }
  }
  if input == "" || output == "" { fail("remux: input and --output are required") }
  if format == "" {
    let lower = output.to_lower()
    format = if lower.has_suffix(".wmv") || lower.has_suffix(".wma") || lower.has_suffix(".asf") {
      "asf"
    } else if lower.has_suffix(".ts") || lower.has_suffix(".m2ts") {
      "mpegts"
    } else if lower.has_suffix(".mkv") || lower.has_suffix(".mka") {
      "matroska"
    } else if lower.has_suffix(".mp4") || lower.has_suffix(".m4v") ||
      lower.has_suffix(".m4a") {
      "mp4"
    } else if lower.has_suffix(".webm") {
      "webm"
    } else if lower.has_suffix(".flv") {
      "flv"
    } else if lower.has_suffix(".avi") {
      "avi"
    } else if lower.has_suffix(".ogg") || lower.has_suffix(".oga") {
      "ogg"
    } else if lower.has_suffix(".opus") {
      "opus"
    } else {
      fail("remux: cannot infer output format; use --format")
    }
  }
  let data = @fs.read_file_to_bytes(input)
  let remuxed = match @avf.av_remux_to(data, output_format=format) {
    Ok(v) => v
    Err(e) => {
      println("remux: \{input}: \{e}")
      fail("remux failed")
    }
  }
  @fs.write_bytes_to_file(output, remuxed)
  println("input=\{input} output=\{output} format=\{format} bytes=\{remuxed.length()}")
}
