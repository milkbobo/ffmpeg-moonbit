///|
/// Re-export the canonical `BitReader` from `restricted/shared` so all codec
/// packages (`restricted/`, `pending_review/`, `patented/`, `libavcodec/`)
/// share one type identity.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub using @shared {type BitReader}

///|
/// `ff_ctz`: number of trailing zero bits of a non-zero byte.
pub fn ctz8(v : Int32) -> Int32 {
  let mut n = 0
  while ((v >> n) & 1) == 0 {
    n = n + 1
  }
  n
}
