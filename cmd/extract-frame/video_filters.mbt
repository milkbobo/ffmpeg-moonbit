///|
fn extract_transpose_direction(
  value : String,
) -> @avfilter.TransposeDirection raise {
  match value {
    "0" | "cclock_flip" => CounterclockwiseFlip
    "1" | "clock" => Clockwise
    "2" | "cclock" => Counterclockwise
    "3" | "clock_flip" => ClockwiseFlip
    _ => fail("transpose expects clock, cclock, clock_flip or cclock_flip")
  }
}

///|
fn extract_crop(value : String) -> @avfilter.VideoTransform raise {
  let parts = value.split(":").map(part => part.to_owned()).collect()
  match parts {
    [w, h, x, y] =>
      Crop(
        width=@string.parse_int(w),
        height=@string.parse_int(h),
        x=@string.parse_int(x),
        y=@string.parse_int(y),
      )
    _ => fail("crop expects W:H:X:Y")
  }
}

///|
/// Split `--vf` on commas, with `\,` standing for a comma inside an
/// expression option.
fn extract_split_chain(value : String) -> Array[String] {
  let chars : Array[Char] = []
  for char in value {
    chars.push(char)
  }
  let out : Array[String] = []
  let mut buf : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\\' && i + 1 < chars.length() && chars[i + 1] == ',' {
      buf.push(',')
      i += 2
    } else if chars[i] == ',' {
      out.push(String::from_array(buf))
      buf = []
      i += 1
    } else {
      buf.push(chars[i])
      i += 1
    }
  }
  out.push(String::from_array(buf))
  out
}

///|
fn extract_split_once(text : String) -> (String, String) {
  match text.find("=") {
    Some(at) => (text[:at].to_owned(), text[at + 1:].to_owned())
    None => (text, "")
  }
}

///|
fn extract_option_pair(text : String) -> (String, String) {
  match text.find("=") {
    Some(at) => (text[:at].to_owned(), text[at + 1:].to_owned())
    None => ("", text)
  }
}

///|
fn extract_parse_filters(
  value : String,
) -> Array[@avfilter.VideoTransform] raise {
  let result = []
  for part in extract_split_chain(value) {
    let (name, options) = extract_split_once(part)
    let op : @avfilter.VideoTransform = match name {
      "hflip" =>
        if options == "" {
          HorizontalFlip
        } else {
          fail("hflip takes no options")
        }
      "vflip" =>
        if options == "" {
          VerticalFlip
        } else {
          fail("vflip takes no options")
        }
      "transpose" => Transpose(extract_transpose_direction(options))
      "crop" => extract_crop(options)
      "negate" => Negate(extract_parse_negate(options))
      "limiter" => Limiter(extract_parse_limiter(options))
      "lumakey" => LumaKey(extract_parse_lumakey(options))
      "hue" => Hue(extract_parse_hue(options))
      _ => fail("unsupported video filter: \{part}")
    }
    result.push(op)
  }
  result
}

///|
fn extract_has_pixel_filter(
  filters : Array[@avfilter.VideoTransform],
) -> Bool {
  for filter in filters {
    match filter {
      Negate(_) | Limiter(_) | LumaKey(_) | Hue(_) => return true
      _ => ()
    }
  }
  false
}

///|
fn extract_video_pixel_format(frame : @avf.VideoFrame) -> String? {
  match frame.image_pixel_format() {
    Some(name) => Some(name)
    None => {
      guard frame.chroma_shifts() is Some((h, v)) else { return None }
      let chroma = match (h, v) {
        (1, 1) => "420"
        (1, 0) => "422"
        (0, 0) => "444"
        (2, 1) => "411"
        (2, 0) => "410"
        (0, 1) => "440"
        _ => return None
      }
      let depth = frame.bit_depth()
      Some(
        if depth <= 8 {
          "yuv" + chroma + "p"
        } else {
          "yuv" + chroma + "p" + "\{depth}" + "le"
        },
      )
    }
  }
}

