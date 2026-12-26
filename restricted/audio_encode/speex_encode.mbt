// Ported from libspeex 1.2.1: speex.c, modes.c, speex_header.c (floating-point build).
//
// Copyright 2002-2008  Xiph.org Foundation
// Copyright 2002-2008  Jean-Marc Valin
// Copyright 2005-2007  Analog Devices Inc.
// Copyright 2005-2008  Commonwealth Scientific and Industrial Research Organisation (CSIRO)
// Copyright 1993, 2002, 2006 David Rowe
// Copyright 2003       EpicGames
// Copyright 1992-1994  Jutta Degener, Carsten Bormann
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions
// are met:
//
// - Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//
// - Redistributions in binary form must reproduce the above copyright
// notice, this list of conditions and the following disclaimer in the
// documentation and/or other materials provided with the distribution.
//
// - Neither the name of the Xiph.org Foundation nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// ``AS IS'' AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED.  IN NO EVENT SHALL THE FOUNDATION OR
// CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// Top-level Speex 1.2.1 encoder API: `speex_encoder_init` / `speex_encode_int`
// / `speex_encode_stereo_int` / `speex_header_to_packet` (float build, CBR).
// Ported from libspeex 1.2.1 (BSD-3-Clause, see NOTICE / third_party/speex).

///|
/// A Speex encoder for one mono or stereo stream. The sample rate selects the
/// mode: 8000 Hz narrowband, 16000 Hz wideband or 32000 Hz ultra-wideband.
pub struct SpeexEncoder {
  priv state : SpeexEncState
  priv rate : Int32
  priv channels : Int32
  priv mode : Int32
  priv frame : Int32
  priv lookahead : Int32
}

///|
/// `speex_encoder_init` followed by the control calls `speexenc` makes:
/// `SPEEX_SET_COMPLEXITY`, `SPEEX_SET_SAMPLING_RATE` and `SPEEX_SET_QUALITY`.
/// `quality` is the 0-10 Speex quality (default 8); only CBR is implemented.
pub fn speex_encoder_new(
  rate : Int32,
  channels : Int32,
  quality~ : Int32 = 8,
  complexity~ : Int32 = 3,
) -> Result[SpeexEncoder, String] {
  let mode = match rate {
    8000 => 0
    16000 => 1
    32000 => 2
    _ => return Err("speex_enc: sample rate must be 8000, 16000 or 32000 Hz")
  }
  if channels != 1 && channels != 2 {
    return Err("speex_enc: only 1 or 2 channels are supported")
  }
  if quality < 0 || quality > 10 {
    return Err("speex_enc: quality must be between 0 and 10")
  }
  let state = if mode == 0 { speex_enc_new_nb() } else { speex_enc_new_sb(mode) }
  speex_enc_set_complexity(state, complexity)
  speex_enc_set_sampling_rate(state, rate)
  speex_enc_set_quality(state, quality)
  let frame = if mode == 0 {
    160
  } else if mode == 1 {
    320
  } else {
    640
  }
  let lookahead = if mode == 0 {
    40
  } else if mode == 1 {
    143
  } else {
    349
  }
  Ok({ state, rate, channels, mode, frame, lookahead })
}

///|
/// Sample rate in Hz.
pub fn SpeexEncoder::sample_rate(self : SpeexEncoder) -> Int32 {
  self.rate
}

///|
/// Channel count (1 or 2).
pub fn SpeexEncoder::channels(self : SpeexEncoder) -> Int32 {
  self.channels
}

///|
/// Speex mode id: 0 narrowband, 1 wideband, 2 ultra-wideband.
pub fn SpeexEncoder::mode_id(self : SpeexEncoder) -> Int32 {
  self.mode
}

///|
/// Full-band samples per frame (per channel): 160, 320 or 640.
pub fn SpeexEncoder::frame_size(self : SpeexEncoder) -> Int32 {
  self.frame
}

///|
/// Encoder lookahead in samples: 40, 143 or 349.
pub fn SpeexEncoder::lookahead(self : SpeexEncoder) -> Int32 {
  self.lookahead
}

///|
/// Encode one frame to a packet. `input` holds `frame_size() * channels()`
/// interleaved samples in 16-bit PCM scale (libspeex's float build takes the
/// integer sample values as floats, as `speex_encode_int` does).
///
/// Like `speex_encode_stereo_int` + `speex_encode_int` in C, `input` is
/// overwritten in place: the high-pass filter runs on it, and for stereo the
/// truncated mid signal replaces its first `frame_size()` slots. Refill the
/// whole frame before the next call.
pub fn SpeexEncoder::encode_frame(
  self : SpeexEncoder,
  input : FixedArray[Float],
) -> Bytes raise {
  guard input.length() == self.frame * self.channels else {
    fail("speex_enc: input must supply one frame of interleaved samples")
  }
  let bits = SpeexEncBits::new()
  if self.channels == 2 {
    speex_enc_pack_stereo(input, self.frame, bits)
  }
  if self.mode == 0 {
    let _ = speex_enc_nb_encode(self.state, input, 0, bits)
  } else {
    let _ = speex_enc_sb_encode(self.state, input, 0, bits)
  }
  bits.to_bytes()
}

