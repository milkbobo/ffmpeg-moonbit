///|
/// Container conversion facade for Wave64 (SonyPictures Sony W64), AIFF/AIFC
/// and Sun/NeXT AU. All functions take and return `Bytes` and propagate
/// errors with `raise`.
///
/// Supported conversions:
/// - `w64_to_wav`  : pcm_u8/s16le/s24le/s32le, pcm_alaw/mulaw (to s16),
///   pcm_f32le and pcm_f64le (32-/64-bit IEEE float WAV). `pcm_s64le` is
///   unsupported.
/// - `wav_to_w64`  : integer PCM 8/16/24/32-bit or IEEE float32/float64 WAV,
///   up to 64 channels (WAVE_FORMAT_EXTENSIBLE for >2 channels and 64-bit
///   float).
/// - `aiff_to_wav` : pcm_s8, pcm_s16be, pcm_s24be, pcm_s32be, pcm_s16le
///   (AIFC `sowt`), pcm_u8 (`raw `), pcm_alaw/mulaw, pcm_f32be / pcm_f64be
///   (float32 / float64 WAV), AIFC MACE3/MACE6 (MAC3/MAC6), IMA4 (`ima4`),
///   SDX2/CBD2 DPCM, ADP4 (Westwood IMA), GSM, G.722 and G.726LE decode to
///   16-bit WAV where applicable. `wav_to_aiff` encodes integer PCM AIFF and
///   float32/float64 AIFC (`fl32`/`fl64`).
/// - `wav_to_aiff` : integer PCM 8/16/24/32-bit.
/// - `au_to_wav`   : tags 1/2/3/4/5/6/7/23/24/25/26/27/0x37323632
///   (mulaw/s8/s16be/s24be/s32be/f32be/f64be/G.726LE/G.722/G.726LE/alaw).
/// - `wav_to_au`   : integer PCM 8/16/24/32-bit and IEEE float32/float64.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn acw_le_int(data : BytesView, off : Int32, width : Int32) -> Int32 {
  let mut v = 0
  for i in 0..<width {
    v = v | (data[off + i].to_int() << (8 * i))
  }
  let shift = 32 - width * 8
  (v << shift) >> shift
}

///|
fn acw_be_int(data : BytesView, off : Int32, width : Int32) -> Int32 {
  let mut v = 0
  for i in 0..<width {
    v = (v << 8) | data[off + i].to_int()
  }
  let shift = 32 - width * 8
  (v << shift) >> shift
}

