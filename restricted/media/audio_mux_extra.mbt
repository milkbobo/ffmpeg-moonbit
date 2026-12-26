// Ported from FFmpeg n9.0.3: libavformat/vocenc.c, libavformat/iff.c, libavformat/avr.c, libavformat/mmf.c, libavformat/wavenc.c, libavformat/au.c, libavformat/cafenc.c, libavformat/movenc.c, libavformat/flacenc.c, libavformat/w64.c.
// Copyright (c) 2006 Aurelien Jacobs <aurel@gnuage.org>
// Copyright (c) 2008 Jaikrishnan Menon <realityman@gmx.net>
// Copyright (c) 2010 Peter Ross <pross@xvid.org>
// Copyright (c) 2010 Sebastian Vater <cdgs.basty@googlemail.com>
// Copyright (c) 2012 Paul B Mahol
// Copyright (c) 2005 Vidar Madsen
// Copyright (c) 2001, 2002 Fabrice Bellard
// Copyright (c) 2013 Daniel Verkamp <daniel@drv.nu>
// Copyright (c) 2014 Georg Lippitsch <georg.lippitsch@gmx.at>
// Copyright (c) 2001 Fabrice Bellard
// Copyright (c) 2011 Carl Eugen Hoyos
// Copyright (c) 2003 Thomas Raivio
// Copyright (c) 2004 Gildas Bazin <gbazin at videolan dot org>
// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>
// Copyright (c) 2006-2009 Justin Ruggles
// Copyright (c) 2009 Daniel Verkamp
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Additional audio container writers: Creative VOC, Amiga 8SVX/16SV, AVR,
/// MAUD, Yamaha SMAF (MMF), telephony WAV/W64, Sun AU G.722/G.726, CAF GSM/
/// FLAC/MPEG/ADPCM/float/G.711, QuickTime GSM, FLAC-in-WAV/W64, Wave64
/// float/G.711 and Wave64 ADPCM. All take an integer PCM WAV and return the
/// complete container bytes.
///
/// Original FFmpeg muxer behavior is LGPL-2.1-or-later; this port keeps the
/// same license. Distributed WITHOUT ANY WARRANTY.

///|
/// Shift right-aligned signed integer samples from `bits` to `target` bits.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn muxx_shift_samples(
  samples : Array[Int32],
  bits : Int32,
  target : Int32,
) -> Array[Int32] {
  if bits == target {
    return samples
  }
  if target > bits {
    let shift = target - bits
    samples.map(v => v << shift)
  } else {
    let shift = bits - target
    samples.map(v => v >> shift)
  }
}

///|
/// Normalize signed integer samples of `bits` depth to [-1, 1).
fn muxx_normalize(samples : Array[Int32], bits : Int32) -> Array[Double] {
  let scale = (1L << (bits - 1)).to_double()
  samples.map(v => v.to_double() / scale)
}

///|
fn muxx_voc_block(out : Array[Byte], kind : Byte, size : Int32) -> Unit {
  out.push(kind)
  @format_encode.wav_mux_u16(out, size)
  out.push((size >> 16).to_byte())
}

