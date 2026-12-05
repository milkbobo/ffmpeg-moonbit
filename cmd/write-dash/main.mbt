///|
/// `write-dash` - package an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 as a static
/// DASH VOD directory.
///
///   moon run cmd/write-dash -- input.mp4 --output-dir dash [--segment-time SECONDS]
///       [--mpd-name manifest.mpd] [--key-file KEY] [--kid HEX]
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "usage: write-dash <input.mp4> --output-dir <dir> [--segment-time SECONDS] [--mpd-name NAME] [--key-file KEY] [--kid HEX]",
    )
    return
  }
  let mut input = ""
  let mut output_dir = ""
  let mut segment_time = 2.0
  let mut mpd_name = "manifest.mpd"
  let mut key_file = ""
  let mut kid_text = ""
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if (
        a == "--output-dir" ||
        a == "--segment-time" ||
        a == "--mpd-name" ||
        a == "--key-file" ||
        a == "--kid"
      ) &&
      i + 1 < args.length() {
      let value = args[i + 1]
      if a == "--output-dir" {
        output_dir = value
      } else if a == "--segment-time" {
        segment_time = @string.parse_double(value) catch {
          _ => fail("write-dash: --segment-time expects seconds, got \{value}")
        }
      } else if a == "--mpd-name" {
        mpd_name = value
      } else if a == "--key-file" {
        key_file = value
      } else {
        kid_text = value
      }
      i += 2
    } else if a == "--output-dir" ||
      a == "--segment-time" ||
      a == "--mpd-name" ||
      a == "--key-file" ||
      a == "--kid" {
      fail("write-dash: \{a} requires a value")
    } else if input == "" {
      input = a
      i += 1
    } else {
      fail("write-dash: unexpected extra argument \{a}")
    }
  }
  if input == "" || output_dir == "" {
    fail("write-dash: input and --output-dir are required")
  }
  if mpd_name == "" || mpd_name.contains("/") || mpd_name.contains("\\") {
    fail("write-dash: --mpd-name must be a file name")
  }
  let key : Bytes? = if key_file == "" {
    None
  } else {
    let material = @fs.read_file_to_bytes(key_file)
    if material.length() != 16 {
      fail("write-dash: --key-file must contain exactly 16 bytes")
    }
    Some(material)
  }
  let kid : Bytes? = if kid_text == "" {
    None
  } else {
    match @avf.hls_parse_iv(kid_text) {
      Some(value) => Some(value)
      None => fail("write-dash: --kid expects 32 hexadecimal digits")
    }
  }
  if (key is None) != (kid is None) {
    fail("write-dash: --key-file and --kid must be supplied together")
  }
  let data = @fs.read_file_to_bytes(input)
  let pkg = match
    @avf.av_dash_write(data, segment_time~, mpd_uri=mpd_name, key~, kid~) {
    Ok(v) => v
    Err(e) => {
      println("write-dash: \{input}: \{e}")
      fail("write-dash failed")
    }
  }
  @fs.create_dir(output_dir) catch {
    _ => ()
  }
  for (name, bytes) in pkg.files {
    @fs.write_bytes_to_file(output_dir + "/" + name, bytes)
  }
  let segments = (pkg.files.length() - 3) / 2
  println(
    "input=\{input} output_dir=\{output_dir} segments=\{segments} mpd=\{output_dir}/\{pkg.mpd_uri}",
  )
}
