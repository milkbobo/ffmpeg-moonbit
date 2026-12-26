///|
/// GIF demuxer and decoder (`gifdec.c` of libavformat and libavcodec). The
/// demuxer cuts the file into one packet per picture, each with the extension
/// blocks in front of it; the decoder keeps the canvas from picture to
/// picture and gives each one as BGRA (a byte quadruple B, G, R, A per
/// pixel, the layout of FFmpeg's `rgb32` frames on a little-endian machine).
/// Copyright (c) 2003 Fabrice Bellard
/// Copyright (c) 2006 Baptiste Coudurier
/// Copyright (c) 2012 Vitaliy E Sugrobov
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted decoder package on 2026-12-08.

///|
const GIF_TRAILER : Byte = 0x3b

///|
const GIF_EXTENSION_INTRODUCER : Byte = 0x21

///|
const GIF_IMAGE_SEPARATOR : Byte = 0x2c

///|
const GIF_GCE_EXT_LABEL : Byte = 0xf9

///|
/// The highest score of the picture probe, as `probe_score_max` of the
/// demuxer layer gives it.
const GIF_PROBE_SCORE_MAX : Int32 = 100

///|
/// An opened GIF file: the screen size and one packet per picture, with its
/// time in hundredths of a second.
pub struct GifDemux {
  width : Int32
  height : Int32
  packets : Array[Bytes]
  pts : Array[Int64]
  /// Hundredths of a second each picture is shown.
  delays : Array[Int32]
  /// The whole animation in hundredths of a second.
  duration : Int64
  /// From the NETSCAPE extension: -1 loops for ever, 0 when there is none.
  loop_count : Int32
  /// The pixel aspect numerator over 64, 0 when the file has none.
  aspect_num : Int32
}

///|
pub fn GifDemux::width(self : GifDemux) -> Int32 {
  self.width
}

///|
pub fn GifDemux::height(self : GifDemux) -> Int32 {
  self.height
}

///|
pub fn GifDemux::packets(self : GifDemux) -> Array[Bytes] {
  self.packets
}

///|
pub fn GifDemux::pts(self : GifDemux) -> Array[Int64] {
  self.pts
}

///|
pub fn GifDemux::delays(self : GifDemux) -> Array[Int32] {
  self.delays
}

///|
pub fn GifDemux::duration(self : GifDemux) -> Int64 {
  self.duration
}

///|
pub fn GifDemux::loop_count(self : GifDemux) -> Int32 {
  self.loop_count
}

///|
/// Duration in seconds.
pub fn GifDemux::duration_seconds(self : GifDemux) -> Double {
  self.duration.to_double() / 100.0
}

///|
fn gif_le16(data : Bytes, at : Int) -> Int {
  data[at].to_int() | (data[at + 1].to_int() << 8)
}

///|
fn gif_is_sig(data : Bytes, at : Int) -> Bool {
  data.length() >= at + 6 &&
    (data[at:at + 6].to_owned() == b"GIF87a" ||
    data[at:at + 6].to_owned() == b"GIF89a")
}

///|
/// `gif_probe`: a `GIF87a` or `GIF89a` file with a screen size.
pub fn av_gif_probe(data : Bytes) -> Int32 {
  if data.length() < 10 {
    return 0
  }
  if gif_is_sig(data, 0) && gif_le16(data, 6) != 0 && gif_le16(data, 8) != 0 {
    return GIF_PROBE_SCORE_MAX
  }
  0
}

///|
/// One sub-block starting at `at`: its bytes (none for the ending zero size
/// byte) and the position after it.
fn gif_read_block(data : Bytes, at : Int) -> (Bytes, Int) {
  if at >= data.length() {
    return (b"", at)
  }
  let size = data[at].to_int()
  let end = if at + 1 + size > data.length() { data.length() } else { at + 1 + size }
  (data[at + 1:end].to_owned(), end)
}

