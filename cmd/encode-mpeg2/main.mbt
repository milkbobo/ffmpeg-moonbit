/// `encode-mpeg2`: planar 8-bit yuv420p, yuv422p or yuv444p frames in, an MPEG-2 elementary
/// stream out, using the pure-MoonBit `Mpeg2Encoder`. With `--gop 1` (the
/// default) every picture is an I picture; `--gop N` emits an I picture every
/// N frames and P pictures in between. Optional motion search supports
/// integer-pixel shifts and half-pixel refinement for P and B pictures.
/// Interlaced frame pictures support field DCT and independent field motion.

///|
fn parse_int(s : String, what : String) -> Int raise {
  @string.parse_int(s) catch {
    _ => fail("encode-mpeg2: invalid \{what}: \{s}")
  }
}

///|
fn parse_matrix(s : String, what : String) -> Array[Int] raise {
  let values : Array[Int] = []
  for part in s.split(",") {
    values.push(parse_int(part.to_owned(), what))
  }
  if values.length() != 64 {
    fail("encode-mpeg2: \{what} requires 64 comma-separated values")
  }
  values
}

///|
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "usage: encode-mpeg2 input.yuv --width W --height H --output out.m2v",
    )
    println("  planar 8-bit Y, U, V input")
    println("  [--pix-fmt yuv420p|yuv422p|yuv444p]  input pixel format (default yuv420p)")
    println("  [--field-order progressive|tff|bff]  frame field order (default progressive)")
    println("  [--field-dct]        use field DCT with interlaced frame pictures")
    println("  [--field-motion]     enable field motion search (vertical range is in field lines)")
    println("  [--field-pictures]   encode I/P/B field pairs (motion search uses field lines vertically)")
    println("  [--field-16x8]      enable 16x8 motion search for P and B field pictures")
    println("  [--field-dual-prime] enable dual-prime prediction for P field pictures")
    println("  [--frame-dual-prime] enable dual-prime prediction for interlaced P frame pictures")
    println("  [--q 1..=31]         quantiser_scale_code (default 4)")
    println("  [--non-linear-quant] use the MPEG-2 non-linear quantiser scale (q_scale_type = 1)")
    println("  [--intra-vlc]        use the alternate intra VLC table (intra_vlc_format = 1)")
    println("  [--alternate-scan]   use the MPEG-2 alternate scan (alternate_scan = 1)")
    println("  [--bit-rate N]       target bit rate in bits/s for closed-loop rate control")
    println("  [--vbv-buffer-size N] VBV buffer size in bits for rate control")
    println("  [--intra-matrix VALUES]  64 row-major comma-separated quantizer values")
    println("  [--inter-matrix VALUES]  64 row-major comma-separated quantizer values")
    println("  [--fps-code 1..=8]   MPEG frame_rate_code (default 3 = 25 fps)")
    println("  [--aspect 1..=14]    aspect_ratio_information (default 1 = square)")
    println("  [--gop 1..=1024]     I-frame interval (default 1 = all intra)")
    println("  [--bframes 0..=1022]  maximum B pictures between references (default 0)")
    println("  [--motion-search]    search integer-pixel motion for P frames")
    println("  [--half-pel]         enable motion search with half-pixel refinement")
    println("  [--motion-range 1..=15]  enable motion search and set its pixel range (default 6)")
    return
  }
  let mut input = ""
  let mut output = ""
  let mut width = 0
  let mut height = 0
  let mut pix_fmt = "yuv420p"
  let mut field_order = "progressive"
  let mut field_dct = false
  let mut field_motion = false
  let mut field_pictures = false
  let mut field_16x8 = false
  let mut field_dual_prime = false
  let mut frame_dual_prime = false
  let mut q = 4
  let mut fps_code = 3
  let mut aspect = 1
  let mut gop = 1
  let mut motion_search = false
  let mut motion_range = 6
  let mut half_pel = false
  let mut bframes = 0
  let mut non_linear_quant = false
  let mut intra_vlc = false
  let mut alternate_scan = false
  let mut bit_rate = 0
  let mut vbv_buffer_size = 0
  let mut profile = ""
  let mut level = -1
  let mut intra_matrix : Array[Int]? = None
  let mut inter_matrix : Array[Int]? = None
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if (a == "--width" ||
        a == "--height" ||
        a == "--pix-fmt" ||
        a == "--field-order" ||
        a == "--output" ||
        a == "--q" ||
        a == "--intra-matrix" ||
        a == "--inter-matrix" ||
        a == "--fps-code" ||
        a == "--aspect" ||
        a == "--gop" ||
        a == "--bframes" ||
        a == "--bit-rate" ||
        a == "--vbv-buffer-size" ||
        a == "--motion-range" ||
        a == "--profile" ||
        a == "--level") &&
      i + 1 >= args.length() {
      fail("encode-mpeg2: \{a} requires a value")
    }
    if a == "--frame-dual-prime" {
      frame_dual_prime = true
      field_motion = true
      motion_search = true
    } else if a == "--field-dual-prime" {
      field_dual_prime = true
      motion_search = true
    } else if a == "--field-16x8" {
      field_16x8 = true
      motion_search = true
    } else if a == "--field-pictures" {
      field_pictures = true
    } else if a == "--field-dct" {
      field_dct = true
    } else if a == "--field-motion" {
      field_motion = true
      motion_search = true
    } else if a == "--non-linear-quant" {
      non_linear_quant = true
    } else if a == "--intra-vlc" {
      intra_vlc = true
    } else if a == "--alternate-scan" {
      alternate_scan = true
    } else if a == "--bit-rate" {
      i += 1
      bit_rate = parse_int(args[i], "--bit-rate")
    } else if a == "--profile" {
      i += 1
      profile = args[i]
      if profile != "simple" && profile != "main" && profile != "422" && profile != "high" {
        fail("encode-mpeg2: --profile must be simple, main, 422, or high")
      }
    } else if a == "--level" {
      i += 1
      level = parse_int(args[i], "--level")
    } else if a == "--vbv-buffer-size" {
      i += 1
      vbv_buffer_size = parse_int(args[i], "--vbv-buffer-size")
    } else if a == "--half-pel" {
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
    } else if a == "--pix-fmt" {
      i += 1
      pix_fmt = args[i]
    } else if a == "--field-order" {
      i += 1
      field_order = args[i]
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
  if gop < 1 || gop > 1024 {
    fail("encode-mpeg2: --gop must be 1..=1024")
  }
  if pix_fmt != "yuv420p" && pix_fmt != "yuv422p" && pix_fmt != "yuv444p" {
    fail("encode-mpeg2: --pix-fmt must be yuv420p, yuv422p, or yuv444p")
  }
  if field_order != "progressive" && field_order != "tff" && field_order != "bff" {
    fail("encode-mpeg2: --field-order must be progressive, tff, or bff")
  }
  if (field_dct || field_motion) && field_order == "progressive" {
    fail("encode-mpeg2: field coding requires --field-order tff or bff")
  }
  if field_pictures && (field_order == "progressive" || field_dct || field_motion) {
    fail("encode-mpeg2: --field-pictures requires interlaced field order and excludes frame field-DCT or field-motion options")
  }
  if field_16x8 && !field_pictures { fail("encode-mpeg2: --field-16x8 requires --field-pictures") }
  if field_dual_prime && !field_pictures { fail("encode-mpeg2: --field-dual-prime requires --field-pictures") }
  if frame_dual_prime && field_pictures { fail("encode-mpeg2: --frame-dual-prime requires frame pictures") }
  if bframes < 0 || bframes > 1022 {
    fail("encode-mpeg2: --bframes must be in 0..=1022")
  }
  if bframes > 0 && gop < 3 {
    fail("encode-mpeg2: --bframes requires --gop of at least 3")
  }
  let enc = @mpeg12_encode.Mpeg2Encoder::new(width, height)
  enc.set_chroma_422(pix_fmt == "yuv422p")
  enc.set_chroma_444(pix_fmt == "yuv444p")
  enc.set_interlaced(field_order != "progressive", top_field_first=field_order == "tff")
  enc.set_field_dct(field_dct)
  enc.set_field_motion(field_motion)
  enc.set_field_16x8(field_16x8)
  enc.set_field_dual_prime(field_dual_prime)
  enc.set_frame_dual_prime(frame_dual_prime)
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
  if profile == "simple" {
    enc.set_profile(5)
  } else if profile == "main" {
    enc.set_profile(4)
  } else if profile == "422" {
    enc.set_profile(0)
  } else if profile == "high" {
    enc.set_profile(1)
  }
  if level >= 0 {
    enc.set_level(level)
  }
  enc.set_non_linear_quant(non_linear_quant)
  enc.set_intra_vlc_format(intra_vlc)
  enc.set_alternate_scan(alternate_scan)
  if bit_rate > 0 { enc.set_bit_rate(bit_rate) }
  if vbv_buffer_size > 0 { enc.set_vbv_buffer_size(vbv_buffer_size) }
  enc.set_frame_rate_code(fps_code)
  enc.set_aspect_ratio(aspect)
  let raw = @fs.read_file_to_bytes(input)
  let cw = if pix_fmt == "yuv444p" { width } else { (width + 1) / 2 }
  let ch = if pix_fmt == "yuv420p" { (height + 1) / 2 } else { height }
  let ysize = width * height
  let csize = cw * ch
  let frame_size = ysize + 2 * csize
  if raw.length() == 0 || raw.length() % frame_size != 0 {
    fail(
      "encode-mpeg2: input must contain complete \{pix_fmt} frames (\{frame_size} bytes each), got \{raw.length()}",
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
      let future = if field_pictures { enc.encode_p_field_pair(next_y, next_u, next_v) } else { enc.encode_p_frame(next_y, next_u, next_v) }
      for b in future { out.push(b) }
      for b_index in 0..<b_count {
        let b_off = (count + b_index) * frame_size
        let b_y = raw[b_off:b_off + ysize].to_owned()
        let b_u = raw[b_off + ysize:b_off + ysize + csize].to_owned()
        let b_v = raw[b_off + ysize + csize:b_off + frame_size].to_owned()
        let picture = if field_pictures {
          enc.encode_b_field_pair(b_y, b_u, b_v, temporal_reference=(count + b_index) & 0x3FF)
        } else {
          enc.encode_b_frame(b_y, b_u, b_v, temporal_reference=(count + b_index) & 0x3FF)
        }
        for b in picture { out.push(b) }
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
    let picture = if field_pictures && count % gop == 0 {
      enc.encode_i_field_pair(y, u, v)
    } else if field_pictures {
      p_frames += 1
      enc.encode_p_field_pair(y, u, v)
    } else if count % gop == 0 {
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
  for b in @mpeg12_encode.mpeg2_sequence_end() {
    out.push(b)
  }
  let stream = Bytes::from_array(out)
  @fs.write_bytes_to_file(output, stream)
  let profile = if pix_fmt == "yuv444p" {
    if p_frames == 0 {
      "high-intra"
    } else if half_pel {
      "high-half-pel"
    } else if motion_search {
      "high-integer-motion"
    } else {
      "high-zero-motion"
    }
  } else if pix_fmt == "yuv422p" {
    if p_frames == 0 {
      "422-intra"
    } else if half_pel {
      "422-half-pel"
    } else if motion_search {
      "422-integer-motion"
    } else {
      "422-zero-motion"
    }
  } else if p_frames == 0 {
    "intra"
  } else if half_pel {
    "main-half-pel"
  } else if motion_search {
    "main-integer-motion"
  } else {
    "main-zero-motion"
  }
  println(
    "{\"codec\":\"mpeg2video\",\"profile\":\"\{profile}\",\"format\":\"mpeg2video\",\"pix_fmt\":\"\{pix_fmt}\",\"field_order\":\"\{field_order}\",\"width\":\{width},\"height\":\{height},\"frames\":\{count},\"i_frames\":\{count - p_frames - b_frames},\"p_frames\":\{p_frames},\"b_frames\":\{b_frames},\"gop\":\{gop},\"q\":\{q},\"bytes\":\{stream.length()}}",
  )
}

