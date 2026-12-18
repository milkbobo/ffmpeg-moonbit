///|
/// Remaining audio container demuxers wired to WAV: Creative VOC, Portable
/// Voice Format (PVF), Ensoniq EPAF, Amiga 8SVX/16SV and MIDI Sample Dump
/// Standard (SDS). Each takes the container file and returns a standard
/// PCM/float WAV with the coded rate, channels and depth. Codecs a container
/// may legally carry but the restricted tree cannot decode (for example VOC
/// Creative ADPCM) raise `DECODE_ERROR` with the codec name.

///|
fn racc_interleave(planar : Array[Array[Int32]]) -> Array[Int32] raise {
  guard planar.length() >= 1 else { fail("restricted: empty channel data") }
  let frames = planar[0].length()
  for row in planar {
    guard row.length() == frames else {
      fail("restricted: inconsistent channel data")
    }
  }
  let out : Array[Int32] = []
  for i in 0..<frames {
    for row in planar {
      out.push(row[i])
    }
  }
  out
}

///|
fn racc_wav_from_rows(
  planar : Array[Array[Int32]],
  bits : Int,
  rate : Int,
  channels : Int,
) -> Bytes raise {
  let interleaved = racc_interleave(planar)
  acw_wav_from_samples(interleaved, bits, rate, channels)
}

///|
fn racc_pcm_u8_to_s16(data : Bytes) -> Array[Int32] {
  Array::makei(data.length(), i => (data[i].to_int() - 128) << 8)
}

///|
/// Decode a Creative VOC file to WAV. Supported codecs: pcm_u8, pcm_s16le,
/// pcm_alaw and pcm_mulaw (the FFmpeg muxer writes these); Creative ADPCM and
/// Sound Blaster Pro blocks raise `DECODE_ERROR`.
pub fn voc_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_voc_open(data))
  guard track.frames.length() > 0 else {
    fail("restricted: VOC stream has no sound blocks")
  }
  let payload : Array[Bytes] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    payload.push(data[start:start + frame.size].to_owned())
  }
  match track.codec {
    "pcm_u8" => {
      let samples : Array[Int32] = []
      for chunk in payload {
        samples.append(racc_pcm_u8_to_s16(chunk))
      }
      acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
    }
    "pcm_s16le" => {
      let bytes : Array[Byte] = []
      for chunk in payload {
        bytes.append(chunk.to_array())
      }
      let samples = Array::makei(
        bytes.length() / 2,
        i => (bytes[i * 2].to_int() | (bytes[i * 2 + 1].to_int() << 8)) << 16 >> 16,
      )
      acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
    }
    "pcm_alaw" => {
      let samples : Array[Int32] = []
      for chunk in payload {
        samples.append(@audio_decode.pcm_alaw_decode(chunk))
      }
      acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
    }
    "pcm_mulaw" => {
      let samples : Array[Int32] = []
      for chunk in payload {
        samples.append(@audio_decode.pcm_mulaw_decode(chunk))
      }
      acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
    }
    other => fail("restricted: unsupported VOC codec \{other}")
  }
}

///|
/// Decode a Portable Voice Format (PVF) file to WAV. PVF carries big-endian
/// signed PCM at 8, 16 or 32 bits; 8-bit sources are written as 16-bit WAV,
/// 16-bit as 16-bit and 32-bit as 32-bit.
pub fn pvf_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_pvf_open(data))
  racc_raw_pcm_track_to_wav(track, data)
}

///|
/// Decode an Ensoniq EPAF file to WAV. EPAF carries little- or big-endian
/// signed 16-bit PCM or 8-bit signed PCM.
pub fn epaf_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_epaf_open(data))
  racc_raw_pcm_track_to_wav(track, data)
}

