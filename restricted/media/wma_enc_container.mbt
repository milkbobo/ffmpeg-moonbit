///|
/// WMA v1/v2 encoding from integer PCM WAV into an xWMA container
/// (RIFF/XWMA + fmt WAVEFORMATEX + dpds + data), which FFmpeg can demux and
/// decode. The encoder is the pinned FFmpeg-9-compatible port in
/// restricted/audio_encode.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn wma_le16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
fn wma_le32(out : Array[Byte], v : Int32) -> Unit {
  for i in 0..<4 {
    out.push(((v >> (8 * i)) & 0xff).to_byte())
  }
}

///|
/// Encode an integer PCM WAV as WMA v1 or v2 in an xWMA container.
/// `version` is 1 or 2, `bit_rate` is in bits/s (>= 24000), and `channels`
/// is 1 or 2 (as required by the port). Samples are normalized by 32768
/// and padded to a whole encoder frame. The output is a complete RIFF/XWMA
/// file containing a synthetic `dpds` table and the coded packets.
pub fn wav_to_wma(
  data : Bytes,
  version : Int32,
  bit_rate : Int32,
) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.channels == 1 || wave.channels == 2 else {
    fail("restricted: WMA encoding requires mono or stereo WAV")
  }
  let enc = require(
    @audio_encode.wma_encoder_new(version, wave.sample_rate, wave.channels, bit_rate),
  )
  let width = wave.bits_per_sample / 8
  guard width > 0 && width <= 4 else {
    fail("restricted: WMA encoding requires 8/16/24/32-bit PCM WAV")
  }
  let nframes = wave.samples.length() / (wave.channels * width)
  let frame_size = enc.frame_size()
  let block_align = enc.block_align()
  let extra = enc.extradata()
  let total = nframes + ((frame_size - nframes % frame_size) % frame_size)
  let samples : Array[Double] = Array::make(total * wave.channels, 0.0)
  for i in 0..<nframes {
    for ch in 0..<wave.channels {
      let pos = i * wave.channels + ch
      let mut v = 0
      for j in 0..<width {
        v = v | (wave.samples[pos * width + j].to_int() << (8 * j))
      }
      let shift = 32 - 8 * width
      v = v << shift >> shift
      samples[i * wave.channels + ch] = (v.to_double() / 32768.0)
    }
  }
  let packets : Array[Bytes] = []
  let mut at = 0
  while at < total {
    let frame : Array[Double] = Array::make(frame_size * wave.channels, 0.0)
    for i in 0..<frame_size {
      for ch in 0..<wave.channels {
        let pos = (at + i) * wave.channels + ch
        if pos < samples.length() {
          frame[i * wave.channels + ch] = samples[pos]
        }
      }
    }
    packets.push(require(enc.encode_frame(frame)))
    at += frame_size
  }
  guard packets.length() > 0 else {
    fail("restricted: WMA encoding produced no packets")
  }
  // RIFF/XWMA: fmt (WAVEFORMATEX + codec extradata) + dpds + data.
  let fmt : Array[Byte] = []
  wma_le16(fmt, if version == 1 { 0x0160 } else { 0x0161 })
  wma_le16(fmt, wave.channels)
  wma_le32(fmt, wave.sample_rate)
  wma_le32(fmt, (bit_rate / 8).to_int())
  wma_le16(fmt, block_align)
  wma_le16(fmt, 16)
  wma_le16(fmt, extra.length())
  for b in extra {
    fmt.push(b)
  }
  // dpds: cumulative decoded bytes after each packet (frame_size samples
  // per channel, s16 per sample).
  let dpds : Array[Byte] = []
  let mut cumulative = 0
  for _p in packets {
    cumulative += frame_size * wave.channels * 2
    wma_le32(dpds, cumulative)
  }
  let payload : Array[Byte] = []
  for p in packets {
    payload.append(p.to_array())
  }
  let out : Array[Byte] = []
  let tag = "RIFF"
  for c in tag {
    out.push(c.to_int().to_byte())
  }
  wma_le32(out, 4 + 4 + fmt.length() + 8 + dpds.length() + 8 + payload.length())
  let xwma = "XWMA"
  for c in xwma {
    out.push(c.to_int().to_byte())
  }
  for c in "fmt " {
    out.push(c.to_int().to_byte())
  }
  wma_le32(out, fmt.length())
  out.append(fmt)
  for c in "dpds" {
    out.push(c.to_int().to_byte())
  }
  wma_le32(out, dpds.length())
  out.append(dpds)
  for c in "data" {
    out.push(c.to_int().to_byte())
  }
  wma_le32(out, payload.length())
  out.append(payload)
  Bytes::from_array(out)
}
