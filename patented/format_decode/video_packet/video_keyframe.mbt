// Video keyframe classification for the container readers, moved out of
// libavformat on 2026-12-09: the MXF essence rule (first VCL NAL unit of an
// Annex B access unit) and the MPEG-TS rule (H.264 IDR, HEVC IRAP and the
// VP9/AV1 uncompressed frame header). `ts_h264_is_idr` and `ts_hevc_is_irap`
// moved here from `patented/format_decode` so both container rules share one
// home; the codec-level parsing itself stays in the shared and decode
// packages.
/// Copyright (c) 2000-2026 the FFmpeg developers
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
using @video_shared {ff_hevc5_packet_split_annexb}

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

///|
/// Key frame flag of an MPEG-TS video PES. `av_read_frame` never marks TS
/// video packets, so the payload itself decides: H.264 needs an IDR slice,
/// HEVC an IRAP NAL unit, and VP9/AV1 the frame type of their uncompressed
/// frame header. Codecs without a rule count as non-key frames, matching the
/// previous table in `libavformat/playback_ts.mbt`; MPEG-1/2 keep the
/// demuxer's own flag and are dispatched by the caller.
pub fn ts_video_keyframe(codec : String, payload : Bytes) -> Bool {
  match codec {
    "h264" => ts_h264_is_idr(payload)
    "hevc" => ts_hevc_is_irap(payload)
    "vp9" =>
      match @video_decode.vp9_parse_frame_header(payload) {
        Ok(h) => h.keyframe
        Err(_) => false
      }
    "av1" =>
      match @video_shared.av1_parse_sequence_header(payload) {
        Ok(seq) => @video_shared.av1_frame_is_keyframe(payload, seq)
        Err(_) => false
      }
    _ => false
  }
}

///|
/// Key frame flag of an MXF essence element. Like FFmpeg's parser, Annex B
/// H.264/HEVC pictures are classified by their first VCL NAL unit, MPEG-1/2
/// pictures are classified by their picture coding type, and everything else
/// counts as a key frame.
pub fn mxf_essence_keyframe(data : Bytes, codec : String) -> Bool {
  if mpegvideo_is_codec(codec) {
    return @mpeg12_decode.first_picture_is_intra(data)
  }
  if codec != "h264" && codec != "hevc" {
    return true
  }
  let n = data.length()
  let mut pos = 0
  // An access unit can contain multiple parameter sets and SEI NALs.
  while pos + 4 <= n {
    while pos + 4 <= n &&
          !(data[pos] == b'\x00' &&
          data[pos + 1] == b'\x00' &&
          data[pos + 2] == b'\x01') {
      pos = pos + 1
    }
    if pos + 4 > n {
      break
    }
    let b0 = data[pos + 3].to_int()
    if codec == "h264" {
      let nal_type = b0 & 0x1F
      if nal_type == 1 || nal_type == 5 {
        return nal_type == 5
      }
    } else {
      let hevc_type = (b0 >> 1) & 0x3F
      if hevc_type < 32 {
        return hevc_type == 19 || hevc_type == 20
      }
    }
    pos = pos + 3
  }
  // No VCL NAL unit found in a coded stream: not a key frame.
  false
}
