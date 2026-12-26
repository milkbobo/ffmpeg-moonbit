// Wave64 WAV codec dispatch remains in the complete facade.

///|
/// Honor an ADPCM fact count only when it can describe partial last-block padding.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn w64_adpcm_tail(demux : WavDemux, frames : Int32) -> Int32 {
  guard demux.sample_count > 0L && demux.sample_count < frames.to_int64() else {
    return 0
  }
  let fmt = demux.format
  let block = fmt.block_align
  let per_block = if fmt.codec == "adpcm_yamaha" &&
    fmt.channels > 0 &&
    block <= 0x3fffffff {
    block * 2 / fmt.channels
  } else {
    @libavcodec.adpcm_wav_block_samples(
      fmt.codec,
      block,
      fmt.channels,
      fmt.bits_per_sample,
    )
  }
  let extra = frames.to_int64() - demux.sample_count
  if extra < per_block.to_int64() {
    extra.to_int()
  } else {
    0
  }
}

///|
/// Parse a Wave64 file into the shared WAV demux structure.
pub fn av_w64_open(data : Bytes) -> Result[WavDemux, String] {
  let mut format : WavFormat? = None
  let (data_ofs, data_size, sample_count) = match
    @format_decode.w64_read_audio_chunks(data, (body, payload) => {
      wav_parse_fmt(data, body, payload, false).map(parsed => {
        format = Some(parsed)
      })
    }) {
    Ok(chunks) => chunks
    Err(error) => return Err(error)
  }
  let fmt = match format {
    Some(f) => f
    None => return Err("EINVAL: no Wave64 fmt chunk")
  }
  let data_size = match fmt.codec {
    "pcm_f32le" | "pcm_f64le" | "pcm_alaw" | "pcm_mulaw" =>
      @format_decode.w64_pcm_data_size(
        data,
        data_ofs,
        data_size,
        fmt.block_align,
        sample_count,
      )
    _ => data_size
  }
  wav_build_demux(
    data,
    fmt,
    data_ofs.to_int64(),
    data_size.to_int64(),
    sample_count,
    wave64=true,
  )
}

///|
/// Export mono or stereo as float64 PCM or G.711 in Wave64.
pub fn DecodedAudio::to_w64_samples(
  self : DecodedAudio,
  codec : String,
) -> Bytes raise MediaError {
  let (bits, float, companding) = match codec {
    "pcm_f64le" => (64, true, "")
    "pcm_alaw" => (8, false, "alaw")
    "pcm_mulaw" => (8, false, "mulaw")
    _ => raise UnsupportedCodec("Wave64 export: " + codec)
  }
  let mux = match
    w64_muxer_new(self.sample_rate, self.channels, bits, float~, companding~) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let frames = self.samples[0].length()
  let words = frames.to_int64() * self.channels.to_int64()
  guard frames > 0 && words * (bits / 8).to_int64() <= 0x7fffffffL - 160L else {
    raise DecodeError("Wave64: invalid audio payload size")
  }
  if float {
    let samples = Array::makei(words.to_int(), i => {
      self.samples[i % self.channels][i / self.channels]
    })
    mux.write_float64_samples(samples[:])
  } else {
    let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
      error => raise DecodeError(error.to_string())
    }
    mux.write_samples(samples[:])
  }
  mux.finish()
}
