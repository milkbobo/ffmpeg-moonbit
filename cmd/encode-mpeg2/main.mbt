/// `encode-mpeg2`: planar 8-bit yuv420p raw frames in, an MPEG-2 elementary
/// stream out, using the pure-MoonBit intra-only `Mpeg2Encoder`.
/// Every picture is an I picture (closed GOP), suitable for MPEG-TS/PS
/// carriage and random access.

///|
fn parse_int(s : String, what : String) -> Int raise {
  @string.parse_int(s) catch {
    _ => fail("encode-mpeg2: invalid \{what}: \{s}")
  }
}

///|
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "usage: encode-mpeg2 input.yuv --width W --height H --output out.m2v",
    )
    println("  planar 8-bit yuv420p: Y (W*H) + U,V (ceil(W/2)*ceil(H/2)) per frame")
    println("  [--q 1..=31]         quantiser_scale_code (default 4)")
    println("  [--fps-code 1..=8]   MPEG frame_rate_code (default 3 = 25 fps)")
    println("  [--aspect 1..=14]    aspect_ratio_information (default 1 = square)")
    return
  }
  let mut input = ""
  let mut output = ""
  let mut width = 0
  let mut height = 0
  let mut q = 4
  let mut fps_code = 3
  let mut aspect = 1
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--width" {
      i += 1
      width = parse_int(args[i], "--width")
    } else if a == "--height" {
      i += 1
      height = parse_int(args[i], "--height")
    } else if a == "--output" {
      i += 1
      output = args[i]
    } else if a == "--q" {
      i += 1
      q = parse_int(args[i], "--q")
    } else if a == "--fps-code" {
      i += 1
      fps_code = parse_int(args[i], "--fps-code")
    } else if a == "--aspect" {
      i += 1
      aspect = parse_int(args[i], "--aspect")
    } else if a == "--help" || a == "-h" {
      println("encode-mpeg2 input.yuv --width W --height H --output out.m2v")
      return
    } else if input == "" {
      input = a
    } else {
      fail("encode-mpeg2: unexpected argument \{a}")
    }
    i += 1
  }
  if input == "" || output == "" || width <= 0 || height <= 0 {
    fail("encode-mpeg2: input, --output, --width and --height are required")
  }
  let enc = @mpeg12_encode.Mpeg2Encoder::new(width, height)
  enc.set_quantiser_scale_code(q)
  enc.set_frame_rate_code(fps_code)
  enc.set_aspect_ratio(aspect)
  let raw = @fs.read_file_to_bytes(input)
  let cw = (width + 1) / 2
  let ch = (height + 1) / 2
  let ysize = width * height
  let csize = cw * ch
  let frame_size = ysize + 2 * csize
  if raw.length() == 0 || raw.length() % frame_size != 0 {
    fail(
      "encode-mpeg2: input must contain complete yuv420p frames (\{frame_size} bytes each), got \{raw.length()}",
    )
  }
  let out : Array[Byte] = []
  for b in enc.sequence_header() {
    out.push(b)
  }
  let mut count = 0
  for off = 0; off < raw.length(); off = off + frame_size {
    let y = raw[off:off + ysize].to_owned()
    let u = raw[off + ysize:off + ysize + csize].to_owned()
    let v = raw[off + ysize + csize:off + frame_size].to_owned()
    for b in enc.encode_frame(y, u, v) {
      out.push(b)
    }
    count += 1
  }
  for b in @mpeg12_encode.mpeg2_sequence_end() {
    out.push(b)
  }
  let stream = Bytes::from_array(out)
  @fs.write_bytes_to_file(output, stream)
  println(
    "{\"codec\":\"mpeg2video\",\"profile\":\"intra\",\"format\":\"mpeg2video\",\"pix_fmt\":\"yuv420p\",\"width\":\{width},\"height\":\{height},\"frames\":\{count},\"q\":\{q},\"bytes\":\{stream.length()}}",
  )
}