///|
/// Write Creative VOC with unsigned 8-bit PCM, signed 16-bit PCM or G.711.
/// `codec` is `pcm_u8`, `pcm_s16le`, `pcm_alaw` or `pcm_mulaw`.
pub fn wav_to_voc(data : Bytes, codec : String) -> Bytes raise {
  let (tag, width, target) = match codec {
    "pcm_u8" => (0, 1, 8)
    "pcm_s16le" => (4, 2, 16)
    "pcm_alaw" => (6, 1, 16)
    "pcm_mulaw" => (7, 1, 16)
    _ =>
      fail(
        "restricted: VOC codec must be pcm_u8, pcm_s16le, pcm_alaw or pcm_mulaw",
      )
  }
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard rate > 0 && channels >= 1 && channels <= 64 else {
    fail("restricted: invalid VOC stream parameters")
  }
  let frames = samples.length() / channels
  guard frames > 0 else { fail("restricted: VOC needs at least one sample") }
  let packet_frames = 1024
  let packets = (frames - 1) / packet_frames + 1
  let align = width * channels
  let max_size = 47L +
    packets.to_int64() * 4L +
    frames.to_int64() * align.to_int64()
  guard max_size <= 0x7fffffffL else {
    fail("restricted: VOC PCM exceeds output buffer limit")
  }
  let mono_divisor = (1000000L + rate.to_int64() / 2L) / rate.to_int64()
  let channel_rate = rate.to_int64() * channels.to_int64()
  let stereo_divisor = (256000000L + channel_rate / 2L) / channel_rate
  let legacy = tag == 0 &&
    mono_divisor >= 1L &&
    mono_divisor <= 256L &&
    (
      (channels == 1 && 1000000L / mono_divisor == rate.to_int64()) ||
      (
        channels == 2 &&
        stereo_divisor >= 1L &&
        stereo_divisor <= 65536L &&
        256000000L / (2L * stereo_divisor) == rate.to_int64()
      )
    )
  let converted = muxx_shift_samples(samples, bits, target)
  let out = b"Creative Voice File\x1a".to_array()
  @format_encode.wav_mux_u16(out, 26)
  @format_encode.wav_mux_u16(out, 0x0114)
  @format_encode.wav_mux_u16(out, 0x1233 - 0x0114)
  for start = 0; start < frames; {
    let count = (frames - start).min(packet_frames)
    let size = count * align
    if start > 0 {
      muxx_voc_block(out, b'\x02', size)
    } else if legacy {
      if channels == 2 {
        muxx_voc_block(out, b'\x08', 4)
        @format_encode.wav_mux_u16(out, 65536 - stereo_divisor.to_int())
        out.push(b'\x00')
        out.push(b'\x01')
      }
      muxx_voc_block(out, b'\x01', size + 2)
      out.push((256 - mono_divisor.to_int()).to_byte())
      out.push(b'\x00')
    } else {
      muxx_voc_block(out, b'\x09', size + 12)
      @format_encode.wav_mux_u32(out, rate.reinterpret_as_uint())
      out.push((width * 8).to_byte())
      out.push(channels.to_byte())
      @format_encode.wav_mux_u16(out, tag)
      @format_encode.wav_mux_u32(out, 0U)
    }
    if tag == 0 || tag == 4 {
      for i in 0..<(count * channels) {
        let v = converted[start * channels + i]
        if tag == 0 {
          out.push((v + 128).to_byte())
        } else {
          @format_encode.wav_mux_u16(out, v)
        }
      }
    } else {
      let pcm = Array::makei(count * channels, i => converted[start * channels + i])
      let encoded = if tag == 6 {
        @audio_encode.pcm_alaw_encode(pcm[:])
      } else {
        @audio_encode.pcm_mulaw_encode(pcm[:])
      }
      for byte in encoded {
        out.push(byte)
      }
    }
    continue start + count
  }
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
/// Write a single-octave Amiga voice (`8SVX` for 8-bit or `16SV` for 16-bit)
/// with signed planar PCM.
pub fn wav_to_svx(data : Bytes, bits : Int32) -> Bytes raise {
  guard bits == 8 || bits == 16 else {
    fail("restricted: SVX export requires 8 or 16 bits per sample")
  }
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard (channels == 1 || channels == 2) && rate > 0 && rate <= 65535 else {
    fail("restricted: SVX export requires mono or stereo at 1-65535 Hz")
  }
  let frames = samples.length() / channels
  let body_size = frames.to_int64() *
    channels.to_int64() *
    (bits / 8).to_int64()
  let pad = body_size & 1L
  let header_size = if channels == 2 { 60 } else { 48 }
  guard frames > 0 &&
    body_size + pad <= (0x7fffffff - header_size).to_int64() else {
    fail("restricted: SVX invalid PCM length")
  }
  let size = body_size.to_int()
  let total = header_size + size + pad.to_int()
  let out : Array[Byte] = Array(capacity=total)
  let converted = muxx_shift_samples(samples, in_bits, bits)
  @format_shared.aiff_mux_tag(out, "FORM")
  @format_shared.aiff_mux_u32be(out, (total - 8).reinterpret_as_uint())
  @format_shared.aiff_mux_tag(out, if bits == 8 { "8SVX" } else { "16SV" })
  @format_shared.aiff_mux_tag(out, "VHDR")
  @format_shared.aiff_mux_u32be(out, 20U)
  @format_shared.aiff_mux_u32be(out, frames.reinterpret_as_uint())
  @format_shared.aiff_mux_u32be(out, 0U)
  @format_shared.aiff_mux_u32be(out, 0U)
  @format_shared.aiff_mux_u16be(out, rate)
  out.push(b'\x01')
  out.push(b'\x00')
  @format_shared.aiff_mux_u32be(out, 0x10000U)
  if channels == 2 {
    @format_shared.aiff_mux_tag(out, "CHAN")
    @format_shared.aiff_mux_u32be(out, 4U)
    @format_shared.aiff_mux_u32be(out, 6U)
  }
  @format_shared.aiff_mux_tag(out, "BODY")
  @format_shared.aiff_mux_u32be(out, size.reinterpret_as_uint())
  for ch in 0..<channels {
    for frame in 0..<frames {
      let v = converted[frame * channels + ch]
      if bits == 8 {
        out.push(v.to_byte())
      } else {
        @format_shared.aiff_mux_u16be(out, v)
      }
    }
  }
  if pad != 0L {
    out.push(b'\x00')
  }
  Bytes::from_array(out)
}

///|
/// Write AVR PCM in mono or stereo, with looping disabled. `bits` is 8 or
/// 16; `signed` selects signed or unsigned samples.
pub fn wav_to_avr(data : Bytes, bits : Int32, signed : Bool) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard (bits == 8 || bits == 16) &&
    (channels == 1 || channels == 2) &&
    rate > 0 &&
    rate <= 0xffffff else {
    fail(
      "restricted: AVR export requires 8- or 16-bit mono/stereo PCM and a 24-bit sample rate",
    )
  }
  let frames = samples.length() / channels
  let size = frames.to_int64() * channels.to_int64() * (bits / 8).to_int64()
  guard frames > 0 &&
    size <= (0x7fffffff - @format_decode.avr_header_size).to_int64() else {
    fail("restricted: AVR invalid PCM payload length")
  }
  let out : Array[Byte] = Array(capacity=@format_decode.avr_header_size +
    size.to_int())
  let converted = muxx_shift_samples(samples, in_bits, bits)
  @format_encode.wav_mux_tag(out, "2BIT")
  for _ in 0..<8 {
    out.push(0)
  }
  @format_shared.aiff_mux_u16be(out, if channels == 2 { 0xffff } else { 0 })
  @format_shared.aiff_mux_u16be(out, bits)
  @format_shared.aiff_mux_u16be(out, if signed { 0xffff } else { 0 })
  @format_shared.aiff_mux_u16be(out, 0)
  @format_shared.aiff_mux_u16be(out, 0xffff)
  @format_shared.aiff_mux_u32be(out, rate.reinterpret_as_uint())
  @format_shared.aiff_mux_u32be(out, frames.reinterpret_as_uint())
  @format_shared.aiff_mux_u32be(out, 0U)
  @format_shared.aiff_mux_u32be(out, frames.reinterpret_as_uint())
  while out.length() < @format_decode.avr_header_size {
    out.push(0)
  }
  let offset = if signed { 0 } else { 1 << (bits - 1) }
  for frame in 0..<frames {
    for ch in 0..<channels {
      let sample = converted[frame * channels + ch] + offset
      if bits == 8 {
        out.push(sample.to_byte())
      } else {
        @format_shared.aiff_mux_u16be(out, sample)
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// Write mono or stereo Amiga MAUD with integer PCM or G.711. `codec` is
/// `pcm_u8`, `pcm_s16be`, `pcm_alaw` or `pcm_mulaw`.
pub fn wav_to_maud(data : Bytes, codec : String) -> Bytes raise {
  let (width, compression, target) = match codec {
    "pcm_u8" => (1, 0, 8)
    "pcm_s16be" => (2, 0, 16)
    "pcm_alaw" => (1, 2, 16)
    "pcm_mulaw" => (1, 3, 16)
    _ =>
      fail(
        "restricted: MAUD codec must be pcm_u8, pcm_s16be, pcm_alaw or pcm_mulaw",
      )
  }
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard (channels == 1 || channels == 2) && rate > 0 else {
    fail("restricted: MAUD export requires mono or stereo and a valid sample rate")
  }
  let frames = samples.length() / channels
  let sample_count = frames.to_int64() * channels.to_int64()
  let size = sample_count * width.to_int64()
  let pad = size & 1L
  guard frames > 0 && size + pad <= 0x7fffffffL - 60L else {
    fail("restricted: MAUD invalid audio payload size")
  }
  let out : Array[Byte] = Array(capacity=60 + (size + pad).to_int())
  @format_encode.wav_mux_tag(out, "FORM")
  @format_shared.aiff_mux_u32be(
    out,
    (52L + size + pad).to_int().reinterpret_as_uint(),
  )
  @format_encode.wav_mux_tag(out, "MAUD")
  @format_encode.wav_mux_tag(out, "MHDR")
  @format_shared.aiff_mux_u32be(out, 32U)
  @format_shared.aiff_mux_u32be(out, sample_count.to_int().reinterpret_as_uint())
  @format_shared.aiff_mux_u16be(out, width * 8)
  @format_shared.aiff_mux_u16be(out, if compression == 0 { width * 8 } else { 16 })
  @format_shared.aiff_mux_u32be(out, rate.reinterpret_as_uint())
  @format_shared.aiff_mux_u16be(out, 1)
  @format_shared.aiff_mux_u16be(out, channels - 1)
  @format_shared.aiff_mux_u16be(out, channels)
  @format_shared.aiff_mux_u16be(out, compression)
  for _ in 0..<12 {
    out.push(0)
  }
  @format_encode.wav_mux_tag(out, "MDAT")
  @format_shared.aiff_mux_u32be(out, size.to_int().reinterpret_as_uint())
  let converted = muxx_shift_samples(samples, in_bits, target)
  if compression == 0 {
    for i in 0..<converted.length() {
      let sample = converted[i]
      if width == 1 {
        out.push((sample + 128).to_byte())
      } else {
        @format_shared.aiff_mux_u16be(out, sample)
      }
    }
  } else {
    let payload = if compression == 2 {
      @audio_encode.pcm_alaw_encode(converted[:])
    } else {
      @audio_encode.pcm_mulaw_encode(converted[:])
    }
    for byte in payload {
      out.push(byte)
    }
  }
  if pad != 0L {
    out.push(b'\x00')
  }
  Bytes::from_array(out)
}

///|
fn muxx_mmf_gate(out : Array[Byte], ticks : Int32) -> Unit {
  if ticks < 128 {
    out.push(ticks.to_byte())
  } else {
    let value = ticks - 128
    out.push((0x80 | (value >> 7)).to_byte())
    out.push((value & 0x7f).to_byte())
  }
}

///|
/// Encode one mono or stereo Yamaha ADPCM waveform in a SMAF audio track
/// (`MMMD`). The sample rate must be 4000, 8000, 11025, 22050 or 44100 Hz;
/// the final 1024-byte ADPCM block is padded with silence.
pub fn wav_to_mmf(data : Bytes) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: MMF export requires mono or stereo")
  }
  let mut rate_code = 0
  while rate_code < @format_decode.mmf_rates.length() &&
    @format_decode.mmf_rates[rate_code] != rate {
    rate_code += 1
  }
  guard rate_code < @format_decode.mmf_rates.length() else {
    fail("restricted: MMF export requires 4000, 8000, 11025, 22050 or 44100 Hz")
  }
  let frames = samples.length() / channels
  guard frames > 0 else { fail("restricted: MMF: no audio samples") }
  let block_samples = 2048 / channels
  let payload_size = ((frames - 1).to_int64() / block_samples.to_int64() + 1L) *
    1024L
  let gate = payload_size * 500L / rate.to_int64()
  guard gate <= 16511L else {
    fail("restricted: MMF waveform exceeds the two-byte SMAF gate time")
  }
  let pcm = telem_to_s16(samples, in_bits)
  let encoded = require(
    @audio_encode.encode_adpcm_wav(pcm, "adpcm_yamaha", channels),
  )
  let payload = encoded.payload
  let out = b"MMMD".to_array()
  let track_size = 6 + 8 + 16 + 8 + payload.length()
  @format_shared.aiff_mux_u32be(
    out,
    (13 + 16 + 8 + track_size).reinterpret_as_uint(),
  )
  @format_encode.wav_mux_tag(out, "CNTI")
  @format_shared.aiff_mux_u32be(out, 5U)
  out.push(b'\x00')
  out.push(b'\x01')
  out.push(b'\x01')
  out.push(b'\x00')
  out.push(b'\x00')
  @format_encode.wav_mux_tag(out, "OPDA")
  @format_shared.aiff_mux_u32be(out, 8U)
  @format_encode.wav_mux_tag(out, "VN:Lavf,")
  @format_encode.wav_mux_tag(out, "ATR\u0000")
  @format_shared.aiff_mux_u32be(out, track_size.reinterpret_as_uint())
  let stereo = channels - 1
  out.push(b'\x00')
  out.push(b'\x00')
  out.push((stereo * 128 + 16 + rate_code).to_byte())
  out.push(b'\x00')
  out.push(b'\x02')
  out.push(b'\x02')
  @format_encode.wav_mux_tag(out, "Atsq")
  @format_shared.aiff_mux_u32be(out, 16U)
  let sequence_end = out.length() + 16
  out.push(b'\x00')
  out.push((stereo * 64 + 1).to_byte())
  muxx_mmf_gate(out, gate.to_int())
  muxx_mmf_gate(out, gate.to_int())
  out.push(b'\xff')
  out.push(b'\x00')
  while out.length() < sequence_end {
    out.push(0)
  }
  @format_encode.wav_mux_tag(out, "Awa\u0001")
  @format_shared.aiff_mux_u32be(out, payload.length().reinterpret_as_uint())
  for byte in payload {
    out.push(byte)
  }
  Bytes::from_array(out)
}

///|
/// Write a mono WAVEFORMATEX stream with a `fact` chunk for its sample count.
fn muxx_wav_telephony(
  payload : Bytes,
  tag : Int32,
  rate : Int32,
  byte_rate : Int32,
  align : Int32,
  bits : Int32,
  frames : Int32,
  extra~ : Bytes = b"",
  wave64~ : Bool = false,
) -> Bytes {
  let fmt : Array[Byte] = []
  @format_encode.wav_mux_u16(fmt, tag)
  @format_encode.wav_mux_u16(fmt, 1)
  @format_encode.wav_mux_u32(fmt, rate.reinterpret_as_uint())
  @format_encode.wav_mux_u32(fmt, byte_rate.reinterpret_as_uint())
  @format_encode.wav_mux_u16(fmt, align)
  @format_encode.wav_mux_u16(fmt, bits)
  @format_encode.wav_mux_u16(fmt, extra.length())
  for byte in extra {
    fmt.push(byte)
  }
  if wave64 {
    @format_encode.w64_mux_fact_data(payload, fmt, frames, include_data_padding=false)
  } else {
    @format_encode.wav_mux_fact_data(payload, fmt, frames)
  }
}

///|
/// Encode 8 kHz mono WAV49 GSM in RIFF/WAV or Wave64.
pub fn wav_to_wav_gsm49(data : Bytes, wave64 : Bool) -> Bytes raise {
  let (channels, rate, _, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: WAV49 export requires mono 8000 Hz PCM (no resampler)")
  }
  let frames = samples.length()
  guard frames > 0 else { fail("restricted: WAV49 export needs at least one sample") }
  let payload = wav_to_gsm(data, true)
  muxx_wav_telephony(
    payload,
    0x0031,
    8000,
    1625,
    65,
    0,
    frames,
    extra=b"\x40\x01",
    wave64~,
  )
}

///|
/// Encode a mono 16 kHz PCM WAV as 64 kb/s G.722 in RIFF/WAV.
pub fn wav_to_wav_g722(data : Bytes) -> Bytes raise {
  let (channels, rate, _, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 16000 else {
    fail("restricted: G.722 WAV export requires mono 16000 Hz PCM (no resampler)")
  }
  let payload = wav_to_g722(data)
  guard !payload.is_empty() else {
    fail("restricted: G.722 WAV: no audio samples")
  }
  muxx_wav_telephony(payload, 0x028f, 16000, 16000, 1, 4, samples.length())
}

///|
/// Encode a mono 8 kHz PCM WAV as G.726 in RIFF/WAV, MSB-first.
pub fn wav_to_wav_g726(data : Bytes, bits : Int32) -> Bytes raise {
  let (channels, rate, _, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: G.726 WAV export requires mono 8000 Hz PCM (no resampler)")
  }
  guard bits >= 2 && bits <= 5 else {
    fail("restricted: G.726 codeword width must be 2..=5")
  }
  let payload = wav_to_g726(data, bits, false)
  guard !payload.is_empty() else {
    fail("restricted: G.726 WAV: no audio samples")
  }
  let align = if bits % 2 == 0 { 1 } else { bits }
  muxx_wav_telephony(
    payload,
    0x0045,
    8000,
    bits * 1000,
    align,
    bits,
    samples.length(),
  )
}

///|
fn muxx_au_telephony(payload : Bytes, rate : Int32, tag : UInt32) -> Bytes raise {
  guard !payload.is_empty() else {
    fail("restricted: AU: no audio samples")
  }
  let out : Array[Byte] = [b'.', b's', b'n', b'd']
  @format_encode.au_mux_u32be(out, 32U)
  @format_encode.au_mux_u32be(out, payload.length().reinterpret_as_uint())
  @format_encode.au_mux_u32be(out, tag)
  @format_encode.au_mux_u32be(out, rate.reinterpret_as_uint())
  @format_encode.au_mux_u32be(out, 1U)
  for _ in 0..<8 {
    out.push(0)
  }
  for byte in payload {
    out.push(byte)
  }
  Bytes::from_array(out)
}

///|
/// Encode mono 16 kHz PCM as G.722 in Sun AU (encoding tag 24).
pub fn wav_to_au_g722(data : Bytes) -> Bytes raise {
  let (channels, rate, _, _) = telem_wav_samples(data)
  guard channels == 1 && rate == 16000 else {
    fail("restricted: AU G.722 export requires mono 16000 Hz PCM (no resampler)")
  }
  muxx_au_telephony(wav_to_g722(data), 16000, 24U)
}

///|
/// Encode mono 8 kHz PCM as G.726LE in Sun AU. Each codeword width has its
/// own encoding tag.
pub fn wav_to_au_g726le(data : Bytes, bits : Int32) -> Bytes raise {
  let (channels, rate, _, _) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: AU G.726LE export requires mono 8000 Hz PCM (no resampler)")
  }
  let tag : UInt32 = match bits {
    2 => 0x37323632U
    3 => 25U
    4 => 23U
    5 => 26U
    _ => fail("restricted: AU G.726LE: codeword width must be 2..=5")
  }
  muxx_au_telephony(wav_to_g726(data, bits, true), 8000, tag)
}

///|
/// Write a CAF file with fixed-size compressed packets (`desc`/`chan`/`data`
/// and an optional `pakt` chunk recording the final padding).
fn muxx_caf_fixed_compressed(
  rate : Int32,
  channels : Int32,
  tag : String,
  payload : Bytes,
  block_align : Int32,
  frames_per_packet : Int32,
  bits : Int32,
  valid_frames : Int64,
) -> Bytes {
  let remainder = (payload.length() / block_align).to_int64() *
    frames_per_packet.to_int64() -
    valid_frames
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, rate.to_double())
  @format_encode.caf_mux_tag(desc, tag)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, block_align.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, frames_per_packet.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, bits.reinterpret_as_uint())
  let layout : Array[Byte] = []
  @format_encode.caf_mux_u32be(
    layout,
    if channels == 1 { 0x00640001U } else { 0x00650002U },
  )
  @format_encode.caf_mux_u32be(layout, 0U)
  @format_encode.caf_mux_u32be(layout, 0U)
  let out : Array[Byte] = Array(capacity=92 + payload.length())
  @format_encode.caf_mux_tag(out, "caff")
  @format_encode.caf_mux_u16be(out, 1)
  @format_encode.caf_mux_u16be(out, 0)
  @format_encode.caf_mux_chunk(out, "desc", desc)
  @format_encode.caf_mux_chunk(out, "chan", layout)
  @format_encode.caf_mux_tag(out, "data")
  @format_encode.caf_mux_u64be(
    out,
    (payload.length().to_int64() + 4L).reinterpret_as_uint64(),
  )
  @format_encode.caf_mux_u32be(out, 0U)
  for byte in payload {
    out.push(byte)
  }
  if remainder > 0L {
    let pakt : Array[Byte] = []
    @format_encode.caf_mux_u64be(pakt, 0UL)
    @format_encode.caf_mux_u64be(pakt, valid_frames.reinterpret_as_uint64())
    @format_encode.caf_mux_u32be(pakt, 0U)
    @format_encode.caf_mux_u32be(pakt, remainder.to_int().reinterpret_as_uint())
    @format_encode.caf_mux_chunk(out, "pakt", pakt)
  }
  Bytes::from_array(out)
}

