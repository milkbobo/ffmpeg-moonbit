// Windows ICO demuxer and muxer, adapted from FFmpeg libavformat/icodec.c
// and libavformat/icoenc.c.
// Copyright (c) 2011 Peter Ross (pross@xvid.org)
// Copyright (c) 2012 Michael Bradshaw <mjbshaw gmail com>
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
let ico_png_signature : Bytes = b"\x89PNG\x0d\x0a\x1a\x0a"

///|
/// Probe a Windows icon directory and score accessible image headers.
pub fn av_ico_probe(data : Bytes) -> Int32 {
  if data.length() < 22 || data[:4] != b"\x00\x00\x01\x00" {
    return 0
  }
  let count = data.unsafe_read_uint16_le(4).to_int()
  if count == 0 {
    return 0
  }
  let mut checked = 0
  for i in 0..<count.min((data.length() - 6) / 16) {
    let entry = 6 + 16 * i
    let offset = data.unsafe_read_uint32_le(entry + 12)
    if data[entry + 3] != 0 ||
      data.unsafe_read_uint16_le(entry + 4) > 1 ||
      data.unsafe_read_uint32_le(entry + 8) < 40 ||
      offset < 22 {
      return i.min(probe_score_max / 4)
    }
    if offset <= (data.length() - 8).reinterpret_as_uint() {
      let at = offset.reinterpret_as_int()
      if data.unsafe_read_uint32_le(at) != 40 &&
        data[at:at + 8] != ico_png_signature {
        return i.min(probe_score_max / 4)
      }
      checked += 1
    }
  }
  if checked < count {
    probe_score_max / 4 + checked.min(1)
  } else {
    probe_score_max / 2 + 1
  }
}

///|
priv suberror IcoFailure {
  IcoFailure(String)
}

///|
priv struct IcoBitmap {
  width : Int32
  height : Int32
  bits : Int32
  colors : Int32
  image_size : Int32
}

///|
priv struct IcoEntry {
  offset : Int32
  length : Int32
  width : Int32
  height : Int32
  bitmap : IcoBitmap?
}

///|
/// An ICO directory. Each entry is a separate PNG or BMP video stream.
pub struct IcoDemux {
  priv data : Bytes
  priv entries : Array[IcoEntry]
}

///|
fn ico_png_size(data : BytesView) -> (Int32, Int32) raise IcoFailure {
  if data.length() < 33 ||
    data[:8] != ico_png_signature ||
    data[8:16] != b"\x00\x00\x00\x0dIHDR" {
    raise IcoFailure("Invalid ICO PNG header")
  }
  let width = data.unsafe_read_uint32_be(16)
  let height = data.unsafe_read_uint32_be(20)
  if width == 0 || width > 256 || height == 0 || height > 256 {
    raise IcoFailure("ICO image dimensions must be in 1..256")
  }
  (width.reinterpret_as_int(), height.reinterpret_as_int())
}

///|
fn ico_bitmap(
  data : BytesView,
  icon_height : Bool,
  directory_colors : Int32,
) -> IcoBitmap raise IcoFailure {
  if data.length() < 40 ||
    data.unsafe_read_uint32_le(0) != 40 ||
    data.unsafe_read_uint16_le(12) != 1 ||
    data.unsafe_read_uint32_le(16) != 0 {
    raise IcoFailure("ICO requires an uncompressed BITMAPINFOHEADER")
  }
  let width = data.unsafe_read_uint32_le(4).reinterpret_as_int()
  let stored_height = data.unsafe_read_uint32_le(8).reinterpret_as_int()
  let height = if icon_height { stored_height / 2 } else { stored_height }
  if width < 1 ||
    width > 256 ||
    height < 1 ||
    height > 256 ||
    (icon_height && stored_height % 2 != 0) {
    raise IcoFailure("Invalid ICO bitmap dimensions")
  }
  let bits = data.unsafe_read_uint16_le(14).to_int()
  if !(bits is (1 | 4 | 8 | 16 | 24 | 32)) {
    raise IcoFailure("Unsupported ICO bitmap bit depth")
  }
  let declared_colors = data.unsafe_read_uint32_le(32)
  let colors = if bits <= 8 {
    let maximum = 1 << bits
    if declared_colors > maximum.reinterpret_as_uint() ||
      directory_colors > maximum {
      raise IcoFailure("Invalid ICO palette size")
    }
    if declared_colors != 0 {
      declared_colors.reinterpret_as_int()
    } else if directory_colors != 0 {
      directory_colors
    } else {
      maximum
    }
  } else {
    if declared_colors != 0 {
      raise IcoFailure("Unsupported high-color ICO palette")
    }
    0
  }
  let stride = (width * bits + 31) / 32 * 4
  let image_size = 40 + colors * 4 + stride * height
  if image_size > data.length() {
    raise IcoFailure("Truncated ICO bitmap")
  }
  { width, height, bits, colors, image_size, }
}

