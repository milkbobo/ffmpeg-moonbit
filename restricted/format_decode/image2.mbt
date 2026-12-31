// Moved to the restricted format_decode package on 2026-12-08.
///|
/// The image2 formats: file name patterns (`img%03d.png`), the codec guessed
/// from a file extension, and the `image2pipe` demuxer, which cuts a stream of
/// concatenated PNG or JPEG images into one packet per picture.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2000, 2001, 2002 Fabrice Bellard
/// Copyright (c) 2004 Michael Niedermayer

///|
let img2_tags : Array[(String, String)] = [
  ("mjpeg", "jpeg"),
  ("mjpeg", "jpg"),
  ("mjpeg", "jps"),
  ("mjpeg", "mpo"),
  ("ljpeg", "ljpg"),
  ("jpegls", "jls"),
  ("png", "png"),
  ("png", "pns"),
  ("png", "mng"),
  ("ppm", "ppm"),
  ("ppm", "pnm"),
  ("pgm", "pgm"),
  ("pgmyuv", "pgmyuv"),
  ("pbm", "pbm"),
  ("pam", "pam"),
  ("pfm", "pfm"),
  ("phm", "phm"),
  ("cri", "cri"),
  ("alias_pix", "pix"),
  ("dds", "dds"),
  ("mpeg1video", "mpg1-img"),
  ("mpeg2video", "mpg2-img"),
  ("mpeg4", "mpg4-img"),
  ("rawvideo", "y"),
  ("rawvideo", "raw"),
  ("bmp", "bmp"),
  ("targa", "tga"),
  ("tiff", "tiff"),
  ("tiff", "tif"),
  ("tiff", "dng"),
  ("sgi", "sgi"),
  ("ptx", "ptx"),
  ("photocd", "pcd"),
  ("pcx", "pcx"),
  ("qdraw", "pic"),
  ("qdraw", "pct"),
  ("qdraw", "pict"),
  ("sunrast", "sun"),
  ("sunrast", "ras"),
  ("sunrast", "rs"),
  ("sunrast", "im1"),
  ("sunrast", "im8"),
  ("sunrast", "im24"),
  ("sunrast", "im32"),
  ("sunrast", "sunras"),
  ("svg", "svg"),
  ("svg", "svgz"),
  ("jpeg2000", "j2c"),
  ("jpeg2000", "jp2"),
  ("jpeg2000", "jpc"),
  ("jpeg2000", "j2k"),
  ("dpx", "dpx"),
  ("exr", "exr"),
  ("pictor", "pic"),
  ("v210x", "yuv10"),
  ("webp", "webp"),
  ("xbm", "xbm"),
  ("xpm", "xpm"),
  ("xface", "xface"),
  ("xwd", "xwd"),
  ("gem", "img"),
  ("gem", "ximg"),
  ("gem", "timg"),
  ("vbn", "vbn"),
  ("jpegxl", "jxl"),
  ("jpegxs", "jxs"),
  ("qoi", "qoi"),
  ("radiance_hdr", "hdr"),
  ("wbmp", "wbmp"),
]

///|
fn img2_lower(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    out.write_char((c.to_int() | 32).unsafe_to_char())
  }
  out.to_string()
}

///|
/// `ff_guess_image2_codec`: the image codec named by a file extension, or `""`.
pub fn av_guess_image2_codec(filename : String) -> String {
  let chars = filename.to_array()
  let mut dot = -1
  for i, c in chars {
    if c == '.' {
      dot = i
    }
  }
  if dot < 0 || dot + 1 >= chars.length() {
    return ""
  }
  let name = StringBuilder()
  for c in chars[dot + 1:] {
    name.write_char(c)
  }
  let ext = img2_lower(name.to_string())
  for tag in img2_tags {
    if tag.1 == ext {
      return tag.0
    }
  }
  ""
}

