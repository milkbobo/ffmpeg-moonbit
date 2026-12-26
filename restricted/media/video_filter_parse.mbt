///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
      "pad" => Pad(extract_parse_pad(options))
      "rotate" => Rotate(extract_parse_rotate(options))
      "median" => Median(extract_parse_median(options))
      "fade" => Fade(extract_parse_fade(options))
     "gblur" => GBlur(extract_parse_gblur(options))
     "lut" => Lut(extract_parse_lut(options, 0, "lut"))
     "lutrgb" => LutRgb(extract_parse_lut(options, 1, "lutrgb"))
     "lutyuv" => LutYuv(extract_parse_lut(options, 2, "lutyuv"))
     "curves" => Curves(extract_parse_curves(options))
     "colorcontrast" =>
       ColorContrast(extract_parse_colorcontrast(options))
     "vibrance" => Vibrance(extract_parse_vibrance(options))
     "colorize" => Colorize(extract_parse_colorize(options))
     "huesaturation" =>
       HueSaturation(extract_parse_huesaturation(options))
     "colortemperature" =>
       ColorTemperature(extract_parse_colortemperature(options))
     "selectivecolor" =>
       SelectiveColor(extract_parse_selectivecolor(options))
     "colorcorrect" =>
       ColorCorrect(extract_parse_colorcorrect(options))
     "gradfun" => GradFun(extract_parse_gradfun(options))
     "deband" => Deband(extract_parse_deband(options))
     "chromashift" => ChromaShift(extract_parse_chromashift(options))
     "rgbashift" => RgbaShift(extract_parse_rgbashift(options))
     "monochrome" => Monochrome(extract_parse_monochrome(options))
     "pixelize" => Pixelize(extract_parse_pixelize(options))
     "exposure" => Exposure(extract_parse_exposure(options))
     "geq" => Geq(extract_parse_geq(options))
     "avgblur" => AvgBlur(extract_parse_avgblur(options))
     "cas" => Cas(extract_parse_cas(options))
     "dblur" => DBlur(extract_parse_dblur(options))
     "scroll" => Scroll(extract_parse_scroll(options))
     "removegrain" => RemoveGrain(extract_parse_removegrain(options))
     "noise" => Noise(extract_parse_noise(options))
     "bilateral" => Bilateral(extract_parse_bilateral(options))
     "fillborders" => FillBorders(extract_parse_fillborders(options))
     "lenscorrection" =>
       LensCorrection(extract_parse_lenscorrection(options))
     "swaprect" => SwapRect(extract_parse_swaprect(options))
     "shuffleplanes" => ShufflePlanes(extract_parse_shuffleplanes(options))
     "guided" => Guided(extract_parse_guided(options))
     "despill" => Despill(extract_parse_despill(options))
     "yaepblur" => YaepBlur(extract_parse_yaepblur(options))
     "hsvkey" => HsvKey(extract_parse_hsvkey(options, "hsvkey"))
     "hsvhold" => HsvHold(extract_parse_hsvkey(options, "hsvhold"))
     "chromanr" => ChromaNR(extract_parse_chromanr(options))
     "grayworld" =>
       if options == "" {
         GrayWorld
       } else {
         fail("grayworld takes no options")
       }
     "il" => Il(extract_parse_il(options))
    "shear" => Shear(extract_parse_shear(options))
    "maskfun" => MaskFun(extract_parse_maskfun(options))
    "epx" => Epx(extract_parse_epx(options))
    "backgroundkey" =>
      BackgroundKey(extract_parse_backgroundkey(options))
    "lagfun" => LagFun(extract_parse_lagfun(options))
    "erosion" => Erosion(extract_parse_neighbor(options, "erosion"))
    "dilation" => Dilation(extract_parse_neighbor(options, "dilation"))
    "deflate" => Deflate(extract_parse_neighbor(options, "deflate"))
    "inflate" => Inflate(extract_parse_neighbor(options, "inflate"))
    "shufflepixels" =>
      ShufflePixels(extract_parse_shufflepixels(options))
    "floodfill" => Floodfill(extract_parse_floodfill(options))
    "deblock" => Deblock(extract_parse_deblock(options))
    "tonemap" => Tonemap(extract_parse_tonemap(options))
    "normalize" => Normalize(extract_parse_normalize(options))
    "nlmeans" => Nlmeans(extract_parse_nlmeans(options))
    "xbr" => Xbr(extract_parse_xbr(options))
    "premultiply" => Premultiply(extract_parse_premultiply(options))
    "unpremultiply" => Unpremultiply(extract_parse_premultiply(options))
    "premultiply_dynamic" =>
      PremultiplyDynamic(extract_parse_premultiply(options))
    "prewitt" => Prewitt(extract_parse_edge_operator(options))
    "sobel" => Sobel(extract_parse_edge_operator(options))
    "roberts" => Roberts(extract_parse_edge_operator(options))
    "kirsch" => Kirsch(extract_parse_edge_operator(options))
    "scharr" => Scharr(extract_parse_edge_operator(options))
    "hqx" => Hqx(extract_parse_hqx(options))
    "field" => Field(extract_parse_field(options))
    "tmix" => Tmix(extract_parse_tmix(options))
    "greyedge" => GreyEdge(extract_parse_greyedge(options))
    "dctdnoiz" => DctDnoiz(extract_parse_dctdnoiz(options))
    "pseudocolor" =>
      PseudoColor(extract_parse_pseudocolor(options))
    "fftfilt" => FftFilt(extract_parse_fftfilt(options))
    "copy" =>
      if options == "" {
        CopyFrame
      } else {
        fail("copy takes no options")
      }
    "null" =>
      if options == "" {
        NullFrame
      } else {
        fail("null takes no options")
      }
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

///|
fn extract_parse_expression_valid(
  filter_name : String,
  option : String,
  value : String,
  names : Array[String],
) -> Unit raise {
  match av_expr_parse(value, const_names=names) {
    Ok(_) => ()
    Err(message) =>
      fail(
        "\{filter_name}: Error when evaluating the \{option} expression '\{value}': \{message}",
      )
  }
}

///|
fn extract_parse_duration(option : String, text : String) -> Double raise {
  let trimmed = text.trim()
  if trimmed == "" {
    fail("\{option} expects a duration")
  }
  let (number, scale) = if trimmed.has_suffix("ms") {
    (trimmed[:trimmed.length() - 2].to_owned(), 0.001)
  } else if trimmed.has_suffix("us") {
    (trimmed[:trimmed.length() - 2].to_owned(), 0.000001)
  } else if trimmed.has_suffix("s") {
    (trimmed[:trimmed.length() - 1].to_owned(), 1.0)
  } else {
    (trimmed.to_owned(), 1.0)
  }
  let value = @string.parse_double(number) catch {
    _ => fail("\{option} expects a duration, got \{text}")
  }
  if !value.is_finite() || value < 0.0 {
    fail("\{option} expects a non-negative duration, got \{text}")
  }
  value * scale
}

///|
fn extract_parse_pad(options : String) -> VideoPadOptions raise {
  let names : Array[String] = [
    "in_w", "iw", "in_h", "ih", "out_w", "ow", "out_h", "oh", "x", "y", "a",
    "sar", "dar", "hsub", "vsub",
  ]
  let mut width = "iw"
  let mut height = "ih"
  let mut x = "0"
  let mut y = "0"
  let mut color = "black"
  let mut eval_frame = false
  let mut width_set = false
  let mut height_set = false
  let mut x_set = false
  let mut y_set = false
  let mut color_set = false
  let mut eval_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "w" => "width"
          "h" => "height"
          "c" => "color"
          _ => name
        }
      } else if !width_set {
        "width"
      } else if !height_set {
        "height"
      } else if !x_set {
        "x"
      } else if !y_set {
        "y"
      } else if !color_set {
        "color"
      } else if !eval_set {
        "eval"
      } else {
        fail("pad: too many options")
      }
      match key {
        "width" => {
          width_set = true
          extract_parse_expression_valid("pad", "width", value, names)
          width = value
        }
        "height" => {
          height_set = true
          extract_parse_expression_valid("pad", "height", value, names)
          height = value
        }
        "x" => {
          x_set = true
          extract_parse_expression_valid("pad", "x", value, names)
          x = value
        }
        "y" => {
          y_set = true
          extract_parse_expression_valid("pad", "y", value, names)
          y = value
        }
        "color" => {
          color_set = true
          let _ = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("pad: \{message}")
          }
          color = value
        }
        "eval" => {
          eval_set = true
          eval_frame = match value {
            "init" | "0" => false
            "frame" | "1" => true
            _ => fail("pad: eval expects init or frame")
          }
        }
        _ => fail("unsupported pad option \{name}")
      }
    }
  }
  {
    width,
    height,
    x,
    y,
    color,
    eval_frame,
  }
}

///|
fn extract_parse_rotate(options : String) -> VideoRotateOptions raise {
  let names : Array[String] = [
    "in_w", "iw", "in_h", "ih", "out_w", "ow", "out_h", "oh", "hsub", "vsub",
    "n", "t",
  ]
  let mut angle = "0"
  let mut out_w = "iw"
  let mut out_h = "ih"
  let mut fill_color = "black"
  let mut fill_enable = true
  let mut bilinear = true
  let mut angle_set = false
  let mut out_w_set = false
  let mut out_h_set = false
  let mut fill_set = false
  let mut bilinear_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "a" => "angle"
          "ow" => "out_w"
          "oh" => "out_h"
          "c" => "fillcolor"
          _ => name
        }
      } else if !angle_set {
        "angle"
      } else if !out_w_set {
        "out_w"
      } else if !out_h_set {
        "out_h"
      } else if !fill_set {
        "fillcolor"
      } else if !bilinear_set {
        "bilinear"
      } else {
        fail("rotate: too many options")
      }
      match key {
        "angle" => {
          angle_set = true
          extract_parse_expression_valid("rotate", "angle", value, names)
          angle = value
        }
        "out_w" => {
          out_w_set = true
          extract_parse_rotate_size(value, "out_w", names)
          out_w = value
        }
        "out_h" => {
          out_h_set = true
          extract_parse_rotate_size(value, "out_h", names)
          out_h = value
        }
        "fillcolor" => {
          fill_set = true
          if value == "none" {
            fill_enable = false
            fill_color = "none"
          } else {
            let _ = video_parse_color(value) catch {
              VideoGeometryError(message) => fail("rotate: \{message}")
            }
            fill_enable = true
            fill_color = value
          }
        }
        "bilinear" => {
          bilinear_set = true
          bilinear = extract_parse_bool(value, "bilinear")
        }
        _ => fail("unsupported rotate option \{name}")
      }
    }
  }
  {
    angle,
    out_w,
    out_h,
    fill_color,
    fill_enable,
    bilinear,
  }
}

///|
fn extract_parse_rotate_size(
  value : String,
  option : String,
  names : Array[String],
) -> Unit raise {
  if (value.has_prefix("rotw(") || value.has_prefix("roth(")) &&
    value.has_suffix(")") {
    if value.length() <= 6 {
      fail("rotate: \{option} has an empty rotw/roth expression")
    }
    let inner = value[5:value.length() - 1].to_owned()
    extract_parse_expression_valid("rotate", option, inner, names)
  } else {
    extract_parse_expression_valid("rotate", option, value, names)
  }
}

///|
fn extract_parse_median(options : String) -> VideoMedianOptions raise {
  let mut radius : Int32 = 1
  let mut planes : Int32 = 15
  let mut radius_v : Int32 = 0
  let mut percentile = 0.5
  let mut radius_set = false
  let mut planes_set = false
  let mut radius_v_set = false
  let mut percentile_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !radius_set {
        "radius"
      } else if !planes_set {
        "planes"
      } else if !radius_v_set {
        "radiusV"
      } else if !percentile_set {
        "percentile"
      } else {
        fail("median: too many options")
      }
      match key {
        "radius" => {
          radius_set = true
          radius = extract_parse_int_range("radius", value, 1, 127)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "radiusV" => {
          radius_v_set = true
          radius_v = extract_parse_int_range("radiusV", value, 0, 127)
        }
        "percentile" => {
          percentile_set = true
          percentile = extract_parse_double_range("percentile", value, 0.0, 1.0)
        }
        _ => fail("unsupported median option \{name}")
      }
    }
  }
  { radius, radius_v, percentile, planes }
}

///|
fn extract_parse_fade(options : String) -> VideoFadeOptions raise {
  let mut fade_out = false
  let mut start_frame : Int32 = 0
  let mut nb_frames : Int32 = 25
  let mut alpha = false
  let mut start_time = 0.0
  let mut duration = 0.0
  let mut color = "black"
  let mut type_set = false
  let mut start_frame_set = false
  let mut nb_frames_set = false
  let mut alpha_set = false
  let mut start_time_set = false
  let mut duration_set = false
  let mut color_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "t" => "type"
          "s" => "start_frame"
          "n" => "nb_frames"
          "st" => "start_time"
          "d" => "duration"
          "c" => "color"
          _ => name
        }
      } else if !type_set {
        "type"
      } else if !start_frame_set {
        "start_frame"
      } else if !nb_frames_set {
        "nb_frames"
      } else if !alpha_set {
        "alpha"
      } else if !start_time_set {
        "start_time"
      } else if !duration_set {
        "duration"
      } else if !color_set {
        "color"
      } else {
        fail("fade: too many options")
      }
      match key {
        "type" => {
          type_set = true
          fade_out = match value {
            "in" | "0" => false
            "out" | "1" => true
            _ => fail("fade: type expects in or out")
          }
        }
        "start_frame" => {
          start_frame_set = true
          start_frame = extract_parse_int_range(
            "start_frame",
            value,
            0,
            2147483647,
          )
        }
        "nb_frames" => {
          nb_frames_set = true
          nb_frames = extract_parse_int_range(
            "nb_frames",
            value,
            1,
            2147483647,
          )
        }
        "alpha" => {
          alpha_set = true
          alpha = extract_parse_bool(value, "alpha")
        }
        "start_time" => {
          start_time_set = true
          start_time = extract_parse_duration("start_time", value)
        }
        "duration" => {
          duration_set = true
          duration = extract_parse_duration("duration", value)
        }
        "color" => {
          color_set = true
          let _ = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("fade: \{message}")
          }
          color = value
        }
        _ => fail("unsupported fade option \{name}")
      }
    }
  }
  {
    fade_out,
    start_frame,
    nb_frames,
    alpha,
    start_time,
    duration,
    color,
  }
}