///|
fn racc_raw_pcm_track_to_wav(track : @format_shared.RawAudioTrack, data : Bytes) -> Bytes raise {
  guard track.frames.length() > 0 else {
    fail("restricted: stream has no audio frames")
  }
  let bytes : Array[Byte] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    bytes.append(data[start:start + frame.size].to_array())
  }
  let payload = Bytes::from_array(bytes)
  let samples : Array[Int32] = match track.codec {
    "pcm_s8" => {
      Array::makei(payload.length(), i => payload[i].to_int() << 24 >> 24)
    }
    "pcm_s16be" => {
      Array::makei(
        payload.length() / 2,
        i => ((payload[i * 2].to_int() << 8) | payload[i * 2 + 1].to_int()) << 16 >> 16,
      )
    }
    "pcm_s32be" => {
      Array::makei(
        payload.length() / 4,
        i => (payload[i * 4].to_int() << 24) |
          (payload[i * 4 + 1].to_int() << 16) |
          (payload[i * 4 + 2].to_int() << 8) |
          payload[i * 4 + 3].to_int(),
      )
    }
    "pcm_s16le" => {
      Array::makei(
        payload.length() / 2,
        i => (payload[i * 2].to_int() | (payload[i * 2 + 1].to_int() << 8)) << 16 >> 16,
      )
    }
    other => fail("restricted: unsupported \{other} PCM track")
  }
  let (bits, mapped) = match track.codec {
    "pcm_s8" => (16, samples)
    "pcm_s32be" => (32, samples)
    _ => (16, samples)
  }
  acw_wav_from_samples(mapped, bits, track.sample_rate, track.channels)
}

///|
/// Decode an Amiga 8SVX or 16SV file to WAV. 8SVX carries planar signed 8-bit
/// PCM or Fibonacci/exponential delta coding; 16SV carries planar big-endian
/// 16-bit. Multi-channel files store one plane per channel.
pub fn svx_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_svx_open(data))
  guard track.frames.length() > 0 else {
    fail("restricted: SVX stream has no body")
  }
  let frame = track.frames[0]
  let start = frame.pos.to_int()
  let body = data[start:start + frame.size].to_owned()
  match track.codec {
    "pcm_s8_planar" => {
      let rows = racc_split_planes(body, track.channels, 1)
      racc_wav_from_rows(
        rows.map(r => Array::makei(r.length(), i => r[i].to_int() << 24 >> 24)),
        16,
        track.sample_rate,
        track.channels,
      )
    }
    "pcm_s16be_planar" => {
      let rows = @audio_decode.decode_pcm_s16be_planar(track.channels, body)
      racc_wav_from_rows(require(rows), 16, track.sample_rate, track.channels)
    }
    "8svx_fib" | "8svx_exp" => {
      let rows = @audio_decode.decode_svx_body(track.codec, track.channels, body)
      racc_wav_from_rows(require(rows), 16, track.sample_rate, track.channels)
    }
    other => fail("restricted: unsupported SVX codec \{other}")
  }
}

///|
fn racc_split_planes(body : Bytes, channels : Int, width : Int) -> Array[Bytes] {
  let plane = body.length() / channels
  Array::makei(channels, ch => {
    let base = ch * plane
    body[base:base + plane].to_owned()
  })
}

///|
/// Decode a Wideband Single-bit Data (WSD) file to an IEEE float32 WAV at one
/// eighth of the DSD rate, like `dff_to_wav`. WSD carries big-endian
/// interleaved DSD bytes.
pub fn wsd_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_wsd_open(data))
  let track = demux.track
  let channels = track.channels
  let decoder = require(
    @audio_decode.dsd_decoder_new(channels, little_endian_bits=false, planar=false),
  )
  let planes : Array[Array[Double]] = []
  for ch in 0..<channels {
    ignore(ch)
    planes.push([])
  }
  let total_bytes = track.total_samples * channels.to_int64()
  let mut produced = 0L
  for frame in track.frames {
    let start = frame.pos.to_int()
    let payload = data[start:start + frame.size].to_owned()
    let rows = require(decoder.decode_packet(payload))
    guard rows.length() == channels else {
      fail("restricted: inconsistent WSD channel data")
    }
    for ch in 0..<channels {
      planes[ch].append(rows[ch])
    }
    produced += (payload.length() / channels).to_int64()
    if produced >= total_bytes {
      break
    }
  }
  let frames_out = produced.to_int()
  guard frames_out > 0 else { fail("restricted: WSD stream has no samples") }
  racc_dsd_planes_to_wav(planes, frames_out, channels, track.sample_rate)
}

///|
fn racc_dsd_planes_to_wav(
  planes : Array[Array[Double]],
  frames_out : Int,
  channels : Int,
  rate : Int,
) -> Bytes raise {
  let mux = require(@format_encode.wav_muxer_new(rate, channels, 32, float=true))
  let interleaved : Array[Float] = []
  for i in 0..<frames_out {
    for ch in 0..<channels {
      interleaved.push(Float::from_double(planes[ch][i]))
    }
  }
  mux.write_float_samples(interleaved)
  mux.finish()
}