///|
/// Little-endian 32-bit group as raw bits (sign carried through `Int32`).
fn acw_le_u32(data : BytesView, off : Int32) -> Int32 {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
/// Big-endian 32-bit group as raw bits (sign carried through `Int32`).
fn acw_be_u32(data : BytesView, off : Int32) -> Int32 {
  (data[off].to_int() << 24) |
  (data[off + 1].to_int() << 16) |
  (data[off + 2].to_int() << 8) |
  data[off + 3].to_int()
}

///|
/// Copy a positioned slice of `data` into an owned `Bytes`, clamped to the
/// file length.
fn acw_slice(data : Bytes, pos : Int64, size : Int32) -> Bytes {
  let start = pos.to_int().max(0)
  guard start <= data.length() else { return Bytes::from_array([]) }
  let end = (start + size).min(data.length())
  data[start:end].to_owned()
}

///|
/// Decode interleaved integer PCM (any endianness, G.711 included) into
/// signed `Int32` samples. Returns the samples and the matching WAV bit width.
fn acw_decode_int_samples(
  payload : Bytes,
  codec : String,
) -> (Array[Int32], Int32) raise {
  let samples : Array[Int32] = []
  let bits = match codec {
    "pcm_u8" => {
      for b in payload {
        samples.push(b.to_int() - 128)
      }
      8
    }
    "pcm_s8" => {
      for b in payload {
        samples.push((b.to_int() << 24) >> 24)
      }
      8
    }
    "pcm_s16le" => {
      for i in 0..<(payload.length() / 2) {
        samples.push(acw_le_int(payload, i * 2, 2))
      }
      16
    }
    "pcm_s24le" => {
      for i in 0..<(payload.length() / 3) {
        samples.push(acw_le_int(payload, i * 3, 3))
      }
      24
    }
    "pcm_s32le" => {
      for i in 0..<(payload.length() / 4) {
        samples.push(acw_le_int(payload, i * 4, 4))
      }
      32
    }
    "pcm_s16be" => {
      for i in 0..<(payload.length() / 2) {
        samples.push(acw_be_int(payload, i * 2, 2))
      }
      16
    }
    "pcm_s24be" => {
      for i in 0..<(payload.length() / 3) {
        samples.push(acw_be_int(payload, i * 3, 3))
      }
      24
    }
    "pcm_u16be" => {
      for i in 0..<(payload.length() / 2) {
        let u = (payload[i * 2].to_int() << 8) | payload[i * 2 + 1].to_int()
        samples.push(u - 32768)
      }
      16
    }
    "pcm_u16le" => {
      for i in 0..<(payload.length() / 2) {
        let u = payload[i * 2].to_int() | (payload[i * 2 + 1].to_int() << 8)
        samples.push(u - 32768)
      }
      16
    }
    "pcm_s32be" => {
      for i in 0..<(payload.length() / 4) {
        samples.push(acw_be_int(payload, i * 4, 4))
      }
      32
    }
    "pcm_alaw" => {
      for s in @audio_decode.pcm_alaw_decode(payload) {
        samples.push(s)
      }
      16
    }
    "pcm_mulaw" => {
      for s in @audio_decode.pcm_mulaw_decode(payload) {
        samples.push(s)
      }
      16
    }
    _ => fail("audio_containers: unsupported integer codec \{codec}")
  }
  (samples, bits)
}

///|
/// Pack signed `Int32` samples into the little-endian PCM payload used by
/// RIFF/WAVE (8-bit output is offset to the unsigned range).
fn acw_encode_samples_le(samples : Array[Int32], bits : Int32) -> Bytes {
  let bytes = bits / 8
  let out : Array[Byte] = []
  for sample in samples {
    let v = if bits == 8 {
      (sample + 128).reinterpret_as_uint()
    } else {
      sample.reinterpret_as_uint()
    }
    for i in 0..<bytes {
      out.push(((v >> (8 * i)) & 0xFFU).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
/// Build an integer PCM WAV from signed samples.
fn acw_wav_from_samples(
  samples : Array[Int32],
  bits : Int32,
  rate : Int32,
  channels : Int32,
) -> Bytes raise {
  let payload = acw_encode_samples_le(samples, bits)
  require(
    @wav_encoder.pcm_wav_write({
      channels,
      sample_rate: rate,
      bits_per_sample: bits,
      samples: payload[:],
    }),
  )
}

///|
/// Build an IEEE-float WAV (32-bit) from raw float bits in `payload`.
/// `big` selects the input byte order.
fn acw_float_wav_from_bits(
  payload : Bytes,
  big : Bool,
  rate : Int32,
  channels : Int32,
) -> Bytes raise {
  let floats : Array[Float] = []
  let count = payload.length() / 4
  for i in 0..<count {
    let bits = if big {
      acw_be_u32(payload, i * 4)
    } else {
      acw_le_u32(payload, i * 4)
    }
    floats.push(Float::reinterpret_from_int(bits))
  }
  let mux = require(
    @format_encode.wav_muxer_new(rate, channels, 32, float=true),
  )
  mux.write_float_samples(floats[:])
  mux.finish()
}

///|
/// Build a 64-bit IEEE-float WAV from raw float64 bits in `payload`.
/// `big` selects the input byte order; the WAV is WAVE_FORMAT_EXTENSIBLE
/// (format tag 3, 64-bit samples) with little-endian data.
fn acw_float64_wav_from_bits(
  payload : Bytes,
  big : Bool,
  rate : Int32,
  channels : Int32,
) -> Bytes raise {
  let count = payload.length() / 8
  let swapped : Array[Byte] = []
  for i in 0..<count {
    let base = i * 8
    if big {
      for j in 0..<8 {
        swapped.push(payload[base + 7 - j])
      }
    } else {
      for j in 0..<8 {
        swapped.push(payload[base + j])
      }
    }
  }
  let mask : UInt32 = if channels == 1 {
    0x4U
  } else if channels == 2 {
    0x3U
  } else {
    0U
  }
  let mux = require(
    @format_encode.wav_muxer_new(
      rate,
      channels,
      64,
      channel_mask=mask,
      float=true,
    ),
  )
  mux.data.append(swapped[:])
  mux.finish()
}

///|
/// Concatenate the packet payload of a positioned track.
fn acw_collect(
  data : Bytes,
  packets : Array[(Int64, Int32)],
) -> Bytes {
  let out : Array[Byte] = []
  for packet in packets {
    out.append(acw_slice(data, packet.0, packet.1).to_array()[:])
  }
  Bytes::from_array(out)
}

///|
/// Trim a decoded payload down to `sample_count` frames of `align` bytes.
fn acw_trim(payload : Bytes, align : Int32, sample_count : Int64) -> Bytes {
  if align <= 0 {
    return payload
  }
  let frames = (payload.length() / align).min(sample_count.to_int()).max(0)
  payload[0:frames * align].to_owned()
}

///|
/// Convert a Wave64 file (integer PCM, G.711 or 32/64-bit IEEE float) to WAV.
pub fn w64_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.w64_pcm_open(data))
  let packets : Array[(Int64, Int32)] = []
  for frame in track.frames {
    packets.push((frame.pos, frame.size))
  }
  let payload = acw_collect(data, packets)
  match track.codec {
    "pcm_u8" | "pcm_s16le" | "pcm_s24le" | "pcm_s32le" => {
      let (samples, bits) = acw_decode_int_samples(payload, track.codec)
      acw_wav_from_samples(samples, bits, track.sample_rate, track.channels)
    }
    "pcm_alaw" | "pcm_mulaw" => {
      let (samples, bits) = acw_decode_int_samples(payload, track.codec)
      acw_wav_from_samples(samples, bits, track.sample_rate, track.channels)
    }
    "pcm_f32le" =>
      acw_float_wav_from_bits(payload, false, track.sample_rate, track.channels)
    "pcm_f64le" =>
      acw_float64_wav_from_bits(
        payload,
        false,
        track.sample_rate,
        track.channels,
      )
    "pcm_s64le" =>
      fail("w64_to_wav: pcm_s64le is unsupported; use 32-bit integer input")
    codec => fail("w64_to_wav: unsupported codec \{codec}")
  }
}

///|
/// Read an integer PCM WAV into interleaved signed samples.
fn acw_wav_to_int_samples(wave : @shared.PcmWave) -> Array[Int32] raise {
  let data = wave.samples
  let samples : Array[Int32] = []
  match wave.bits_per_sample {
    8 => {
      for i in 0..<data.length() {
        samples.push(data[i].to_int() - 128)
      }
    }
    16 =>
      for i in 0..<(data.length() / 2) {
        samples.push(acw_le_int(data, i * 2, 2))
      }
    24 =>
      for i in 0..<(data.length() / 3) {
        samples.push(acw_le_int(data, i * 3, 3))
      }
    32 =>
      for i in 0..<(data.length() / 4) {
        samples.push(acw_le_int(data, i * 4, 4))
      }
    bits => fail("audio_containers: unsupported WAV bit width \{bits}")
  }
  samples
}

///|
/// Read an IEEE-float WAV (format tag 3, 32/64-bit) into
/// `(sample_rate, channels, bits, data_payload)`. Returns `None` for
/// non-float WAVs so integer PCM still goes through `pcm_wav_read`.
fn acw_wav_float_read(data : Bytes) -> (Int32, Int32, Int32, Bytes)? {
  if data.length() < 12 ||
    data[0:4] != b"RIFF" ||
    data[8:12] != b"WAVE" {
    return None
  }
  let mut pos = 12
  let mut tag = 0
  let mut subformat = 0
  let mut channels = 0
  let mut rate = 0
  let mut bits = 0
  let mut payload : Bytes? = None
  let mut valid = true
  while pos + 8 <= data.length() {
    let id = data[pos:pos + 4]
    let size = acw_le_u32(data, pos + 4)
    if size < 0 || pos + 8 + size > data.length() {
      valid = false
      break
    }
    if id == b"fmt " && size >= 16 {
      tag = data[pos + 8].to_int() | (data[pos + 9].to_int() << 8)
      channels = data[pos + 10].to_int() | (data[pos + 11].to_int() << 8)
      rate = acw_le_u32(data, pos + 12)
      bits = data[pos + 22].to_int() | (data[pos + 23].to_int() << 8)
      subformat = if tag == 0xFFFE && size >= 40 {
        data[pos + 32].to_int() | (data[pos + 33].to_int() << 8)
      } else {
        tag
      }
    } else if id == b"data" {
      payload = Some(data[pos + 8:pos + 8 + size].to_owned())
    }
    pos += 8 + size + (size & 1)
  }
  if !valid || subformat != 3 || channels <= 0 || rate <= 0 {
    return None
  }
  if bits != 32 && bits != 64 {
    return None
  }
  match payload {
    Some(p) =>
      if p.length() % (channels * (bits / 8)) == 0 && p.length() > 0 {
        Some((rate, channels, bits, p))
      } else {
        None
      }
    None => None
  }
}

///|
/// Convert an integer PCM or IEEE float32/float64 WAV to a Wave64 file.
/// Wave64 layouts above two channels and 64-bit float use
/// WAVE_FORMAT_EXTENSIBLE inside the fmt chunk.
pub fn wav_to_w64(data : Bytes) -> Bytes raise {
  match acw_wav_float_read(data) {
    Some((rate, channels, bits, payload)) => {
      let mux = require(
        @format_encode.w64_muxer_new(rate, channels, bits, float=true),
      )
      mux.write_raw_bytes(payload[:])
      return mux.finish()
    }
    None => ()
  }
  let wave = require(@wav.pcm_wav_read(data))
  let samples = acw_wav_to_int_samples(wave)
  let mux = require(
    @format_encode.w64_muxer_new(
      wave.sample_rate,
      wave.channels,
      wave.bits_per_sample,
    ),
  )
  mux.write_samples(samples[:])
  mux.finish()
}

///|
/// Convert an AIFF/AIFC file to WAV. Integer PCM (including AIFC `sowt`
/// little-endian and G.711) becomes integer WAV; `fl32`/`fl64` become 32-bit
/// or 64-bit IEEE float WAV. All other AIFC codecs are rejected as unsupported.
pub fn aiff_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_aiff_open(data))
  let codec = demux.format.codec
  if codec == "pcm_f64be" {
    let packets : Array[(Int64, Int32)] = []
    for packet in demux.packets {
      packets.push((packet.pos, packet.size))
    }
    let payload = acw_collect(data, packets)
    let payload = acw_trim(payload, demux.format.block_align, demux.sample_count)
    return acw_float64_wav_from_bits(
      payload,
      true,
      demux.format.sample_rate,
      demux.format.channels,
    )
  }
  if codec == "pcm_f32be" {
    let packets : Array[(Int64, Int32)] = []
    for packet in demux.packets {
      packets.push((packet.pos, packet.size))
    }
    let payload = acw_collect(data, packets)
    let payload = acw_trim(payload, demux.format.block_align, demux.sample_count)
    return acw_float_wav_from_bits(
      payload,
      true,
      demux.format.sample_rate,
      demux.format.channels,
    )
  }
  if codec == "adpcm_ima_qt" {
    let decoder = require(
      @audio_decode.adpcm_ima_qt_decoder_new(demux.format.channels),
    )
    let samples : Array[Int32] = []
    for packet in demux.packets {
      let payload = acw_collect(data, [(packet.pos, packet.size)])
      samples.append(require(decoder.decode_block(payload)))
    }
    let want = (demux.sample_count * demux.format.channels.to_int64()).to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("aiff_to_wav: IMA4 stream has no samples")
    }
    return acw_wav_from_samples(
      trimmed,
      16,
      demux.format.sample_rate,
      demux.format.channels,
    )
  }
  if codec == "sdx2_dpcm" || codec == "cbd2_dpcm" {
    let decoder = require(
      @audio_decode.aiff_dpcm_decoder_new(codec, demux.format.channels),
    )
    let samples : Array[Int32] = []
    for packet in demux.packets {
      let payload = acw_collect(data, [(packet.pos, packet.size)])
      samples.append(require(decoder.decode_packet(payload)))
    }
    let want = (demux.sample_count * demux.format.channels.to_int64()).to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("aiff_to_wav: AIFC DPCM stream has no samples")
    }
    return acw_wav_from_samples(
      trimmed,
      16,
      demux.format.sample_rate,
      demux.format.channels,
    )
  }
  if codec == "adpcm_ima_ws" {
    let decoder = require(
      @audio_decode.adpcm_decoder_new("adpcm_ima_ws", demux.format.channels),
    )
    let samples : Array[Int32] = []
    for packet in demux.packets {
      let payload = acw_collect(data, [(packet.pos, packet.size)])
      samples.append(require(decoder.decode_block(payload)).samples)
    }
    let want = (demux.sample_count * demux.format.channels.to_int64()).to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("aiff_to_wav: ADP4 stream has no samples")
    }
    return acw_wav_from_samples(
      trimmed,
      16,
      demux.format.sample_rate,
      demux.format.channels,
    )
  }
  if codec == "adpcm_g722" {
    guard demux.format.channels == 1 else {
      fail("aiff_to_wav: AIFC G.722 must be mono")
    }
    let decoder = @audio_decode.g722_decoder_new()
    let samples : Array[Int32] = []
    for packet in demux.packets {
      let payload = acw_collect(data, [(packet.pos, packet.size)])
      samples.append(decoder.decode(payload))
    }
    let want = demux.sample_count.to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("aiff_to_wav: AIFC G.722 stream has no samples")
    }
    return acw_wav_from_samples(trimmed, 16, demux.format.sample_rate, 1)
  }
  if codec == "adpcm_g726le" {
    guard demux.format.channels == 1 else {
      fail("aiff_to_wav: AIFC G.726 must be mono")
    }
    let decoder = require(
      @audio_decode.g726_decoder_new(5, little_endian=true),
    )
    let payload = acw_collect(
      data,
      [for packet in demux.packets => (packet.pos, packet.size)],
    )
    let samples = decoder.decode(payload)
    let want = demux.sample_count.to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("aiff_to_wav: AIFC G.726 stream has no samples")
    }
    return acw_wav_from_samples(trimmed, 16, demux.format.sample_rate, 1)
  }
  if codec == "gsm" {
    guard demux.format.channels == 1 else {
      fail("aiff_to_wav: AIFC GSM must be mono")
    }
    let decoder = @audio_decode.gsm_decoder_new()
    let payload = acw_collect(
      data,
      [for packet in demux.packets => (packet.pos, packet.size)],
    )
    let samples = require(decoder.decode_packet(payload, wav49=false))
    let want = demux.sample_count.to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("aiff_to_wav: AIFC GSM stream has no samples")
    }
    return acw_wav_from_samples(trimmed, 16, demux.format.sample_rate, 1)
  }
  if codec == "mace3" || codec == "mace6" {
    let decoder = require(
      @audio_decode.mace_decoder_new(codec, demux.format.channels),
    )
    let samples : Array[Int32] = []
    for packet in demux.packets {
      let payload = acw_collect(data, [(packet.pos, packet.size)])
      samples.append(require(decoder.decode_packet(payload)))
    }
    let want = (demux.sample_count * demux.format.channels.to_int64()).to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else { fail("aiff_to_wav: MACE stream has no samples") }
    return acw_wav_from_samples(
      trimmed,
      16,
      demux.format.sample_rate,
      demux.format.channels,
    )
  }
  match codec {
    "pcm_u8"
    | "pcm_s8"
    | "pcm_s16be"
    | "pcm_s24be"
    | "pcm_s32be"
    | "pcm_s16le"
    | "pcm_alaw"
    | "pcm_mulaw" => ()
    other =>
      fail("aiff_to_wav: unsupported AIFC codec \{other}; only PCM/G.711/fl32/MACE are supported")
  }
  let packets : Array[(Int64, Int32)] = []
  for packet in demux.packets {
    packets.push((packet.pos, packet.size))
  }
  let payload = acw_collect(data, packets)
  let payload = acw_trim(payload, demux.format.block_align, demux.sample_count)
  let (samples, bits) = acw_decode_int_samples(payload, codec)
  acw_wav_from_samples(
    samples,
    bits,
    demux.format.sample_rate,
    demux.format.channels,
  )
}