///|
fn extract_video_layout(frame : @avf.VideoFrame) -> @avfilter.VideoLayout? {
  let format = frame.image_pixel_format()
  match format {
    Some("pal8") => Some(Indexed)
    Some("gray" | "gray8") => Some(Packed(1))
    Some(
      "ya8"
      | "gray9le"
      | "gray10le"
      | "gray12le"
      | "gray14le"
      | "gray16le"
      | "gray16be"
      | "rgb444le"
      | "rgb555le"
      | "rgb565le",
    ) => Some(Packed(2))
    Some("rgb24" | "bgr24") => Some(Packed(3))
    Some(
      "rgba"
      | "bgra"
      | "argb"
      | "abgr"
      | "rgb0"
      | "bgr0"
      | "0rgb"
      | "0bgr"
      | "ya16be"
      | "ya16le",
    ) => Some(Packed(4))
    Some("rgb48be" | "rgb48le") => Some(Packed(6))
    Some("rgba64be" | "rgba64le" | "bgra64be" | "bgra64le") => Some(Packed(8))
    Some("gbrp") => Some(PlanarRgb(sample_bytes=1, alpha=false))
    Some("gbrap") => Some(PlanarRgb(sample_bytes=1, alpha=true))
    Some("gbrp10le" | "gbrp12le" | "gbrp16be" | "gbrp16le") =>
      Some(PlanarRgb(sample_bytes=2, alpha=false))
    Some("gbrap10le" | "gbrap12le" | "gbrap16be" | "gbrap16le") =>
      Some(PlanarRgb(sample_bytes=2, alpha=true))
    Some("gbrpf32le" | "gbrpf32be") =>
      Some(PlanarRgb(sample_bytes=4, alpha=false))
    _ => {
      // A raw NV12 or packed 4:2:2 frame can also report chroma shifts.
      if format is Some(name) && !name.has_prefix("yuv") {
        return None
      }
      guard frame.chroma_shifts() is Some((h, v)) else { return None }
      Some(
        PlanarYuv(
          sample_bytes=if frame.bit_depth() > 8 { 2 } else { 1 },
          chroma_w_shift=h,
          chroma_h_shift=v,
          alpha=format is Some(name) && name.has_prefix("yuva"),
        ),
      )
    }
  }
}

///|
fn extract_parse_bool(text : String, option : String) -> Bool raise {
  match text {
    "1" | "true" | "yes" | "on" => true
    "0" | "false" | "no" | "off" => false
    _ => fail("\{option} expects 0 or 1, got \{text}")
  }
}

///|
fn extract_parse_int_range(
  option : String,
  text : String,
  low : Int32,
  high : Int32,
) -> Int32 raise {
  let value = @string.parse_int(text) catch {
    _ => fail("\{option} expects an integer, got \{text}")
  }
  if value < low || value > high {
    fail("\{option} must be between \{low} and \{high}")
  }
  value
}

///|
fn extract_parse_double_range(
  option : String,
  text : String,
  low : Double,
  high : Double,
) -> Double raise {
  let value = @string.parse_double(text) catch {
    _ => fail("\{option} expects a number, got \{text}")
  }
  if !value.is_finite() || value < low || value > high {
    fail("\{option} must be between \{low} and \{high}")
  }
  value
}

///|
fn extract_parse_components(text : String) -> Int32 raise {
  if text == "" {
    fail("negate: components needs a value")
  }
  let length = text.length()
  let mut pos = 0
  let starts_sign = text[0] == '+' || text[0] == '-'
  let mut result : Int32 = if starts_sign { 0x77 } else { 0 }
  let mut first = !starts_sign
  while pos < length {
    let mut op : Int32 = 0
    if text[pos] == '+' {
      op = 1
      pos += 1
    } else if text[pos] == '-' {
      op = 2
      pos += 1
    }
    let start = pos
    while pos < length && text[pos] != '+' && text[pos] != '-' {
      pos += 1
    }
    if start == pos {
      fail("negate: invalid components \{text}")
    }
    let token = text[start:pos].to_owned()
    let value = match token {
      "y" => 0x10
      "u" => 0x20
      "v" => 0x40
      "r" => 0x01
      "g" => 0x02
      "b" => 0x04
      "a" => 0x08
      "default" => 0x77
      "min" => 1
      "max" => 0xFF
      "none" => 0
      "all" => 0xFF
      _ => {
        let parsed = @string.parse_int(token) catch {
          _ => fail("negate: invalid components \{text}")
        }
        if parsed < 0 || parsed > 0xFF {
          fail("negate: components must fit in 8 bits")
        }
        parsed
      }
    }
    if op == 1 {
      result = result | value
    } else if op == 2 {
      result = result & (0xFF ^ value)
    } else if first {
      result = value
      first = false
    } else {
      result = result | value
    }
  }
  if result < 0 || result > 0xFF {
    fail("negate: components must fit in 8 bits")
  }
  result
}

