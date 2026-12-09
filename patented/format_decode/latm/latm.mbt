// Moved LOAS/LATM framing to patented/format_decode on 2026-12-09.
// Copyright (c) 2005-2006 Oded Shimon, (c) 2006-2007 Maxim Gavrilov,
// (c) 2008-2013 Alex Converse, (c) 2008-2010 Paul Kendall, and
// (c) 2010 Janne Grunau (aacdec_latm.h).
// Copyright (c) 2008 Michael Niedermayer (loasdec.c).
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @shared {type BitReader}

///|
using @patented_shared {aac_parse_asc, aac_parse_audio_specific_config}

///|
/// LOAS/LATM reader (ISO/IEC 14496-3 AudioMuxElement), following FFmpeg
/// 9.0.2 `libavcodec/aac/aacdec_latm.h::read_audio_mux_element` and
/// `libavformat/loasdec.c`: the StreamMuxConfig supplies the in-band
/// AudioSpecificConfig, and each PayloadMux slot is repacked byte-aligned so
/// the raw AAC decoder can consume it.
///
/// AAC-LC with a fixed ASC, one program/layer/subframe, same-time framing,
/// frameLengthType 0/1 and audioMuxVersionA 0.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Parsed LOAS elementary stream: the first StreamMuxConfig's
/// AudioSpecificConfig and the raw AAC access units in order.
pub struct LatmStream {
  asc : Bytes
  frames : Array[Bytes]
  /// Byte ranges [start, end) of the corresponding LOAS frames.
  frame_ranges : Array[(Int32, Int32)]
}

///|
/// `latm_get_value`: a 2-bit byte count followed by that many 8-bit groups.
fn latm_get_value(gb : BitReader) -> UInt32 {
  let length = gb.read(2).reinterpret_as_int()
  gb.read((length + 1) * 8)
}

///|
/// Repack `nbits` from the bit reader into MSB-first bytes (the final partial
/// byte is padded with zeros, like FFmpeg's `put_bits` flush).
fn latm_read_bytes(
  gb : BitReader,
  nbits : Int32,
) -> Result[Array[Byte], String] {
  if nbits < 0 || gb.bits_left() < nbits {
    return Err("latm: truncated payload")
  }
  let out : Array[Byte] = []
  let mut left = nbits
  while left >= 8 {
    out.push(gb.read(8).to_byte())
    left = left - 8
  }
  if left > 0 {
    out.push((gb.read(left).reinterpret_as_int() << (8 - left)).to_byte())
  }
  Ok(out)
}

