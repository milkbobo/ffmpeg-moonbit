// AIFF and AIFF-C writing split on 2026-12-09 from FFmpeg n9.0.3 aiffenc.c.
// Copyright (c) 2006 Patrick Guimond.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {aiff_mux_tag, aiff_mux_u16be, aiff_mux_u32be}

///|
/// Minimal AIFF PCM writer following FFmpeg 9.0.3 `aiffenc.c`: `FORM`/`AIFF`
/// with `COMM` and `SSND`, big-endian samples and the 80-bit extended sample
/// rate. The whole file is built in memory by `finish`.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct AiffMuxer {
  sample_rate : Int32
  channels : Int32
  bits : Int32
  data : Array[Byte]
}

///|
/// Encode a positive integer sample rate as an 80-bit extended float.
pub fn aiff_mux_ext80(rate : Int32) -> Array[Byte] {
  let out : Array[Byte] = []
  let mut k = 0
  let mut v = rate
  while v > 1 {
    v = v >> 1
    k = k + 1
  }
  aiff_mux_u16be(out, 16383 + k)
  let mant = rate.to_int64() << (63 - k)
  for i = 0; i < 8; i = i + 1 {
    out.push(((mant >> (56 - 8 * i)) & 0xFFL).to_int().to_byte())
  }
  out
}

///|
/// Create an AIFF writer for 8/16/24/32-bit signed PCM. AIFF stores 8-bit
/// samples signed (unlike WAV).
pub fn aiff_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  bits~ : Int32 = 16,
) -> Result[AiffMuxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 32 {
    return Err("EINVAL: invalid AIFF stream parameters")
  }
  if bits != 8 && bits != 16 && bits != 24 && bits != 32 {
    return Err("EINVAL: AIFF muxer supports 8/16/24/32-bit PCM")
  }
  Ok({ sample_rate, channels, bits, data: [], })
}

///|
pub fn AiffMuxer::write_samples(
  self : AiffMuxer,
  samples : ArrayView[Int32],
) -> Unit {
  let bytes = self.bits / 8
  for sample in samples {
    let v = sample.reinterpret_as_uint()
    for i = 0; i < bytes; i = i + 1 {
      self.data.push(((v >> (8 * (bytes - 1 - i))) & 0xFFU).to_byte())
    }
  }
}

///|
pub fn AiffMuxer::finish(self : AiffMuxer) -> Bytes {
  let block_align = self.channels * (self.bits / 8)
  let frames = self.data.length() / block_align
  let comm : Array[Byte] = []
  aiff_mux_u16be(comm, self.channels)
  aiff_mux_u32be(comm, frames.reinterpret_as_uint())
  aiff_mux_u16be(comm, self.bits)
  comm.append(aiff_mux_ext80(self.sample_rate))
  let ssnd : Array[Byte] = []
  aiff_mux_u32be(ssnd, 0U)
  aiff_mux_u32be(ssnd, 0U)
  ssnd.append(self.data)
  let out : Array[Byte] = []
  aiff_mux_tag(out, "FORM")
  aiff_mux_u32be(out, 0U) // patched below
  aiff_mux_tag(out, "AIFF")
  aiff_mux_tag(out, "COMM")
  aiff_mux_u32be(out, comm.length().reinterpret_as_uint())
  out.append(comm)
  aiff_mux_tag(out, "SSND")
  aiff_mux_u32be(out, ssnd.length().reinterpret_as_uint())
  out.append(ssnd)
  if (ssnd.length() & 1) != 0 {
    out.push(b'\x00')
  }
  let total = out.length()
  out[4] = (((total - 8) >> 24) & 0xFF).to_byte()
  out[5] = (((total - 8) >> 16) & 0xFF).to_byte()
  out[6] = (((total - 8) >> 8) & 0xFF).to_byte()
  out[7] = ((total - 8) & 0xFF).to_byte()
  Bytes::from_array(out)
}

///|
pub fn aifc_mux_compressed(
  payload : Bytes,
  rate : Int32,
  channels : Int32,
  codec_tag : String,
  bits : Int32,
  block_align : Int32,
) -> Bytes {
  let size = payload.length().reinterpret_as_uint()
  let pad = payload.length() & 1
  let out : Array[Byte] = Array(capacity=72 + payload.length() + pad)
  aiff_mux_tag(out, "FORM")
  aiff_mux_u32be(out, size + 64U + pad.reinterpret_as_uint())
  aiff_mux_tag(out, "AIFC")
  aiff_mux_tag(out, "FVER")
  aiff_mux_u32be(out, 4U)
  aiff_mux_u32be(out, 0xa2805140U)
  aiff_mux_tag(out, "COMM")
  aiff_mux_u32be(out, 24U)
  aiff_mux_u16be(out, channels)
  aiff_mux_u32be(out, size / block_align.reinterpret_as_uint())
  aiff_mux_u16be(out, bits)
  out.append(aiff_mux_ext80(rate))
  aiff_mux_tag(out, codec_tag)
  aiff_mux_u16be(out, 0)
  aiff_mux_tag(out, "SSND")
  aiff_mux_u32be(out, size + 8U)
  aiff_mux_u32be(out, 0U)
  aiff_mux_u32be(out, 0U)
  for byte in payload {
    out.push(byte)
  }
  if pad != 0 {
    out.push(0)
  }
  Bytes::from_array(out)
}
