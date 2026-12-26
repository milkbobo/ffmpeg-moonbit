///|
/// Wrap an existing SSI or APM payload in its game container.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn ima_game_wrap(
  payload : Bytes,
  rate : Int32,
  channels : Int32,
  apm~ : Bool = false,
) -> Bytes {
  let out : Array[Byte] = []
  let size = payload.length().reinterpret_as_uint()
  if apm {
    @restricted_format_encode.wav_mux_u16(out, 0x2000)
    @restricted_format_encode.wav_mux_u16(out, channels)
    @restricted_format_encode.wav_mux_u32(out, rate.reinterpret_as_uint())
    @restricted_format_encode.wav_mux_u32(
      out,
      (rate * channels * 2).reinterpret_as_uint(),
    )
    @restricted_format_encode.wav_mux_u16(out, 1024)
    @restricted_format_encode.wav_mux_u16(out, 4)
    @restricted_format_encode.wav_mux_u32(out, 80U)
    @restricted_format_encode.wav_mux_tag(out, "vs12")
    @restricted_format_encode.wav_mux_u32(out, size + 100U)
    @restricted_format_encode.wav_mux_u32(out, size)
    @restricted_format_encode.wav_mux_u32(out, 0xffffffffU)
    for _ in 0..<60 {
      out.push(0)
    }
    @restricted_format_encode.wav_mux_tag(out, "DATA")
  } else {
    @restricted_format_encode.wav_mux_tag(out, "KVAG")
    @restricted_format_encode.wav_mux_u32(out, size)
    @restricted_format_encode.wav_mux_u32(out, rate.reinterpret_as_uint())
    @restricted_format_encode.wav_mux_u16(out, channels - 1)
  }
  for b in payload {
    out.push(b)
  }
  Bytes::from_array(out)
}
