/// `encode-mpeg1`: planar 8-bit yuv420p frames in, an MPEG-1 Video
/// elementary stream out, using the pure-MoonBit `Mpeg1Encoder`. With
/// `--gop 1` (the default) every picture is an I picture; `--gop N` emits an
/// I picture every N frames and P pictures in between. Optional motion search
/// supports integer-pixel shifts and half-pixel refinement for P and B
/// pictures.
/// Copyright (c) 2000-2004 Fabrice Bellard, Michael Niedermayer and the FFmpeg developers.
/// MoonBit port by the project contributors, 2026-12-31.
/// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
fn parse_int(s : String, what : String) -> Int raise {
  @string.parse_int(s) catch {
    _ => fail("encode-mpeg1: invalid \{what}: \{s}")
  }
}

///|
fn parse_matrix(s : String, what : String) -> Array[Int] raise {
  let values : Array[Int] = []
  for part in s.split(",") {
    values.push(parse_int(part.to_owned(), what))
  }
  if values.length() != 64 {
    fail("encode-mpeg1: \{what} requires 64 comma-separated values")
  }
  values
}

///|
fn print_usage() -> Unit {
  println("usage: encode-mpeg1 input.yuv --width W --height H --output out.m1v")
  println("  planar 8-bit Y, U, V (yuv420p) input")
  println("  [--q 1..=31]         quantiser_scale_code (default 4)")
  println("  [--fps-code 1..=8]   MPEG frame_rate_code (default 3 = 25 fps)")
  println("  [--aspect 1..=14]    aspect_ratio_information (default 1 = square)")
  println("  [--gop 1..=1024]     I-frame interval (default 1 = all intra)")
  println("  [--bframes 0..=1022] maximum B pictures between references (default 0)")
  println("  [--motion-search]    search integer-pixel motion for P frames")
  println("  [--half-pel]         enable motion search with half-pixel refinement")
  println("  [--motion-range 1..=15]  enable motion search and set its pixel range (default 6)")
  println("  [--intra-matrix VALUES]  64 row-major comma-separated quantizer values")
  println("  [--inter-matrix VALUES]  64 row-major comma-separated quantizer values")
  println("  [--help]             show this help")
}

