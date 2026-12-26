///|
/// PCM, telephony and bit-packed audio codecs. Raw streams carry no stream
/// parameters, so rate, channel count or code width are passed explicitly.
/// Encoders return the raw coded bytes; decoders wrap PCM in a RIFF/WAVE file.

///|
/// WAV reader for integer PCM (plain PCM or WAVE_FORMAT_EXTENSIBLE with the
/// PCM subformat). Returns the stream parameters and raw PCM payload.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn telem_wav_payload(
  data : Bytes,
) -> (Int32, Int32, Int32, Bytes) raise {
  let u16 = (off : Int32) => data[off].to_int() | (data[off + 1].to_int() << 8)
  let u32 = (off : Int32) => u16(off) | (u16(off + 2) << 16)
  guard data.length() >= 12 && data[0:4] == b"RIFF"[:] && data[8:12] == b"WAVE"[:] else {
    fail("restricted: expected a RIFF/WAVE file")
  }
  let mut pos = 12
  let mut format = 0
  let mut channels = 0
  let mut rate = 0
  let mut bits = 0
  let mut block_align = 0
  let mut have_fmt = false
  let mut payload : Bytes? = None
  while pos <= data.length() - 8 {
    let id = data[pos:pos + 4]
    let size = u32(pos + 4)
    guard size >= 0 && size <= data.length() - pos - 8 else {
      fail("restricted: truncated WAV chunk")
    }
    if id == b"fmt "[:] {
      guard size >= 16 else { fail("restricted: truncated WAV fmt chunk") }
      let tag = u16(pos + 8)
      channels = u16(pos + 10)
      rate = u32(pos + 12)
      block_align = u16(pos + 20)
      bits = u16(pos + 22)
      format = if tag == 0xFFFE {
        guard size >= 40 && u16(pos + 24) >= 22 else {
          fail("restricted: invalid WAVE_FORMAT_EXTENSIBLE header")
        }
        guard data[pos + 32:pos + 40] == b"\x01\x00\x00\x00\x00\x00\x10\x00"[:] else {
          fail("restricted: unsupported extensible WAV subformat")
        }
        1
      } else {
        tag
      }
      have_fmt = true
    } else if id == b"data"[:] {
      payload = Some(data[pos + 8:pos + 8 + size].to_owned())
    }
    pos += 8 + size
    if pos < data.length() { pos += size & 1 }
  }
  guard have_fmt else { fail("restricted: WAV is missing a fmt chunk") }
  guard format == 1 else { fail("restricted: WAV is not integer PCM") }
  guard channels >= 1 && rate > 0 else { fail("restricted: invalid WAV stream parameters") }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: WAV integer depth must be 8/16/24/32 bits")
  }
  let width = bits / 8
  guard block_align == channels * width else {
    fail("restricted: WAV block alignment does not match the stream")
  }
  let raw = match payload {
    Some(value) => value
    None => fail("restricted: WAV is missing a data chunk")
  }
  (channels, rate, bits, raw)
}

///|
fn telem_wav_samples(data : Bytes) -> (Int32, Int32, Int32, Array[Int32]) raise {
  let (channels, rate, bits, raw) = telem_wav_payload(data)
  let width = bits / 8
  let out : Array[Int32] = []
  for i in 0..<(raw.length() / width) {
    let at = i * width
    if width == 1 {
      out.push(raw[at].to_int() - 128)
    } else {
      let mut v = 0
      for j in 0..<width {
        v = v | (raw[at + j].to_int() << (8 * j))
      }
      let shift = 32 - 8 * width
      out.push(v << shift >> shift)
    }
  }
  (channels, rate, bits, out)
}

///|
/// Scale right-aligned integer samples of `bits` depth to signed 16-bit range.
fn telem_to_s16(samples : Array[Int32], bits : Int32) -> Array[Int32] {
  if bits == 8 {
    samples.map(v => v << 8)
  } else if bits == 16 {
    samples
  } else if bits > 16 {
    samples.map(v => v >> (bits - 16))
  } else {
    samples
  }
}

