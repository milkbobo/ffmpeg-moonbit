///|
/// Audio encoders that produce complete files or elementary streams: TTA,
/// WavPack, QOA, RoQ DPCM, ADPCM WAV (IMA/MS/Yamaha) and MP2/MP3. Input is an
/// integer PCM WAV; samples are reduced to the codec's native depth as noted
/// by each function.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
/// Encode a mono or stereo integer PCM WAV as a WavPack file carrying an
/// APEv2 tag (same key/value rules as `wavpack_set_tags`; an empty list
/// produces an untagged file).
pub fn wav_to_wavpack_tagged(
  data : Bytes,
  tags : Array[(String, String)],
) -> Bytes raise {
  let encoded = wav_to_wavpack(data)
  if tags.is_empty() {
    return encoded
  }
  wavpack_set_tags(encoded, tags)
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
/// Decode an ADPCM or Xan DPCM RIFF/WAVE file (`adpcm_ima_wav` 0x0011,
/// `adpcm_ms` 0x0002, `adpcm_yamaha` 0x0020, `adpcm_ima_oki` 0x0010/0x0017,
/// `adpcm_ct` 0x0200, `adpcm_ima_dk4` 0x0061, `adpcm_ima_dk3` 0x0062 or
/// `xan_dpcm` 0x594a, mono or stereo) to a signed 16-bit PCM WAV. The fact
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
  let mut byte_rate = 0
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
      byte_rate = u32(fp + 8)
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
    0x0010 | 0x0017 => "adpcm_ima_oki"
    0x0061 => "adpcm_ima_dk4"
    0x0062 => "adpcm_ima_dk3"
    0x0200 => "adpcm_ct"
    0x594a => "xan_dpcm"
    _ => fail("restricted: unsupported ADPCM WAV format tag \{tag}")
  }
  guard channels >= 1 && channels <= 2 && rate > 0 && (block_align > 0 || tag == 0x594a) else {
    fail("restricted: invalid ADPCM WAV stream parameters")
  }
  let raw = match payload {
    Some(value) => value
    None => fail("restricted: WAV is missing a data chunk")
  }
  if tag == 0x594a {
    let mut packet_size = @format_shared.wav_pcm_default_packet_size(
      block_align, codec, rate, channels, byte_rate * 8,
    )
    if packet_size < 0 {
      packet_size = 4096
    }
    let samples : Array[Int32] = []
    let mut at = 0
    while at < raw.length() {
      let end = (at + packet_size).min(raw.length())
      samples.append(
        require(@audio_decode.decode_xan_dpcm(raw[at:end], channels)),
      )
      at = end
    }
    guard !samples.is_empty() else {
      fail("restricted: Xan DPCM WAV has no packets")
    }
    return acw_wav_from_samples(samples, 16, rate, channels)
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
}///|
/// Parse a 4-byte MPEG Layer III header and return
/// `(frame_size, mono, mpeg1)`.
fn mp3_tag_parse_header(hdr : Bytes) -> (Int, Bool, Bool) raise {
  guard hdr.length() >= 4 && hdr[0].to_int() == 0xff &&
    (hdr[1].to_int() & 0xe0) == 0xe0 else {
    fail("restricted: invalid MP3 frame sync")
  }
  let b1 = hdr[1].to_int()
  let b2 = hdr[2].to_int()
  let b3 = hdr[3].to_int()
  let ver = (b1 >> 3) & 3
  let layer = (b1 >> 1) & 3
  guard ver != 1 && layer == 1 else {
    fail("restricted: unsupported MP3 frame header")
  }
  let br_idx = (b2 >> 4) & 15
  let sr_idx = (b2 >> 2) & 3
  guard br_idx >= 1 && br_idx <= 14 && sr_idx != 3 else {
    fail("restricted: invalid MP3 frame header")
  }
  let pad = (b2 >> 1) & 1
  let mode = (b3 >> 6) & 3
  let mono = mode == 3
  let br_m1 : FixedArray[Int] = [
    0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0,
  ]
  let br_m2 : FixedArray[Int] = [
    0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0,
  ]
  let base_rates : FixedArray[Int] = [44100, 48000, 32000]
  let kbps = if ver == 3 { br_m1[br_idx] } else { br_m2[br_idx] }
  let base = base_rates[sr_idx]
  let rate = if ver == 3 {
    base
  } else if ver == 2 {
    base / 2
  } else {
    base / 4
  }
  let frame_size = if ver == 3 {
    144 * kbps * 1000 / rate + pad
  } else {
    72 * kbps * 1000 / rate + pad
  }
  (frame_size, mono, ver == 3)
}

