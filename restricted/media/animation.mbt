///|
/// Multi-frame animation read/write on top of the restricted GIF and APNG
/// codecs: `decode_animation` detects GIF (GIF87a/GIF89a) and APNG (PNG with
/// an `acTL` chunk; a static PNG is accepted as a single frame), while
/// `encode_apng` and `encode_gif` build animated files from full-canvas
/// RGBA frames.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn anim_png_u32(data : Bytes, at : Int) -> Int {
  ((data[at].to_int() << 24) |
  (data[at + 1].to_int() << 16) |
  (data[at + 2].to_int() << 8) |
  data[at + 3].to_int())
}

///|
fn anim_png_chunk_kind(data : Bytes, at : Int) -> String {
  let sb = StringBuilder()
  for i in 0..<4 {
    sb.write_char(data[at + i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Whether a PNG byte stream carries an `acTL` chunk, i.e. is an APNG.
fn anim_png_has_actl(data : Bytes) -> Bool {
  let mut pos = 8
  while pos + 8 <= data.length() {
    let length = anim_png_u32(data, pos)
    if length < 0 || length > data.length() - pos - 12 {
      return false
    }
    let kind = anim_png_chunk_kind(data, pos + 4)
    if kind == "acTL" {
      return true
    }
    if kind == "IEND" {
      return false
    }
    pos = pos + 12 + length
  }
  false
}

///|
/// Convert a decoded static PNG to tightly packed RGBA.
fn anim_png_to_rgba(image : @image.PngImage) -> Bytes raise {
  let n = image.width * image.height
  let p = image.pixels
  match image.pix_fmt {
    "rgba" => image.pixels
    "rgb24" =>
      Bytes::makei(n * 4, i => {
        let q = i / 4
        let c = i % 4
        if c == 3 {
          b'\xff'
        } else {
          p[q * 3 + c]
        }
      })
    "gray" =>
      Bytes::makei(n * 4, i => {
        let v = p[i / 4]
        if i % 4 == 3 {
          b'\xff'
        } else {
          v
        }
      })
    "ya8" =>
      Bytes::makei(n * 4, i => {
        let q = i / 4
        let c = i % 4
        if c == 3 {
          p[q * 2 + 1]
        } else {
          p[q * 2]
        }
      })
    "pal8" =>
      Bytes::makei(n * 4, i => image.palette[(i / 4) * 4 + i % 4])
    other => fail("restricted: unsupported static PNG pixel format \{other}")
  }
}

///|
/// One static PNG frame described with the shared animation frame fields.
fn anim_static_png_frame(
  width : Int32,
  height : Int32,
) -> Json {
  {
    "width": width,
    "height": height,
    "x_offset": 0,
    "y_offset": 0,
    "delay_num": 1,
    "delay_den": 10,
    "delay_ms": 100,
    "pts_ms": 0,
    "dispose_op": 0,
    "blend_op": 0,
  }
}

///|
/// The GIF disposal method advertised by the graphic control extension in
/// front of a packet, mapped to 0 (keep) or 1 (restore to background).
fn anim_gif_dispose_op(packet : Bytes) -> Int32 {
  let n = packet.length()
  let mut i = 0
  while i + 3 <= n {
    if packet[i] == b'\x21' && packet[i + 1] == b'\xf9' && packet[i + 2] == b'\x04' {
      let disposal = (packet[i + 3].to_int() >> 2) & 0x7
      return if disposal == 2 { 1 } else { 0 }
    }
    i = i + 1
  }
  0
}

///|
/// Decode a GIF, APNG, or static PNG animation into per-frame full-canvas
/// pixel buffers plus a JSON description. GIF frames are composited BGRA
/// canvases (`pixel_format` "bgra"); APNG and static PNG frames are RGBA
/// canvases (`pixel_format` "rgba"). `loop_count` 0 means infinite looping
/// (GIF -1 is normalised to 0).
pub fn decode_animation(data : Bytes) -> (Json, Array[Bytes]) raise {
  if data.has_prefix(b"GIF87a") || data.has_prefix(b"GIF89a") {
    let gif = require(@image.av_gif_open(data))
    let packets = gif.packets()
    guard !packets.is_empty() else {
      fail("restricted: GIF contains no frames")
    }
    let decoder = @image.gif_decoder_new()
    let frames : Array[Bytes] = []
    let frame_infos : Array[Json] = []
    let width = gif.width()
    let height = gif.height()
    for index, packet in packets {
      let pixels = require(decoder.decode(packet))
      frames.push(pixels)
      let delay = gif.delays()[index]
      let pts = gif.pts()[index]
      frame_infos.push({
        "width": width,
        "height": height,
        "x_offset": 0,
        "y_offset": 0,
        "delay_num": delay,
        "delay_den": 100,
        "delay_ms": delay * 10,
        "pts_ms": (pts * 10L).to_double(),
        "dispose_op": anim_gif_dispose_op(packet),
        "blend_op": 0,
      })
    }
    let loop_count = if gif.loop_count() < 0 { 0 } else { gif.loop_count() }
    let info : Json = {
      "format": "gif",
      "width": width,
      "height": height,
      "pixel_format": "bgra",
      "loop_count": loop_count,
      "frame_count": packets.length(),
      "total_duration_seconds": gif.duration_seconds(),
      "frames": frame_infos,
    }
    return (info, frames)
  }
  if data.has_prefix(b"\x89PNG\r\n\x1a\n") && anim_png_has_actl(data) {
    let image = require(@image.av_apng_decode(data))
    let frames : Array[Bytes] = []
    let frame_infos : Array[Json] = []
    let mut pts_ms = 0.0
    for frame in image.frames {
      frames.push(frame.rgba)
      let den = if frame.delay_den == 0 { 100 } else { frame.delay_den }
      let delay_ms = frame.delay_num.to_double() * 1000.0 / den.to_double()
      frame_infos.push({
        "width": frame.width,
        "height": frame.height,
        "x_offset": frame.x_offset,
        "y_offset": frame.y_offset,
        "delay_num": frame.delay_num,
        "delay_den": den,
        "delay_ms": delay_ms,
        "pts_ms": pts_ms,
        "dispose_op": frame.dispose_op,
        "blend_op": frame.blend_op,
      })
      pts_ms = pts_ms + delay_ms
    }
    let mut total = 0.0
    for frame in image.frames {
      let den = if frame.delay_den == 0 { 100 } else { frame.delay_den }
      total = total + frame.delay_num.to_double() / den.to_double()
    }
    let info : Json = {
      "format": "apng",
      "width": image.width,
      "height": image.height,
      "pixel_format": "rgba",
      "loop_count": image.loop_count,
      "frame_count": image.frames.length(),
      "total_duration_seconds": total,
      "frames": frame_infos,
    }
    return (info, frames)
  }
  if data.has_prefix(b"\x89PNG\r\n\x1a\n") {
    // A static PNG is exposed as a single-frame animation.
    let image = require(@image.av_png_decode_ex(data, true))
    let info : Json = {
      "format": "png",
      "width": image.width,
      "height": image.height,
      "pixel_format": "rgba",
      "loop_count": 0,
      "frame_count": 1,
      "total_duration_seconds": 0.0,
      "frames": [anim_static_png_frame(image.width, image.height)],
    }
    return (info, [anim_png_to_rgba(image)])
  }
  fail("restricted: unsupported animation input")
}

///|
/// Encode full-canvas APNG frames. Each entry of `frames` holds
/// `width * height * 4` RGBA bytes (or the matching size of `pixel_format`),
/// paired with the `(delay_num, delay_den)` of the same index. A
/// `loop_count` of zero repeats forever.
pub fn encode_apng(
  width : Int32,
  height : Int32,
  pixel_format : String,
  frames : Array[Bytes],
  delays : Array[(Int32, Int32)],
  loop_count : Int32,
) -> Bytes raise {
  guard frames.length() == delays.length() else {
    fail("restricted: APNG frame and delay counts differ")
  }
  guard !frames.is_empty() else {
    fail("restricted: APNG needs at least one frame")
  }
  let encoded : Array[@encoder.ApngEncodeFrame] = []
  for index, frame in frames {
    let (num, den) = delays[index]
    encoded.push({ pixels: frame, delay_num: num, delay_den: den })
  }
  require(
    @encoder.av_apng_encode(
      width, height, encoded, format=pixel_format, loop_count=loop_count,
    ),
  )
}

///|
/// The deterministic 3-3-2 RGB palette used by `encode_gif`: five bits are
/// reserved so index 255 stays transparent, and near-white collapses onto
/// index 254 which also stores exact white.
fn anim_gif332_palette() -> Array[Int] {
  let palette : Array[Int] = Array::make(256, 0)
  for i in 0..<256 {
    if i == 255 {
      // The reserved transparent entry: alpha 0.
      palette[i] = 0x00000000
    } else {
      // Bucket midpoints: 8 red/green levels (step 32) and 4 blue levels
      // (step 64) keep the worst-case error at 16/16/32 per channel.
      let r = ((i >> 5) & 7) * 32 + 15
      let g = ((i >> 2) & 7) * 32 + 15
      let b = (i & 3) * 64 + 31
      palette[i] = 0xff000000 | (r << 16) | (g << 8) | b
    }
  }
  // Index 254 represents both the b2=2 and b2=3 buckets (raw 254 and raw
  // 255, which collides with the reserved transparent index): use the blue
  // midpoint of the merged 128..255 range so white stays near-white.
  palette[254] = 0xff000000 | (239 << 16) | (239 << 8) | 191
  palette
}

///|
/// Quantize one RGBA pixel to the 3-3-2 palette: index 255 for transparent
/// pixels, otherwise `(r>>5)<<5 | (g>>5)<<2 | b>>6`, with the saturated
/// white remapped to index 254 so the reserved transparent entry stays free.
fn anim_gif332_index(pixels : Bytes, at : Int) -> Int {
  if pixels[at + 3] == b'\x00' {
    return 255
  }
  let r = pixels[at].to_int()
  let g = pixels[at + 1].to_int()
  let b = pixels[at + 2].to_int()
  let index = ((r >> 5) << 5) | ((g >> 5) << 2) | (b >> 6)
  if index == 255 {
    return 254
  }
  index
}

///|
/// Encode full-canvas GIF frames from RGBA input. Each frame is quantized
/// with a deterministic 3-3-2 RGB palette (lossy: original RGB values are
/// not recoverable), pixels whose alpha is zero map to the reserved
/// transparent palette index (its alpha entry is 0), and every other pixel
/// becomes opaque. `delays` are in centiseconds (1/100 s), matching the GIF
/// graphic control extension, and `loop_count` 0 repeats forever.
pub fn encode_gif(
  width : Int32,
  height : Int32,
  frames : Array[Bytes],
  delays : Array[Int32],
  loop_count : Int32,
) -> Bytes raise {
  guard frames.length() == delays.length() else {
    fail("restricted: GIF frame and delay counts differ")
  }
  guard !frames.is_empty() else {
    fail("restricted: GIF needs at least one frame")
  }
  let encoder = require(
    @encoder.gif_encoder_new(
      width,
      height,
      offsetting=false,
      transdiff=false,
      loops=loop_count,
    ),
  )
  let palette = anim_gif332_palette()
  let frame_bytes = width * height * 4
  let out : Array[Byte] = []
  for index, frame in frames {
    guard frame.length() == frame_bytes else {
      fail("restricted: GIF frame buffer size does not match the canvas")
    }
    guard delays[index] >= 0 && delays[index] <= 65535 else {
      fail("restricted: GIF delay out of range")
    }
    let indices = Bytes::makei(width * height, i => {
      anim_gif332_index(frame, i * 4).to_byte()
    })
    let chunk = require(encoder.write_frame(indices, palette, delays[index]))
    out.append(chunk.to_array())
  }
  out.append(@encoder.gif_trailer().to_array())
  Bytes::from_array(out)
}
