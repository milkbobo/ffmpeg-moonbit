// H.264 / HEVC container parameter extraction moved from libavformat
// (codec_parameters.mbt) on 2026-12-09. Field semantics follow what
// `mov_read_trak` / `matroska_parse_tracks` obtain through libavcodec's
// parameter-set parsers (`h264_ps.c` / `hevc/ps.c`); this port walks the
// shared `patented/video_shared` parsers directly.
// Copyright (c) 2003 Michael Niedermayer <michaelni@gmx.at>
// Copyright (C) 2012 - 2013 Guillaume Martres
// Copyright (C) 2012 - 2013 Mickael Raulet
// Copyright (C) 2012 - 2013 Gildas Cocherel
// Copyright (C) 2013 Vittorio Giovara

///|
/// Video parameters lifted from the first SPS of the extradata.
/// `width`/`height` are the cropped frame sizes; `fps` is the VUI timing
/// (0/0 when absent) and `sar` the VUI aspect ratio (0/1 when unspecified).
pub(all) struct H264HevcContainerParams {
  mut profile : Int32
  mut level : Int32
  mut chroma_format : Int32
  mut bit_depth : Int32
  mut pix_fmt : String
  mut width : Int32
  mut height : Int32
  mut fps_num : Int32
  mut fps_den : Int32
  mut sar_num : Int32
  mut sar_den : Int32
}

///|
fn new_h264_hevc_container_params() -> H264HevcContainerParams {
  {
    profile: 0,
    level: 0,
    chroma_format: 0,
    bit_depth: 0,
    pix_fmt: "",
    width: 0,
    height: 0,
    fps_num: 0,
    fps_den: 0,
    sar_num: 0,
    sar_den: 1,
  }
}

///|
/// FFmpeg's native-endian pixel-format names for 4:2:0/4:2:2/4:4:4/gray. */
pub fn pix_fmt_name(chroma : Int32, depth : Int32) -> String {
  let base = match chroma {
    0 => "gray"
    1 => "yuv420p"
    2 => "yuv422p"
    3 => "yuv444p"
    _ => ""
  }
  if base == "" {
    return ""
  }
  if depth == 8 {
    base
  } else {
    let suffix = "le"
    base + depth.to_string() + suffix
  }
}

///|
/// Find the first SPS in the id-indexed store (C's `ps->sps_list` walk). */
fn first_h264_sps(ps : H264ParamSets) -> H264Sps? {
  for i = 0; i < max_sps_count; i = i + 1 {
    match ps.sps_list[i] {
      Some(sps) => return Some(sps)
      None => ()
    }
  }
  None
}

///|
/// Find the first HEVC SPS. */
fn first_hevc_sps(ps : HevcParamSets) -> HevcSps? {
  for i = 0; i < hevc_max_sps_count; i = i + 1 {
    match ps.sps_list[i] {
      Some(sps) => return Some(sps)
      None => ()
    }
  }
  None
}

///|
/// Extract H.264 parameters from `avcC` (or Annex B) extradata by walking
/// the first SPS. None when the extradata does not parse.
pub fn h264_container_params(extradata : Bytes) -> H264HevcContainerParams? {
  let ps = new_h264_param_sets()
  if ff_h264_decode_extradata(extradata, ps)
    is Err(_) {
    return None
  }
  guard first_h264_sps(ps) is Some(sps) else { return None }
  let p = new_h264_hevc_container_params()
  p.profile = sps.profile_idc
  p.level = sps.level_idc
  p.chroma_format = sps.chroma_format_idc
  p.bit_depth = sps.bit_depth_luma
  p.pix_fmt = pix_fmt_name(sps.chroma_format_idc, sps.bit_depth_luma)
  let w = 16 * sps.mb_width - sps.crop_left - sps.crop_right
  let h = 16 * sps.mb_height - sps.crop_top - sps.crop_bottom
  if w > 0 {
    p.width = w
  }
  if h > 0 {
    p.height = h
  }
  if sps.timing_info_present_flag != 0 && sps.num_units_in_tick > 0 {
    p.fps_num = sps.time_scale
    p.fps_den = 2 * sps.num_units_in_tick
  }
  p.sar_num = sps.vui.sar_num
  p.sar_den = sps.vui.sar_den
  Some(p)
}

///|
/// Extract HEVC parameters from `hvcC` (or Annex B) extradata by walking
/// the first SPS. None when the extradata does not parse.
pub fn hevc_container_params(extradata : Bytes) -> H264HevcContainerParams? {
  let ps = new_hevc_param_sets()
  if ff_hevc_decode_extradata(extradata, ps, true)
    is Err(_) {
    return None
  }
  guard first_hevc_sps(ps) is Some(sps) else { return None }
  let p = new_h264_hevc_container_params()
  p.profile = sps.ptl.general_ptl.profile_idc
  p.level = sps.ptl.general_ptl.level_idc
  p.chroma_format = sps.chroma_format_idc
  p.bit_depth = sps.bit_depth
  p.pix_fmt = sps.pix_fmt
  let w = sps.width -
    sps.output_window.left_offset -
    sps.output_window.right_offset
  let h = sps.height -
    sps.output_window.top_offset -
    sps.output_window.bottom_offset
  if w > 0 {
    p.width = w
  }
  if h > 0 {
    p.height = h
  }
  if sps.vui.vui_timing_info_present_flag != 0 &&
    sps.vui.vui_num_units_in_tick > 0 {
    p.fps_num = sps.vui.vui_time_scale
    p.fps_den = sps.vui.vui_num_units_in_tick
  }
  p.sar_num = sps.vui.common.sar_num
  p.sar_den = sps.vui.common.sar_den
  Some(p)
}
