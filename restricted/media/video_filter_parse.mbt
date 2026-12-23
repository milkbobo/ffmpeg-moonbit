///|
fn extract_transpose_direction(
  value : String,
) -> TransposeDirection raise {
  match value {
    "0" | "cclock_flip" => CounterclockwiseFlip
    "1" | "clock" => Clockwise
    "2" | "cclock" => Counterclockwise
    "3" | "clock_flip" => ClockwiseFlip
    _ => fail("transpose expects clock, cclock, clock_flip or cclock_flip")
  }
}

///|
fn extract_crop(value : String) -> VideoTransform raise {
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
) -> Array[VideoTransform] raise {
  let result = []
  for part in extract_split_chain(value) {
    let (name, options) = extract_split_once(part)
    let op : VideoTransform = match name {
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
      "vignette" => Vignette(extract_parse_vignette(options))
      "colorbalance" => ColorBalance(extract_parse_colorbalance(options))
      "colorchannelmixer" =>
        ColorChannelMixer(extract_parse_colorchannelmixer(options))
      "colorkey" => ColorKey(extract_parse_colorkey(options))
      "drawbox" => DrawBox(extract_parse_drawbox(options))
      "drawgrid" => DrawGrid(extract_parse_drawgrid(options))
      "edgedetect" => EdgeDetect(extract_parse_edgedetect(options))
      "unsharp" => Unsharp(extract_parse_unsharp(options))
      "swapuv" =>
        if options == "" {
          SwapUv
        } else {
          fail("swapuv takes no options")
        }
      "colorlevels" =>
        ColorLevels(extract_parse_colorlevels(options))
      "chromakey" => Chromakey(extract_parse_chromakey(options))
      "convolution" => Convolution(extract_parse_convolution(options))
      _ => fail("unsupported video filter: \{part}")
    }
    result.push(op)
  }
  result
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
) -> VideoNegateOptions raise {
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
) -> VideoLimiterOptions raise {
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
) -> VideoLumaKeyOptions raise {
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
    av_expr_parse(
      value,
      const_names=["n", "pts", "r", "t", "tb"],
    ) {
    Ok(_) => ()
    Err(message) =>
      fail("hue: Error when evaluating the \{option} expression '\{value}': \{message}")
  }
}

///|
fn extract_parse_hue(options : String) -> VideoHueOptions raise {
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


///|
fn extract_parse_vignette_expr(value : String, option : String) -> Unit raise {
  match
    av_expr_parse(
      value,
      const_names=["w", "h", "n", "pts", "r", "t", "tb"],
    ) {
    Ok(_) => ()
    Err(message) =>
      fail(
        "vignette: Error when evaluating the \{option} expression '\{value}': \{message}",
      )
  }
}

///|
fn extract_parse_ratio(value : String, option : String) -> Double raise {
  let parts : Array[String] = value.split("/").map(p => p.to_owned()).collect()
  let ratio = match parts {
    [num_text, den_text] => {
      let num = @string.parse_double(num_text) catch {
        _ => fail("\{option} expects a rational, got \{value}")
      }
      let den = @string.parse_double(den_text) catch {
        _ => fail("\{option} expects a rational, got \{value}")
      }
      if den == 0.0 || !num.is_finite() || !den.is_finite() {
        fail("\{option} expects a rational, got \{value}")
      }
      num / den
    }
    [_] =>
      @string.parse_double(value) catch {
        _ => fail("\{option} expects a rational, got \{value}")
      }
    _ => fail("\{option} expects a rational, got \{value}")
  }
  if !ratio.is_finite() || ratio < 0.0 {
    fail("\{option} must be between 0 and DBL_MAX")
  }
  ratio
}

///|
fn extract_parse_vignette(options : String) -> VideoVignetteOptions raise {
  let mut angle = "PI/5"
  let mut x0 = "w/2"
  let mut y0 = "h/2"
  let mut backward = false
  let mut eval_frame = false
  let mut dither = true
  let mut aspect = 1.0
  let mut angle_set = false
  let mut x0_set = false
  let mut y0_set = false
  let mut mode_set = false
  let mut eval_set = false
  let mut dither_set = false
  let mut aspect_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        if name == "a" {
          "angle"
        } else {
          name
        }
      } else if !angle_set {
        "angle"
      } else if !x0_set {
        "x0"
      } else if !y0_set {
        "y0"
      } else if !mode_set {
        "mode"
      } else if !eval_set {
        "eval"
      } else if !dither_set {
        "dither"
      } else if !aspect_set {
        "aspect"
      } else {
        fail("vignette: too many options")
      }
      match key {
        "angle" => {
          angle_set = true
          extract_parse_vignette_expr(value, "angle")
          angle = value
        }
        "x0" => {
          x0_set = true
          extract_parse_vignette_expr(value, "x0")
          x0 = value
        }
        "y0" => {
          y0_set = true
          extract_parse_vignette_expr(value, "y0")
          y0 = value
        }
        "mode" => {
          mode_set = true
          backward = match value {
            "forward" | "0" => false
            "backward" | "1" => true
            _ => fail("vignette: mode expects forward or backward")
          }
        }
        "eval" => {
          eval_set = true
          eval_frame = match value {
            "init" | "0" => false
            "frame" | "1" => true
            _ => fail("vignette: eval expects init or frame")
          }
        }
        "dither" => {
          dither_set = true
          dither = extract_parse_bool(value, "dither")
        }
        "aspect" => {
          aspect_set = true
          aspect = extract_parse_ratio(value, "aspect")
        }
        _ => fail("unsupported vignette option \{name}")
      }
    }
  }
  { angle, x0, y0, backward, eval_frame, dither, aspect }
}

