// Minimal runnable example for MoonFFmpeg.
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn minimal_usage() -> Unit {
  println("usage: minimal <input> [--remux <format> <output>]")
  println("")
  println("Probe a media file and print its JSON report. With --remux, also")
  println("rewrite the input into another container using the libavformat facade.")
  println("")
  println("examples:")
  println("  moon run --target wasm examples/minimal -- demo/sample.mp4")
  println(
    "  moon run --target wasm examples/minimal -- demo/sample.mp4 --remux matroska sample.mkv",
  )
  println("formats: mp4, matroska, webm, mpegts, flv, avi, ogg, opus")
}

///|
fn main raise {
  let args = @env.args()
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    minimal_usage()
    return
  }
  let input = args[1]
  let mut remux : (String, String)? = None
  if args.length() > 2 {
    if args.length() == 5 && args[2] == "--remux" {
      remux = Some((args[3], args[4]))
    } else {
      eprintln("minimal: expected [--remux <format> <output>]")
      minimal_usage()
      fail("minimal: invalid arguments")
    }
  }
  let data = @fs.read_file_to_bytes(input)
  let media = @avf.MediaFile::open(data, filename=input) catch {
    error => {
      eprintln("minimal: cannot open \{input}: \{error.message()}")
      fail("minimal: open failed")
    }
  }
  println(media.probe_json())
  match remux {
    Some((format, output)) => {
      let remuxed = match @avf.av_remux_to(data, output_format=format) {
        Ok(bytes) => bytes
        Err(error) => {
          eprintln("minimal: remux failed: \{error}")
          fail("minimal: remux failed")
        }
      }
      @fs.write_bytes_to_file(output, remuxed)
      println(
        "remuxed \{input} -> \{output} (\{remuxed.length()} bytes, format=\{format})",
      )
    }
    None => ()
  }
}
