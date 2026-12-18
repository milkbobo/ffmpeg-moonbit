///|
/// Minimal ISO BMFF (MP4/MOV) video demuxer for the restricted package:
/// locates a video sample entry in `moov/trak/mdia/minf/stbl/stsd`, reads
/// its dimensions, depth and QuickTime palette, resolves the sample table
/// (`stsc`/`stsz`/`stco`/`co64`) into file byte ranges and decodes the
/// sample packets with the restricted legacy video decoders
/// (QuickTime Animation, Cinepak and Microsoft Video 1).

///|
/// Default Macintosh palettes from FFmpeg `libavformat/qtpalette.c`, used
/// when a QuickTime sample description selects a non-zero color table id.
let mov_default_palette_2 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\x00', b'\x00', b'\x00',
]

///|
let mov_default_palette_4 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\xac', b'\xac', b'\xac', b'\x55', b'\x55', b'\x55', b'\x00', b'\x00', b'\x00',
]

///|
let mov_default_palette_16 : Array[Byte] = [
  b'\xff', b'\xff', b'\xff', b'\xfc', b'\xf3', b'\x05', b'\xff', b'\x64', b'\x02', b'\xdd', b'\x08', b'\x06',
  b'\xf2', b'\x08', b'\x84', b'\x46', b'\x00', b'\xa5', b'\x00', b'\x00', b'\xd4', b'\x02', b'\xab', b'\xea',
  b'\x1f', b'\xb7', b'\x14', b'\x00', b'\x64', b'\x11', b'\x56', b'\x2c', b'\x05', b'\x90', b'\x71', b'\x3a',
  b'\xc0', b'\xc0', b'\xc0', b'\x80', b'\x80', b'\x80', b'\x40', b'\x40', b'\x40', b'\x00', b'\x00', b'\x00',
]