///|
/// Encode mono 8 kHz PCM as CAF GSM. `wav49` selects the 65-byte WAV49
/// packet format (`ms\0\1`); otherwise native 33-byte GSM frames (`agsm`).
pub fn wav_to_caf_gsm(data : Bytes, wav49 : Bool) -> Bytes raise {
  let (channels, rate, _, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: CAF GSM export requires mono 8000 Hz PCM (no resampler)")
  }
  let valid = samples.length().to_int64()
  guard valid > 0L else { fail("restricted: CAF GSM needs at least one sample") }
  let payload = wav_to_gsm(data, wav49)
  let (tag, size, block) = if wav49 {
    ("ms\u00001", 65, 320)
  } else {
    ("agsm", 33, 160)
  }
  muxx_caf_fixed_compressed(8000, 1, tag, payload, size, block, 0, valid)
}

///|
/// Wrap native FLAC frames in CAF, retaining STREAMINFO and the coded frames.
fn muxx_caf_flac(flac : Bytes, channel_mask : UInt32) -> Bytes raise {
  let track = require(@format_decode.av_flac_open(flac))
  guard !track.frames.is_empty() else { fail("restricted: caf: no FLAC frames") }
  guard channel_mask == 0U ||
    (channel_mask <= 0x3ffffU && channel_mask.popcnt() == track.channels) else {
    fail("restricted: caf: invalid FLAC channel bitmap")
  }
  let start = track.frames[0].pos.to_int()
  let size = flac.length() - start
  let pakt : Array[Byte] = []
  @format_encode.caf_mux_u64be(
    pakt,
    track.frames.length().reinterpret_as_uint().to_uint64(),
  )
  @format_encode.caf_mux_u64be(pakt, track.total_samples.reinterpret_as_uint64())
  @format_encode.caf_mux_u32be(pakt, 0U)
  @format_encode.caf_mux_u32be(pakt, 0U)
  for frame in track.frames {
    @format_encode.caf_mux_descr_len(pakt, frame.size)
    @format_encode.caf_mux_descr_len(pakt, frame.duration)
  }
  guard size.to_int64() + pakt.length().to_int64() <= 0x7fffffffL - 166L else {
    fail("restricted: caf: FLAC output is too large")
  }
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, track.sample_rate.to_double())
  @format_encode.caf_mux_tag(desc, "flac")
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, track.channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 0U)
  let cookie = b"\x00\x00\x00\x00dfLa\x00\x00\x00\x00\x80\x00\x00\x22".to_array()
  cookie.append(track.streaminfo.to_array())
  let out = b"caff\x00\x01\x00\x00".to_array()
  @format_encode.caf_mux_chunk(out, "desc", desc)
  @format_encode.caf_mux_chunk(out, "kuki", cookie)
  if channel_mask != 0U {
    let chan : Array[Byte] = []
    @format_encode.caf_mux_u32be(chan, 0x10000U)
    @format_encode.caf_mux_u32be(chan, channel_mask)
    @format_encode.caf_mux_u32be(chan, 0U)
    @format_encode.caf_mux_chunk(out, "chan", chan)
  }
  @format_encode.caf_mux_chunk(out, "pakt", pakt)
  @format_encode.caf_mux_tag(out, "data")
  @format_encode.caf_mux_u64be(
    out,
    (size.to_int64() + 4L).reinterpret_as_uint64(),
  )
  @format_encode.caf_mux_u32be(out, 0U)
  for byte in flac[start:flac.length()] {
    out.push(byte)
  }
  Bytes::from_array(out)
}