///|
fn extract_parse_colorbalance(
  options : String,
) -> VideoColorBalanceOptions raise {
  let names : Array[String] = [
    "rs", "gs", "bs", "rm", "gm", "bm", "rh", "gh", "bh",
  ]
  let values = FixedArray::make(9, 0.0)
  let set = FixedArray::make(9, false)
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let index = if name != "" {
        let mut found = -1
        for i in 0..<9 {
          if names[i] == name {
            found = i
          }
        }
        if found < 0 {
          fail("unsupported colorbalance option \{name}")
        }
        found
      } else {
        let mut found = -1
        for i in 0..<9 {
          if found < 0 && !set[i] {
            found = i
          }
        }
        if found < 0 {
          fail("colorbalance: too many options")
        }
        found
      }
      set[index] = true
      values[index] = extract_parse_double_range(
        names[index],
        value,
        -1.0,
        1.0,
      )
    }
  }
  {
    rs: values[0],
    gs: values[1],
    bs: values[2],
    rm: values[3],
    gm: values[4],
    bm: values[5],
    rh: values[6],
    gh: values[7],
    bh: values[8],
  }
}

///|
fn extract_parse_colorchannelmixer(
  options : String,
) -> VideoColorChannelMixerOptions raise {
  let names : Array[String] = [
    "rr", "rg", "rb", "ra", "gr", "gg", "gb", "ga", "br", "bg", "bb", "ba",
    "ar", "ag", "ab", "aa",
  ]
  let values : Array[Double] = [
    1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0,
    0.0, 1.0,
  ]
  let set = FixedArray::make(16, false)
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let index = if name != "" {
        let mut found = -1
        for i in 0..<16 {
          if names[i] == name {
            found = i
          }
        }
        if found < 0 {
          fail("unsupported colorchannelmixer option \{name}")
        }
        found
      } else {
        let mut found = -1
        for i in 0..<16 {
          if found < 0 && !set[i] {
            found = i
          }
        }
        if found < 0 {
          fail("colorchannelmixer: too many options")
        }
        found
      }
      set[index] = true
      values[index] = extract_parse_double_range(
        names[index],
        value,
        -2.0,
        2.0,
      )
    }
  }
  {
    rr: values[0],
    rg: values[1],
    rb: values[2],
    ra: values[3],
    gr: values[4],
    gg: values[5],
    gb: values[6],
    ga: values[7],
    br: values[8],
    bg: values[9],
    bb: values[10],
    ba: values[11],
    ar: values[12],
    ag: values[13],
    ab: values[14],
    aa: values[15],
  }
}

///|
fn extract_parse_colorkey(options : String) -> VideoColorKeyOptions raise {
  let mut red = 0
  let mut green = 0
  let mut blue = 0
  let mut similarity = 0.01
  let mut blend = 0.0
  let mut color_set = false
  let mut similarity_set = false
  let mut blend_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !color_set {
        "color"
      } else if !similarity_set {
        "similarity"
      } else if !blend_set {
        "blend"
      } else {
        fail("colorkey: too many options")
      }
      match key {
        "color" => {
          color_set = true
          let (r, g, b, _a) = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("colorkey: \{message}")
          }
          red = r
          green = g
          blue = b
        }
        "similarity" => {
          similarity_set = true
          similarity = extract_parse_double_range(
            "similarity",
            value,
            0.01,
            1.0,
          )
        }
        "blend" => {
          blend_set = true
          blend = extract_parse_double_range("blend", value, 0.0, 1.0)
        }
        _ => fail("unsupported colorkey option \{name}")
      }
    }
  }
  { red, green, blue, similarity, blend }
}

