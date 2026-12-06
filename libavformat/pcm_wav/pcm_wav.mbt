///|
/// A RIFF/WAVE stream with tightly packed, interleaved integer PCM samples.
/// Eight-bit samples are unsigned. Wider samples are little-endian signed.
pub(all) struct PcmWave {
  channels : Int32
  sample_rate : Int32
  bits_per_sample : Int32
  samples : BytesView
}

///|
fn pcm_u16(data : Bytes, offset : Int32) -> Int32 {
  data[offset].to_int() | (data[offset + 1].to_int() << 8)
}

///|
fn pcm_u32(data : Bytes, offset : Int32) -> Int64 {
  pcm_u16(data, offset).to_int64() |
  (pcm_u16(data, offset + 2).to_int64() << 16)
}

///|
fn pcm_frame_size(
  channels : Int32,
  rate : Int32,
  bits : Int32,
) -> Result[Int32, String] {
  guard channels > 0 && channels <= 65535 && rate > 0 else {
    return Err("WAV: invalid channel count or sample rate")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    return Err("WAV: integer PCM must use 8, 16, 24 or 32 bits")
  }
  let frame_size = channels * (bits / 8)
  guard frame_size <= 65535 &&
    rate.to_int64() * frame_size.to_int64() <= 0xffffffffL else {
    return Err("WAV: block alignment or byte rate exceeds the RIFF field size")
  }
  Ok(frame_size)
}

///|
pub fn pcm_wav_read(data : Bytes) -> Result[PcmWave, String] {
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
      guard format is None && size >= 16 && pcm_u16(data, start) == 1 else {
        return Err("WAV: expected one format chunk with PCM tag 1")
      }
      let channels = pcm_u16(data, start + 2)
      let rate = pcm_u32(data, start + 4)
      let bits = pcm_u16(data, start + 14)
      guard rate <= 0x7fffffffL else {
        return Err("WAV: sample rate exceeds supported range")
      }
      let frame_size = match pcm_frame_size(channels, rate.to_int(), bits) {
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

///|
fn pcm_write_le(out : Array[Byte], value : Int64, bytes : Int32) -> Unit {
  for i in 0..<bytes {
    out.push((value >> (i * 8)).to_byte())
  }
}

///|
pub fn PcmWave::write(self : PcmWave) -> Result[Bytes, String] {
  let frame_size = match
    pcm_frame_size(self.channels, self.sample_rate, self.bits_per_sample) {
    Ok(size) => size
    Err(error) => return Err(error)
  }
  let size = self.samples.length()
  let pad = size & 1
  guard size.to_int64() + 44 + pad.to_int64() <= 0x7fffffffL &&
    size % frame_size == 0 else {
    return Err(
      "WAV: PCM length exceeds RIFF capacity or contains a partial frame",
    )
  }
  let out = b"RIFF".to_array()
  pcm_write_le(out, size.to_int64() + pad.to_int64() + 36, 4)
  out.append(b"WAVEfmt ".to_array()[:])
  pcm_write_le(out, 16, 4)
  pcm_write_le(out, 1, 2)
  pcm_write_le(out, self.channels.to_int64(), 2)
  pcm_write_le(out, self.sample_rate.to_int64(), 4)
  pcm_write_le(out, self.sample_rate.to_int64() * frame_size.to_int64(), 4)
  pcm_write_le(out, frame_size.to_int64(), 2)
  pcm_write_le(out, self.bits_per_sample.to_int64(), 2)
  out.append(b"data".to_array()[:])
  pcm_write_le(out, size.to_int64(), 4)
  for sample in self.samples {
    out.push(sample)
  }
  if pad != 0 {
    out.push(b'\x00')
  }
  Ok(Bytes::from_array(out))
}