///|
/// Convert an integer PCM WAV to an AIFF file (8/16/24/32-bit signed PCM)
/// or an IEEE float32/float64 WAV to AIFF-C `fl32`/`fl64`.
pub fn wav_to_aiff(data : Bytes) -> Bytes raise {
  match acw_wav_float_read(data) {
    Some((rate, channels, bits, payload)) => {
      let width = bits / 8
      let count = payload.length() / width
      let swapped : Array[Byte] = []
      for i in 0..<count {
        let base = i * width
        for j in 0..<width {
          swapped.push(payload[base + width - 1 - j])
        }
      }
      let tag = if bits == 32 { "fl32" } else { "fl64" }
      return @format_encode.aifc_mux_compressed(
        Bytes::from_array(swapped),
        rate,
        channels,
        tag,
        bits,
        channels * width,
      )
    }
    None => ()
  }
  let wave = require(@wav.pcm_wav_read(data))
  let samples = acw_wav_to_int_samples(wave)
  let mux = require(
    @format_encode.aiff_muxer_new(
      wave.sample_rate,
      wave.channels,
      bits=wave.bits_per_sample,
    ),
  )
  mux.write_samples(samples[:])
  mux.finish()
}

///|
/// Convert a Sun/NeXT AU file (integer PCM, G.711, IEEE float32/float64,
/// G.722 and G.726LE) to WAV. Float32/float64 become IEEE-float WAV; G.72x
/// decodes to signed 16-bit WAV.
pub fn au_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_au_open(data))
  let codec = demux.format.codec
  let packets : Array[(Int64, Int32)] = [for packet in demux.packets => (packet.pos, packet.size)]
  let rate = demux.format.sample_rate
  let channels = demux.format.channels
  if codec == "pcm_f32be" {
    let payload = acw_collect(data, packets)
    let payload = acw_trim(payload, demux.format.block_align, demux.sample_count)
    return acw_float_wav_from_bits(payload, true, rate, channels)
  }
  if codec == "pcm_f64be" {
    let payload = acw_collect(data, packets)
    let payload = acw_trim(payload, demux.format.block_align, demux.sample_count)
    return acw_float64_wav_from_bits(payload, true, rate, channels)
  }
  if codec == "adpcm_g722" {
    guard channels == 1 else { fail("au_to_wav: G.722 AU must be mono") }
    let payload = acw_collect(data, packets)
    let decoder = @audio_decode.g722_decoder_new()
    let samples = decoder.decode(payload)
    let want = demux.sample_count.to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("au_to_wav: G.722 stream has no samples")
    }
    return acw_wav_from_samples(trimmed, 16, rate, 1)
  }
  if codec == "adpcm_g726le" {
    guard channels == 1 else { fail("au_to_wav: G.726 AU must be mono") }
    let bits = demux.format.bits
    let decoder = require(@audio_decode.g726_decoder_new(bits, little_endian=true))
    let payload = acw_collect(data, packets)
    let samples = decoder.decode(payload)
    let want = demux.sample_count.to_int()
    let trimmed = if want > 0 && want < samples.length() {
      samples[:want].to_owned()
    } else {
      samples
    }
    guard !trimmed.is_empty() else {
      fail("au_to_wav: G.726 stream has no samples")
    }
    return acw_wav_from_samples(trimmed, 16, rate, 1)
  }
  match codec {
    "pcm_mulaw"
    | "pcm_s8"
    | "pcm_s16be"
    | "pcm_s24be"
    | "pcm_s32be"
    | "pcm_alaw" => ()
    other =>
      fail("au_to_wav: unsupported AU encoding \{other}")
  }
  let payload = acw_collect(data, packets)
  let payload = acw_trim(payload, demux.format.block_align, demux.sample_count)
  let (samples, bits) = acw_decode_int_samples(payload, codec)
  acw_wav_from_samples(samples, bits, rate, channels)
}