///|
fn telem_validate_rate(rate : Int32) -> Unit raise {
  guard rate > 0 else { fail("restricted: sample rate must be positive") }
}

///|
/// Decode raw G.711 A-law (ITU-T G.711) bytes to signed 16-bit WAV. The raw
/// stream has no header, so `channels` and `sample_rate` are explicit; bytes
/// are interleaved by sample frame.
pub fn alaw_to_wav(
  data : Bytes,
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard channels >= 1 else { fail("restricted: channel count must be positive") }
  telem_validate_rate(sample_rate)
  acw_wav_from_samples(
    @audio_decode.pcm_alaw_decode(data),
    16,
    sample_rate,
    channels,
  )
}

///|
/// Decode raw G.711 mu-law bytes to signed 16-bit WAV.
pub fn mulaw_to_wav(
  data : Bytes,
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard channels >= 1 else { fail("restricted: channel count must be positive") }
  telem_validate_rate(sample_rate)
  acw_wav_from_samples(
    @audio_decode.pcm_mulaw_decode(data),
    16,
    sample_rate,
    channels,
  )
}

///|
/// Encode an integer PCM WAV as raw G.711 A-law bytes (8 bits per sample,
/// interleaved). Inputs deeper than 16 bits are truncated to 16 bits first.
pub fn wav_to_alaw(data : Bytes) -> Bytes raise {
  let (_, _, bits, samples) = telem_wav_samples(data)
  @audio_encode.pcm_alaw_encode(telem_to_s16(samples, bits))
}

///|
/// Encode an integer PCM WAV as raw G.711 mu-law bytes.
pub fn wav_to_mulaw(data : Bytes) -> Bytes raise {
  let (_, _, bits, samples) = telem_wav_samples(data)
  @audio_encode.pcm_mulaw_encode(telem_to_s16(samples, bits))
}

///|
/// Decode raw G.722 (64 kbit/s, 8 kHz codewords giving 16 kHz audio) to mono
/// signed 16-bit WAV at 16000 Hz. Two output samples are produced per input
/// byte.
pub fn g722_to_wav(data : Bytes) -> Bytes raise {
  let decoder = @audio_decode.g722_decoder_new()
  acw_wav_from_samples(decoder.decode(data), 16, 16000, 1)
}

///|
/// Encode a mono integer PCM WAV as raw G.722 bytes. Two input samples make
/// one codeword, so an odd final sample is paired with itself.
pub fn wav_to_g722(data : Bytes) -> Bytes raise {
  let (channels, _, bits, samples) = telem_wav_samples(data)
  guard channels == 1 else {
    fail("restricted: G.722 encoding requires a mono WAV")
  }
  @audio_encode.encode_g722(telem_to_s16(samples, bits))
}

///|
/// Decode raw G.726 bytes to mono signed 16-bit WAV at `sample_rate`. `bits`
/// is the codeword width 2..5; `little_endian` selects little-endian bit
/// packing instead of the default big-endian order.
pub fn g726_to_wav(
  data : Bytes,
  bits : Int32,
  sample_rate : Int32,
  little_endian : Bool,
) -> Bytes raise {
  telem_validate_rate(sample_rate)
  let decoder = require(
    @audio_decode.g726_decoder_new(bits, little_endian=little_endian),
  )
  acw_wav_from_samples(decoder.decode(data), 16, sample_rate, 1)
}

