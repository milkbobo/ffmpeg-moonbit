///|
/// `dump-packets` - the second JSON CLI command (proposal deliverable ②):
///
///   moon run cmd/dump-packets -- <media-file> [--stream N] [--limit N] [--seek SECONDS]
///
/// Reads the file through the unified playback API and prints one JSON
/// object per packet (ffprobe `-show_packets` style, one per line):
/// `stream_index`, `pts_ms` (the container's own timebase, converted to
/// milliseconds), `size` and `flags` (`K` = keyframe). `--stream N` keeps
/// only stream N's packets; `--limit N` caps the number of emitted lines.
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "usage: dump-packets <media-file> [--stream N] [--limit N] [--seek SECONDS] [--g726-bits 2..5]",
    )
    println(
      "  prints one JSON packet record per line, ffprobe -show_packets style",
    )
    return
  }
  let mut path = ""
  let mut stream = -1
  let mut limit = -1
  let mut seek : Double? = None
  let mut g726_bits = 4
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--seek" {
      if i + 1 >= args.length() {
        fail("dump-packets: --seek requires a value")
      }
      seek = Some(@string.parse_double(args[i + 1]) catch {
        _ => fail("dump-packets: --seek expects seconds, got \{args[i + 1]}")
      })
      i = i + 2
    } else if a == "--stream" || a == "--limit" || a == "--g726-bits" {
      if i + 1 >= args.length() {
        fail("dump-packets: \{a} requires a value")
      }
      let v = @string.parse_int(args[i + 1]) catch {
        _ => fail("dump-packets: \{a} expects a number, got \{args[i + 1]}")
      }
      if a == "--stream" {
        stream = v
      } else if a == "--g726-bits" {
        g726_bits = v
      } else {
        limit = v
      }
      i = i + 2
    } else if path == "" {
      path = a
      i = i + 1
    } else {
      fail("dump-packets: unexpected extra argument \{a}")
    }
  }
  if path == "" {
    fail("dump-packets: no input file")
  }
  let data = @fs.read_file_to_bytes(path)
  let fetch = @avf.media_fetch_local(path, full => {
    try @fs.read_file_to_bytes(full) |> Ok catch {
      _ => Err("cannot read \{full}")
    }
  })
  let mf = @avf.MediaFile::open(data, filename=path, g726_bits~, fetch=Some(fetch)) catch {
    e => fail("dump-packets: \{path}: \{e.message()}")
  }
  match seek {
    Some(seconds) => {
      let target = match mf.start_time_seconds() {
        Some(start) => seconds + start
        None => seconds
      }
      let audio_stream = stream >= 0 && stream < mf.streams().length() &&
        mf.streams()[stream].media_type == @avf.MediaType::Audio
      let sought = if audio_stream { mf.seek_audio(target) } else { mf.seek(target) }
      if !sought {
        fail("dump-packets: \{path}: seek is unsupported or invalid")
      }
    }
    None => ()
  }
  // One JSON record per line; the trailing newline the renderer appends
  // plus println's own leaves a final blank line, which JSONL consumers
  // tolerate (core has no newline-free print intrinsic).
  println(mf.dump_packets_json(stream~, limit~))
}