///|
/// Convert an integer PCM WAV to a Sun/NeXT AU file (8/16/24/32-bit) or an
/// IEEE float32/float64 WAV to AU tags 6/7.
pub fn wav_to_au(data : Bytes) -> Bytes raise {
  match acw_wav_float_read(data) {
    Some((rate, channels, bits, payload)) => {
      let width = bits / 8
      let count = payload.length() / width
      let swapped : Array[Byte] = []
      for i in 0..<count {
        let base = i * width
        for j in 0..<width {
          swapped.push(payload[base + width - 1 - j])
        }
      }
      let codec = if bits == 32 { "pcm_f32" } else { "pcm_f64" }
      let mux = require(
        @format_encode.au_muxer_new(
          rate, channels, bits=bits, codec=codec,
        ),
      )
      mux.write_raw_bytes(Bytes::from_array(swapped)[:])
      return mux.finish()
    }
    None => ()
  }
  let wave = require(@wav.pcm_wav_read(data))
  let samples = acw_wav_to_int_samples(wave)
  let mux = require(
    @format_encode.au_muxer_new(
      wave.sample_rate,
      wave.channels,
      bits=wave.bits_per_sample,
    ),
  )
  mux.write_samples(samples[:])
  mux.finish()
}

///|
/// Encode an integer PCM WAV as an AIFF-C `ima4` file: each 64-sample block
/// per channel becomes one 34-byte Apple IMA4 packet (low nibble first,
/// padded with silence), and the COMM packet count matches FFmpeg's aiffenc
/// (payload bytes divided by `channels * 34`, sample size 4).
pub fn wav_to_aiff_ima4(data : Bytes) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.channels == 1 || wave.channels == 2 else {
    fail("restricted: AIFF IMA4 supports mono or stereo")
  }
  guard wave.bits_per_sample == 8 || wave.bits_per_sample == 16 ||
    wave.bits_per_sample == 24 || wave.bits_per_sample == 32 else {
    fail("restricted: AIFF IMA4 needs 8/16/24/32-bit integer PCM WAV")
  }
  let samples = telem_to_s16(
    acw_wav_to_int_samples(wave),
    wave.bits_per_sample,
  )
  let payload = require(
    @audio_encode.encode_adpcm_ima_qt(samples[:], wave.channels),
  )
  @format_encode.aifc_mux_compressed(
    payload,
    wave.sample_rate,
    wave.channels,
    "ima4",
    4,
    wave.channels * 34,
  )
}

