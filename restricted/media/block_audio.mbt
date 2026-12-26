///|
/// Block and packet audio codecs: SBC/mSBC, classic aptX, SMPTE 302M,
/// Blu-ray LPCM, D-Cinema DAUD and planar PCM. Raw streams carry no headers,
/// so where needed the rate, channel count or depth is an explicit argument.

///|
/// Interleave planar PCM rows into a single sample buffer.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn block_interleave(planar : Array[Array[Int32]], channels : Int32) -> Array[Int32] raise {
  guard planar.length() == channels && channels >= 1 else {
    fail("restricted: inconsistent channel data")
  }
  let frames = planar[0].length()
  for row in planar {
    guard row.length() == frames else {
      fail("restricted: inconsistent channel data")
    }
  }
  let out : Array[Int32] = []
  for i in 0..<frames {
    for c in 0..<channels {
      out.push(planar[c][i])
    }
  }
  out
}

///|
/// Decode a raw SBC or mSBC stream (concatenated frames, each with its own
/// header) to signed 16-bit WAV. The sample rate (16/32/44.1/48 kHz) and
/// channel count come from each frame header; the stream must keep them
/// constant.
pub fn sbc_to_wav(data : Bytes) -> Bytes raise {
  let decoder = @audio_decode.sbc_decoder_new()
  let samples : Array[Int32] = []
  let mut pos = 0
  let mut channels = 0
  let mut rate = 0
  let mut first = true
  while pos < data.length() {
    let header = require(@audio_decode.parse_sbc_header(data[pos:]))
    guard header.frame_bytes > 0 && pos + header.frame_bytes <= data.length() else {
      fail("restricted: truncated SBC frame")
    }
    let planar = require(decoder.decode_frame(data[pos:pos + header.frame_bytes].to_owned()))
    if first {
      channels = header.channels
      rate = header.sample_rate
      first = false
    } else {
      guard header.channels == channels && header.sample_rate == rate else {
        fail("restricted: SBC stream parameters change")
      }
    }
    samples.append(block_interleave(planar, channels))
    pos += header.frame_bytes
  }
  guard !samples.is_empty() else { fail("restricted: SBC stream has no frames") }
  acw_wav_from_samples(samples, 16, rate, channels)
}

///|
/// Encode a mono or stereo integer PCM WAV as a raw SBC stream (or mono at
/// 16 kHz as mSBC when `msbc` is true). `bit_rate` (bits/s), `max_delay`
/// (microseconds) and `bitpool` configure the SBC encoder; `bitpool` zero
/// derives the pool from the bit rate. Only whole frames are written, so an
/// incomplete final frame is dropped.
pub fn wav_to_sbc(
  data : Bytes,
  msbc : Bool,
  bit_rate~ : Int32 = 128000,
  max_delay~ : Int32 = 13000,
  bitpool~ : Int32 = 0,
) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  let pcm = telem_to_s16(samples, bits)
  require(
    @audio_encode.encode_sbc(
      pcm,
      rate,
      channels,
      msbc=msbc,
      bit_rate=bit_rate,
      max_delay=max_delay,
      bitpool=bitpool,
    ),
  )
}

///|
/// Decode a raw classic aptX stream (4-byte stereo blocks, 4 frames per
/// block) to a 32-bit stereo WAV. `sample_rate` is explicit because aptX
/// carries no rate; the encoder always works at the conventional 44.1 or
/// 48 kHz. Samples use the native aptX s32 scale (24-bit signal range); use
/// `wavToAptx` to re-encode this WAV directly.
pub fn aptx_to_wav(data : Bytes, sample_rate : Int32) -> Bytes raise {
  telem_validate_rate(sample_rate)
  let audio = require(@audio_decode.ff_aptx_classic_decode(data))
  acw_wav_from_samples(audio.samples, 32, sample_rate, 2)
}

