// H.264 / HEVC pure-bitstream playback helpers, moved from libavformat
// (playback.mbt and playback_ts.mbt) on 2026-12-09: hvcC parameter-set
// extraction, the Annex B private-data check and the TS keyframe checks
// (H.264 IDR slice, HEVC IRAP NAL types). NAL splitting follows the shared
// `patented/video_shared` parsers; no codec `.core` is pulled in.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
using @patented_video_shared {ff_hevc5_packet_split_annexb}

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

///|
/// True when an Annex B access unit holds an IDR slice (nal_unit_type 5) -
/// what the C's h264 parser turns into AV_PKT_FLAG_KEY, since the TS layer
/// itself does not mark keyframes. Every NAL is inspected: an IDR normally
/// follows an AUD, SPS, PPS or SEI inside the PES. (The parser also keys on
/// recovery-point SEIs, which open-GOP streams rely on; that case is not
/// covered here.)
pub fn ts_h264_is_idr(payload : Bytes) -> Bool {
  let n = payload.length()
  let mut i = 0
  while i + 3 < n {
    if payload[i].to_int() == 0 &&
      payload[i + 1].to_int() == 0 &&
      payload[i + 2].to_int() == 1 {
      if (payload[i + 3].to_int() & 0x1F) == 5 {
        return true
      }
      i = i + 3
    } else {
      i = i + 1
    }
  }
  false
}

///|
/// HEVC IRAP NAL types (BLA, IDR and CRA) are random-access points.
pub fn ts_hevc_is_irap(payload : Bytes) -> Bool {
  match ff_hevc5_packet_split_annexb(payload) {
    Ok(packet) => {
      for nal in packet.nals {
        if nal.nal_type >= 16 && nal.nal_type <= 23 {
          return true
        }
      }
      false
    }
    Err(_) => false
  }
}
