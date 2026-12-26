///|
/// Export `DecodedAudio` as a DVD VOB / MPEG-2 Program Stream containing
/// 16-bit or 24-bit DVD LPCM (`pcm_dvd`, 48/96/44.1/32 kHz, 1–8 channels).
/// Copyright (c) 2013 Christian Schmidt
pub fn DecodedAudio::to_mpegps_lpcm(
  self : DecodedAudio,
  bits~ : Int32 = 16,
) -> Bytes raise MediaError {
  guard bits == 16 || bits == 24 else {
    raise DecodeError("mpegps mux: DVD LPCM export supports 16 or 24 bits")
  }
  guard self.channels >= 1 && self.channels <= 8 else {
    raise DecodeError("mpegps mux: DVD LPCM supports 1..8 channels")
  }
  guard self.samples.length() >= self.channels else {
    raise DecodeError("mpegps mux: missing channel planes")
  }
  let n = self.samples[0].length()
  let ch = self.channels
  let cfg = MpegPsStreamConfig::new(
    "pcm_dvd",
    self.sample_rate,
    ch,
    bits_per_sample=bits,
  )
  let mux = match MpegPsMuxer::new([cfg]) {
    Ok(m) => m
    Err(e) => raise DemuxError(e)
  }
  // DVD LPCM packs 24-bit samples in 2-sample groups per channel (4 samples for
  // stereo), so align chunk sizes to even sample counts.
  let chunk_samples = 240
  let mut pos = 0
  while pos < n {
    let mut take = (n - pos).min(chunk_samples)
    if bits == 24 && (take & 1) != 0 && pos + take < n {
      take = take - 1
    }
    let pts = pos.to_int64() * 90000L / self.sample_rate.to_int64()
    if bits == 16 {
      let raw : Array[Byte] = Array::make(take * ch * 2, b'\x00')
      let mut off = 0
      for i in pos..<(pos + take) {
        for c in 0..<ch {
          let scaled = self.samples[c][i] * 32768.0
          let mut v = if scaled >= 0.0 {
            (scaled + 0.5).to_int()
          } else {
            (scaled - 0.5).to_int()
          }
          if v < -32768 {
            v = -32768
          } else if v > 32767 {
            v = 32767
          }
          let u = v.reinterpret_as_uint()
          raw[off] = ((u >> 8) & 0xFFU).to_byte()
          raw[off + 1] = (u & 0xFFU).to_byte()
          off = off + 2
        }
      }
      match mux.write_packet(0, Bytes::from_array(raw), pts~) {
        Ok(_) => ()
        Err(e) => raise DemuxError(e)
      }
    } else {
      // 24-bit DVD LPCM: for each pair of sample frames (2 * ch samples),
      // emit the upper 16 bits BE of all 2*ch samples followed by the lower
      // 8 bits of all 2*ch samples (matching libavcodec/pcm-dvd.c).
      let pairs = take / 2
      let raw : Array[Byte] = []
      for p in 0..<pairs {
        let s0 = pos + p * 2
        let vals : Array[Int32] = []
        for k in 0..<2 {
          for c in 0..<ch {
            let scaled = self.samples[c][s0 + k] * 8388608.0
            let mut v = if scaled >= 0.0 {
              (scaled + 0.5).to_int()
            } else {
              (scaled - 0.5).to_int()
            }
            if v < -8388608 {
              v = -8388608
            } else if v > 8388607 {
              v = 8388607
            }
            vals.push(v)
          }
        }
        for v in vals {
          let u = v.reinterpret_as_uint()
          raw.push(((u >> 16) & 0xFFU).to_byte())
          raw.push(((u >> 8) & 0xFFU).to_byte())
        }
        for v in vals {
          let u = v.reinterpret_as_uint()
          raw.push((u & 0xFFU).to_byte())
        }
      }
      if !raw.is_empty() {
        match mux.write_packet(0, Bytes::from_array(raw), pts~) {
          Ok(_) => ()
          Err(e) => raise DemuxError(e)
        }
      }
    }
    pos = pos + take
  }
  mux.finish()
}
