///|
/// `write-hls` - package an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 as an HLS VOD
/// directory. MPEG-TS and fMP4 output accept AAC, AC-3 or E-AC-3; fMP4 also
/// accepts Opus.
///
///   moon run cmd/write-hls -- input.mp4 --output-dir hls [--format ts|fmp4]
///       [--segment-time SECONDS] [--playlist-name index.m3u8]
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "usage: write-hls <input.mp4> --output-dir <dir> [--format ts|fmp4] [--segment-time SECONDS] [--playlist-name NAME] [--key-file PATH] [--key-uri NAME] [--iv HEX] [--media-sequence N]",
    )
    return
  }
  let mut input = ""
  let mut output_dir = ""
  let mut format = "ts"
  let mut segment_time = 2.0
  let mut playlist_name = "index.m3u8"
  let mut key_file = ""
  let mut key_uri = "key.bin"
  let mut iv_text = ""
  let mut media_sequence = 0L
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    let takes_value = a == "--output-dir" ||
      a == "--format" ||
      a == "--segment-time" ||
      a == "--playlist-name" ||
      a == "--key-file" ||
      a == "--key-uri" ||
      a == "--iv" ||
      a == "--media-sequence"
    if takes_value && i + 1 < args.length() {
      let value = args[i + 1]
      if a == "--output-dir" {
        output_dir = value
      } else if a == "--format" {
        format = value
      } else if a == "--segment-time" {
        segment_time = @string.parse_double(value) catch {
          _ => fail("write-hls: --segment-time expects seconds, got \{value}")
        }
      } else if a == "--playlist-name" {
        playlist_name = value
      } else if a == "--key-file" {
        key_file = value
      } else if a == "--key-uri" {
        key_uri = value
      } else if a == "--iv" {
        iv_text = value
      } else {
        media_sequence = @string.parse_int64(value) catch {
          _ =>
            fail("write-hls: --media-sequence expects an integer, got \{value}")
        }
      }
      i += 2
    } else if takes_value {
      fail("write-hls: \{a} requires a value")
    } else if input == "" {
      input = a
      i += 1
    } else {
      fail("write-hls: unexpected extra argument \{a}")
    }
  }
  if input == "" || output_dir == "" {
    fail("write-hls: input and --output-dir are required")
  }
  if playlist_name == "" ||
    playlist_name.contains("/") ||
    playlist_name.contains("\\") {
    fail("write-hls: --playlist-name must be a file name")
  }
  let key = if key_file == "" {
    None
  } else {
    let material = @fs.read_file_to_bytes(key_file)
    if material.length() != 16 {
      fail("write-hls: --key-file must contain exactly 16 bytes")
    }
    Some(material)
  }
  let iv : Bytes? = if iv_text == "" {
    None
  } else {
    if key is None {
      fail("write-hls: --iv requires --key-file")
    }
    match @avf.hls_parse_iv(iv_text) {
      Some(v) => Some(v)
      None => fail("write-hls: --iv expects 32 hexadecimal digits")
    }
  }
  let data = @fs.read_file_to_bytes(input)
  let pkg = match
    @avf.av_hls_write(
      data,
      format~,
      segment_time~,
      playlist_uri=playlist_name,
      key~,
      key_uri~,
      iv~,
      media_sequence~,
    ) {
    Ok(v) => v
    Err(e) => {
      println("write-hls: \{input}: \{e}")
      fail("write-hls failed")
    }
  }
  @fs.create_dir(output_dir) catch {
    _ => ()
  }
  for (name, bytes) in pkg.files {
    @fs.write_bytes_to_file(output_dir + "/" + name, bytes)
  }
  let lower_format = format.to_lower()
  let mut overhead = if lower_format == "fmp4" || lower_format == "mp4" {
    2
  } else {
    1
  }
  if key_file != "" {
    overhead += 1
  }
  println(
    "input=\{input} output_dir=\{output_dir} format=\{format} segments=\{pkg.files.length() - overhead} playlist=\{output_dir}/\{pkg.playlist_uri}",
  )
}
