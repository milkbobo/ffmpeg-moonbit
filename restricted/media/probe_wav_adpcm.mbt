// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): the RIFF WAVE header facts
// and decoder framing of the 4-bit WAVE ADPCM codecs (`riffdec.c`
// `ff_get_wav_header` / `compute_bitrate`, `wavdec.c` `wav_read_header` /
// `wav_read_packet`, `pcm.c` `ff_pcm_default_packet_size`, `utils.c`
// `get_audio_frame_duration`, `adpcm.c` `get_nb_samples` / the MS, IMA WAV,
// Yamaha and SWF decoders).
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2027-01-01.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The header facts of a 4-bit ADPCM RIFF WAVE file: the codec name ffprobe
/// uses, the stream parameters of `ff_get_wav_header`, the stream bit rate
/// after `compute_bitrate`, the extradata size of the `fmt ` chunk, the
/// payload and its sample count after `wav_read_header`.
#derive(Debug, Eq)
pub(all) struct AdpcmWavInfo {
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  bits : Int32
  byte_rate : Int32
  bit_rate : Int64
  extradata_size : Int32
  data_at : Int32
  data_size : Int32
  sample_count : Int64
}

///|
/// The ADPCM codec name of a WAVE format tag, `""` for any other tag.
pub fn probe_adpcm_wav_codec(tag : Int32) -> String {
  match tag {
    0x0002 => "adpcm_ms"
    0x0011 => "adpcm_ima_wav"
    0x0020 => "adpcm_yamaha"
    0x5346 => "adpcm_swf"
    _ => ""
  }
}

///|
/// The sample format the decoder of an ADPCM WAV codec reports: IMA WAV is
/// planar 16-bit (`s16p`), the others interleaved 16-bit (`s16`).
pub fn probe_adpcm_wav_sample_fmt(codec : String) -> String {
  if codec is "adpcm_ima_wav" {
    "s16p"
  } else {
    "s16"
  }
}

///|
/// The RIFF WAVE ADPCM header, `None` when the input is not a WAVE file with
/// one of the four 4-bit ADPCM format tags (MS 0x0002, IMA WAV 0x0011,
/// Yamaha 0x0020, Shockwave Flash 0x5346).
pub fn probe_adpcm_wav_info(bytes : Bytes) -> AdpcmWavInfo? {
  let n = bytes.length()
  if n < 12 || !probe_at(bytes, 0, "RIFF") || !probe_at(bytes, 8, "WAVE") {
    return None
  }
  let mut at = 12
  let mut have_fmt = false
  let mut tag = 0
  let mut channels = 0
  let mut rate = 0
  let mut byte_rate = 0
  let mut block_align = 0
  let mut bits = 0
  let mut extradata_size = 0
  let mut fact : Int64 = -1L
  let mut data_at = -1
  let mut data_size = 0
  let mut data_fits = false
  while at + 8 <= n {
    let size = asf_u32(bytes, at + 4)
    if probe_at(bytes, at, "fmt ") && size >= 16 && at + 8 + size <= n {
      let fp = at + 8
      tag = asf_u16(bytes, fp)
      channels = asf_u16(bytes, fp + 2)
      rate = asf_u32(bytes, fp + 4)
      byte_rate = asf_u32(bytes, fp + 8)
      block_align = asf_u16(bytes, fp + 12)
      bits = asf_u16(bytes, fp + 14)
      // WAVEFORMATEX: the cbSize bytes after the 18-byte header are the
      // extradata, clipped to the chunk (`ff_get_wav_header`)
      if size >= 18 {
        let cb = asf_u16(bytes, fp + 16)
        let avail = size - 18
        let cb_eff = if cb < avail { cb } else { avail }
        if tag == 0xFFFE && cb_eff >= 22 && size >= 40 {
          tag = asf_u16(bytes, fp + 24)
          extradata_size = if cb_eff > 22 { cb_eff - 22 } else { 0 }
        } else {
          extradata_size = cb_eff
        }
      }
      have_fmt = true
    } else if probe_at(bytes, at, "fact") && size >= 4 && at + 12 <= n {
      fact = asf_u32(bytes, at + 8).to_int64()
    } else if probe_at(bytes, at, "data") && data_at < 0 {
      data_at = at + 8
      if size == 0 || size < 0 || at + 8 + size > n {
        data_size = n - data_at
      } else {
        data_size = size
        data_fits = true
      }
    }
    if size < 0 {
      break
    }
    at = at + 8 + size + (size & 1)
  }
  let codec = probe_adpcm_wav_codec(tag)
  if !have_fmt ||
    codec is "" ||
    data_at < 0 ||
    rate <= 0 ||
    channels <= 0 ||
    block_align <= 0 ||
    bits < 2 ||
    bits > 5 ||
    data_size <= 0 {
    return None
  }
  // `wav_read_header`: the fact chunk's count is corrected for a wrong
  // channel count or an implausible sample count; codecs with exact bits per
  // sample (Yamaha) and files without a count restate it from the payload.
  let mut sample_count = if fact >= 0L { fact } else { 0L }
  let header_bit_rate = byte_rate.to_int64() * 8L
  if header_bit_rate > 0L &&
    sample_count > 0L &&
    channels > 1 &&
    sample_count % channels.to_int64() == 0L {
    let ratio = 8.0 *
      data_size.to_double() *
      channels.to_double() *
      rate.to_double() /
      sample_count.to_double() /
      header_bit_rate.to_double()
    let d = ratio - 1.0
    if d < 0.3 && d > -0.3 {
      sample_count = sample_count / channels.to_int64()
    }
  }
  if sample_count > 0L &&
    data_size.to_int64() * 8L / sample_count / channels.to_int64() >
    (bits + 1).to_int64() {
    sample_count = 0L
  }
  let exact_bits = if codec is "adpcm_yamaha" { 4 } else { 0 }
  if (sample_count == 0L || exact_bits > 0) && data_fits {
    sample_count = data_size.to_int64() * 8L / (channels.to_int64() * 4L)
  }
  // `compute_bitrate`: MS and IMA WAV restate the bit rate from the block
  // duration when the header's average disagrees past rounding
  let mut bit_rate = header_bit_rate
  if codec is "adpcm_ms" || codec is "adpcm_ima_wav" {
    let frame = probe_adpcm_wav_packet_duration(
      codec, block_align, block_align, channels, bits,
    )
    if frame > 0L {
      let expected = 8L * rate.to_int64() * block_align.to_int64() / frame
      if expected > 0L && bit_rate / 8L != expected / 8L {
        bit_rate = expected
      }
    }
  }
  Some({
    codec,
    sample_rate: rate,
    channels,
    block_align,
    bits,
    byte_rate,
    bit_rate,
    extradata_size,
    data_at,
    data_size,
    sample_count,
  })
}