///|
/// Encode a mono or stereo integer PCM WAV as an AIFF-C `ADP4` file using
/// continuous Westwood IMA: each byte carries two samples per channel with
/// the earlier sample in the low nibble. COMM uses the encoder packet
/// alignment (1024) and sample size 4 like FFmpeg's aiffenc.
pub fn wav_to_aiff_adp4(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: AIFF ADP4 supports mono or stereo")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: AIFF ADP4 needs 8/16/24/32-bit integer PCM WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let payload = require(@audio_encode.encode_adpcm_ima_ws(pcm[:], channels))
  @format_encode.aifc_mux_compressed(payload, rate, channels, "ADP4", 4, 1024)
}

///|
/// Encode a mono or stereo integer PCM WAV as an AIFF-C G.711 A-law or
/// mu-law file (8-bit samples, interleaved). COMM carries the source rate,
/// channel count and block alignment `channels`, matching FFmpeg's aiffenc.
pub fn wav_to_aiff_g711(data : Bytes, mulaw : Bool) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: AIFF G.711 supports mono or stereo")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: AIFF G.711 needs 8/16/24/32-bit integer PCM WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let payload = if mulaw {
    @audio_encode.pcm_mulaw_encode(pcm[:])
  } else {
    @audio_encode.pcm_alaw_encode(pcm[:])
  }
  @format_encode.aifc_mux_compressed(
    payload,
    rate,
    channels,
    if mulaw {
      "ulaw"
    } else {
      "alaw"
    },
    8,
    channels,
  )
}