///|
fn extract_parse_gblur(options : String) -> VideoGBlurOptions raise {
  let mut sigma = 0.5
  let mut steps : Int32 = 1
  let mut planes : Int32 = 15
  let mut sigma_v = -1.0
  let mut sigma_set = false
  let mut steps_set = false
  let mut planes_set = false
  let mut sigma_v_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !sigma_set {
        "sigma"
      } else if !steps_set {
        "steps"
      } else if !planes_set {
        "planes"
      } else if !sigma_v_set {
        "sigmaV"
      } else {
        fail("gblur: too many options")
      }
      match key {
        "sigma" => {
          sigma_set = true
          sigma = extract_parse_double_range("sigma", value, 0.0, 1024.0)
        }
        "steps" => {
          steps_set = true
          steps = extract_parse_int_range("steps", value, 1, 6)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "sigmaV" => {
          sigma_v_set = true
          sigma_v = extract_parse_double_range("sigmaV", value, -1.0, 1024.0)
        }
        _ => fail("unsupported gblur option \{name}")
      }
    }
  }
  { sigma, steps, planes, sigma_v }
}

///|
fn extract_parse_lut_expression(
  filter_name : String,
  option : String,
  value : String,
) -> Unit raise {
  let names : Array[String] = [
    "w", "h", "val", "maxval", "minval", "negval", "clipval",
  ]
  let func_names : Array[String] = ["clip", "gammaval", "gammaval709"]
  match
    av_expr_parse(value, const_names=names, func1_names=func_names) {
    Ok(_) => ()
    Err(message) =>
      fail(
        "\{filter_name}: Error when evaluating the \{option} expression '\{value}': \{message}",
      )
  }
}

///|
fn extract_parse_lut(
  options : String,
  mode : Int32,
  filter_name : String,
) -> VideoLutOptions raise {
  let expressions : Array[String] = [
    "clipval", "clipval", "clipval", "clipval",
  ]
  let mut positional = 0
  let mut shorthand = true
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let slot = if name != "" {
        shorthand = false
        let index = match name {
          "c0" | "y" | "r" => 0
          "c1" | "u" | "g" => 1
          "c2" | "v" | "b" => 2
          "c3" | "a" => 3
          _ => fail("unsupported \{filter_name} option \{name}")
        }
        extract_parse_lut_expression(filter_name, name, value)
        index
      } else if !shorthand {
        fail("\{filter_name}: No option name near '\{segment}'")
      } else if positional == 0 {
        positional += 1
        extract_parse_lut_expression(filter_name, "c0", value)
        0
      } else if positional == 1 {
        positional += 1
        extract_parse_lut_expression(filter_name, "c1", value)
        1
      } else if positional == 2 {
        positional += 1
        extract_parse_lut_expression(filter_name, "c2", value)
        2
      } else if positional == 3 {
        positional += 1
        extract_parse_lut_expression(filter_name, "c3", value)
        3
      } else {
        fail("\{filter_name}: too many options")
      }
      expressions[slot] = value
    }
  }
  {
    c0: expressions[0],
    c1: expressions[1],
    c2: expressions[2],
    c3: expressions[3],
    mode,
  }
}

///|
fn extract_parse_colorcontrast(
  options : String,
) -> VideoColorContrastOptions raise {
  let mut rc = 0.0
  let mut gm = 0.0
  let mut by = 0.0
  let mut rcw = 0.0
  let mut gmw = 0.0
  let mut byw = 0.0
  let mut preserve = 0.0
  let mut rc_set = false
  let mut gm_set = false
  let mut by_set = false
  let mut rcw_set = false
  let mut gmw_set = false
  let mut byw_set = false
  let mut pl_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !rc_set {
        "rc"
      } else if !gm_set {
        "gm"
      } else if !by_set {
        "by"
      } else if !rcw_set {
        "rcw"
      } else if !gmw_set {
        "gmw"
      } else if !byw_set {
        "byw"
      } else if !pl_set {
        "pl"
      } else {
        fail("colorcontrast: too many options")
      }
      match key {
        "rc" => {
          rc_set = true
          rc = extract_parse_double_range("rc", value, -1.0, 1.0)
        }
        "gm" => {
          gm_set = true
          gm = extract_parse_double_range("gm", value, -1.0, 1.0)
        }
        "by" => {
          by_set = true
          by = extract_parse_double_range("by", value, -1.0, 1.0)
        }
        "rcw" => {
          rcw_set = true
          rcw = extract_parse_double_range("rcw", value, 0.0, 1.0)
        }
        "gmw" => {
          gmw_set = true
          gmw = extract_parse_double_range("gmw", value, 0.0, 1.0)
        }
        "byw" => {
          byw_set = true
          byw = extract_parse_double_range("byw", value, 0.0, 1.0)
        }
        "pl" => {
          pl_set = true
          preserve = extract_parse_double_range("pl", value, 0.0, 1.0)
        }
        _ => fail("unsupported colorcontrast option \{name}")
      }
    }
  }
  { rc, gm, by, rcw, gmw, byw, preserve }
}

///|
fn extract_parse_vibrance(
  options : String,
) -> VideoVibranceOptions raise {
  let mut intensity = 0.0
  let mut rbal = 1.0
  let mut gbal = 1.0
  let mut bbal = 1.0
  let mut rlum = 0.212656
  let mut glum = 0.715158
  let mut blum = 0.072186
  let mut alternate = false
  let mut intensity_set = false
  let mut rbal_set = false
  let mut gbal_set = false
  let mut bbal_set = false
  let mut rlum_set = false
  let mut glum_set = false
  let mut blum_set = false
  let mut alternate_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !intensity_set {
        "intensity"
      } else if !rbal_set {
        "rbal"
      } else if !gbal_set {
        "gbal"
      } else if !bbal_set {
        "bbal"
      } else if !rlum_set {
        "rlum"
      } else if !glum_set {
        "glum"
      } else if !blum_set {
        "blum"
      } else if !alternate_set {
        "alternate"
      } else {
        fail("vibrance: too many options")
      }
      match key {
        "intensity" => {
          intensity_set = true
          intensity = extract_parse_double_range("intensity", value, -2.0, 2.0)
        }
        "rbal" => {
          rbal_set = true
          rbal = extract_parse_double_range("rbal", value, -10.0, 10.0)
        }
        "gbal" => {
          gbal_set = true
          gbal = extract_parse_double_range("gbal", value, -10.0, 10.0)
        }
        "bbal" => {
          bbal_set = true
          bbal = extract_parse_double_range("bbal", value, -10.0, 10.0)
        }
        "rlum" => {
          rlum_set = true
          rlum = extract_parse_double_range("rlum", value, 0.0, 1.0)
        }
        "glum" => {
          glum_set = true
          glum = extract_parse_double_range("glum", value, 0.0, 1.0)
        }
        "blum" => {
          blum_set = true
          blum = extract_parse_double_range("blum", value, 0.0, 1.0)
        }
        "alternate" => {
          alternate_set = true
          alternate = extract_parse_bool(value, "alternate")
        }
        _ => fail("unsupported vibrance option \{name}")
      }
    }
  }
  {
    intensity,
    rbal,
    gbal,
    bbal,
    rlum,
    glum,
    blum,
    alternate,
  }
}

///|
fn extract_parse_colorize(options : String) -> VideoColorizeOptions raise {
  let mut hue = 0.0
  let mut saturation = 0.5
  let mut lightness = 0.5
  let mut mix = 1.0
  let mut hue_set = false
  let mut saturation_set = false
  let mut lightness_set = false
  let mut mix_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !hue_set {
        "hue"
      } else if !saturation_set {
        "saturation"
      } else if !lightness_set {
        "lightness"
      } else if !mix_set {
        "mix"
      } else {
        fail("colorize: too many options")
      }
      match key {
        "hue" => {
          hue_set = true
          hue = extract_parse_double_range("hue", value, 0.0, 360.0)
        }
        "saturation" => {
          saturation_set = true
          saturation = extract_parse_double_range(
            "saturation",
            value,
            0.0,
            1.0,
          )
        }
        "lightness" => {
          lightness_set = true
          lightness = extract_parse_double_range(
            "lightness",
            value,
            0.0,
            1.0,
          )
        }
        "mix" => {
          mix_set = true
          mix = extract_parse_double_range("mix", value, 0.0, 1.0)
        }
        _ => fail("unsupported colorize option \{name}")
      }
    }
  }
  { hue, saturation, lightness, mix }
}

///|
fn extract_parse_curves_preset(value : String) -> Int32 raise {
  match value {
    "none" => 0
    "color_negative" => 1
    "cross_process" => 2
    "darker" => 3
    "increase_contrast" => 4
    "lighter" => 5
    "linear_contrast" => 6
    "medium_contrast" => 7
    "negative" => 8
    "strong_contrast" => 9
    "vintage" => 10
    _ => extract_parse_int_range("preset", value, 0, 10)
  }
}

///|
fn extract_parse_curves(options : String) -> VideoCurvesOptions raise {
  let mut red : String? = None
  let mut green : String? = None
  let mut blue : String? = None
  let mut master : String? = None
  let mut all : String? = None
  let mut preset : Int32 = 0
  let mut pchip = false
  let positional_names : Array[String] = [
    "preset", "master", "red", "green", "blue", "all", "psfile", "plot",
    "interp",
  ]
  let mut positional = 0
  let mut shorthand = true
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        shorthand = false
        match name {
          "m" => "master"
          "r" => "red"
          "g" => "green"
          "b" => "blue"
          _ => name
        }
      } else if !shorthand {
        fail("curves: No option name near '\{segment}'")
      } else if positional < positional_names.length() {
        let canonical = positional_names[positional]
        positional += 1
        canonical
      } else {
        fail("curves: too many options")
      }
      match key {
        "preset" => preset = extract_parse_curves_preset(value)
        "master" => master = Some(value)
        "red" => red = Some(value)
        "green" => green = Some(value)
        "blue" => blue = Some(value)
        "all" => all = Some(value)
        "psfile" =>
          fail("curves: psfile is not supported in the restricted build")
        "plot" =>
          fail("curves: plot is not supported in the restricted build")
        "interp" =>
          pchip = match value {
            "natural" | "0" => false
            "pchip" | "1" => true
            _ => fail("curves: interp expects natural or pchip")
          }
        _ => fail("unsupported curves option \{name}")
      }
    }
  }
  match all {
    Some(value) => {
      if red is None {
        red = Some(value)
      }
      if green is None {
        green = Some(value)
      }
      if blue is None {
        blue = Some(value)
      }
    }
    None => ()
  }
  if preset != 0 {
    let (pr, pg, pb, pm) = video_curves_preset_strings(preset)
    match pr {
      Some(value) => {
        if red is None {
          red = Some(value)
        }
      }
      None => ()
    }
    match pg {
      Some(value) => {
        if green is None {
          green = Some(value)
        }
      }
      None => ()
    }
    match pb {
      Some(value) => {
        if blue is None {
          blue = Some(value)
        }
      }
      None => ()
    }
    match pm {
      Some(value) => {
        if master is None {
          master = Some(value)
        }
      }
      None => ()
    }
  }
  { red, green, blue, master, pchip }
}

///|
fn extract_parse_huesaturation_colors(value : String) -> Int32 raise {
  let chars = value.to_array()
  let n = chars.length()
  if n == 0 {
    fail("huesaturation: colors needs a value")
  }
  let mut i = 0
  let mut current : Int32 = 0x3F
  while i < n {
    let mut cmd = 0
    if chars[i] == '+' {
      cmd = 1
      i += 1
    } else if chars[i] == '-' {
      cmd = 2
      i += 1
    }
    let start = i
    while i < n && chars[i] != '+' && chars[i] != '-' {
      i += 1
    }
    if i == start {
      fail("huesaturation: invalid colors value \{value}")
    }
    let segment = value[start:i].to_owned()
    let bit : Int32 = match segment {
      "r" => 1
      "y" => 2
      "g" => 4
      "c" => 8
      "b" => 16
      "m" => 32
      "a" | "all" => 0x3F
      _ =>
        @string.parse_int(segment) catch {
          _ => fail("huesaturation: invalid colors value \{value}")
        }
    }
    current = if cmd == 1 {
      current | bit
    } else if cmd == 2 {
      current & (0x3F ^ (bit & 0x3F))
    } else {
      bit
    }
  }
  if current < 0 || current > 0x3F {
    fail("huesaturation: colors must be between 0 and 63")
  }
  current
}