///|
/// Decode a MIDI Sample Dump Standard (SDS) file to a 32-bit integer WAV.
/// The demuxer expands each MIDI packet to little-endian PCM already; the
/// coded depth (from the packet header) selects the output bit depth.
pub fn sds_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_sds_open(data))
  guard demux.packets.length() > 0 else {
    fail("restricted: SDS stream has no packets")
  }
  let bits = demux.bit_depth
  guard bits > 0 && bits <= 32 else {
    fail("restricted: unsupported SDS bit depth \{bits}")
  }
  let bytes : Array[Byte] = []
  for p in demux.packets {
    bytes.append(p.data.to_array())
  }
  let payload = Bytes::from_array(bytes)
  let samples : Array[Int32] = Array::makei(
    payload.length() / 4,
    i => payload[i * 4].to_int() |
      (payload[i * 4 + 1].to_int() << 8) |
      (payload[i * 4 + 2].to_int() << 16) |
      (payload[i * 4 + 3].to_int() << 24),
  )
  let out_bits = if bits > 24 { 32 } else { 24 }
  let shift = 32 - out_bits
  acw_wav_from_samples(
    samples.map(v => v >> shift),
    out_bits,
    demux.sample_rate,
    demux.channels,
  )
}

///|
/// Extract the audio track of a Shockwave Flash (SWF) file to a WAV. The
/// audio codec is uncompressed PCM (`pcm_u8` / `pcm_s16le`), Shockwave ADPCM
/// or MP3. For MP3 streams the per-frame `skip_samples` encoder delay parsed
/// from the container is trimmed from the start.
pub fn swf_audio_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_swf_open(data))
  guard demux.packets.length() > 0 else {
    fail("restricted: SWF file has no audio packets")
  }
  match demux.codec {
    "pcm_u8" => {
      let samples : Array[Int32] = []
      for p in demux.packets {
        samples.append(racc_pcm_u8_to_s16(p.data))
      }
      acw_wav_from_samples(samples, 16, demux.sample_rate, demux.channels)
    }
    "pcm_s16le" => {
      let samples : Array[Int32] = []
      for p in demux.packets {
        let d = p.data
        samples.append(
          Array::makei(
            d.length() / 2,
            i => (d[i * 2].to_int() | (d[i * 2 + 1].to_int() << 8)) << 16 >> 16,
          ),
        )
      }
      acw_wav_from_samples(samples, 16, demux.sample_rate, demux.channels)
    }
    "adpcm_swf" => {
      let samples : Array[Int32] = []
      for p in demux.packets {
        samples.append(require(@audio_decode.decode_swf_adpcm(p.data, demux.channels)))
      }
      acw_wav_from_samples(samples, 16, demux.sample_rate, demux.channels)
    }
    "mp3" => {
      let decoder = @audio_decode.new_mp3_decoder()
      let samples : Array[Byte] = []
      for p in demux.packets {
        let pcm = require(decoder.decode_frame(p.data))
        samples.append(pcm.pcm_bytes().to_array())
      }
      guard !samples.is_empty() else {
        fail("restricted: SWF MP3 stream has no frames")
      }
      let all = Bytes::from_array(samples)
      let total = all.length() / (2 * demux.channels)
      let skip = demux.skip_samples.clamp(min=0, max=total)
      let keep = (total - skip).to_int()
      let mut trimmed : Bytes = Bytes::from_array([])
      trimmed = all[(skip * 2 * demux.channels).to_int():(keep * 2 * demux.channels).to_int()].to_owned()
      acw_wav_from_samples_bytes(trimmed, demux.sample_rate, demux.channels)
    }
    other => fail("restricted: unsupported SWF audio codec \{other}")
  }
}