///|
/// Encode a 16000 Hz mono integer PCM WAV as an AIFF-C `G722` file using the
/// restricted G.722 encoder (two input samples per codeword).
pub fn wav_to_aiff_g722(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 16000 else {
    fail("restricted: AIFF G.722 requires a 16000 Hz mono WAV")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: AIFF G.722 needs 8/16/24/32-bit integer PCM WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let payload = @audio_encode.encode_g722(pcm[:])
  @format_encode.aifc_mux_compressed(payload, 16000, 1, "G722", 4, 1)
}

///|
/// Encode an 8000 Hz mono integer PCM WAV as an AIFF-C `G726` file using
/// 5-bit little-endian G.726 codewords (FFmpeg's `adpcm_g726le` mapping).
pub fn wav_to_aiff_g726le(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: AIFF G.726LE requires an 8000 Hz mono WAV")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: AIFF G.726LE needs 8/16/24/32-bit integer PCM WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let payload = require(
    @audio_encode.encode_g726(pcm[:], 5, little_endian=true),
  )
  @format_encode.aifc_mux_compressed(payload, 8000, 1, "G726", 5, 5)
}

///|
/// Encode an 8000 Hz mono integer PCM WAV as an AIFF-C `GSM ` file using
/// native 33-byte GSM 06.10 frames; the final incomplete frame is silence
/// padded and an odd payload receives the IFF zero pad byte.
pub fn wav_to_aiff_gsm(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, _samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: AIFF GSM requires an 8000 Hz mono WAV")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: AIFF GSM needs 8/16/24/32-bit integer PCM WAV")
  }
  let payload = wav_to_gsm(data, false)
  @format_encode.aifc_mux_compressed(payload, 8000, 1, "GSM ", 16, 33)
}
///|
/// Collect the Apple IMA4 (`ima4`) blocks of an AIFF-C file into a contiguous
/// 34-bytes-per-channel payload, returning the channel count and sample rate.
fn aiff_ima4_payload(data : Bytes) -> (Int, Int, Bytes) raise {
  let demux = require(@format_decode.av_aiff_open(data))
  guard demux.format.codec == "adpcm_ima_qt" else {
    fail("restricted: AIFF file is not AIFF-C IMA4")
  }
  let channels = demux.format.channels
  let rate = demux.format.sample_rate
  guard channels == 1 || channels == 2 else {
    fail("restricted: AIFF IMA4 supports mono or stereo")
  }
  guard rate > 0 else {
    fail("restricted: AIFF IMA4 has an invalid sample rate")
  }
  let packet_bytes = 34 * channels
  let payload : Array[Byte] = []
  for packet in demux.packets {
    let start = packet.pos.to_int()
    let size = packet.size.to_int()
    guard size == packet_bytes && start >= 0 && start + size <= data.length() else {
      fail("restricted: invalid AIFF IMA4 packet")
    }
    for b in data[start:start + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: AIFF IMA4 stream has no packets")
  }
  (channels, rate, Bytes::from_array(payload))
}

///|
/// Extract the Apple IMA4 (`ima4`) track of an AIFF-C file as a Core Audio
/// Format file without re-encoding: each 34-bytes-per-channel AIFF-C IMA4
/// block is copied verbatim into the CAF `data` chunk.
pub fn aiff_ima4_to_caf(data : Bytes) -> Bytes raise {
  let (channels, rate, payload) = aiff_ima4_payload(data)
  caf_ima4_from_packets(channels, rate, payload)
}

///|
/// Extract the PCM track of an AIFF or AIFF-C file as a Core Audio Format
/// LPCM file, preserving integer 8/16/24/32-bit and IEEE-float 32/64-bit
/// sample values while normalizing the byte order to CAF. Compressed AIFC
/// codecs and G.711 are rejected.
pub fn aiff_pcm_to_caf(data : Bytes) -> Bytes raise {
  wav_to_caf_pcm(aiff_pcm_wav(data))
}

///|
/// Decode an AIFF/AIFF-C PCM track to WAV after confirming the container
/// carries uncompressed integer or IEEE-float PCM rather than a compressed
/// AIFC codec or G.711.
fn aiff_pcm_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_aiff_open(data))
  let codec = demux.format.codec
  match codec {
    "pcm_u8" | "pcm_s8" | "pcm_s16be" | "pcm_s16le" | "pcm_s24be" |
    "pcm_s32be" | "pcm_f32be" | "pcm_f64be" => ()
    _ => fail("restricted: AIFF file has no PCM track")
  }
  aiff_to_wav(data)
}