///|
/// The sample count `get_audio_frame_duration` gives one packet of
/// `packet_size` bytes, 0 when it gives none (ADPCM SWF, `0`). Packet
/// duration is this in the stream's 1/sample_rate time base.
pub fn probe_adpcm_wav_packet_duration(
  codec : String,
  packet_size : Int32,
  block_align : Int32,
  channels : Int32,
  bits : Int32,
) -> Int64 {
  if packet_size <= 0 || channels <= 0 {
    return 0L
  }
  match codec {
    // `av_get_exact_bits_per_sample` is 4: the early 4-bit formula applies
    "adpcm_yamaha" => packet_size.to_int64() * 8L / (4L * channels.to_int64())
    "adpcm_ms" => {
      if block_align <= 0 {
        return 0L
      }
      let blocks = packet_size / block_align
      let per = 2 + (block_align - 7 * channels) * 2 / channels
      let tmp = blocks.to_int64() * per.to_int64()
      if tmp > 0L {
        tmp
      } else {
        0L
      }
    }
    "adpcm_ima_wav" => {
      if block_align <= 0 {
        return 0L
      }
      let (bsize, bsamples) = adpcm_ima_block_layout(bits)
      if bsize <= 0 {
        return 0L
      }
      let blocks = packet_size / block_align
      let per = 1 + (block_align - 4 * channels) / (bsize * channels) * bsamples
      let tmp = blocks.to_int64() * per.to_int64()
      if tmp > 0L {
        tmp
      } else {
        0L
      }
    }
    // ADCPM SWF has no entry in `get_audio_frame_duration`
    _ => 0L
  }
}

///|
/// The IMA ADPCM block layout of a bit width (`ff_adpcm_ima_block_sizes` /
/// `ff_adpcm_ima_block_samples`): (bytes per channel group, samples per
/// group).
fn adpcm_ima_block_layout(bits : Int32) -> (Int32, Int32) {
  match bits {
    2 => (4, 16)
    3 => (12, 32)
    4 => (4, 8)
    5 => (20, 32)
    _ => (0, 0)
  }
}

///|
/// One decoder call on the bytes at `offset` (`remaining` left in the
/// packet): (bytes consumed, samples the frame states). A decoder call that
/// would fail returns 0 samples.
pub fn probe_adpcm_wav_frame(
  codec : String,
  bytes : Bytes,
  offset : Int32,
  remaining : Int32,
  block_align : Int32,
  channels : Int32,
  bits : Int32,
) -> (Int32, Int32) {
  if remaining <= 0 || channels <= 0 {
    return (0, 0)
  }
  match codec {
    "adpcm_yamaha" => {
      // `get_nb_samples`: buf_size * 2 / ch over the whole packet
      let nb = remaining * 2 / channels
      if nb > 0 {
        (remaining, nb)
      } else {
        (remaining, 0)
      }
    }
    "adpcm_swf" => {
      // `get_nb_samples`: the block header's 2-bit nbits field (the top two
      // bits of the first byte), 22 header bits per channel and 4095
      // samples per coded channel
      let buf_bits = remaining * 8 - 2
      let first = if offset >= 0 && offset < bytes.length() {
        bytes[offset].to_int()
      } else {
        0
      }
      let nbits = (first >> 6) + 2
      let block_hdr_size = 22 * channels
      let block_size = block_hdr_size + nbits * channels * 4095
      let nblocks = if block_size > 0 { buf_bits / block_size } else { 0 }
      let bits_left = buf_bits - nblocks * block_size
      let mut nb = nblocks * 4096
      if bits_left >= block_hdr_size {
        nb = nb + 1 + (bits_left - block_hdr_size) / (nbits * channels)
      }
      (remaining, if nb > 0 { nb } else { 0 })
    }
    "adpcm_ms" => {
      let buf_size = if block_align > 0 && remaining > block_align {
        block_align
      } else {
        remaining
      }
      let nb = (buf_size - 6 * channels) * 2 / channels
      (buf_size, if nb > 0 { nb } else { 0 })
    }
    "adpcm_ima_wav" => {
      let buf_size = if block_align > 0 && remaining > block_align {
        block_align
      } else {
        remaining
      }
      let (bsize, bsamples) = adpcm_ima_block_layout(bits)
      if bsize <= 0 || buf_size < 4 * channels {
        return (buf_size, 0)
      }
      let nb = 1 + (buf_size - 4 * channels) / (bsize * channels) * bsamples
      let consumed = 4 * channels + (nb - 1) / bsamples * (bsize * channels)
      let used = if consumed < buf_size { consumed } else { buf_size }
      (used, nb)
    }
    _ => (0, 0)
  }
}