///|
fn mp3_tag_be32(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 24) & 0xff).to_byte())
  out.push(((v >> 16) & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
  out.push((v & 0xff).to_byte())
}

///|
/// Prepend a CBR Xing/Info metadata frame to a raw MP3 elementary stream.
fn mp3_add_info_frame(raw : Bytes) -> Bytes raise {
  guard raw.length() >= 4 else { fail("restricted: MP3 stream is empty") }
  let (frame_size, mono, mpeg1) = mp3_tag_parse_header(raw)
  let mut pos = 0
  let mut frames = 0
  while pos < raw.length() {
    guard pos + 4 <= raw.length() else {
      fail("restricted: truncated MP3 frame")
    }
    let (sz, _, _) = mp3_tag_parse_header(raw[pos:pos + 4].to_owned())
    guard sz > 0 && pos + sz <= raw.length() else {
      fail("restricted: truncated MP3 frame payload")
    }
    frames += 1
    pos += sz
  }
  guard frames > 0 && pos == raw.length() else {
    fail("restricted: malformed MP3 frame sequence")
  }
  let side = if mpeg1 {
    if mono {
      17
    } else {
      32
    }
  } else if mono {
    9
  } else {
    17
  }
  let info_off = 4 + side
  guard frame_size >= info_off + 120 else {
    fail("restricted: MP3 frame too small for Info header")
  }
  let out : Array[Byte] = []
  for i in 0..<4 {
    out.push(raw[i])
  }
  while out.length() < info_off {
    out.push((0).to_byte())
  }
  for c in "Info" {
    out.push(c.to_int().to_byte())
  }
  mp3_tag_be32(out, 0x0f)
  mp3_tag_be32(out, frames)
  mp3_tag_be32(out, frame_size + raw.length())
  for i in 0..<100 {
    out.push((255 * i / 100).to_byte())
  }
  mp3_tag_be32(out, 0)
  while out.length() < frame_size {
    out.push((0).to_byte())
  }
  for b in raw {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Encode a mono/stereo WAV as MP3 with optional ID3v2.4 tags (title, artist,
/// album) and a leading CBR Info frame (`xing = true`). With `xing` false
/// and empty tags this is identical to `wav_to_mp3`.
pub fn wav_to_mp3_tagged(
  data : Bytes,
  bit_rate : Int32,
  xing : Bool,
  title : String,
  artist : String,
  album : String,
) -> Bytes raise {
  let raw = wav_to_mp3(data, bit_rate)
  let mut out = if xing { mp3_add_info_frame(raw) } else { raw }
  let tags : Array[(String, String)] = []
  if !title.is_empty() {
    tags.push(("title", title))
  }
  if !artist.is_empty() {
    tags.push(("artist", artist))
  }
  if !album.is_empty() {
    tags.push(("album", album))
  }
  if !tags.is_empty() {
    out = require(@format_shared.id3v2_add_tags(out, tags))
  }
  out
}///|
/// Encode a mono or stereo integer PCM WAV as an audio-only uncompressed
/// Flash SWF (`FWS`) file carrying 4-bit Shockwave ADPCM in `SoundStreamBlock`
/// tags (4096 samples per channel per block, final block zero-padded).
/// Supports 11025, 22050 and 44100 Hz; `avm2` writes Flash 9 with
/// FileAttributes. No bitrate option: ADPCM is fixed at 4 bits/sample.
pub fn wav_to_swf_adpcm(data : Bytes, avm2 : Bool) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: SWF audio requires mono or stereo WAV")
  }
  guard rate == 11025 || rate == 22050 || rate == 44100 else {
    fail("restricted: SWF audio requires 11025, 22050 or 44100 Hz")
  }
  let pcm = telem_to_s16(samples, bits)
  let packets = require(@audio_encode.encode_swf_adpcm(pcm[:], channels))
  require(@format_encode.av_swf_mux_adpcm(rate, channels, packets, avm2=avm2))
}

///|
fn mp3_vbr_bitrates(rate : Int32) -> Array[Int32] {
  let candidates : Array[Int32] = [
    16000, 24000, 32000, 40000, 48000, 56000, 64000, 80000, 96000, 112000,
    128000, 160000, 192000, 224000, 256000, 320000,
  ]
  let out : Array[Int32] = []
  for b in candidates {
    if @audio_encode.mp3_encode_check_config(rate, b / 1000) >= 0 {
      out.push(b)
    }
  }
  out
}

///|
/// Encode a mono or stereo integer PCM WAV as a variable-bitrate MP3 raw
/// stream. Each frame's bitrate is chosen from the encoder-supported rates
/// for `quality` in 0 (highest) through 9 (lowest) and the frame's peak
/// level; frames remain self-contained with the bit reservoir disabled.
pub fn wav_to_mp3_vbr(data : Bytes, quality : Int32) -> Bytes raise {
  guard quality >= 0 && quality <= 9 else {
    fail("restricted: MP3 VBR quality must be in 0..9")
  }
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  let supported = mp3_vbr_bitrates(rate)
  guard !supported.is_empty() else {
    fail("restricted: MP3 VBR unsupported sample rate")
  }
  let encoder = require(
    @audio_encode.mp3_encoder_new(
      @audio_encode.mp3_encode_config(rate, channels, supported[0]),
    ),
  )
  let pcm = telem_to_s16(samples, bits)
  let sp = encoder.samples_per_pass()
  let per_frame = sp * channels
  let frames = (pcm.length() + per_frame - 1) / per_frame
  guard frames > 0 else { fail("restricted: MP3 input has no samples") }
  let out : Array[Byte] = []
  let n = supported.length()
  let span = (n - 1).to_double()
  for f in 0..<frames {
    let chunk : Array[Int32] = Array::make(per_frame, 0)
    let mut peak = 0
    for i in 0..<per_frame {
      let at = f * per_frame + i
      if at < pcm.length() {
        let v = pcm[at]
        chunk[i] = v
        let a = if v < 0 { -v } else { v }
        if a > peak {
          peak = a
        }
      }
    }
    let raw_level = peak.to_double() / 32768.0
    let level = if raw_level > 1.0 { 1.0 } else { raw_level }
    let qbias = (5 - quality).to_double() / 20.0
    let mut pos = level * span + qbias * span
    if pos < 0.0 {
      pos = 0.0
    } else if pos > span {
      pos = span
    }
    let idx = (pos + 0.5).floor().to_int()
    require(encoder.set_bit_rate(supported[idx]))
    out.append(require(encoder.encode_frame(chunk)).to_array())
  }
  out.append(encoder.flush().to_array())
  Bytes::from_array(out)
}

///|
/// Prepend a VBR Xing metadata frame (frame/byte count, TOC and quality when
/// the first frame has room) to a raw MP3 elementary stream.
fn mp3_add_xing_frame(raw : Bytes, quality : Int32) -> Bytes raise {
  guard raw.length() >= 4 else { fail("restricted: MP3 stream is empty") }
  let (frame_size, mono, mpeg1) = mp3_tag_parse_header(raw)
  let offsets : Array[Int] = []
  let mut pos = 0
  while pos < raw.length() {
    guard pos + 4 <= raw.length() else {
      fail("restricted: truncated MP3 frame")
    }
    let (sz, _, _) = mp3_tag_parse_header(raw[pos:pos + 4].to_owned())
    guard sz > 0 && pos + sz <= raw.length() else {
      fail("restricted: truncated MP3 frame payload")
    }
    offsets.push(pos)
    pos += sz
  }
  guard !offsets.is_empty() && pos == raw.length() else {
    fail("restricted: malformed MP3 frame sequence")
  }
  let side = if mpeg1 {
    if mono {
      17
    } else {
      32
    }
  } else if mono {
    9
  } else {
    17
  }
  let info_off = 4 + side
  let full_size = info_off + 4 + 4 + 8 + 100 + 4
  let minimal_size = info_off + 4 + 4 + 8
  let flags = if frame_size >= full_size {
    0x0f
  } else if frame_size >= minimal_size {
    0x03
  } else {
    fail("restricted: MP3 frame too small for Xing header")
  }
  let out : Array[Byte] = []
  for i in 0..<4 {
    out.push(raw[i])
  }
  while out.length() < info_off {
    out.push((0).to_byte())
  }
  for c in "Xing" {
    out.push(c.to_int().to_byte())
  }
  mp3_tag_be32(out, flags)
  mp3_tag_be32(out, offsets.length())
  mp3_tag_be32(out, frame_size + raw.length())
  if flags == 0x0f {
    for i in 0..<100 {
      let target = raw.length() * i / 100
      let mut fi = 0
      while fi + 1 < offsets.length() && offsets[fi + 1] <= target {
        fi += 1
      }
      let toc = offsets[fi] * 256 / raw.length()
      out.push((if toc > 255 { 255 } else { toc }).to_byte())
    }
    let mut qval = 100 - quality * 10
    if qval < 0 {
      qval = 0
    }
    if qval > 100 {
      qval = 100
    }
    mp3_tag_be32(out, qval)
  }
  while out.length() < frame_size {
    out.push((0).to_byte())
  }
  for b in raw {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Encode a mono/stereo WAV as VBR MP3 with optional ID3v2.4 tags and a
/// leading Xing metadata frame (`xing = true`). With `xing` false and empty
/// tags this is identical to `wav_to_mp3_vbr`.
pub fn wav_to_mp3_vbr_tagged(
  data : Bytes,
  quality : Int32,
  xing : Bool,
  title : String,
  artist : String,
  album : String,
) -> Bytes raise {
  let raw = wav_to_mp3_vbr(data, quality)
  let mut out = if xing { mp3_add_xing_frame(raw, quality) } else { raw }
  let tags : Array[(String, String)] = []
  if !title.is_empty() {
    tags.push(("title", title))
  }
  if !artist.is_empty() {
    tags.push(("artist", artist))
  }
  if !album.is_empty() {
    tags.push(("album", album))
  }
  if !tags.is_empty() {
    out = require(@format_shared.id3v2_add_tags(out, tags))
  }
  out
}

///|
/// Encode a mono or stereo 16/24/32-bit integer PCM WAV as ALAC in a complete
/// MP4/M4A file (ftyp/mdat/moov with an `alac` sample entry carrying the
/// 36-byte magic cookie). Decodable by FFmpeg and by `mp4_alac_to_wav`.
pub fn wav_to_m4a_alac(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: M4A ALAC encoding supports mono or stereo WAV")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: M4A ALAC encoding needs a 16-, 24- or 32-bit integer PCM WAV")
  }
  let encoded = require(@audio_encode.alac_encode(samples, channels, rate, bits))
  @format_encode.mp4_alac_document(
    encoded.cookie,
    channels,
    bits,
    rate,
    encoded.frame_size,
    encoded.total_samples,
    encoded.frames,
  )
}
///|
/// Encode a mono or stereo 16/24/32-bit integer PCM WAV as ALAC in a complete
/// QuickTime MOV file (`qt  ` ftyp with an `alac` sample entry carrying the
/// 36-byte magic cookie). Decodable by FFmpeg, `mp4_alac_to_wav` and
/// `mp4_alac_to_m4a`.
pub fn wav_to_mov_alac(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: MOV ALAC encoding supports mono or stereo WAV")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: MOV ALAC encoding needs a 16-, 24- or 32-bit integer PCM WAV")
  }
  let encoded = require(@audio_encode.alac_encode(samples, channels, rate, bits))
  @format_encode.mp4_mov_alac_document(
    encoded.cookie,
    channels,
    bits,
    rate,
    encoded.frame_size,
    encoded.total_samples,
    encoded.frames,
  )
}
///|
/// Encode a mono or stereo 8/16/24/32-bit integer PCM WAV as Apple IMA4
/// (`ima4`) in a complete QuickTime MOV file: 64-sample blocks become
/// 34-byte packets per channel written into an `ima4` audio track.
/// Decodable by FFmpeg and `mov_ima4_to_wav`.
pub fn wav_to_mov_ima4(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: MOV IMA4 encoding supports mono or stereo WAV")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: MOV IMA4 encoding needs an 8/16/24/32-bit integer PCM WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let payload = require(@audio_encode.encode_adpcm_ima_qt(pcm[:], channels))
  let packet_bytes = 34 * channels
  guard !payload.is_empty() && payload.length() % packet_bytes == 0 else {
    fail("restricted: invalid IMA4 packets")
  }
  let frames : Array[Bytes] = []
  for i in 0..<(payload.length() / packet_bytes) {
    frames.push(payload[i * packet_bytes:(i + 1) * packet_bytes].to_owned())
  }
  let total_samples = (pcm.length() / channels).to_int64()
  @format_encode.mp4_ima4_document(channels, rate, total_samples, frames)
}
///|
/// Reverse every `width`-byte group of `payload`, converting between
/// little-endian and big-endian PCM sample layouts.
fn mov_reverse_sample_bytes(payload : Bytes, width : Int) -> Bytes {
  let out : Array[Byte] = Array(capacity=payload.length())
  let count = payload.length() / width
  for i in 0..<count {
    let base = i * width
    for j in 0..<width {
      out.push(payload[base + width - 1 - j])
    }
  }
  Bytes::from_array(out)
}