///|
fn extract_parse_huesaturation(
  options : String,
) -> VideoHueSaturationOptions raise {
  let mut hue = 0.0
  let mut saturation = 0.0
  let mut intensity = 0.0
  let mut colors : Int32 = 0x3F
  let mut strength = 1.0
  let mut rw = 0.333
  let mut gw = 0.334
  let mut bw = 0.333
  let mut lightness = false
  let mut hue_set = false
  let mut saturation_set = false
  let mut intensity_set = false
  let mut colors_set = false
  let mut strength_set = false
  let mut rw_set = false
  let mut gw_set = false
  let mut bw_set = false
  let mut lightness_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !hue_set {
        "hue"
      } else if !saturation_set {
        "saturation"
      } else if !intensity_set {
        "intensity"
      } else if !colors_set {
        "colors"
      } else if !strength_set {
        "strength"
      } else if !rw_set {
        "rw"
      } else if !gw_set {
        "gw"
      } else if !bw_set {
        "bw"
      } else if !lightness_set {
        "lightness"
      } else {
        fail("huesaturation: too many options")
      }
      match key {
        "hue" => {
          hue_set = true
          hue = extract_parse_double_range("hue", value, -180.0, 180.0)
        }
        "saturation" => {
          saturation_set = true
          saturation = extract_parse_double_range(
            "saturation",
            value,
            -1.0,
            1.0,
          )
        }
        "intensity" => {
          intensity_set = true
          intensity = extract_parse_double_range(
            "intensity",
            value,
            -1.0,
            1.0,
          )
        }
        "colors" => {
          colors_set = true
          colors = extract_parse_huesaturation_colors(value)
        }
        "strength" => {
          strength_set = true
          strength = extract_parse_double_range("strength", value, 0.0, 100.0)
        }
        "rw" => {
          rw_set = true
          rw = extract_parse_double_range("rw", value, 0.0, 1.0)
        }
        "gw" => {
          gw_set = true
          gw = extract_parse_double_range("gw", value, 0.0, 1.0)
        }
        "bw" => {
          bw_set = true
          bw = extract_parse_double_range("bw", value, 0.0, 1.0)
        }
        "lightness" => {
          lightness_set = true
          lightness = extract_parse_bool(value, "lightness")
        }
        _ => fail("unsupported huesaturation option \{name}")
      }
    }
  }
  { hue, saturation, intensity, colors, strength, rw, gw, bw, lightness }
}

///|
fn extract_parse_colortemperature(
  options : String,
) -> VideoColorTemperatureOptions raise {
  let mut temperature = 6500.0
  let mut mix = 1.0
  let mut preserve = 0.0
  let mut temperature_set = false
  let mut mix_set = false
  let mut preserve_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "pl" => "preserve"
          _ => name
        }
      } else if !temperature_set {
        "temperature"
      } else if !mix_set {
        "mix"
      } else if !preserve_set {
        "preserve"
      } else {
        fail("colortemperature: too many options")
      }
      match key {
        "temperature" => {
          temperature_set = true
          temperature = extract_parse_double_range(
            "temperature",
            value,
            1000.0,
            40000.0,
          )
        }
        "mix" => {
          mix_set = true
          mix = extract_parse_double_range("mix", value, 0.0, 1.0)
        }
        "preserve" => {
          preserve_set = true
          preserve = extract_parse_double_range("pl", value, 0.0, 1.0)
        }
        _ => fail("unsupported colortemperature option \{name}")
      }
    }
  }
  { temperature, mix, preserve }
}

///|
fn extract_parse_selective_is_space(ch : Char) -> Bool {
  let c = ch.to_int()
  c == 32 || c == 9 || c == 10 || c == 11 || c == 12 || c == 13
}

///|
fn extract_parse_selective_cmyk(
  value : String,
  range_name : String,
) -> Array[Double] raise {
  let chars = value.to_array()
  let n = chars.length()
  let values : Array[Double] = [0.0, 0.0, 0.0, 0.0]
  let mut at = 0
  let mut count = 0
  while count < 4 {
    while at < n && extract_parse_selective_is_space(chars[at]) {
      at += 1
    }
    if at >= n {
      break
    }
    let start = at
    while at < n && !extract_parse_selective_is_space(chars[at]) {
      at += 1
    }
    if at == start {
      break
    }
    let token = value[start:at].to_owned()
    let parsed = @string.parse_double(token) catch {
      _ => { break }
    }
    values[count] = Float::from_double(parsed).to_double()
    count += 1
  }
  let mut any = false
  for v in values {
    if v != 0.0 {
      any = true
    }
  }
  if any {
    for v in values {
      if v < -1.0 || v > 1.0 {
        fail(
          "selectivecolor: Invalid \{range_name} adjustments. Settings must be set in [-1;1] range",
        )
      }
    }
  }
  values
}

///|
fn extract_parse_selective_range_index(name : String) -> Int32 raise {
  match name {
    "reds" => 0
    "yellows" => 1
    "greens" => 2
    "cyans" => 3
    "blues" => 4
    "magentas" => 5
    "whites" => 6
    "neutrals" => 7
    "blacks" => 8
    _ => fail("unsupported selectivecolor option \{name}")
  }
}

///|
fn extract_parse_selectivecolor(
  options : String,
) -> VideoSelectiveColorOptions raise {
  let range_names : Array[String] = [
    "reds", "yellows", "greens", "cyans", "blues", "magentas", "whites",
    "neutrals", "blacks",
  ]
  let adjustments : Array[Double] = Array::make(36, 0.0)
  let mut relative = false
  let mut method_set = false
  let range_set = FixedArray::make(9, false)
  let mut psfile_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !method_set {
        "correction_method"
      } else {
        let mut found = -1
        for i in 0..<9 {
          if found < 0 && !range_set[i] {
            found = i
          }
        }
        if found >= 0 {
          range_names[found]
        } else if !psfile_set {
          "psfile"
        } else {
          fail("selectivecolor: too many options")
        }
      }
      if key == "correction_method" {
        method_set = true
        relative = match value {
          "absolute" | "0" => false
          "relative" | "1" => true
          _ => fail("selectivecolor: correction_method expects absolute or relative")
        }
      } else if key == "psfile" {
        psfile_set = true
        fail("selectivecolor: psfile is not supported in the restricted build")
      } else {
        let index = extract_parse_selective_range_index(key)
        range_set[index] = true
        let values = extract_parse_selective_cmyk(value, key)
        for c in 0..<4 {
          adjustments[index * 4 + c] = values[c]
        }
      }
    }
  }
  { adjustments, relative }
}

///|
fn extract_parse_colorcorrect_analyze(value : String) -> Int32 raise {
  match value {
    "manual" | "0" => 0
    "average" | "1" => 1
    "minmax" | "2" => 2
    "median" | "3" => 3
    _ =>
      fail(
        "colorcorrect: analyze expects manual, average, minmax, median or 0-3",
      )
  }
}

///|
fn extract_parse_colorcorrect(
  options : String,
) -> VideoColorCorrectOptions raise {
  let mut rl = 0.0
  let mut bl = 0.0
  let mut rh = 0.0
  let mut bh = 0.0
  let mut saturation = 1.0
  let mut analyze = 0
  let mut rl_set = false
  let mut bl_set = false
  let mut rh_set = false
  let mut bh_set = false
  let mut saturation_set = false
  let mut analyze_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !rl_set {
        "rl"
      } else if !bl_set {
        "bl"
      } else if !rh_set {
        "rh"
      } else if !bh_set {
        "bh"
      } else if !saturation_set {
        "saturation"
      } else if !analyze_set {
        "analyze"
      } else {
        fail("colorcorrect: too many options")
      }
      match key {
        "rl" => {
          rl_set = true
          rl = extract_parse_double_range("rl", value, -1.0, 1.0)
        }
        "bl" => {
          bl_set = true
          bl = extract_parse_double_range("bl", value, -1.0, 1.0)
        }
        "rh" => {
          rh_set = true
          rh = extract_parse_double_range("rh", value, -1.0, 1.0)
        }
        "bh" => {
          bh_set = true
          bh = extract_parse_double_range("bh", value, -1.0, 1.0)
        }
        "saturation" => {
          saturation_set = true
          saturation = extract_parse_double_range(
            "saturation",
            value,
            -3.0,
            3.0,
          )
        }
        "analyze" => {
          analyze_set = true
          analyze = extract_parse_colorcorrect_analyze(value)
        }
        _ => fail("unsupported colorcorrect option \{name}")
      }
    }
  }
  { rl, bl, rh, bh, saturation, analyze }
}

///|
fn extract_parse_gradfun(options : String) -> VideoGradFunOptions raise {
  let mut strength = 1.2
  let mut radius = 16
  let mut strength_set = false
  let mut radius_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !strength_set {
        "strength"
      } else if !radius_set {
        "radius"
      } else {
        fail("gradfun: too many options")
      }
      match key {
        "strength" => {
          strength_set = true
          strength = extract_parse_double_range(
            "strength",
            value,
            0.51,
            64.0,
          )
        }
        "radius" => {
          radius_set = true
          radius = extract_parse_int_range("radius", value, 4, 32)
        }
        _ => fail("unsupported gradfun option \{name}")
      }
    }
  }
  { strength, radius }
}

///|
fn extract_parse_shift_edge(value : String) -> Int32 raise {
  match value {
    "smear" | "0" => 0
    "wrap" | "1" => 1
    _ => fail("edge expects smear, wrap, 0 or 1, got \{value}")
  }
}

///|
fn extract_parse_deband(options : String) -> VideoDebandOptions raise {
  let mut thr1 = 0.02
  let mut thr2 = 0.02
  let mut thr3 = 0.02
  let mut thr4 = 0.02
  let mut range_value = 16
  let mut direction = 6.283185307179586
  let mut blur = true
  let mut coupling = false
  let mut thr1_set = false
  let mut thr2_set = false
  let mut thr3_set = false
  let mut thr4_set = false
  let mut range_set = false
  let mut direction_set = false
  let mut blur_set = false
  let mut coupling_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "r" => "range"
          "d" => "direction"
          "b" => "blur"
          "c" => "coupling"
          _ => name
        }
      } else if !thr1_set {
        "1thr"
      } else if !thr2_set {
        "2thr"
      } else if !thr3_set {
        "3thr"
      } else if !thr4_set {
        "4thr"
      } else if !range_set {
        "range"
      } else if !direction_set {
        "direction"
      } else if !blur_set {
        "blur"
      } else if !coupling_set {
        "coupling"
      } else {
        fail("deband: too many options")
      }
      match key {
        "1thr" => {
          thr1_set = true
          thr1 = extract_parse_double_range("1thr", value, 0.00003, 0.5)
        }
        "2thr" => {
          thr2_set = true
          thr2 = extract_parse_double_range("2thr", value, 0.00003, 0.5)
        }
        "3thr" => {
          thr3_set = true
          thr3 = extract_parse_double_range("3thr", value, 0.00003, 0.5)
        }
        "4thr" => {
          thr4_set = true
          thr4 = extract_parse_double_range("4thr", value, 0.00003, 0.5)
        }
        "range" => {
          range_set = true
          range_value = @string.parse_int(value) catch {
            _ => fail("range expects an integer, got \{value}")
          }
        }
        "direction" => {
          direction_set = true
          direction = extract_parse_double_range(
            "direction",
            value,
            -6.283185307179586,
            6.283185307179586,
          )
        }
        "blur" => {
          blur_set = true
          blur = extract_parse_bool(value, "blur")
        }
        "coupling" => {
          coupling_set = true
          coupling = extract_parse_bool(value, "coupling")
        }
        _ => fail("unsupported deband option \{name}")
      }
    }
  }
  {
    thr1,
    thr2,
    thr3,
    thr4,
    range: range_value,
    direction,
    blur,
    coupling,
  }
}

///|
fn extract_parse_chromashift(
  options : String,
) -> VideoChromaShiftOptions raise {
  let mut cbh = 0
  let mut cbv = 0
  let mut crh = 0
  let mut crv = 0
  let mut edge = 0
  let mut cbh_set = false
  let mut cbv_set = false
  let mut crh_set = false
  let mut crv_set = false
  let mut edge_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !cbh_set {
        "cbh"
      } else if !cbv_set {
        "cbv"
      } else if !crh_set {
        "crh"
      } else if !crv_set {
        "crv"
      } else if !edge_set {
        "edge"
      } else {
        fail("chromashift: too many options")
      }
      match key {
        "cbh" => {
          cbh_set = true
          cbh = extract_parse_int_range("cbh", value, -255, 255)
        }
        "cbv" => {
          cbv_set = true
          cbv = extract_parse_int_range("cbv", value, -255, 255)
        }
        "crh" => {
          crh_set = true
          crh = extract_parse_int_range("crh", value, -255, 255)
        }
        "crv" => {
          crv_set = true
          crv = extract_parse_int_range("crv", value, -255, 255)
        }
        "edge" => {
          edge_set = true
          edge = extract_parse_shift_edge(value)
        }
        _ => fail("unsupported chromashift option \{name}")
      }
    }
  }
  { cbh, cbv, crh, crv, edge }
}