///|
let mov_default_palette_256 : Array[Byte] = [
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
/// Map a QuickTime video sample-entry fourcc to the restricted legacy codec
/// name (`qtrle`, `cinepak` or `msvideo1`).
fn mov_video_codec(format : String) -> String? {
  match format {
    "rle " => Some("qtrle")
    "cvid" => Some("cinepak")
    "MSVC" | "msvc" => Some("msvideo1")
    "rpza" | "RPZA" => Some("rpza")
    "smc " | "SMC " => Some("smc")
    "8BPS" | "8bps" => Some("8bps")
    _ => None
  }
}

///|
/// Build the 256-entry RGB palette of a VisualSampleEntry. Mirrors FFmpeg
/// `ff_get_qtpalette`: indexed depths 1/2/4/8 return a 768-byte palette (the
/// grey ramp, a default Macintosh palette, or an inline colour table), while
/// larger depths return `None`.
fn mov_video_palette(
  data : Bytes,
  start : Int,
  end : Int,
  depth : Int,
  color_table_id : Int,
  codec : String,
) -> Bytes? raise {
  let bit_depth = depth & 0x1F
  let greyscale = (depth & 0x20) != 0
  if greyscale && codec == "cinepak" {
    return None
  }
  if bit_depth == 1 || bit_depth == 2 || bit_depth == 4 || bit_depth == 8 {
    let out = Array::make(768, b'\x00')
    if greyscale && bit_depth > 1 && color_table_id != 0 {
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
      let color_count = 1 << bit_depth
      let table = match bit_depth {
        1 => mov_default_palette_2
        2 => mov_default_palette_4
        4 => mov_default_palette_16
        _ => mov_default_palette_256
      }
      for i in 0..<(color_count * 3) {
        out[i] = table[i]
      }
    } else {
      guard start + 8 <= end else {
        fail("restricted: truncated MOV color table")
      }
      let color_start = mov_be32(data, start)
      let color_end = mov_be16(data, start + 6)
      if color_start >= 0 && color_start <= 255 &&
        color_end >= 0 && color_end <= 255 {
        let count = if color_end >= color_start {
          color_end - color_start + 1
        } else {
          0
        }
        let mut pos = start + 8
        guard pos + count * 8 <= end else {
          fail("restricted: truncated MOV color table entries")
        }
        let mut i = color_start
        while i <= color_end {
          out[i * 3] = data[pos + 2]
          out[i * 3 + 1] = data[pos + 4]
          out[i * 3 + 2] = data[pos + 6]
          pos += 8
          i += 1
        }
      }
    }
    return Some(Bytes::from_array(out))
  }
  None
}

///|
/// Parse the first sample entry of a video `stsd` box. Returns
/// `(fourcc, width, height, depth, palette)`.
fn mov_video_sample_entry(
  data : Bytes,
  stsd_start : Int,
  stsd_end : Int,
) -> (String, Int, Int, Int, Bytes?) raise {
  guard stsd_start + 8 <= stsd_end else {
    fail("restricted: truncated MP4 stsd box")
  }
  let count = mov_be32(data, stsd_start + 4)
  guard count > 0 else {
    fail("restricted: MP4 video track has no sample description")
  }
  let entry = stsd_start + 8
  guard entry + 86 <= stsd_end else {
    fail("restricted: truncated MP4 video sample entry")
  }
  let entry_size = mov_be32(data, entry)
  guard entry_size >= 86 && entry + entry_size <= stsd_end else {
    fail("restricted: invalid MP4 video sample entry size")
  }
  let format = mov_tag(data, entry + 4)
  let width = mov_be16(data, entry + 32)
  let height = mov_be16(data, entry + 34)
  let depth = mov_be16(data, entry + 82)
  let color_table_id = mov_be16(data, entry + 84)
  let codec = match mov_video_codec(format) {
    Some(c) => c
    None => ""
  }
  let palette = mov_video_palette(
    data, entry + 86, entry + entry_size, depth, color_table_id, codec,
  )
  (format, width, height, depth, palette)
}

///|
/// Resolve the `stsz`/`stsc`/`stco`/`co64` sample tables of a track into
/// `(file_offset, byte_size)` pairs.
fn mov_video_samples(
  data : Bytes,
  stbl_start : Int,
  stbl_end : Int,
) -> Array[(Int, Int)] raise {
  let stsz = match mov_child(data, stbl_start, stbl_end, "stsz") {
    Some(v) => v
    None => fail("restricted: MP4 video track has no stsz box")
  }
  let (sample_count, fixed_size, sizes) = mov_parse_stsz(data, stsz.0, stsz.1)
  guard sample_count > 0 else {
    fail("restricted: MP4 video track has no samples")
  }
  let stsc_box = match mov_child(data, stbl_start, stbl_end, "stsc") {
    Some(v) => v
    None => fail("restricted: MP4 video track has no stsc box")
  }
  let stsc = mov_parse_stsc(data, stsc_box.0, stsc_box.1)
  guard !stsc.is_empty() else {
    fail("restricted: MP4 video track has an empty stsc table")
  }
  let chunk_offsets = match mov_child(data, stbl_start, stbl_end, "stco") {
    Some(v) => mov_parse_stco(data, v.0, v.1, false)
    None =>
      match mov_child(data, stbl_start, stbl_end, "co64") {
        Some(v) => mov_parse_stco(data, v.0, v.1, true)
        None => fail("restricted: MP4 video track has no stco/co64 box")
      }
  }
  guard !chunk_offsets.is_empty() else {
    fail("restricted: MP4 video track has no chunks")
  }
  let samples : Array[(Int, Int)] = []
  let mut sample_idx = 0
  let mut entry_idx = 0
  for chunk_i in 0..<chunk_offsets.length() {
    let chunk_no = chunk_i + 1
    while entry_idx + 1 < stsc.length() && stsc[entry_idx + 1].0 <= chunk_no {
      entry_idx += 1
    }
    let spc = stsc[entry_idx].1
    guard spc >= 0 && spc <= sample_count else {
      fail("restricted: invalid MP4 samples-per-chunk value")
    }
    let mut off = chunk_offsets[chunk_i]
    for _ in 0..<spc {
      if sample_idx >= sample_count {
        break
      }
      let size = if fixed_size > 0 { fixed_size } else { sizes[sample_idx] }
      guard size >= 0 && off + size <= data.length() else {
        fail("restricted: MP4 sample exceeds file bounds")
      }
      samples.push((off, size))
      off += size
      sample_idx += 1
    }
  }
  guard sample_idx == sample_count else {
    fail("restricted: MP4 sample table does not cover all samples")
  }
  samples
}

///|
/// A video track resolved from a single MP4/MOV file.
priv struct MovVideoTrack {
  codec : String
  width : Int
  height : Int
  depth : Int
  palette : Bytes?
  samples : Array[(Int, Int)]
}

///|
/// First sample-entry fourcc of an `stsd` box.
fn mov_stsd_entry_format(
  data : Bytes,
  stsd_start : Int,
  stsd_end : Int,
) -> String? raise {
  guard stsd_start + 8 <= stsd_end else {
    fail("restricted: truncated MP4 stsd box")
  }
  let count = mov_be32(data, stsd_start + 4)
  guard count > 0 else {
    fail("restricted: MP4 track has no sample description")
  }
  let entry = stsd_start + 8
  guard entry + 8 <= stsd_end else {
    fail("restricted: truncated MP4 sample entry")
  }
  let entry_size = mov_be32(data, entry)
  guard entry_size >= 8 && entry + entry_size <= stsd_end else {
    fail("restricted: invalid MP4 sample entry size")
  }
  Some(mov_tag(data, entry + 4))
}

///|
/// Find the first video track in `moov` whose sample-entry fourcc is one of
/// the supported legacy codecs.
fn mov_find_video_track(data : Bytes) -> MovVideoTrack raise {
  let top = mov_boxes(data, 0, data.length())
  let mut moov : (Int, Int)? = None
  for (tag, start, end) in top {
    if tag == "moov" {
      moov = Some((start, end))
      break
    }
  }
  guard moov is Some((ms, me)) else {
    fail("restricted: MP4 container has no moov box")
  }
  for (tag, start, end) in mov_boxes(data, ms, me) {
    if tag == "trak" {
      let mdia = mov_child(data, start, end, "mdia")
      if mdia is Some(md) {
        let minf = mov_child(data, md.0, md.1, "minf")
        if minf is Some(mi) {
          let stbl = mov_child(data, mi.0, mi.1, "stbl")
          if stbl is Some(sb) {
            let stsd = mov_child(data, sb.0, sb.1, "stsd")
            if stsd is Some(sd) {
              match mov_stsd_entry_format(data, sd.0, sd.1) {
                Some(format) =>
                  match mov_video_codec(format) {
                    Some(codec) => {
                      let (_, width, height, depth, palette) = mov_video_sample_entry(
                        data, sd.0, sd.1,
                      )
                      guard width > 0 && height > 0 else {
                        fail(
                          "restricted: MP4 video track has invalid dimensions",
                        )
                      }
                      let samples = mov_video_samples(data, sb.0, sb.1)
                      guard !samples.is_empty() else {
                        fail("restricted: MP4 video track has no samples")
                      }
                      return {
                        codec,
                        width,
                        height,
                        depth,
                        palette,
                        samples,
                      }
                    }
                    None => ()
                  }
                None => ()
              }
            }
          }
        }
      }
    }
  }
  fail("restricted: MP4 container has no supported video track")
}

///|
fn mov_push_frames(
  frames : Array[Bytes],
  decoded : Array[@legacy.LegacyFrame],
) -> Unit {
  for frame in decoded {
    frames.push(frame.data)
  }
}

///|
/// Decode every video frame of a QuickTime/MOV (or MP4) file whose track is
/// QuickTime Animation (`rle `, 1/2/4/8/16/24/32-bit), Cinepak (`cvid`),
/// Microsoft Video 1 (`MSVC`), QuickTime Video RPZA (`rpza`), QuickTime
/// Graphics SMC (`smc `) or QuickTime Planar RGB (`8BPS`). Returns the
/// summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and packed RGB24 frames.
pub fn mov_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let track = mov_find_video_track(data)
  let frames : Array[Bytes] = []
  let depth = track.depth
  if track.codec == "qtrle" {
    guard depth == 1 ||
      depth == 2 ||
      depth == 4 ||
      depth == 8 ||
      depth == 33 ||
      depth == 34 ||
      depth == 36 ||
      depth == 40 ||
      depth == 16 ||
      depth == 24 ||
      depth == 32 else {
      fail("restricted: unsupported MOV QTRLE depth \{depth}")
    }
    let decoder = @legacy.QtrleDecoder::new(
      track.width,
      track.height,
      bits_per_pixel=depth,
      palette=track.palette,
    )
    for (off, size) in track.samples {
      mov_push_frames(frames, decoder.decode(data[off:off + size].to_owned()))
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MOV QTRLE decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "cinepak" {
    let bit_depth = depth & 0x1F
    let decoder = if bit_depth == 8 {
      @legacy.CinepakDecoder::new_palette(
        track.width,
        track.height,
        palette=track.palette,
      )
    } else {
      @legacy.CinepakDecoder::new(track.width, track.height)
    }
    for (off, size) in track.samples {
      mov_push_frames(
        frames,
        decoder.decode(data[off:off + size].to_owned()),
      )
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MOV Cinepak decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "msvideo1" {
    let bit_depth = depth & 0x1F
    let bpp = if bit_depth == 8 {
      8
    } else if bit_depth == 16 || depth == 16 {
      16
    } else {
      fail("restricted: unsupported MOV MSVideo1 depth \{depth}")
    }
    let decoder = @legacy.Msvideo1Decoder::new(
      track.width,
      track.height,
      bits_per_pixel=bpp,
      palette=track.palette,
    )
    for (off, size) in track.samples {
      mov_push_frames(
        frames,
        decoder.decode(data[off:off + size].to_owned()),
      )
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MOV MSVideo1 decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "rpza" {
    let decoder = @legacy.RpzaDecoder::new(track.width, track.height)
    for (off, size) in track.samples {
      mov_push_frames(
        frames,
        decoder.decode(data[off:off + size].to_owned()),
      )
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MOV RPZA decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "smc" {
    let decoder = @legacy.SmcDecoder::new(
      track.width, track.height, palette=track.palette,
    )
    for (off, size) in track.samples {
      mov_push_frames(
        frames,
        decoder.decode(data[off:off + size].to_owned()),
      )
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MOV SMC decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "8bps" {
    let bit_depth = depth & 0x1F
    let bpp = if bit_depth == 8 || bit_depth == 24 || bit_depth == 32 {
      bit_depth
    } else if bit_depth == 0 {
      24
    } else {
      fail("restricted: unsupported MOV 8BPS depth \{depth}")
    }
    let decoder = @legacy.EightBpsDecoder::new(
      track.width,
      track.height,
      bits_per_pixel=bpp,
      palette=track.palette,
    )
    for (off, size) in track.samples {
      mov_push_frames(
        frames,
        decoder.decode(data[off:off + size].to_owned()),
      )
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MOV 8BPS decoding produced \{decoder.error_count()} errors",
      )
    }
  } else {
    fail("restricted: unsupported MOV video codec \{track.codec}")
  }
  guard !frames.is_empty() else {
    fail("restricted: MOV video track has no decoded frames")
  }
  let info : Json = {
    "format": "mov",
    "codec": track.codec,
    "width": track.width,
    "height": track.height,
    "pixel_format": "rgb24",
    "frame_count": frames.length(),
  }
  (info, frames)
}
