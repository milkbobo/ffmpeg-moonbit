///|
/// MoonBit port of the FFmpeg 9.0.3 AVI demuxer (`libavformat/avidec.c`),
/// focused on audio streams inside RIFF AVI / AVIX containers.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// MPEG video tags are based on FFmpeg n9.0.3 `libavformat/riff.c`.
/// Copyright (c) 2000 Fabrice Bellard.
/// Licensed under the GNU Lesser General Public License, version 2.1 or
/// later. Distributed without any warranty, including merchantability or
/// fitness for a particular purpose. See LICENSE.md.
/// The MoonBit port adds MPEG video picture framing to AVI playback (2026-12-08).

///|
/// Stream kind declared by an AVI `strh` chunk.
#derive(Eq)
pub(all) enum AviStreamType {
  Video
  Audio
  Subtitle
  Data
  Unknown
}

///|
pub extend AviStreamType with Eq::{not_equal, equal}

///|
/// One stream parsed from a `strl` list (`strh` + `strf` + optional `strd`).
pub struct AviTrack {
  index : Int32
  stream_type : AviStreamType
  handler : UInt32
  scale : UInt32
  rate : UInt32
  sample_size : Int32
  dshow_block_align : Int32
  start : Int64
  nb_frames : UInt32
  duration : Int64
  codec : String
  codec_tag : UInt32
  audio : WavFormat?
  width : Int32
  height : Int32
  /// `biBitCount` from the BITMAPINFOHEADER (0 for non-video tracks).
  bits_per_coded_sample : Int32
  /// Packed 256-entry RGB palette extracted from the BITMAPINFOHEADER
  /// extra bytes when `bits_per_coded_sample <= 8`.
  palette : Bytes?
  extradata : Bytes
  tags : Array[(String, String)]
}

///|
/// One demuxed AVI packet. `pos` is the payload byte offset inside the file
/// buffer (matching `AVPacket.pos` after the 8-byte chunk header).
pub struct AviPacket {
  stream_index : Int32
  pos : Int64
  size : Int32
  pts : Int64
  dts : Int64
  duration : Int32
  is_keyframe : Bool
}

///|
/// An opened AVI container with its stream table, metadata tags and packets.
pub struct AviDemux {
  tracks : Array[AviTrack]
  packets : Array[AviPacket]
  tags : Array[(String, String)]
  is_odml : Bool
  non_interleaved : Bool
  movi_offset : Int64
  movi_end : Int64
}

///|
/// Extract a packet's payload bytes from the input buffer.
pub fn AviDemux::packet_data(
  self : AviDemux,
  data : Bytes,
  packet : AviPacket,
) -> Result[Bytes, String] {
  ignore(self)
  let start = packet.pos
  let size = packet.size.to_int64()
  guard start >= 0L && size >= 0L && start <= data.length().to_int64() - size else {
    return Err("avi: packet extends past end of file")
  }
  Ok(data[start.to_int():(start + size).to_int()].to_owned())
}

///|
priv struct AviIndexEntry {
  pos : Int64
  timestamp : Int64
  size : Int32
  keyframe : Bool
}

///|
priv struct AviStreamState {
  mut stream_type : AviStreamType
  handler : UInt32
  scale : UInt32
  rate : UInt32
  mut sample_size : Int32
  mut dshow_block_align : Int32
  mut cum_len : Int64
  mut frame_offset : Int64
  nb_frames : UInt32
  duration : Int64
  mut codec : String
  mut codec_tag : UInt32
  mut audio : WavFormat?
  mut width : Int32
  mut height : Int32
  mut bits_per_coded_sample : Int32
  mut palette : Bytes?
  mut extradata : Bytes
  tags : Array[(String, String)]
  mut remaining : Int32
  mut packet_size : Int32
  mut prefix : Int32
  mut prefix_count : Int32
  index_entries : Array[AviIndexEntry]
  mut bit_rate : Int64
}

///|
fn avi_u8(data : Bytes, pos : Int64) -> Int32 {
  if pos < 0L || pos >= data.length().to_int64() {
    return 0
  }
  data[pos.to_int()].to_int()
}

///|
fn avi_le16(data : Bytes, pos : Int64) -> Int32 {
  avi_u8(data, pos) | (avi_u8(data, pos + 1L) << 8)
}

///|
fn avi_le32_u(data : Bytes, pos : Int64) -> UInt32 {
  avi_u8(data, pos).reinterpret_as_uint() |
  (avi_u8(data, pos + 1L).reinterpret_as_uint() << 8) |
  (avi_u8(data, pos + 2L).reinterpret_as_uint() << 16) |
  (avi_u8(data, pos + 3L).reinterpret_as_uint() << 24)
}

///|
fn avi_le32_i64(data : Bytes, pos : Int64) -> Int64 {
  avi_le32_u(data, pos).to_uint64().reinterpret_as_int64()
}

///|
fn avi_le64(data : Bytes, pos : Int64) -> Int64 {
  let lo = avi_le32_u(data, pos).to_uint64()
  let hi = avi_le32_u(data, pos + 4L).to_uint64()
  ((hi << 32) | lo).reinterpret_as_int64()
}

///|
fn avi_mktag(a : Int32, b : Int32, c : Int32, d : Int32) -> UInt32 {
  a.reinterpret_as_uint() |
  (b.reinterpret_as_uint() << 8) |
  (c.reinterpret_as_uint() << 16) |
  (d.reinterpret_as_uint() << 24)
}

///|
fn avi_fourcc_str(tag : UInt32) -> String {
  let chars : Array[Char] = [
    (tag & 0xFFU).reinterpret_as_int().unsafe_to_char(),
    ((tag >> 8) & 0xFFU).reinterpret_as_int().unsafe_to_char(),
    ((tag >> 16) & 0xFFU).reinterpret_as_int().unsafe_to_char(),
    ((tag >> 24) & 0xFFU).reinterpret_as_int().unsafe_to_char(),
  ]
  String::from_array(chars[:])
}

///|
/// `avi_headers` from `avidec.c`.
fn avi_matches_header(data : Bytes) -> Bool {
  if data.length() < 12 {
    return false
  }
  let head = avi_le32_u(data, 0L)
  let form = avi_le32_u(data, 8L)
  if head == avi_mktag(0x52, 0x49, 0x46, 0x46) {
    // "RIFF" + "AVI " | "AVIX" | "AVI\x19" | "AMV "
    form == avi_mktag(0x41, 0x56, 0x49, 0x20) ||
    form == avi_mktag(0x41, 0x56, 0x49, 0x58) ||
    form == avi_mktag(0x41, 0x56, 0x49, 0x19) ||
    form == avi_mktag(0x41, 0x4D, 0x56, 0x20)
  } else {
    // "ON2 " + "ON2f"
    head == avi_mktag(0x4F, 0x4E, 0x32, 0x20) &&
    form == avi_mktag(0x4F, 0x4E, 0x32, 0x66)
  }
}

///|
/// `avi_probe` (`avidec.c`).
pub fn av_avi_probe(data : Bytes) -> Bool {
  avi_matches_header(data)
}

///|
fn avi_get_duration(ast : AviStreamState, len : Int32) -> Int64 {
  if ast.sample_size != 0 {
    len.to_int64()
  } else if ast.dshow_block_align != 0 {
    let ba = ast.dshow_block_align.to_int64()
    (len.to_int64() + ba - 1L) / ba
  } else {
    1L
  }
}

