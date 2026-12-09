// Minimal Ogg FLAC (RFC 5334 mapping) writer, moved from libavformat
// (ogg_flac.mbt) on 2026-12-09. Advances the granule by caller-supplied
// per-frame sample counts (the FLAC frame-header parser lives with the
// decoder, keeping this writer free of decode-side dependencies), with
// continuation pages for large frames. The demuxer lives in
// `restricted/format_decode`; page writing is shared from `ogg_write.mbt`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
pub struct OggFlacMuxer {
  serial : Int32
  streaminfo : Bytes
  headers : Array[Bytes]
  total_samples : Int64
  frames : Array[Bytes]
  priv durations : Array[Int32]
}

///|
fn ogg_flac_laces(packets : Array[Bytes]) -> Int32 {
  let mut n = 0
  for packet in packets {
    n = n + packet.length() / 255 + 1
  }
  n
}

///|
pub fn ogg_flac_muxer_new(
  streaminfo : Bytes,
  headers : Array[Bytes],
  total_samples : Int64,
  serial~ : Int32 = 0x464C4143,
) -> Result[OggFlacMuxer, String] {
  if streaminfo.length() != 34 || total_samples < 0L {
    return Err("EINVAL: invalid Ogg/FLAC stream parameters")
  }
  for block in headers {
    if block.length() < 4 {
      return Err("EINVAL: invalid Ogg/FLAC metadata block")
    }
  }
  if ogg_flac_laces(headers) > 255 {
    return Err("EINVAL: Ogg/FLAC metadata page needs too many segments")
  }
  Ok({ serial, streaminfo, headers, total_samples, frames: [], durations: [], })
}

///|
/// Append one frame; `samples` is the frame's block size as reported by the
/// FLAC frame header.
pub fn OggFlacMuxer::write_packet(
  self : OggFlacMuxer,
  packet : Bytes,
  samples : Int32,
) -> Unit {
  self.frames.push(packet)
  self.durations.push(samples)
}

///|
fn OggFlacMuxer::mapping_header(self : OggFlacMuxer) -> Bytes {
  let out : Array[Byte] = [b'\x7F']
  for b in b"FLAC" {
    out.push(b)
  }
  out.push(b'\x01') // mapping version major
  out.push(b'\x00') // mapping version minor
  // The mapping header count is big-endian (unlike the Ogg page fields).
  out.push(((self.headers.length() >> 8) & 0xFF).to_byte())
  out.push((self.headers.length() & 0xFF).to_byte())
  for b in b"fLaC" {
    out.push(b)
  }
  out.push(if self.headers.length() == 0 { b'\x80' } else { b'\x00' })
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x22')
  for b in self.streaminfo {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
pub fn OggFlacMuxer::finish(self : OggFlacMuxer) -> Bytes {
  let out : Array[Byte] = []
  let mut seq = 0
  ogg_write_page_multi(out, self.serial, seq, 2, 0L, [self.mapping_header()])
  seq = seq + 1
  if self.headers.length() > 0 {
    let eos = if self.frames.length() == 0 { 4 } else { 0 }
    ogg_write_page_multi(out, self.serial, seq, eos, 0L, self.headers)
    seq = seq + 1
  }
  let mut granule = 0L
  for i, frame in self.frames {
    granule += self.durations[i].to_int64()
    seq = ogg_write_packet_pages(
      out,
      self.serial,
      seq,
      granule,
      frame,
      i + 1 == self.frames.length(),
    )
  }
  Bytes::from_array(out)
}