///|
fn extract_parse_negate(
  options : String,
) -> @avfilter.VideoNegateOptions raise {
  let mut components : Int32 = 0x77
  let mut negate_alpha = false
  let mut components_set = false
  let mut alpha_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !components_set {
        "components"
      } else if !alpha_set {
        "negate_alpha"
      } else {
        fail("negate: too many options")
      }
      if key == "components" {
        components_set = true
        components = extract_parse_components(value)
      } else if key == "negate_alpha" {
        alpha_set = true
        negate_alpha = extract_parse_bool(value, "negate_alpha")
      } else {
        fail("unsupported negate option \{name}")
      }
    }
  }
  { components: components, negate_alpha: negate_alpha }
}

///|
fn extract_parse_limiter(
  options : String,
) -> @avfilter.VideoLimiterOptions raise {
  let mut min_value : Int32 = 0
  let mut max_value : Int32 = 65535
  let mut planes : Int32 = 15
  let mut min_set = false
  let mut max_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !min_set {
        "min"
      } else if !max_set {
        "max"
      } else if !planes_set {
        "planes"
      } else {
        fail("limiter: too many options")
      }
      match key {
        "min" => {
          min_set = true
          min_value = extract_parse_int_range("min", value, 0, 65535)
        }
        "max" => {
          max_set = true
          max_value = extract_parse_int_range("max", value, 0, 65535)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported limiter option \{name}")
      }
    }
  }
  if min_value > max_value {
    fail("limiter: min must not exceed max")
  }
  { min: min_value, max: max_value, planes: planes }
}

///|
fn extract_parse_lumakey(
  options : String,
) -> @avfilter.VideoLumaKeyOptions raise {
  let mut threshold = 0.0
  let mut tolerance = 0.01
  let mut softness = 0.0
  let mut threshold_set = false
  let mut tolerance_set = false
  let mut softness_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !threshold_set {
        "threshold"
      } else if !tolerance_set {
        "tolerance"
      } else if !softness_set {
        "softness"
      } else {
        fail("lumakey: too many options")
      }
      match key {
        "threshold" => {
          threshold_set = true
          threshold = extract_parse_double_range("threshold", value, 0.0, 1.0)
        }
        "tolerance" => {
          tolerance_set = true
          tolerance = extract_parse_double_range("tolerance", value, 0.0, 1.0)
        }
        "softness" => {
          softness_set = true
          softness = extract_parse_double_range("softness", value, 0.0, 1.0)
        }
        _ => fail("unsupported lumakey option \{name}")
      }
    }
  }
  { threshold: threshold, tolerance: tolerance, softness: softness }
}

///|
fn extract_validate_hue_expr(value : String, option : String) -> Unit raise {
  match
    @libavutil.av_expr_parse(
      value,
      const_names=["n", "pts", "r", "t", "tb"],
    ) {
    Ok(_) => ()
    Err(message) =>
      fail("hue: Error when evaluating the \{option} expression '\{value}': \{message}")
  }
}

///|
fn extract_parse_hue(options : String) -> @avfilter.VideoHueOptions raise {
  let mut hue_deg : String? = None
  let mut hue_rad : String? = None
  let mut saturation : String? = None
  let mut brightness : String? = None
  let mut h_set = false
  let mut s_set = false
  let mut rad_set = false
  let mut b_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !h_set {
        "h"
      } else if !s_set {
        "s"
      } else if !rad_set {
        "H"
      } else if !b_set {
        "b"
      } else {
        fail("hue: too many options")
      }
      match key {
        "h" => {
          h_set = true
          extract_validate_hue_expr(value, "h")
          hue_deg = Some(value)
        }
        "s" => {
          s_set = true
          extract_validate_hue_expr(value, "s")
          saturation = Some(value)
        }
        "H" => {
          rad_set = true
          extract_validate_hue_expr(value, "H")
          hue_rad = Some(value)
        }
        "b" => {
          b_set = true
          extract_validate_hue_expr(value, "b")
          brightness = Some(value)
        }
        _ => fail("unsupported hue option \{name}")
      }
    }
  }
  if h_set && rad_set {
    fail(
      "hue: H and h options are incompatible and cannot be specified at the same time",
    )
  }
  {
    hue_deg: hue_deg,
    hue_rad: hue_rad,
    saturation: saturation,
    brightness: brightness,
  }
}