///|
/// Encode an integer PCM WAV as FLAC at `bits` (16, 24 or 32) in memory and
/// return the complete native `fLaC` file.
fn muxx_wav_to_flac_bytes(data : Bytes, bits : Int32) -> Bytes raise {
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: FLAC sample depth must be 16, 24 or 32 bits")
  }
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels >= 1 && channels <= 8 else {
    fail("restricted: FLAC export requires 1-8 channels")
  }
  guard rate > 0 && rate <= 1048575 else {
    fail("restricted: invalid FLAC sample rate")
  }
  let frames = samples.length() / channels
  guard frames > 0 else { fail("restricted: FLAC input has no samples") }
  let pcm = muxx_shift_samples(samples, in_bits, bits)
  let encoded = require(@audio_encode.flac_encode(pcm, channels, rate, bits))
  encoded.file()
}

///|
/// Encode an integer PCM WAV as 16-, 24- or 32-bit FLAC in CAF.
pub fn wav_to_caf_flac(data : Bytes, bits : Int32) -> Bytes raise {
  muxx_caf_flac(muxx_wav_to_flac_bytes(data, bits), 0U)
}

///|
/// Encode PCM as MPEG audio frames with `block` samples per pass and
/// `priming` extra zero samples to drain the encoder delay.
fn muxx_encode_mpeg_stream(
  samples : Array[Int32],
  channels : Int32,
  block : Int32,
  priming : Int32,
  encode : (Array[Int32]) -> Result[Bytes, String],
  flush : () -> Bytes,
) -> Bytes raise {
  let count = samples.length() / channels
  guard count > 0 else { fail("restricted: MPEG audio: no input samples") }
  let end = count.to_int64() + priming.to_int64()
  let raw : Array[Byte] = []
  for start = 0L; start < end; start = start + block.to_int64() {
    let remaining = (count.to_int64() - start).max(0L).to_int()
    let pcm = Array::makei(block * channels, i => {
      let frame = i / channels
      if frame < remaining {
        samples[(start.to_int() + frame) * channels + (i % channels)]
      } else {
        0
      }
    })
    let packet = require(encode(pcm))
    raw.append(packet.to_array())
  }
  raw.append(flush().to_array())
  Bytes::from_array(raw)
}

