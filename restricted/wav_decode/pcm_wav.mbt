///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn pcm_u16(data : Bytes, offset : Int32) -> Int32 {
  data[offset].to_int() | (data[offset + 1].to_int() << 8)
}

///|
fn pcm_u32(data : Bytes, offset : Int32) -> Int64 {
  pcm_u16(data, offset).to_int64() |
  (pcm_u16(data, offset + 2).to_int64() << 16)
}

///|
pub fn pcm_wav_read(data : Bytes) -> Result[@shared.PcmWave, String] {
  guard data.length() >= 12 &&
    data[:4] == b"RIFF"[:] &&
    data[8:12] == b"WAVE"[:] else {
    return Err("WAV: expected little-endian RIFF/WAVE")
  }
  let end = pcm_u32(data, 4) + 8
  guard end >= 12 && end <= data.length().to_int64() else {
    return Err("WAV: invalid RIFF size")
  }
  let mut offset = 12
  let mut format = None
  let mut samples = None
  while offset.to_int64() < end {
    guard offset.to_int64() + 8 <= end else {
      return Err("WAV: truncated chunk header")
    }
    let size = pcm_u32(data, offset + 4)
    let start = offset + 8
    let stop = start.to_int64() + size
    let next = stop + (size & 1L)
    guard next <= end else { return Err("WAV: truncated chunk") }
    if data[offset:offset + 4] == b"fmt "[:] {
      guard format is None && size >= 16 else {
        return Err("WAV: expected one format chunk with PCM tag 1")
      }
      let channels = pcm_u16(data, start + 2)
      let rate = pcm_u32(data, start + 4)
      let bits = pcm_u16(data, start + 14)
      let tag = pcm_u16(data, start)
      // FFmpeg writes WAVE_FORMAT_EXTENSIBLE for 24-bit and multichannel PCM.
      let extensible_pcm = tag == 0xfffe && size >= 40L &&
        pcm_u16(data, start + 16) >= 22 &&
        pcm_u16(data, start + 16).to_int64() <= size - 18L &&
        pcm_u16(data, start + 18) == bits &&
        data[start + 24:start + 40] == b"\x01\x00\x00\x00\x00\x00\x10\x00\x80\x00\x00\xaa\x00\x38\x9b\x71"[:]
      guard tag == 1 || extensible_pcm else {
        return Err("WAV: expected one format chunk with PCM tag 1")
      }
      guard rate <= 0x7fffffffL else {
        return Err("WAV: sample rate exceeds supported range")
      }
      let frame_size = match
        @shared.pcm_frame_size(channels, rate.to_int(), bits) {
        Ok(size) => size
        Err(error) => return Err(error)
      }
      guard pcm_u16(data, start + 12) == frame_size &&
        pcm_u32(data, start + 8) == rate * frame_size.to_int64() else {
        return Err("WAV: inconsistent block alignment or byte rate")
      }
      format = Some((channels, rate.to_int(), bits, frame_size))
    } else if data[offset:offset + 4] == b"data"[:] {
      guard samples is None else { return Err("WAV: multiple data chunks") }
      samples = Some(data[start:stop.to_int()])
    }
    offset = next.to_int()
  }
  guard format is Some((channels, sample_rate, bits_per_sample, frame_size)) &&
    samples is Some(samples) else {
    return Err("WAV: missing format or data chunk")
  }
  guard samples.length() % frame_size == 0 else {
    return Err("WAV: partial PCM sample frame")
  }
  Ok({ channels, sample_rate, bits_per_sample, samples, })
}
