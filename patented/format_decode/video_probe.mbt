// Moved H.264 and HEVC elementary-stream probes from libavformat on 2026-12-09.
// ---------------------------------------------------------------------------
// Raw H.264 (h264dec.c: h264_probe)
// ---------------------------------------------------------------------------

///|
/// `h264_probe`: require parameter sets plus an IDR or several ordinary
/// slices, and reject buffers whose start codes are mostly not NALs (pack
/// headers, PES packets, ...), which keeps a Program Stream from looking like
/// raw H.264. The score is one above MPEG-PS, matching FFmpeg's raw H.264
/// demuxer.
/// Copyright (c) 2008 Michael Niedermayer. LGPL-2.1-or-later.
/// Modified for MoonBit on 2026-12-04.
pub fn probe_h264(pd : ProbeData) -> Int32 {
  let buf = pd.buf
  let size = buf.length()
  let mut code = 0xFFFFFFFFU
  let mut sps = 0
  let mut pps = 0
  let mut idr = 0
  let mut res = 0
  let mut sli = 0
  let pps_ids = FixedArray::make(257, false)
  let sps_ids = FixedArray::make(33, false)
  // 2: any start code of this type is a NAL; 1: only with a zeroed ref_idc;
  // -1: only with a non-zero ref_idc; 0: unchecked.
  let ref_zero : FixedArray[Int32] = [
    2, 0, 0, 0, 0, -1, 1, -1, -1, 1, 1, 1, 1, -1, 2, 2, 2, 2, 2, 0, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2,
  ]
  for i = 0; i + 2 < size; i = i + 1 {
    code = (code << 8) + buf[i].to_int().reinterpret_as_uint()
    if (code & 0xFFFFFF00U) != 0x100U {
      continue
    }
    let ref_idc = (code >> 5) & 3U
    let nal_type = (code & 0x1FU).reinterpret_as_int()
    if (code & 0x80U) != 0U {
      return 0
    }
    let rz = ref_zero[nal_type]
    if (rz == 1 && ref_idc != 0U) || (rz == -1 && ref_idc == 0U) {
      return 0
    }
    if rz == 2 &&
      !(code == 0x100U && buf[i + 1] == b'\x00' && buf[i + 2] == b'\x00') {
      res = res + 1
    }
    let gb = @shared.BitReader::new(buf[i + 1:].to_owned())
    if nal_type == 1 || nal_type == 5 {
      ignore(gb.read_ue_long())
      if gb.read_ue_long() > 9UL {
        return 0
      }
      let pps_id = gb.read_ue_long()
      if pps_id > 256UL {
        return 0
      }
      if pps_ids[pps_id.to_int()] {
        if nal_type == 1 {
          sli = sli + 1
        } else {
          idr = idr + 1
        }
      }
    } else if nal_type == 7 {
      gb.skip(14)
      if gb.read(2) != 0U {
        return 0
      }
      gb.skip(8)
      let sps_id = gb.read_ue_long()
      if sps_id > 32UL {
        return 0
      }
      sps_ids[sps_id.to_int()] = true
      sps = sps + 1
    } else if nal_type == 8 {
      let pps_id = gb.read_ue_long()
      if pps_id > 256UL {
        return 0
      }
      let sps_id = gb.read_ue_long()
      if sps_id > 32UL {
        return 0
      }
      if sps_ids[sps_id.to_int()] {
        pps_ids[pps_id.to_int()] = true
        pps = pps + 1
      }
    }
  }
  if sps > 0 && pps > 0 && (idr > 0 || sli > 3) && res < sps + pps + idr {
    probe_score_extension + 1
  } else {
    0
  }
}

///|
/// `hevc_probe` (hevcdec.c): require a VPS, an SPS, a PPS and an IRAP
/// access unit. The score is one above MPEG-PS, matching FFmpeg.
/// Copyright (c) 2008 Michael Niedermayer. LGPL-2.1-or-later.
/// Modified for MoonBit on 2026-12-04.
pub fn probe_hevc(pd : ProbeData) -> Int32 {
  let buf = pd.buf
  let mut code = 0xFFFFFFFFU
  let mut vps = 0
  let mut sps = 0
  let mut pps = 0
  let mut irap = 0
  for i = 0; i + 1 < buf.length(); i = i + 1 {
    code = (code << 8) + buf[i].to_int().reinterpret_as_uint()
    if (code & 0xFFFFFF00U) != 0x100U {
      continue
    }
    let nal_type = ((code >> 1) & 0x3FU).reinterpret_as_int()
    // forbidden and reserved zero bits of the two NAL header bytes
    if (code & 0x81U) != 0U || (buf[i + 1].to_int() & 0xF8) != 0 {
      return 0
    }
    match nal_type {
      32 => vps = vps + 1
      33 => sps = sps + 1
      34 => pps = pps + 1
      // BLA, CRA and IDR NAL units
      16 | 17 | 18 | 19 | 20 | 21 => irap = irap + 1
      _ => ()
    }
  }
  if vps > 0 && sps > 0 && pps > 0 && irap > 0 {
    probe_score_extension + 1
  } else {
    0
  }
}