///|
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    return
  }
  let mut input = ""
  let mut output = ""
  let mut width = 0
  let mut height = 0
  let mut q = 4
  let mut fps_code = 3
  let mut aspect = 1
  let mut gop = 1
  let mut bframes = 0
  let mut motion_search = false
  let mut motion_range = 6
  let mut half_pel = false
  let mut intra_matrix : Array[Int]? = None
  let mut inter_matrix : Array[Int]? = None
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if (a == "--width" ||
        a == "--height" ||
        a == "--output" ||
        a == "--q" ||
        a == "--intra-matrix" ||
        a == "--inter-matrix" ||
        a == "--fps-code" ||
        a == "--aspect" ||
        a == "--gop" ||
        a == "--bframes" ||
        a == "--motion-range") &&
      i + 1 >= args.length() {
      fail("encode-mpeg1: \{a} requires a value")
    }
    if a == "--half-pel" {
      half_pel = true
      motion_search = true
    } else if a == "--motion-search" {
      motion_search = true
    } else if a == "--motion-range" {
      i += 1
      motion_range = parse_int(args[i], "--motion-range")
      motion_search = true
    } else if a == "--width" {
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
    } else if a == "--intra-matrix" {
      i += 1
      intra_matrix = Some(parse_matrix(args[i], "--intra-matrix"))
    } else if a == "--inter-matrix" {
      i += 1
      inter_matrix = Some(parse_matrix(args[i], "--inter-matrix"))
    } else if a == "--fps-code" {
      i += 1
      fps_code = parse_int(args[i], "--fps-code")
    } else if a == "--aspect" {
      i += 1
      aspect = parse_int(args[i], "--aspect")
    } else if a == "--gop" {
      i += 1
      gop = parse_int(args[i], "--gop")
    } else if a == "--bframes" {
      i += 1
      bframes = parse_int(args[i], "--bframes")
    } else if a == "--help" || a == "-h" {
      print_usage()
      return
    } else if input == "" {
      input = a
    } else {
      fail("encode-mpeg1: unexpected argument \{a}")
    }
    i += 1
  }
  if input == "" || output == "" || width <= 0 || height <= 0 {
    fail("encode-mpeg1: input, --output, --width and --height are required")
  }
  if gop < 1 || gop > 1024 {
    fail("encode-mpeg1: --gop must be 1..=1024")
  }
  if bframes < 0 || bframes > 1022 {
    fail("encode-mpeg1: --bframes must be in 0..=1022")
  }
  if bframes > 0 && gop < 3 {
    fail("encode-mpeg1: --bframes requires --gop of at least 3")
  }
  let enc = @mpeg12_encode.Mpeg1Encoder::new(width, height)
  enc.set_motion_search(motion_search)
  enc.set_motion_range(motion_range)
  enc.set_half_pel(half_pel)
  if intra_matrix is Some(matrix) {
    enc.set_intra_matrix(matrix)
  }
  if inter_matrix is Some(matrix) {
    enc.set_inter_matrix(matrix)
  }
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
      "encode-mpeg1: input must contain complete yuv420p frames (\{frame_size} bytes each), got \{raw.length()}",
    )
  }
  let out : Array[Byte] = []
  for b in enc.sequence_header() {
    out.push(b)
  }
  let mut count = 0
  let mut p_frames = 0
  let mut b_frames = 0
  let frame_count = raw.length() / frame_size
  while count < frame_count {
    let within_gop = count % gop
    let available = if within_gop == 0 {
      0
    } else {
      (gop - within_gop - 1).min(frame_count - count - 1)
    }
    let b_count = bframes.min(available)
    if b_count > 0 {
      let next = (count + b_count) * frame_size
      let next_y = raw[next:next + ysize].to_owned()
      let next_u = raw[next + ysize:next + ysize + csize].to_owned()
      let next_v = raw[next + ysize + csize:next + frame_size].to_owned()
      enc.set_temporal_reference((count + b_count) & 0x3FF)
      for b in enc.encode_p_frame(next_y, next_u, next_v) {
        out.push(b)
      }
      for b_index in 0..<b_count {
        let b_off = (count + b_index) * frame_size
        let b_y = raw[b_off:b_off + ysize].to_owned()
        let b_u = raw[b_off + ysize:b_off + ysize + csize].to_owned()
        let b_v = raw[b_off + ysize + csize:b_off + frame_size].to_owned()
        for b in enc.encode_b_frame(
          b_y,
          b_u,
          b_v,
          temporal_reference=(count + b_index) & 0x3FF,
        ) {
          out.push(b)
        }
      }
      p_frames += 1
      b_frames += b_count
      count += b_count + 1
      continue
    }
    let off = count * frame_size
    let y = raw[off:off + ysize].to_owned()
    let u = raw[off + ysize:off + ysize + csize].to_owned()
    let v = raw[off + ysize + csize:off + frame_size].to_owned()
    let picture = if count % gop == 0 {
      enc.encode_frame(y, u, v)
    } else {
      p_frames += 1
      enc.encode_p_frame(y, u, v)
    }
    for b in picture {
      out.push(b)
    }
    count += 1
  }
  for b in @mpeg12_encode.mpeg1_sequence_end() {
    out.push(b)
  }
  let stream = Bytes::from_array(out)
  @fs.write_bytes_to_file(output, stream)
  println(
    "{\"codec\":\"mpeg1video\",\"format\":\"mpeg1video\",\"pix_fmt\":\"yuv420p\",\"width\":\{width},\"height\":\{height},\"frames\":\{count},\"i_frames\":\{count - p_frames - b_frames},\"p_frames\":\{p_frames},\"b_frames\":\{b_frames},\"gop\":\{gop},\"q\":\{q},\"bytes\":\{stream.length()}}",
  )
}
