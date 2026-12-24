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
/// pcm_alaw, pcm_mulaw and the three Creative Sound Blaster Pro ADPCM block
/// formats (`adpcm_sbpro_4` 4-bit, `adpcm_sbpro_3` 2.6-bit mono and
/// `adpcm_sbpro_2` 2-bit). Creative Technology ADPCM still raises
/// `DECODE_ERROR`.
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
    "adpcm_sbpro_4" | "adpcm_sbpro_3" | "adpcm_sbpro_2" => {
     let width = match track.codec {
       "adpcm_sbpro_4" => 4
       "adpcm_sbpro_3" => 3
       _ => 2
     }
     let decoder = require(
       @audio_decode.sbpro_decoder_new(track.channels, width),
     )
     let samples : Array[Int32] = []
     for chunk in payload {
       samples.append(require(decoder.decode_packet(chunk)))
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
}///|
fn lxf_put_u32(out : Array[Byte], value : UInt32) -> Unit {
  out.push(value.to_byte())
  out.push((value >> 8).to_byte())
  out.push((value >> 16).to_byte())
  out.push((value >> 24).to_byte())
}

///|
fn lxf_packet_header(out : Array[Byte], packet_type : UInt32) -> Int {
  let start = out.length()
  for char in "LEITCH" {
    out.push(char.to_int().to_byte())
  }
  out.push(0)
  out.push(0)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 60U)
  lxf_put_u32(out, packet_type)
  while out.length() - start < 32 {
    out.push(0)
  }
  start
}

///|
fn lxf_finish_packet_header(out : Array[Byte], start : Int) -> Unit {
  let words = (out.length() - start) / 4
  let mut sum = 0U
  for i in 0..<words {
    let at = start + i * 4
    let word = out[at].to_uint() |
      (out[at + 1].to_uint() << 8) |
      (out[at + 2].to_uint() << 16) |
      (out[at + 3].to_uint() << 24)
    sum = sum + word
  }
  lxf_put_u32(out, 0U - sum)
}

///|
fn lxf_store_u32(out : Array[Byte], offset : Int, value : UInt32) -> Unit {
  out[offset] = value.to_byte()
  out[offset + 1] = (value >> 8).to_byte()
  out[offset + 2] = (value >> 16).to_byte()
  out[offset + 3] = (value >> 24).to_byte()
}

///|
fn lxf_write_metadata(
  out : Array[Byte],
  duration_frames : Int32,
  channels : Int32,
  video_tag~ : UInt32 = 2U,
  bit_rate_mbps~ : UInt32 = 0U,
) -> Unit raise {
  let start = lxf_packet_header(out, 2U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 120U)
  while out.length() - start < 56 {
    out.push(0)
  }
  lxf_finish_packet_header(out, start)
  let data = out.length()
  while out.length() - data < 120 {
    out.push(0)
  }
  lxf_store_u32(out, data + 32, duration_frames.reinterpret_as_uint())
  // The default video codec tag 2 keeps FFmpeg's LXF header layout for an audio-only file.
  lxf_store_u32(out, data + 40, video_tag | (bit_rate_mbps << 14))
  let channels_code = match channels {
    2 => 0
    4 => 1
    8 => 2
    16 => 3
    _ => fail("restricted: LXF audio supports 2, 4, 8 or 16 channels")
  }
  lxf_store_u32(out, data + 116, (channels_code << 4).reinterpret_as_uint())
}

