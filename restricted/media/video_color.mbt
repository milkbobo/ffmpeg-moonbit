// Color parsing from FFmpeg libavutil/parseutils.c (av_parse_color and
// color_table) at N-78313. Licensed under LGPL-2.1-or-later.
// Upstream libavutil/parseutils.c carries no copyright line (LGPL-2.1-or-later only).
// See COPYING.LGPLv2.1. Distributed WITHOUT ANY WARRANTY, including the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// FFmpeg's X11 color name table, lower-cased for case-insensitive lookup.
let video_color_table : Array[(String, Int32, Int32, Int32)] = [
  ("aliceblue", 240, 248, 255),
  ("antiquewhite", 250, 235, 215),
  ("aqua", 0, 255, 255),
  ("aquamarine", 127, 255, 212),
  ("azure", 240, 255, 255),
  ("beige", 245, 245, 220),
  ("bisque", 255, 228, 196),
  ("black", 0, 0, 0),
  ("blanchedalmond", 255, 235, 205),
  ("blue", 0, 0, 255),
  ("blueviolet", 138, 43, 226),
  ("brown", 165, 42, 42),
  ("burlywood", 222, 184, 135),
  ("cadetblue", 95, 158, 160),
  ("chartreuse", 127, 255, 0),
  ("chocolate", 210, 105, 30),
  ("coral", 255, 127, 80),
  ("cornflowerblue", 100, 149, 237),
  ("cornsilk", 255, 248, 220),
  ("crimson", 220, 20, 60),
  ("cyan", 0, 255, 255),
  ("darkblue", 0, 0, 139),
  ("darkcyan", 0, 139, 139),
  ("darkgoldenrod", 184, 134, 11),
  ("darkgray", 169, 169, 169),
  ("darkgreen", 0, 100, 0),
  ("darkkhaki", 189, 183, 107),
  ("darkmagenta", 139, 0, 139),
  ("darkolivegreen", 85, 107, 47),
  ("darkorange", 255, 140, 0),
  ("darkorchid", 153, 50, 204),
  ("darkred", 139, 0, 0),
  ("darksalmon", 233, 150, 122),
  ("darkseagreen", 143, 188, 143),
  ("darkslateblue", 72, 61, 139),
  ("darkslategray", 47, 79, 79),
  ("darkturquoise", 0, 206, 209),
  ("darkviolet", 148, 0, 211),
  ("deeppink", 255, 20, 147),
  ("deepskyblue", 0, 191, 255),
  ("dimgray", 105, 105, 105),
  ("dodgerblue", 30, 144, 255),
  ("firebrick", 178, 34, 34),
  ("floralwhite", 255, 250, 240),
  ("forestgreen", 34, 139, 34),
  ("fuchsia", 255, 0, 255),
  ("gainsboro", 220, 220, 220),
  ("ghostwhite", 248, 248, 255),
  ("gold", 255, 215, 0),
  ("goldenrod", 218, 165, 32),
  ("gray", 128, 128, 128),
  ("green", 0, 128, 0),
  ("greenyellow", 173, 255, 47),
  ("honeydew", 240, 255, 240),
  ("hotpink", 255, 105, 180),
  ("indianred", 205, 92, 92),
  ("indigo", 75, 0, 130),
  ("ivory", 255, 255, 240),
  ("khaki", 240, 230, 140),
  ("lavender", 230, 230, 250),
  ("lavenderblush", 255, 240, 245),
  ("lawngreen", 124, 252, 0),
  ("lemonchiffon", 255, 250, 205),
  ("lightblue", 173, 216, 230),
  ("lightcoral", 240, 128, 128),
  ("lightcyan", 224, 255, 255),
  ("lightgoldenrodyellow", 250, 250, 210),
  ("lightgreen", 144, 238, 144),
  ("lightgrey", 211, 211, 211),
  ("lightpink", 255, 182, 193),
  ("lightsalmon", 255, 160, 122),
  ("lightseagreen", 32, 178, 170),
  ("lightskyblue", 135, 206, 250),
  ("lightslategray", 119, 136, 153),
  ("lightsteelblue", 176, 196, 222),
  ("lightyellow", 255, 255, 224),
  ("lime", 0, 255, 0),
  ("limegreen", 50, 205, 50),
  ("linen", 250, 240, 230),
  ("magenta", 255, 0, 255),
  ("maroon", 128, 0, 0),
  ("mediumaquamarine", 102, 205, 170),
  ("mediumblue", 0, 0, 205),
  ("mediumorchid", 186, 85, 211),
  ("mediumpurple", 147, 112, 216),
  ("mediumseagreen", 60, 179, 113),
  ("mediumslateblue", 123, 104, 238),
  ("mediumspringgreen", 0, 250, 154),
  ("mediumturquoise", 72, 209, 204),
  ("mediumvioletred", 199, 21, 133),
  ("midnightblue", 25, 25, 112),
  ("mintcream", 245, 255, 250),
  ("mistyrose", 255, 228, 225),
  ("moccasin", 255, 228, 181),
  ("navajowhite", 255, 222, 173),
  ("navy", 0, 0, 128),
  ("oldlace", 253, 245, 230),
  ("olive", 128, 128, 0),
  ("olivedrab", 107, 142, 35),
  ("orange", 255, 165, 0),
  ("orangered", 255, 69, 0),
  ("orchid", 218, 112, 214),
  ("palegoldenrod", 238, 232, 170),
  ("palegreen", 152, 251, 152),
  ("paleturquoise", 175, 238, 238),
  ("palevioletred", 216, 112, 147),
  ("papayawhip", 255, 239, 213),
  ("peachpuff", 255, 218, 185),
  ("peru", 205, 133, 63),
  ("pink", 255, 192, 203),
  ("plum", 221, 160, 221),
  ("powderblue", 176, 224, 230),
  ("purple", 128, 0, 128),
  ("red", 255, 0, 0),
  ("rosybrown", 188, 143, 143),
  ("royalblue", 65, 105, 225),
  ("saddlebrown", 139, 69, 19),
  ("salmon", 250, 128, 114),
  ("sandybrown", 244, 164, 96),
  ("seagreen", 46, 139, 87),
  ("seashell", 255, 245, 238),
  ("sienna", 160, 82, 45),
  ("silver", 192, 192, 192),
  ("skyblue", 135, 206, 235),
  ("slateblue", 106, 90, 205),
  ("slategray", 112, 128, 144),
  ("snow", 255, 250, 250),
  ("springgreen", 0, 255, 127),
  ("steelblue", 70, 130, 180),
  ("tan", 210, 180, 140),
  ("teal", 0, 128, 128),
  ("thistle", 216, 191, 216),
  ("tomato", 255, 99, 71),
  ("turquoise", 64, 224, 208),
  ("violet", 238, 130, 238),
  ("wheat", 245, 222, 179),
  ("white", 255, 255, 255),
  ("whitesmoke", 245, 245, 245),
  ("yellow", 255, 255, 0),
  ("yellowgreen", 154, 205, 50),
]