///|
fn avi_video_codec_name(tag : UInt32) -> String {
  if tag == 1U || tag == 2U {
    return "msrle"
  }
  let s = avi_fourcc_str(tag)
  match s {
    "H264" | "h264" | "X264" | "x264" | "avc1" | "AVC1" => "h264"
    "HEVC" | "hevc" | "H265" | "h265" => "hevc"
    "MJPG" | "mjpg" | "JPEG" | "jpeg" => "mjpeg"
    "VP90" | "vp09" => "vp9"
    "AV01" | "av01" => "av1"
    "MPNG" | "PNG " => "png"
    "H261" | "h261" => "h261"
    "H263" | "h263" | "M263" | "m263" | "U263" | "u263" | "L263" |
    "l263" | "S263" | "s263" | "D263" | "d263" | "i263" | "I263" =>
      "h263"
    "FLV1" | "flv1" => "flv1"
    "CVID" | "cvid" => "cinepak"
   "RLE " | "rle " => "qtrle"
   "RPZA" | "rpza" => "rpza"
   "SMC " | "smc " | "SMC" | "smc" => "smc"
    "mrle" | "MRLE" => "msrle"
    "msvc" | "MSVC" | "cram" | "CRAM" | "wham" | "WHAM" => "msvideo1"
    "tscc" | "TSCC" => "camtasia"
    "8BPS" | "8bps" => "8bps"
    "WMV1" | "wmv1" => "wmv1"
    "WMV2" | "wmv2" | "GXVE" | "gxve" => "wmv2"
    "RV10" | "rv10" => "rv10"
    "RV20" | "rv20" => "rv20"
    "RV30" | "rv30" => "rv30"
    "RV40" | "rv40" => "rv40"
    "MPG4" | "mpg4" | "MP41" | "mp41" => "msmpeg4v1"
    "MP42" | "mp42" | "DIV2" | "div2" => "msmpeg4v2"
    "MP43" | "mp43" | "DIV3" | "div3" | "DIV4" | "div4" | "DIV5" |
    "div5" | "DIV6" | "div6" | "MPG3" | "mpg3" | "DVX3" | "dvx3" |
    "AP41" | "ap41" | "COL1" | "col1" | "COL0" | "col0" | "3IVD" |
    "3ivd" => "msmpeg4v3"
   "FMP4" | "XVID" | "xvid" | "DIVX" | "DX50" => "mpeg4"
    "VP31" | "VP30" | "vp31" | "vp30" => "vp3"
    "theo" | "THEO" => "theora"
    "dvsd" | "DVSD" | "dvhd" | "DVHD" | "dvh1" | "DVH1" | "dvsl" |
    "DVSL" | "dv25" | "DV25" | "dv50" | "DV50" | "cdvc" | "CDVC" |
    "CDVH" | "CDV5" | "dvc " | "DVC " | "dvcs" | "DVCS" | "dvis" |
    "DVIS" | "pdvc" | "PDVC" | "SL25" | "SLDV" | "AVd1" => "dvvideo"
    "mpg1" | "MPG1" | "PIM1" => "mpeg1video"
    "mpg2" | "MPG2" | "MPEG" | "PIM2" | "EM2V" | "mpgv" => "mpeg2video"
    "I420" | "IYUV" | "YV12" | "YUY2" | "UYVY" => "rawvideo"
    "ULRG" | "ULRA" | "ULY0" | "ULY2" | "ULY4" | "ULH0" | "ULH2" | "ULH4" |
    "UQY0" | "UQY2" | "UQRG" | "UQRA" | "UMY2" | "UMH2" | "UMY4" | "UMH4" |
    "UMRG" | "UMRA" => "utvideo"
    "HFYU" | "FFVH" => "huffyuv"
    _ => s
  }
}

///|
/// `avi_metadata_conv` + `ff_riff_info_conv` read direction.
fn avi_metadata_key(raw_key : String) -> String {
  match raw_key {
    "strn" | "inam" | "INAM" => "title"
    "isbj" => "subject"
    "iart" => "artist"
    "icop" => "copyright"
    "icmt" => "comment"
    "ignr" => "genre"
    "iprd" => "product"
    "isft" | "ISFT" => "software"
    _ => wav_info_key(raw_key)
  }
}

///|
fn avi_read_cstr(data : Bytes, start : Int64, size : Int64) -> String {
  let end_limit = if start + size > data.length().to_int64() {
    data.length().to_int64()
  } else {
    start + size
  }
  let bytes : Array[Byte] = []
  let mut p = start
  while p < end_limit {
    let b = data[p.to_int()]
    if b == b'\x00' {
      break
    }
    bytes.push(b)
    p = p + 1L
  }
  utf8_to_string(bytes)
}

///|
/// Parse a RIFF `LIST`/`INFO` body (after the `"INFO"` 4CC) into `tags`.
fn avi_read_riff_info(
  data : Bytes,
  start : Int64,
  body_len : Int64,
  tags : Array[(String, String)],
) -> Unit {
  let end = if start + body_len > data.length().to_int64() {
    data.length().to_int64()
  } else {
    start + body_len
  }
  let mut pos = start
  while pos + 8L <= end {
    let id = avi_fourcc_str(avi_le32_u(data, pos))
    let size = avi_le32_i64(data, pos + 4L)
    pos = pos + 8L
    if size < 0L || pos + size > end {
      break
    }
    let value = avi_read_cstr(data, pos, size)
    if value != "" {
      tags.push((avi_metadata_key(id), value))
    }
    pos = pos + size + (size & 1L)
  }
}