///|
/// (width, next position, terminating character) of the `%0N` pattern part
/// starting at `from`; `%` may be followed by more than one width, as in
/// `%03%02d`.
fn img2_read_width(
  chars : Array[Char],
  from : Int,
) -> Result[(Int, Int, Char), String] {
  let n = chars.length()
  let mut from = from
  let mut m = '0'
  let mut nd = 0
  let mut i = from
  // a digit after the width starts another width part, read on
  while m >= '0' && m <= '9' {
    nd = 0
    i = from
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      nd = nd * 10 + (chars[i].to_int() - 48)
      i = i + 1
    }
    if i >= n {
      return Err("EINVAL: invalid pattern")
    }
    m = chars[i]
    from = i + 1
  }
  Ok((nd, i + 1, m))
}

///|
/// `ff_bprint_get_frame_filename`: fill the `%d` / `%0Nd` patterns of an image
/// sequence name with `number`. `%%` gives a percent sign. Every pattern is
/// replaced when `multiple` is set, only the first one otherwise, and a name
/// without any pattern is an error.
pub fn av_get_frame_filename(
  path : String,
  number : Int64,
  multiple~ : Bool = true,
) -> Result[String, String] {
  let out = StringBuilder()
  let mut found = false
  let chars = path.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    let c = chars[i]
    i = i + 1
    if c != '%' {
      out.write_char(c)
      continue
    }
    let (nd, next, m) = match img2_read_width(chars, i) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    i = next
    if m == '%' {
      out.write_char('%')
    } else if m == 'd' {
      if !multiple && found {
        return Err("EINVAL: invalid pattern")
      }
      // `%0*lld`: the width counts the minus sign, as in "-005"
      let negative = number < 0
      let digits = (if negative { -number } else { number }).to_string()
      let pad = if nd > digits.length() { nd - digits.length() } else { 0 }
      if negative {
        out.write_char('-')
      }
      for _k in 0..<pad {
        out.write_char('0')
      }
      out.write_string(digits)
      found = true
    } else {
      return Err("EINVAL: invalid pattern")
    }
  }
  if !found {
    return Err("EINVAL: invalid pattern")
  }
  Ok(out.to_string())
}