///|
fn video_color_lower_ascii(text : String) -> String {
  let out : Array[Char] = []
  for char in text {
    let value = char.to_int()
    if value >= 65 && value <= 90 {
      out.push(Char::from_int(value + 32))
    } else {
      out.push(char)
    }
  }
  String::from_array(out)
}

///|
fn video_color_hex_digit(char : Char) -> Int32 {
  let value = char.to_int()
  if value >= 48 && value <= 57 {
    value - 48
  } else if value >= 65 && value <= 70 {
    value - 55
  } else if value >= 97 && value <= 102 {
    value - 87
  } else {
    -1
  }
}

///|
fn video_color_all_hex(text : String) -> Bool {
  for char in text {
    if video_color_hex_digit(char) < 0 {
      return false
    }
  }
  true
}

///|
/// Parse a `#RRGGBB[AA]`, `0xRRGGBB[AA]`, X11 name or `@alpha` suffix.
/// Returns `(red, green, blue, alpha)`. The random color names are rejected
/// because the restricted filter interface is deterministic.
fn video_parse_color(text : String) -> (Int32, Int32, Int32, Int32) raise VideoGeometryError {
  let hex_offset = if text.length() > 0 && text[0] == '#' {
    1
  } else if text.length() >= 2 && text[0] == '0' && text[1] == 'x' {
    2
  } else {
    0
  }
  let body = text[hex_offset:].to_owned()
  let (base, alpha_text) = match body.find("@") {
    Some(at) => (body[:at].to_owned(), Some(body[at + 1:].to_owned()))
    None => (body, None)
  }
  let lower = video_color_lower_ascii(base)
  let mut red = 0
  let mut green = 0
  let mut blue = 0
  let mut alpha = 255
  if lower == "random" || lower == "bikeshed" {
    raise VideoGeometryError(
      "random color names are not supported in the restricted package",
    )
  }
  if lower == "" && hex_offset == 0 {
    raise VideoGeometryError("Invalid color string ''")
  }
  if hex_offset != 0 || video_color_all_hex(base) {
    if base.length() != 6 && base.length() != 8 {
      raise VideoGeometryError(
        "Invalid 0xRRGGBB[AA] color string: '\{base}'",
      )
    }
    let mut value : UInt64 = 0UL
    for char in base {
      let digit = video_color_hex_digit(char)
      if digit < 0 {
        raise VideoGeometryError(
          "Invalid 0xRRGGBB[AA] color string: '\{base}'",
        )
      }
      value = (value << 4) | digit.to_uint64()
    }
    if base.length() == 8 {
      alpha = (value & 0xFFUL).to_int()
      value = value >> 8
    }
    red = ((value >> 16) & 0xFFUL).to_int()
    green = ((value >> 8) & 0xFFUL).to_int()
    blue = (value & 0xFFUL).to_int()
  } else {
    let mut found = false
    for entry in video_color_table {
      let (name, r, g, b) = entry
      if name == lower {
        red = r
        green = g
        blue = b
        found = true
        break
      }
    }
    if !found {
      raise VideoGeometryError("Cannot find color '\{base}'")
    }
  }
  match alpha_text {
    None => ()
    Some(spec) => {
      if spec.has_prefix("0x") {
        let digits = spec[2:].to_owned()
        if digits == "" || !video_color_all_hex(digits) {
          raise VideoGeometryError(
            "Invalid alpha value specifier '\{spec}' in '\{text}'",
          )
        }
        let mut value : UInt64 = 0UL
        for char in digits {
          let digit = video_color_hex_digit(char)
          if digit < 0 {
            raise VideoGeometryError(
              "Invalid alpha value specifier '\{spec}' in '\{text}'",
            )
          }
          value = (value << 4) | digit.to_uint64()
          if value > 255UL {
            raise VideoGeometryError(
              "Invalid alpha value specifier '\{spec}' in '\{text}'",
            )
          }
        }
        alpha = value.to_int()
      } else {
        let norm = @string.parse_double(spec) catch {
          _ =>
            raise VideoGeometryError(
              "Invalid alpha value specifier '\{spec}' in '\{text}'",
            )
        }
        if !norm.is_finite() || norm < 0.0 || norm > 1.0 {
          raise VideoGeometryError(
            "Invalid alpha value specifier '\{spec}' in '\{text}'",
          )
        }
        alpha = video_pixel_trunc(255.0 * norm)
      }
    }
  }
  (red, green, blue, alpha)
}