///|
/// Open PNG and uncompressed DIB icon entries. Image data is read by packet.
pub fn av_ico_open(data : Bytes) -> Result[IcoDemux, String] {
  Ok(ico_open(data)) catch {
    IcoFailure(message) => Err(message)
  }
}

///|
fn ico_open(data : Bytes) -> IcoDemux raise IcoFailure {
  if data.length() < 6 || data[:4] != b"\x00\x00\x01\x00" {
    raise IcoFailure("Invalid ICO header")
  }
  let count = data.unsafe_read_uint16_le(4).to_int()
  let end = 6 + 16 * count
  if count == 0 || end > data.length() {
    raise IcoFailure("Invalid ICO directory size")
  }
  let entries = []
  for i in 0..<count {
    let at = 6 + i * 16
    let size = data.unsafe_read_uint32_le(at + 8)
    let start = data.unsafe_read_uint32_le(at + 12)
    if start < end.reinterpret_as_uint() ||
      start > data.length().reinterpret_as_uint() ||
      size < 40 ||
      size > data.length().reinterpret_as_uint() - start {
      raise IcoFailure("Invalid ICO image range")
    }
    let offset = start.reinterpret_as_int()
    let length = size.reinterpret_as_int()
    let payload = data[offset:offset + length]
    if payload[:8] == ico_png_signature {
      let (width, height) = ico_png_size(payload)
      entries.push({ offset, length, width, height, bitmap: None, })
    } else {
      let colors = data[at + 2].to_int()
      let bitmap = ico_bitmap(
        payload,
        true,
        if colors == 255 {
          0
        } else {
          colors
        },
      )
      entries.push({
        offset,
        length,
        width: bitmap.width,
        height: bitmap.height,
        bitmap: Some(bitmap),
      })
    }
  }
  { data, entries, }
}

///|
pub fn IcoDemux::streams(self : IcoDemux) -> Array[StreamInfo] {
  let streams = []
  for index, entry in self.entries {
    streams.push(StreamInfo::{
      index,
      media_type: Video,
      codec_id: if entry.bitmap is Some(_) {
        "bmp"
      } else {
        "png"
      },
      sample_rate: 0,
      channels: 0,
      width: entry.width,
      height: entry.height,
      extradata: None,
      bits_per_coded_sample: 0,
      palette: None,
    })
  }
  streams
}

///|
/// Read a packet by directory index. DIB entries are returned as BMP files.
pub fn IcoDemux::packet(self : IcoDemux, index : Int32) -> MediaPacket? {
  guard self.entries.get(index) is Some(entry) else { return None }
  let payload = self.data[entry.offset:entry.offset + entry.length]
  let data = match entry.bitmap {
    None => payload.to_owned()
    Some(bitmap) => {
      // The appended AND mask stays in the packet. The BMP decoder reads the
      // color raster using the normalized height.
      let size = entry.length + 14
      let pixels = 54 + bitmap.colors * 4
      Bytes::makei(size, i => {
        match i {
          0 => b'B'
          1 => b'M'
          2..<=5 => (size >> (8 * (i - 2))).to_byte()
          6..<=9 => 0
          10..<=13 => (pixels >> (8 * (i - 10))).to_byte()
          22..<=25 => (bitmap.height >> (8 * (i - 22))).to_byte()
          46..<=49 => (bitmap.colors >> (8 * (i - 46))).to_byte()
          _ => payload[i - 14]
        }
      })
    }
  }
  Some({ stream_index: index, data, pts: 0L, keyframe: true, })
}