///|
fn extract_parse_draw_expression(
  value : String,
  option : String,
  filter_name : String,
) -> Unit raise {
  match
    av_expr_parse(
      value,
      const_names=[
        "dar", "hsub", "vsub", "in_h", "ih", "in_w", "iw", "sar", "x", "y", "h",
        "w", "t", "max",
      ],
    ) {
    Ok(_) => ()
    Err(message) =>
      fail(
        "\{filter_name}: Error when evaluating the \{option} expression '\{value}': \{message}",
      )
  }
}

///|
fn extract_parse_draw_color(
  value : String,
  filter_name : String,
) -> Unit raise {
  if value == "invert" {
    return
  }
  let parsed = video_parse_color(value) catch {
    VideoGeometryError(message) => fail("\{filter_name}: \{message}")
  }
  let _ = parsed
}

///|
fn extract_parse_draw_common(
  options : String,
  filter_name : String,
  default_thickness : String,
) -> VideoDrawBoxOptions raise {
  let mut x = "0"
  let mut y = "0"
  let mut w = "0"
  let mut h = "0"
  let mut color = "black"
  let mut thickness = default_thickness
  let mut x_set = false
  let mut y_set = false
  let mut w_set = false
  let mut h_set = false
  let mut color_set = false
  let mut thickness_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "width" => "w"
          "height" => "h"
          "c" => "color"
          "t" => "thickness"
          _ => name
        }
      } else if !x_set {
        "x"
      } else if !y_set {
        "y"
      } else if !w_set {
        "w"
      } else if !h_set {
        "h"
      } else if !color_set {
        "color"
      } else if !thickness_set {
        "thickness"
      } else {
        fail("\{filter_name}: too many options")
      }
      match key {
        "x" => {
          x_set = true
          extract_parse_draw_expression(value, "x", filter_name)
          x = value
        }
        "y" => {
          y_set = true
          extract_parse_draw_expression(value, "y", filter_name)
          y = value
        }
        "w" => {
          w_set = true
          extract_parse_draw_expression(value, "width", filter_name)
          w = value
        }
        "h" => {
          h_set = true
          extract_parse_draw_expression(value, "height", filter_name)
          h = value
        }
        "color" => {
          color_set = true
          extract_parse_draw_color(value, filter_name)
          color = value
        }
        "thickness" => {
          thickness_set = true
          extract_parse_draw_expression(value, "thickness", filter_name)
          thickness = value
        }
        _ => fail("unsupported \{filter_name} option \{name}")
      }
    }
  }
  { x, y, width: w, height: h, color, thickness }
}

///|
fn extract_parse_drawbox(options : String) -> VideoDrawBoxOptions raise {
  extract_parse_draw_common(options, "drawbox", "3")
}

///|
fn extract_parse_drawgrid(options : String) -> VideoDrawGridOptions raise {
  let common = extract_parse_draw_common(options, "drawgrid", "1")
  {
    x: common.x,
    y: common.y,
    width: common.width,
    height: common.height,
    color: common.color,
    thickness: common.thickness,
  }
}

///|
fn extract_parse_edgedetect(
  options : String,
) -> VideoEdgeDetectOptions raise {
  let mut high = 50.0 / 255.0
  let mut low = 20.0 / 255.0
  let mut colormix = false
  let mut high_set = false
  let mut low_set = false
  let mut mode_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !high_set {
        "high"
      } else if !low_set {
        "low"
      } else if !mode_set {
        "mode"
      } else {
        fail("edgedetect: too many options")
      }
      match key {
        "high" => {
          high_set = true
          high = extract_parse_double_range("high", value, 0.0, 1.0)
        }
        "low" => {
          low_set = true
          low = extract_parse_double_range("low", value, 0.0, 1.0)
        }
        "mode" => {
          mode_set = true
          colormix = match value {
            "wires" | "0" => false
            "colormix" | "1" => true
            _ => fail("edgedetect: mode expects wires or colormix")
          }
        }
        _ => fail("unsupported edgedetect option \{name}")
      }
    }
  }
  { high, low, colormix }
}

