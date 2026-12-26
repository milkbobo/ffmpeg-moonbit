// IEC 61937 burst description shared by the read-side burst parser, the
// MPEG-audio burst check and the TrueHD MAT demuxer, moved from libavformat
// (spdif_demux.mbt, spdif_mat.mbt and spdif_mat_demux.mbt) on 2026-12-09.
/// Copyright (c) 2009 Bartlomiej Wolowiec
/// Copyright (c) 2010, 2020 Anssi Hannula
/// Copyright (c) 2010 Carl Eugen Hoyos
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// One validated IEC 61937 burst: the codec identity, carrier geometry and
/// the frames the payload decodes to.
pub(all) struct SpdifBurst {
  codec : String
  sample_rate : Int32
  channels : Int32
  period : Int32
  samples : Int32
  frames : Array[RawAudioFrame]
  big_endian : Bool
}

///|
/// True when both bursts describe the same stream layout.
pub fn SpdifBurst::same_format(self : SpdifBurst, other : SpdifBurst) -> Bool {
  self.codec == other.codec &&
  self.sample_rate == other.sample_rate &&
  self.channels == other.channels &&
  self.big_endian == other.big_endian
}

///|
/// Swap 16-bit words to convert between IEC 61937 carrier and decoder order.
pub fn spdif_swap_words(data : BytesView, size : Int32) -> Bytes {
  Bytes::makei(size, i => data[i ^ 1])
}

///|
/// Detect the IEC 61937 preamble and its byte order.
pub fn spdif_preamble_endian(payload : BytesView, pos : Int32) -> Bool? {
  match payload[pos:] {
    [0x72, 0xf8, 0x1f, 0x4e, _, _, _, _, ..] => Some(false)
    [0xf8, 0x72, 0x4e, 0x1f, _, _, _, _, ..] => Some(true)
    _ => None
  }
}

///|
/// Validate a type-0x16 burst preamble against the TrueHD MAT markers.
pub fn spdif_mat_endian(data : BytesView, pos : Int32) -> Bool? {
  guard data.length() - pos >= 8 + spdif_mat_payload_size &&
    spdif_preamble_endian(data, pos) is Some(big_endian) &&
    (wav_u16(data, pos + 4, big_endian) & 0xff) == 0x16 &&
    wav_u16(data, pos + 6, big_endian) == spdif_mat_payload_size else {
    return None
  }
  let swap = if big_endian { 0 } else { 1 }
  for (offset, marker) in spdif_mat_markers {
    for i in 0..<marker.length() {
      if data[pos + 8 + offset + (i ^ swap)] != marker[i] {
        return None
      }
    }
  }
  Some(big_endian)
}

///|
pub let spdif_mat_burst_size : Int32 = 61440

///|
pub let spdif_mat_payload_size : Int32 = 61424

///|
pub let spdif_mat_markers : Array[(Int32, Bytes)] = [
  (
    0, b"\x07\x9e\x00\x03\x84\x01\x01\x01\x80\x00\x56\xa5\x3b\xf4\x81\x83\x49\x80\x77\xe0",
  ),
  (30708, b"\xc3\xc1\x42\x49\x3b\xfa\x82\x83\x49\x80\x77\xe0"),
  (
    spdif_mat_payload_size - 16,
    b"\xc3\xc2\xc0\xc4\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x97\x11",
  ),
]

///|
/// Byte offsets from the IEC preamble to each MAT data band.
pub let spdif_mat_first_data : Int32 = 28

///|
pub let spdif_mat_second_data : Int32 = 30728

///|
pub let spdif_mat_band_size : Int32 = 30688

///|
/// IEC 61937 burst data type for an MPEG audio frame header (`spdifenc.c`).
/// Copyright (c) 2009 Bartlomiej Wolowiec, (c) 2010, 2020 Anssi Hannula,
/// and (c) 2010 Carl Eugen Hoyos.
pub fn spdif_mpeg_kind(payload : BytesView) -> Int32 {
  let flags = payload[1].to_int()
  let version = (flags >> 3) & 3
  let layer = 4 - ((flags >> 1) & 3)
  if version == 2 && (payload[2].to_int() & 1) != 0 {
    // Match FFmpeg's MPEG-2 extended burst selection.
    0x06
  } else if version == 3 {
    if layer == 1 {
      0x04
    } else {
      0x05
    }
  } else {
    0x07 + layer
  }
}