///|
/// The bytes of the sub-blocks starting at `at`, and the position after the
/// ending zero size byte.
fn gif_read_subblocks(data : Bytes, at : Int) -> (Bytes, Int) {
  let out : Array[Byte] = []
  let mut pos = at
  while pos < data.length() {
    let size = data[pos].to_int()
    pos = pos + 1
    if size == 0 {
      break
    }
    let end = if pos + size > data.length() { data.length() } else { pos + size }
    for b in data[pos:end] {
      out.push(b)
    }
    pos = end
  }
  (Bytes::from_array(out), pos)
}

///|
/// The position after the extension block starting at `at` (after its label
/// and first size byte, which are read by the caller).
fn gif_skip_subblocks(data : Bytes, at : Int) -> Int {
  let (_, after) = gif_read_subblocks(data, at)
  after
}

///|
/// Open a GIF file (`gif_read_header`, plus the framing of `gif_parser`).
pub fn av_gif_open(data : Bytes) -> Result[GifDemux, String] {
  if data.length() < 13 {
    return Err("Invalid data found when processing input")
  }
  if !gif_is_sig(data, 0) {
    return Err("Invalid data found when processing input")
  }
  let width = gif_le16(data, 6)
  let height = gif_le16(data, 8)
  if width == 0 || height == 0 {
    return Err("Invalid data found when processing input")
  }
  let flags = data[10].to_int()
  let aspect_num = if data[12] == 0 { 0 } else { data[12].to_int() + 15 }
  let mut pos = 13
  if (flags & 0x80) != 0 {
    pos = pos + 3 * (1 << ((flags & 0x07) + 1))
  }
  let packets : Array[Bytes] = []
  let pts : Array[Int64] = []
  let delays : Array[Int32] = []
  let mut loop_count = 0
  // the delay of the control extension in front of the next picture; a
  // delay of 0, or none, means the default of 10 hundredths
  let mut pending_delay = 10
  // extension blocks in front of a picture belong to its packet
  let mut start = 0
  let mut time = 0L
  let mut running = true
  while running {
    if pos >= data.length() {
      running = false
    } else if data[pos] == GIF_TRAILER {
      running = false
    } else if data[pos] == GIF_IMAGE_SEPARATOR {
      // the descriptor, a local color table, then the LZW code size byte
      let mut at = pos + 10
      if pos + 10 <= data.length() && (data[pos + 9].to_int() & 0x80) != 0 {
        at = at + 3 * (1 << ((data[pos + 9].to_int() & 0x07) + 1))
      }
      if at > data.length() {
        running = false
      } else {
        let after = gif_skip_subblocks(data, at + 1)
        packets.push(data[start:after].to_owned())
        delays.push(pending_delay)
        pts.push(time)
        time = time + pending_delay.to_int64()
        pending_delay = 10
        start = after
        pos = after
      }
    } else if data[pos] == GIF_EXTENSION_INTRODUCER {
      if pos + 3 > data.length() {
        running = false
      } else {
        let subtype = data[pos + 1]
        let fixed = data[pos + 2].to_int()
        if subtype == GIF_GCE_EXT_LABEL && fixed == 4 && pos + 8 <= data.length() {
          // packed field, then the delay in hundredths of a second
          let delay = gif_le16(data, pos + 4)
          pending_delay = if delay == 0 { 10 } else { delay }
        }
        // the first sub-block of an application extension names the
        // application; the loop count follows in the next one
        let (first, middle) = gif_read_block(data, pos + 2)
        if subtype == 0xff && first == b"NETSCAPE2.0" {
          let (count_block, after_count) = gif_read_block(data, middle)
          loop_count = if count_block.length() >= 3 && count_block[0] == 1 {
            let count = count_block[1].to_int() | (count_block[2].to_int() << 8)
            if count == 0 {
              -1
            } else {
              count
            }
          } else {
            0
          }
          // the rest of the extension, if any
          pos = gif_skip_subblocks(data, after_count)
        } else {
          pos = gif_skip_subblocks(data, middle)
        }
      }
    } else {
      running = false
    }
  }
  Ok({
    width: width.to_int(),
    height: height.to_int(),
    packets,
    pts,
    delays,
    duration: time,
    loop_count: loop_count.to_int(),
    aspect_num: aspect_num.to_int(),
  })
}