///|
/// Wrap native MPEG audio frames in CAF with exact priming and valid sample
/// counts.
fn muxx_caf_mpeg_audio(
  stream : Bytes,
  priming : Int32,
  valid_frames : Int64,
) -> Bytes raise {
  let track = require(@format_shared.av_mp3_open(stream))
  let head = priming
  let available = track.total_samples - head.to_int64()
  let valid = valid_frames
  guard head >= 0 && valid > 0L && valid <= available else {
    fail("restricted: caf: invalid MPEG audio presentation length")
  }
  let start = track.frames[0].pos.to_int()
  let end = stream.length()
  let last = track.frames[track.frames.length() - 1]
  guard start == track.id3v2_size + track.info_frame_size &&
    last.pos + last.size.to_int64() == end.to_int64() else {
    fail("restricted: caf: noncontiguous or truncated MPEG audio")
  }
  let block = track.frame_size.to_int64()
  let coded = head.to_int64() + valid
  let count = ((coded + block - 1L) / block).to_int()
  guard count > 0 && count <= 16777216 && count <= track.frames.length() else {
    fail("restricted: caf: invalid MPEG audio packet count")
  }
  let pakt : Array[Byte] = []
  @format_encode.caf_mux_u64be(pakt, count.reinterpret_as_uint().to_uint64())
  @format_encode.caf_mux_u64be(pakt, valid.reinterpret_as_uint64())
  @format_encode.caf_mux_u32be(pakt, head.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(
    pakt,
    (count.to_int64() * block - coded).to_int().reinterpret_as_uint(),
  )
  let mut stop = start
  for i in 0..<count {
    let frame = track.frames[i]
    guard frame.pos.to_int() == stop else {
      fail("restricted: caf: noncontiguous MPEG audio frames")
    }
    let word = @format_shared.rb32(stream, stop)
    let header = match @shared.avpriv_mpegaudio_decode_header(word) {
      Ok(value) => value
      Err(_) => fail("restricted: caf: invalid MPEG audio header")
    }
    guard !header.free_format && header.frame_size == frame.size else {
      fail("restricted: caf: changing or invalid MPEG audio header")
    }
    let info = require(@shared.ff_mpa_decode_header(word))
    guard info.channels == track.channels else {
      fail("restricted: caf: changing or invalid MPEG audio header")
    }
    @format_encode.caf_mux_descr_len(pakt, frame.size)
    stop += frame.size
  }
  let size = stop - start
  guard size.to_int64() + pakt.length().to_int64() <= 0x7fffffffL - 80L else {
    fail("restricted: caf: MPEG audio output is too large")
  }
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, track.sample_rate.to_double())
  @format_encode.caf_mux_tag(desc, "." + track.codec)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, track.frame_size.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, track.channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 0U)
  let out = b"caff\x00\x01\x00\x00".to_array()
  @format_encode.caf_mux_chunk(out, "desc", desc)
  @format_encode.caf_mux_chunk(out, "pakt", pakt)
  @format_encode.caf_mux_tag(out, "data")
  @format_encode.caf_mux_u64be(out, (size.to_int64() + 4L).reinterpret_as_uint64())
  @format_encode.caf_mux_u32be(out, 0U)
  for byte in stream[start:stop] {
    out.push(byte)
  }
  Bytes::from_array(out)
}

