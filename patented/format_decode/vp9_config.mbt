// VP9 configuration record reading moved from libavformat on 2026-12-09.
// Field layout based on FFmpeg n9.0.3 libavformat/mov.c and vpcc.c.
// Copyright (c) 2001 Fabrice Bellard and (c) 2009 Baptiste Coudurier.
// Copyright (c) 2016 Google Inc. and (c) 2016 KongQun Yang.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Keep the version, profile, level and packed fields from a version 1 vpcC.
pub fn mov_vpcc_extradata(
  version : Byte,
  profile : Byte,
  level : Byte,
  packed : Byte,
) -> Bytes? {
  if version == 1 {
    Some(Bytes::from_array([version, profile, level, packed]))
  } else {
    None
  }
}

///|
/// VP9 `vpcC` (ISO/IEC 14496-15) record: version, profile, level,
/// bit depth and chroma subsampling.
pub fn vp9_parse_vpcc(extra : Bytes) -> (Int32, Int32, Int32, Int32)? {
  if extra.length() < 4 {
    return None
  }
  let profile = extra[1].to_int()
  let level = extra[2].to_int()
  let packed = extra[3].to_int()
  let depth = (packed >> 4) & 0x0F
  let chroma = (packed >> 1) & 0x07
  Some((profile, level, depth, chroma))
}
