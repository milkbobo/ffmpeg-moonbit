///|
/// QuickTime video sample-description palettes, ported from FFmpeg 9.0.3
/// (`libavformat/qtpalette.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2001 Fabrice Bellard
/// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>
/// Copyright (c) 2015 Mats Peterson
/// This port keeps the same license and notices. FFmpeg is distributed
/// WITHOUT ANY WARRANTY. Ported on 2026-12-16.
///
/// `ff_get_qtpalette` is adapted to return a packed 256-entry RGB palette
/// (768 bytes) for the legacy video decoders, or `None` when the sample
/// description is not palettized (and for Cinepak greyscale, which FFmpeg
/// leaves on the RGB path).

///|
/// Default Macintosh palettes from `qtpalette.c` (`XAnim` derived).
let qt_default_palette_2 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\x00', b'\x00', b'\x00',
]

///|
let qt_default_palette_4 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\xac', b'\xac', b'\xac', b'\x55', b'\x55', b'\x55', b'\x00', b'\x00', b'\x00',
]

///|
let qt_default_palette_16 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\xfc', b'\xf3', b'\x05', b'\xff', b'\x64', b'\x02', b'\xdd', b'\x08', b'\x06',
  b'\xf2', b'\x08', b'\x84', b'\x46', b'\x00', b'\xa5', b'\x00', b'\x00', b'\xd4', b'\x02', b'\xab', b'\xea',
  b'\x1f', b'\xb7', b'\x14', b'\x00', b'\x64', b'\x11', b'\x56', b'\x2c', b'\x05', b'\x90', b'\x71', b'\x3a',
  b'\xc0', b'\xc0', b'\xc0', b'\x80', b'\x80', b'\x80', b'\x40', b'\x40', b'\x40', b'\x00', b'\x00', b'\x00',
]