///|
fn lxf_write_audio_packet(
  out : Array[Byte],
  channels : Int32,
  bits : Int32,
  samples : Array[Int32],
  first_frame : Int32,
  frames : Int32,
) -> Unit {
  let start = lxf_packet_header(out, 1U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  let format = bits.reinterpret_as_uint() | (bits.reinterpret_as_uint() << 6)
  lxf_put_u32(out, format)
  lxf_put_u32(out, (1U << channels) - 1U)
  let width = bits / 8
  lxf_put_u32(out, (frames * width).reinterpret_as_uint())
  while out.length() - start < 56 {
    out.push(0)
  }
  lxf_finish_packet_header(out, start)
  for ch in 0..<channels {
    for i in 0..<frames {
      let value = samples[(first_frame + i) * channels + ch].reinterpret_as_uint()
      for byte in 0..<width {
        out.push((value >> (8 * byte)).to_byte())
      }
    }
  }
}

///|
/// Write an audio-only Leitch/Harris LXF file from 48 kHz integer PCM WAV.
/// Supported layouts mirror the restricted LXF decoder: 2, 4, 8 or 16
/// channels at 16, 24 or 32 bits per sample, stored as little-endian planar
/// PCM in 25 fps audio packets.
pub fn wav_to_lxf(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard rate == 48000 else {
    fail("restricted: LXF audio requires 48000 Hz")
  }
  guard channels == 2 || channels == 4 || channels == 8 || channels == 16 else {
    fail("restricted: LXF audio supports 2, 4, 8 or 16 channels")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: LXF PCM audio supports 16, 24 or 32 bits")
  }
  guard samples.length() % channels == 0 else {
    fail("restricted: WAV has an incomplete sample frame")
  }
  let frames = samples.length() / channels
  guard frames > 0 else { fail("restricted: LXF audio has no samples") }
  let packets = (frames + 1919) / 1920
  let out : Array[Byte] = []
  lxf_write_metadata(out, packets, channels)
  let mut first = 0
  while first < frames {
    let count = if frames - first < 1920 { frames - first } else { 1920 }
    lxf_write_audio_packet(out, channels, bits, samples, first, count)
    first += count
  }
  Bytes::from_array(out)
}

///|
fn lxf_write_video_packet(
  out : Array[Byte],
  frame : Bytes,
  video_tag : UInt32,
) -> Unit {
  let start = lxf_packet_header(out, 0U)
  lxf_put_u32(out, video_tag)
  lxf_put_u32(out, frame.length().reinterpret_as_uint())
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  lxf_finish_packet_header(out, start)
  for byte in frame {
    out.push(byte)
  }
}

///|
priv struct LxfMpegInfo {
  width : Int32
  height : Int32
  fps_num : Int32
  fps_den : Int32
  mpeg2 : Bool
  chroma_format : Int32
}

///|
/// Parse an MPEG-1/2 video sequence header at the start of `data` and the
/// following MPEG-2 sequence extension, if any.
fn lxf_mpeg_sequence(data : Bytes) -> LxfMpegInfo? {
  if data.length() < 12 ||
    data[0].to_int() != 0 ||
    data[1].to_int() != 0 ||
    data[2].to_int() != 1 ||
    data[3].to_int() != 0xB3 {
    return None
  }
  let width = (data[4].to_int() << 4) | (data[5].to_int() >> 4)
  let height = ((data[5].to_int() & 0xF) << 8) | data[6].to_int()
  if width <= 0 || height <= 0 {
    return None
  }
  let code = data[7].to_int() & 0xF
  let (fps_num, fps_den) = match code {
    1 => (24000, 1001)
    2 => (24, 1)
    3 => (25, 1)
    4 => (30000, 1001)
    5 => (30, 1)
    6 => (50, 1)
    7 => (60000, 1001)
    8 => (60, 1)
    _ => return None
  }
  let mut mpeg2 = false
  let mut chroma_format = 1
  let mut i = 12
  while i + 5 < data.length() {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      let sc = data[i + 3].to_int()
      if sc == 0x00 {
        break
      }
      if sc == 0xB5 && (data[i + 4].to_int() >> 4) == 1 {
        mpeg2 = true
        chroma_format = (data[i + 5].to_int() >> 1) & 3
        break
      }
      i += 4
    } else {
      i += 1
    }
  }
  Some({ width, height, fps_num, fps_den, mpeg2, chroma_format })
}

///|
/// Split an MPEG-1/2 elementary stream into one packet per picture, keeping
/// leading sequence/GOP headers with the picture that follows them.
fn lxf_mpeg_split(data : Bytes) -> (Array[Bytes], UInt32, Bool) raise {
  let info = match lxf_mpeg_sequence(data) {
    Some(value) => value
    None => fail("restricted: invalid MPEG-1/2 elementary stream header")
  }
  guard (info.fps_num == 25 && info.fps_den == 1) ||
    (info.fps_num == 30000 && info.fps_den == 1001) else {
    fail("restricted: LXF MPEG video requires 25 or 30000/1001 fps")
  }
  let video_tag = if !info.mpeg2 {
    1U
  } else if info.chroma_format == 1 {
    2U
  } else if info.chroma_format == 2 {
    3U
  } else {
    fail("restricted: LXF MPEG-2 supports 4:2:0 or 4:2:2 video")
  }
  (mpeg_elementary_pictures(data), video_tag, info.fps_num == 30000)
}

