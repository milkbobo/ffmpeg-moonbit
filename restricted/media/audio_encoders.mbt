///|
/// Audio encoders that produce complete files or elementary streams: TTA,
/// WavPack, QOA, RoQ DPCM, ADPCM WAV (IMA/MS/Yamaha) and MP2/MP3. Input is an
/// integer PCM WAV; samples are reduced to the codec's native depth as noted
/// by each function.

///|
fn aenc_u16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
fn aenc_u32(out : Array[Byte], v : Int32) -> Unit {
  for i in 0..<4 {
    out.push(((v >> (8 * i)) & 0xff).to_byte())
  }
}

///|
fn aenc_tag(out : Array[Byte], tag : String) -> Unit {
  for c in tag {
    out.push(c.to_int().to_byte())
  }
}

///|
/// Encode an 8-, 16- or 24-bit integer PCM WAV as a complete native TTA1 file
/// (header, seek table and range-coded frames). 24-bit input is exact; the
/// matching `ttaToWav` decoder emits 8/16/24-bit sources as 8/16/32-bit WAV.
pub fn wav_to_tta(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard bits == 8 || bits == 16 || bits == 24 else {
    fail("restricted: TTA encoding needs an 8-, 16- or 24-bit integer PCM WAV")
  }
  require(@audio_encode.encode_tta(samples, rate, channels, bits))
}

///|
/// Encode a 16-, 24- or 32-bit integer PCM WAV (mono or stereo) as a
/// complete WavPack `.wv` file. The output is lossless; 16- and 32-bit
/// inputs round-trip through `wavpackToWav` byte-exactly, while 24-bit input
/// decodes to 32-bit WAV with the same 24-bit samples left aligned.
pub fn wav_to_wavpack(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: WavPack encoding supports mono or stereo WAV")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: WavPack encoding needs a 16-, 24- or 32-bit integer PCM WAV")
  }
  require(@audio_encode.ff_wavpack_encode(samples, rate, channels, bits))
}

///|
/// Encode a mono or stereo integer PCM WAV as a complete QOA ("Quite OK
/// Audio") file with the `qoaf` header. Samples deeper than 16 bits are
/// reduced to signed 16-bit. QOA is lossy; `qoaToWav` decodes the result.
pub fn wav_to_qoa(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels >= 1 && channels <= 8 else {
    fail("restricted: QOA encoding supports one to eight channels")
  }
  let pcm = telem_to_s16(samples, bits)
  require(@audio_encode.encode_qoa(pcm, rate, channels))
}

///|
/// Decode raw RoQ DPCM audio chunks to signed 16-bit WAV. `channels` is 1 or
/// 2 and `sample_rate` is explicit because the chunk stream carries neither.
/// The stream is a sequence of chunks, each with a 2-byte header
/// (`0x1f+channels`, `0x10`), a 4-byte little-endian payload size and two
/// predictor bytes.
pub fn roq_dpcm_to_wav(
  data : Bytes,
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard channels == 1 || channels == 2 else {
    fail("restricted: RoQ DPCM needs one or two channels")
  }
  telem_validate_rate(sample_rate)
  let samples : Array[Int32] = []
  let mut pos = 0
  while pos + 8 <= data.length() {
    guard data[pos].to_int() == 0x1f + channels && data[pos + 1] == b'\x10' else {
      fail("restricted: invalid RoQ audio chunk header")
    }
    let size = data[pos + 2].to_int() |
      (data[pos + 3].to_int() << 8) |
      (data[pos + 4].to_int() << 16) |
      (data[pos + 5].to_int() << 24)
    guard size >= 0 && pos + 8 + size <= data.length() else {
      fail("restricted: truncated RoQ audio chunk")
    }
    let chunk = data[pos:pos + 8 + size].to_owned()
    samples.append(require(@audio_decode.decode_roq_dpcm(chunk[:], channels)))
    pos += 8 + size
  }
  guard !samples.is_empty() && pos == data.length() else {
    fail("restricted: RoQ DPCM stream has no complete chunks")
  }
  acw_wav_from_samples(samples, 16, sample_rate, channels)
}

///|
/// Encode a mono or stereo integer PCM WAV as raw RoQ DPCM audio chunks.
/// Samples are reduced to signed 16-bit; the final 735-frame chunk is
/// zero-padded, so decoding returns whole 735-frame chunks.
pub fn wav_to_roq_dpcm(data : Bytes) -> Bytes raise {
  let (channels, _, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: RoQ DPCM encoding needs a mono or stereo WAV")
  }
  require(@audio_encode.encode_roq_dpcm(telem_to_s16(samples, bits), channels))
}