///|
fn extract_parse_rgbashift(
  options : String,
) -> VideoRgbaShiftOptions raise {
  let mut rh = 0
  let mut rv = 0
  let mut gh = 0
  let mut gv = 0
  let mut bh = 0
  let mut bv = 0
  let mut ah = 0
  let mut av = 0
  let mut edge = 0
  let mut rh_set = false
  let mut rv_set = false
  let mut gh_set = false
  let mut gv_set = false
  let mut bh_set = false
  let mut bv_set = false
  let mut ah_set = false
  let mut av_set = false
  let mut edge_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !rh_set {
        "rh"
      } else if !rv_set {
        "rv"
      } else if !gh_set {
        "gh"
      } else if !gv_set {
        "gv"
      } else if !bh_set {
        "bh"
      } else if !bv_set {
        "bv"
      } else if !ah_set {
        "ah"
      } else if !av_set {
        "av"
      } else if !edge_set {
        "edge"
      } else {
        fail("rgbashift: too many options")
      }
      match key {
        "rh" => {
          rh_set = true
          rh = extract_parse_int_range("rh", value, -255, 255)
        }
        "rv" => {
          rv_set = true
          rv = extract_parse_int_range("rv", value, -255, 255)
        }
        "gh" => {
          gh_set = true
          gh = extract_parse_int_range("gh", value, -255, 255)
        }
        "gv" => {
          gv_set = true
          gv = extract_parse_int_range("gv", value, -255, 255)
        }
        "bh" => {
          bh_set = true
          bh = extract_parse_int_range("bh", value, -255, 255)
        }
        "bv" => {
          bv_set = true
          bv = extract_parse_int_range("bv", value, -255, 255)
        }
        "ah" => {
          ah_set = true
          ah = extract_parse_int_range("ah", value, -255, 255)
        }
        "av" => {
          av_set = true
          av = extract_parse_int_range("av", value, -255, 255)
        }
        "edge" => {
          edge_set = true
          edge = extract_parse_shift_edge(value)
        }
        _ => fail("unsupported rgbashift option \{name}")
      }
    }
  }
  { rh, rv, gh, gv, bh, bv, ah, av, edge }
}

///|
fn extract_parse_monochrome(
  options : String,
) -> VideoMonochromeOptions raise {
  let mut cb = 0.0
  let mut cr = 0.0
  let mut size = 1.0
  let mut high = 0.0
  let mut cb_set = false
  let mut cr_set = false
  let mut size_set = false
  let mut high_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !cb_set {
        "cb"
      } else if !cr_set {
        "cr"
      } else if !size_set {
        "size"
      } else if !high_set {
        "high"
      } else {
        fail("monochrome: too many options")
      }
      match key {
        "cb" => {
          cb_set = true
          cb = extract_parse_double_range("cb", value, -1.0, 1.0)
        }
        "cr" => {
          cr_set = true
          cr = extract_parse_double_range("cr", value, -1.0, 1.0)
        }
        "size" => {
          size_set = true
          size = extract_parse_double_range("size", value, 0.1, 10.0)
        }
        "high" => {
          high_set = true
          high = extract_parse_double_range("high", value, 0.0, 1.0)
        }
        _ => fail("unsupported monochrome option \{name}")
      }
    }
  }
  { cb, cr, size, high }
}

///|
fn extract_parse_pixelize_mode(value : String) -> Int32 raise {
  match value {
    "avg" | "0" => 0
    "min" | "1" => 1
    "max" | "2" => 2
    _ => fail("pixelize: mode expects avg, min, max or 0-2, got \{value}")
  }
}

///|
fn extract_parse_pixelize(options : String) -> VideoPixelizeOptions raise {
  let mut width = 16
  let mut height = 16
  let mut mode = 0
  let mut planes = 15
  let mut width_set = false
  let mut height_set = false
  let mut mode_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "w" => "width"
          "h" => "height"
          "m" => "mode"
          "p" => "planes"
          _ => name
        }
      } else if !width_set {
        "width"
      } else if !height_set {
        "height"
      } else if !mode_set {
        "mode"
      } else if !planes_set {
        "planes"
      } else {
        fail("pixelize: too many options")
      }
      match key {
        "width" => {
          width_set = true
          width = extract_parse_int_range("width", value, 1, 1024)
        }
        "height" => {
          height_set = true
          height = extract_parse_int_range("height", value, 1, 1024)
        }
        "mode" => {
          mode_set = true
          mode = extract_parse_pixelize_mode(value)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported pixelize option \{name}")
      }
    }
  }
  { width, height, mode, planes }
}

///|
fn extract_parse_exposure(
  options : String,
) -> VideoExposureOptions raise {
  let mut exposure = 0.0
  let mut black = 0.0
  let mut exposure_set = false
  let mut black_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !exposure_set {
        "exposure"
      } else if !black_set {
        "black"
      } else {
        fail("exposure: too many options")
      }
      match key {
        "exposure" => {
          exposure_set = true
          exposure = extract_parse_double_range(
            "exposure",
            value,
            -3.0,
            3.0,
          )
        }
        "black" => {
          black_set = true
          black = extract_parse_double_range("black", value, -1.0, 1.0)
        }
        _ => fail("unsupported exposure option \{name}")
      }
    }
  }
  { exposure, black }
}

///|
fn extract_parse_geq_interpolation(value : String) -> Int32 raise {
  match value {
    "nearest" | "n" | "0" => 0
    "bilinear" | "b" | "1" => 1
    _ =>
      fail(
        "geq: interpolation expects nearest, bilinear, n, b, 0 or 1, got \{value}",
      )
  }
}

///|
fn extract_parse_geq_validate(text : String, is_rgb : Bool) -> Unit raise {
  let funcs = if is_rgb {
    video_extra8_geq_func2_rgb
  } else {
    video_extra8_geq_func2_yuv
  }
  match
    av_expr_parse(
      text,
      const_names=video_extra8_geq_var_names,
      func2_names=funcs,
    ) {
    Ok(_) => ()
    Err(message) => fail("geq: \{message}")
  }
}

///|
fn extract_parse_geq(options : String) -> VideoGeqOptions raise {
  let mut lum : String? = None
  let mut cb : String? = None
  let mut cr : String? = None
  let mut alpha : String? = None
  let mut red : String? = None
  let mut green : String? = None
  let mut blue : String? = None
  let mut interpolation = 1
  let mut lum_set = false
  let mut cb_set = false
  let mut cr_set = false
  let mut alpha_set = false
  let mut red_set = false
  let mut green_set = false
  let mut blue_set = false
  let mut interpolation_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "lum_expr" => "lum"
          "cb_expr" => "cb"
          "cr_expr" => "cr"
          "alpha_expr" | "a" => "alpha"
          "red_expr" | "r" => "red"
          "green_expr" | "g" => "green"
          "blue_expr" | "b" => "blue"
          "i" => "interpolation"
          _ => name
        }
      } else if !lum_set {
        "lum"
      } else if !cb_set {
        "cb"
      } else if !cr_set {
        "cr"
      } else if !alpha_set {
        "alpha"
      } else if !red_set {
        "red"
      } else if !green_set {
        "green"
      } else if !blue_set {
        "blue"
      } else if !interpolation_set {
        "interpolation"
      } else {
        fail("geq: too many options")
      }
      match key {
        "lum" => {
          lum_set = true
          lum = Some(value)
        }
        "cb" => {
          cb_set = true
          cb = Some(value)
        }
        "cr" => {
          cr_set = true
          cr = Some(value)
        }
        "alpha" => {
          alpha_set = true
          alpha = Some(value)
        }
        "red" => {
          red_set = true
          red = Some(value)
        }
        "green" => {
          green_set = true
          green = Some(value)
        }
        "blue" => {
          blue_set = true
          blue = Some(value)
        }
        "interpolation" => {
          interpolation_set = true
          interpolation = extract_parse_geq_interpolation(value)
        }
        _ => fail("unsupported geq option \{name}")
      }
    }
  }
  let has_lum = lum_set
  let has_cb = cb_set
  let has_cr = cr_set
  let has_red = red_set
  let has_green = green_set
  let has_blue = blue_set
  if !has_lum && !has_red && !has_green && !has_blue {
    fail("geq: A luminance or RGB expression is mandatory")
  }
  let has_yuv = has_lum || has_cb || has_cr
  let has_rgb = has_red || has_green || has_blue
  if has_yuv && has_rgb {
    fail("geq: Either YCbCr or RGB but not both must be specified")
  }
  let is_rgb = !has_lum
  match lum {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  match cb {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  match cr {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  match alpha {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  match red {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  match green {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  match blue {
    Some(text) => extract_parse_geq_validate(text, is_rgb)
    None => ()
  }
  { lum, cb, cr, alpha, red, green, blue, interpolation }
}

///|
fn extract_parse_avgblur(options : String) -> VideoAvgBlurOptions raise {
  let mut size_x = 1
  let mut planes = 15
  let mut size_y = 0
  let mut size_x_set = false
  let mut planes_set = false
  let mut size_y_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "sizeX" => "size_x"
          "sizeY" => "size_y"
          _ => name
        }
      } else if !size_x_set {
        "size_x"
      } else if !planes_set {
        "planes"
      } else if !size_y_set {
        "size_y"
      } else {
        fail("avgblur: too many options")
      }
      match key {
        "size_x" => {
          size_x_set = true
          size_x = extract_parse_int_range("sizeX", value, 1, 1024)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "size_y" => {
          size_y_set = true
          size_y = extract_parse_int_range("sizeY", value, 0, 1024)
        }
        _ => fail("unsupported avgblur option \{name}")
      }
    }
  }
  { size_x, planes, size_y }
}

///|
fn extract_parse_cas(options : String) -> VideoCasOptions raise {
  let mut strength = 0.0
  let mut planes = 7
  let mut strength_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !strength_set {
        "strength"
      } else if !planes_set {
        "planes"
      } else {
        fail("cas: too many options")
      }
      match key {
        "strength" => {
          strength_set = true
          strength = extract_parse_double_range("strength", value, 0.0, 1.0)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported cas option \{name}")
      }
    }
  }
  { strength, planes }
}

///|
fn extract_parse_dblur(options : String) -> VideoDBlurOptions raise {
  let mut angle = 45.0
  let mut radius = 5.0
  let mut planes = 15
  let mut angle_set = false
  let mut radius_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !angle_set {
        "angle"
      } else if !radius_set {
        "radius"
      } else if !planes_set {
        "planes"
      } else {
        fail("dblur: too many options")
      }
      match key {
        "angle" => {
          angle_set = true
          angle = extract_parse_double_range("angle", value, 0.0, 360.0)
        }
        "radius" => {
          radius_set = true
          radius = extract_parse_double_range("radius", value, 0.0, 8192.0)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported dblur option \{name}")
      }
    }
  }
  { angle, radius, planes }
}

///|
fn extract_parse_scroll(options : String) -> VideoScrollOptions raise {
  let mut horizontal = 0.0
  let mut vertical = 0.0
  let mut hpos = 0.0
  let mut vpos = 0.0
  let mut horizontal_set = false
  let mut vertical_set = false
  let mut hpos_set = false
  let mut vpos_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "h" => "horizontal"
          "v" => "vertical"
          _ => name
        }
      } else if !horizontal_set {
        "horizontal"
      } else if !vertical_set {
        "vertical"
      } else if !hpos_set {
        "hpos"
      } else if !vpos_set {
        "vpos"
      } else {
        fail("scroll: too many options")
      }
      match key {
        "horizontal" => {
          horizontal_set = true
          horizontal = extract_parse_double_range(
            "horizontal",
            value,
            -1.0,
            1.0,
          )
        }
        "vertical" => {
          vertical_set = true
          vertical = extract_parse_double_range("vertical", value, -1.0, 1.0)
        }
        "hpos" => {
          hpos_set = true
          hpos = extract_parse_double_range("hpos", value, 0.0, 1.0)
        }
        "vpos" => {
          vpos_set = true
          vpos = extract_parse_double_range("vpos", value, 0.0, 1.0)
        }
        _ => fail("unsupported scroll option \{name}")
      }
    }
  }
  { horizontal, vertical, hpos, vpos }
}

///|
fn extract_parse_removegrain(
  options : String,
) -> VideoRemoveGrainOptions raise {
  let modes : Array[Int32] = [0, 0, 0, 0]
  let set = FixedArray::make(4, false)
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let index = if name != "" {
        match name {
          "m0" => 0
          "m1" => 1
          "m2" => 2
          "m3" => 3
          _ => fail("unsupported removegrain option \{name}")
        }
      } else {
        let mut found = -1
        for i in 0..<4 {
          if found < 0 && !set[i] {
            found = i
          }
        }
        if found < 0 {
          fail("removegrain: too many options")
        }
        found
      }
      set[index] = true
      modes[index] = extract_parse_int_range(
        "m\{index}",
        value,
        0,
        24,
      )
    }
  }
  { modes }
}

///|
fn extract_parse_noise_flag_names(value : String) -> Int32 raise {
  let chars = value.to_array()
  let n = chars.length()
  if n == 0 {
    fail("noise: flags needs a value")
  }
  let mut current : Int32 = 0
  let mut add = true
  let mut after_op = false
  let mut i = 0
  while i < n {
    let code = chars[i].to_int()
    if code == 43 {
      if after_op {
        fail("noise: invalid flags value \{value}")
      }
      add = true
      after_op = true
      i += 1
    } else if code == 45 {
      if after_op {
        fail("noise: invalid flags value \{value}")
      }
      add = false
      after_op = true
      i += 1
    } else {
      let bit : Int32 = if code == 97 {
        8
      } else if code == 112 {
        16
      } else if code == 116 {
        2
      } else if code == 117 {
        1
      } else {
        fail("noise: invalid flags value \{value}")
      }
      current = if add { current | bit } else { current & (31 ^ bit) }
      after_op = false
      i += 1
    }
  }
  if after_op {
    fail("noise: invalid flags value \{value}")
  }
  current
}

///|
fn extract_parse_noise_flags(value : String) -> Int32 raise {
  if value == "" {
    fail("noise: flags needs a value")
  }
  let parsed = @string.parse_int(value) catch {
    _ => return extract_parse_noise_flag_names(value)
  }
  if parsed < 0 || parsed > 31 {
    fail("noise: flags must be between 0 and 31, got \{value}")
  }
  parsed
}

///|
fn extract_parse_noise_seed(value : String, option : String) -> Int32 raise {
  let parsed : Int32 = @string.parse_int(value) catch {
    _ => fail("noise: \{option} expects an integer, got \{value}")
  }
  if parsed < -1 {
    fail("noise: \{option} must be >= -1, got \{value}")
  }
  parsed
}