///|
/// Encode a stereo integer PCM WAV as a raw classic aptX stream. Stereo is
/// required (aptX Classic is always two channels). 8/16/24/32-bit samples
/// are reduced to the 16-bit internal precision and left aligned for the
/// encoder; the final partial 4-sample block is zero-padded.
pub fn wav_to_aptx(data : Bytes) -> Bytes raise {
  let (channels, _, bits, samples) = telem_wav_samples(data)
  guard channels == 2 else { fail("restricted: aptX encoding requires a stereo WAV") }
  let left : Array[Int32] = []
  let right : Array[Int32] = []
  for i in 0..<(samples.length() / 2) {
    let l = if bits >= 16 { samples[i * 2] >> (bits - 16) } else { samples[i * 2] << (16 - bits) }
    let r = if bits >= 16 { samples[i * 2 + 1] >> (bits - 16) } else { samples[i * 2 + 1] << (16 - bits) }
    left.push(l << 8)
    right.push(r << 8)
  }
  require(@audio_encode.encode_aptx_classic(left, right))
}

///|
/// Decode SMPTE 302M packets (each a 4-byte length/format header followed by
/// payload) to WAV. The header fixes 48 kHz and 2/4/6/8 channels; 16-bit
/// source samples produce 16-bit WAV and 20/24-bit source samples produce
/// 24-bit WAV (full scale is preserved). Multiple concatenated packets are
/// accepted and must agree on channels and depth.
pub fn s302m_to_wav(data : Bytes) -> Bytes raise {
  let samples : Array[Int32] = []
  let mut pos = 0
  let mut channels = 0
  let mut bits = 0
  let mut first = true
  while pos + 4 <= data.length() {
    let size = (data[pos].to_int() << 8) | data[pos + 1].to_int()
    guard size > 0 && pos + 4 + size <= data.length() else {
      fail("restricted: truncated S302M packet")
    }
    let (header, pcm) = require(
      @audio_decode.decode_s302m_pcm(data[pos:pos + 4 + size].to_owned()),
    )
    if first {
      channels = header.channels
      bits = header.bits
      first = false
    } else {
      guard header.channels == channels && header.bits == bits else {
        fail("restricted: S302M stream parameters change")
      }
    }
    samples.append(pcm)
    pos += 4 + size
  }
  guard !samples.is_empty() && !first else {
    fail("restricted: S302M stream has no packets")
  }
  let wav_bits = if bits <= 16 { 16 } else { 24 }
  let shift = 32 - wav_bits
  let out = samples.map(v => v >> shift)
  acw_wav_from_samples(out, wav_bits, 48000, channels)
}

///|
/// Encode a 48 kHz integer PCM WAV with 2, 4, 6 or 8 channels as SMPTE 302M
/// packets. `bits` selects the coded sample depth (16, 20 or 24). Long input
/// is split into multiple packets of at most 4096 frames.
pub fn wav_to_s302m(data : Bytes, bits : Int32) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard rate == 48000 else { fail("restricted: S302M requires a 48 kHz WAV") }
  let encoder = require(@audio_encode.S302mEncoder::new(channels, bits))
  let left : Array[Int32] = samples.map(v => v << (32 - in_bits))
  let frames_total = left.length() / channels
  guard frames_total > 0 else { fail("restricted: S302M input has no frames") }
  let pair_bytes = (bits + 4) / 4
  let max_pairs = 0xffff / pair_bytes
  let pairs_per_frame = channels / 2
  let max_frames = max_pairs / pairs_per_frame
  let chunk_frames = if max_frames > 4096 { 4096 } else { max_frames }
  let out : Array[Byte] = []
  let mut frame = 0
  while frame < frames_total {
    let n = if frames_total - frame < chunk_frames {
      frames_total - frame
    } else {
      chunk_frames
    }
    let chunk = left[frame * channels:(frame + n) * channels].to_owned()
    let packet = require(encoder.encode(chunk))
    out.append(packet.to_array())
    frame += n
  }
  Bytes::from_array(out)
}