///|
/// Encode a mono integer PCM WAV as raw G.726 bytes at codeword width
/// `bits` (2..5).
pub fn wav_to_g726(
  data : Bytes,
  bits : Int32,
  little_endian : Bool,
) -> Bytes raise {
  let (channels, _, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 else {
    fail("restricted: G.726 encoding requires a mono WAV")
  }
  require(
    @audio_encode.encode_g726(
      telem_to_s16(samples, in_bits),
      bits,
      little_endian=little_endian,
    ),
  )
}

///|
/// Decode raw GSM 06.10 frames to mono signed 16-bit WAV at `sample_rate`
/// (normally 8000 Hz). `wav49` selects the 65-byte WAV49 block format
/// (320 samples per block); otherwise the native 33-byte frame format
/// (160 samples per frame) is expected. The decoder state runs across frames.
pub fn gsm_to_wav(
  data : Bytes,
  sample_rate : Int32,
  wav49 : Bool,
) -> Bytes raise {
  telem_validate_rate(sample_rate)
  let decoder = @audio_decode.gsm_decoder_new()
  let samples = require(decoder.decode_packet(data, wav49=wav49))
  acw_wav_from_samples(samples, 16, sample_rate, 1)
}

///|
/// Encode a mono integer PCM WAV as raw GSM 06.10 frames. Native frames
/// carry 160 samples in 33 bytes; `wav49` blocks carry 320 samples in 65
/// bytes. A final incomplete block is zero-padded.
pub fn wav_to_gsm(data : Bytes, wav49 : Bool) -> Bytes raise {
  let (channels, _, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 else {
    fail("restricted: GSM encoding requires a mono WAV")
  }
  let pcm = telem_to_s16(samples, in_bits)
  let frame = if wav49 { 320 } else { 160 }
  guard !pcm.is_empty() else { fail("restricted: GSM needs at least one sample") }
  let encoder = @audio_encode.gsm_encoder_new()
  let out : Array[Byte] = []
  let frames = (pcm.length() + frame - 1) / frame
  for f in 0..<frames {
    let block : Array[Int32] = Array::make(frame, 0)
    for i in 0..<frame {
      let pos = f * frame + i
      if pos < pcm.length() {
        block[i] = pcm[pos]
      }
    }
    let packet = require(encoder.encode_packet(block, wav49=wav49))
    out.append(packet.to_array())
  }
  Bytes::from_array(out)
}

///|
/// Decode raw DFPWM1a (1 bit per sample, LSB first) to mono 8-bit unsigned
/// PCM WAV at `sample_rate` (typically 48000 Hz). Each input byte yields
/// eight samples.
pub fn dfpwm_to_wav(data : Bytes, sample_rate : Int32) -> Bytes raise {
  telem_validate_rate(sample_rate)
  let decoder = @audio_decode.DfpwmDecoder::new()
  let pcm = decoder.decode(data[:])
  require(
    @wav_encoder.pcm_wav_write({
      channels: 1,
      sample_rate,
      bits_per_sample: 8,
      samples: pcm[:],
    }),
  )
}

///|
/// Encode a mono 8- or 16-bit integer PCM WAV as raw DFPWM1a bytes. 8-bit
/// samples are used directly as unsigned PCM; 16-bit samples are reduced to
/// their high byte. The output packs eight samples per byte, LSB first.
pub fn wav_to_dfpwm(data : Bytes) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.channels == 1 else {
    fail("restricted: DFPWM encoding requires a mono WAV")
  }
  let bits = wave.bits_per_sample
  guard bits == 8 || bits == 16 else {
    fail("restricted: DFPWM encoding needs an 8-bit or 16-bit integer PCM WAV")
  }
  let pcm : Array[Byte] = []
  if bits == 8 {
    for b in wave.samples {
      pcm.push(b)
    }
  } else {
    let count = wave.samples.length() / 2
    for i in 0..<count {
      let v = wave.samples[i * 2].to_int() | (wave.samples[i * 2 + 1].to_int() << 8)
      let s = v << 16 >> 16
      let u = ((s >> 8) + 128).clamp(min=0, max=255)
      pcm.push(u.to_byte())
    }
  }
  @audio_encode.encode_dfpwm(Bytes::from_array(pcm)[:])
}