///|
fn extract_parse_noise_group(name : String) -> (Int32, Int32) raise {
  match name {
    "all_seed" => (-1, 0)
    "all_strength" | "alls" => (-1, 1)
    "all_flags" | "allf" => (-1, 2)
    "c0_seed" => (0, 0)
    "c0_strength" | "c0s" => (0, 1)
    "c0_flags" | "c0f" => (0, 2)
    "c1_seed" => (1, 0)
    "c1_strength" | "c1s" => (1, 1)
    "c1_flags" | "c1f" => (1, 2)
    "c2_seed" => (2, 0)
    "c2_strength" | "c2s" => (2, 1)
    "c2_flags" | "c2f" => (2, 2)
    "c3_seed" => (3, 0)
    "c3_strength" | "c3s" => (3, 1)
    "c3_flags" | "c3f" => (3, 2)
    _ => fail("unsupported noise option \{name}")
  }
}

///|
fn extract_parse_noise(options : String) -> VideoNoiseOptions raise {
  let mut all_seed = -1
  let mut all_strength = 0
  let mut all_flags = 0
  let seeds : Array[Int32] = [-1, -1, -1, -1]
  let strengths : Array[Int32] = [0, 0, 0, 0]
  let flags : Array[Int32] = [0, 0, 0, 0]
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      if name == "" {
        fail("noise expects named options")
      }
      let (group, kind) = extract_parse_noise_group(name)
      if kind == 0 {
        let parsed = extract_parse_noise_seed(value, name)
        if group < 0 {
          all_seed = parsed
        } else {
          seeds[group] = parsed
        }
      } else if kind == 1 {
        let parsed = extract_parse_int_range(name, value, 0, 100)
        if group < 0 {
          all_strength = parsed
        } else {
          strengths[group] = parsed
        }
      } else {
        let parsed = extract_parse_noise_flags(value)
        if group < 0 {
          all_flags = parsed
        } else {
          flags[group] = parsed
        }
      }
    }
  }
  { all_seed, all_strength, all_flags, seeds, strengths, flags }
}
///|
fn extract_parse_bilateral(options : String) -> VideoBilateralOptions raise {
  let mut sigma_s = 0.1
  let mut sigma_r = 0.1
  let mut planes = 1
  let mut sigma_s_set = false
  let mut sigma_r_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !sigma_s_set {
        "sigmaS"
      } else if !sigma_r_set {
        "sigmaR"
      } else if !planes_set {
        "planes"
      } else {
        fail("bilateral: too many options")
      }
      match key {
        "sigmaS" => {
          sigma_s_set = true
          sigma_s = extract_parse_double_range("sigmaS", value, 0.0, 512.0)
        }
        "sigmaR" => {
          sigma_r_set = true
          sigma_r = extract_parse_double_range("sigmaR", value, 0.0, 1.0)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported bilateral option \{name}")
      }
    }
  }
  { sigma_s, sigma_r, planes }
}

///|
fn extract_parse_fillborders_mode(value : String) -> Int32 raise {
  match value {
    "smear" => 0
    "mirror" => 1
    "fixed" => 2
    "reflect" => 3
    "wrap" => 4
    "fade" => 5
    "margins" => 6
    _ => extract_parse_int_range("mode", value, 0, 6)
  }
}

///|
fn extract_parse_fillborders(
  options : String,
) -> VideoFillBordersOptions raise {
  let mut left = 0
  let mut right = 0
  let mut top = 0
  let mut bottom = 0
  let mut mode = 0
  let mut red = 0
  let mut green = 0
  let mut blue = 0
  let mut alpha = 255
  let mut left_set = false
  let mut right_set = false
  let mut top_set = false
  let mut bottom_set = false
  let mut mode_set = false
  let mut color_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !left_set {
        "left"
      } else if !right_set {
        "right"
      } else if !top_set {
        "top"
      } else if !bottom_set {
        "bottom"
      } else if !mode_set {
        "mode"
      } else if !color_set {
        "color"
      } else {
        fail("fillborders: too many options")
      }
      match key {
        "left" => {
          left_set = true
          left = extract_parse_int_range("left", value, 0, 2147483647)
        }
        "right" => {
          right_set = true
          right = extract_parse_int_range("right", value, 0, 2147483647)
        }
        "top" => {
          top_set = true
          top = extract_parse_int_range("top", value, 0, 2147483647)
        }
        "bottom" => {
          bottom_set = true
          bottom = extract_parse_int_range("bottom", value, 0, 2147483647)
        }
        "mode" => {
          mode_set = true
          mode = extract_parse_fillborders_mode(value)
        }
        "color" => {
          color_set = true
          let (r, g, b, a) = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("fillborders: \{message}")
          }
          red = r
          green = g
          blue = b
          alpha = a
        }
        _ => fail("unsupported fillborders option \{name}")
      }
    }
  }
  { left, right, top, bottom, mode, red, green, blue, alpha }
}

///|
fn extract_parse_lenscorrection_interpolation(
  value : String,
) -> Int32 raise {
  match value {
    "nearest" => 0
    "bilinear" => 1
    _ => extract_parse_int_range("i", value, 0, 64)
  }
}

///|
fn extract_parse_lenscorrection(
  options : String,
) -> VideoLensCorrectionOptions raise {
  let mut cx = 0.5
  let mut cy = 0.5
  let mut k1 = 0.0
  let mut k2 = 0.0
  let mut interpolation = 0
  let mut red = 0
  let mut green = 0
  let mut blue = 0
  let mut alpha = 0
  let mut cx_set = false
  let mut cy_set = false
  let mut k1_set = false
  let mut k2_set = false
  let mut interpolation_set = false
  let mut color_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !cx_set {
        "cx"
      } else if !cy_set {
        "cy"
      } else if !k1_set {
        "k1"
      } else if !k2_set {
        "k2"
      } else if !interpolation_set {
        "i"
      } else if !color_set {
        "fc"
      } else {
        fail("lenscorrection: too many options")
      }
      match key {
        "cx" => {
          cx_set = true
          cx = extract_parse_double_range("cx", value, 0.0, 1.0)
        }
        "cy" => {
          cy_set = true
          cy = extract_parse_double_range("cy", value, 0.0, 1.0)
        }
        "k1" => {
          k1_set = true
          k1 = extract_parse_double_range("k1", value, -1.0, 1.0)
        }
        "k2" => {
          k2_set = true
          k2 = extract_parse_double_range("k2", value, -1.0, 1.0)
        }
        "i" => {
          interpolation_set = true
          interpolation = extract_parse_lenscorrection_interpolation(value)
        }
        "fc" => {
          color_set = true
          let (r, g, b, a) = video_parse_color(value) catch {
            VideoGeometryError(message) =>
              fail("lenscorrection: \{message}")
          }
          red = r
          green = g
          blue = b
          alpha = a
        }
        _ => fail("unsupported lenscorrection option \{name}")
      }
    }
  }
  {
    cx,
    cy,
    k1,
    k2,
    interpolation,
    red,
    green,
    blue,
    alpha,
  }
}
///|
fn extract_parse_swaprect(options : String) -> VideoSwapRectOptions raise {
  let mut w = "w/2"
  let mut h = "h/2"
  let mut x1 = "w/2"
  let mut y1 = "h/2"
  let mut x2 = "0"
  let mut y2 = "0"
  let mut w_set = false
  let mut h_set = false
  let mut x1_set = false
  let mut y1_set = false
  let mut x2_set = false
  let mut y2_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !w_set {
        "w"
      } else if !h_set {
        "h"
      } else if !x1_set {
        "x1"
      } else if !y1_set {
        "y1"
      } else if !x2_set {
        "x2"
      } else if !y2_set {
        "y2"
      } else {
        fail("swaprect: too many options")
      }
      match key {
        "w" => {
          w_set = true
          video_extra12_swaprect_validate_expr(value, "w") catch {
            VideoGeometryError(message) => fail("swaprect: \{message}")
          }
          w = value
        }
        "h" => {
          h_set = true
          video_extra12_swaprect_validate_expr(value, "h") catch {
            VideoGeometryError(message) => fail("swaprect: \{message}")
          }
          h = value
        }
        "x1" => {
          x1_set = true
          video_extra12_swaprect_validate_expr(value, "x1") catch {
            VideoGeometryError(message) => fail("swaprect: \{message}")
          }
          x1 = value
        }
        "y1" => {
          y1_set = true
          video_extra12_swaprect_validate_expr(value, "y1") catch {
            VideoGeometryError(message) => fail("swaprect: \{message}")
          }
          y1 = value
        }
        "x2" => {
          x2_set = true
          video_extra12_swaprect_validate_expr(value, "x2") catch {
            VideoGeometryError(message) => fail("swaprect: \{message}")
          }
          x2 = value
        }
        "y2" => {
          y2_set = true
          video_extra12_swaprect_validate_expr(value, "y2") catch {
            VideoGeometryError(message) => fail("swaprect: \{message}")
          }
          y2 = value
        }
        _ => fail("unsupported swaprect option \{name}")
      }
    }
  }
  { w, h, x1, y1, x2, y2 }
}

///|
fn extract_parse_shuffleplanes(
  options : String,
) -> VideoShufflePlanesOptions raise {
  let mut map0 = 0
  let mut map1 = 1
  let mut map2 = 2
  let mut map3 = 3
  let mut map0_set = false
  let mut map1_set = false
  let mut map2_set = false
  let mut map3_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !map0_set {
        "map0"
      } else if !map1_set {
        "map1"
      } else if !map2_set {
        "map2"
      } else if !map3_set {
        "map3"
      } else {
        fail("shuffleplanes: too many options")
      }
      match key {
        "map0" => {
          map0_set = true
          map0 = extract_parse_int_range("map0", value, 0, 3)
        }
        "map1" => {
          map1_set = true
          map1 = extract_parse_int_range("map1", value, 0, 3)
        }
        "map2" => {
          map2_set = true
          map2 = extract_parse_int_range("map2", value, 0, 3)
        }
        "map3" => {
          map3_set = true
          map3 = extract_parse_int_range("map3", value, 0, 3)
        }
        _ => fail("unsupported shuffleplanes option \{name}")
      }
    }
  }
  { map0, map1, map2, map3 }
}

///|
fn extract_parse_guided_mode(value : String) -> Int32 raise {
  match value {
    "basic" => 0
    "fast" => 1
    _ => extract_parse_int_range("mode", value, 0, 1)
  }
}

///|
fn extract_parse_guided_guidance(value : String) -> Int32 raise {
  match value {
    "off" => 0
    "on" => 1
    _ => extract_parse_int_range("guidance", value, 0, 1)
  }
}

///|
fn extract_parse_guided(options : String) -> VideoGuidedOptions raise {
  let mut radius = 3
  let mut eps = 0.01
  let mut mode = 0
  let mut sub = 4
  let mut guidance = 0
  let mut planes = 1
  let mut radius_set = false
  let mut eps_set = false
  let mut mode_set = false
  let mut sub_set = false
  let mut guidance_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !radius_set {
        "radius"
      } else if !eps_set {
        "eps"
      } else if !mode_set {
        "mode"
      } else if !sub_set {
        "sub"
      } else if !guidance_set {
        "guidance"
      } else if !planes_set {
        "planes"
      } else {
        fail("guided: too many options")
      }
      match key {
        "radius" => {
          radius_set = true
          radius = extract_parse_int_range("radius", value, 1, 20)
        }
        "eps" => {
          eps_set = true
          eps = extract_parse_double_range("eps", value, 0.0, 1.0)
        }
        "mode" => {
          mode_set = true
          mode = extract_parse_guided_mode(value)
        }
        "sub" => {
          sub_set = true
          sub = extract_parse_int_range("sub", value, 2, 64)
        }
        "guidance" => {
          guidance_set = true
          guidance = extract_parse_guided_guidance(value)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported guided option \{name}")
      }
    }
  }
  { radius, eps, mode, sub, guidance, planes }
}
///|
fn extract_parse_despill_type(value : String) -> Int32 raise {
  match value {
    "green" | "0" => 0
    "blue" | "1" => 1
    _ => extract_parse_int_range("type", value, 0, 1)
  }
}

///|
fn extract_parse_despill(options : String) -> VideoDespillOptions raise {
  let mut kind = 0
  let mut mix = 0.5
  let mut expand = 0.0
  let mut red = 0.0
  let mut green = -1.0
  let mut blue = 0.0
  let mut brightness = 0.0
  let mut alpha = false
  let mut type_set = false
  let mut mix_set = false
  let mut expand_set = false
  let mut red_set = false
  let mut green_set = false
  let mut blue_set = false
  let mut brightness_set = false
  let mut alpha_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !type_set {
        "type"
      } else if !mix_set {
        "mix"
      } else if !expand_set {
        "expand"
      } else if !red_set {
        "red"
      } else if !green_set {
        "green"
      } else if !blue_set {
        "blue"
      } else if !brightness_set {
        "brightness"
      } else if !alpha_set {
        "alpha"
      } else {
        fail("despill: too many options")
      }
      match key {
        "type" => {
          type_set = true
          kind = extract_parse_despill_type(value)
        }
        "mix" => {
          mix_set = true
          mix = extract_parse_double_range("mix", value, 0.0, 1.0)
        }
        "expand" => {
          expand_set = true
          expand = extract_parse_double_range("expand", value, 0.0, 1.0)
        }
        "red" => {
          red_set = true
          red = extract_parse_double_range("red", value, -100.0, 100.0)
        }
        "green" => {
          green_set = true
          green = extract_parse_double_range("green", value, -100.0, 100.0)
        }
        "blue" => {
          blue_set = true
          blue = extract_parse_double_range("blue", value, -100.0, 100.0)
        }
        "brightness" => {
          brightness_set = true
          brightness = extract_parse_double_range(
            "brightness",
            value,
            -10.0,
            10.0,
          )
        }
        "alpha" => {
          alpha_set = true
          alpha = extract_parse_bool(value, "alpha")
        }
        _ => fail("unsupported despill option \{name}")
      }
    }
  }
  { kind, mix, expand, red, green, blue, brightness, alpha }
}

