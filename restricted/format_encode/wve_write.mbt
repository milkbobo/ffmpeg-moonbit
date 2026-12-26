// Psion 3 WVE writer using the format fields from wve_header.mbt.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @format_shared {wve_magic, wve_header_suffix}

///|
/// Wrap a validated mono 8 kHz A-law payload in a Psion 3 WVE header.
pub fn wve_wrap_alaw(payload : Bytes) -> Bytes {
  let out : Array[Byte] = Array(capacity=32 + payload.length())
  for byte in wve_magic {
    out.push(byte)
  }
  @format_shared.aiff_mux_u32be(out, payload.length().reinterpret_as_uint())
  for byte in wve_header_suffix {
    out.push(byte)
  }
  for byte in payload {
    out.push(byte)
  }
  Bytes::from_array(out)
}
