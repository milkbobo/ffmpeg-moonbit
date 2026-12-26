// Minimal Ogg FLAC (RFC 5334 mapping) writer, moved from libavformat
// (ogg_flac.mbt) on 2026-12-09. Advances the granule by each frame's block
// size, read by the shared FLAC header parser, with
// continuation pages for large frames. The demuxer lives in
// `restricted/format_decode`; page writing is shared from `ogg_write.mbt`.
/// Copyright (c) 2007 Baptiste Coudurier <baptiste dot coudurier at free dot fr>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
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
  if headers.length() > 65535 {
    return Err("EINVAL: too many Ogg/FLAC metadata packets")
  }
  Ok({ serial, streaminfo, headers, total_samples, frames: [], durations: [], })
}

///|
/// Append one frame using the block size from its FLAC frame header.
pub fn OggFlacMuxer::write_packet(
  self : OggFlacMuxer,
  packet : Bytes,
) -> Result[Unit, String] {
  let samples = match @shared.flac_frame_samples(packet) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.frames.push(packet)
  self.durations.push(samples)
  Ok(())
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
  for i, header in self.headers {
    seq = ogg_write_packet_pages(
      out,
      self.serial,
      seq,
      0L,
      header,
      self.frames.is_empty() && i + 1 == self.headers.length(),
    )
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
