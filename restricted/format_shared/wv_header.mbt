// WavPack block header parsing (`wv.h` / `wv.c`), moved from
// restricted/format_decode on 2026-12-09 so the container writer and the
// demuxer share one definition without a read-side dependency.
// Upstream libavformat/wv.c, libavformat/wv.h carry no copyright line (LGPL-2.1-or-later only).
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
pub const WV_HEADER_SIZE : Int32 = 32

///|
pub const WV_FLAG_INITIAL_BLOCK : UInt32 = 1U << 11

///|
pub const WV_FLAG_FINAL_BLOCK : UInt32 = 1U << 12

///|
pub const WV_BLOCK_LIMIT : UInt32 = 1048576U

///|
/// Parsed 32-byte WavPack block header (`WvHeader` in `wv.h`).
pub(all) struct WvHeader {
  blocksize : UInt32
  version : Int32
  total_samples : UInt32
  block_idx : UInt32
  samples : UInt32
  flags : UInt32
  crc : UInt32
  initial : Bool
  final_block : Bool
}

///|
fn wv_header_le16(data : Bytes, pos : Int32) -> UInt32 {
  data[pos].to_int().reinterpret_as_uint() |
  ((data[pos + 1].to_int() << 8).reinterpret_as_uint())
}

///|
fn wv_header_le32(data : Bytes, pos : Int32) -> UInt32 {
  data[pos].to_int().reinterpret_as_uint() |
  ((data[pos + 1].to_int() << 8).reinterpret_as_uint()) |
  ((data[pos + 2].to_int() << 16).reinterpret_as_uint()) |
  ((data[pos + 3].to_int() << 24).reinterpret_as_uint())
}

///|
/// Parse a 32-byte WavPack block header (`ff_wv_parse_header` in `wv.c`).
pub fn av_wv_parse_header(
  data : Bytes,
  offset~ : Int32 = 0,
) -> Result[WvHeader, String] {
  let off = offset
  if off < 0 || off + WV_HEADER_SIZE > data.length() {
    return Err("wv: truncated block header")
  }
  if data[off] != b'w' ||
    data[off + 1] != b'v' ||
    data[off + 2] != b'p' ||
    data[off + 3] != b'k' {
    return Err("wv: invalid block sync")
  }
  let raw_size = wv_header_le32(data, off + 4)
  if raw_size < 24U || raw_size > WV_BLOCK_LIMIT {
    return Err("wv: invalid block size")
  }
  let flags = wv_header_le32(data, off + 24)
  Ok({
    blocksize: raw_size - 24U,
    version: wv_header_le16(data, off + 8).reinterpret_as_int(),
    total_samples: wv_header_le32(data, off + 12),
    block_idx: wv_header_le32(data, off + 16),
    samples: wv_header_le32(data, off + 20),
    flags,
    crc: wv_header_le32(data, off + 28),
    initial: (flags & WV_FLAG_INITIAL_BLOCK) != 0U,
    final_block: (flags & WV_FLAG_FINAL_BLOCK) != 0U,
  })
}