///|
fn extract_parse_yaepblur(options : String) -> VideoYaepBlurOptions raise {
  let mut radius = 3
  let mut planes = 1
  let mut sigma = 128
  let mut radius_set = false
  let mut planes_set = false
  let mut sigma_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "r" => "radius"
          "p" => "planes"
          "s" => "sigma"
          _ => name
        }
      } else if !radius_set {
        "radius"
      } else if !planes_set {
        "planes"
      } else if !sigma_set {
        "sigma"
      } else {
        fail("yaepblur: too many options")
      }
      match key {
        "radius" => {
          radius_set = true
          radius = extract_parse_int_range("radius", value, 0, 2147483647)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "sigma" => {
          sigma_set = true
          sigma = extract_parse_int_range("sigma", value, 1, 2147483647)
        }
        _ => fail("unsupported yaepblur option \{name}")
      }
    }
  }
  { radius, sigma, planes }
}

///|
fn extract_parse_hsvkey(
  options : String,
  filter_name : String,
) -> VideoHsvKeyOptions raise {
  let mut hue = 0.0
  let mut sat = 0.0
  let mut val = 0.0
  let mut similarity = 0.01
  let mut blend = 0.0
  let mut hue_set = false
  let mut sat_set = false
  let mut val_set = false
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
      } else if !hue_set {
        "hue"
      } else if !sat_set {
        "sat"
      } else if !val_set {
        "val"
      } else if !similarity_set {
        "similarity"
      } else if !blend_set {
        "blend"
      } else {
        fail("\{filter_name}: too many options")
      }
      match key {
        "hue" => {
          hue_set = true
          hue = extract_parse_double_range("hue", value, -360.0, 360.0)
        }
        "sat" => {
          sat_set = true
          sat = extract_parse_double_range("sat", value, -1.0, 1.0)
        }
        "val" => {
          val_set = true
          val = extract_parse_double_range("val", value, -1.0, 1.0)
        }
        "similarity" => {
          similarity_set = true
          similarity = extract_parse_double_range(
            "similarity",
            value,
            0.00001,
            1.0,
          )
        }
        "blend" => {
          blend_set = true
          blend = extract_parse_double_range("blend", value, 0.0, 1.0)
        }
        _ => fail("unsupported \{filter_name} option \{name}")
      }
    }
  }
  { hue, sat, val, similarity, blend }
}
///|
fn extract_parse_chromanr_distance(value : String) -> Int32 raise {
  match value {
    "manhattan" | "0" => 0
    "euclidean" | "1" => 1
    _ => extract_parse_int_range("distance", value, 0, 1)
  }
}

///|
fn extract_parse_chromanr(options : String) -> VideoChromaNROptions raise {
  let mut thres = 30.0
  let mut sizew = 5
  let mut sizeh = 5
  let mut stepw = 1
  let mut steph = 1
  let mut threy = 200.0
  let mut threu = 200.0
  let mut threv = 200.0
  let mut distance = 0
  let mut thres_set = false
  let mut sizew_set = false
  let mut sizeh_set = false
  let mut stepw_set = false
  let mut steph_set = false
  let mut threy_set = false
  let mut threu_set = false
  let mut threv_set = false
  let mut distance_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !thres_set {
        "thres"
      } else if !sizew_set {
        "sizew"
      } else if !sizeh_set {
        "sizeh"
      } else if !stepw_set {
        "stepw"
      } else if !steph_set {
        "steph"
      } else if !threy_set {
        "threy"
      } else if !threu_set {
        "threu"
      } else if !threv_set {
        "threv"
      } else if !distance_set {
        "distance"
      } else {
        fail("chromanr: too many options")
      }
      match key {
        "thres" => {
          thres_set = true
          thres = extract_parse_double_range("thres", value, 1.0, 200.0)
        }
        "sizew" => {
          sizew_set = true
          sizew = extract_parse_int_range("sizew", value, 1, 100)
        }
        "sizeh" => {
          sizeh_set = true
          sizeh = extract_parse_int_range("sizeh", value, 1, 100)
        }
        "stepw" => {
          stepw_set = true
          stepw = extract_parse_int_range("stepw", value, 1, 50)
        }
        "steph" => {
          steph_set = true
          steph = extract_parse_int_range("steph", value, 1, 50)
        }
        "threy" => {
          threy_set = true
          threy = extract_parse_double_range("threy", value, 1.0, 200.0)
        }
        "threu" => {
          threu_set = true
          threu = extract_parse_double_range("threu", value, 1.0, 200.0)
        }
        "threv" => {
          threv_set = true
          threv = extract_parse_double_range("threv", value, 1.0, 200.0)
        }
        "distance" => {
          distance_set = true
          distance = extract_parse_chromanr_distance(value)
        }
        _ => fail("unsupported chromanr option \{name}")
      }
    }
  }
  { thres, sizew, sizeh, stepw, steph, threy, threu, threv, distance }
}

///|
fn extract_parse_il_mode(value : String) -> Int32 raise {
  match value {
    "none" | "0" => 0
    "interleave" | "i" | "1" => 1
    "deinterleave" | "d" | "2" => 2
    _ => extract_parse_int_range("mode", value, 0, 2)
  }
}

///|
fn extract_parse_il(options : String) -> VideoIlOptions raise {
  let mut luma_mode = 0
  let mut chroma_mode = 0
  let mut alpha_mode = 0
  let mut luma_swap = false
  let mut chroma_swap = false
  let mut alpha_swap = false
  let mut luma_mode_set = false
  let mut chroma_mode_set = false
  let mut alpha_mode_set = false
  let mut luma_swap_set = false
  let mut chroma_swap_set = false
  let mut alpha_swap_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "l" => "luma_mode"
          "c" => "chroma_mode"
          "a" => "alpha_mode"
          "ls" => "luma_swap"
          "cs" => "chroma_swap"
          "as" => "alpha_swap"
          _ => name
        }
      } else if !luma_mode_set {
        "luma_mode"
      } else if !chroma_mode_set {
        "chroma_mode"
      } else if !alpha_mode_set {
        "alpha_mode"
      } else if !luma_swap_set {
        "luma_swap"
      } else if !chroma_swap_set {
        "chroma_swap"
      } else if !alpha_swap_set {
        "alpha_swap"
      } else {
        fail("il: too many options")
      }
      match key {
        "luma_mode" => {
          luma_mode_set = true
          luma_mode = extract_parse_il_mode(value)
        }
        "chroma_mode" => {
          chroma_mode_set = true
          chroma_mode = extract_parse_il_mode(value)
        }
        "alpha_mode" => {
          alpha_mode_set = true
          alpha_mode = extract_parse_il_mode(value)
        }
        "luma_swap" => {
          luma_swap_set = true
          luma_swap = extract_parse_bool(value, "luma_swap")
        }
        "chroma_swap" => {
          chroma_swap_set = true
          chroma_swap = extract_parse_bool(value, "chroma_swap")
        }
        "alpha_swap" => {
          alpha_swap_set = true
          alpha_swap = extract_parse_bool(value, "alpha_swap")
        }
        _ => fail("unsupported il option \{name}")
      }
    }
  }
  {
    luma_mode,
    chroma_mode,
    alpha_mode,
    luma_swap,
    chroma_swap,
    alpha_swap,
  }
}
///|
fn extract_parse_shear_interp(value : String) -> Int32 raise {
  match value {
    "nearest" | "0" => 0
    "bilinear" | "1" => 1
    _ => extract_parse_int_range("interp", value, 0, 1)
  }
}

///|
fn extract_parse_shear(options : String) -> VideoShearOptions raise {
  let mut shx = 0.0
  let mut shy = 0.0
  let mut fill_color = "black"
  let mut fill_enable = true
  let mut interp = 1
  let mut shx_set = false
  let mut shy_set = false
  let mut fill_set = false
  let mut interp_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "c" => "fillcolor"
          _ => name
        }
      } else if !shx_set {
        "shx"
      } else if !shy_set {
        "shy"
      } else if !fill_set {
        "fillcolor"
      } else if !interp_set {
        "interp"
      } else {
        fail("shear: too many options")
      }
      match key {
        "shx" => {
          shx_set = true
          shx = extract_parse_double_range("shx", value, -2.0, 2.0)
        }
        "shy" => {
          shy_set = true
          shy = extract_parse_double_range("shy", value, -2.0, 2.0)
        }
        "fillcolor" => {
          fill_set = true
          if value == "none" {
            fill_enable = false
            fill_color = "none"
          } else {
            let _ = video_parse_color(value) catch {
              VideoGeometryError(message) => fail("shear: \{message}")
            }
            fill_enable = true
            fill_color = value
          }
        }
        "interp" => {
          interp_set = true
          interp = extract_parse_shear_interp(value)
        }
        _ => fail("unsupported shear option \{name}")
      }
    }
  }
  { shx, shy, fill_color, fill_enable, interp }
}

///|
fn extract_parse_maskfun(options : String) -> VideoMaskFunOptions raise {
  let mut low = 10
  let mut high = 10
  let mut planes = 15
  let mut fill = 0
  let mut sum_threshold = 10
  let mut low_set = false
  let mut high_set = false
  let mut planes_set = false
  let mut fill_set = false
  let mut sum_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !low_set {
        "low"
      } else if !high_set {
        "high"
      } else if !planes_set {
        "planes"
      } else if !fill_set {
        "fill"
      } else if !sum_set {
        "sum"
      } else {
        fail("maskfun: too many options")
      }
      match key {
        "low" => {
          low_set = true
          low = extract_parse_int_range("low", value, 0, 65535)
        }
        "high" => {
          high_set = true
          high = extract_parse_int_range("high", value, 0, 65535)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "fill" => {
          fill_set = true
          fill = extract_parse_int_range("fill", value, 0, 65535)
        }
        "sum" => {
          sum_set = true
          sum_threshold = extract_parse_int_range("sum", value, 0, 65535)
        }
        _ => fail("unsupported maskfun option \{name}")
      }
    }
  }
  { low, high, planes, fill, sum_threshold }
}

///|
fn extract_parse_epx(options : String) -> VideoEpxOptions raise {
  let mut n = 3
  let mut n_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !n_set {
        "n"
      } else {
        fail("epx: too many options")
      }
      match key {
        "n" => {
          n_set = true
          n = extract_parse_int_range("n", value, 2, 3)
        }
        _ => fail("unsupported epx option \{name}")
      }
    }
  }
  { n }
}///|
fn extract_parse_backgroundkey(
  options : String,
) -> VideoBackgroundKeyOptions raise {
  let mut threshold = 0.08
  let mut similarity = 0.1
  let mut blend = 0.0
  let mut threshold_set = false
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
      } else if !threshold_set {
        "threshold"
      } else if !similarity_set {
        "similarity"
      } else if !blend_set {
        "blend"
      } else {
        fail("backgroundkey: too many options")
      }
      match key {
        "threshold" => {
          threshold_set = true
          threshold = extract_parse_double_range("threshold", value, 0.0, 1.0)
        }
        "similarity" => {
          similarity_set = true
          similarity = extract_parse_double_range("similarity", value, 0.0, 1.0)
        }
        "blend" => {
          blend_set = true
          blend = extract_parse_double_range("blend", value, 0.0, 1.0)
        }
        _ => fail("unsupported backgroundkey option \{name}")
      }
    }
  }
  { threshold, similarity, blend }
}

///|
fn extract_parse_lagfun(options : String) -> VideoLagFunOptions raise {
  let mut decay = 0.95
  let mut planes = 15
  let mut decay_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !decay_set {
        "decay"
      } else if !planes_set {
        "planes"
      } else {
        fail("lagfun: too many options")
      }
      match key {
        "decay" => {
          decay_set = true
          decay = extract_parse_double_range("decay", value, 0.0, 1.0)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported lagfun option \{name}")
      }
    }
  }
  { decay, planes }
}

///|
fn extract_parse_neighbor(
  options : String,
  filter_name : String,
) -> VideoNeighborOptions raise {
  let allow_coordinates =
    filter_name == "erosion" || filter_name == "dilation"
  let mut coordinates = 255
  let mut threshold0 = 65535
  let mut threshold1 = 65535
  let mut threshold2 = 65535
  let mut threshold3 = 65535
  let mut coordinates_set = false
  let mut threshold0_set = false
  let mut threshold1_set = false
  let mut threshold2_set = false
  let mut threshold3_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if allow_coordinates && !coordinates_set {
        "coordinates"
      } else if !threshold0_set {
        "threshold0"
      } else if !threshold1_set {
        "threshold1"
      } else if !threshold2_set {
        "threshold2"
      } else if !threshold3_set {
        "threshold3"
      } else {
        fail("\{filter_name}: too many options")
      }
      match key {
        "coordinates" => {
          if !allow_coordinates {
            fail("unsupported \{filter_name} option coordinates")
          }
          coordinates_set = true
          coordinates = extract_parse_int_range("coordinates", value, 0, 255)
        }
        "threshold0" => {
          threshold0_set = true
          threshold0 = extract_parse_int_range("threshold0", value, 0, 65535)
        }
        "threshold1" => {
          threshold1_set = true
          threshold1 = extract_parse_int_range("threshold1", value, 0, 65535)
        }
        "threshold2" => {
          threshold2_set = true
          threshold2 = extract_parse_int_range("threshold2", value, 0, 65535)
        }
        "threshold3" => {
          threshold3_set = true
          threshold3 = extract_parse_int_range("threshold3", value, 0, 65535)
        }
        _ => fail("unsupported \{filter_name} option \{name}")
      }
    }
  }
  { coordinates, threshold0, threshold1, threshold2, threshold3 }
}///|
fn extract_parse_shufflepixels_direction(value : String) -> Int32 raise {
  match value {
    "forward" | "0" => 0
    "inverse" | "1" => 1
    _ => extract_parse_int_range("direction", value, 0, 1)
  }
}