///|
/// Parse a LOAS stream into its AudioSpecificConfig and raw AAC frames.
pub fn latm_parse_stream(data : Bytes) -> Result[LatmStream, String] {
  let frames : Array[Bytes] = []
  let frame_ranges : Array[(Int32, Int32)] = []
  let mut asc : Bytes = b""
  let mut have_config = false
  let mut frame_length_type = -1
  let mut frame_length = 0
  let mut other_data_bits = 0L
  let mut pos = 0
  while pos < data.length() {
    if data.length() - pos < 3 {
      return Err("latm: truncated LOAS header")
    }
    if data[pos].to_int() != 0x56 || (data[pos + 1].to_int() & 0xE0) != 0xE0 {
      return Err("latm: invalid LOAS sync word")
    }
    let mux_len = ((data[pos + 1].to_int() & 0x1F) << 8) |
      data[pos + 2].to_int()
    let start = pos + 3
    if mux_len == 0 || mux_len > data.length() - start {
      return Err("latm: truncated LOAS frame")
    }
    let end = start + mux_len
    let gb = BitReader::new(data[start:end].to_owned())
    if gb.read1() == 0 {
      // StreamMuxConfig
      let version = gb.read1() != 0
      let mut version_a = false
      if version {
        version_a = gb.read1() != 0
      }
      if version_a {
        return Err("latm: audioMuxVersionA is not supported")
      }
      if version {
        let _ = latm_get_value(gb) // taraFullness
      }
      if gb.read1() == 0 {
        return Err("latm: asynchronous stream framing is not supported")
      }
      if gb.read(6) != 0 {
        return Err("latm: multiple subframes are not supported")
      }
      if gb.read(4) != 0 {
        return Err("latm: multiple programs are not supported")
      }
      if gb.read(3) != 0 {
        return Err("latm: multiple layers are not supported")
      }
      let config = if !version {
        // ASC length is implied by its syntax; decode a repacked copy of the
        // remaining bits, then rewind to advance by the consumed length.
        let start_bit = gb.count()
        let rest = match latm_read_bytes(gb, gb.bits_left()) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let parsed = match
          aac_parse_asc(Bytes::from_array(rest), sync_extension=false) {
          Ok(v) => v
          Err(e) => return Err("latm: " + e)
        }
        let asc_bits = parsed.bits_consumed
        if asc_bits <= 0 || asc_bits > gb.count() - start_bit {
          return Err("latm: invalid ASC length")
        }
        gb.set_pos(start_bit)
        match latm_read_bytes(gb, asc_bits) {
          Ok(v) => Bytes::from_array(v)
          Err(e) => return Err(e)
        }
      } else {
        let asc_len = latm_get_value(gb).reinterpret_as_int()
        if asc_len <= 0 || asc_len > gb.bits_left() {
          return Err("latm: invalid ASC length")
        }
        let stored = match latm_read_bytes(gb, asc_len) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let stored = Bytes::from_array(stored)
        match aac_parse_audio_specific_config(stored) {
          Ok(_) => stored
          Err(e) => return Err("latm: " + e)
        }
      }
      if have_config && config != asc {
        return Err("latm: changing AudioSpecificConfig is not supported")
      }
      asc = config
      have_config = true
      frame_length_type = gb.read(3).reinterpret_as_int()
      if frame_length_type == 0 {
        guard gb.bits_left() >= 8 else {
          return Err("latm: truncated buffer fullness")
        }
        let _ = gb.read(8) // latmBufferFullness
      } else if frame_length_type == 1 {
        if gb.bits_left() < 9 {
          return Err("latm: truncated frame length")
        }
        frame_length = gb.read(9).reinterpret_as_int()
      } else {
        return Err("latm: unsupported frameLengthType")
      }
      guard gb.bits_left() >= 2 else {
        return Err("latm: truncated config flags")
      }
      other_data_bits = 0L
      if gb.read1() != 0 {
        if version {
          guard gb.bits_left() >= 2 else {
            return Err("latm: truncated otherData")
          }
          let length = (gb.read(2).reinterpret_as_int() + 1) * 8
          guard gb.bits_left() >= length else {
            return Err("latm: truncated otherData")
          }
          other_data_bits = gb.read(length).to_int64()
        } else {
          let mut esc = true
          while esc {
            if gb.bits_left() < 9 {
              return Err("latm: truncated otherData")
            }
            esc = gb.read1() != 0
            other_data_bits = (other_data_bits << 8) | gb.read(8).to_int64()
            guard other_data_bits <= 0x1fffL * 8L else {
              return Err("latm: invalid otherData length")
            }
          }
        }
      }
      guard gb.bits_left() >= 1 else {
        return Err("latm: truncated config CRC flag")
      }
      if gb.read1() != 0 {
        if gb.bits_left() < 8 {
          return Err("latm: truncated config CRC")
        }
        let _ = gb.read(8)
      }
    } else if !have_config {
      return Err("latm: useSameStreamMux before StreamMuxConfig")
    }
    let slot_len = if frame_length_type == 0 {
      let mut total = 0
      let mut tmp = 255
      while tmp == 255 {
        if gb.bits_left() < 8 {
          return Err("latm: truncated PayloadLengthInfo")
        }
        tmp = gb.read(8).reinterpret_as_int()
        total = total + tmp
      }
      total
    } else if frame_length_type == 1 {
      frame_length
    } else {
      return Err("latm: unsupported frameLengthType")
    }
    if slot_len * 8 > gb.bits_left() {
      return Err("latm: incomplete frame")
    }
    if other_data_bits > (gb.bits_left() - slot_len * 8).to_int64() {
      return Err("latm: truncated otherData payload")
    }
    if slot_len > 0 {
      let au = match latm_read_bytes(gb, slot_len * 8) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      frames.push(Bytes::from_array(au))
      frame_ranges.push((pos, end))
    }
    pos = end
  }
  if !have_config {
    return Err("latm: no StreamMuxConfig found")
  }
  Ok({ asc, frames, frame_ranges, })
}