///|
/// Encode a mono or stereo 8/16/24/32-bit integer or 32/64-bit IEEE float
/// WAV as a PCM track in a complete QuickTime MOV file. Integer WAVs become
/// `raw ` (8-bit), `sowt` (16-bit little-endian), `in24` or `in32`
/// (big-endian); float WAVs become big-endian `fl32` or `fl64`.
/// Decodable by FFmpeg and `mov_pcm_to_wav`.
pub fn wav_to_mov_pcm(data : Bytes) -> Bytes raise {
  let (channels, rate, sample_bytes, payload, format) = match
    acw_wav_float_read(data) {
    Some((rate, channels, bits, payload)) => {
      guard bits == 32 || bits == 64 else {
        fail("restricted: MOV PCM float encoding needs 32- or 64-bit float WAV")
      }
      let format = if bits == 32 { "fl32" } else { "fl64" }
      (
        channels, rate, bits / 8,
        mov_reverse_sample_bytes(payload, bits / 8), format,
      )
    }
    None => {
      let (channels, rate, bits, samples) = telem_wav_samples(data)
      guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
        fail("restricted: MOV PCM encoding needs an 8/16/24/32-bit integer WAV")
      }
      let le = acw_encode_samples_le(samples, bits)
      if bits == 8 {
        (channels, rate, 1, le, "raw ")
      } else if bits == 16 {
        (channels, rate, 2, le, "sowt")
      } else if bits == 24 {
        (channels, rate, 3, mov_reverse_sample_bytes(le, 3), "in24")
      } else {
        (channels, rate, 4, mov_reverse_sample_bytes(le, 4), "in32")
      }
    }
  }
  guard channels == 1 || channels == 2 else {
    fail("restricted: MOV PCM encoding supports mono or stereo WAV")
  }
  guard rate > 0 else {
    fail("restricted: MOV PCM encoding needs a positive sample rate")
  }
  let frame_bytes = channels * sample_bytes
  guard payload.length() > 0 && payload.length() % frame_bytes == 0 else {
    fail("restricted: MOV PCM WAV payload is incomplete")
  }
  let total_frames = (payload.length() / frame_bytes).to_int64()
  @format_encode.mp4_pcm_document(
    format, channels, rate, frame_bytes, total_frames, payload,
  )
}

