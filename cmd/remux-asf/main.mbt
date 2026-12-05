///|
/// `remux-asf` - rewrite an ASF/WMA/WMV file through the MoonBit muxer.
///
///   moon run cmd/remux-asf -- input.wmv --output output.wmv [--packet-size N]
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println("usage: remux-asf <input> --output <output> [--packet-size N]")
    return
  }
  let mut input = ""
  let mut output = ""
  let mut packet_size = 0
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if (a == "--output" || a == "--packet-size") && i + 1 < args.length() {
      if a == "--output" {
        output = args[i + 1]
      } else {
        packet_size = @string.parse_int(args[i + 1]) catch {
          _ => fail("remux-asf: --packet-size expects a number")
        }
      }
      i += 2
    } else if a == "--output" || a == "--packet-size" {
      fail("remux-asf: \{a} requires a value")
    } else if input == "" {
      input = a
      i += 1
    } else {
      fail("remux-asf: unexpected extra argument \{a}")
    }
  }
  if input == "" || output == "" {
    fail("remux-asf: input and --output are required")
  }
  let data = @fs.read_file_to_bytes(input)
  let remuxed = match @avf.av_asf_remux(data, packet_size~) {
    Ok(v) => v
    Err(e) => fail("remux-asf: \{input}: \{e}")
  }
  @fs.write_bytes_to_file(output, remuxed)
  println("input=\{input} output=\{output} bytes=\{remuxed.length()}")
}