///|
/// Extract the PCM track of an AIFF or AIFF-C file as a complete QuickTime
/// MOV file: integer 8/16/24/32-bit and AIFC `fl32`/`fl64` sample values are
/// preserved while the sample entry byte order matches MOV PCM (`raw `,
/// `sowt`, `in24`/`in32`, `fl32`/`fl64`). Compressed AIFC codecs, G.711,
/// more than two channels and malformed input are rejected.
pub fn aiff_pcm_to_mov(data : Bytes) -> Bytes raise {
  wav_to_mov_pcm(aiff_pcm_wav(data))
}

///|
/// Encode the PCM track of an AIFF or AIFF-C file as an audio-only Matroska
/// PCM document (`A_PCM/INT/LIT` for integer tracks, `A_PCM/FLOAT/IEEE` for
/// float tracks), preserving sample values. Compressed AIFC codecs and
/// G.711 are rejected.
pub fn aiff_pcm_to_mkv(data : Bytes) -> Bytes raise {
  wav_to_mkv_pcm(aiff_pcm_wav(data))
}

///|
/// Extract the Apple IMA4 (`ima4`) track of an AIFF-C file as a complete
/// QuickTime MOV file without re-encoding: each 34-bytes-per-channel AIFF-C
/// IMA4 block becomes one `ima4` sample and the AIFF-C block count sets the
/// track duration.
pub fn aiff_ima4_to_mov(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_aiff_open(data))
  guard demux.format.codec == "adpcm_ima_qt" else {
    fail("restricted: AIFF file is not AIFF-C IMA4")
  }
  let channels = demux.format.channels
  let rate = demux.format.sample_rate
  guard channels == 1 || channels == 2 else {
    fail("restricted: AIFF IMA4 supports mono or stereo")
  }
  guard rate > 0 else {
    fail("restricted: AIFF IMA4 has an invalid sample rate")
  }
  let packet_bytes = 34 * channels
  let frames : Array[Bytes] = []
  for packet in demux.packets {
    let start = packet.pos.to_int()
    let size = packet.size.to_int()
    guard size == packet_bytes && start >= 0 && start + size <= data.length() else {
      fail("restricted: invalid AIFF IMA4 packet")
    }
    frames.push(data[start:start + size].to_owned())
  }
  guard !frames.is_empty() else {
    fail("restricted: AIFF IMA4 stream has no packets")
  }
  let nominal = frames.length().to_int64() * 64L
  let total_samples = if demux.sample_count > 0L &&
    demux.sample_count <= nominal {
    demux.sample_count
  } else {
    nominal
  }
  @format_encode.mp4_ima4_document(channels, rate, total_samples, frames)
}
///|
fn acw_avi_write_audio(
  mux : @format_encode.AviMuxer,
  payload : Bytes,
  block_align : Int,
) -> Bytes raise {
  let chunk_bytes = block_align * 1024
  let mut pos = 0
  while pos < payload.length() {
    let end = (pos + chunk_bytes).min(payload.length())
    require(mux.write_packet(0, payload[pos:end].to_owned()))
    pos = end
  }
  mux.finish()
}

