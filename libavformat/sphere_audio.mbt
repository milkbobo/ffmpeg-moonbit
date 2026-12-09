///|
/// Write NIST SPHERE with signed integer PCM or G.711.
pub fn DecodedAudio::to_sphere(
  self : DecodedAudio,
  codec~ : String = "pcm_s16le",
) -> Bytes raise MediaError {
  let mut encoding = None
  for (little, name, order, width, big) in sphere_encodings {
    if codec == little || codec == big {
      let be = codec != little
      encoding = Some((name, if be { "10" } else { order }, width, be))
      break
    }
  }
  guard encoding is Some((name, order, width, be)) else {
    raise UnsupportedCodec("SPHERE export: " + codec)
  }
  guard self.channels > 0 && self.channels <= 512 && self.sample_rate > 0 else {
    raise DecodeError("sphere: invalid stream parameters")
  }
  let frames = self.samples[0].length()
  let payload = frames.to_int64() * self.channels.to_int64() * width.to_int64()
  guard payload <= 0x7fffffffL - 1024L else {
    raise DecodeError("sphere: PCM exceeds output buffer limit")
  }
  let out : Array[Byte] = Array(capacity=1024 + payload.to_int())
  @format_encode.sphere_write_header(
    out, self.channels, frames, self.sample_rate, width, order~, name~,
  )
  if name == "pcm" {
    for frame in 0..<frames {
      for plane in self.samples {
        let sample = playback_pcm_quantize(plane[frame], width * 8)
        for byte in 0..<width {
          let shift = (if be { width - 1 - byte } else { byte }) * 8
          out.push((sample >> shift).to_byte())
        }
      }
    }
  } else {
    let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
      error => raise DecodeError(error.to_string())
    }
    let encoded = if name == "alaw" {
      @libavcodec.pcm_alaw_encode(samples[:])
    } else {
      @libavcodec.pcm_mulaw_encode(samples[:])
    }
    for byte in encoded {
      out.push(byte)
    }
  }
  Bytes::from_array(out)
}