///|
let qt_default_palette_256 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\xff', b'\xff', b'\xcc', b'\xff', b'\xff', b'\x99', b'\xff', b'\xff', b'\x66',
  b'\xff', b'\xff', b'\x33', b'\xff', b'\xff', b'\x00', b'\xff', b'\xcc', b'\xff', b'\xff', b'\xcc', b'\xcc',
  b'\xff', b'\xcc', b'\x99', b'\xff', b'\xcc', b'\x66', b'\xff', b'\xcc', b'\x33', b'\xff', b'\xcc', b'\x00',
  b'\xff', b'\x99', b'\xff', b'\xff', b'\x99', b'\xcc', b'\xff', b'\x99', b'\x99', b'\xff', b'\x99', b'\x66',
  b'\xff', b'\x99', b'\x33', b'\xff', b'\x99', b'\x00', b'\xff', b'\x66', b'\xff', b'\xff', b'\x66', b'\xcc',
  b'\xff', b'\x66', b'\x99', b'\xff', b'\x66', b'\x66', b'\xff', b'\x66', b'\x33', b'\xff', b'\x66', b'\x00',
  b'\xff', b'\x33', b'\xff', b'\xff', b'\x33', b'\xcc', b'\xff', b'\x33', b'\x99', b'\xff', b'\x33', b'\x66',
  b'\xff', b'\x33', b'\x33', b'\xff', b'\x33', b'\x00', b'\xff', b'\x00', b'\xff', b'\xff', b'\x00', b'\xcc',
  b'\xff', b'\x00', b'\x99', b'\xff', b'\x00', b'\x66', b'\xff', b'\x00', b'\x33', b'\xff', b'\x00', b'\x00',
  b'\xcc', b'\xff', b'\xff', b'\xcc', b'\xff', b'\xcc', b'\xcc', b'\xff', b'\x99', b'\xcc', b'\xff', b'\x66',
  b'\xcc', b'\xff', b'\x33', b'\xcc', b'\xff', b'\x00', b'\xcc', b'\xcc', b'\xff', b'\xcc', b'\xcc', b'\xcc',
  b'\xcc', b'\xcc', b'\x99', b'\xcc', b'\xcc', b'\x66', b'\xcc', b'\xcc', b'\x33', b'\xcc', b'\xcc', b'\x00',
  b'\xcc', b'\x99', b'\xff', b'\xcc', b'\x99', b'\xcc', b'\xcc', b'\x99', b'\x99', b'\xcc', b'\x99', b'\x66',
  b'\xcc', b'\x99', b'\x33', b'\xcc', b'\x99', b'\x00', b'\xcc', b'\x66', b'\xff', b'\xcc', b'\x66', b'\xcc',
  b'\xcc', b'\x66', b'\x99', b'\xcc', b'\x66', b'\x66', b'\xcc', b'\x66', b'\x33', b'\xcc', b'\x66', b'\x00',
  b'\xcc', b'\x33', b'\xff', b'\xcc', b'\x33', b'\xcc', b'\xcc', b'\x33', b'\x99', b'\xcc', b'\x33', b'\x66',
  b'\xcc', b'\x33', b'\x33', b'\xcc', b'\x33', b'\x00', b'\xcc', b'\x00', b'\xff', b'\xcc', b'\x00', b'\xcc',
  b'\xcc', b'\x00', b'\x99', b'\xcc', b'\x00', b'\x66', b'\xcc', b'\x00', b'\x33', b'\xcc', b'\x00', b'\x00',
  b'\x99', b'\xff', b'\xff', b'\x99', b'\xff', b'\xcc', b'\x99', b'\xff', b'\x99', b'\x99', b'\xff', b'\x66',
  b'\x99', b'\xff', b'\x33', b'\x99', b'\xff', b'\x00', b'\x99', b'\xcc', b'\xff', b'\x99', b'\xcc', b'\xcc',
  b'\x99', b'\xcc', b'\x99', b'\x99', b'\xcc', b'\x66', b'\x99', b'\xcc', b'\x33', b'\x99', b'\xcc', b'\x00',
  b'\x99', b'\x99', b'\xff', b'\x99', b'\x99', b'\xcc', b'\x99', b'\x99', b'\x99', b'\x99', b'\x99', b'\x66',
  b'\x99', b'\x99', b'\x33', b'\x99', b'\x99', b'\x00', b'\x99', b'\x66', b'\xff', b'\x99', b'\x66', b'\xcc',
  b'\x99', b'\x66', b'\x99', b'\x99', b'\x66', b'\x66', b'\x99', b'\x66', b'\x33', b'\x99', b'\x66', b'\x00',
  b'\x99', b'\x33', b'\xff', b'\x99', b'\x33', b'\xcc', b'\x99', b'\x33', b'\x99', b'\x99', b'\x33', b'\x66',
  b'\x99', b'\x33', b'\x33', b'\x99', b'\x33', b'\x00', b'\x99', b'\x00', b'\xff', b'\x99', b'\x00', b'\xcc',
  b'\x99', b'\x00', b'\x99', b'\x99', b'\x00', b'\x66', b'\x99', b'\x00', b'\x33', b'\x99', b'\x00', b'\x00',
  b'\x66', b'\xff', b'\xff', b'\x66', b'\xff', b'\xcc', b'\x66', b'\xff', b'\x99', b'\x66', b'\xff', b'\x66',
  b'\x66', b'\xff', b'\x33', b'\x66', b'\xff', b'\x00', b'\x66', b'\xcc', b'\xff', b'\x66', b'\xcc', b'\xcc',
  b'\x66', b'\xcc', b'\x99', b'\x66', b'\xcc', b'\x66', b'\x66', b'\xcc', b'\x33', b'\x66', b'\xcc', b'\x00',
  b'\x66', b'\x99', b'\xff', b'\x66', b'\x99', b'\xcc', b'\x66', b'\x99', b'\x99', b'\x66', b'\x99', b'\x66',
  b'\x66', b'\x99', b'\x33', b'\x66', b'\x99', b'\x00', b'\x66', b'\x66', b'\xff', b'\x66', b'\x66', b'\xcc',
  b'\x66', b'\x66', b'\x99', b'\x66', b'\x66', b'\x66', b'\x66', b'\x66', b'\x33', b'\x66', b'\x66', b'\x00',
  b'\x66', b'\x33', b'\xff', b'\x66', b'\x33', b'\xcc', b'\x66', b'\x33', b'\x99', b'\x66', b'\x33', b'\x66',
  b'\x66', b'\x33', b'\x33', b'\x66', b'\x33', b'\x00', b'\x66', b'\x00', b'\xff', b'\x66', b'\x00', b'\xcc',
  b'\x66', b'\x00', b'\x99', b'\x66', b'\x00', b'\x66', b'\x66', b'\x00', b'\x33', b'\x66', b'\x00', b'\x00',
  b'\x33', b'\xff', b'\xff', b'\x33', b'\xff', b'\xcc', b'\x33', b'\xff', b'\x99', b'\x33', b'\xff', b'\x66',
  b'\x33', b'\xff', b'\x33', b'\x33', b'\xff', b'\x00', b'\x33', b'\xcc', b'\xff', b'\x33', b'\xcc', b'\xcc',
  b'\x33', b'\xcc', b'\x99', b'\x33', b'\xcc', b'\x66', b'\x33', b'\xcc', b'\x33', b'\x33', b'\xcc', b'\x00',
  b'\x33', b'\x99', b'\xff', b'\x33', b'\x99', b'\xcc', b'\x33', b'\x99', b'\x99', b'\x33', b'\x99', b'\x66',
  b'\x33', b'\x99', b'\x33', b'\x33', b'\x99', b'\x00', b'\x33', b'\x66', b'\xff', b'\x33', b'\x66', b'\xcc',
  b'\x33', b'\x66', b'\x99', b'\x33', b'\x66', b'\x66', b'\x33', b'\x66', b'\x33', b'\x33', b'\x66', b'\x00',
  b'\x33', b'\x33', b'\xff', b'\x33', b'\x33', b'\xcc', b'\x33', b'\x33', b'\x99', b'\x33', b'\x33', b'\x66',
  b'\x33', b'\x33', b'\x33', b'\x33', b'\x33', b'\x00', b'\x33', b'\x00', b'\xff', b'\x33', b'\x00', b'\xcc',
  b'\x33', b'\x00', b'\x99', b'\x33', b'\x00', b'\x66', b'\x33', b'\x00', b'\x33', b'\x33', b'\x00', b'\x00',
  b'\x00', b'\xff', b'\xff', b'\x00', b'\xff', b'\xcc', b'\x00', b'\xff', b'\x99', b'\x00', b'\xff', b'\x66',
  b'\x00', b'\xff', b'\x33', b'\x00', b'\xff', b'\x00', b'\x00', b'\xcc', b'\xff', b'\x00', b'\xcc', b'\xcc',
  b'\x00', b'\xcc', b'\x99', b'\x00', b'\xcc', b'\x66', b'\x00', b'\xcc', b'\x33', b'\x00', b'\xcc', b'\x00',
  b'\x00', b'\x99', b'\xff', b'\x00', b'\x99', b'\xcc', b'\x00', b'\x99', b'\x99', b'\x00', b'\x99', b'\x66',
  b'\x00', b'\x99', b'\x33', b'\x00', b'\x99', b'\x00', b'\x00', b'\x66', b'\xff', b'\x00', b'\x66', b'\xcc',
  b'\x00', b'\x66', b'\x99', b'\x00', b'\x66', b'\x66', b'\x00', b'\x66', b'\x33', b'\x00', b'\x66', b'\x00',
  b'\x00', b'\x33', b'\xff', b'\x00', b'\x33', b'\xcc', b'\x00', b'\x33', b'\x99', b'\x00', b'\x33', b'\x66',
  b'\x00', b'\x33', b'\x33', b'\x00', b'\x33', b'\x00', b'\x00', b'\x00', b'\xff', b'\x00', b'\x00', b'\xcc',
  b'\x00', b'\x00', b'\x99', b'\x00', b'\x00', b'\x66', b'\x00', b'\x00', b'\x33', b'\xee', b'\x00', b'\x00',
  b'\xdd', b'\x00', b'\x00', b'\xbb', b'\x00', b'\x00', b'\xaa', b'\x00', b'\x00', b'\x88', b'\x00', b'\x00',
  b'\x77', b'\x00', b'\x00', b'\x55', b'\x00', b'\x00', b'\x44', b'\x00', b'\x00', b'\x22', b'\x00', b'\x00',
  b'\x11', b'\x00', b'\x00', b'\x00', b'\xee', b'\x00', b'\x00', b'\xdd', b'\x00', b'\x00', b'\xbb', b'\x00',
  b'\x00', b'\xaa', b'\x00', b'\x00', b'\x88', b'\x00', b'\x00', b'\x77', b'\x00', b'\x00', b'\x55', b'\x00',
  b'\x00', b'\x44', b'\x00', b'\x00', b'\x22', b'\x00', b'\x00', b'\x11', b'\x00', b'\x00', b'\x00', b'\xee',
  b'\x00', b'\x00', b'\xdd', b'\x00', b'\x00', b'\xbb', b'\x00', b'\x00', b'\xaa', b'\x00', b'\x00', b'\x88',
  b'\x00', b'\x00', b'\x77', b'\x00', b'\x00', b'\x55', b'\x00', b'\x00', b'\x44', b'\x00', b'\x00', b'\x22',
  b'\x00', b'\x00', b'\x11', b'\xee', b'\xee', b'\xee', b'\xdd', b'\xdd', b'\xdd', b'\xbb', b'\xbb', b'\xbb',
  b'\xaa', b'\xaa', b'\xaa', b'\x88', b'\x88', b'\x88', b'\x77', b'\x77', b'\x77', b'\x55', b'\x55', b'\x55',
  b'\x44', b'\x44', b'\x44', b'\x22', b'\x22', b'\x22', b'\x11', b'\x11', b'\x11', b'\x00', b'\x00', b'\x00',
]