///|
/// Build the AVI audio stream config and raw PCM payload of an integer PCM
/// or IEEE float WAV. Returns `(config, payload, block_align, sample_rate)`.
fn acw_avi_audio_stream(
  data : Bytes,
) -> (@format_encode.AviAudioStreamConfig, Bytes, Int, Int32) raise {
  match acw_wav_float_read(data) {
    Some((rate, channels, bits, payload)) => {
      let codec = if bits == 32 { "pcm_f32le" } else { "pcm_f64le" }
      let block_align = channels * (bits / 8)
      let cfg = @format_encode.AviAudioStreamConfig::new(
        codec,
        rate,
        channels,
        bits_per_sample=bits,
        bit_rate=rate * channels * bits,
        block_align~,
      )
      (cfg, payload, block_align.to_int(), rate)
    }
    None => {
      let wave = require(@wav.pcm_wav_read(data))
      let codec = match wave.bits_per_sample {
        8 => "pcm_u8"
        16 => "pcm_s16le"
        24 => "pcm_s24le"
        32 => "pcm_s32le"
        bits => fail("wav_to_avi: unsupported WAV bit width \{bits}")
      }
      let block_align = wave.channels * (wave.bits_per_sample / 8)
      let cfg = @format_encode.AviAudioStreamConfig::new(
        codec,
        wave.sample_rate,
        wave.channels,
        bits_per_sample=wave.bits_per_sample,
        bit_rate=wave.sample_rate * wave.channels * wave.bits_per_sample,
        block_align~,
      )
      (cfg, wave.samples.to_owned(), block_align.to_int(), wave.sample_rate)
    }
  }
}

///|
/// Convert an integer PCM or IEEE float32/float64 WAV to an audio-only AVI
/// file with RIFF `hdrl`/`movi`/`idx1` structure and optional `LIST INFO`
/// tags. Integer 8/16/24/32-bit samples stay `pcm_u8`/`pcm_s16le`/
/// `pcm_s24le`/`pcm_s32le`; float32/float64 become `pcm_f32le`/`pcm_f64le`.
/// Samples are chunked in 1024 frames per AVI audio chunk.
pub fn wav_to_avi_tagged(
  data : Bytes,
  tags : Array[(String, String)],
) -> Bytes raise {
  let (cfg, payload, block_align, _) = acw_avi_audio_stream(data)
  let mux = require(@format_encode.AviMuxer::new([cfg], tags~))
  acw_avi_write_audio(mux, payload, block_align)
}

///|
/// Convert an integer PCM or IEEE float WAV to an audio-only AVI file.
pub fn wav_to_avi(data : Bytes) -> Bytes raise {
  wav_to_avi_tagged(data, [])
}