///|
/// `av_filename_number_test`: the name holds exactly one `%d` pattern.
pub fn av_filename_number_test(filename : String) -> Bool {
  match av_get_frame_filename(filename, 1, multiple=false) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
const PNG_SIG : Bytes = b"\x89PNG\r\n\x1a\n"

///|
/// The PNG images of a stream, as `png_parse` cuts them: from the signature
/// up to the end of the `IEND` chunk. An unfinished image at the end is left
/// out.
fn img2_split_png(data : Bytes) -> Array[Bytes] {
  let frames : Array[Bytes] = []
  let n = data.length()
  let mut start = -1
  let mut pos = 0
  while pos < n {
    if start < 0 {
      // look for the signature
      if pos + 8 <= n && data[pos:pos + 8].to_owned() == PNG_SIG {
        start = pos
        pos = pos + 8
      } else {
        pos = pos + 1
      }
      continue
    }
    if pos + 8 > n {
      break
    }
    let length = pb_be32(data, pos).reinterpret_as_int()
    if length < 0 {
      break
    }
    let end = pos + 12 + length
    if end > n {
      break
    }
    if data[pos + 4] == b'I' &&
      data[pos + 5] == b'E' &&
      data[pos + 6] == b'N' &&
      data[pos + 7] == b'D' {
      frames.push(data[start:end].to_owned())
      start = -1
    }
    pos = end
  }
  frames
}

///|
/// The JPEG images of a stream, as `find_frame_end` of the MJPEG parser cuts
/// them: a picture starts at an SOI followed by a marker from `C0` up, and
/// ends where the next one starts.
fn img2_split_jpeg(data : Bytes) -> Array[Bytes] {
  let starts : Array[Int] = []
  let n = data.length()
  // bytes left of the segment being skipped, and the last four bytes seen
  let mut size = 0
  let mut state = 0
  let mut i = 0
  while i < n {
    state = ((state << 8) | data[i].to_int()) & 0xFFFFFFFF
    i = i + 1
    if state >= 0xFFC00000 && state <= 0xFFFEFFFF {
      if state >= 0xFFD8FFC0 && state <= 0xFFD8FFFF {
        starts.push(i - 4)
      } else if state < 0xFFD00000 || state > 0xFFD9FFFF {
        size = (state & 0xFFFF) - 1
      }
    }
    if size > 0 {
      let skip = if size < n - i { size } else { n - i }
      i = i + skip
      size = size - skip
      state = 0
    }
  }
  let frames : Array[Bytes] = []
  for k, s in starts {
    let e = if k + 1 < starts.length() { starts[k + 1] } else { n }
    frames.push(data[s:e].to_owned())
  }
  frames
}

///|
fn img2_split_dpx(data : Bytes) -> Result[Array[Bytes], String] {
  let frames = []
  let mut at = 0
  while at < data.length() {
    let remaining = data.length() - at
    if remaining < 20 {
      return Err("Truncated DPX sequence header")
    }
    let size = if data[at:at + 4] == b"SDPX" {
      pb_be32(data, at + 16)
    } else if data[at:at + 4] == b"XPDS" {
      pb_le32(data, at + 16)
    } else {
      return Err("Invalid DPX sequence magic")
    }
    if size <= 1634 || size > remaining.reinterpret_as_uint() {
      return Err("Invalid DPX sequence frame size")
    }
    let end = at + size.reinterpret_as_int()
    frames.push(data[at:end].to_owned())
    at = end
  }
  Ok(frames)
}

///|
/// The `image2pipe` demuxer: one entry per image of a stream of concatenated
/// pictures. DPX frames are delimited by the file size in each header.
pub fn av_image2_split(data : Bytes, codec : String) -> Result[Array[Bytes], String] {
  if codec == "png" {
    Ok(img2_split_png(data))
  } else if codec == "mjpeg" {
    Ok(img2_split_jpeg(data))
  } else if codec == "dpx" {
    img2_split_dpx(data)
  } else {
    Err("EINVAL: image2pipe needs the png, mjpeg or dpx codec")
  }
}

///|
/// The codec of one image file, or `""` if the format is unrecognized.
pub fn av_image2_sniff(image : Bytes) -> String {
  if image.length() >= 8 && image[0:8].to_owned() == PNG_SIG {
    "png"
  } else if image.length() >= 4 &&
    image[0] == b'\xff' &&
    image[1] == b'\xd8' &&
    image[2] == b'\xff' &&
    image[3].to_int() >= 0xC0 {
    "mjpeg"
  } else if av_dpx_probe(image) != 0 {
    "dpx"
  } else if av_jpeg2000_probe(image) != 0 {
    "jpeg2000"
  } else {
    ""
  }
}

///|
/// Detect a JP2 signature box or the SOC and SIZ markers of a raw codestream.
/// Based on `j2k_probe` in FFmpeg's `libavformat/img2dec.c`
/// (Copyright (c) 2000, 2001, 2002 Fabrice Bellard and 2004 Michael Niedermayer).
pub fn av_jpeg2000_probe(data : Bytes) -> Int {
  if (data.length() >= 8 && data[:8] == b"\x00\x00\x00\x0cjP  ") ||
    (data.length() >= 4 && data[:4] == b"\xff\x4f\xff\x51") {
    probe_score_extension + 1
  } else {
    0
  }
}

///|
/// The picture size in the SOF marker of a JPEG image, (0, 0) when there is
/// none before the scan.
pub fn img2_jpeg_size(image : Bytes) -> (Int32, Int32) {
  let n = image.length()
  let mut pos = 2
  while pos + 4 <= n {
    if image[pos] != 0xff {
      return (0, 0)
    }
    let marker = image[pos + 1].to_int()
    // SOI and RSTn carry no length
    if marker == 0xD8 || (marker >= 0xD0 && marker <= 0xD7) {
      pos = pos + 2
      continue
    }
    // C4 (DHT), C8 (JPG) and CC (DAC) are not SOF markers
    if (marker & 0xF0) == 0xC0 &&
      marker != 0xC4 &&
      marker != 0xC8 &&
      marker != 0xCC {
      if pos + 9 > n {
        return (0, 0)
      }
      let height : Int32 =
        (image[pos + 5].to_int() << 8) | image[pos + 6].to_int()
      let width : Int32 =
        (image[pos + 7].to_int() << 8) | image[pos + 8].to_int()
      return (width, height)
    }
    let length = (image[pos + 2].to_int() << 8) | image[pos + 3].to_int()
    pos = pos + 2 + length
  }
  (0, 0)
}

///|
/// `bmp_probe`: a `BM` file whose information header size is plausible. A
/// zero file size field (written by some tools) makes it more likely.
pub fn av_bmp_probe(data : Bytes) -> Int32 {
  if data.length() >= 18 && data[0] == b'B' && data[1] == b'M' {
    let ihsize = ivf_rl32(data, 14)
    if ihsize >= 12 && ihsize <= 255 {
      if ivf_rl32(data, 6) == 0 {
        return probe_score_extension + 1
      }
      return probe_score_extension / 4
    }
  }
  0
}

///|
/// `pnm_probe` of the PBM, PGM, PPM and PAM pipe demuxers: a `P1` to `P7`
/// magic whose line ends after `\r`s and is followed by a comment or a digit.
pub fn av_pnm_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    data[0] == b'P' &&
    data[1] >= b'1' &&
    data[1] <= b'7' {
    let mut at = 2
    while at < data.length() && data[at] == b'\r' {
      at = at + 1
    }
    if at + 1 < data.length() &&
      data[at] == b'\n' &&
      (data[at + 1] == b'#' ||
      (data[at + 1] >= b'0' && data[at + 1] <= b'9')) {
      return probe_score_extension + 2
    }
  }
  0
}

