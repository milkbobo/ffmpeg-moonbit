// Ported from FFmpeg libavformat/wavenc.c:
// Copyright (c) 2001, 2002 Fabrice Bellard
// DFPWM WaveFormat and RIFF writing split on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/wavenc.c, copyright (c) 2001, 2002 Fabrice Bellard.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {wav_dfpwm_guid}

///|
pub fn dfpwm_waveformat(rate : Int32) -> Array[Byte] {
  let fmt : Array[Byte] = []
  wav_mux_u16(fmt, 0xfffe)
  wav_mux_u16(fmt, 1)
  wav_mux_u32(fmt, rate.reinterpret_as_uint())
  wav_mux_u32(fmt, (rate / 8).reinterpret_as_uint())
  wav_mux_u16(fmt, 1)
  wav_mux_u16(fmt, 1)
  wav_mux_u16(fmt, 22)
  wav_mux_u16(fmt, 1)
  wav_mux_u32(fmt, 4U) // SPEAKER_FRONT_CENTER
  for byte in wav_dfpwm_guid {
    fmt.push(byte)
  }
  fmt
}

///|
pub fn dfpwm_riff(payload : Bytes, fmt : Array[Byte], frames : Int32) -> Bytes {
  let pad = payload.length() & 1
  let out : Array[Byte] = Array(capacity=80 + payload.length() + pad)
  wav_mux_tag(out, "RIFF")
  wav_mux_u32(out, (72 + payload.length() + pad).reinterpret_as_uint())
  wav_mux_tag(out, "WAVE")
  wav_mux_tag(out, "fmt ")
  wav_mux_u32(out, 40U)
  out.append(fmt)
  wav_mux_tag(out, "fact")
  wav_mux_u32(out, 4U)
  wav_mux_u32(out, frames.reinterpret_as_uint())
  wav_mux_tag(out, "data")
  wav_mux_u32(out, payload.length().reinterpret_as_uint())
  for byte in payload {
    out.push(byte)
  }
  if pad != 0 {
    out.push(0)
  }
  Bytes::from_array(out)
}