///|
priv struct IcoMuxEntry {
  payload : BytesView
  width : Int32
  height : Int32
  bits : Int32
  mask_size : Int32
}

///|
fn ico_prepare_image(image : Bytes) -> IcoMuxEntry raise IcoFailure {
  if image.length() >= 8 && image[:8] == ico_png_signature {
    let (width, height) = ico_png_size(image)
    if image[24] != 8 || image[25] != 6 {
      raise IcoFailure("ICO muxing requires 8-bit RGBA PNG")
    }
    { payload: image[:], width, height, bits: 0, mask_size: 0, }
  } else {
    if image.length() < 54 || image[:2] != b"BM" {
      raise IcoFailure("ICO muxing requires PNG or BMP images")
    }
    let bitmap = ico_bitmap(image[14:], false, 0)
    if image.unsafe_read_uint32_le(10) !=
      (54 + bitmap.colors * 4).reinterpret_as_uint() {
      raise IcoFailure("Unsupported ICO bitmap pixel offset")
    }
    let mask_stride = (bitmap.width + 31) / 32 * 4
    {
      payload: image[14:14 + bitmap.image_size],
      width: bitmap.width,
      height: bitmap.height,
      bits: bitmap.bits,
      mask_size: bitmap.height * mask_stride,
    }
  }
}

///|
fn ico_put_le(output : Array[Byte], value : Int32, byte_count : Int32) -> Unit {
  for i in 0..<byte_count {
    output.push((value >> (8 * i)).to_byte())
  }
}

///|
/// Mux one or more encoded RGBA PNG or uncompressed BMP images into an ICO.
/// Image dimensions must be in 1..256. Existing BGRA alpha is preserved and
/// bitmap entries receive an opaque, DWORD-aligned AND mask.
///
/// ```mbt check
/// test {
///   let bmp = @libavcodec.av_bmp_encode(b"\x00\x00\xff", 1, 1, "bgr24").unwrap()
///   let ico = @libavformat.av_ico_mux([bmp]).unwrap()
///   let demux = @libavformat.av_ico_open(ico).unwrap()
///   assert_eq(demux.streams()[0].width, 1)
/// }
/// ```
pub fn av_ico_mux(images : ArrayView[Bytes]) -> Result[Bytes, String] {
  Ok(ico_mux(images)) catch {
    IcoFailure(message) => Err(message)
  }
}

///|
fn ico_mux(images : ArrayView[Bytes]) -> Bytes raise IcoFailure {
  if images.is_empty() || images.length() > 65535 {
    raise IcoFailure("Invalid ICO image count")
  }
  let entries = []
  let mut total = (6 + 16 * images.length()).to_int64()
  for image in images {
    let entry = ico_prepare_image(image)
    total += entry.payload.length().to_int64() + entry.mask_size.to_int64()
    if total > 0x7fffffffL {
      raise IcoFailure("ICO output too large")
    }
    entries.push(entry)
  }
  let output : Array[Byte] = [0, 0, 1, 0]
  ico_put_le(output, entries.length(), 2)
  let mut offset = 6 + 16 * entries.length()
  for entry in entries {
    let size = entry.payload.length() + entry.mask_size
    output.push(entry.width.to_byte())
    output.push(entry.height.to_byte())
    let colors = if entry.bits == 1 || entry.bits == 4 {
      1 << entry.bits
    } else {
      0
    }
    output.push(colors.to_byte())
    output.push(0)
    ico_put_le(output, 1, 2)
    ico_put_le(output, entry.bits, 2)
    ico_put_le(output, size, 4)
    ico_put_le(output, offset, 4)
    offset += size
  }
  for entry in entries {
    if entry.mask_size == 0 {
      for byte in entry.payload {
        output.push(byte)
      }
    } else {
      for byte in entry.payload[:8] {
        output.push(byte)
      }
      ico_put_le(output, entry.height * 2, 4)
      for byte in entry.payload[12:] {
        output.push(byte)
      }
      for _ in 0..<entry.mask_size {
        output.push(0)
      }
    }
  }
  Bytes::from_array(output)
}
