///|
/// Nintendo THP / DSP ADPCM decoder and planar s16le PCM helper ported from
/// FFmpeg 9.0.3 `libavcodec/adpcm.c` (`AV_CODEC_ID_ADPCM_THP` and
/// `AV_CODEC_ID_ADPCM_THP_LE`).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Stateful Nintendo THP ADPCM decoder supporting both extradata-driven streams
/// (such as FSB3/FSB4) and per-packet-header streams (such as BRSTM/BFSTM/BCSTM).
pub struct ThpAdpcmDecoder {
  priv channels : Int32
  priv little_endian : Bool
  priv has_extradata : Bool
  priv mut has_status : Bool
  priv coeffs : FixedArray[Int32]
  priv states : Array[AdpcmChannel]
}

///|
fn thp_read_i16(data : BytesView, off : Int32, little_endian : Bool) -> Int32 {
  let a = data[off].to_int()
  let b = data[off + 1].to_int()
  adpcm_sign16(if little_endian { a | (b << 8) } else { (a << 8) | b })
}

///|
fn thp_read_u32(data : BytesView, off : Int32, little_endian : Bool) -> UInt32 {
  let b0 = data[off].to_uint()
  let b1 = data[off + 1].to_uint()
  let b2 = data[off + 2].to_uint()
  let b3 = data[off + 3].to_uint()
  if little_endian {
    b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
  } else {
    (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  }
}

///|
/// Create a Nintendo THP ADPCM decoder for 1..=14 channels.
/// Pass `extradata = Some(table)` (at least `32 * channels` bytes) for
/// containers like FSB; omit `extradata` for BRSTM/BFSTM/BCSTM where each
/// packet embeds the coefficient table and initial predictor history.
pub fn ThpAdpcmDecoder::new(
  channels : Int32,
  extradata~ : Bytes? = None,
  little_endian~ : Bool = false,
) -> Result[ThpAdpcmDecoder, String] {
  guard channels >= 1 && channels <= 14 else {
    return Err("adpcm_thp: invalid channel count")
  }
  let coeffs = FixedArray::make(channels * 16, 0)
  let mut has_extradata = false
  match extradata {
    Some(ed) => {
      guard ed.length() >= 32 * channels else {
        return Err("adpcm_thp: missing coefficient table in extradata")
      }
      let view = ed[:]
      for i = 0; i < channels * 16; i = i + 1 {
        coeffs[i] = thp_read_i16(view, i * 2, little_endian)
      }
      has_extradata = true
    }
    None => ()
  }
  Ok({
    channels,
    little_endian,
    has_extradata,
    has_status: false,
    coeffs,
    states: Array::makei(channels, _ => adpcm_channel_new()),
  })
}

///|
/// Decode one `adpcm_thp` / `adpcm_thp_le` packet into planar s16 samples
/// (`result[ch][sample]`), matching FFmpeg 9.0.3 `adpcm.c`.
pub fn ThpAdpcmDecoder::decode_planar(
  self : ThpAdpcmDecoder,
  data : BytesView,
) -> Result[Array[Array[Int32]], String] {
  let ch_count = self.channels
  let mut pos = 0
  let nb_samples = if self.has_extradata {
    let n = data.length().to_int64() * 14L / (8 * ch_count).to_int64()
    if n <= 0L || n > 0x7fffffffL {
      return Err("adpcm_thp: invalid packet size")
    }
    n.to_int()
  } else {
    let hdr_bytes = 8 + 36 * ch_count
    if data.length() < hdr_bytes {
      return Err("adpcm_thp: truncated packet header")
    }
    let coded_samples_u = thp_read_u32(data, 4, self.little_endian)
    let rem = data.length() - hdr_bytes
    let per_ch = rem / ch_count
    let mut max_samples = per_ch / 8 * 14
    if per_ch % 8 > 1 {
      max_samples += (per_ch % 8 - 1) * 2
    }
    if max_samples <= 0 || coded_samples_u == 0U {
      return Err("adpcm_thp: empty packet")
    }
    pos = 8
    for i = 0; i < ch_count * 16; i = i + 1 {
      self.coeffs[i] = thp_read_i16(data, pos, self.little_endian)
      pos += 2
    }
    if !self.has_status {
      for ch = 0; ch < ch_count; ch = ch + 1 {
        self.states[ch].sample1 = thp_read_i16(data, pos, self.little_endian)
        self.states[ch].sample2 = thp_read_i16(
          data,
          pos + 2,
          self.little_endian,
        )
        pos += 4
      }
      self.has_status = true
    } else {
      pos += ch_count * 4
    }
    if coded_samples_u.to_int64() < max_samples.to_int64() {
      coded_samples_u.reinterpret_as_int()
    } else {
      max_samples
    }
  }
  let frames = (nb_samples + 13) / 14
  let per_ch_needed = nb_samples / 14 * 8 +
    (if nb_samples % 14 > 0 { (nb_samples % 14 + 1) / 2 + 1 } else { 0 })
  if data.length() - pos < per_ch_needed * ch_count {
    return Err("adpcm_thp: truncated channel payload")
  }
  let out = Array::makei(ch_count, _ => Array::make(nb_samples, 0))
  for ch = 0; ch < ch_count; ch = ch + 1 {
    let dst = out[ch]
    let state = self.states[ch]
    let mut out_idx = 0
    for f = 0; f < frames; f = f + 1 {
      let hdr = data[pos].to_int()
      pos += 1
      let index = ch * 16 + ((hdr >> 4) & 7) * 2
      let exp = hdr & 0x0f
      let factor1 = self.coeffs[index].to_int64()
      let factor2 = self.coeffs[index + 1].to_int64()
      let mut packed = 0
      for n = 0; n < 14 && out_idx < nb_samples; n = n + 1 {
        let code = if (n & 1) == 1 {
          packed & 0x0f
        } else {
          packed = data[pos].to_int()
          pos += 1
          (packed >> 4) & 0x0f
        }
        let nibble = if code < 8 { code } else { code - 16 }
        let pred = (
            state.sample1.to_int64() * factor1 +
            state.sample2.to_int64() * factor2
          ) >>
          11
        let sample = adpcm_clip_int16(pred.to_int() + (nibble << exp))
        state.sample2 = state.sample1
        state.sample1 = sample
        dst[out_idx] = sample
        out_idx += 1
      }
    }
  }
  Ok(out)
}

///|
/// Decode planar 16-bit signed little-endian PCM (`pcm_s16le_planar`), matching
/// FFmpeg 9.0.3 `pcm.c` (`AV_CODEC_ID_PCM_S16LE_PLANAR`).
pub fn decode_pcm_s16le_planar(
  channels : Int32,
  data : Bytes,
) -> Result[Array[Array[Int32]], String] {
  guard channels > 0 else { return Err("pcm_s16le_planar: invalid channels") }
  let stride = channels * 2
  guard data.length() > 0 && data.length() % stride == 0 else {
    return Err("pcm_s16le_planar: invalid packet size")
  }
  let frames = data.length() / stride
  let plane_bytes = frames * 2
  let out = Array::makei(channels, ch => {
    let base = ch * plane_bytes
    Array::makei(frames, i => {
      let lo = data[base + i * 2].to_int()
      let hi = data[base + i * 2 + 1].to_int()
      adpcm_sign16(lo | (hi << 8))
    })
  })
  Ok(out)
}