///|
/// Encode an 8000 Hz mono integer PCM WAV as a RealMedia `.rm` file with a
/// RealAudio 14.4 (`lpcJ`, 20-byte frames of 160 samples) audio stream.
pub fn wav_to_rm(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail(
      "restricted: RealAudio 14.4 encoding needs an 8000 Hz mono integer PCM WAV",
    )
  }
  let pcm = telem_to_s16(samples, bits)
  guard !pcm.is_empty() else {
    fail("restricted: RealMedia input has no samples")
  }
  let raw = @audio_encode.ra144_encode(pcm)
  let muxer = require(
    @format_encode.rm_audio_muxer_new_tag(b"lpcJ", 8000, 1, 8000, 160),
  )
  let mut pos = 0
  while pos < raw.length() {
    require(muxer.write_packet(raw[pos:pos + 20].to_owned()))
    pos += 20
  }
  muxer.finish()
}

///|
/// Whether an input starts with an MP4/MOV top-level box.
fn restricted_audio_is_mp4_mov(data : Bytes) -> Bool {
  if data.length() < 8 {
    return false
  }
  let tag = data[4:8]
  tag == b"ftyp"[:] ||
  tag == b"moov"[:] ||
  tag == b"mdat"[:] ||
  tag == b"wide"[:] ||
  tag == b"free"[:] ||
  tag == b"skip"[:]
}