///|

///|
/// `pfm_probe` of the PFM pipe demuxer (`PF`/`Pf`, matching `img2dec.c`).
pub fn av_pfm_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    data[0] == b'P' &&
    (data[1] == b'F' || data[1] == b'f') {
    let mut at = 2
    while at < data.length() && data[at] == b'\r' {
      at = at + 1
    }
    if at + 1 < data.length() &&
      data[at] == b'\n' &&
      (data[at + 1] == b'#' ||
      (data[at + 1] >= b'0' && data[at + 1] <= b'9')) {
      return probe_score_extension + 2
    }
  }
  0
}

///|
/// `phm_probe` of the PHM pipe demuxer (`PH`/`Ph`, matching `img2dec.c`).
pub fn av_phm_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    data[0] == b'P' &&
    (data[1] == b'H' || data[1] == b'h') {
    let mut at = 2
    while at < data.length() && data[at] == b'\r' {
      at = at + 1
    }
    if at + 1 < data.length() &&
      data[at] == b'\n' &&
      (data[at + 1] == b'#' ||
      (data[at + 1] >= b'0' && data[at + 1] <= b'9')) {
      return probe_score_extension + 2
    }
  }
  0
}

///|
/// `tiff_probe` of the TIFF pipe demuxer: the `II`/`MM` magic with the
/// version 42 next to it.
pub fn av_tiff_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    ((data[0] == b'I' && data[1] == b'I' && data[2] == 0x2A && data[3] == 0) ||
      (data[0] == b'M' && data[1] == b'M' && data[2] == 0 && data[3] == 0x2A)) {
    return probe_score_extension + 1
  }
  0
}

///|
/// `qoi_probe` of the QOI pipe demuxer: the `qoif` magic with a size, a
/// channel count of three or four and a known colorspace.
pub fn av_qoi_probe(data : Bytes) -> Int32 {
  if data.length() >= 14 &&
    data[0] == b'q' &&
    data[1] == b'o' &&
    data[2] == b'i' &&
    data[3] == b'f' &&
    pb_be32(data, 4) != 0 &&
    pb_be32(data, 8) != 0 &&
    (data[12] == 3 || data[12] == 4) &&
    data[13] <= 1 {
    return probe_score_max - 1
  }
  0
}

