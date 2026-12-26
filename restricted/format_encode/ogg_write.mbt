// Ogg page writing shared by the Ogg/Opus, Ogg/Vorbis and Ogg/FLAC writers,
// moved from libavformat (ogg_mux.mbt) on 2026-12-09. Codec-specific muxers
// live with their codec class; this file only frames pages.
/// Copyright (c) 2007 Baptiste Coudurier <baptiste dot coudurier at free dot fr>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
pub fn ogg_write_u16(dst : Array[Byte], v : Int32) -> Unit {
  dst.push((v & 0xFF).to_byte())
  dst.push(((v >> 8) & 0xFF).to_byte())
}

///|
pub fn ogg_write_u32(dst : Array[Byte], v : UInt32) -> Unit {
  for i in 0..<4 {
    dst.push(((v >> (8 * i)) & 0xFFU).to_byte())
  }
}

///|
pub fn ogg_write_u64(dst : Array[Byte], v : Int64) -> Unit {
  for i in 0..<8 {
    dst.push(((v >> (8 * i)) & 0xFFL).to_int().to_byte())
  }
}

///|
pub fn ogg_write_crc(page : Array[Byte]) -> UInt32 {
  let mut crc = 0U
  for i, b in page {
    let v = if i >= 22 && i < 26 { 0 } else { b.to_int() }
    crc = crc ^ (v.reinterpret_as_uint() << 24)
    for _ in 0..<8 {
      crc = if (crc & 0x80000000U) != 0 {
        (crc << 1) ^ 0x04C11DB7U
      } else {
        crc << 1
      }
    }
  }
  crc
}

///|
/// Emit one page carrying several packets; the caller keeps the total lacing
/// count within 255.
pub fn ogg_write_page_multi(
  out : Array[Byte],
  serial : Int32,
  seq : Int32,
  header_type : Int32,
  granule : Int64,
  packets : Array[Bytes],
) -> Unit {
  let lacing : Array[Int32] = []
  for packet in packets {
    let mut rem = packet.length()
    while rem >= 255 {
      lacing.push(255)
      rem = rem - 255
    }
    lacing.push(rem)
  }
  let page = ogg_write_page_header(serial, seq, header_type, granule, lacing)
  for packet in packets {
    for b in packet {
      page.push(b)
    }
  }
  ogg_write_finish_page(out, page)
}

///|
pub fn ogg_write_page_header(
  serial : Int32,
  seq : Int32,
  header_type : Int32,
  granule : Int64,
  lacing : Array[Int32],
) -> Array[Byte] {
  let page : Array[Byte] = []
  page.push(b'O')
  page.push(b'g')
  page.push(b'g')
  page.push(b'S')
  page.push(b'\x00')
  page.push(header_type.to_byte())
  ogg_write_u64(page, granule)
  ogg_write_u32(page, serial.reinterpret_as_uint())
  ogg_write_u32(page, seq.reinterpret_as_uint())
  ogg_write_u32(page, 0U) // CRC placeholder
  page.push(lacing.length().to_byte())
  for lace in lacing {
    page.push(lace.to_byte())
  }
  page
}

///|
pub fn ogg_write_finish_page(out : Array[Byte], page : Array[Byte]) -> Unit {
  let crc = ogg_write_crc(page)
  page[22] = (crc & 0xFFU).to_byte()
  page[23] = ((crc >> 8) & 0xFFU).to_byte()
  page[24] = ((crc >> 16) & 0xFFU).to_byte()
  page[25] = ((crc >> 24) & 0xFFU).to_byte()
  out.append(page)
}

///|
/// Write a packet on as many pages as its lacing requires. The granule and
/// final flags belong only to the page that completes the packet.
pub fn ogg_write_packet_pages(
  out : Array[Byte],
  serial : Int32,
  first_seq : Int32,
  granule : Int64,
  packet : Bytes,
  eos : Bool,
) -> Int32 {
  let page_capacity = 255 * 255
  let mut start = 0
  let mut seq = first_seq
  while packet.length() - start >= page_capacity {
    let flags = if start == 0 { 0 } else { 1 }
    let page = ogg_write_page_header(
      serial,
      seq,
      flags,
      -1L,
      Array::make(255, 255),
    )
    for byte in packet[start:start + page_capacity] {
      page.push(byte)
    }
    ogg_write_finish_page(out, page)
    start += page_capacity
    seq += 1
  }
  let remaining = packet.length() - start
  let laces = Array::make(remaining / 255, 255)
  laces.push(remaining % 255)
  let flags = (if start > 0 { 1 } else { 0 }) | (if eos { 4 } else { 0 })
  let page = ogg_write_page_header(serial, seq, flags, granule, laces)
  for byte in packet[start:] {
    page.push(byte)
  }
  ogg_write_finish_page(out, page)
  seq + 1
}

///|
pub fn ogg_write_page(
  out : Array[Byte],
  serial : Int32,
  seq : Int32,
  header_type : Int32,
  granule : Int64,
  packet : Bytes,
) -> Unit {
  ogg_write_page_multi(out, serial, seq, header_type, granule, [packet])
}