///|
/// The GIF decoder over the packets of one file (`gif_decode_frame`). The
/// canvas carries over from picture to picture; a packet that starts with
/// the file signature starts over.
pub struct GifDecoder {
  mut canvas : Array[Int]
  mut width : Int
  mut height : Int
  mut has_global_palette : Bool
  global_palette : Array[Int]
  mut bg_color : Int
  mut transparent_color_index : Int
  mut gce_prev_disposal : Int
  mut gce_disposal : Int
  mut gce_l : Int
  mut gce_t : Int
  mut gce_w : Int
  mut gce_h : Int
  /// the picture saved for "restore to previous"
  mut stored_img : Array[Int]
  mut stored_bg_color : Int
  mut keyframe_ok : Bool
}

///|
const GIF_TRANSPARENT_COLOR : Int = 0x00ffffff

///|
pub fn gif_decoder_new() -> GifDecoder {
  {
    canvas: [],
    width: 0,
    height: 0,
    has_global_palette: false,
    global_palette: Array::make(256, 0),
    bg_color: 0,
    transparent_color_index: -1,
    gce_prev_disposal: 0,
    gce_disposal: 0,
    gce_l: 0,
    gce_t: 0,
    gce_w: 0,
    gce_h: 0,
    stored_img: [],
    stored_bg_color: 0,
    keyframe_ok: false,
  }
}

///|
/// The screen size of the file being decoded.
pub fn GifDecoder::width(self : GifDecoder) -> Int32 {
  self.width.to_int()
}

///|
pub fn GifDecoder::height(self : GifDecoder) -> Int32 {
  self.height.to_int()
}

///|
fn gif_fill(dec : GifDecoder, color : Int) -> Unit {
  for i in 0..<dec.canvas.length() {
    dec.canvas[i] = color
  }
}

///|
fn gif_fill_rect(dec : GifDecoder, color : Int, l : Int, t : Int, w : Int, h : Int) -> Unit {
  for y in t..<(t + h) {
    for x in l..<(l + w) {
      dec.canvas[y * dec.width + x] = color
    }
  }
}

///|
/// Copy a rectangle of the canvas to the stored picture, or back.
fn gif_copy_rect(dec : GifDecoder, l : Int, t : Int, w : Int, h : Int, to_store : Bool) -> Unit {
  for y in t..<(t + h) {
    for x in l..<(l + w) {
      let at = y * dec.width + x
      if to_store {
        dec.stored_img[at] = dec.canvas[at]
      } else {
        dec.canvas[at] = dec.stored_img[at]
      }
    }
  }
}

///|
/// `gif_read_header1`: the signature and the screen descriptor.
fn GifDecoder::read_header(self : GifDecoder, packet : Bytes) -> Result[Unit, String] {
  let invalid = "Invalid data found when processing input"
  if packet.length() < 13 {
    return Err(invalid)
  }
  self.transparent_color_index = -1
  self.width = gif_le16(packet, 6)
  self.height = gif_le16(packet, 8)
  let flags = packet[10].to_int()
  self.has_global_palette = (flags & 0x80) != 0
  let background_color_index = packet[11].to_int()
  self.canvas = Array::make(self.width * self.height, 0)
  self.stored_img = []
  self.bg_color = 0
  if self.has_global_palette {
    let n = 1 << ((flags & 0x07) + 1)
    if packet.length() < 13 + n * 3 {
      return Err(invalid)
    }
    for i in 0..<n {
      self.global_palette[i] =
        0xff000000 |
        (packet[13 + i * 3].to_int() << 16) |
        (packet[14 + i * 3].to_int() << 8) |
        packet[15 + i * 3].to_int()
    }
    self.bg_color = self.global_palette[background_color_index]
  }
  Ok(())
}