///|
/// Decode an audio file of one of the common supported containers/codecs into
/// a 16-bit PCM WAV, dispatching by its magic bytes. This is the input side
/// of the restricted `ffmpeg` command.
pub fn audio_decode_to_wav(data : Bytes) -> Bytes raise {
  let n = data.length()
  if n >= 12 && data[0:4] == b"RIFF"[:] && data[8:12] == b"WAVE"[:] {
    return data
  }
  if n >= 4 && data[0:4] == b"fLaC"[:] {
    return flac_to_wav(data)
  }
  if n >= 4 && data[0:4] == b"OggS"[:] {
    return ogg_vorbis_to_wav(data) catch {
      _ => ogg_flac_to_wav(data)
    }
  }
  if probe_is_mkv(data) {
    return mkv_pcm_to_wav(data) catch {
      _ =>
        mkv_flac_to_wav(data) catch {
          _ =>
            mkv_vorbis_to_wav(data) catch {
              _ =>
                mkv_alac_to_wav(data) catch {
                  _ =>
                    mkv_mp3_to_wav(data) catch {
                      _ => mkv_wavpack_to_wav(data)
                    }
                }
            }
        }
    }
  }
  if restricted_audio_is_mp4_mov(data) {
    return mov_pcm_to_wav(data) catch {
      _ =>
        mp4_alac_to_wav(data) catch {
          _ =>
            mov_flac_to_wav(data) catch {
              _ =>
                mov_mp3_to_wav(data) catch {
                  _ => mov_ima4_to_wav(data)
                }
            }
        }
    }
  }
  if (n >= 3 && data[0:3] == b"ID3"[:]) ||
    (n >= 2 && data[0].to_int() == 0xFF && (data[1].to_int() & 0xE0) == 0xE0) {
    return mpeg_audio_to_wav(data)
  }
  fail("restricted: unsupported audio input")
}