///|
/// Encode a mono or stereo integer PCM WAV as an ADPCM RIFF/WAVE file.
/// `codec` is `adpcm_ima_wav`, `adpcm_ms` or `adpcm_yamaha`; `block_size` is
/// a power of two from 32 to 8192 (default 1024). The final block is
/// zero-padded and the fact chunk records the original frame count. Samples
/// are reduced to signed 16-bit before encoding.
pub fn wav_to_adpcm_wav(
  data : Bytes,
  codec : String,
  block_size : Int32,
) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: ADPCM WAV encoding needs a mono or stereo WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let encoded = require(
    @audio_encode.encode_adpcm_wav(pcm, codec, channels, block_size=block_size),
  )
  let extra = encoded.extradata
  let byte_rate = rate.to_int64() * block_size.to_int64() /
    encoded.samples_per_block.to_int64()
  let fmt : Array[Byte] = []
  aenc_u16(fmt, encoded.format_tag)
  aenc_u16(fmt, channels)
  aenc_u32(fmt, rate)
  aenc_u32(fmt, byte_rate.to_int())
  aenc_u16(fmt, block_size)
  aenc_u16(fmt, 4)
  aenc_u16(fmt, extra.length())
  for b in extra {
    fmt.push(b)
  }
  let frames = samples.length() / channels
  let payload = encoded.payload
  let out : Array[Byte] = []
  aenc_tag(out, "RIFF")
  aenc_u32(out, 50 + extra.length() + payload.length())
  aenc_tag(out, "WAVE")
  aenc_tag(out, "fmt ")
  aenc_u32(out, fmt.length())
  out.append(fmt[:])
  aenc_tag(out, "fact")
  aenc_u32(out, 4)
  aenc_u32(out, frames)
  aenc_tag(out, "data")
  aenc_u32(out, payload.length())
  out.append(payload.to_array()[:])
  Bytes::from_array(out)
}

///|
/// Decode an ADPCM RIFF/WAVE file (`adpcm_ima_wav`, `adpcm_ms` or
/// `adpcm_yamaha`, mono or stereo) to a signed 16-bit PCM WAV. The fact
/// chunk, when present, trims the zero padding of the final block.
pub fn adpcm_wav_to_wav(data : Bytes) -> Bytes raise {
  let u16 = (off : Int32) => data[off].to_int() | (data[off + 1].to_int() << 8)
  let u32 = (off : Int32) => u16(off) | (u16(off + 2) << 16)
  guard data.length() >= 12 && data[0:4] == b"RIFF"[:] && data[8:12] == b"WAVE"[:] else {
    fail("restricted: expected a RIFF/WAVE file")
  }
  let mut pos = 12
  let mut tag = 0
  let mut channels = 0
  let mut rate = 0
  let mut block_align = 0
  let mut bits = 0
  let mut extra : Bytes = b""
  let mut have_fmt = false
  let mut fact : Int64 = -1L
  let mut payload : Bytes? = None
  while pos + 8 <= data.length() {
    let id = data[pos:pos + 4]
    let size = u32(pos + 4)
    guard size >= 0 && pos + 8 + size <= data.length() else {
      fail("restricted: truncated WAV chunk")
    }
    if id == b"fmt "[:] {
      guard size >= 16 else { fail("restricted: truncated WAV fmt chunk") }
      let fp = pos + 8
      tag = u16(fp)
      channels = u16(fp + 2)
      rate = u32(fp + 4)
      block_align = u16(fp + 12)
      bits = u16(fp + 14)
      if size >= 18 {
        let cb = u16(fp + 16)
        guard 18 + cb <= size else { fail("restricted: truncated WAV extradata") }
        if cb > 0 {
          extra = data[fp + 18:fp + 18 + cb].to_owned()
        }
      }
      if tag == 0xFFFE && size >= 40 {
        tag = u16(fp + 24)
      }
      have_fmt = true
    } else if id == b"fact"[:] && size >= 4 {
      fact = u32(pos + 8).to_int64()
    } else if id == b"data"[:] {
      payload = Some(data[pos + 8:pos + 8 + size].to_owned())
    }
    pos += 8 + size + (size & 1)
  }
  guard have_fmt else { fail("restricted: WAV is missing a fmt chunk") }
  let codec = match tag {
    0x0011 => "adpcm_ima_wav"
    0x0002 => "adpcm_ms"
    0x0020 => "adpcm_yamaha"
    _ => fail("restricted: unsupported ADPCM WAV format tag \{tag}")
  }
  guard channels >= 1 && channels <= 2 && rate > 0 && block_align > 0 else {
    fail("restricted: invalid ADPCM WAV stream parameters")
  }
  let raw = match payload {
    Some(value) => value
    None => fail("restricted: WAV is missing a data chunk")
  }
  let codec_bits = if codec == "adpcm_ima_wav" { bits } else { 4 }
  let decoder = require(
    @audio_decode.adpcm_decoder_new(
      codec,
      channels,
      block_align=block_align,
      bits_per_coded_sample=codec_bits,
      extradata=if extra.length() > 0 { Some(extra) } else { None },
    ),
  )
  let samples : Array[Int32] = []
  let mut at = 0
  while at < raw.length() {
    let end = (at + block_align).min(raw.length())
    let block = raw[at:end].to_owned()
    let decoded = require(decoder.decode_block(block))
    samples.append(decoded.samples)
    at += block_align
  }
  guard !samples.is_empty() else { fail("restricted: ADPCM WAV has no blocks") }
  let trimmed = if fact > 0L && fact * channels.to_int64() < samples.length().to_int64() {
    samples[0:(fact * channels.to_int64()).to_int()].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, rate, channels)
}