///|
/// `av_add_index_entry` equivalent keeping entries ordered by timestamp.
fn avi_add_index_entry(
  entries : Array[AviIndexEntry],
  pos : Int64,
  timestamp : Int64,
  size : Int32,
  keyframe : Bool,
) -> Unit {
  let entry : AviIndexEntry = { pos, timestamp, size, keyframe, }
  let n = entries.length()
  if n == 0 || entries[n - 1].timestamp < timestamp {
    entries.push(entry)
    return
  }
  // Binary search insertion point (matching FFmpeg's ff_add_index_entry).
  let mut lo = 0
  let mut hi = n
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if entries[mid].timestamp < timestamp {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  if lo < n && entries[lo].timestamp == timestamp {
    entries[lo] = entry
  } else {
    entries.insert(lo, entry)
  }
}

///|
/// `av_index_search_timestamp` equivalent (forward or backward).
fn avi_search_index(
  entries : Array[AviIndexEntry],
  wanted_ts : Int64,
  backward : Bool,
) -> Int32 {
  let n = entries.length()
  if n == 0 {
    return -1
  }
  let mut lo = -1
  let mut hi = n
  while hi - lo > 1 {
    let mid = lo + (hi - lo) / 2
    let ts = entries[mid].timestamp
    if ts >= wanted_ts {
      hi = mid
    }
    if ts <= wanted_ts {
      lo = mid
    }
  }
  let mut m = if backward { lo } else { hi }
  if m < 0 {
    m = 0
  }
  if m >= n {
    return -1
  }
  m
}

///|
priv struct AviCtx {
  data : Bytes
  mut pos : Int64
  io_fsize : Int64
  fsize : Int64
  mut movi_list : Int64
  mut movi_end : Int64
  mut last_pkt_pos : Int64
  mut index_loaded : Int32
  mut is_odml : Bool
  mut non_interleaved : Bool
  mut stream_index : Int32
  mut odml_depth : Int32
  mut odml_read : Int64
  mut odml_max_pos : Int64
  mut dts_max : Int64
  streams : Array[AviStreamState]
  tags : Array[(String, String)]
}

///|
fn avi_tag4(s : String) -> UInt32 {
  avi_mktag(s[0].to_int(), s[1].to_int(), s[2].to_int(), s[3].to_int())
}

///|
fn avi_get_stream_idx(d0 : Int32, d1 : Int32) -> Int32 {
  if d0 >= 48 && d0 <= 57 && d1 >= 48 && d1 <= 57 {
    (d0 - 48) * 10 + (d1 - 48)
  } else {
    100
  }
}

///|
fn avi_rescale_to_us(
  ts : Int64,
  scale : UInt32,
  rate : UInt32,
  div : Int32,
) -> Int64 {
  let d = if div > 1 { div.to_int64() } else { 1L }
  let num = scale.to_uint64().reinterpret_as_int64()
  let den = rate.to_uint64().reinterpret_as_int64()
  if num <= 0L || den <= 0L {
    return 0L
  }
  @libavutil.av_rescale_q(
    ts,
    @libavutil.av_make_q(num.to_int(), den.to_int()),
    @libavutil.av_make_q(d.to_int(), 1000000),
  )
}

///|
/// `read_odml_index` (`avidec.c`).
fn avi_read_odml_index(ctx : AviCtx, frame_num : Int64) -> Result[Unit, String] {
  let data = ctx.data
  let mut p = ctx.pos
  if p + 24L > ctx.io_fsize {
    return Err("avi: truncated odml index")
  }
  let longs_per_entry = avi_le16(data, p)
  let index_sub_type = avi_u8(data, p + 2L)
  let index_type = avi_u8(data, p + 3L)
  let entries_in_use = avi_le32_u(data, p + 4L).reinterpret_as_int()
  let chunk_id = avi_le32_u(data, p + 8L)
  let mut base = avi_le64(data, p + 12L)
  p = p + 24L // includes 4-byte reserved field
  let stream_id = ((chunk_id & 0xFFU).reinterpret_as_int() - 48) * 10 +
    (((chunk_id >> 8) & 0xFFU).reinterpret_as_int() - 48)
  if stream_id < 0 || stream_id >= ctx.streams.length() {
    return Err("avi: invalid odml stream id")
  }
  if index_sub_type != 0 || entries_in_use < 0 {
    return Err("avi: invalid odml index header")
  }
  if (index_type != 0 && longs_per_entry != 2) || index_type > 1 {
    return Err("avi: unsupported odml index type")
  }
  if ctx.fsize > 0L && base >= ctx.fsize {
    let lo = base & 0xFFFFFFFFL
    if base >> 32 == lo && lo < ctx.fsize && ctx.fsize <= 0xFFFFFFFFL {
      base = lo
    } else {
      return Err("avi: invalid odml base offset")
    }
  }
  let ast = ctx.streams[stream_id]
  let mut last_pos = -1L
  let mut cur_frame = frame_num
  for _ in 0..<entries_in_use {
    if p > ctx.odml_max_pos {
      ctx.odml_max_pos = p
    }
    if ctx.odml_read > ctx.odml_max_pos {
      return Err("avi: odml index loop detected")
    }
    if index_type != 0 {
      if p + 8L > ctx.io_fsize {
        return Err("avi: truncated odml standard index")
      }
      let pos = avi_le32_i64(data, p) + base - 8L
      let raw_len = avi_le32_u(data, p + 4L).reinterpret_as_int()
      p = p + 8L
      ctx.odml_read = ctx.odml_read + 8L
      let key = raw_len >= 0
      let len = raw_len & 0x7FFFFFFF
      if last_pos == pos || pos == base - 8L {
        ctx.non_interleaved = true
      }
      if last_pos != pos && len != 0 {
        avi_add_index_entry(ast.index_entries, pos, ast.cum_len, len, key)
      }
      ast.cum_len = ast.cum_len + avi_get_duration(ast, len)
      last_pos = pos
    } else {
      if p + 16L > ctx.io_fsize {
        return Err("avi: truncated odml super index")
      }
      let offset = avi_le64(data, p)
      let duration = avi_le32_i64(data, p + 12L)
      p = p + 16L
      ctx.odml_read = ctx.odml_read + 16L
      if offset < 0L || offset + 8L > ctx.io_fsize {
        return Err("avi: invalid odml sub-index offset")
      }
      if ctx.odml_depth > 1000 {
        return Err("avi: odml index nested too deeply")
      }
      let saved = p
      ctx.pos = offset + 8L
      ctx.odml_depth = ctx.odml_depth + 1
      let res = avi_read_odml_index(ctx, cur_frame)
      ctx.odml_depth = ctx.odml_depth - 1
      ctx.pos = saved
      cur_frame = cur_frame + duration
      match res {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  ctx.pos = p
  ctx.index_loaded = 2
  Ok(())
}

///|
/// `avi_sync` (`avidec.c`): scan forward for the next `##dc`/`##db`/`##wb`
/// chunk inside `movi` (and across any `LIST rec ` or `AVIX` continuation).
fn avi_sync(ctx : AviCtx, exit_early : Bool) -> Bool {
  let data = ctx.data
  let nb_streams = ctx.streams.length()
  let d : Array[Int32] = Array::make(8, -1)
  while true {
    for k in 0..<8 {
      d[k] = -1
    }
    let sync = ctx.pos
    let mut i = sync
    let mut restart = false
    while ctx.pos < ctx.io_fsize {
      for j in 0..<7 {
        d[j] = d[j + 1]
      }
      d[7] = data[ctx.pos.to_int()].to_int()
      ctx.pos = ctx.pos + 1L
      let size = d[4].to_int64() +
        (d[5].to_int64() << 8) +
        (d[6].to_int64() << 16) +
        (d[7].to_int64() << 24)
      let n2 = avi_get_stream_idx(d[2], d[3])
      if (if ctx.io_fsize > 0L { i } else { 0L }) + size > ctx.fsize ||
        d[0] > 127 ||
        d[0] < 0 {
        i = i + 1L
        continue
      }
      // Skip ix##, JUNK, idx1, indx chunks.
      if (d[0] == 0x69 && d[1] == 0x78 && n2 < nb_streams) ||
        (d[0] == 0x4A && d[1] == 0x55 && d[2] == 0x4E && d[3] == 0x4B) ||
        (d[0] == 0x69 && d[1] == 0x64 && d[2] == 0x78 && d[3] == 0x31) ||
        (d[0] == 0x69 && d[1] == 0x6E && d[2] == 0x64 && d[3] == 0x78) {
        ctx.pos = ctx.pos + size
        restart = true
        break
      }
      // Skip LIST header (enter LIST rec / LIST movi body).
      if d[0] == 0x4C && d[1] == 0x49 && d[2] == 0x53 && d[3] == 0x54 {
        ctx.pos = ctx.pos + 4L
        restart = true
        break
      }
      let mut n = avi_get_stream_idx(d[0], d[1])
      if ((i - ctx.last_pkt_pos) & 1L) == 0L &&
        avi_get_stream_idx(d[1], d[2]) < nb_streams {
        i = i + 1L
        continue
      }
      if d[2] == 0x69 && d[3] == 0x78 && n < nb_streams {
        ctx.pos = ctx.pos + size
        restart = true
        break
      }
      if d[2] == 0x77 && d[3] == 0x63 && n < nb_streams {
        ctx.pos = ctx.pos + 56L
        restart = true
        break
      }
      if n < nb_streams {
        let mut ast = ctx.streams[n]
        if nb_streams >= 2 {
          let ast1 = ctx.streams[1]
          if d[2] == 0x77 &&
            d[3] == 0x62 &&
            n == 0 &&
            ast.stream_type == Video &&
            ast1.stream_type == Audio &&
            ast.prefix == 0x64 * 256 + 0x63 &&
            (d[2] * 256 + d[3] == ast1.prefix || ast1.prefix_count == 0) {
            n = 1
            ast = ast1
          }
        }
        if d[2] == 0x70 && d[3] == 0x63 && size <= 1028L {
          ctx.pos = ctx.pos + size
          restart = true
          break
        } else if (
            (ast.prefix_count < 5 || sync + 9L > i) && d[2] < 128 && d[3] < 128
          ) ||
          d[2] * 256 + d[3] == ast.prefix {
          if exit_early {
            return true
          }
          if d[2] * 256 + d[3] == ast.prefix {
            ast.prefix_count = ast.prefix_count + 1
          } else {
            ast.prefix = d[2] * 256 + d[3]
            ast.prefix_count = 0
          }
          let sz32 = size.to_int()
          ctx.stream_index = n
          ast.packet_size = sz32 + 8
          ast.remaining = sz32
          if sz32 != 0 {
            let chunk_pos = ctx.pos - 8L
            let ie_len = ast.index_entries.length()
            if ie_len == 0 || ast.index_entries[ie_len - 1].pos < chunk_pos {
              avi_add_index_entry(
                ast.index_entries,
                chunk_pos,
                ast.frame_offset,
                sz32,
                true,
              )
            }
          }
          return true
        }
      }
      i = i + 1L
    }
    if !restart {
      return false
    }
  }
  false
}

///|
/// `avi_read_idx1` (`avidec.c`).
fn avi_read_idx1(ctx : AviCtx, size : Int64) -> Bool {
  let nb_entries = (size / 16L).to_int()
  if nb_entries <= 0 {
    return false
  }
  let idx1_pos = ctx.pos
  let mut first_packet_pos = 0L
  let mut data_offset = 0L
  ctx.pos = ctx.movi_list + 4L
  if avi_sync(ctx, true) {
    first_packet_pos = ctx.pos - 8L
  }
  ctx.stream_index = -1
  ctx.pos = idx1_pos
  let mut first_packet = true
  let mut last_pos = -1L
  let mut last_idx = -1L
  let mut anykey = false
  let data = ctx.data
  for _ in 0..<nb_entries {
    if ctx.pos + 16L > ctx.io_fsize {
      return false
    }
    let tag = avi_le32_u(data, ctx.pos)
    let flags = avi_le32_u(data, ctx.pos + 4L)
    let mut pos = avi_le32_i64(data, ctx.pos + 8L)
    let len = avi_le32_u(data, ctx.pos + 12L).reinterpret_as_int()
    ctx.pos = ctx.pos + 16L
    let index = ((tag & 0xFFU).reinterpret_as_int() - 48) * 10 +
      (((tag >> 8) & 0xFFU).reinterpret_as_int() - 48)
    if index < 0 || index >= ctx.streams.length() {
      continue
    }
    if ((tag >> 16) & 0xFFU) == 0x70U && ((tag >> 24) & 0xFFU) == 0x63U {
      continue
    }
    let ast = ctx.streams[index]
    if first_packet && first_packet_pos != 0L {
      if ctx.movi_list + 4L != pos || pos + 500L > first_packet_pos {
        data_offset = first_packet_pos - pos
      }
      first_packet = false
    }
    pos = pos + data_offset
    if last_pos == pos {
      ctx.non_interleaved = true
    }
    if last_idx != pos && len > 0 {
      let is_key = (flags & 0x10U) != 0U
      avi_add_index_entry(ast.index_entries, pos, ast.cum_len, len, is_key)
      last_idx = pos
    }
    ast.cum_len = ast.cum_len + avi_get_duration(ast, len)
    last_pos = pos
    if (flags & 0x10U) != 0U {
      anykey = true
    }
  }
  if !anykey {
    for ast in ctx.streams {
      if !ast.index_entries.is_empty() {
        let e = ast.index_entries[0]
        ast.index_entries[0] = { ..e, keyframe: true, }
      }
    }
  }
  true
}

///|
/// `avi_load_index` (`avidec.c`).
fn avi_load_index(ctx : AviCtx) -> Unit {
  let saved = ctx.pos
  if ctx.movi_end < 0L || ctx.movi_end >= ctx.io_fsize {
    return
  }
  ctx.pos = ctx.movi_end
  let mut loaded = false
  let tag_idx1 = avi_tag4("idx1")
  let tag_list = avi_tag4("LIST")
  let tag_info = avi_tag4("INFO")
  while ctx.pos + 8L <= ctx.io_fsize {
    let tag = avi_le32_u(ctx.data, ctx.pos)
    let size = avi_le32_i64(ctx.data, ctx.pos + 4L)
    ctx.pos = ctx.pos + 8L
    let next = ctx.pos + size + (size & 1L)
    if tag == tag_idx1 && avi_read_idx1(ctx, size) {
      ctx.index_loaded = 2
      loaded = true
    } else if tag == tag_list {
      if size < 4L || ctx.pos + 4L > ctx.io_fsize {
        break
      }
      let tag1 = avi_le32_u(ctx.data, ctx.pos)
      if tag1 == tag_info {
        avi_read_riff_info(ctx.data, ctx.pos + 4L, size - 4L, ctx.tags)
      }
    } else if loaded {
      break
    }
    if next <= ctx.pos && size != 0L {
      break
    }
    if next > ctx.io_fsize {
      break
    }
    ctx.pos = next
  }
  ctx.pos = saved
}

///|
/// `check_stream_max_drift` (`avidec.c`).
fn avi_check_stream_max_drift(ctx : AviCtx) -> Bool {
  let nb = ctx.streams.length()
  let idx : Array[Int32] = Array::make(nb, 0)
  let max64 = 9223372036854775807L
  let half_max = max64 / 2L
  let half_min = -half_max
  let mut pos = 0L
  while true {
    let mut min_pos = max64
    let mut max_dts = half_min
    let mut min_dts = half_max
    let mut max_buffer = 0L
    for i in 0..<nb {
      let ast = ctx.streams[i]
      let n = ast.index_entries.length()
      while idx[i] < n && ast.index_entries[idx[i]].pos < pos {
        idx[i] = idx[i] + 1
      }
      if idx[i] < n {
        let e = ast.index_entries[idx[i]]
        let div = if ast.sample_size > 1 {
          ast.sample_size.to_int64()
        } else {
          1L
        }
        let dts = avi_rescale_to_us(e.timestamp / div, ast.scale, ast.rate, 1)
        if dts < min_dts {
          min_dts = dts
        }
        if e.pos < min_pos {
          min_pos = e.pos
        }
      }
    }
    if min_pos == max64 {
      break
    }
    for i in 0..<nb {
      let ast = ctx.streams[i]
      if idx[i] > 0 && min_dts != half_max {
        let e = ast.index_entries[idx[i] - 1]
        let div = if ast.sample_size > 1 {
          ast.sample_size.to_int64()
        } else {
          1L
        }
        let dts = avi_rescale_to_us(e.timestamp / div, ast.scale, ast.rate, 1)
        let delta = dts - min_dts
        if dts > max_dts {
          max_dts = dts
        }
        if ast.bit_rate > 0L && delta > 0L {
          let buf = @libavutil.av_rescale(delta, ast.bit_rate, 1000000L)
          if buf > max_buffer {
            max_buffer = buf
          }
        }
      }
    }
    if max_dts - min_dts > 2000000L || max_buffer > 67108864L {
      return true
    }
    pos = min_pos + 1L
  }
  false
}

///|
/// `guess_ni_flag` (`avidec.c`).
fn avi_guess_ni_flag(ctx : AviCtx) -> Bool {
  let max64 = 9223372036854775807L
  let mut last_start = 0L
  let mut first_end = max64
  for i, ast in ctx.streams {
    let n = ast.index_entries.length()
    if n <= 0 {
      continue
    }
    if n >= 2 {
      let pos = ast.index_entries[0].pos
      let d0 = avi_u8(ctx.data, pos)
      let d1 = avi_u8(ctx.data, pos + 1L)
      let size = avi_le32_i64(ctx.data, pos + 4L)
      if avi_get_stream_idx(d0, d1) == i &&
        pos + size > ast.index_entries[1].pos {
        last_start = max64
      }
      if avi_get_stream_idx(d0, d1) == i &&
        size == ast.index_entries[0].size.to_int64() + 8L {
        last_start = max64
      }
    }
    if ast.index_entries[0].pos > last_start {
      last_start = ast.index_entries[0].pos
    }
    if ast.index_entries[n - 1].pos < first_end {
      first_end = ast.index_entries[n - 1].pos
    }
  }
  if last_start > first_end {
    return true
  }
  avi_check_stream_max_drift(ctx)
}

///|
/// `clean_index` (`avidec.c`): split single-entry audio indices into chunks.
fn avi_clean_index(ctx : AviCtx) -> Unit {
  for ast in ctx.streams {
    if ast.index_entries.length() != 1 || ast.sample_size == 0 {
      continue
    }
    let mut max_chunk = ast.sample_size
    while max_chunk < 1024 {
      max_chunk = max_chunk + max_chunk
    }
    let pos = ast.index_entries[0].pos
    let size = ast.index_entries[0].size.to_int64()
    let ts = ast.index_entries[0].timestamp
    let mut j = 0L
    while j < size {
      let rem = size - j
      let chunk = if rem < max_chunk.to_int64() {
        rem.to_int()
      } else {
        max_chunk
      }
      avi_add_index_entry(ast.index_entries, pos + j, ts + j, chunk, true)
      j = j + max_chunk.to_int64()
    }
  }
}

///|
/// `ni_prepare_read` (`avidec.c`).
fn avi_ni_prepare_read(ctx : AviCtx) -> Bool {
  let max64 = 9223372036854775807L
  let mut best_stream_index = -1
  let mut best_ts = max64
  for i, ast in ctx.streams {
    let n = ast.index_entries.length()
    if n == 0 {
      continue
    }
    let last_ts = ast.index_entries[n - 1].timestamp
    if ast.remaining == 0 && ast.frame_offset > last_ts {
      continue
    }
    let div = if ast.sample_size > 1 { ast.sample_size } else { 1 }
    let ts = avi_rescale_to_us(ast.frame_offset, ast.scale, ast.rate, div)
    if ts < best_ts {
      best_ts = ts
      best_stream_index = i
    }
  }
  if best_stream_index < 0 {
    return false
  }
  let ast = ctx.streams[best_stream_index]
  let idx = if ast.remaining != 0 {
    avi_search_index(ast.index_entries, ast.frame_offset, true)
  } else {
    let found = avi_search_index(ast.index_entries, ast.frame_offset, false)
    if found >= 0 {
      ast.frame_offset = ast.index_entries[found].timestamp
    }
    found
  }
  if idx < 0 {
    return false
  }
  let e = ast.index_entries[idx]
  let seek_pos = e.pos + (ast.packet_size - ast.remaining).to_int64() + 8L
  if seek_pos < 0L || seek_pos > ctx.io_fsize {
    return false
  }
  ctx.pos = seek_pos
  ctx.stream_index = best_stream_index
  if ast.remaining == 0 {
    ast.packet_size = e.size
    ast.remaining = e.size
  }
  true
}

///|
/// `avi_read_packet` (`avidec.c`): emit the next packet from either interleaved
/// `movi` scanning or non-interleaved index walking.
fn avi_read_next_packet(ctx : AviCtx) -> AviPacket? {
  let max32 = 2147483647
  while true {
    if ctx.non_interleaved {
      if !avi_ni_prepare_read(ctx) {
        return None
      }
    }
    if ctx.stream_index >= 0 {
      let sidx = ctx.stream_index
      let ast = ctx.streams[sidx]
      let mut size = if ast.sample_size <= 1 {
        max32
      } else if ast.sample_size < 32 {
        1024 * ast.sample_size
      } else {
        ast.sample_size
      }
      if size > ast.remaining {
        size = ast.remaining
      }
      let avail = ctx.io_fsize - ctx.pos
      if avail <= 0L {
        return None
      }
      if size.to_int64() > avail {
        size = avail.to_int()
      }
      let pkt_pos = ctx.pos
      ctx.last_pkt_pos = pkt_pos
      ctx.pos = ctx.pos + size.to_int64()
      let raw_dts = ast.frame_offset
      let div = if ast.sample_size != 0 {
        ast.sample_size.to_int64()
      } else {
        1L
      }
      let dts = raw_dts / div
      let step = avi_get_duration(ast, size)
      let duration = (step / div).to_int()
      let mut is_key = true
      if ast.stream_type == Video && !ast.index_entries.is_empty() {
        let idx = avi_search_index(ast.index_entries, ast.frame_offset, false)
        if idx >= 0 && ast.index_entries[idx].timestamp == ast.frame_offset {
          is_key = ast.index_entries[idx].keyframe
        } else {
          is_key = false
        }
      }
      ast.frame_offset = ast.frame_offset + step
      ast.remaining = ast.remaining - size
      if ast.remaining <= 0 {
        ctx.stream_index = -1
        ast.packet_size = 0
        ast.remaining = 0
      }
      if !ctx.non_interleaved &&
        ast.index_entries.length() > 1 &&
        ctx.index_loaded > 1 {
        let dts_us = avi_rescale_to_us(dts, ast.scale, ast.rate, 1)
        if ctx.dts_max < dts_us {
          ctx.dts_max = dts_us
        } else if ctx.dts_max - dts_us > 2000000L {
          ctx.non_interleaved = true
        }
      }
      return Some({
        stream_index: sidx,
        pos: pkt_pos,
        size,
        pts: dts,
        dts,
        duration,
        is_keyframe: is_key,
      })
    }
    if !avi_sync(ctx, false) {
      return None
    }
  }
  None
}

///|
/// Open an in-memory RIFF AVI / AVIX file, parse headers and indices, and
/// collect all demuxed packets in container read order.
pub fn av_avi_open(data : Bytes) -> Result[AviDemux, String] {
  if !avi_matches_header(data) {
    return Err("avi: invalid RIFF AVI header")
  }
  let io_fsize = data.length().to_int64()
  let riff_size = avi_le32_i64(data, 4L)
  let riff_end = 8L + riff_size
  let fsize = if io_fsize <= 0L || io_fsize < riff_end {
    if riff_end == 8L {
      9223372036854775807L
    } else {
      riff_end
    }
  } else {
    io_fsize
  }
  let ctx : AviCtx = {
    data,
    pos: 12L,
    io_fsize,
    fsize,
    movi_list: 0L,
    movi_end: io_fsize,
    last_pkt_pos: 0L,
    index_loaded: 0,
    is_odml: false,
    non_interleaved: false,
    stream_index: -1,
    odml_depth: 0,
    odml_read: 0L,
    odml_max_pos: 0L,
    dts_max: -9223372036854775807L,
    streams: [],
    tags: [],
  }
  let tag_list = avi_tag4("LIST")
  let tag_movi = avi_tag4("movi")
  let tag_info = avi_tag4("INFO")
  let tag_dmlh = avi_tag4("dmlh")
  let tag_amvh = avi_tag4("amvh")
  let tag_avih = avi_tag4("avih")
  let tag_strh = avi_tag4("strh")
  let tag_strf = avi_tag4("strf")
  let tag_strd = avi_tag4("strd")
  let tag_indx = avi_tag4("indx")
  let tag_pads = avi_tag4("pads")
  let tag_vids = avi_tag4("vids")
  let tag_auds = avi_tag4("auds")
  let tag_txts = avi_tag4("txts")
  let tag_dats = avi_tag4("dats")
  let tag_axan = avi_tag4("Axan")
  let tag_idx1 = avi_tag4("idx1")

  let mut stream_index = -1
  let mut codec_type = AviStreamType::Unknown
  let mut frame_period = 0U
  let mut avih_width = 0
  let mut avih_height = 0
  let mut amv_file_format = false
  let mut list_end = 0L
  let mut found_movi = false

  while ctx.pos + 8L <= io_fsize {
    let tag = avi_le32_u(data, ctx.pos)
    let size = avi_le32_i64(data, ctx.pos + 4L)
    ctx.pos = ctx.pos + 8L
    let chunk_start = ctx.pos
    let padded_end = chunk_start + size + (size & 1L)
    if tag == tag_list {
      if size < 4L || ctx.pos + 4L > io_fsize {
        return Err("avi: truncated LIST chunk")
      }
      list_end = chunk_start + size
      let tag1 = avi_le32_u(data, ctx.pos)
      ctx.pos = ctx.pos + 4L
      if tag1 == tag_movi {
        ctx.movi_list = ctx.pos - 4L
        ctx.movi_end = if size != 0L {
          ctx.movi_list + size + (size & 1L)
        } else {
          ctx.fsize
        }
        found_movi = true
        break
      } else if tag1 == tag_info {
        avi_read_riff_info(data, ctx.pos, size - 4L, ctx.tags)
        ctx.pos = padded_end
      }
      // For hdrl / strl / odml, continue walking sub-chunks sequentially.
    } else if tag == tag_dmlh {
      ctx.is_odml = true
      ctx.pos = padded_end
    } else if tag == tag_amvh || tag == tag_avih {
      if tag == tag_amvh {
        amv_file_format = true
      }
      if size >= 40L && chunk_start + 40L <= io_fsize {
        frame_period = avi_le32_u(data, chunk_start)
        let flags = avi_le32_u(data, chunk_start + 12L)
        if (flags & 0x20U) != 0U {
          ctx.non_interleaved = true
        }
        avih_width = avi_le32_u(data, chunk_start + 32L).reinterpret_as_int()
        avih_height = avi_le32_u(data, chunk_start + 36L).reinterpret_as_int()
      }
      ctx.pos = padded_end
    } else if tag == tag_strh {
      if size < 48L || chunk_start + 48L > io_fsize {
        return Err("avi: truncated strh chunk")
      }
      let mut tag1 = avi_le32_u(data, chunk_start)
      let handler = avi_le32_u(data, chunk_start + 4L)
      if tag1 == tag_pads {
        ctx.pos = padded_end
        continue
      }
      stream_index = stream_index + 1
      if amv_file_format {
        tag1 = if stream_index != 0 { tag_auds } else { tag_vids }
      }
      let mut scale = avi_le32_u(data, chunk_start + 20L)
      let mut rate = avi_le32_u(data, chunk_start + 24L)
      if scale == 0U || rate == 0U {
        if frame_period != 0U {
          rate = 1000000U
          scale = frame_period
        } else {
          rate = 25U
          scale = 1U
        }
      }
      let mut cum_len = avi_le32_i64(data, chunk_start + 28L)
      let nb_frames = avi_le32_u(data, chunk_start + 32L)
      let rate64 = rate.to_uint64().reinterpret_as_int64()
      let scale64 = scale.to_uint64().reinterpret_as_int64()
      if cum_len > 3600L * rate64 / scale64 {
        cum_len = 0L
      }
      let mut sample_size = avi_le32_u(data, chunk_start + 44L).reinterpret_as_int()
      if sample_size < 0 {
        sample_size = 0
      }
      codec_type = if tag1 == tag_vids {
        sample_size = 0
        AviStreamType::Video
      } else if tag1 == tag_auds {
        AviStreamType::Audio
      } else if tag1 == tag_txts {
        AviStreamType::Subtitle
      } else if tag1 == tag_dats {
        AviStreamType::Data
      } else {
        AviStreamType::Unknown
      }
      let mul = if sample_size > 1 { sample_size.to_int64() } else { 1L }
      cum_len = cum_len * mul
      let mut duration = 0L
      if sample_size == 0 {
        duration = nb_frames.to_uint64().reinterpret_as_int64()
        if duration > 0L && io_fsize > 0L && riff_end > io_fsize {
          duration = @libavutil.av_rescale(duration, io_fsize, riff_end)
        }
      }
      ctx.streams.push({
        stream_type: AviStreamType::Unknown,
        handler,
        scale,
        rate,
        sample_size,
        dshow_block_align: 0,
        cum_len,
        frame_offset: cum_len,
        nb_frames,
        duration,
        codec: "",
        codec_tag: 0U,
        audio: None,
        width: 0,
        height: 0,
        bits_per_coded_sample: 0,
        palette: None,
        extradata: b"",
        tags: [],
        remaining: 0,
        packet_size: 0,
        prefix: 0,
        prefix_count: 0,
        index_entries: [],
        bit_rate: 0L,
      })
      ctx.pos = padded_end
    } else if tag == tag_strf {
      if size == 0L && (codec_type == Audio || codec_type == Video) {
        continue
      }
      if stream_index < 0 || stream_index >= ctx.streams.length() {
        ctx.pos = padded_end
        continue
      }
      let mut eff_size = size
      if chunk_start < list_end && chunk_start + eff_size > list_end {
        eff_size = list_end - chunk_start
      }
      if chunk_start + eff_size > io_fsize {
        eff_size = io_fsize - chunk_start
      }
      let ast = ctx.streams[stream_index]
      if ast.stream_type != AviStreamType::Unknown {
        ctx.pos = padded_end
        continue
      }
      if codec_type == Video {
        ast.stream_type = Video
        if amv_file_format {
          ast.width = avih_width
          ast.height = avih_height
          ast.codec = "amv"
        } else if eff_size >= 40L {
          let esize = avi_le32_i64(data, chunk_start)
          ast.width = avi_le32_u(data, chunk_start + 4L).reinterpret_as_int()
          let h = avi_le32_u(data, chunk_start + 8L).reinterpret_as_int()
          ast.height = if h < 0 { -h } else { h }
          ast.bits_per_coded_sample = avi_le16(data, chunk_start + 14L)
          let comp = avi_le32_u(data, chunk_start + 16L)
          ast.codec_tag = comp
          ast.codec = avi_video_codec_name(comp)
          if eff_size > 40L {
            let extra_len = if esize == eff_size - 1L && (esize & 1L) != 0L {
              esize - 40L
            } else {
              eff_size - 40L
            }
            if extra_len > 0L {
              ast.extradata = data[(chunk_start + 40L).to_int():(chunk_start +
              40L +
              extra_len).to_int()].to_owned()
            }
          }
          ast.palette = avi_palette_from_extradata(
            ast.extradata,
            ast.bits_per_coded_sample,
          )
        }
      } else if codec_type == Audio {
        ast.stream_type = Audio
        let wf = match
          wav_parse_fmt(data[:], chunk_start.to_int(), eff_size.to_int(), false) {
          Ok(v) => v
          Err(e) => return Err("avi: " + e)
        }
        ast.audio = Some(wf)
        ast.codec = wf.codec
        ast.codec_tag = wf.format_tag.reinterpret_as_uint()
        ast.extradata = wf.extradata
        ast.bit_rate = wf.bit_rate.to_int64()
        ast.dshow_block_align = wf.block_align
        if ast.sample_size != 0 &&
          wf.block_align != 0 &&
          ast.sample_size != wf.block_align {
          ast.sample_size = wf.block_align
        }
        if ast.handler == tag_axan {
          ast.codec = "xan_dpcm"
          ast.codec_tag = 0U
          ast.dshow_block_align = 0
        }
        if amv_file_format {
          ast.codec = "adpcm_ima_amv"
          ast.dshow_block_align = 0
        }
        if (ast.codec == "aac" || ast.codec == "flac" || ast.codec == "mp2") &&
          ast.dshow_block_align > 0 &&
          ast.dshow_block_align <= 4 {
          ast.dshow_block_align = 0
        }
        if (
            ast.codec == "aac" &&
            ast.dshow_block_align == 1024 &&
            ast.sample_size == 1024
          ) ||
          (
            ast.codec == "aac" &&
            ast.dshow_block_align == 4096 &&
            ast.sample_size == 4096
          ) ||
          (
            ast.codec == "mp3" &&
            ast.dshow_block_align == 1152 &&
            ast.sample_size == 1152
          ) {
          ast.sample_size = 0
        }
      } else if codec_type == Subtitle {
        ast.stream_type = Subtitle
      } else {
        ast.stream_type = Data
      }
      ctx.pos = padded_end
    } else if tag == tag_strd {
      if stream_index >= 0 && stream_index < ctx.streams.length() {
        let ast = ctx.streams[stream_index]
        if ast.extradata.is_empty() && ast.codec != "h264" {
          let mut eff_size = size
          if chunk_start < list_end && chunk_start + eff_size > list_end {
            eff_size = list_end - chunk_start
          }
          if eff_size > 0L && chunk_start + eff_size <= io_fsize {
            ast.extradata = data[chunk_start.to_int():(chunk_start + eff_size).to_int()].to_owned()
          }
        }
      }
      ctx.pos = padded_end
    } else if tag == tag_indx {
      ctx.pos = chunk_start
      ignore(avi_read_odml_index(ctx, 0L))
      ctx.pos = padded_end
    } else {
      let tag_s = avi_fourcc_str(tag)
      if !ctx.streams.is_empty() &&
        (
          tag_s == "strn" ||
          tag_s == "isbj" ||
          tag_s == "inam" ||
          tag_s == "iart" ||
          tag_s == "icop" ||
          tag_s == "icmt" ||
          tag_s == "ignr" ||
          tag_s == "ipod" ||
          tag_s == "isof"
        ) {
        let val = avi_read_cstr(data, chunk_start, size)
        if val != "" {
          let last = ctx.streams[ctx.streams.length() - 1]
          last.tags.push((avi_metadata_key(tag_s), val))
        }
        ctx.pos = padded_end
      } else if tag != tag_idx1 && size > 1000000L {
        ctx.movi_list = chunk_start - 4L
        ctx.movi_end = ctx.fsize
        found_movi = true
        break
      } else {
        ctx.pos = padded_end
      }
    }
  }

  if !found_movi || stream_index != ctx.streams.length() - 1 {
    return Err("avi: missing movi list or malformed stream headers")
  }

  if ctx.index_loaded == 0 {
    avi_load_index(ctx)
  }
  ctx.index_loaded = ctx.index_loaded | 1
  if avi_guess_ni_flag(ctx) {
    ctx.non_interleaved = true
  }
  let mut any_index = false
  for ast in ctx.streams {
    if !ast.index_entries.is_empty() {
      any_index = true
      break
    }
  }
  if !any_index && ctx.non_interleaved {
    ctx.non_interleaved = false
  }
  if ctx.non_interleaved {
    avi_clean_index(ctx)
  }

  // Read all packets from `movi` (or via the non-interleaved index).
  ctx.pos = ctx.movi_list + 4L
  let packets : Array[AviPacket] = []
  while true {
    match avi_read_next_packet(ctx) {
      Some(pkt) => packets.push(pkt)
      None => break
    }
  }

  let tracks = ctx.streams.mapi((index, ast) => AviTrack::{
    index,
    stream_type: ast.stream_type,
    handler: ast.handler,
    scale: ast.scale,
    rate: ast.rate,
    sample_size: ast.sample_size,
    dshow_block_align: ast.dshow_block_align,
    start: ast.cum_len,
    nb_frames: ast.nb_frames,
    duration: ast.duration,
    codec: ast.codec,
    codec_tag: ast.codec_tag,
    audio: ast.audio,
    width: ast.width,
    height: ast.height,
    bits_per_coded_sample: ast.bits_per_coded_sample,
    palette: ast.palette,
    extradata: ast.extradata,
    tags: ast.tags,
  })
  Ok({
    tracks,
    packets,
    tags: ctx.tags,
    is_odml: ctx.is_odml,
    non_interleaved: ctx.non_interleaved,
    movi_offset: ctx.movi_list,
    movi_end: ctx.movi_end,
  })
}

///|
fn avi_needs_frame_parsing(track : AviTrack) -> Bool {
  if track.stream_type != Audio {
    return false
  }
  match track.codec {
    "mp1" | "mp2" | "mp3" | "ac3" | "eac3" | "dts" => true
    "aac" => track.extradata.is_empty()
    _ => false
  }
}

///|
/// `avidec.c`: when the BITMAPINFOHEADER extra bytes end in a palette and
/// `bits_per_coded_sample <= 8`, take the last `(1 << bpp) * 4` bytes as
/// RGBQUAD entries (skipping a trailing "BottomUp\0" marker). Returns a
/// 256-entry packed RGB palette, or None when no palette is present.
fn avi_palette_from_extradata(extra : Bytes, bits : Int) -> Bytes? {
  if bits < 0 || bits > 8 || extra.is_empty() {
    return None
  }
  let pal_size = (1 << bits) * 4
  let total = extra.length()
  let pal_size = if pal_size < total { pal_size } else { total }
  let pal_src = total - pal_size
  let bottom_up = if total >= 9 && pal_src >= 9 {
    extra[total - 9].to_int() == 0x42 &&
    extra[total - 8].to_int() == 0x6F &&
    extra[total - 7].to_int() == 0x74 &&
    extra[total - 6].to_int() == 0x74 &&
    extra[total - 5].to_int() == 0x6F &&
    extra[total - 4].to_int() == 0x6D &&
    extra[total - 3].to_int() == 0x55 &&
    extra[total - 2].to_int() == 0x70 &&
    extra[total - 1].to_int() == 0x00
  } else {
    false
  }
  let pal_src = if bottom_up { pal_src - 9 } else { pal_src }
  let out = Array::make(768, b'\x00')
  let count = pal_size / 4
  for i in 0..<count {
    if i < 256 && pal_src + i * 4 + 2 < total {
      out[i * 3] = extra[pal_src + i * 4 + 2]
      out[i * 3 + 1] = extra[pal_src + i * 4 + 1]
      out[i * 3 + 2] = extra[pal_src + i * 4]
    }
  }
  Some(Bytes::from_array(out))
}

///|
/// Build playback packets for an AVI file: audio tracks whose codec requires
/// bitstream framing (`AVSTREAM_PARSE_TIMESTAMPS` in `avidec.c`, such as
/// MP2/MP3/AC-3/DTS/ADTS) are split into single access units so the codec
/// decoders receive complete frames. MPEG video is split at picture
/// boundaries; all other tracks keep container chunks.
fn avi_playback_open(
  data : Bytes,
  format_name : String,
) -> MediaFile raise MediaError {
  let demux = match av_avi_open(data) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  // Collect re-framed packets per parsed audio track.
  let framed : Map[Int32, Array[MediaPacket]] = Map([])
  let extra_override : Map[Int32, (Bytes, Int32, Int32)] = Map([])
  for track in demux.tracks {
    if !avi_needs_frame_parsing(track) {
      continue
    }
    let es_bytes : Array[Byte] = []
    let chunk_pts : Array[(Int32, Int64)] = []
    for pkt in demux.packets {
      if pkt.stream_index == track.index && pkt.size > 0 {
        chunk_pts.push((es_bytes.length(), pkt.pts))
        let start = pkt.pos.to_int()
        let end = start + pkt.size
        if end <= data.length() {
          for i in start..<end {
            es_bytes.push(data[i])
          }
        }
      }
    }
    if es_bytes.is_empty() {
      framed[track.index] = []
      continue
    }
    let es = Bytes::from_array(es_bytes)
    let out : Array[MediaPacket] = []
    let raw_frames : Array[RawAudioFrame] = match track.codec {
      "mp1" | "mp2" | "mp3" =>
        match mpa_open(es, for_transport=true) {
          Ok(t) => t.frames
          Err(e) => raise DemuxError("avi: " + e)
        }
      "ac3" | "eac3" =>
        match av_ac3_open_fixed(es) {
          Ok(t) => t.frames
          Err(e) => raise DemuxError("avi: " + e)
        }
      "dts" =>
        match av_dts_open(es) {
          Ok(t) => t.frames
          Err(e) => raise DemuxError("avi: " + e)
        }
      "aac" =>
        match adts_open(es, for_playback=true) {
          Ok(t) => {
            if !t.frames.is_empty() {
              let (asc, mult, ch) = playback_adts_config(es, t.frames[0])
              extra_override[track.index] = (asc, t.sample_rate * mult, ch)
            }
            t.frames
          }
          Err(e) => raise DemuxError("avi: " + e)
        }
      _ => []
    }
    let mut ci = 0
    for f in raw_frames {
      let fstart = f.pos.to_int()
      while ci + 1 < chunk_pts.length() && chunk_pts[ci + 1].0 <= fstart {
        ci = ci + 1
      }
      let pts = if chunk_pts.is_empty() { 0L } else { chunk_pts[ci].1 }
      out.push({
        stream_index: track.index,
        data: es[fstart:fstart + f.size].to_owned(),
        pts,
        keyframe: f.is_keyframe,
      })
    }
    framed[track.index] = out
  }

  // H.264 in AVI is Annex B without a `strd` record, like a raw stream: the
  // decoder is seeded with the first access unit, which carries SPS/PPS.
  let annexb_seed : Map[Int32, Bytes] = Map([])
  for track in demux.tracks {
    if track.stream_type == Video &&
      track.codec == "h264" &&
      track.extradata.is_empty() {
      for pkt in demux.packets {
        if pkt.stream_index == track.index && pkt.size > 4 {
          let payload = match demux.packet_data(data, pkt) {
            Ok(b) => b
            Err(e) => raise DemuxError(e)
          }
          let annexb = avi_h264_annexb_payload(payload)
          if annexb {
            annexb_seed[track.index] = payload
          }
          break
        }
      }
    }
  }
  let streams : Array[StreamInfo] = []
  for track in demux.tracks {
    let mt = match track.stream_type {
      Video => MediaType::Video
      Audio => MediaType::Audio
      _ => MediaType::Subtitle
    }
    let (sr, ch, extra) = match annexb_seed.get(track.index) {
      Some(seed) => (0, 0, Some(seed))
      None =>
      match extra_override.get(track.index) {
      Some((asc, r, c)) => (r, c, Some(asc))
      None =>
        match track.audio {
          Some(wf) =>
            (
              wf.sample_rate,
              wf.channels,
              if wf.extradata.is_empty() {
                None
              } else {
                Some(wf.extradata)
              },
            )
          None =>
            (
              0,
              0,
              if track.extradata.is_empty() {
                None
              } else {
                Some(track.extradata)
              },
            )
        }
    }
    }
    streams.push({
      index: track.index,
      media_type: mt,
      codec_id: track.codec,
      sample_rate: sr,
      channels: ch,
      width: track.width,
      height: track.height,
      extradata: extra,
      bits_per_coded_sample: track.bits_per_coded_sample,
      palette: track.palette,
    })
  }

  let video_chunks : Map[Int32, Array[(Int32, Bytes)]] = Map([])
  for i, pkt in demux.packets {
    let track = demux.tracks[pkt.stream_index]
    if track.stream_type == Video &&
      mpegvideo_is_codec(track.codec) &&
      pkt.size > 0 {
      let data = match demux.packet_data(data, pkt) {
        Ok(b) => b
        Err(e) => raise DemuxError(e)
      }
      match video_chunks.get(pkt.stream_index) {
        Some(chunks) => chunks.push((i, data))
        None => video_chunks[pkt.stream_index] = [(i, data)]
      }
    }
  }
  let video_frames = mpegvideo_reframe_tracks(video_chunks)
  // Merge parsed video pictures at the chunk in which they start.
  let merged : Array[MediaPacket] = []
  let emitted : Map[Int32, Bool] = Map([])
  for i, pkt in demux.packets {
    if video_chunks.contains(pkt.stream_index) {
      if video_frames.get(i) is Some(frames) {
        for j, frame in frames {
          let (data, keyframe) = frame
          let pts = if j == 0 { pkt.pts } else { av_nopts_value }
          merged.push({ stream_index: pkt.stream_index, data, pts, keyframe })
        }
      }
      continue
    }
    match framed.get(pkt.stream_index) {
      Some(list) =>
        if !(emitted.get(pkt.stream_index) is Some(true)) {
          for fp in list {
            merged.push(fp)
          }
          emitted[pkt.stream_index] = true
        }
      None => {
        let payload = match demux.packet_data(data, pkt) {
          Ok(b) => b
          Err(e) => raise DemuxError(e)
        }
        merged.push({
          stream_index: pkt.stream_index,
          data: payload,
          pts: pkt.pts,
          keyframe: pkt.is_keyframe,
        })
      }
    }
  }
  { format_name, streams, source: Avi(demux, merged), cursor: [0], }
}

///|
/// Open the audio decoder for one AVI audio track, forwarding `WAVEFORMATEX`
/// parameters (`block_align`, `bit_rate`, `bits_per_sample`, `extradata`).
fn avi_open_audio_decoder(
  demux : AviDemux,
  index : Int32,
  info : StreamInfo,
) -> AudioDecoder raise MediaError {
  guard demux.tracks.get(index) is Some(track) && track.audio is Some(wf) else {
    return AudioDecoder::open(info)
  }
  match info.codec_id {
    "adpcm_g726" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel G.726")
      }
      let dec = match @libavcodec.g726_decoder_new(wf.bits_per_sample) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: G726(dec), channels: 1, sample_rate: info.sample_rate, }
    }
    "gsm_ms" if wf.block_align != 65 =>
      raise UnsupportedCodec(
        "GSM: unsupported AVI block alignment \{wf.block_align}",
      )
    "adpcm_ms" | "adpcm_ima_wav" | "adpcm_ima_dk3" | "adpcm_ima_dk4" =>
      match
        @libavcodec.adpcm_decoder_new(
          info.codec_id,
          wf.channels,
          block_align=wf.block_align,
          bits_per_coded_sample=wf.bits_per_sample,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(e) => raise DecodeError(e)
      }
    "wmav1" | "wmav2" => {
      let version = if info.codec_id == "wmav1" { 1 } else { 2 }
      let offset = if version == 1 { 2 } else { 4 }
      let flags2 = if wf.extradata.length() >= offset + 2 {
        wf.extradata[offset].to_int() | (wf.extradata[offset + 1].to_int() << 8)
      } else {
        0
      }
      let flags2 = if version == 2 &&
        wf.extradata.length() >= 8 &&
        flags2 == 0xD {
        flags2 & -5
      } else {
        flags2
      }
      let dec = match
        @libavcodec.wma_decoder_new(
          version,
          wf.sample_rate,
          wf.channels,
          wf.bit_rate,
          wf.block_align,
          flags2,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Wma(dec, Ref(dec.frame_len * 2)),
        channels: wf.channels,
        sample_rate: wf.sample_rate,
      }
    }
    "wmapro" => {
      let dec = match
        @libavcodec.wmapro_decoder_new(
          wf.extradata,
          wf.sample_rate,
          wf.channels,
          wf.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaPro(dec, Ref([])),
        channels: dec.channels(),
        sample_rate: wf.sample_rate,
      }
    }
    "wmalossless" => {
      let dec = match
        @libavcodec.wmalossless_decoder_new(
          wf.extradata,
          wf.sample_rate,
          wf.channels,
          wf.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaLossless(dec, Ref([])),
        channels: wf.channels,
        sample_rate: wf.sample_rate,
      }
    }
    "wmavoice" => {
      let dec = match
        @libavcodec.wmavoice_decoder_new(
          wf.extradata,
          wf.sample_rate,
          wf.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      { dec: WmaVoice(dec, Ref([])), channels: 1, sample_rate: wf.sample_rate, }
    }
    _ => AudioDecoder::open(info)
  }
}