///|
fn mpeg_elementary_pictures(data : Bytes) -> Array[Bytes] raise {
  let packets : Array[Bytes] = []
  let mut current_start = 0
  let mut picture_seen = false
  let mut pictures = 0
  let n = data.length()
  let mut i = 0
  while i + 3 < n {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      let code = data[i + 3].to_int()
      if code == 0x00 {
        if picture_seen {
          packets.push(data[current_start:i].to_owned())
          current_start = i
        }
        picture_seen = true
        pictures += 1
        i += 4
      } else if (code == 0xB3 || code == 0xB8) && picture_seen {
        packets.push(data[current_start:i].to_owned())
        current_start = i
        picture_seen = false
        i += 4
      } else {
        i += 4
      }
    } else {
      i += 1
    }
  }
  guard pictures > 0 else {
    fail("restricted: MPEG video stream has no pictures")
  }
  if current_start < n {
    packets.push(data[current_start:n].to_owned())
  }
  guard !packets.is_empty() else {
    fail("restricted: MPEG video stream has no pictures")
  }
  packets
}

///|
fn lxf_video_source(data : Bytes) -> (Array[Bytes], UInt32, UInt32, Bool) raise {
  if data.length() >= 4 &&
    data[0].to_int() == 0 &&
    data[1].to_int() == 0 &&
    data[2].to_int() == 1 &&
    data[3].to_int() == 0xB3 {
    let (frames, video_tag, ntsc) = lxf_mpeg_split(data)
    (frames, video_tag, 0U, ntsc)
  } else if data.length() >= 2 &&
    data[0].to_int() == 0xFF &&
    data[1].to_int() == 0xD8 {
    let packets = require(@format_decode.av_image2_split(data, "mjpeg"))
    guard !packets.is_empty() else {
      fail("restricted: MJPEG stream has no frames")
    }
    for packet in packets {
      guard probe_jpeg_sof(packet) is Some(_) else {
        fail("restricted: MJPEG stream has an invalid picture header")
      }
    }
    (packets, 0U, 0U, false)
  } else {
    let frames : Array[Bytes] = []
    let mut off = 0
    let mut first_size = 0
    let mut video_tag = 4U
    let mut bit_rate = 25U
    let mut ntsc = false
    while off < data.length() {
      let info = match dv_header_info(data, off) {
        Some(value) => value
        None => fail("restricted: invalid DV frame header")
      }
      if first_size == 0 {
        first_size = info.frame_size
        ntsc = !info.pal
        if info.frame_size >= 240000 {
          video_tag = 6U
          bit_rate = if info.frame_size >= 480000 { 100U } else { 50U }
        }
      } else {
        guard info.frame_size == first_size else {
          fail("restricted: DV stream changes profile")
        }
      }
      let end = off + info.frame_size
      guard end <= data.length() else {
        fail("restricted: truncated DV frame")
      }
      frames.push(data[off:end].to_owned())
      off = end
    }
    guard !frames.is_empty() else {
      fail("restricted: DV stream has no frames")
    }
    (frames, video_tag, bit_rate, ntsc)
  }
}

///|
/// Write a video-only Leitch/Harris LXF file from a concatenated JPEG/MJPEG
/// stream (one MJPEG video packet per picture, 25 fps LXF time base).
pub fn mjpeg_to_lxf(data : Bytes) -> Bytes raise {
  let (packets, video_tag, bit_rate, _) = lxf_video_source(data)
  guard video_tag == 0U else {
    fail("restricted: MJPEG stream has an invalid picture header")
  }
  let out : Array[Byte] = []
  lxf_write_metadata(
    out,
    packets.length(),
    2,
    video_tag=video_tag,
    bit_rate_mbps=bit_rate,
  )
  for packet in packets {
    lxf_write_video_packet(out, packet, video_tag)
  }
  Bytes::from_array(out)
}

///|
/// Write a video-only Leitch/Harris LXF file from an MPEG-1 or MPEG-2
/// elementary stream by stream copy (one LXF video packet per picture).
/// MPEG-1 uses tag 1, MPEG-2 4:2:0 tag 2 and MPEG-2 4:2:2 tag 3; the frame
/// rate must be 25 or 30000/1001 fps for the LXF PAL/NTSC time bases.
pub fn mpeg_to_lxf(data : Bytes) -> Bytes raise {
  let (packets, video_tag, _, _) = lxf_video_source(data)
  guard video_tag == 1U || video_tag == 2U || video_tag == 3U else {
    fail("restricted: MPEG stream has an unsupported video tag")
  }
  let out : Array[Byte] = []
  lxf_write_metadata(
    out,
    packets.length(),
    2,
    video_tag=video_tag,
    bit_rate_mbps=0U,
  )
  for packet in packets {
    lxf_write_video_packet(out, packet, video_tag)
  }
  Bytes::from_array(out)
}