///|
fn extract_parse_unsharp(options : String) -> VideoUnsharpOptions raise {
  let mut luma_msize_x = 5
  let mut luma_msize_y = 5
  let mut luma_amount = 1.0
  let mut chroma_msize_x = 5
  let mut chroma_msize_y = 5
  let mut chroma_amount = 0.0
  let mut lx_set = false
  let mut ly_set = false
  let mut la_set = false
  let mut cx_set = false
  let mut cy_set = false
  let mut ca_set = false
  let mut opencl_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "lx" => "luma_msize_x"
          "ly" => "luma_msize_y"
          "la" => "luma_amount"
          "cx" => "chroma_msize_x"
          "cy" => "chroma_msize_y"
          "ca" => "chroma_amount"
          _ => name
        }
      } else if !lx_set {
        "luma_msize_x"
      } else if !ly_set {
        "luma_msize_y"
      } else if !la_set {
        "luma_amount"
      } else if !cx_set {
        "chroma_msize_x"
      } else if !cy_set {
        "chroma_msize_y"
      } else if !ca_set {
        "chroma_amount"
      } else if !opencl_set {
        "opencl"
      } else {
        fail("unsharp: too many options")
      }
      match key {
        "luma_msize_x" => {
          lx_set = true
          luma_msize_x = extract_parse_int_range(
            "luma_msize_x",
            value,
            3,
            63,
          )
        }
        "luma_msize_y" => {
          ly_set = true
          luma_msize_y = extract_parse_int_range(
            "luma_msize_y",
            value,
            3,
            63,
          )
        }
        "luma_amount" => {
          la_set = true
          luma_amount = extract_parse_double_range(
            "luma_amount",
            value,
            -2.0,
            5.0,
          )
        }
        "chroma_msize_x" => {
          cx_set = true
          chroma_msize_x = extract_parse_int_range(
            "chroma_msize_x",
            value,
            3,
            63,
          )
        }
        "chroma_msize_y" => {
          cy_set = true
          chroma_msize_y = extract_parse_int_range(
            "chroma_msize_y",
            value,
            3,
            63,
          )
        }
        "chroma_amount" => {
          ca_set = true
          chroma_amount = extract_parse_double_range(
            "chroma_amount",
            value,
            -2.0,
            5.0,
          )
        }
        "opencl" => {
          opencl_set = true
          if extract_parse_bool(value, "opencl") {
            fail("unsharp: OpenCL support was not enabled in this build")
          }
        }
        _ => fail("unsupported unsharp option \{name}")
      }
    }
  }
  if (luma_msize_x & 1) == 0 || (luma_msize_y & 1) == 0 {
    fail(
      "unsharp: Invalid even size for luma matrix size \{luma_msize_x}x\{luma_msize_y}",
    )
  }
  if (chroma_msize_x & 1) == 0 || (chroma_msize_y & 1) == 0 {
    fail(
      "unsharp: Invalid even size for chroma matrix size \{chroma_msize_x}x\{chroma_msize_y}",
    )
  }
  {
    luma_msize_x,
    luma_msize_y,
    luma_amount,
    chroma_msize_x,
    chroma_msize_y,
    chroma_amount,
  }
}
///|
fn extract_parse_colorlevels_index(name : String) -> Int32 raise {
  match name {
    "rimin" => 0
    "gimin" => 1
    "bimin" => 2
    "aimin" => 3
    "rimax" => 4
    "gimax" => 5
    "bimax" => 6
    "aimax" => 7
    "romin" => 8
    "gomin" => 9
    "bomin" => 10
    "aomin" => 11
    "romax" => 12
    "gomax" => 13
    "bomax" => 14
    "aomax" => 15
    _ => fail("unsupported colorlevels option \{name}")
  }
}