///|
/// Decode one packet into the canvas and return the canvas as BGRA bytes.
pub fn GifDecoder::decode(self : GifDecoder, packet : Bytes) -> Result[Bytes, String] {
  let invalid = "Invalid data found when processing input"
  let keyframe = gif_is_sig(packet, 0)
  if keyframe {
    self.keyframe_ok = false
    self.gce_prev_disposal = 0
    match self.read_header(packet) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  } else if !self.keyframe_ok {
    return Err(invalid + ": cannot decode frame without keyframe")
  }
  // `gif_parse_next_image` over the rest of the packet
  let n = packet.length()
  // the first packet carries the file header in front of the first picture
  let mut pos = if keyframe {
    13 + (if self.has_global_palette { 3 << ((packet[10].to_int() & 0x07) + 1) } else { 0 })
  } else {
    0
  }
  let mut error = ""
  while error == "" && pos < n {
    let code = packet[pos]
    pos = pos + 1
    if code == GIF_IMAGE_SEPARATOR {
      match self.read_image(packet, pos, keyframe) {
        Ok(_) => {
          self.keyframe_ok = true
          return Ok(gif_canvas_bytes(self))
        }
        Err(e) => error = e
      }
    } else if code == GIF_EXTENSION_INTRODUCER {
      match gif_read_extension(self, packet, pos) {
        Ok(next) => pos = next
        Err(e) => error = e
      }
    } else {
      // the trailer, or an unknown block
      error = "End of file"
    }
  }
  Err(if error == "" { "End of file" } else { error })
}

///|
fn gif_canvas_bytes(dec : GifDecoder) -> Bytes {
  let out : Array[Byte] = []
  for v in dec.canvas {
    let v = v & 0xFFFFFFFF
    out.push((v & 0xff).to_byte())
    out.push(((v >> 8) & 0xff).to_byte())
    out.push(((v >> 16) & 0xff).to_byte())
    out.push(((v >> 24) & 0xff).to_byte())
  }
  Bytes::from_array(out)
}

///|
/// `gif_read_extension`; returns the position after the block.
fn gif_read_extension(dec : GifDecoder, data : Bytes, from : Int) -> Result[Int, String] {
  let invalid = "Invalid data found when processing input"
  let n = data.length()
  if from + 2 > n {
    return Err(invalid)
  }
  let ext_code = data[from]
  let mut ext_len = data[from + 1].to_int()
  let mut pos = from + 2
  if ext_code == GIF_GCE_EXT_LABEL && ext_len == 4 {
    // four bytes of body and the next block size
    if pos + 5 > n {
      return Err(invalid)
    }
    let gce_flags = data[pos].to_int()
    dec.transparent_color_index = if (gce_flags & 0x01) != 0 {
      data[pos + 3].to_int()
    } else {
      -1
    }
    dec.gce_disposal = (gce_flags >> 2) & 0x7
    if dec.gce_disposal > 3 {
      dec.gce_disposal = 0
    }
    ext_len = data[pos + 4].to_int()
    pos = pos + 5
  }
  // many extension blocks can follow; they are dropped
  while ext_len != 0 {
    if pos + ext_len + 1 > n {
      return Err(invalid)
    }
    pos = pos + ext_len
    ext_len = data[pos].to_int()
    pos = pos + 1
  }
  Ok(pos)
}