///|
/// Decode Blu-ray LPCM packets (4-byte PES audio header plus payload) to
/// WAV at 48/96/192 kHz and the stream's channel layout. 16-bit streams
/// produce 16-bit WAV; 20- and 24-bit streams produce 24-bit WAV (20-bit
/// samples are padded to 24 bits with four zero low bits). Multiple
/// concatenated packets are accepted and must agree on parameters.
pub fn bluray_lpcm_to_wav(data : Bytes) -> Bytes raise {
  let samples : Array[Int32] = []
  let mut pos = 0
  let mut channels = 0
  let mut rate = 0
  let mut bits = 0
  let mut first = true
  while pos + 4 <= data.length() {
    let payload = (data[pos].to_int() << 8) | data[pos + 1].to_int()
    guard payload > 0 && pos + 4 + payload <= data.length() else {
      fail("restricted: truncated Blu-ray LPCM packet")
    }
    let (header, pcm) = require(
      @audio_decode.decode_bluray_lpcm(data[pos:pos + 4 + payload].to_owned()),
    )
    if first {
      channels = header.channels
      rate = header.sample_rate
      bits = header.bits
      first = false
    } else {
      guard header.channels == channels &&
        header.sample_rate == rate &&
        header.bits == bits else {
        fail("restricted: Blu-ray LPCM stream parameters change")
      }
    }
    samples.append(pcm)
    pos += 4 + payload
  }
  guard !samples.is_empty() && !first else {
    fail("restricted: Blu-ray LPCM stream has no packets")
  }
  let wav_bits = if bits == 16 { 16 } else { 24 }
  acw_wav_from_samples(samples, wav_bits, rate, channels)
}

///|
/// Encode an integer PCM WAV as Blu-ray LPCM packets at `bits` (16, 20 or
/// 24) and 48, 96 or 192 kHz with a supported channel layout. Input samples
/// of a different depth are rescaled to `bits` (20-bit output drops the low
/// four bits of a 24-bit source). Long input is split into multiple packets
/// that fit the 16-bit payload length field.
pub fn wav_to_bluray_lpcm(data : Bytes, bits : Int32) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  let encoder = require(@audio_encode.BlurayLpcmEncoder::new(channels, rate, bits))
  let rescaled = if in_bits == bits {
    samples
  } else if in_bits > bits {
    samples.map(v => v >> (in_bits - bits))
  } else {
    samples.map(v => v << (bits - in_bits))
  }
  let frames_total = rescaled.length() / channels
  guard frames_total > 0 else { fail("restricted: Blu-ray LPCM input has no frames") }
  let sample_bytes = if bits == 16 { 2 } else { 3 }
  let align = ((channels + 1) & -2) * sample_bytes
  let max_frames = 0xffff / align
  let chunk_frames = if max_frames > 4096 { 4096 } else { max_frames }
  let out : Array[Byte] = []
  let mut frame = 0
  while frame < frames_total {
    let n = if frames_total - frame < chunk_frames {
      frames_total - frame
    } else {
      chunk_frames
    }
    let chunk = rescaled[frame * channels:(frame + n) * channels].to_owned()
    let packet = require(encoder.encode(chunk))
    out.append(packet.to_array())
    frame += n
  }
  Bytes::from_array(out)
}

///|
/// Decode raw D-Cinema DAUD packets (4-byte big-endian size + 0x8010 flags,
/// then the 3-byte DAUD words) to signed 16-bit WAV. DAUD carries no stream
/// parameters, so `channels` and `sample_rate` are explicit (the D-Cinema
/// profile is 6 channels at 96000 Hz).
pub fn daud_to_wav(
  data : Bytes,
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard channels >= 1 else { fail("restricted: channel count must be positive") }
  telem_validate_rate(sample_rate)
  let samples : Array[Int32] = []
  let mut pos = 0
  while pos + 4 <= data.length() {
    let size = (data[pos].to_int() << 8) | data[pos + 1].to_int()
    guard size > 0 && pos + 4 + size <= data.length() else {
      fail("restricted: truncated DAUD packet")
    }
    let payload = data[pos + 4:pos + 4 + size].to_owned()
    samples.append(require(@audio_decode.decode_pcm_daud(payload[:])))
    pos += 4 + size
  }
  guard !samples.is_empty() && pos == data.length() else {
    fail("restricted: DAUD stream has no complete packets")
  }
  acw_wav_from_samples(samples, 16, sample_rate, channels)
}