///|
priv struct MpegPictureInfo {
  temporal_reference : Int32
  picture_type : Int32
  starts_gop : Bool
}

///|
/// Read the MPEG-1/2 picture header (temporal_reference and picture_coding_type)
/// from one packet produced by `lxf_mpeg_split` (FFmpeg `mpeg12dec`
/// `picture_header` fields).
fn mpeg_picture_info(packet : Bytes, first_packet : Bool) -> MpegPictureInfo raise {
  let mut i = 0
  let mut gop = false
  let mut found = false
  let mut temporal = 0
  let mut ptype = 0
  while i + 5 < packet.length() {
    if packet[i].to_int() == 0 &&
      packet[i + 1].to_int() == 0 &&
      packet[i + 2].to_int() == 1 {
      let code = packet[i + 3].to_int()
      if code == 0xB8 || (code == 0xB3 && !first_packet) {
        gop = true
      }
      if code == 0x00 {
        temporal = (packet[i + 4].to_int() << 2) |
          (packet[i + 5].to_int() >> 6)
        ptype = (packet[i + 5].to_int() >> 3) & 7
        guard ptype >= 1 && ptype <= 3 else {
          fail("restricted: invalid MPEG picture header")
        }
        found = true
        break
      }
      i += 4
    } else {
      i += 1
    }
  }
  guard found else {
    fail("restricted: MPEG packet has no picture header")
  }
  { temporal_reference: temporal, picture_type: ptype, starts_gop: first_packet || gop }
}

///|
/// Wrap an MPEG-1 or MPEG-2 video elementary stream in a Matroska document
/// with one `V_MPEG1`/`V_MPEG2` video track by stream copy. One block is
/// written per picture in decode order; presentation timestamps come from the
/// picture header `temporal_reference` within each GOP (GOP/sequence headers
/// split groups), I pictures are marked as keyframes, and DefaultDuration /
/// Duration come from the sequence header frame rate (25 or 30000/1001 fps).
pub fn mpeg_to_mkv(data : Bytes) -> Bytes raise {
  let seq = match lxf_mpeg_sequence(data) {
    Some(value) => value
    None => fail("restricted: invalid MPEG-1/2 elementary stream header")
  }
  let (packets, video_tag, _) = lxf_mpeg_split(data)
  guard video_tag == 1U || video_tag == 2U || video_tag == 3U else {
    fail("restricted: MPEG stream has an unsupported video tag")
  }
  let codec_id = if video_tag == 1U { "V_MPEG1" } else { "V_MPEG2" }
  let infos : Array[(MpegPictureInfo, Bytes)] = []
  for idx, packet in packets {
    infos.push((mpeg_picture_info(packet, idx == 0), packet))
  }
  let display_index : Array[Int] = []
  let mut group_base = 0
  let mut i = 0
  while i < infos.length() {
    let mut j = i + 1
    while j < infos.length() {
      let (next, _) = infos[j]
      if next.starts_gop {
        break
      }
      j += 1
    }
    let mut max_ref = 0
    for k in i..<j {
      let (p, _) = infos[k]
      if p.temporal_reference > max_ref {
        max_ref = p.temporal_reference
      }
    }
    for k in i..<j {
      let (p, _) = infos[k]
      display_index.push(group_base + p.temporal_reference)
    }
    group_base += max_ref + 1
    i = j
  }
  let fps_num = seq.fps_num.to_int64()
  let fps_den = seq.fps_den.to_int64()
  let events : Array[@format_encode.MkvVideoEvent] = []
  let mut max_pts = 0L
  for k, item in infos {
    let (pic, packet) = item
    let idx = display_index[k].to_int64()
    let pts_ms = (idx * fps_den * 1000L + fps_num / 2L) / fps_num
    if pts_ms > max_pts {
      max_pts = pts_ms
    }
    events.push({
      pts_ms,
      data: packet,
      keyframe: pic.picture_type == 1,
    })
  }
  let frame_ns = fps_den * 1000000000L / fps_num
  let frame_ms = (fps_den * 1000L + fps_num - 1L) / fps_num
  let duration_ms = (max_pts + frame_ms).to_double()
  @format_encode.mkv_video_document(
    codec_id,
    b"",
    seq.width,
    seq.height,
    events,
    default_duration_ns=frame_ns.reinterpret_as_uint64(),
    duration_ms~,
  )
}

