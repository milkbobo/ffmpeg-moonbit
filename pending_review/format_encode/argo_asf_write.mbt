// Argonaut Games ASF writer based on FFmpeg libavformat/argo_asf.c.
// Copyright (c) 2020 Zane van Iperen. LGPL-2.1-or-later.

///|
/// Wrap complete Argonaut ADPCM blocks in an ASF v2.1 audio file.
pub fn argo_asf_wrap(
  payload : Bytes,
  sample_rate : Int32,
  channels : Int32,
  name : Bytes,
) -> Bytes {
  let out : Array[Byte] = Array(capacity=44 + payload.length())
  @restricted_format_encode.wav_mux_tag(out, "ASF")
  out.push(0)
  @restricted_format_encode.wav_mux_u16(out, 2)
  @restricted_format_encode.wav_mux_u16(out, 1)
  @restricted_format_encode.wav_mux_u32(out, 1U)
  @restricted_format_encode.wav_mux_u32(out, 24U)
  for i in 0..<8 {
    out.push(if i < name.length() { name[i] } else { 0 })
  }
  @restricted_format_encode.wav_mux_u32(
    out,
    (payload.length() / (17 * channels)).reinterpret_as_uint(),
  )
  @restricted_format_encode.wav_mux_u32(out, 32U)
  @restricted_format_encode.wav_mux_u32(out, 0U)
  @restricted_format_encode.wav_mux_u16(out, sample_rate)
  @restricted_format_encode.wav_mux_u16(out, 0xffff)
  @restricted_format_encode.wav_mux_u32(
    out,
    if channels == 2 {
      15U
    } else {
      13U
    },
  )
  for byte in payload {
    out.push(byte)
  }
  Bytes::from_array(out)
}