///|
/// The 80-byte Speex header packet (`speex_header_to_packet`) for this
/// encoder: stream rate, mode (0/1/2), bitstream version 4, channel count,
/// bitrate -1, full-band frame size, VBR flag, frames per packet and
/// `extra_headers` 0.
pub fn SpeexEncoder::header_packet(
  self : SpeexEncoder,
  frames_per_packet~ : Int32 = 1,
  vbr~ : Bool = false,
  bitrate~ : Int32 = -1,
) -> Bytes {
  let out : Array[Byte] = [
    b'S', b'p', b'e', b'e', b'x', b' ', b' ', b' ', b'1', b'.', b'2', b'.', b'1',
  ]
  for _ in 13..<28 {
    out.push(b'\x00')
  }
  speex_enc_push_le32(out, 1) // speex_version_id
  speex_enc_push_le32(out, 80) // header_size
  speex_enc_push_le32(out, self.rate)
  speex_enc_push_le32(out, self.mode)
  speex_enc_push_le32(out, 4) // mode_bitstream_version
  speex_enc_push_le32(out, self.channels)
  speex_enc_push_le32(out, bitrate)
  speex_enc_push_le32(out, self.frame)
  speex_enc_push_le32(out, if vbr { 1 } else { 0 })
  speex_enc_push_le32(out, frames_per_packet)
  speex_enc_push_le32(out, 0) // extra_headers
  speex_enc_push_le32(out, 0) // reserved1
  speex_enc_push_le32(out, 0) // reserved2
  Bytes::from_array(out)
}

///|
/// Little-endian 32-bit push helper for the header packet.
fn speex_enc_push_le32(out : Array[Byte], v : Int32) -> Unit {
  let u = v.reinterpret_as_uint()
  for i in 0..<4 {
    out.push(((u >> (8 * i)) & 0xFFU).to_byte())
  }
}

///|
/// Quantized stereo energy ratio bounds (`e_ratio_quant_bounds`, stereo.c).
let speex_enc_stereo_e_ratio_bounds : FixedArray[Float] = [
  0.2825, 0.356, 0.4485,
]

///|
/// `speex_encode_stereo_int` (float build): pack the in-band stereo request
/// and collapse the interleaved stereo frame to its mono mid signal, written
/// into `input[0..frame)` like C does on its `spx_int16_t` buffer (the second
/// half of the buffer is left untouched). The mid is truncated toward zero
/// before it is encoded and accumulated into `e_tot`.
fn speex_enc_pack_stereo(
  input : FixedArray[Float],
  frame : Int32,
  bits : SpeexEncBits,
) -> Unit {
  let mut e_left : Float = 0.0
  let mut e_right : Float = 0.0
  let mut e_tot : Float = 0.0
  bits.pack(14, 5) // SPEEX_INBAND_STEREO marker
  bits.pack(9, 4)
  for i in 0..<frame {
    let l = input[2 * i]
    let r = input[2 * i + 1]
    e_left += l * l
    e_right += r * r
    let sum : Float = l + r
    let mid = speex_enc_trunc_i16(0.5 * sum.to_double())
    let m = Float::from_int(mid)
    input[i] = m
    e_tot += m * m
  }
  let mut sign = 1
  let mut largest = e_right
  let mut smallest = e_left
  if e_left > e_right {
    sign = 0
    largest = e_left
    smallest = e_right
  }
  bits.pack(sign, 1)
  let balance : Double = 4.0 *
    @math.ln((largest.to_double() + 1.0) / (smallest.to_double() + 1.0))
  let balance_raw = @math.floor(0.5 + balance.abs()).to_int()
  let balance_id = if balance_raw > 30 { 31 } else { balance_raw }
  bits.pack(balance_id, 5)
  let e_ratio : Float = Float::from_double(
    e_tot.to_double() / (1.0 + e_left.to_double() + e_right.to_double()),
  )
  let q = speex_enc_scal_quant(
    e_ratio, speex_enc_stereo_e_ratio_bounds, 0, 4,
  )
  bits.pack(q, 2)
}

///|
/// Truncate a double toward zero to an int16 value (C float-to-`spx_int16_t`).
fn speex_enc_trunc_i16(v : Double) -> Int32 {
  let floored = @math.floor(v)
  let truncated = if v < 0.0 && floored != v { floored + 1.0 } else { floored }
  truncated.to_int().clamp(min=-32768, max=32767)
}