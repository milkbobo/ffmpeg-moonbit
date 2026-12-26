// H.264 / HEVC pure-bitstream playback helpers, moved from libavformat
// (playback.mbt) on 2026-12-09: hvcC parameter-set extraction and the Annex B
// private-data check. NAL splitting follows the shared `patented/video_shared`
// parsers; no codec `.core` is pulled in.
/// Copyright (c) 2000-2026 the FFmpeg developers
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
//
// The TS keyframe checks (H.264 IDR slice, HEVC IRAP NAL types) moved on to
// `patented/format_decode/video_packet/video_keyframe.mbt`, where they share a
// home with the MXF essence rule.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Unroll the parameter-set NALs embedded in an hvcC record (VPS/SPS/PPS
/// and friends) into stream-format bytes - each NAL prefixed with a
/// `nal_length_size` length, exactly like the in-band slices they precede.
/// This mirrors FFmpeg's `hevc_parse_extradata` path: Matroska samples
/// never repeat the parameter sets in band, so the decoder session must be
/// seeded with them or the first slice fails with "missing PPS".
pub fn hevc_hvcc_paramsets(
  extradata : Bytes,
  nal_length_size : Int32,
) -> Bytes? {
  if extradata.length() < 23 || extradata[0].to_int() != 1 {
    return None
  }
  let out : Array[Byte] = []
  let mut pos = 22
  let num_arrays = extradata[pos].to_int()
  pos = pos + 1
  for _a = 0; _a < num_arrays; _a = _a + 1 {
    pos = pos + 1 // array_completeness + NAL_unit_type
    if pos + 2 > extradata.length() {
      return None
    }
    let num_nalus = (extradata[pos].to_int() << 8) | extradata[pos + 1].to_int()
    pos = pos + 2
    for _n = 0; _n < num_nalus; _n = _n + 1 {
      if pos + 2 > extradata.length() {
        return None
      }
      let len = (extradata[pos].to_int() << 8) | extradata[pos + 1].to_int()
      pos = pos + 2
      if len <= 0 || pos + len > extradata.length() {
        return None
      }
      for i = 0; i < nal_length_size; i = i + 1 {
        let shift = (nal_length_size - 1 - i) * 8
        out.push(((len >> shift) & 0xFF).to_byte())
      }
      for i = 0; i < len; i = i + 1 {
        out.push(extradata[pos + i])
      }
      pos = pos + len
    }
  }
  if out.length() == 0 {
    None
  } else {
    Some(Bytes::from_array(out[:]))
  }
}

///|
/// True when the HEVC extradata starts with a 3- or 4-byte Annex B start
/// code instead of an hvcC configuration record.
pub fn hevc_is_annexb(extradata : Bytes) -> Bool {
  let n = extradata.length()
  (
    n > 3 &&
    extradata[0] == b'\x00' &&
    extradata[1] == b'\x00' &&
    extradata[2] == b'\x01'
  ) ||
  (
    n > 4 &&
    extradata[0] == b'\x00' &&
    extradata[1] == b'\x00' &&
    extradata[2] == b'\x00' &&
    extradata[3] == b'\x01'
  )
}