///|
/// `hdr_probe` of the Radiance HDR pipe demuxer: the `#?RADIANCE` or `#?RGBE`
/// magic line.
pub fn av_hdr_probe(data : Bytes) -> Int32 {
  let radiance = data.length() >= 11 &&
    data[0] == b'#' &&
    data[1] == b'?' &&
    data[2] == b'R' &&
    data[3] == b'A' &&
    data[4] == b'D' &&
    data[5] == b'I' &&
    data[6] == b'A' &&
    data[7] == b'N' &&
    data[8] == b'C' &&
    data[9] == b'E' &&
    data[10] == b'\n'
  let rgbe = data.length() >= 7 &&
    data[0] == b'#' &&
    data[1] == b'?' &&
    data[2] == b'R' &&
    data[3] == b'G' &&
    data[4] == b'B' &&
    data[5] == b'E' &&
    data[6] == b'\n'
  if radiance || rgbe {
    return probe_score_max
  }
  0
}

///|
/// `jpegls_probe` of the `jpegls_pipe` demuxer: SOI followed directly by
/// SOF55.
pub fn av_jpegls_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    data[0] == b'\xff' &&
    data[1] == b'\xd8' &&
    data[2] == b'\xff' &&
    data[3] == b'\xf7' {
    return probe_score_extension + 1
  }
  0
}

///|
/// `sgi_probe` of the `sgi_pipe` demuxer: the magic, then a storage (0 or
/// 1), one to three bytes per channel and a dimension of 1 to 7. The other
/// header fields are not looked at.
pub fn av_sgi_probe(data : Bytes) -> Int32 {
  if data.length() >= 6 &&
    data[0] == b'\x01' &&
    data[1] == b'\xda' &&
    (data[2].to_int() & 0xFE) == 0 &&
    (data[3].to_int() & 0xFC) == 0 &&
    data[3] != b'\x00' &&
    (((data[4].to_int() << 8) | data[5].to_int()) & 0xF8) == 0 &&
    (data[4] != b'\x00' || data[5] != b'\x00') {
    return probe_score_extension + 1
  }
  0
}

///|
/// `sunrast_probe` of the `sunrast_pipe` demuxer: the magic.
pub fn av_sunrast_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    data[0] == b'\x59' &&
    data[1] == b'\xa6' &&
    data[2] == b'\x6a' &&
    data[3] == b'\x95' {
    return probe_score_extension + 1
  }
  0
}

///|
/// Probe the FFmpeg `dds_pipe` demuxer signature and mandatory header fields.
pub fn av_dds_probe(data : Bytes) -> Int {
  if data.length() >= 16 &&
    data[:4] == b"DDS " &&
    pb_le32(data, 4) == 124 &&
    pb_le32(data, 8) != 0 &&
    pb_le32(data, 12) != 0 {
    return probe_score_max - 1
  }
  0
}

///|
/// Score a PC Paintbrush header like FFmpeg's `pcx_pipe` demuxer.
pub fn av_pcx_probe(data : Bytes) -> Int {
  if data.length() < 128 ||
    data[0] != 10 ||
    data[1] > 5 ||
    data[2] > 1 ||
    !(data[3] is (1 | 2 | 4 | 8)) ||
    data.unsafe_read_uint16_le(4) > data.unsafe_read_uint16_le(8) ||
    data.unsafe_read_uint16_le(6) > data.unsafe_read_uint16_le(10) ||
    data[64] != 0 {
    return 0
  }
  for i in 74..<128 {
    if data[i] != 0 {
      return probe_score_extension / 4
    }
  }
  probe_score_extension + 1
}

///|
/// Detect a DPX image and check the dimensions in its declared byte order.
pub fn av_dpx_probe(data : Bytes) -> Int {
  if data.length() < 780 {
    return 0
  }
  let big = if data[:4] == b"SDPX" {
    true
  } else if data[:4] == b"XPDS" {
    false
  } else {
    return 0
  }
  let width = if big { pb_be32(data, 772) } else { pb_le32(data, 772) }
  let height = if big { pb_be32(data, 776) } else { pb_le32(data, 776) }
  if width.reinterpret_as_int() > 0 && height.reinterpret_as_int() > 0 {
    probe_score_extension + 1
  } else {
    0
  }
}
