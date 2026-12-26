///|
/// Additional PCM / G.711 container conversions: Berkeley IRCAM, native SoX,
/// NIST SPHERE, Audio Visual Research (AVR) and Psion 3 WVE. Decoding uses
/// the reviewed format_decode readers and a shared RawAudioTrack-to-WAV
/// bridge; encoding uses the reviewed format_encode headers.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn pm_track_payload(
  data : Bytes,
  track : @format_shared.RawAudioTrack,
) -> Bytes {
  let out : Array[Byte] = []
  for frame in track.frames {
    out.append(acw_slice(data, frame.pos, frame.size).to_array())
  }
  Bytes::from_array(out)
}

///|
fn pm_track_to_wav(
  data : Bytes,
  track : @format_shared.RawAudioTrack,
) -> Bytes raise {
  let payload = pm_track_payload(data, track)
  match track.codec {
    "pcm_f32le" =>
      acw_float_wav_from_bits(
        payload,
        false,
        track.sample_rate,
        track.channels,
      )
    "pcm_f32be" =>
      acw_float_wav_from_bits(payload, true, track.sample_rate, track.channels)
    "pcm_f64le" | "pcm_f64be" =>
      fail("restricted: 64-bit float PCM is not supported")
    _ => {
      let (samples, bits) = acw_decode_int_samples(payload, track.codec)
      acw_wav_from_samples(samples, bits, track.sample_rate, track.channels)
    }
  }
}

///|
fn pm_rescale(
  samples : Array[Int32],
  src_bits : Int32,
  dst_bits : Int32,
) -> Array[Int32] {
  if dst_bits > src_bits {
    samples.map(s => s << (dst_bits - src_bits))
  } else if dst_bits < src_bits {
    samples.map(s => s >> (src_bits - dst_bits))
  } else {
    samples
  }
}