///|
/// Write a video-only Leitch/Harris LXF file from a raw DV stream (frames
/// split by the DV frame header, tag 4 for DV25 and tag 6 for DVCPRO50/100).
pub fn dv_to_lxf(data : Bytes) -> Bytes raise {
  let (frames, video_tag, bit_rate, _) = lxf_video_source(data)
  guard video_tag != 0U else { fail("restricted: invalid DV frame header") }
  let out : Array[Byte] = []
  lxf_write_metadata(
    out,
    frames.length(),
    2,
    video_tag=video_tag,
    bit_rate_mbps=bit_rate,
  )
  for frame in frames {
    lxf_write_video_packet(out, frame, video_tag)
  }
  Bytes::from_array(out)
}

///|
/// Write a synchronized A/V Leitch/Harris LXF file from a 48 kHz integer PCM
/// WAV and a raw MJPEG, DV or MPEG-1/2 video stream. MJPEG and MPEG use
/// 1920-sample audio packets (25 fps) or NTSC MPEG uses 8008-sample packets;
/// DV PAL uses 1920 samples and DV NTSC uses 8008-sample packets per five
/// video frames, matching FFmpeg's LXF demuxer rule.
pub fn wav_video_to_lxf(wav : Bytes, video : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(wav)
  guard rate == 48000 else {
    fail("restricted: LXF audio requires 48000 Hz")
  }
  guard channels == 2 || channels == 4 || channels == 8 || channels == 16 else {
    fail("restricted: LXF audio supports 2, 4, 8 or 16 channels")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: LXF PCM audio supports 16, 24 or 32 bits")
  }
  guard samples.length() % channels == 0 else {
    fail("restricted: WAV has an incomplete sample frame")
  }
  let audio_frames = samples.length() / channels
  guard audio_frames > 0 else { fail("restricted: LXF audio has no samples") }
  let (video_frames, video_tag, bit_rate, ntsc) = lxf_video_source(video)
  let audio_per_packet = if ntsc { 8008 } else { 1920 }
  let video_per_audio = if ntsc { 5 } else { 1 }
  let audio_packets = (audio_frames + audio_per_packet - 1) / audio_per_packet
  let video_count = video_frames.length()
  let audio_duration_frames = audio_packets * video_per_audio
  let duration_frames = if video_count > audio_duration_frames {
    video_count
  } else {
    audio_duration_frames
  }
  let out : Array[Byte] = []
  lxf_write_metadata(
    out,
    duration_frames,
    channels,
    video_tag=video_tag,
    bit_rate_mbps=bit_rate,
  )
  let mut video_index = 0
  let mut audio_packet = 0
  while video_index < video_count || audio_packet < audio_packets {
    let mut k = 0
    while k < video_per_audio && video_index < video_count {
      lxf_write_video_packet(out, video_frames[video_index], video_tag)
      video_index += 1
      k += 1
    }
    if audio_packet < audio_packets {
      let first = audio_packet * audio_per_packet
      let count = if audio_frames - first < audio_per_packet {
        audio_frames - first
      } else {
        audio_per_packet
      }
      lxf_write_audio_packet(out, channels, bits, samples, first, count)
      audio_packet += 1
    }
  }
  Bytes::from_array(out)
}

///|
fn spdif_u16(data : Bytes, off : Int32, big_endian : Bool) -> Int32 {
  if big_endian {
    (data[off].to_int() << 8) | data[off + 1].to_int()
  } else {
    data[off].to_int() | (data[off + 1].to_int() << 8)
  }
}

///|
fn spdif_mpeg_period(kind : Int32) -> Int32? {
  match kind {
    0x04 => Some(1536)
    0x05 | 0x06 | 0x0A => Some(4608)
    0x08 => Some(3072)
    0x09 => Some(9216)
    _ => None
  }
}

///|
priv struct SpdifMpegBurst {
  big_endian : Bool
  period : Int32
  burst : @format_shared.SpdifBurst
  coded : Bytes
}

