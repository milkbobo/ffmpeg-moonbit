// Wave64 WAV codec dispatch remains in the complete facade.

///|
/// Honor an ADPCM fact count only when it can describe partial last-block padding.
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
  if data.length() < 40 {
    return Err("EINVAL: file too short")
  }
  if data[0:16] != w64_guid_riff {
    return Err("EINVAL: missing Wave64 riff GUID")
  }
  // riff + wave + fmt GUID and both sizes must fit (FFmpeg's 72-byte check).
  if wav_u64(data, 16) < 72L {
    return Err("EINVAL: invalid Wave64 size")
  }
  if data[24:40] != w64_guid_wave {
    return Err("EINVAL: missing Wave64 wave GUID")
  }
  let mut format : WavFormat? = None
  let mut data_ofs = -1L
  let mut data_size = 0L
  let mut sample_count = 0L
  if @format_decode.w64_visit_chunks(data, (guid, body, payload) => {
    if guid == w64_guid_fmt {
      match wav_parse_fmt(data, body, payload, false) {
        Ok(parsed) => format = Some(parsed)
        Err(e) => return Err(e)
      }
    } else if guid == w64_guid_fact {
      if payload >= 8 {
        sample_count = wav_u64(data, body)
      }
    } else if guid == w64_guid_data {
      data_ofs = body.to_int64()
      data_size = payload.to_int64()
    }
    Ok(())
  }) is Err(error) {
    return Err(error)
  }
  let fmt = match format {
    Some(f) => f
    None => return Err("EINVAL: no Wave64 fmt chunk")
  }
  if data_ofs < 0L {
    return Err("EINVAL: no Wave64 data chunk")
  }
  // FFmpeg includes alignment padding in the data chunk's size. The fact
  // count distinguishes those bytes from valid float or G.711 samples.
  if sample_count > 0L &&
    fmt.block_align > 0 &&
    (
      fmt.codec == "pcm_f32le" ||
      fmt.codec == "pcm_f64le" ||
      fmt.codec == "pcm_alaw" ||
      fmt.codec == "pcm_mulaw"
    ) {
    let align = fmt.block_align.to_int64()
    if sample_count <= data_size / align {
      let sample_bytes = sample_count * align
      if data_size - sample_bytes < 8L {
        let from = (data_ofs + sample_bytes).to_int()
        let to = (data_ofs + data_size).to_int()
        if data[from:to].iter().all(byte => byte == 0) {
          data_size = sample_bytes
        }
      }
    }
  }
  wav_build_demux(data, fmt, data_ofs, data_size, sample_count, wave64=true)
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