///|
fn extract_parse_colorlevels(options : String) -> VideoColorLevelsOptions raise {
  let names : Array[String] = [
    "rimin", "gimin", "bimin", "aimin", "rimax", "gimax", "bimax", "aimax",
    "romin", "gomin", "bomin", "aomin", "romax", "gomax", "bomax", "aomax",
  ]
  let defaults : Array[Double] = [
    0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0,
    1.0, 1.0,
  ]
  let values = Array::makei(16, i => defaults[i])
  let set = FixedArray::make(16, false)
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let index = if name != "" {
        extract_parse_colorlevels_index(name)
      } else {
        let mut found = -1
        for i in 0..<16 {
          if found < 0 && !set[i] {
            found = i
          }
        }
        if found < 0 {
          fail("colorlevels: too many options")
        }
        found
      }
      set[index] = true
      let low = if index < 8 { -1.0 } else { 0.0 }
      values[index] = extract_parse_double_range(
        names[index],
        value,
        low,
        1.0,
      )
    }
  }
  {
    rimin: values[0],
    gimin: values[1],
    bimin: values[2],
    aimin: values[3],
    rimax: values[4],
    gimax: values[5],
    bimax: values[6],
    aimax: values[7],
    romin: values[8],
    gomin: values[9],
    bomin: values[10],
    aomin: values[11],
    romax: values[12],
    gomax: values[13],
    bomax: values[14],
    aomax: values[15],
  }
}

///|
fn extract_parse_chromakey(options : String) -> VideoChromakeyOptions raise {
  let mut red = 0
  let mut green = 0
  let mut blue = 0
  let mut similarity = 0.01
  let mut blend = 0.0
  let mut yuv = false
  let mut color_set = false
  let mut similarity_set = false
  let mut blend_set = false
  let mut yuv_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !color_set {
        "color"
      } else if !similarity_set {
        "similarity"
      } else if !blend_set {
        "blend"
      } else if !yuv_set {
        "yuv"
      } else {
        fail("chromakey: too many options")
      }
      match key {
        "color" => {
          color_set = true
          let (r, g, b, _) = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("chromakey: \{message}")
          }
          red = r
          green = g
          blue = b
        }
        "similarity" => {
          similarity_set = true
          similarity = extract_parse_double_range(
            "similarity",
            value,
            0.01,
            1.0,
          )
        }
        "blend" => {
          blend_set = true
          blend = extract_parse_double_range("blend", value, 0.0, 1.0)
        }
        "yuv" => {
          yuv_set = true
          yuv = extract_parse_bool(value, "yuv")
        }
        _ => fail("unsupported chromakey option \{name}")
      }
    }
  }
  { red, green, blue, similarity, blend, yuv }
}

///|
fn extract_parse_convolution_index(name : String) -> Int32 raise {
  match name {
    "0m" => 0
    "1m" => 1
    "2m" => 2
    "3m" => 3
    "0rdiv" => 4
    "1rdiv" => 5
    "2rdiv" => 6
    "3rdiv" => 7
    "0bias" => 8
    "1bias" => 9
    "2bias" => 10
    "3bias" => 11
    _ => fail("unsupported convolution option \{name}")
  }
}

///|
fn extract_parse_convolution(
  options : String,
) -> VideoConvolutionOptions raise {
  let names : Array[String] = [
    "0m", "1m", "2m", "3m", "0rdiv", "1rdiv", "2rdiv", "3rdiv", "0bias",
    "1bias", "2bias", "3bias",
  ]
  let matrix_sources : Array[String] = Array::make(
    4,
    "0 0 0 0 1 0 0 0 0",
  )
  let rdivs = Array::make(4, 1.0)
  let biases = Array::make(4, 0.0)
  let set = FixedArray::make(12, false)
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let index = if name != "" {
        extract_parse_convolution_index(name)
      } else {
        let mut found = -1
        for i in 0..<12 {
          if found < 0 && !set[i] {
            found = i
          }
        }
        if found < 0 {
          fail("convolution: too many options")
        }
        found
      }
      set[index] = true
      if index < 4 {
        let _ = video_convolution_parse_matrix(value) catch {
          VideoGeometryError(_) =>
            fail("convolution: invalid matrix for \{names[index]}")
        }
        matrix_sources[index] = value
      } else {
        let number = extract_parse_double_range(
          names[index],
          value,
          0.0,
          2147483647.0,
        )
        if index < 8 {
          rdivs[index - 4] = number
        } else {
          biases[index - 8] = number
        }
      }
    }
  }
  {
    matrix0: matrix_sources[0],
    matrix1: matrix_sources[1],
    matrix2: matrix_sources[2],
    matrix3: matrix_sources[3],
    rdiv0: rdivs[0],
    rdiv1: rdivs[1],
    rdiv2: rdivs[2],
    rdiv3: rdivs[3],
    bias0: biases[0],
    bias1: biases[1],
    bias2: biases[2],
    bias3: biases[3],
  }
}