///|
fn spdif_parse_mpeg_burst(data : Bytes, pos : Int32) -> SpdifMpegBurst? {
  guard pos >= 0 && pos + 8 <= data.length() else { return None }
  let big_endian = match @format_shared.spdif_preamble_endian(data[:], pos) {
    Some(value) => value
    None => return None
  }
  let data_type = spdif_u16(data, pos + 4, big_endian)
  let kind = data_type & 0xff
  let period = match spdif_mpeg_period(kind) {
    Some(value) => value
    None => return None
  }
  let length_code = spdif_u16(data, pos + 6, big_endian)
  let size = (length_code + 15) / 16 * 2
  guard size > 0 && size <= period - 8 && pos + 8 + size <= data.length() else {
    return None
  }
  let stored = data[pos + 8:pos + 8 + size]
  let coded = if big_endian {
    stored.to_owned()
  } else {
    @format_shared.spdif_swap_words(stored, size)
  }
  match @format_decode.spdif_mpeg_burst(coded, kind, period, big_endian) {
    Some(burst) => Some({ big_endian, period, burst, coded })
    None => None
  }
}

///|
fn spdif_find_start(data : Bytes) -> Int32? {
  let limit = data.length().min(32768)
  let mut pos = 0
  while pos + 8 <= limit {
    if data[pos] == 0x72 || data[pos] == 0xf8 {
      if @format_shared.spdif_mat_endian(data[:], pos) is Some(_) {
        return Some(pos)
      }
      if spdif_parse_mpeg_burst(data, pos) is Some(_) {
        return Some(pos)
      }
    }
    pos += 1
  }
  None
}

///|
/// Decode a raw IEC 61937 (S/PDIF) stream carrying MPEG audio or a TrueHD
/// Dolby MAT stream to a WAV. MPEG audio bursts (MP1/MP2/MP3) are collected
/// in decoder byte order and decoded through the MPEG audio path; TrueHD MAT
/// bursts are unwrapped and decoded through the restricted MLP decoder. Other
/// IEC 61937 payload types are rejected.
pub fn spdif_to_wav(data : Bytes) -> Bytes raise {
  let start = match spdif_find_start(data) {
    Some(value) => value
    None => fail("restricted: no valid IEC 61937 burst")
  }
  if @format_shared.spdif_mat_endian(data[:], start) is Some(big_endian) {
    let (sample_rate, channels, frames, _total, _end) = require(
      @format_decode.spdif_mat_index(
        data[:],
        start,
        big_endian,
        wave_padding=None,
      ),
    )
    let decoder = @audio_decode.MlpDecoder::new(true)
    let samples : Array[Int32] = []
    let mut out_rate = sample_rate
    let mut out_channels = channels
    for frame in frames {
      let packet = require(
        @format_decode.spdif_mat_packet_data(
          data[:],
          start,
          big_endian,
          frame.pos,
          frame.size,
        ),
      )
      match decoder.decode_packet(packet) {
        Ok(Some(audio)) => {
          out_rate = audio.sample_rate
          out_channels = audio.channels
          samples.append(audio.samples)
        }
        Ok(None) => ()
        Err(error) => fail("restricted: TrueHD MAT decode failed: \{error}")
      }
    }
    guard !samples.is_empty() else {
      fail("restricted: TrueHD MAT stream has no samples")
    }
    return acw_wav_from_samples(
      samples.map(value => value >> 8),
      24,
      out_rate,
      out_channels,
    )
  }
  let first = match spdif_parse_mpeg_burst(data, start) {
    Some(value) => value
    None => fail("restricted: unsupported S/PDIF burst")
  }
  let chunks : Array[Byte] = []
  let mut pos = start
  let mut current = first
  while true {
    for frame in current.burst.frames {
      let frame_pos = frame.pos.to_int()
      let frame_size = frame.size
      guard frame_pos >= 0 &&
        frame_size > 0 &&
        frame_pos + frame_size <= current.coded.length() else {
        fail("restricted: invalid S/PDIF MPEG frame span")
      }
      for i in 0..<frame_size {
        chunks.push(current.coded[frame_pos + i])
      }
    }
    let remaining = data.length() - pos
    pos += current.period.min(remaining)
    if pos >= data.length() {
      break
    }
    let next = match spdif_parse_mpeg_burst(data, pos) {
      Some(value) => value
      None => fail("restricted: invalid or truncated S/PDIF burst")
    }
    guard next.big_endian == first.big_endian &&
      next.burst.same_format(first.burst) else {
      fail("restricted: changing S/PDIF stream format")
    }
    current = next
  }
  guard !chunks.is_empty() else {
    fail("restricted: S/PDIF stream has no MPEG frames")
  }
  mpeg_audio_to_wav(Bytes::from_array(chunks))
}