///|
/// Encode mono or stereo PCM as MPEG Layer II in CAF at the source sample
/// rate.
pub fn wav_to_caf_mp2(data : Bytes) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: CAF MP2 export requires mono or stereo")
  }
  let pcm = telem_to_s16(samples, in_bits)
  guard !pcm.is_empty() else { fail("restricted: CAF MP2 input has no samples") }
  let frames = pcm.length() / channels
  let encoder = require(
    @audio_encode.mpa_encoder_new(
      @audio_encode.mpa_encode_config(rate, channels, 64000 * channels),
    ),
  )
  let stream = muxx_encode_mpeg_stream(
    pcm,
    channels,
    1152,
    481,
    pcm => encoder.encode_frame(pcm),
    () => b"",
  )
  muxx_caf_mpeg_audio(stream, 481, frames.to_int64())
}

///|
/// Encode mono or stereo PCM as MPEG Layer III in CAF at the source sample
/// rate.
pub fn wav_to_caf_mp3(data : Bytes) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: CAF MP3 export requires mono or stereo")
  }
  let pcm = telem_to_s16(samples, in_bits)
  guard !pcm.is_empty() else { fail("restricted: CAF MP3 input has no samples") }
  let frames = pcm.length() / channels
  let bit_rate = if rate < 16000 { 64000 } else { 64000 * channels }
  let encoder = require(
    @audio_encode.mp3_encoder_new(
      @audio_encode.mp3_encode_config(rate, channels, bit_rate),
    ),
  )
  let block = encoder.samples_per_pass()
  let stream = muxx_encode_mpeg_stream(
    pcm,
    channels,
    block,
    1057,
    pcm => encoder.encode_frame(pcm),
    () => encoder.flush(),
  )
  muxx_caf_mpeg_audio(stream, 1057, frames.to_int64())
}

///|
/// Encode mono or stereo PCM as standalone WAV IMA (`adpcm_ima_wav`) or
/// Microsoft (`adpcm_ms`) ADPCM blocks in CAF with 1024-byte alignment.
pub fn wav_to_caf_adpcm(data : Bytes, codec : String) -> Bytes raise {
  let tag = match codec {
    "adpcm_ima_wav" => "ms\u0000\u0011"
    "adpcm_ms" => "ms\u0000\u0002"
    _ =>
      fail("restricted: CAF ADPCM codec must be adpcm_ima_wav or adpcm_ms")
  }
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: CAF WAV ADPCM export requires mono or stereo")
  }
  let pcm = telem_to_s16(samples, in_bits)
  guard !pcm.is_empty() else {
    fail("restricted: CAF WAV ADPCM input has no samples")
  }
  let frames = pcm.length() / channels
  let align = 1024
  let encoded = require(
    @audio_encode.encode_adpcm_wav(pcm, codec, channels, block_size=align),
  )
  muxx_caf_fixed_compressed(
    rate,
    channels,
    tag,
    encoded.payload,
    align,
    encoded.samples_per_block,
    4,
    frames.to_int64(),
  )
}