///|
/// Encode a mono or stereo integer PCM WAV as a raw MPEG-1/2 Layer III (MP3)
/// elementary stream at `bit_rate` bits/s. Samples are reduced to signed
/// 16-bit; the final partial 576/1152-sample frame is zero-padded. No ID3 or
/// Xing header is written, so container delay/padding metadata is absent.
pub fn wav_to_mp3(data : Bytes, bit_rate : Int32) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  let config = @audio_encode.mp3_encode_config(rate, channels, bit_rate)
  let encoder = require(@audio_encode.mp3_encoder_new(config))
  let pcm = telem_to_s16(samples, bits)
  let sp = encoder.samples_per_pass()
  let per_frame = sp * channels
  let frames = (pcm.length() + per_frame - 1) / per_frame
  guard frames > 0 else { fail("restricted: MP3 input has no samples") }
  let out : Array[Byte] = []
  for f in 0..<frames {
    let chunk : Array[Int32] = Array::make(per_frame, 0)
    for i in 0..<per_frame {
      let at = f * per_frame + i
      if at < pcm.length() {
        chunk[i] = pcm[at]
      }
    }
    out.append(require(encoder.encode_frame(chunk)).to_array())
  }
  out.append(encoder.flush().to_array())
  Bytes::from_array(out)
}

///|
/// Encode a mono or stereo integer PCM WAV as a raw MPEG-1/2 Layer II (MP2)
/// elementary stream at `bit_rate` bits/s. Samples are reduced to signed
/// 16-bit; input is consumed in 1152-sample frames per channel with the final
/// partial frame zero-padded.
pub fn wav_to_mp2(data : Bytes, bit_rate : Int32) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  let config = @audio_encode.mpa_encode_config(rate, channels, bit_rate)
  let encoder = require(@audio_encode.mpa_encoder_new(config))
  let pcm = telem_to_s16(samples, bits)
  let per_frame = 1152 * channels
  let frames = (pcm.length() + per_frame - 1) / per_frame
  guard frames > 0 else { fail("restricted: MP2 input has no samples") }
  let out : Array[Byte] = []
  for f in 0..<frames {
    let chunk : Array[Int32] = Array::make(per_frame, 0)
    for i in 0..<per_frame {
      let at = f * per_frame + i
      if at < pcm.length() {
        chunk[i] = pcm[at]
      }
    }
    out.append(require(encoder.encode_frame(chunk)).to_array())
  }
  Bytes::from_array(out)
}
///|
/// Encode a mono or stereo integer PCM WAV as an audio-only uncompressed
/// Flash SWF (`FWS`) file containing MP3 packets in `SoundStreamBlock` tags.
/// MP3 encoding runs at `bit_rate` bits/s; the SWF container only supports
/// 11025, 22050 and 44100 Hz. `avm2` writes Flash 9 with FileAttributes.
pub fn wav_to_swf(
  data : Bytes,
  bit_rate : Int32,
  avm2 : Bool,
) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: SWF audio requires mono or stereo WAV")
  }
  guard rate == 11025 || rate == 22050 || rate == 44100 else {
    fail("restricted: SWF audio requires 11025, 22050 or 44100 Hz")
  }
  let config = @audio_encode.mp3_encode_config(rate, channels, bit_rate)
  let encoder = require(@audio_encode.mp3_encoder_new(config))
  let pcm = telem_to_s16(samples, bits)
  let sp = encoder.samples_per_pass()
  let per_frame = sp * channels
  let frames = (pcm.length() + per_frame - 1) / per_frame
  guard frames > 0 else { fail("restricted: SWF input has no samples") }
  let packets : Array[Bytes] = []
  for f in 0..<frames {
    let chunk : Array[Int32] = Array::make(per_frame, 0)
    for i in 0..<per_frame {
      let at = f * per_frame + i
      if at < pcm.length() {
        chunk[i] = pcm[at]
      }
    }
    let packet = require(encoder.encode_frame(chunk))
    if packet.length() > 0 {
      packets.push(packet)
    }
  }
  let tail = encoder.flush()
  if tail.length() > 0 {
    packets.push(tail)
  }
  require(@format_encode.av_swf_mux(rate, channels, packets, avm2=avm2))
}