///|
fn extract_parse_shufflepixels_mode(value : String) -> Int32 raise {
  match value {
    "horizontal" | "0" => 0
    "vertical" | "1" => 1
    "block" | "2" => 2
    _ => extract_parse_int_range("mode", value, 0, 2)
  }
}

///|
fn extract_parse_shufflepixels_seed(value : String) -> Int64 raise {
  let parsed : Int64 = @string.from_str(value) catch {
    _ => fail("shufflepixels: seed expects an integer, got \{value}")
  }
  if parsed < -1L || parsed > 4294967295L {
    fail("shufflepixels: seed must be between -1 and 4294967295, got \{value}")
  }
  parsed
}

///|
fn extract_parse_shufflepixels(options : String) -> VideoShufflePixelsOptions raise {
  let mut direction = 0
  let mut mode = 0
  let mut block_w = 10
  let mut block_h = 10
  let mut seed = -1L
  let mut direction_set = false
  let mut mode_set = false
  let mut width_set = false
  let mut height_set = false
  let mut seed_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        match name {
          "d" => "direction"
          "m" => "mode"
          "w" => "width"
          "h" => "height"
          "s" => "seed"
          _ => name
        }
      } else if !direction_set {
        "direction"
      } else if !mode_set {
        "mode"
      } else if !width_set {
        "width"
      } else if !height_set {
        "height"
      } else if !seed_set {
        "seed"
      } else {
        fail("shufflepixels: too many options")
      }
      match key {
        "direction" => {
          direction_set = true
          direction = extract_parse_shufflepixels_direction(value)
        }
        "mode" => {
          mode_set = true
          mode = extract_parse_shufflepixels_mode(value)
        }
        "width" => {
          width_set = true
          block_w = extract_parse_int_range("width", value, 1, 8000)
        }
        "height" => {
          height_set = true
          block_h = extract_parse_int_range("height", value, 1, 8000)
        }
        "seed" => {
          seed_set = true
          seed = extract_parse_shufflepixels_seed(value)
        }
        _ => fail("unsupported shufflepixels option \{name}")
      }
    }
  }
  { direction, mode, block_w, block_h, seed }
}

///|
fn extract_parse_floodfill(options : String) -> VideoFloodfillOptions raise {
  let mut x = 0
  let mut y = 0
  let mut s0 = 0
  let mut s1 = 0
  let mut s2 = 0
  let mut s3 = 0
  let mut d0 = 0
  let mut d1 = 0
  let mut d2 = 0
  let mut d3 = 0
  let mut x_set = false
  let mut y_set = false
  let mut s0_set = false
  let mut s1_set = false
  let mut s2_set = false
  let mut s3_set = false
  let mut d0_set = false
  let mut d1_set = false
  let mut d2_set = false
  let mut d3_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !x_set {
        "x"
      } else if !y_set {
        "y"
      } else if !s0_set {
        "s0"
      } else if !s1_set {
        "s1"
      } else if !s2_set {
        "s2"
      } else if !s3_set {
        "s3"
      } else if !d0_set {
        "d0"
      } else if !d1_set {
        "d1"
      } else if !d2_set {
        "d2"
      } else if !d3_set {
        "d3"
      } else {
        fail("floodfill: too many options")
      }
      match key {
        "x" => {
          x_set = true
          x = extract_parse_int_range("x", value, 0, 65535)
        }
        "y" => {
          y_set = true
          y = extract_parse_int_range("y", value, 0, 65535)
        }
        "s0" => {
          s0_set = true
          s0 = extract_parse_int_range("s0", value, -1, 65535)
        }
        "s1" => {
          s1_set = true
          s1 = extract_parse_int_range("s1", value, -1, 65535)
        }
        "s2" => {
          s2_set = true
          s2 = extract_parse_int_range("s2", value, -1, 65535)
        }
        "s3" => {
          s3_set = true
          s3 = extract_parse_int_range("s3", value, -1, 65535)
        }
        "d0" => {
          d0_set = true
          d0 = extract_parse_int_range("d0", value, 0, 65535)
        }
        "d1" => {
          d1_set = true
          d1 = extract_parse_int_range("d1", value, 0, 65535)
        }
        "d2" => {
          d2_set = true
          d2 = extract_parse_int_range("d2", value, 0, 65535)
        }
        "d3" => {
          d3_set = true
          d3 = extract_parse_int_range("d3", value, 0, 65535)
        }
        _ => fail("unsupported floodfill option \{name}")
      }
    }
  }
  { x, y, s0, s1, s2, s3, d0, d1, d2, d3 }
}

///|
fn extract_parse_deblock_filter(value : String) -> Int32 raise {
  match value {
    "weak" | "0" => 0
    "strong" | "1" => 1
    _ => extract_parse_int_range("filter", value, 0, 1)
  }
}

///|
fn extract_parse_deblock(options : String) -> VideoDeblockOptions raise {
  let mut filter = 1
  let mut block = 8
  let mut alpha = 0.098
  let mut beta = 0.05
  let mut gamma = 0.05
  let mut delta = 0.05
  let mut planes = 15
  let mut filter_set = false
  let mut block_set = false
  let mut alpha_set = false
  let mut beta_set = false
  let mut gamma_set = false
  let mut delta_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !filter_set {
        "filter"
      } else if !block_set {
        "block"
      } else if !alpha_set {
        "alpha"
      } else if !beta_set {
        "beta"
      } else if !gamma_set {
        "gamma"
      } else if !delta_set {
        "delta"
      } else if !planes_set {
        "planes"
      } else {
        fail("deblock: too many options")
      }
      match key {
        "filter" => {
          filter_set = true
          filter = extract_parse_deblock_filter(value)
        }
        "block" => {
          block_set = true
          block = extract_parse_int_range("block", value, 4, 512)
        }
        "alpha" => {
          alpha_set = true
          alpha = extract_parse_double_range("alpha", value, 0.0, 1.0)
        }
        "beta" => {
          beta_set = true
          beta = extract_parse_double_range("beta", value, 0.0, 1.0)
        }
        "gamma" => {
          gamma_set = true
          gamma = extract_parse_double_range("gamma", value, 0.0, 1.0)
        }
        "delta" => {
          delta_set = true
          delta = extract_parse_double_range("delta", value, 0.0, 1.0)
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported deblock option \{name}")
      }
    }
  }
  { filter, block, alpha, beta, gamma, delta, planes }
}
///|
fn extract_parse_tonemap_algorithm(value : String) -> Int32 raise {
  match value {
    "none" | "0" => 0
    "linear" | "1" => 1
    "gamma" | "2" => 2
    "clip" | "3" => 3
    "reinhard" | "4" => 4
    "hable" | "5" => 5
    "mobius" | "6" => 6
    _ => extract_parse_int_range("tonemap", value, 0, 6)
  }
}

///|
fn extract_parse_tonemap_param(value : String) -> Double raise {
  let parsed = @string.parse_double(value) catch {
    _ => fail("param expects a number, got \{value}")
  }
  if !parsed.is_finite() || parsed < 2.2250738585072014e-308 {
    fail("param must be positive, got \{value}")
  }
  parsed
}

///|
fn extract_parse_tonemap_nonneg(
  option : String,
  value : String,
) -> Double raise {
  let parsed = @string.parse_double(value) catch {
    _ => fail("\{option} expects a number, got \{value}")
  }
  if !parsed.is_finite() || parsed < 0.0 {
    fail("\{option} must be non-negative, got \{value}")
  }
  parsed
}

///|
fn extract_parse_tonemap(options : String) -> VideoToneMapOptions raise {
  let mut algorithm = 0
  let mut param_value : Double? = None
  let mut desat = 2.0
  let mut peak = 0.0
  let mut algorithm_set = false
  let mut param_set = false
  let mut desat_set = false
  let mut peak_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !algorithm_set {
        "tonemap"
      } else if !param_set {
        "param"
      } else if !desat_set {
        "desat"
      } else if !peak_set {
        "peak"
      } else {
        fail("tonemap: too many options")
      }
      match key {
        "tonemap" => {
          algorithm_set = true
          algorithm = extract_parse_tonemap_algorithm(value)
        }
        "param" => {
          param_set = true
          param_value = Some(extract_parse_tonemap_param(value))
        }
        "desat" => {
          desat_set = true
          desat = extract_parse_tonemap_nonneg("desat", value)
        }
        "peak" => {
          peak_set = true
          peak = extract_parse_tonemap_nonneg("peak", value)
        }
        _ => fail("unsupported tonemap option \{name}")
      }
    }
  }
  let param = match algorithm {
    2 =>
      match param_value {
        Some(value) => value
        None => Float::from_double(1.8).to_double()
      }
    4 =>
      match param_value {
        Some(value) => (1.0 - value) / value
        None => 1.0
      }
    6 =>
      match param_value {
        Some(value) => value
        None => Float::from_double(0.3).to_double()
      }
    _ =>
      match param_value {
        Some(value) => value
        None => 1.0
      }
  }
  { algorithm, param, desat, peak }
}

///|
fn extract_parse_normalize(options : String) -> VideoNormalizeOptions raise {
  let mut black_r = 0
  let mut black_g = 0
  let mut black_b = 0
  let mut white_r = 255
  let mut white_g = 255
  let mut white_b = 255
  let mut smoothing = 0
  let mut independence = 1.0
  let mut strength = 1.0
  let mut black_set = false
  let mut white_set = false
  let mut smoothing_set = false
  let mut independence_set = false
  let mut strength_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !black_set {
        "blackpt"
      } else if !white_set {
        "whitept"
      } else if !smoothing_set {
        "smoothing"
      } else if !independence_set {
        "independence"
      } else if !strength_set {
        "strength"
      } else {
        fail("normalize: too many options")
      }
      match key {
        "blackpt" => {
          black_set = true
          let (r, g, b, _a) = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("normalize: \{message}")
          }
          black_r = r
          black_g = g
          black_b = b
        }
        "whitept" => {
          white_set = true
          let (r, g, b, _a) = video_parse_color(value) catch {
            VideoGeometryError(message) => fail("normalize: \{message}")
          }
          white_r = r
          white_g = g
          white_b = b
        }
        "smoothing" => {
          smoothing_set = true
          smoothing = extract_parse_int_range(
            "smoothing",
            value,
            0,
            268435455,
          )
        }
        "independence" => {
          independence_set = true
          independence = extract_parse_double_range(
            "independence",
            value,
            0.0,
            1.0,
          )
        }
        "strength" => {
          strength_set = true
          strength = extract_parse_double_range("strength", value, 0.0, 1.0)
        }
        _ => fail("unsupported normalize option \{name}")
      }
    }
  }
  {
    blackpt_red: black_r,
    blackpt_green: black_g,
    blackpt_blue: black_b,
    whitept_red: white_r,
    whitept_green: white_g,
    whitept_blue: white_b,
    smoothing,
    independence,
    strength,
  }
}

///|
fn extract_parse_nlmeans(options : String) -> VideoNlmeansOptions raise {
  let mut sigma = 1.0
  let mut patch = 7
  let mut patch_chroma = 0
  let mut research = 15
  let mut research_chroma = 0
  let mut sigma_set = false
  let mut patch_set = false
  let mut patch_chroma_set = false
  let mut research_set = false
  let mut research_chroma_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !sigma_set {
        "s"
      } else if !patch_set {
        "p"
      } else if !patch_chroma_set {
        "pc"
      } else if !research_set {
        "r"
      } else if !research_chroma_set {
        "rc"
      } else {
        fail("nlmeans: too many options")
      }
      match key {
        "s" => {
          sigma_set = true
          sigma = extract_parse_double_range("s", value, 1.0, 30.0)
        }
        "p" => {
          patch_set = true
          patch = extract_parse_int_range("p", value, 0, 99)
        }
        "pc" => {
          patch_chroma_set = true
          patch_chroma = extract_parse_int_range("pc", value, 0, 99)
        }
        "r" => {
          research_set = true
          research = extract_parse_int_range("r", value, 0, 99)
        }
        "rc" => {
          research_chroma_set = true
          research_chroma = extract_parse_int_range("rc", value, 0, 99)
        }
        _ => fail("unsupported nlmeans option \{name}")
      }
    }
  }
  { sigma, patch, patch_chroma, research, research_chroma }
}

///|
fn extract_parse_xbr(options : String) -> VideoXbrOptions raise {
  let mut n = 3
  let mut n_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !n_set {
        "n"
      } else {
        fail("xbr: too many options")
      }
      match key {
        "n" => {
          n_set = true
          n = extract_parse_int_range("n", value, 2, 4)
        }
        _ => fail("unsupported xbr option \{name}")
      }
    }
  }
  { n }
}

///|
fn extract_parse_premultiply(
  options : String,
) -> VideoPremultiplyOptions raise {
  let mut planes = 15
  let mut inplace = false
  let mut planes_set = false
  let mut inplace_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !planes_set {
        "planes"
      } else if !inplace_set {
        "inplace"
      } else {
        fail("premultiply: too many options")
      }
      match key {
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "inplace" => {
          inplace_set = true
          inplace = extract_parse_bool(value, "inplace")
        }
        _ => fail("unsupported premultiply option \{name}")
      }
    }
  }
  { planes, inplace }
}

