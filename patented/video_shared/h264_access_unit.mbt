// Moved to patented/video_shared on 2026-12-10.

///|
/// Annex B H.264 access-unit grouping for the raw demuxer. The grouping rules
/// mirror `H264Decoder::decode_annexb`: parameter sets and SEI stay with the
/// following picture, a new slice header fingerprint starts a new picture, and
/// AUD/SPS/PPS/SEI after a slice close the current unit.
///
/// Copyright (c) 2003 Michael Niedermayer.
/// LGPL-2.1-or-later. Modified for MoonBit on 2026-12-04.

///|
/// One complete Annex B access unit and its source location.
pub struct H264AccessUnit {
  data : Bytes
  pos : Int64
  is_keyframe : Bool
}

///|
priv struct H264AnnexNal {
  start : Int32
  end : Int32
  nal : H2645Nal
}

///|
fn h264_au_find_start_code(data : Bytes, from : Int32) -> Int32 {
  let mut i = from.max(0)
  while i + 2 < data.length() {
    if data[i] == b'\x00' && data[i + 1] == b'\x00' && data[i + 2] == b'\x01' {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn h264_au_start_code_start(data : Bytes, pattern : Int32) -> Int32 {
  if pattern > 0 && data[pattern - 1] == b'\x00' {
    pattern - 1
  } else {
    pattern
  }
}

///|
fn h264_au_scan_nals(data : Bytes) -> Result[Array[H264AnnexNal], String] {
  let first = h264_au_find_start_code(data, 0)
  if first < 0 {
    return Err("h264: no Annex B start code")
  }
  let mut start = h264_au_start_code_start(data, first)
  let mut search = start + 3
  let out : Array[H264AnnexNal] = []
  while true {
    let next = h264_au_find_start_code(data, search)
    let end = if next < 0 {
      data.length()
    } else {
      h264_au_start_code_start(data, next)
    }
    if end > start {
      let chunk = data[start:end].to_owned()
      let pkt = match ff_h2645_packet_split(chunk, 4, H264, false) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for nal in pkt.nals {
        out.push({ start, end, nal, })
      }
    }
    if next < 0 {
      break
    }
    start = end
    search = start + 3
  }
  if out.is_empty() {
    return Err("h264: empty Annex B stream")
  }
  Ok(out)
}

///|
fn h264_au_copy_indices(src : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  for value in src {
    out.push(value)
  }
  out
}

///|
/// Split a finite Annex B H.264 stream into access units. The returned bytes
/// retain their original start codes and escaped payloads.
pub fn ff_h264_split_access_units(
  data : Bytes,
) -> Result[Array[H264AccessUnit], String] {
  let nals = match h264_au_scan_nals(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ps = new_h264_param_sets()
  let groups : Array[Array[Int32]] = []
  let pending : Array[Int32] = []
  let mut has_slice = false
  let mut anchor : H264SliceHeader? = None
  let mut anchor_type = 0
  let mut anchor_ref_idc = 0
  for i = 0; i < nals.length(); i = i + 1 {
    let nal = nals[i].nal
    let slice = nal.nal_type == 1 || nal.nal_type == 5
    let mut new_picture = false
    if nal.nal_type == h264_nal_sps {
      let gb = BitReader::with_size(nal.data, nal.size_bits)
      gb.skip(8)
      match ff_h264_decode_seq_parameter_set(gb, ps, false) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if nal.nal_type == h264_nal_pps {
      let gb = BitReader::with_size(nal.data, nal.size_bits)
      gb.skip(8)
      match ff_h264_decode_picture_parameter_set(gb, ps, gb.size_bits()) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    if slice {
      let probe = h264_probe_slice_header(nal, ps)
      match (probe, anchor) {
        (Some(header), Some(current)) =>
          new_picture = !h264_same_picture(
            current,
            anchor_type,
            anchor_ref_idc,
            header,
            nal.nal_type,
            nal.ref_idc,
          )
        _ => {
          let gb = BitReader::with_size(nal.data, nal.size_bits)
          gb.skip(8)
          new_picture = has_slice && gb.read_ue() == 0
        }
      }
      if new_picture {
        if has_slice {
          groups.push(h264_au_copy_indices(pending))
        }
        pending.clear()
        has_slice = false
        anchor = None
      }
      anchor = probe
      anchor_type = nal.nal_type
      anchor_ref_idc = nal.ref_idc
      pending.push(i)
      has_slice = true
    } else {
      if has_slice &&
        (
          nal.nal_type == 6 ||
          nal.nal_type == 7 ||
          nal.nal_type == 8 ||
          nal.nal_type == 9
        ) {
        groups.push(h264_au_copy_indices(pending))
        pending.clear()
        has_slice = false
        anchor = None
      }
      pending.push(i)
    }
  }
  if has_slice {
    groups.push(h264_au_copy_indices(pending))
  }
  let units : Array[H264AccessUnit] = []
  for group in groups {
    if group.is_empty() {
      continue
    }
    let first = nals[group[0]]
    let last = nals[group[group.length() - 1]]
    let mut keyframe = false
    for index in group {
      if nals[index].nal.nal_type == 5 {
        keyframe = true
      }
    }
    units.push({
      data: data[first.start:last.end].to_owned(),
      pos: first.start.to_int64(),
      is_keyframe: keyframe,
    })
  }
  if units.is_empty() {
    return Err("h264: no access unit with a slice")
  }
  Ok(units)
}

///|
/// Slice header fields that delimit a picture. `h264_decode_picture_ex` rejects
/// a group whose slices disagree on them, so the Annex B grouper compares the
/// same set: a slice that differs starts a new picture even when
/// `first_mb_in_slice` is not zero, which happens when the first slices of the
/// picture were lost.
pub fn h264_same_picture(
  a : H264SliceHeader,
  a_type : Int32,
  a_ref_idc : Int32,
  b : H264SliceHeader,
  b_type : Int32,
  b_ref_idc : Int32,
) -> Bool {
  a.pps_id == b.pps_id &&
  a.frame_num == b.frame_num &&
  a.pic_order_cnt_lsb == b.pic_order_cnt_lsb &&
  a.idr_pic_id == b.idr_pic_id &&
  a.delta_pic_order_cnt_bottom == b.delta_pic_order_cnt_bottom &&
  a.delta_pic_order_cnt == b.delta_pic_order_cnt &&
  a.mmco == b.mmco &&
  a.long_term_reference == b.long_term_reference &&
  a.adaptive_ref_marking == b.adaptive_ref_marking &&
  a.no_output_of_prior_pics == b.no_output_of_prior_pics &&
  a.field_pic_flag == b.field_pic_flag &&
  a.bottom_field_flag == b.bottom_field_flag &&
  a_type == b_type &&
  a_ref_idc == b_ref_idc
}

///|
/// Parse a slice header only to fingerprint its picture. `None` means the
/// header could not be parsed yet (parameter sets still pending), in which case
/// the caller falls back to `first_mb_in_slice == 0`.
pub fn h264_probe_slice_header(
  nal : H2645Nal,
  ps : H264ParamSets,
) -> H264SliceHeader? {
  let gb = BitReader::with_size(nal.data, nal.size_bits)
  gb.skip(8)
  match ff_h264_decode_slice_header(gb, nal.nal_type, nal.ref_idc, ps) {
    Ok(value) => Some(value)
    Err(_) => None
  }
}
