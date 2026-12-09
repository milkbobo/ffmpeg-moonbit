// DVB Opus MPEG-TS access-unit header generation, moved from libavformat
// (ts_opus_mux.mbt) on 2026-12-09, following FFmpeg 9.0.3
// `libavformat/mpegtsenc.c`. The generic MPEG-TS writer lives in
// `patented/format_encode`; the facade keeps the `DecodedAudio` entry.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Build one DVB Opus access unit: control header with Xiph lacing plus
/// optional start/end trims, followed by the Opus packet.
pub fn ts_opus_access_unit(packet : Bytes, start : Int32, end : Int32) -> Bytes {
  let flags = 0xe0 |
    (if start > 0 { 0x10 } else { 0 }) |
    (if end > 0 { 0x08 } else { 0 })
  let out : Array[Byte] = [b'\x7f', flags.to_byte()]
  for _ in 0..<(packet.length() / 255) {
    out.push(b'\xff')
  }
  out.push((packet.length() % 255).to_byte())
  if start > 0 {
    @patented_format_encode.ts_mux_u16(out, start)
  }
  if end > 0 {
    @patented_format_encode.ts_mux_u16(out, end)
  }
  for byte in packet {
    out.push(byte)
  }
  Bytes::from_array(out)
}
