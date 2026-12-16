///|
/// DV profile selection, ported from FFmpeg 9.0.3 `libavcodec/dv_profile.c`
/// (`ff_dv_frame_profile` and the static `dv_profiles[]` table).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2002 Fabrice Bellard
/// Copyright (c) 2003, 2004 Roman Shaposhnik
/// Copyright (c) 2006 Daniel Maas <dmaas@maasdigital.com>.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
priv struct DvProfile {
  dsf : Int
  video_stype : Int
  frame_size : Int
  difseg_size : Int
  n_difchan : Int
  height : Int
  width : Int
  pix_fmt : String
  log2_chroma_w : Int
  log2_chroma_h : Int
  bpm : Int
  block_sizes : Array[Int]
}

///|
fn DvProfile::is_hd(self : DvProfile) -> Bool {
  (self.video_stype & 0x10) != 0
}

///|
fn DvProfile::is_1080i50(self : DvProfile) -> Bool {
  self.video_stype == 0x14 && self.dsf == 1
}

///|
fn DvProfile::is_720p50(self : DvProfile) -> Bool {
  self.video_stype == 0x18 && self.dsf == 1
}

///|
let dv_profiles : Array[DvProfile] = [
  {
    dsf: 0, video_stype: 0x0, frame_size: 120000, difseg_size: 10, n_difchan: 1,
    height: 480, width: 720, pix_fmt: "yuv411p", log2_chroma_w: 2,
    log2_chroma_h: 0, bpm: 6, block_sizes: dv_block_sizes_2550,
  },
  {
    dsf: 1, video_stype: 0x0, frame_size: 144000, difseg_size: 12, n_difchan: 1,
    height: 576, width: 720, pix_fmt: "yuv420p", log2_chroma_w: 1,
    log2_chroma_h: 1, bpm: 6, block_sizes: dv_block_sizes_2550,
  },
  {
    dsf: 1, video_stype: 0x0, frame_size: 144000, difseg_size: 12, n_difchan: 1,
    height: 576, width: 720, pix_fmt: "yuv411p", log2_chroma_w: 2,
    log2_chroma_h: 0, bpm: 6, block_sizes: dv_block_sizes_2550,
  },
  {
    dsf: 0, video_stype: 0x4, frame_size: 240000, difseg_size: 10, n_difchan: 2,
    height: 480, width: 720, pix_fmt: "yuv422p", log2_chroma_w: 1,
    log2_chroma_h: 0, bpm: 6, block_sizes: dv_block_sizes_2550,
  },
  {
    dsf: 1, video_stype: 0x4, frame_size: 288000, difseg_size: 12, n_difchan: 2,
    height: 576, width: 720, pix_fmt: "yuv422p", log2_chroma_w: 1,
    log2_chroma_h: 0, bpm: 6, block_sizes: dv_block_sizes_2550,
  },
  {
    dsf: 0, video_stype: 0x14, frame_size: 480000, difseg_size: 10, n_difchan: 4,
    height: 1080, width: 1280, pix_fmt: "yuv422p", log2_chroma_w: 1,
    log2_chroma_h: 0, bpm: 8, block_sizes: dv_block_sizes_100,
  },
  {
    dsf: 1, video_stype: 0x14, frame_size: 576000, difseg_size: 12, n_difchan: 4,
    height: 1080, width: 1440, pix_fmt: "yuv422p", log2_chroma_w: 1,
    log2_chroma_h: 0, bpm: 8, block_sizes: dv_block_sizes_100,
  },
  {
    dsf: 0, video_stype: 0x18, frame_size: 240000, difseg_size: 10, n_difchan: 2,
    height: 720, width: 960, pix_fmt: "yuv422p", log2_chroma_w: 1,
    log2_chroma_h: 0, bpm: 8, block_sizes: dv_block_sizes_100,
  },
  {
    dsf: 1, video_stype: 0x18, frame_size: 288000, difseg_size: 12, n_difchan: 2,
    height: 720, width: 960, pix_fmt: "yuv422p", log2_chroma_w: 1,
    log2_chroma_h: 0, bpm: 8, block_sizes: dv_block_sizes_100,
  },
  {
    dsf: 1, video_stype: 0x1, frame_size: 144000, difseg_size: 12, n_difchan: 1,
    height: 576, width: 720, pix_fmt: "yuv420p", log2_chroma_w: 1,
    log2_chroma_h: 1, bpm: 6, block_sizes: dv_block_sizes_2550,
  },
]

///|
/// `ff_dv_frame_profile`: select the DV profile from the frame header bytes
/// (and the previous profile on corrupt input, as FFmpeg does).
fn dv_frame_profile(
  sys : DvProfile?,
  frame : Bytes,
  buf_size : Int,
) -> DvProfile? {
  if buf_size < 6 * 80 {
    return None
  }
  let hdr = frame[3].to_int()
  let vaux = frame[80 * 5 + 48 + 3].to_int()
  let dsf = (hdr & 0x80) >> 7
  let stype = vaux & 0x1f
  let pal = (vaux & 0x20) != 0
  if dsf == 1 && stype == 0 && (frame[4].to_int() & 0x07) != 0 {
    return Some(dv_profiles[2])
  }
  if dsf == 0 && pal && stype == dv_profiles[1].video_stype &&
    buf_size == dv_profiles[1].frame_size {
    return Some(dv_profiles[1])
  }
  for p in dv_profiles {
    if dsf == p.dsf && stype == p.video_stype {
      return Some(p)
    }
  }
  match sys {
    Some(p) =>
      if buf_size == p.frame_size {
        return Some(p)
      }
    None => ()
  }
  if (hdr & 0x7f) == 0x3f && vaux == 0xff {
    return Some(dv_profiles[dsf])
  }
  None
}