///|
fn acw_wav_from_samples_bytes(
  payload : Bytes,
  rate : Int,
  channels : Int,
) -> Bytes raise {
  require(@wav_encoder.pcm_wav_write({
    channels,
    sample_rate: rate,
    bits_per_sample: 16,
    samples: payload[:],
  }))
}
///|
/// Decode the audio of a Beam Software SIFF file to a 16-bit WAV. Both the
/// sound-only form and the VBV1 video+audio form carry unsigned 8-bit mono
/// PCM; VBV1 video packets are skipped.
pub fn siff_audio_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_siff_open(data))
  guard demux.packets.length() > 0 else {
    fail("restricted: SIFF file has no audio packets")
  }
  let samples : Array[Int32] = []
  var rate = 0
  var channels = 0
  if demux.is_sound_only {
    let st = demux.streams[0]
    rate = st.sample_rate
    channels = st.channels
    for p in demux.packets {
      samples.append(racc_pcm_u8_to_s16(p.data))
    }
  } else {
    // VBV1: video packets (stream 0) are skipped; audio packets (stream 1)
    // carry unsigned 8-bit mono PCM.
    for p in demux.packets {
      guard p.stream_index == 1 else { continue }
      samples.append(racc_pcm_u8_to_s16(p.data))
    }
    rate = demux.streams[1].sample_rate
    channels = demux.streams[1].channels
  }
  guard !samples.is_empty() else {
    fail("restricted: SIFF file has no audio samples")
  }
  acw_wav_from_samples(samples, 16, rate, channels)
}
///|
/// Decode the audio track of a VR native stream (Lexicon LXF) file to a
/// 16-, 24- or 32-bit WAV. Audio packets carry per-channel planar
/// little-endian PCM (`pcm_s16le_planar`, `pcm_s24le_planar` or
/// `pcm_s32le_planar`). The 20-bit `pcm_lxf` codec packs two samples into
/// each 40-bit (5-byte) block per channel and is decoded to 32-bit WAV with
/// the same bit expansion as FFmpeg's `pcm_lxf` decoder.
pub fn lxf_audio_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_lxf_open(data))
  guard demux.audio_codec != "" else {
    fail("restricted: LXF file has no audio packets")
  }
  let planes : Array[Array[Bytes]] = []
  for p in demux.packets {
    guard p.stream_index == 1 else { continue }
    planes.push([p.data])
  }
  guard planes.length() > 0 else {
    fail("restricted: LXF file has no audio packets")
  }
  match demux.audio_codec {
    "pcm_s16le_planar" => {
      let samples : Array[Int32] = []
      for group in planes {
        let rows = require(
          @audio_decode.decode_pcm_s16le_planar(demux.channels, group[0]),
        )
        samples.append(racc_interleave(rows))
      }
      acw_wav_from_samples(samples, 16, demux.sample_rate, demux.channels)
    }
    "pcm_s24le_planar" => {
      let samples : Array[Int32] = []
      for group in planes {
        let body = group[0]
        let plane = body.length() / demux.channels
        let per = plane / 3
        for i in 0..<per {
          for ch in 0..<demux.channels {
            let at = ch * plane + i * 3
            let v = body[at].to_int() |
              (body[at + 1].to_int() << 8) |
              (body[at + 2].to_int() << 16)
            samples.push(v)
          }
        }
      }
      acw_wav_from_samples(samples, 24, demux.sample_rate, demux.channels)
    }
    "pcm_s32le_planar" => {
      let samples : Array[Int32] = []
      for group in planes {
        let body = group[0]
        let plane = body.length() / demux.channels
        let per = plane / 4
        for i in 0..<per {
          for ch in 0..<demux.channels {
            let at = ch * plane + i * 4
            let v = body[at].to_int() |
              (body[at + 1].to_int() << 8) |
              (body[at + 2].to_int() << 16) |
              (body[at + 3].to_int() << 24)
            samples.push(v)
          }
        }
      }
      acw_wav_from_samples(samples, 32, demux.sample_rate, demux.channels)
    }
    "pcm_lxf" => {
      let samples : Array[Int32] = []
      for group in planes {
        let body = group[0]
        guard body.length() % demux.channels == 0 else {
          fail("restricted: LXF pcm_lxf packet is not channel-aligned")
        }
        let plane = body.length() / demux.channels
        guard plane % 5 == 0 else {
          fail("restricted: LXF pcm_lxf packet is not 40-bit aligned")
        }
        let blocks = plane / 5
        for k in 0..<blocks {
          for ch in 0..<demux.channels {
            let at = ch * plane + k * 5
            let s0 = body[at].to_int()
            let s1 = body[at + 1].to_int()
            let s2 = body[at + 2].to_int()
            let low = (s2 << 28) |
              (s1 << 20) |
              (s0 << 12) |
              ((s2 & 0x0F) << 8) |
              s1
            samples.push(low)
          }
          for ch in 0..<demux.channels {
            let at = ch * plane + k * 5
            let s2 = body[at + 2].to_int()
            let s3 = body[at + 3].to_int()
            let s4 = body[at + 4].to_int()
            let high = (s4 << 24) |
              (s3 << 16) |
              ((s2 & 0xF0) << 8) |
              (s4 << 4) |
              (s3 >> 4)
            samples.push(high)
          }
        }
      }
      acw_wav_from_samples(samples, 32, demux.sample_rate, demux.channels)
    }
    other => fail("restricted: unsupported LXF audio codec \{other}")
  }
}