///|
/// Encode a 6-channel 96000 Hz integer PCM WAV as a D-Cinema DAUD stream:
/// 2000-frame packets, each a big-endian 16-bit payload size, the 0x8010
/// flags word and the packed 3-byte words. Samples deeper than 16 bits are
/// reduced to signed 16-bit. This matches FFmpeg's `-f daud` output for the
/// same input, including a short final packet.
pub fn wav_to_daud(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 6 && rate == 96000 else {
    fail("restricted: D-Cinema DAUD requires 6 channels at 96000 Hz")
  }
  let pcm = telem_to_s16(samples, bits)
  let chunk = 2000 * channels
  let out : Array[Byte] = []
  let mut pos = 0
  while pos < pcm.length() {
    let n = if pcm.length() - pos < chunk {
      pcm.length() - pos
    } else {
      chunk
    }
    let payload = @audio_encode.encode_pcm_daud(pcm[pos:pos + n])
    let size = payload.length()
    guard size > 0 && size <= 0xffff else {
      fail("restricted: DAUD packet size is out of range")
    }
    out.push(((size >> 8) & 0xff).to_byte())
    out.push((size & 0xff).to_byte())
    out.push(b'\x80')
    out.push(b'\x10')
    out.append(payload.to_array())
    pos += n
  }
  Bytes::from_array(out)
}

///|/// Interleave planar signed 16-bit little-endian PCM (channel after channel,
/// no header) into WAV at `sample_rate`.
pub fn planar_s16le_to_wav(
  data : Bytes,
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard channels >= 1 else { fail("restricted: channel count must be positive") }
  telem_validate_rate(sample_rate)
  let planar = require(@audio_decode.decode_pcm_s16le_planar(channels, data))
  acw_wav_from_samples(block_interleave(planar, channels), 16, sample_rate, channels)
}

///|
/// Interleave planar signed 16-bit big-endian PCM into WAV at `sample_rate`.
pub fn planar_s16be_to_wav(
  data : Bytes,
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard channels >= 1 else { fail("restricted: channel count must be positive") }
  telem_validate_rate(sample_rate)
  let planar = require(@audio_decode.decode_pcm_s16be_planar(channels, data))
  acw_wav_from_samples(block_interleave(planar, channels), 16, sample_rate, channels)
}

///|
/// Decode length-prefixed DVD LPCM packets to WAV. Each packet is a 2-byte
/// big-endian payload size followed by one DVD LPCM PES payload (3-byte
/// DVD LPCM header plus packed sample data). The packet header selects
/// 16/20/24-bit depth, 1-8 channels and 32/44.1/48/96 kHz. 16-bit sources
/// produce 16-bit WAV; 20- and 24-bit sources produce 24-bit WAV (20-bit
/// samples are shifted to the 24-bit container with FFmpeg's scaling).
/// Multiple concatenated packets are accepted and must agree on parameters;
/// the stateful decoder carries partial blocks across packets. This is the
/// bare packet entry for DVD LPCM (the restricted tree has no MPEG-PS
/// demuxer).
pub fn dvd_lpcm_to_wav(data : Bytes) -> Bytes raise {
  let decoder = @audio_decode.PcmDvdDecoder::new()
  let samples : Array[Int32] = []
  let mut pos = 0
  let mut channels = 0
  let mut rate = 0
  let mut bits = 0
  let mut first = true
  while pos + 2 <= data.length() {
    let size = (data[pos].to_int() << 8) | data[pos + 1].to_int()
    guard size >= 3 && pos + 2 + size <= data.length() else {
      fail("restricted: truncated DVD LPCM packet")
    }
    let packet = data[pos + 2:pos + 2 + size].to_owned()
    let (ch, sr, b, pcm) = require(decoder.decode_packet(packet))
    if first {
      channels = ch
      rate = sr
      bits = b
      first = false
    } else {
      guard ch == channels && sr == rate && b == bits else {
        fail("restricted: DVD LPCM stream parameters change")
      }
    }
    samples.append(pcm)
    pos += 2 + size
  }
  guard pos == data.length() && !first && !samples.is_empty() else {
    fail("restricted: DVD LPCM stream has no complete packets")
  }
  let wav_bits = if bits <= 16 { 16 } else { 24 }
  let out = if wav_bits == 16 { samples } else { samples.map(v => v >> 8) }
  acw_wav_from_samples(out, wav_bits, rate, channels)
}
