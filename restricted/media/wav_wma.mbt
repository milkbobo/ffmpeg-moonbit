///|
/// Minimal RIFF/WAVE parser for WMA Pro (0x0162) and WMA Lossless (0x0163)
/// streams. Extracts WAVEFORMATEX parameters and the 18-byte codec
/// extension, and splits the data chunk into `block_align` packets.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct WavWmaStream {
  format_tag : Int
  channels : Int
  sample_rate : Int
  block_align : Int
  extra : Bytes
  payload : Bytes
}

///|
fn wav_wma_parse(data : Bytes) -> WavWmaStream raise {
  guard data.length() >= 12 && data[0:4] == b"RIFF"[:] &&
    data[8:12] == b"WAVE"[:] else {
    fail("restricted: expected a RIFF/WAVE file")
  }
  let u16 = (off : Int) => data[off].to_int() | (data[off + 1].to_int() << 8)
  let u32 = (off : Int) => u16(off) | (u16(off + 2) << 16)
  let mut pos = 12
  let mut have_fmt = false
  let mut tag = 0
  let mut channels = 0
  let mut rate = 0
  let mut block_align = 0
  let mut extra : Bytes = b""
  let mut payload : Bytes? = None
  while pos + 8 <= data.length() {
    let id = data[pos:pos + 4]
    let size = u32(pos + 4)
    guard size >= 0 && pos + 8 + size <= data.length() else {
      fail("restricted: truncated WAV chunk")
    }
    if id == b"fmt "[:] {
      guard size >= 18 else { fail("restricted: truncated WAV fmt chunk") }
      let fp = pos + 8
      tag = u16(fp)
      channels = u16(fp + 2)
      rate = u32(fp + 4)
      block_align = u16(fp + 12)
      let cb = u16(fp + 16)
      guard cb > 0 && 18 + cb <= size else {
        fail("restricted: missing WMA codec extradata")
      }
      extra = data[fp + 18:fp + 18 + cb].to_owned()
      have_fmt = true
    } else if id == b"data"[:] {
      payload = Some(data[pos + 8:pos + 8 + size].to_owned())
    }
    pos += 8 + size + (size & 1)
  }
  guard have_fmt else { fail("restricted: WAV is missing a fmt chunk") }
  guard channels > 0 && rate > 0 && block_align > 0 else {
    fail("restricted: invalid WMA WAV stream parameters")
  }
  let raw = match payload {
    Some(value) => value
    None => fail("restricted: WAV is missing a data chunk")
  }
  guard raw.length() > 0 else { fail("restricted: WAV data chunk is empty") }
  {
    format_tag: tag,
    channels,
    sample_rate: rate,
    block_align,
    extra,
    payload: raw,
  }
}

///|
fn wav_wma_packets(payload : Bytes, block_align : Int) -> Array[Bytes] {
  let out : Array[Bytes] = []
  let mut pos = 0
  while pos < payload.length() {
    let end = if pos + block_align < payload.length() {
      pos + block_align
    } else {
      payload.length()
    }
    out.push(payload[pos:end].to_owned())
    pos = end
  }
  out
}