///|
/// `gif_read_image`: the picture at `from` is drawn into the canvas.
fn GifDecoder::read_image(
  self : GifDecoder,
  packet : Bytes,
  from : Int,
  keyframe : Bool,
) -> Result[Unit, String] {
  let n = packet.length()
  let invalid = "Invalid data found when processing input"
  if from + 9 > n {
    return Err(invalid)
  }
  let left = gif_le16(packet, from)
  let top = gif_le16(packet, from + 2)
  let mut width = gif_le16(packet, from + 4)
  let mut height = gif_le16(packet, from + 6)
  let flags = packet[from + 8].to_int()
  let is_interlaced = (flags & 0x40) != 0
  let bits_per_pixel = (flags & 0x07) + 1
  let mut pos = from + 9
  let palette = Array::make(256, 0)
  if (flags & 0x80) != 0 {
    let pal_size = 1 << bits_per_pixel
    if pos + pal_size * 3 > n {
      return Err(invalid)
    }
    for i in 0..<pal_size {
      palette[i] =
        0xff000000 |
        (packet[pos + i * 3].to_int() << 16) |
        (packet[pos + i * 3 + 1].to_int() << 8) |
        packet[pos + i * 3 + 2].to_int()
    }
    pos = pos + pal_size * 3
  } else if !self.has_global_palette {
    return Err("picture doesn't have either global or local palette.")
  } else {
    for i in 0..<256 {
      palette[i] = self.global_palette[i]
    }
  }
  if keyframe {
    if self.transparent_color_index == -1 && self.has_global_palette {
      // no transparency before the first picture: the background color
      gif_fill(self, self.bg_color)
    } else {
      gif_fill(self, GIF_TRANSPARENT_COLOR)
    }
  }
  // all of the picture must be inside the screen
  if width == 0 || width > self.width {
    width = self.width
  }
  if left >= self.width {
    return Err(invalid)
  }
  if height == 0 || height > self.height {
    height = self.height
  }
  if top >= self.height {
    return Err(invalid)
  }
  // the width is kept to stay in step with the LZW lines
  let pw = if left + width > self.width { self.width - left } else { width }
  if top + height > self.height {
    height = self.height - top
  }
  // the disposal method of the previous picture
  if self.gce_prev_disposal == 2 {
    gif_fill_rect(self, self.stored_bg_color, self.gce_l, self.gce_t, self.gce_w, self.gce_h)
  } else if self.gce_prev_disposal == 3 {
    gif_copy_rect(self, self.gce_l, self.gce_t, self.gce_w, self.gce_h, false)
  }
  self.gce_prev_disposal = self.gce_disposal
  if self.gce_disposal != 0 {
    self.gce_l = left
    self.gce_t = top
    self.gce_w = pw
    self.gce_h = height
    if self.gce_disposal == 2 {
      self.stored_bg_color = if self.transparent_color_index >= 0 {
        GIF_TRANSPARENT_COLOR
      } else {
        self.bg_color
      }
    } else if self.gce_disposal == 3 {
      if self.stored_img.length() != self.canvas.length() {
        self.stored_img = Array::make(self.canvas.length(), 0)
      }
      gif_copy_rect(self, left, top, pw, height, true)
    }
  }
  if pos + 2 > n {
    return Err(invalid)
  }
  let (lzw_data, _) = gif_read_subblocks(packet, pos + 1)
  let lzw = match @shared.lzw_reader_new(packet[pos].to_int(), lzw_data) {
    Ok(r) => r
    Err(_) => return Err("LZW init failed")
  }
  // the lines go down the picture, interlaced ones in four passes
  let mut row = top
  let mut y1 = 0
  let mut pass = 0
  for _y in 0..<height {
    let line = lzw.read(width)
    if line.length() != width {
      break
    }
    for x in 0..<pw {
      let idx = line[x].to_int()
      if idx != self.transparent_color_index {
        self.canvas[row * self.width + left + x] = palette[idx]
      }
    }
    if is_interlaced {
      let step = match pass {
        2 => 4
        3 => 2
        _ => 8
      }
      row = row + step
      y1 = y1 + step
      while y1 >= height {
        y1 = 4 >> pass
        row = top + y1
        pass = pass + 1
      }
    } else {
      row = row + 1
    }
  }
  // the control extension holds for one picture only
  self.transparent_color_index = -1
  self.gce_disposal = 0
  Ok(())
}