///|
fn extract_parse_edge_operator(
  options : String,
) -> VideoEdgeOperatorOptions raise {
  let mut planes = 15
  let mut scale = 1.0
  let mut delta = 0.0
  let mut planes_set = false
  let mut scale_set = false
  let mut delta_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !planes_set {
        "planes"
      } else if !scale_set {
        "scale"
      } else if !delta_set {
        "delta"
      } else {
        fail("edge operator: too many options")
      }
      match key {
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        "scale" => {
          scale_set = true
          scale = extract_parse_double_range("scale", value, 0.0, 65535.0)
        }
        "delta" => {
          delta_set = true
          delta = extract_parse_double_range("delta", value, -65535.0, 65535.0)
        }
        _ => fail("unsupported edge operator option \{name}")
      }
    }
  }
  { planes, scale, delta }
}
///|
fn extract_parse_hqx(options : String) -> VideoHqxOptions raise {
  let mut n = 3
  let mut n_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !n_set {
        "n"
      } else {
        fail("hqx: too many options")
      }
      match key {
        "n" => {
          n_set = true
          n = extract_parse_int_range("n", value, 2, 4)
        }
        _ => fail("unsupported hqx option \{name}")
      }
    }
  }
  { n }
}

///|
fn extract_parse_field(options : String) -> VideoFieldOptions raise {
  let mut top = true
  let mut type_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !type_set {
        "type"
      } else {
        fail("field: too many options")
      }
      match key {
        "type" => {
          type_set = true
          top = match value {
            "top" | "0" => true
            "bottom" | "1" => false
            _ => fail("field: type expects top or bottom, got \{value}")
          }
        }
        _ => fail("unsupported field option \{name}")
      }
    }
  }
  { top }
}

///|
fn extract_parse_float_prefix(text : String, option : String) -> Float raise {
  let length = text.length()
  let mut pos = 0
  while pos < length && (text[pos] == ' ' || text[pos] == '\t') {
    pos += 1
  }
  let start = pos
  if pos < length && (text[pos] == '+' || text[pos] == '-') {
    pos += 1
  }
  let mut digits = 0
  while pos < length && text[pos] >= '0' && text[pos] <= '9' {
    pos += 1
    digits += 1
  }
  if pos < length && text[pos] == '.' {
    pos += 1
    while pos < length && text[pos] >= '0' && text[pos] <= '9' {
      pos += 1
      digits += 1
    }
  }
  if digits == 0 {
    fail("Invalid syntax for \{option}.")
  }
  if pos < length && (text[pos] == 'e' || text[pos] == 'E') {
    let save = pos
    pos += 1
    if pos < length && (text[pos] == '+' || text[pos] == '-') {
      pos += 1
    }
    let mut exp_digits = 0
    while pos < length && text[pos] >= '0' && text[pos] <= '9' {
      pos += 1
      exp_digits += 1
    }
    if exp_digits == 0 {
      pos = save
    }
  }
  let prefix = text[start:pos].to_owned()
  let body = if prefix.has_prefix("+") {
    prefix[1:].to_owned()
  } else {
    prefix
  }
  let value = @string.parse_double(body) catch {
    _ => fail("Invalid syntax for \{option}.")
  }
  Float::from_double(value)
}

///|
fn extract_parse_tmix_weights(
  frames : Int32,
  weights_str : String,
  scale : Float,
) -> (Array[Float], Float, Bool) raise {
  let tokens : Array[String] = []
  let length = weights_str.length()
  let mut pos = 0
  while pos < length {
    while pos < length &&
      (weights_str[pos] == ' ' || weights_str[pos] == '|') {
      pos += 1
    }
    if pos >= length {
      break
    }
    let start = pos
    while pos < length &&
      weights_str[pos] != ' ' &&
      weights_str[pos] != '|' {
      pos += 1
    }
    tokens.push(weights_str[start:pos].to_owned())
  }
  let weights = Array::make(frames.to_int(), 0.0F)
  let mut wfactor : Float = 0.0F
  let mut fast = true
  let mut last = 0
  let mut i = 0
  let mut token_index = 0
  while i < frames && token_index < tokens.length() {
    let token = tokens[token_index]
    token_index += 1
    let value = extract_parse_float_prefix(token, "weights[\{i}]")
    weights[i] = value
    wfactor += value
    if i > 0 {
      fast = fast && value == weights[0]
    }
    last = i
    i += 1
  }
  while i < frames {
    weights[i] = weights[last]
    wfactor += weights[i]
    i += 1
  }
  if scale == 0.0F {
    wfactor = Float::from_double(1.0) / wfactor
  } else {
    if scale != Float::from_double(1.0) / wfactor {
      fast = false
    }
    wfactor = scale
  }
  (weights, wfactor, fast)
}

///|
fn extract_parse_tmix(options : String) -> VideoTmixOptions raise {
  let mut frames = 3
  let mut weights_str = "1 1 1"
  let mut scale = 0.0F
  let mut planes = 15
  let mut frames_set = false
  let mut weights_set = false
  let mut scale_set = false
  let mut planes_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !frames_set {
        "frames"
      } else if !weights_set {
        "weights"
      } else if !scale_set {
        "scale"
      } else if !planes_set {
        "planes"
      } else {
        fail("tmix: too many options")
      }
      match key {
        "frames" => {
          frames_set = true
          frames = extract_parse_int_range("frames", value, 1, 1024)
        }
        "weights" => {
          weights_set = true
          weights_str = value
        }
        "scale" => {
          scale_set = true
          scale = Float::from_double(
            extract_parse_double_range("scale", value, 0.0, 32767.0),
          )
        }
        "planes" => {
          planes_set = true
          planes = extract_parse_int_range("planes", value, 0, 15)
        }
        _ => fail("unsupported tmix option \{name}")
      }
    }
  }
  let (weights, wfactor, fast) = extract_parse_tmix_weights(
    frames, weights_str, scale,
  )
  { frames, weights, wfactor, fast, planes }
}
///|
fn extract_parse_greyedge(options : String) -> VideoGreyEdgeOptions raise {
  let mut difford = 1
  let mut minknorm = 1
  let mut sigma = 1.0
  let mut difford_set = false
  let mut minknorm_set = false
  let mut sigma_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !difford_set {
        "difford"
      } else if !minknorm_set {
        "minknorm"
      } else if !sigma_set {
        "sigma"
      } else {
        fail("greyedge: too many options")
      }
      match key {
        "difford" => {
          difford_set = true
          difford = extract_parse_int_range("difford", value, 0, 2)
        }
        "minknorm" => {
          minknorm_set = true
          minknorm = extract_parse_int_range("minknorm", value, 0, 20)
        }
        "sigma" => {
          sigma_set = true
          sigma = extract_parse_double_range("sigma", value, 0.0, 1024.0)
        }
        _ => fail("unsupported greyedge option \{name}")
      }
    }
  }
  { difford, minknorm, sigma }
}
///|
fn extract_parse_dctdnoiz(options : String) -> VideoDctDnoizOptions raise {
  let mut sigma = 0.0F
  let mut overlap = -1
  let mut expr : String? = None
  let mut n = 3
  let mut sigma_set = false
  let mut overlap_set = false
  let mut expr_set = false
  let mut n_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !sigma_set {
        "sigma"
      } else if !overlap_set {
        "overlap"
      } else if !expr_set {
        "expr"
      } else if !n_set {
        "n"
      } else {
        fail("dctdnoiz: too many options")
      }
      match key {
        "sigma" | "s" => {
          sigma_set = true
          sigma = Float::from_double(
            extract_parse_double_range("sigma", value, 0.0, 999.0),
          )
        }
        "overlap" => {
          overlap_set = true
          overlap = extract_parse_int_range("overlap", value, -1, 15)
        }
        "expr" | "e" => {
          expr_set = true
          expr = Some(value)
        }
        "n" => {
          n_set = true
          n = extract_parse_int_range("n", value, 3, 4)
        }
        _ => fail("unsupported dctdnoiz option \{name}")
      }
    }
  }
  { sigma, overlap, expr, n }
}
///|
fn extract_parse_pseudocolor_preset(value : String) -> Int32 raise {
  match value {
    "none" | "-1" => -1
    "magma" | "0" => 0
    "inferno" | "1" => 1
    "plasma" | "2" => 2
    "viridis" | "3" => 3
    "turbo" | "4" => 4
    "cividis" | "5" => 5
    "range1" | "6" => 6
    "range2" | "7" => 7
    "shadows" | "8" => 8
    "highlights" | "9" => 9
    "solar" | "10" => 10
    "nominal" | "11" => 11
    "preferred" | "12" => 12
    "total" | "13" => 13
    "spectral" | "14" => 14
    "cool" | "15" => 15
    "heat" | "16" => 16
    "fiery" | "17" => 17
    "blues" | "18" => 18
    "green" | "19" => 19
    "helix" | "20" => 20
    _ => extract_parse_int_range("preset", value, -1, 20)
  }
}

///|
fn extract_parse_pseudocolor(
  options : String,
) -> VideoPseudoColorOptions raise {
  let mut c0 = "val"
  let mut c1 = "val"
  let mut c2 = "val"
  let mut c3 = "val"
  let mut index = 0
  let mut preset = -1
  let mut opacity = 1.0F
  let mut c0_set = false
  let mut c1_set = false
  let mut c2_set = false
  let mut c3_set = false
  let mut index_set = false
  let mut preset_set = false
  let mut opacity_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !c0_set {
        "c0"
      } else if !c1_set {
        "c1"
      } else if !c2_set {
        "c2"
      } else if !c3_set {
        "c3"
      } else if !index_set {
        "index"
      } else if !preset_set {
        "preset"
      } else if !opacity_set {
        "opacity"
      } else {
        fail("pseudocolor: too many options")
      }
      match key {
        "c0" => {
          c0_set = true
          c0 = value
        }
        "c1" => {
          c1_set = true
          c1 = value
        }
        "c2" => {
          c2_set = true
          c2 = value
        }
        "c3" => {
          c3_set = true
          c3 = value
        }
        "index" | "i" => {
          index_set = true
          index = extract_parse_int_range("index", value, 0, 3)
        }
        "preset" | "p" => {
          preset_set = true
          preset = extract_parse_pseudocolor_preset(value)
        }
        "opacity" => {
          opacity_set = true
          opacity = Float::from_double(
            extract_parse_double_range("opacity", value, 0.0, 1.0),
          )
        }
        _ => fail("unsupported pseudocolor option \{name}")
      }
    }
  }
  { c0, c1, c2, c3, index, preset, opacity }
}

///|
fn extract_parse_fftfilt(options : String) -> VideoFftFiltOptions raise {
  let mut dc_y = 0
  let mut dc_u = 0
  let mut dc_v = 0
  let weight_y_default = "1"
  let mut weight_y = weight_y_default
  let mut weight_u : String? = None
  let mut weight_v : String? = None
  let mut eval_frame = false
  let mut dc_y_set = false
  let mut dc_u_set = false
  let mut dc_v_set = false
  let mut weight_y_set = false
  let mut weight_u_set = false
  let mut weight_v_set = false
  let mut eval_set = false
  if options != "" {
    for segment in options.split(":") {
      if segment == "" {
        continue
      }
      let (name, value) = extract_option_pair(segment.to_owned())
      let key = if name != "" {
        name
      } else if !dc_y_set {
        "dc_Y"
      } else if !dc_u_set {
        "dc_U"
      } else if !dc_v_set {
        "dc_V"
      } else if !weight_y_set {
        "weight_Y"
      } else if !weight_u_set {
        "weight_U"
      } else if !weight_v_set {
        "weight_V"
      } else if !eval_set {
        "eval"
      } else {
        fail("fftfilt: too many options")
      }
      match key {
        "dc_Y" => {
          dc_y_set = true
          dc_y = extract_parse_int_range("dc_Y", value, 0, 1000)
        }
        "dc_U" => {
          dc_u_set = true
          dc_u = extract_parse_int_range("dc_U", value, 0, 1000)
        }
        "dc_V" => {
          dc_v_set = true
          dc_v = extract_parse_int_range("dc_V", value, 0, 1000)
        }
        "weight_Y" => {
          weight_y_set = true
          weight_y = value
        }
        "weight_U" => {
          weight_u_set = true
          weight_u = Some(value)
        }
        "weight_V" => {
          weight_v_set = true
          weight_v = Some(value)
        }
        "eval" => {
          eval_set = true
          eval_frame = match value {
            "init" => false
            "frame" => true
            _ => extract_parse_int_range("eval", value, 0, 1) != 0
          }
        }
        _ => fail("unsupported fftfilt option \{name}")
      }
    }
  }
  let mut final_u = dc_u
  let mut final_v = dc_v
  if final_u == 0 && final_v == 0 {
    final_u = dc_y
    final_v = dc_y
  } else {
    if final_u == 0 {
      final_u = final_v
    }
    if final_v == 0 {
      final_v = final_u
    }
  }
  let mut final_wu = weight_u
  let mut final_wv = weight_v
  if final_wu is None && final_wv is None {
    final_wu = Some(weight_y)
    final_wv = Some(weight_y)
  } else {
    if final_wu is None {
      final_wu = final_wv
    }
    if final_wv is None {
      final_wv = final_wu
    }
  }
  let weight_u_final = match final_wu {
    Some(value) => value
    None => weight_y_default
  }
  let weight_v_final = match final_wv {
    Some(value) => value
    None => weight_y_default
  }
  {
    dc_y,
    dc_u: final_u,
    dc_v: final_v,
    weight_y,
    weight_u: weight_u_final,
    weight_v: weight_v_final,
    eval_frame,
  }
}
