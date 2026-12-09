// AC-3 / E-AC-3 MP4 and fMP4 writing, moved from libavformat (mp4_mux.mbt and
// fmp4_mux.mbt) on 2026-12-09. Behavior follows the `dac3`/`dec3` and `ac-3`/
// `ec-3` sample entry construction of FFmpeg 9.0.3 `libavformat/mov.c` and
// `movenc.c`; the frame header parser is shared with the decoder.
// Copyright (c) 2001 Fabrice Bellard, (c) 2003 Thomas Raivio,
// (c) 2004 Gildas Bazin, and (c) 2009 Baptiste Coudurier.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
// Distributed WITHOUT ANY WARRANTY.

///|
using @ac3_shared {
  type Ac3Header,
}

///|
/// `ff_ac3_bitrate_tab` in kbit/s, for the `dac3` bit_rate_code.
let mp4_ac3_bitrates : FixedArray[Int32] = [
  32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384, 448, 512, 576,
  640,
]

///|
fn mp4_bits_push(bits : Array[Int32], value : Int32, count : Int32) -> Unit {
  for i = 0; i < count; i = i + 1 {
    bits.push((value >> (count - 1 - i)) & 1)
  }
}

///|
fn mp4_bits_to_bytes(bits : Array[Int32]) -> Array[Byte] {
  let out : Array[Byte] = []
  let mut acc = 0
  let mut n = 0
  for bit in bits {
    acc = (acc << 1) | bit
    n = n + 1
    if n == 8 {
      out.push(acc.to_byte())
      acc = 0
      n = 0
    }
  }
  if n > 0 {
    out.push((acc << (8 - n)).to_byte())
  }
  out
}

///|
/// `dac3` (AC3SpecificBox) from the parsed frame header. */
fn mp4_dac3(hdr : Ac3Header) -> Array[Byte] {
  let mut bit_rate_code = 0
  for i = 0; i < mp4_ac3_bitrates.length(); i = i + 1 {
    if mp4_ac3_bitrates[i] * 1000 == hdr.bit_rate {
      bit_rate_code = i
    }
  }
  let bits : Array[Int32] = []
  mp4_bits_push(bits, hdr.sr_code, 2)
  mp4_bits_push(bits, hdr.bitstream_id, 5)
  mp4_bits_push(bits, hdr.bitstream_mode, 3)
  mp4_bits_push(bits, hdr.channel_mode, 3)
  mp4_bits_push(bits, if hdr.lfe_on { 1 } else { 0 }, 1)
  mp4_bits_push(bits, bit_rate_code, 5)
  mp4_bits_push(bits, 0, 5)
  mp4_box("dac3", mp4_bits_to_bytes(bits))
}

///|
/// `dec3` (EC3SpecificBox) for one independent substream, no dependent
/// substreams and no type-A extension.
fn mp4_dec3(hdr : Ac3Header) -> Array[Byte] {
  let bits : Array[Int32] = []
  mp4_bits_push(bits, hdr.bit_rate / 1000, 13)
  mp4_bits_push(bits, 0, 3) // num_ind_sub - 1
  mp4_bits_push(bits, hdr.sr_code, 2)
  mp4_bits_push(bits, hdr.bitstream_id, 5)
  mp4_bits_push(bits, 0, 1) // reserved
  mp4_bits_push(bits, 0, 1) // asvc
  mp4_bits_push(bits, hdr.bitstream_mode, 3)
  mp4_bits_push(bits, hdr.channel_mode, 3)
  mp4_bits_push(bits, if hdr.lfe_on { 1 } else { 0 }, 1)
  mp4_bits_push(bits, 0, 3) // reserved
  mp4_bits_push(bits, 0, 4) // num_dep_sub
  mp4_bits_push(bits, 0, 1) // reserved
  mp4_box("dec3", mp4_bits_to_bytes(bits))
}

///|
/// `AudioSampleEntry` with an AC-3/E-AC-3 specific child box. */
fn mp4_ac3_audio_sample_entry(
  fourcc : String,
  sample_rate : Int32,
  channels : Int32,
  child : Array[Byte],
) -> Array[Byte] {
  let body : Array[Byte] = []
  for i = 0; i < 6; i = i + 1 {
    body.push(b'\x00')
  }
  mp4_u16(body, 1) // data_reference_index
  mp4_u16(body, 0) // version
  mp4_u16(body, 0) // revision
  mp4_u32(body, 0U) // vendor
  mp4_u16(body, channels)
  mp4_u16(body, 16) // sample size
  mp4_u16(body, 0) // compression id
  mp4_u16(body, 0) // packet size
  mp4_u32(body, (sample_rate << 16).reinterpret_as_uint())
  body.append(child)
  mp4_box(fourcc, body)
}

///|
/// `ac-3` sample entry with a `dac3` child. */
pub fn mp4_ac3_entry(hdr : Ac3Header) -> Array[Byte] {
  mp4_ac3_audio_sample_entry("ac-3", hdr.sample_rate, hdr.channels, mp4_dac3(hdr))
}

///|
/// `ec-3` sample entry with a `dec3` child. */
pub fn mp4_eac3_entry(hdr : Ac3Header) -> Array[Byte] {
  mp4_ac3_audio_sample_entry(
    "ec-3",
    hdr.sample_rate,
    hdr.channels,
    mp4_dec3(hdr),
  )
}

///|
/// Initialization segment for an AC-3 track (`ac-3`/`dac3`).  `first_frame`
/// supplies the sample rate, channel count and `dac3` fields; media samples
/// are whole AC-3 frames with 1536-sample durations. `priming` is stored as an
/// `elst` media time for fragmented input.
pub fn fmp4_ac3_init_segment(
  first_frame : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  priming~ : Int32 = 0,
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  let hdr = match @ac3_shared.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id > 10 || track_id <= 0 || priming < 0 {
    return Err("EINVAL: invalid AC-3 fMP4 stream parameters")
  }
  @patented_format_encode.fmp4_init_segment(
    track_id,
    hdr.sample_rate,
    "soun",
    mp4_ac3_entry(hdr),
    0,
    0,
    mp4_language_code(language),
    priming~,
    cenc_kid~,
  )
}

///|
/// Initialization segment for an E-AC-3 track (`ec-3`/`dec3`).  Media
/// samples are independent E-AC-3 frames (one substream). `priming` is stored
/// as an `elst` media time for fragmented input.
pub fn fmp4_eac3_init_segment(
  first_frame : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  priming~ : Int32 = 0,
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  let hdr = match @ac3_shared.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id <= 10 ||
    hdr.frame_type == 1 ||
    track_id <= 0 ||
    priming < 0 {
    return Err("EINVAL: invalid E-AC-3 fMP4 stream parameters")
  }
  @patented_format_encode.fmp4_init_segment(
    track_id,
    hdr.sample_rate,
    "soun",
    mp4_eac3_entry(hdr),
    0,
    0,
    mp4_language_code(language),
    priming~,
    cenc_kid~,
  )
}
