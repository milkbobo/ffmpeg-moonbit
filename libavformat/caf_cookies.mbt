///|
/// FLAC's CAF cookie wraps a dfLa FullBox body containing STREAMINFO.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn caf_flac_cookie(cookie : Bytes) -> Bytes? {
  guard cookie.length() >= 50 &&
    cookie[0] == 0 &&
    caf_tag(cookie, 4) == "dfLa" &&
    cookie[8] == 0 &&
    (caf_u32be(cookie, 12) & 0x7FFFFFFF) == 34 else {
    return None
  }
  Some(cookie[16:50].to_owned())
}

// The CAF Opus cookie (`caf_opus_head`) and the packet-table remux moved to
// `pending_review/format_encode` (caf_opus_mux.mbt) on 2026-12-09.