///|
fn pm_pack_int(samples : Array[Int32], bits : Int32, little : Bool) -> Bytes {
  let bytes = bits / 8
  let out : Array[Byte] = []
  for s in samples {
    let v = s.reinterpret_as_uint()
    if little {
      for i in 0..<bytes {
        out.push(((v >> (8 * i)) & 0xFFU).to_byte())
      }
    } else {
      for i in 0..<bytes {
        out.push(((v >> (8 * (bytes - 1 - i))) & 0xFFU).to_byte())
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn pm_encode_payload(
  data : Bytes,
  codec : String,
) -> (Bytes, Int32, Int32) raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  let payload = match codec {
    "pcm_s8" => pm_pack_int(pm_rescale(samples, bits, 8), 8, true)
    "pcm_s16le" => pm_pack_int(pm_rescale(samples, bits, 16), 16, true)
    "pcm_s16be" => pm_pack_int(pm_rescale(samples, bits, 16), 16, false)
    "pcm_s24le" => pm_pack_int(pm_rescale(samples, bits, 24), 24, true)
    "pcm_s24be" => pm_pack_int(pm_rescale(samples, bits, 24), 24, false)
    "pcm_s32le" => pm_pack_int(pm_rescale(samples, bits, 32), 32, true)
    "pcm_s32be" => pm_pack_int(pm_rescale(samples, bits, 32), 32, false)
    "pcm_alaw" => @audio_encode.pcm_alaw_encode(telem_to_s16(samples, bits))
    "pcm_mulaw" => @audio_encode.pcm_mulaw_encode(telem_to_s16(samples, bits))
    _ => fail("restricted: unsupported PCM container codec \{codec}")
  }
  (payload, channels, rate)
}

///|
/// Decode a Berkeley/IRCAM/CARL sound file to WAV. Supports signed 8/16/24/32
/// bit PCM, G.711 A-law/mu-law and 32-bit float in either byte order; 64-bit
/// float is rejected.
pub fn ircam_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.ircam_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode a native SoX (`.sox`) file to 32-bit WAV.
pub fn sox_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.sox_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode a NIST SPHERE file to WAV (signed 8/16/24/32-bit PCM or
/// A-law/mu-law, either byte order).
pub fn sphere_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.sphere_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode an Audio Visual Research (AVR) file to WAV (unsigned/signed 8-bit
/// or big-endian 16-bit PCM).
pub fn avr_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.avr_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode a Psion 3 WVE file to 16-bit WAV (mono 8 kHz G.711 A-law).
pub fn wve_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.wve_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Encode an integer PCM WAV as a Berkeley/IRCAM file. `codec` selects the
/// stored PCM format: pcm_s8, pcm_s16le, pcm_s24le, pcm_s32le, pcm_alaw or
/// pcm_mulaw. Samples are rescaled to the target depth.
pub fn wav_to_ircam(data : Bytes, codec : String) -> Bytes raise {
  let (payload, channels, rate) = pm_encode_payload(data, codec)
  require(
    @format_encode.ircam_write_pcm(payload[:], rate, channels, codec=codec),
  )
}

///|
/// Encode an integer PCM WAV as a native SoX file with signed 32-bit samples
/// (little-endian by default, big-endian when `big_endian` is true).
pub fn wav_to_sox(data : Bytes, big_endian : Bool) -> Bytes raise {
  let codec = if big_endian { "pcm_s32be" } else { "pcm_s32le" }
  let (payload, channels, rate) = pm_encode_payload(data, codec)
  require(
    @format_encode.sox_write_pcm(
      payload[:],
      rate,
      channels,
      big_endian=big_endian,
    ),
  )
}

///|
/// Encode an integer PCM WAV as a NIST SPHERE file. `codec` selects the
/// stored format: pcm_s8, pcm_s16le/be, pcm_s24le/be, pcm_s32le/be,
/// pcm_alaw or pcm_mulaw.
pub fn wav_to_sphere(data : Bytes, codec : String) -> Bytes raise {
  let (payload, channels, rate) = pm_encode_payload(data, codec)
  require(
    @format_encode.sphere_write_pcm(payload[:], rate, channels, codec=codec),
  )
}

///|
/// Encode a mono 8000 Hz integer PCM WAV as a Psion 3 WVE file (G.711 A-law).
pub fn wav_to_wve(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: WVE requires a mono 8000 Hz WAV")
  }
  let payload = @audio_encode.pcm_alaw_encode(telem_to_s16(samples, bits))
  @format_encode.wve_wrap_alaw(payload)
}
///|
/// Decode a Yamaha SMAF (MMF) audio track (Yamaha ADPCM in `Awa` chunks)
/// to signed 16-bit WAV.
pub fn mmf_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.mmf_open(data))
  guard track.codec == "adpcm_yamaha" else {
    fail("restricted: unsupported MMF audio codec \{track.codec}")
  }
  guard track.channels >= 1 && track.channels <= 2 else {
    fail("restricted: MMF supports one or two channels")
  }
  let decoder = require(
    @audio_decode.adpcm_decoder_new("adpcm_yamaha", track.channels),
  )
  let samples : Array[Int32] = []
  for frame in track.frames {
    let block = acw_slice(data, frame.pos, frame.size)
    if block.length() > 0 {
      let decoded = require(decoder.decode_block(block))
      samples.append(decoded.samples)
    }
  }
  guard !samples.is_empty() else { fail("restricted: MMF has no audio samples") }
  let want = (track.total_samples * track.channels.to_int64()).to_int()
  let trimmed = if want > 0 && want < samples.length() {
    samples[:want].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, track.sample_rate, track.channels)
}///|
fn pm_lrintf(x : Double) -> Int32 {
  let f = x.floor()
  let frac = x - f
  if frac > 0.5 {
    (f + 1.0).to_int()
  } else if frac < 0.5 {
    f.to_int()
  } else if f.to_int() % 2 == 0 {
    f.to_int()
  } else {
    (f + 1.0).to_int()
  }
}

///|
fn pm_flt_to_s16(x : Double) -> Int32 {
  let v = pm_lrintf(x * 32768.0)
  if v < -32768 {
    -32768
  } else if v > 32767 {
    32767
  } else {
    v
  }
}

///|
/// Decode a WAVE_FORMAT_MSNSIREN (0x028e) mono WAV file to 16-bit PCM WAV.
/// The Microsoft Siren decoder core returns float samples converted with
/// FFmpeg's exact `lrintf(x * 32768)` clipping rule.
pub fn msnsiren_to_wav(data : Bytes) -> Bytes raise {
  guard data.length() >= 12 && data[0:4] == b"RIFF"[:] &&
    data[8:12] == b"WAVE"[:] else {
    fail("restricted: expected a RIFF/WAVE file")
  }
  let u16 = (off : Int32) =>
    data[off].to_int() | (data[off + 1].to_int() << 8)
  let u32 = (off : Int32) => u16(off) | (u16(off + 2) << 16)
  let mut pos = 12
  let mut tag = 0
  let mut channels = 0
  let mut rate = 0
  let mut block_align = 0
  let mut have_fmt = false
  let mut payload : Bytes? = None
  while pos + 8 <= data.length() {
    let id = data[pos:pos + 4]
    let size = u32(pos + 4)
    guard size >= 0 && pos + 8 + size <= data.length() else {
      fail("restricted: truncated WAV chunk")
    }
    if id == b"fmt "[:] {
      guard size >= 16 else { fail("restricted: truncated WAV fmt chunk") }
      tag = u16(pos + 8)
      channels = u16(pos + 10)
      rate = u32(pos + 12)
      block_align = u16(pos + 20)
      have_fmt = true
    } else if id == b"data"[:] {
      payload = Some(data[pos + 8:pos + 8 + size].to_owned())
    }
    pos += 8 + size + (size & 1)
  }
  guard have_fmt else { fail("restricted: WAV is missing a fmt chunk") }
  guard tag == 0x028e else { fail("restricted: WAV is not MSN Siren (0x028e)") }
  guard channels == 1 && rate > 0 && block_align > 0 else {
    fail("restricted: invalid MSN Siren stream parameters")
  }
  let raw = match payload {
    Some(value) => value
    None => fail("restricted: WAV is missing a data chunk")
  }
  guard raw.length() % block_align == 0 else {
    fail("restricted: truncated MSN Siren block")
  }
  let decoder = require(
    @audio_decode.SirenDecoder::new(true, rate),
  )
  let samples : Array[Int32] = []
  let mut at = 0
  while at < raw.length() {
    let (used, frame) = require(decoder.decode_packet(raw[at:raw.length()].to_owned()))
    guard used > 0 && at + used <= raw.length() else {
      fail("restricted: invalid MSN Siren frame extent")
    }
    match frame {
      Some(values) =>
        for x in values {
          samples.push(pm_flt_to_s16(x))
        }
      None => ()
    }
    at += used
  }
  if samples.is_empty() {
    decoder.flush()
  }
  guard !samples.is_empty() else { fail("restricted: MSN Siren has no samples") }
  acw_wav_from_samples(samples, 16, rate, 1)
}///|
/// Decode raw RealAudio 14.4 (ra_144) packets (complete 20-byte frames) to
/// signed 16-bit mono WAV. Each 20-byte frame yields 160 samples, so a
/// packet's output length is 160 * (bytes / 20).
pub fn ra144_to_wav(data : Bytes, sample_rate : Int32) -> Bytes raise {
  guard sample_rate > 0 else {
    fail("restricted: RealAudio sample rate must be positive")
  }
  let decoder = @audio_decode.Ra144Decoder::new()
  let samples = require(decoder.decode_packet(data))
  guard !samples.is_empty() else {
    fail("restricted: RealAudio 14.4 stream has no frames")
  }
  acw_wav_from_samples(samples, 16, sample_rate, 1)
}

///|
/// Decode raw RealAudio 28.8 (ra_288) packets (38-byte frames) to signed
/// 16-bit mono WAV. Float samples are rounded and clipped like FFmpeg's
/// RealAudio conversion.
pub fn ra288_to_wav(data : Bytes, sample_rate : Int32) -> Bytes raise {
  guard sample_rate > 0 else {
    fail("restricted: RealAudio sample rate must be positive")
  }
  guard data.length() > 0 && data.length() % 38 == 0 else {
    fail("restricted: RealAudio 28.8 requires complete 38-byte packets")
  }
  let decoder = require(@audio_decode.Ra288Decoder::new(38))
  let samples : Array[Int32] = []
  let mut at = 0
  while at < data.length() {
    let frame = require(decoder.decode_packet(data[at:at + 38].to_owned()))
    for x in frame {
      samples.push(
        (x * 32768.0).round().clamp(min=-32768.0, max=32767.0).to_int(),
      )
    }
    at += 38
  }
  acw_wav_from_samples(samples, 16, sample_rate, 1)
}///|
/// Decode complete `block_align`-sized ATRAC3 packets to a signed 16-bit
/// WAV. Shared by the WAV and OMA container entry points; each packet
/// decodes to 1024 samples per channel.
fn atrac3_raw_to_wav(
  channels : Int,
  rate : Int,
  block_align : Int,
  extra : Bytes,
  raw : Bytes,
) -> Bytes raise {
  guard raw.length() > 0 && raw.length() % block_align == 0 else {
    fail("restricted: ATRAC3 stream has incomplete packets")
  }
  let decoder = require(
    @audio_decode.Atrac3Decoder::new(channels, block_align, extra),
  )
  let samples : Array[Int32] = []
  let mut at = 0
  while at < raw.length() {
    let frame = require(
      decoder.decode_frame(raw[at:at + block_align].to_owned()),
    )
    for i in 0..<1024 {
      for ch in 0..<channels {
        if ch < frame.length() && i < frame[ch].length() {
          samples.push(pm_flt_to_s16(frame[ch][i]))
        }
      }
    }
    at += block_align
  }
  guard !samples.is_empty() else { fail("restricted: ATRAC3 has no samples") }
  acw_wav_from_samples(samples, 16, rate, channels)
}

///|
/// Decode an ATRAC3 stream stored in a WAV container (format tag 0x0270)
/// to signed 16-bit WAV. The WAV `fmt ` extension carries the 14-byte
/// ATRAC3 codec data; each `block_align` packet decodes to 1024 samples per
/// channel.
pub fn atrac3_to_wav(data : Bytes) -> Bytes raise {
  guard data.length() >= 12 && data[0:4] == b"RIFF"[:] &&
    data[8:12] == b"WAVE"[:] else {
    fail("restricted: expected a RIFF/WAVE file")
  }
  let u16 = (off : Int32) =>
    data[off].to_int() | (data[off + 1].to_int() << 8)
  let u32 = (off : Int32) => u16(off) | (u16(off + 2) << 16)
  let mut pos = 12
  let mut tag = 0
  let mut channels = 0
  let mut rate = 0
  let mut block_align = 0
  let mut extra : Bytes = b""
  let mut have_fmt = false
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
        fail("restricted: missing ATRAC3 codec extradata")
      }
      extra = data[fp + 18:fp + 18 + cb].to_owned()
      have_fmt = true
    } else if id == b"data"[:] {
      payload = Some(data[pos + 8:pos + 8 + size].to_owned())
    }
    pos += 8 + size + (size & 1)
  }
  guard have_fmt else { fail("restricted: WAV is missing a fmt chunk") }
  guard tag == 0x0270 else { fail("restricted: WAV is not ATRAC3 (0x0270)") }
  guard channels >= 1 && channels <= 8 && rate > 0 && block_align > 0 else {
    fail("restricted: invalid ATRAC3 stream parameters")
  }
  let raw = match payload {
    Some(value) => value
    None => fail("restricted: WAV is missing a data chunk")
  }
  atrac3_raw_to_wav(channels, rate, block_align, extra, raw)
}///|
/// Decode a Sierra SOL file to signed 16-bit WAV. Handles the raw PCM
/// variants (`pcm_u8`, `pcm_s16le`) and the three stateful SOL DPCM modes.
pub fn sol_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.sol_open(data))
  match track.codec {
    "sol_dpcm" => {
      let mode = @format_decode.sol_dpcm_mode(data)
      let decoder = require(
        @audio_decode.SolDpcmDecoder::new(mode, track.channels),
      )
      let samples : Array[Int32] = []
      for frame in track.frames {
        let block = acw_slice(data, frame.pos, frame.size)
        if block.length() > 0 {
          samples.append(require(decoder.decode(block[:])))
        }
      }
      guard !samples.is_empty() else {
        fail("restricted: SOL DPCM stream has no samples")
      }
      acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
    }
    _ => {
      let payload = pm_track_payload(data, track)
      let (samples, bits) = acw_decode_int_samples(payload, track.codec)
      if bits == 8 {
        acw_wav_from_samples(
          samples.map(s => s << 8),
          16,
          track.sample_rate,
          track.channels,
        )
      } else {
        acw_wav_from_samples(
          samples,
          bits,
          track.sample_rate,
          track.channels,
        )
      }
    }
  }
}///|
/// Decode a CRYO APC file to signed 16-bit WAV. The 8-byte header predictor
/// pair at offset 20 initializes the ADPCM IMA APC decoder; payload packets
/// are decoded sequentially while predictor state is preserved.
pub fn apc_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.apc_open(data))
  guard track.codec == "adpcm_ima_apc" else {
    fail("restricted: unsupported APC codec \{track.codec}")
  }
  guard data.length() >= 28 else { fail("restricted: truncated APC header") }
  let decoder = require(
    @audio_decode.adpcm_decoder_new(
      "adpcm_ima_apc",
      track.channels,
      extradata=Some(data[20:28].to_owned()),
    ),
  )
  let samples : Array[Int32] = []
  for frame in track.frames {
    let block = acw_slice(data, frame.pos, frame.size)
    if block.length() > 0 {
      let decoded = require(decoder.decode_block(block))
      samples.append(decoded.samples)
    }
  }
  guard !samples.is_empty() else { fail("restricted: APC has no samples") }
  let want = (track.total_samples * track.channels.to_int64()).to_int()
  let trimmed = if want > 0 && want < samples.length() {
    samples[:want].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, track.sample_rate, track.channels)
}///|
/// Decode an Amiga IFF MAUD file to signed 16-bit WAV (pcm_u8, pcm_s16be,
/// A-law or mu-law). 8-bit samples are promoted to 16-bit WAV like the
/// other legacy container decoders.
pub fn maud_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.maud_open(data))
  let payload = pm_track_payload(data, track)
  let (samples, bits) = acw_decode_int_samples(payload, track.codec)
  if bits == 8 {
    acw_wav_from_samples(
      samples.map(s => s << 8),
      16,
      track.sample_rate,
      track.channels,
    )
  } else {
    acw_wav_from_samples(
      samples,
      bits,
      track.sample_rate,
      track.channels,
    )
  }
}///|
fn dw_container_to_wav(data : Bytes, wady : Bool) -> Bytes raise {
  let track = require(@format_decode.derf_wady_open(data, wady=wady))
  guard track.channels >= 1 && track.channels <= 2 else {
    fail("restricted: DERF/WADY supports one or two channels")
  }
  guard !wady || data.length() >= 6 else {
    fail("restricted: truncated WADY header")
  }
  let scale : Int32? = if wady { Some(data[5].to_int()) } else { None }
  let decoder = require(
    @audio_decode.DerfWadyDecoder::new(track.channels, wady_scale=scale),
  )
  let samples : Array[Int32] = []
  for frame in track.frames {
    let block = acw_slice(data, frame.pos, frame.size)
    if block.length() > 0 {
      samples.append(require(decoder.decode(block[:])))
    }
  }
  guard !samples.is_empty() else {
    fail("restricted: DERF/WADY stream has no samples")
  }
  let want = (track.total_samples * track.channels.to_int64()).to_int()
  let trimmed = if want > 0 && want < samples.length() {
    samples[:want].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, track.sample_rate, track.channels)
}

///|
/// Decode a Xilam DERF DPCM file to signed 16-bit WAV.
pub fn derf_to_wav(data : Bytes) -> Bytes raise {
  dw_container_to_wav(data, false)
}

///|
/// Decode a Marble WADY DPCM file to signed 16-bit WAV.
pub fn wady_to_wav(data : Bytes) -> Bytes raise {
  dw_container_to_wav(data, true)
}