///|
/// `ff_get_qtpalette`, with `depth` and `color_table_id` already read from
/// the sample description (offsets 82 and 84 of the entry) and `r` pointing
/// at offset 86, the start of an inline colour table. Returns the effective
/// `bits_per_coded_sample` (masked with 0x1F when a palette is present) and
/// the 256-entry packed RGB palette.
fn mov_read_qtpalette(
  depth : Int,
  color_table_id : Int,
  codec : String,
  r : AvioContext,
) -> (Int, Bytes?) {
  let bit_depth = depth & 0x1F
  let greyscale = (depth & 0x20) != 0
  if greyscale && codec == "cinepak" {
    return (depth, None)
  }
  if bit_depth == 1 || bit_depth == 2 || bit_depth == 4 || bit_depth == 8 {
    let out = Array::make(768, b'\x00')
    if greyscale && bit_depth > 1 && color_table_id != 0 {
      // Greyscale ramp computed from the color count, as in qtpalette.c.
      let color_count = 1 << bit_depth
      let color_dec = 256 / (color_count - 1)
      let mut color_index = 255
      for i in 0..<color_count {
        let v = color_index.to_byte()
        out[i * 3] = v
        out[i * 3 + 1] = v
        out[i * 3 + 2] = v
        color_index -= color_dec
        if color_index < 0 {
          color_index = 0
        }
      }
    } else if color_table_id != 0 {
      // Non-zero table id selects the default Macintosh palette.
      let color_count = 1 << bit_depth
      let table = match bit_depth {
        1 => qt_default_palette_2
        2 => qt_default_palette_4
        4 => qt_default_palette_16
        _ => qt_default_palette_256
      }
      for i in 0..<(color_count * 3) {
        out[i] = table[i]
      }
    } else {
      // Inline colour table: seed, flags, last index, then 8-byte entries
      // (index, 16-bit R, 16-bit G, 16-bit B); the top byte is kept.
      let color_start = r.avio_rb32()
      let _ = r.avio_rb16()
      let color_end = r.avio_rb16()
      if color_start <= 255U && color_end <= 255U {
        let start = color_start.reinterpret_as_int()
        let end = color_end.reinterpret_as_int()
        let mut i = start
        while i <= end {
          let _ = r.avio_skip(2L)
          let red = r.avio_r8().to_int()
          let _ = r.avio_r8()
          let green = r.avio_r8().to_int()
          let _ = r.avio_r8()
          let blue = r.avio_r8().to_int()
          let _ = r.avio_r8()
          out[i * 3] = red.to_byte()
          out[i * 3 + 1] = green.to_byte()
          out[i * 3 + 2] = blue.to_byte()
          i += 1
        }
      }
    }
    return (depth & 0x1F, Some(Bytes::from_array(out)))
  }
  (depth, None)
}