///|
/// The default audio encoder for an output format of the restricted `ffmpeg`
/// command (`""` when the format is not an audio container it writes).
pub fn audio_default_codec(format : String) -> String {
  match format {
    "flac" => "flac"
    "mp3" => "mp3"
    "mp2" => "mp2"
    "ogg" | "oga" => "vorbis"
    "wav" => "pcm_s16le"
    "matroska" | "mkv" | "mka" => "flac"
    "m4a" => "alac"
    "mov" | "mp4" => "alac"
    "caf" => "alac"
    _ => ""
  }
}

///|
/// Convert an audio file to `format` with `codec` (`""` uses the format's
/// default encoder). Decodes the input to PCM WAV and writes the output
/// container; the restricted `ffmpeg` command's conversion core.
pub fn audio_convert(
  data : Bytes,
  format : String,
  codec : String,
) -> Bytes raise {
  audio_convert_filtered(data, format, codec, "")
}

///|
/// Encode a PCM WAV with the requested output container and encoder.
fn audio_encode_wav(
  wav : Bytes,
  format : String,
  encoder : String,
  bit_rate~ : Int32 = 0,
  quality~ : Int32 = -1,
) -> Bytes raise {
  let target_bit_rate = if bit_rate > 0 { bit_rate } else { 192000 }
  match (format, encoder) {
    ("flac", "flac") => wav_to_flac(wav)
    ("mp3", "mp3") =>
      if quality >= 0 {
        wav_to_mp3_vbr(wav, quality)
      } else {
        wav_to_mp3(wav, target_bit_rate)
      }
    ("mp2", "mp2") => wav_to_mp2(wav, target_bit_rate)
    ("ogg", "vorbis") | ("oga", "vorbis") =>
      if quality >= 0 {
        wav_to_ogg_vorbis(wav, quality=quality)
      } else {
        wav_to_ogg_vorbis(wav)
      }
    ("ogg", "flac") | ("oga", "flac") => wav_to_ogg_flac(wav)
    ("ogg", "speex") | ("oga", "speex") =>
      if quality >= 0 {
        wav_to_ogg_speex(wav, quality=quality)
      } else {
        wav_to_ogg_speex(wav)
      }
    ("wav", "pcm_s16le") => wav_to_wav16(wav)
    ("matroska", "flac") | ("mkv", "flac") | ("mka", "flac") =>
      wav_to_mkv_flac(wav)
    ("matroska", "alac") | ("mkv", "alac") | ("mka", "alac") =>
      wav_to_mkv_alac(wav)
    ("matroska", "vorbis") | ("mkv", "vorbis") | ("mka", "vorbis") =>
      wav_to_mkv_vorbis(wav)
    ("matroska", "pcm_s16le") | ("mkv", "pcm_s16le") | ("mka", "pcm_s16le") =>
      wav_to_mkv_pcm(wav)
    ("matroska", "mp3") | ("mkv", "mp3") | ("mka", "mp3") =>
      wav_to_mkv_mp3(wav, target_bit_rate)
    ("matroska", "mp2") | ("mkv", "mp2") | ("mka", "mp2") =>
      wav_to_mkv_mp2(wav, target_bit_rate)
    ("m4a", "alac") => wav_to_m4a_alac(wav)
    ("mov", "alac") | ("mp4", "alac") => wav_to_mov_alac(wav)
    ("mov", "flac") | ("mp4", "flac") => wav_to_mov_flac(wav)
    ("mov", "pcm_s16le") | ("mp4", "pcm_s16le") => wav_to_mov_pcm(wav)
    ("caf", "alac") => wav_to_caf_alac(wav)
    ("caf", "flac") => wav_to_caf_flac(wav, 16)
    ("caf", "pcm_s16le") => wav_to_caf_pcm(wav)
    _ =>
      fail(
        "restricted: unsupported audio conversion to \{format} with codec \{encoder}",
      )
  }
}

