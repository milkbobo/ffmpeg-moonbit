// Based on FFmpeg libavformat/mxfenc.c (LGPL-2.1-or-later).
// Copyright (c) 2008 GUCAS, Zhentan Feng and (c) 2008 Baptiste Coudurier.
// Distributed WITHOUT ANY WARRANTY.

///|
/// Inspect an Annex B access unit for MXF index flags and optional SPS metadata.
pub fn mxf_h264_frame_info(
  data : Bytes,
  read_sps : Bool,
) -> Result[(Int32, Bool, @patented_video_shared.H264Sps?), String] {
  let pkt = match
    @patented_video_shared.ff_h2645_packet_split_annexb_h264(data) {
    Ok(v) => v
    Err(e) => return Err("mxf: h264 frame: " + e)
  }
  let mut flags = 0
  let mut has_sps = false
  let mut sps : @patented_video_shared.H264Sps? = None
  for nal in pkt.nals {
    if nal.nal_type == 7 {
      flags = flags | 0x40
      if read_sps {
        let gb = @shared.BitReader::with_size(nal.data, nal.size_bits)
        gb.skip(8)
        let ps = @patented_video_shared.new_h264_param_sets()
        match
          @patented_video_shared.ff_h264_decode_seq_parameter_set(gb, ps, false) {
          Ok(_) => ()
          Err(_) => return Err("mxf: h264 frame: error parsing sps")
        }
        for candidate in ps.sps_list {
          if candidate is Some(_) {
            sps = candidate
          }
        }
        has_sps = true
      }
    } else if nal.nal_type == 8 {
      if (flags & 0x40) != 0 {
        flags = flags | 0x80
      }
    } else if nal.nal_type == 5 {
      flags = flags | 0x04
      break
    } else if nal.nal_type == 1 {
      let gb = @shared.BitReader::with_size(nal.data, nal.size_bits)
      gb.skip(8)
      ignore(gb.read_ue_long())
      let slice_type = (gb.read_ue_long() % 5UL).to_int()
      if slice_type == 0 {
        flags = flags | 0x26
      } else if slice_type == 1 {
        flags = flags | 0x33
      }
      break
    }
  }
  Ok((flags, has_sps, sps))
}

///|
// `mxf_essence_container_uls[INDEX_H264]` for the H.264 video essence.
pub let mxf_mux_h264_container_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x0D\x01\x03\x01\x02\x10\x60\x01"

///|
pub let mxf_mux_h264_element_key : Bytes = b"\x06\x0E\x2B\x34\x01\x02\x01\x01\x0D\x01\x03\x01\x15\x01\x05\x00"

///|
// `mxf_h264_codec_uls`: (profile_idc, constraint_set3 intra flag it expects
// or -1, UL) of the long-GoP rows; the AVC-Intra rows select a fixed frame
// size and are not ported.
let mxf_mux_h264_codec_uls : Array[(Int32, Int32, Bytes)] = [
  (66, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x11\x01"),
  (77, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x20\x01"),
  (88, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x30\x01"),
  (100, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x40\x01"),
  (110, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x50\x01"),
  (122, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x60\x01"),
  (244, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x70\x01"),
  (110, 1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x32\x20\x01"),
  (122, 1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x32\x30\x01"),
  (244, 1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0D\x04\x01\x02\x02\x01\x32\x40\x01"),
  (44, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0D\x04\x01\x02\x02\x01\x32\x50\x01"),
]

///|
pub fn mxf_h264_codec_ul(
  profile_idc : Int32,
  constraint_flags : Int32,
) -> Bytes {
  let intra_only = (constraint_flags >> 3) & 1
  let mut codec_ul = b""
  for (profile, wants_intra, ul) in mxf_mux_h264_codec_uls {
    if profile == profile_idc && (wants_intra < 0 || wants_intra == intra_only) {
      codec_ul = ul
    }
  }
  codec_ul
}