///|
/// Encode an integer PCM WAV as CAF with 32/64-bit floating-point PCM or
/// G.711 A-law/mu-law. `codec` is `pcm_f32le`, `pcm_f32be`, `pcm_f64le`,
/// `pcm_f64be`, `pcm_alaw` or `pcm_mulaw`.
pub fn wav_to_caf_samples(data : Bytes, codec : String) -> Bytes raise {
  let (tag, width, flags) = match codec {
    "pcm_f32le" => ("lpcm", 4, 3U)
    "pcm_f32be" => ("lpcm", 4, 1U)
    "pcm_f64le" => ("lpcm", 8, 3U)
    "pcm_f64be" => ("lpcm", 8, 1U)
    "pcm_alaw" => ("alaw", 1, 0U)
    "pcm_mulaw" => ("ulaw", 1, 0U)
    _ =>
      fail(
        "restricted: CAF sample codec must be pcm_f32le, pcm_f32be, pcm_f64le, pcm_f64be, pcm_alaw or pcm_mulaw",
      )
  }
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard rate > 0 && channels > 0 && channels <= 32 else {
    fail("restricted: caf: invalid sample rate or channel count")
  }
  let frames = samples.length() / channels
  let align = width * channels
  let size = frames.to_int64() * align.to_int64()
  guard frames > 0 && size <= 0x7fffffffL - 92L else {
    fail("restricted: caf: invalid audio payload size")
  }
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, rate.to_double())
  @format_encode.caf_mux_tag(desc, tag)
  @format_encode.caf_mux_u32be(desc, flags)
  @format_encode.caf_mux_u32be(desc, align.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 1U)
  @format_encode.caf_mux_u32be(desc, channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, (width * 8).reinterpret_as_uint())
  let out : Array[Byte] = Array(capacity=92 + size.to_int())
  @format_encode.caf_mux_tag(out, "caff")
  @format_encode.caf_mux_u16be(out, 1)
  @format_encode.caf_mux_u16be(out, 0)
  @format_encode.caf_mux_chunk(out, "desc", desc)
  let mask : UInt32 = if channels == 1 { 4U } else if channels == 2 { 3U } else { 0U }
  if mask <= 0x3ffffU && mask.popcnt() == channels {
    let layout : Array[Byte] = []
    let layout_tag : UInt32 = match mask {
      4U => 0x00640001U
      3U => 0x00650002U
      _ => 0x10000U
    }
    @format_encode.caf_mux_u32be(layout, layout_tag)
    @format_encode.caf_mux_u32be(
      layout,
      if layout_tag == 0x10000U { mask } else { 0U },
    )
    @format_encode.caf_mux_u32be(layout, 0U)
    @format_encode.caf_mux_chunk(out, "chan", layout)
  }
  @format_encode.caf_mux_tag(out, "data")
  @format_encode.caf_mux_u64be(out, (size + 4L).reinterpret_as_uint64())
  @format_encode.caf_mux_u32be(out, 0U)
  if width == 1 {
    let s16 = muxx_shift_samples(samples, in_bits, 16)
    let encoded = if tag == "alaw" {
      @audio_encode.pcm_alaw_encode(s16[:])
    } else {
      @audio_encode.pcm_mulaw_encode(s16[:])
    }
    for byte in encoded {
      out.push(byte)
    }
  } else {
    let big_endian = (flags & 2U) == 0U
    let normalized = muxx_normalize(samples, in_bits)
    for sample in normalized {
      if width == 4 {
        @format_encode.wav_mux_w32(
          out,
          Float::from_double(sample).reinterpret_as_uint(),
          big_endian,
        )
      } else if big_endian {
        @format_encode.caf_mux_u64be(out, sample.reinterpret_as_uint64())
      } else {
        @format_encode.wav_mux_u64(
          out,
          sample.reinterpret_as_uint64().reinterpret_as_int64(),
        )
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// Encode mono 8 kHz PCM as GSM in QuickTime MOV with an `agsm` track and
/// the exact PCM presentation duration.
pub fn wav_to_mov_gsm(data : Bytes) -> Bytes raise {
  let (channels, rate, _, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: MOV GSM export requires mono 8000 Hz PCM (no resampler)")
  }
  let frames = samples.length()
  guard frames > 0 else { fail("restricted: MOV GSM needs at least one sample") }
  let payload = wav_to_gsm(data, false)
  guard payload.length() > 0 && payload.length() % 33 == 0 else {
    fail("restricted: invalid GSM frame payload")
  }
  let count = payload.length() / 33
  let packets : Array[Bytes] = []
  for i in 0..<count {
    let start = i * 33
    packets.push(payload[start:start + 33].to_owned())
  }
  let total = count.to_int64() * 160L
  guard frames.to_int64() <= total && total - frames.to_int64() < 160L else {
    fail("restricted: GSM presentation length out of range")
  }
  @format_encode.mp4_gsm_document(packets, total, frames)
}

///|
/// Wrap native FLAC frames in RIFF/WAV or Wave64 without re-encoding.
fn muxx_wav_flac_container(
  flac : Bytes,
  channel_mask : UInt32,
  wave64 : Bool,
) -> Bytes raise {
  let track = require(@format_decode.av_flac_open(flac))
  guard !track.frames.is_empty() && track.total_samples <= 0x7fffffffL else {
    fail("restricted: wav: invalid FLAC sample count")
  }
  guard channel_mask == 0U ||
    (channel_mask <= 0x3ffffU && channel_mask.popcnt() == track.channels) else {
    fail("restricted: wav: invalid FLAC channel bitmap")
  }
  let start = track.frames[0].pos.to_int()
  let size = flac.length() - start
  guard size <= 0x7fffffff - 192 else {
    fail("restricted: wav: FLAC payload is too large")
  }
  let average = size.to_int64() * track.sample_rate.to_int64() /
    track.total_samples
  guard average <= 0xffffffffL else {
    fail("restricted: wav: FLAC byte rate is too large")
  }
  let extensible = channel_mask != 0U ||
    track.channels > 2 ||
    track.sample_rate > 48000
  let fmt : Array[Byte] = []
  @format_encode.wav_mux_u16(fmt, if extensible { 0xfffe } else { 0xf1ac })
  @format_encode.wav_mux_u16(fmt, track.channels)
  @format_encode.wav_mux_u32(fmt, track.sample_rate.reinterpret_as_uint())
  @format_encode.wav_mux_u32(fmt, average.to_int().reinterpret_as_uint())
  @format_encode.wav_mux_u16(fmt, track.channels * ((track.bits + 7) / 8))
  @format_encode.wav_mux_u16(fmt, track.bits)
  @format_encode.wav_mux_u16(fmt, if extensible { 56 } else { 34 })
  if extensible {
    @format_encode.wav_mux_u16(fmt, track.bits)
    @format_encode.wav_mux_u32(
      fmt,
      if channel_mask != 0U {
        channel_mask
      } else {
        @format_decode.flac_default_channel_mask(track.channels)
      },
    )
    fmt.append(
      b"\xac\xf1\x00\x00\x00\x00\x10\x00\x80\x00\x00\xaa\x00\x38\x9b\x71".to_array(),
    )
  }
  fmt.append(track.streaminfo.to_array())
  let payload = flac[start:flac.length()].to_owned()
  let frames = track.total_samples.to_int()
  if wave64 {
    @format_encode.w64_mux_fact_data(payload, fmt, frames, include_data_padding=false)
  } else {
    @format_encode.wav_mux_fact_data(payload, fmt, frames)
  }
}

///|
/// Encode an integer PCM WAV as 16-, 24- or 32-bit FLAC in RIFF/WAV or
/// Wave64.
pub fn wav_to_wav_flac(data : Bytes, bits : Int32, wave64 : Bool) -> Bytes raise {
  muxx_wav_flac_container(muxx_wav_to_flac_bytes(data, bits), 0U, wave64)
}

///|
/// Encode an integer PCM WAV as 64-bit IEEE float, A-law or mu-law Wave64.
/// `codec` is `pcm_f64le`, `pcm_alaw` or `pcm_mulaw`.
pub fn wav_to_w64_samples(data : Bytes, codec : String) -> Bytes raise {
  let (bits, float, companding) = match codec {
    "pcm_f64le" => (64, true, "")
    "pcm_alaw" => (8, false, "alaw")
    "pcm_mulaw" => (8, false, "mulaw")
    _ =>
      fail(
        "restricted: Wave64 sample codec must be pcm_f64le, pcm_alaw or pcm_mulaw",
      )
  }
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels >= 1 && channels <= 64 && rate > 0 else {
    fail("restricted: invalid Wave64 stream parameters")
  }
  let frames = samples.length() / channels
  guard frames > 0 else { fail("restricted: Wave64 input has no samples") }
  let mux = require(
    @format_encode.w64_muxer_new(rate, channels, bits, float~, companding~),
  )
  if float {
    let normalized = muxx_normalize(samples, in_bits)
    mux.write_float64_samples(normalized[:])
  } else {
    let s16 = muxx_shift_samples(samples, in_bits, 16)
    mux.write_samples(s16[:])
  }
  mux.finish()
}

///|
/// Encode a mono or stereo integer PCM WAV as an ADPCM Wave64 file. `codec`
/// is `adpcm_ima_wav`, `adpcm_ms` or `adpcm_yamaha`; `block_size` is a power
/// of two from 32 to 8192.
pub fn wav_to_w64_adpcm(
  data : Bytes,
  codec : String,
  block_size : Int32,
) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: Wave64 ADPCM encoding needs a mono or stereo WAV")
  }
  let pcm = telem_to_s16(samples, in_bits)
  let encoded = require(
    @audio_encode.encode_adpcm_wav(pcm, codec, channels, block_size=block_size),
  )
  let extra = encoded.extradata
  let byte_rate = rate.to_int64() * block_size.to_int64() /
    encoded.samples_per_block.to_int64()
  let fmt : Array[Byte] = []
  @format_encode.wav_mux_u16(fmt, encoded.format_tag)
  @format_encode.wav_mux_u16(fmt, channels)
  @format_encode.wav_mux_u32(fmt, rate.reinterpret_as_uint())
  @format_encode.wav_mux_u32(fmt, byte_rate.to_int().reinterpret_as_uint())
  @format_encode.wav_mux_u16(fmt, block_size)
  @format_encode.wav_mux_u16(fmt, 4)
  @format_encode.wav_mux_u16(fmt, extra.length())
  for b in extra {
    fmt.push(b)
  }
  let frames = pcm.length() / channels
  @format_encode.w64_mux_fact_data(encoded.payload, fmt, frames)
}

///|
/// Encode a mono 8- or 16-bit integer PCM WAV as DFPWM1a in RIFF/WAV or
/// Wave64 at the source sample rate.
pub fn wav_to_wav_dfpwm(data : Bytes, wave64 : Bool) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.channels == 1 else {
    fail("restricted: WAV DFPWM encoding requires a mono WAV")
  }
  guard wave.sample_rate > 0 else {
    fail("restricted: WAV DFPWM: invalid sample rate")
  }
  let bits = wave.bits_per_sample
  guard bits == 8 || bits == 16 else {
    fail("restricted: WAV DFPWM encoding needs an 8-bit or 16-bit integer PCM WAV")
  }
  let frames = wave.samples.length() / (wave.channels * (bits / 8))
  guard frames > 0 else {
    fail("restricted: WAV DFPWM: empty audio")
  }
  let payload = wav_to_dfpwm(data)
  let fmt = @format_encode.dfpwm_waveformat(wave.sample_rate)
  if wave64 {
    @format_encode.w64_mux_fact_data(payload, fmt, frames)
  } else {
    @format_encode.dfpwm_riff(payload, fmt, frames)
  }
}