///|
/// Decode an audio input to PCM WAV, optionally apply `-ss`/`-t` trimming and
/// an audio filter chain (`-af`/`-ar`), and encode it in the requested output
/// container. `bit_rate` and `quality` map to `-b:a` and `-q:a` where the
/// selected encoder supports them.
pub fn audio_convert_filtered(
  data : Bytes,
  format : String,
  codec : String,
  filter : String,
  bit_rate~ : Int32 = 0,
  quality~ : Int32 = -1,
  start~ : Double = -1.0,
  duration~ : Double = -1.0,
  sample_rate~ : Int32 = 0,
) -> Bytes raise {
  let wav = audio_decode_to_wav(data)
  let mut chain = filter
  if start >= 0.0 || duration > 0.0 {
    let trim_start = if start >= 0.0 { start } else { 0.0 }
    let mut trim = "atrim=start=" + trim_start.to_string()
    if duration > 0.0 {
      trim += ":duration=" + duration.to_string()
    }
    chain = if chain == "" { trim } else { chain + "," + trim }
  }
  if sample_rate > 0 {
    let rate_filter = "aformat=sample_rates=" + sample_rate.to_string()
    chain = if chain == "" { rate_filter } else { chain + "," + rate_filter }
  }
  let filtered = if chain == "" {
    wav
  } else {
    let (_, out) = filter_wav(wav, chain)
    out
  }
  let encoder = if codec == "" {
    audio_default_codec(format)
  } else {
    codec
  }
  if encoder == "" {
    fail("restricted: unsupported audio output format \{format}")
  }
  audio_encode_wav(
    filtered, format, encoder, bit_rate=bit_rate, quality=quality,
  )
}
