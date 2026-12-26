///|
/// Apple Lossless (ALAC) decoding from Core Audio Format (CAF) files. The
/// CAF container carries the ALAC magic cookie (`kuki` chunk) and packet
/// table (`pakt` chunk); the decoder itself is the pinned restricted port.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn caf_be32(data : Bytes, off : Int) -> Int32 {
  (data[off].to_int() << 24) |
    (data[off + 1].to_int() << 16) |
    (data[off + 2].to_int() << 8) |
    data[off + 3].to_int()
}

///|
fn caf_le32(data : Bytes, off : Int) -> Int32 {
  data[off].to_int() |
    (data[off + 1].to_int() << 8) |
    (data[off + 2].to_int() << 16) |
    (data[off + 3].to_int() << 24)
}

///|
fn caf_be64(data : Bytes, off : Int) -> Int64 {
  (caf_be32(data, off).to_int64() << 32) |
    (caf_be32(data, off + 4).to_int64() & 0xffffffffL)
}

///|
/// MP4 descriptor length used by the packet table entries (and by
/// `ff_mp4_read_descr_len` in FFmpeg).
fn caf_varint(data : Bytes, pos : Int, limit : Int) -> (Int, Int) raise {
  let mut p = pos
  let mut len = 0
  let mut count = 0
  let mut done = false
  while !done && count < 4 {
    guard p < limit else { fail("restricted: truncated CAF packet table") }
    let b = data[p].to_int()
    p += 1
    len = (len << 7) | (b & 0x7f)
    count += 1
    if (b & 0x80) == 0 {
      done = true
    }
  }
  guard done else { fail("restricted: invalid CAF packet table entry") }
  (len, p)
}

///|
/// Build the 36-byte ALAC atom expected by `alac_decoder_new` from a CAF
/// `kuki` chunk. Old-style cookies carry a 12-byte `frmaalac` preamble in
/// front of the atom; new-style cookies hold only the 24-byte config.
fn caf_alac_extradata(data : Bytes, start : Int, size : Int) -> Bytes raise {
  if size >= 48 && data[start + 4:start + 8] == b"frma"[:] &&
    data[start + 8:start + 12] == b"alac"[:] {
    data[start + 12:start + 48].to_owned()
  } else {
    guard size >= 24 else { fail("restricted: invalid ALAC magic cookie") }
    let out : Array[Byte] = []
    for x in [0, 0, 0, 36, 97, 108, 97, 99, 0, 0, 0, 0] {
      out.push(x.to_byte())
    }
    for i in 0..<24 {
      out.push(data[start + i])
    }
    Bytes::from_array(out)
  }
}

///|
/// Parsed CAF container description and chunk locations.
priv struct CafFile {
  rate : Int
  channels : Int
  codec_tag : Int32
  format_flags : Int
  bits : Int
  bytes_per_packet : Int
  total_frames : Int64
  cookie : Bytes?
  data_start : Int
  data_end : Int
  packet_sizes : Array[Int]
}

///|
fn caf_parse(data : Bytes) -> CafFile raise {
  guard data.length() >= 8 && data[0:4] == b"caff"[:] else {
    fail("restricted: not a CAF file")
  }
  let mut pos = 8
  let mut rate = 0
  let mut channels = 0
  let mut codec_tag : Int32 = 0
  let mut format_flags = 0
  let mut bits_per_channel = 0
  let mut bytes_per_packet = 0
  let mut frames_per_packet = 0
  let mut total_frames = 0L
  let mut cookie : Bytes? = None
  let mut data_start = -1
  let mut data_end = -1
  let packet_sizes : Array[Int] = []
  let mut saw_desc = false
  while pos + 12 <= data.length() {
    let tag = data[pos:pos + 4]
    let size_raw = caf_be64(data, pos + 4)
    let size = if size_raw < 0L {
      if tag == b"data"[:] {
        data.length() - pos - 12
      } else {
        fail("restricted: invalid CAF chunk size")
      }
    } else {
      size_raw.to_int()
    }
    guard size >= 0 && pos + 12 + size <= data.length() else {
      fail("restricted: truncated CAF chunk")
    }
    let body = pos + 12
    if tag == b"desc"[:] {
      guard size >= 32 else { fail("restricted: truncated CAF desc") }
      let bits = (caf_be32(data, body).to_int64() << 32) |
        (caf_be32(data, body + 4).to_int64() & 0xffffffffL)
      rate = bits.reinterpret_as_double().to_int()
      codec_tag = caf_le32(data, body + 8)
      format_flags = caf_be32(data, body + 12)
      bytes_per_packet = caf_be32(data, body + 16)
      frames_per_packet = caf_be32(data, body + 20)
      channels = caf_be32(data, body + 24)
      bits_per_channel = caf_be32(data, body + 28)
      saw_desc = true
    } else if tag == b"kuki"[:] {
      cookie = Some(caf_alac_extradata(data, body, size))
    } else if tag == b"pakt"[:] {
      guard size >= 24 else { fail("restricted: truncated CAF pakt chunk") }
      let num_packets = caf_be64(data, body)
      guard num_packets >= 0L && num_packets <= 1048576L else {
        fail("restricted: invalid CAF packet count")
      }
      let valid_frames = caf_be64(data, body + 8)
      if valid_frames > 0L {
        total_frames = valid_frames
      }
      let count = num_packets.to_int()
      let mut p = body + 24
      let limit = body + size
      for _i in 0..<count {
        guard p < limit else { fail("restricted: truncated CAF packet table") }
        let (packet_size, p1) = if bytes_per_packet > 0 {
          (bytes_per_packet, p)
        } else {
          caf_varint(data, p, limit)
        }
        let (_frames, p2) = if frames_per_packet > 0 {
          (frames_per_packet, p1)
        } else {
          caf_varint(data, p1, limit)
        }
        packet_sizes.push(packet_size)
        p = p2
      }
    } else if tag == b"data"[:] {
      guard size >= 4 else { fail("restricted: truncated CAF data chunk") }
      data_start = body + 4 // skip 4-byte edit count
      data_end = pos + 12 + size
    }
    pos += 12 + size
  }
  guard saw_desc else { fail("restricted: CAF has no desc chunk") }
  guard rate > 0 && channels > 0 else {
    fail("restricted: CAF has invalid rate/channels")
  }
  if total_frames <= 0L &&
    frames_per_packet > 0 &&
    bytes_per_packet > 0 &&
    data_start >= 0 &&
    data_end > data_start {
    let packets = (data_end - data_start) / bytes_per_packet
    total_frames = packets.to_int64() * frames_per_packet.to_int64()
  }
  {
    rate,
    channels,
    codec_tag,
    format_flags,
    bits: bits_per_channel,
    bytes_per_packet,
    total_frames,
    cookie,
    data_start,
    data_end,
    packet_sizes,
  }
}

///|
/// Decode a CAF file containing an ALAC track to WAV at the coded rate,
/// channels and depth. The `kuki` magic cookie is normalized to the ALAC
/// atom, packet sizes come from the `pakt` packet table (or a constant
/// `bytesPerPacket`), and 16-bit streams become 16-bit WAV while wider
/// streams keep FFmpeg's left-justified 32-bit output.
pub fn caf_alac_to_wav(data : Bytes) -> Bytes raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x63616C61 else { // MKTAG('a','l','a','c') little-endian
    fail("restricted: CAF audio is not ALAC")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF ALAC has no data chunk")
  }
  let cookie_bytes = match caf.cookie {
    Some(value) => value
    None => fail("restricted: CAF ALAC has no magic cookie")
  }
  let decoder = require(@audio_decode.alac_decoder_new(cookie_bytes))
  let samples : Array[Int32] = []
  let mut at = caf.data_start
  if !caf.packet_sizes.is_empty() {
    for packet_size in caf.packet_sizes {
      guard packet_size > 0 && at + packet_size <= caf.data_end else {
        fail("restricted: CAF ALAC packet exceeds data chunk")
      }
      let frame = require(
        decoder.decode_frame(data[at:at + packet_size].to_owned()),
      )
      samples.append(frame.samples)
      at += packet_size
    }
  } else if caf.bytes_per_packet > 0 {
    while at + caf.bytes_per_packet <= caf.data_end {
      let frame = require(
        decoder.decode_frame(data[at:at + caf.bytes_per_packet].to_owned()),
      )
      samples.append(frame.samples)
      at += caf.bytes_per_packet
    }
  } else {
    fail("restricted: CAF ALAC has no packet table")
  }
  guard !samples.is_empty() else { fail("restricted: CAF ALAC has no samples") }
  let sample_bits = cookie_bytes[17].to_int()
  let wav_bits = if sample_bits > 16 { 32 } else { 16 }
  acw_wav_from_samples(samples, wav_bits, caf.rate, caf.channels)
}

///|
/// Decode a CAF file containing an Apple IMA4 (`ima4`) track to a 16-bit
/// WAV. Each packet holds 34 bytes per channel and decodes to 64 samples per
/// channel; `pakt` valid frames trim the final packet when present.
pub fn caf_ima4_to_wav(data : Bytes) -> Bytes raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x34616D69 else { // MKTAG('i','m','a','4') little-endian
    fail("restricted: CAF audio is not IMA4")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF IMA4 has no data chunk")
  }
  let packet_bytes = 34 * caf.channels
  guard caf.bytes_per_packet == 0 || caf.bytes_per_packet == packet_bytes else {
    fail("restricted: invalid CAF IMA4 packet size")
  }
  let decoder = require(
    @audio_decode.adpcm_ima_qt_decoder_new(caf.channels),
  )
  let samples : Array[Int32] = []
  let mut at = caf.data_start
  if !caf.packet_sizes.is_empty() {
    for size in caf.packet_sizes {
      guard size == packet_bytes && at + size <= caf.data_end else {
        fail("restricted: CAF IMA4 packet exceeds data chunk")
      }
      samples.append(require(decoder.decode_block(data[at:at + size].to_owned())))
      at += size
    }
  } else {
    while at + packet_bytes <= caf.data_end {
      samples.append(
        require(decoder.decode_block(data[at:at + packet_bytes].to_owned())),
      )
      at += packet_bytes
    }
  }
  guard !samples.is_empty() else { fail("restricted: CAF IMA4 has no samples") }
  let want = caf.total_frames * caf.channels.to_int64()
  let trimmed = if want > 0L && want < samples.length().to_int64() {
    samples[0:want.to_int()].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, caf.rate, caf.channels)
}

///|
/// Encode a mono or stereo 16/24/32-bit integer PCM WAV as ALAC in a complete
/// Core Audio Format file (desc + kuki + data + pakt). The produced file is
/// decodable by FFmpeg and by `caf_alac_to_wav`.
pub fn wav_to_caf_alac(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: CAF ALAC encoding supports mono or stereo WAV")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: CAF ALAC encoding needs a 16-, 24- or 32-bit integer PCM WAV")
  }
  let encoded = require(@audio_encode.alac_encode(samples, channels, rate, bits))
  let out : Array[Byte] = []
  for c in "caff" {
    out.push(c.to_int().to_byte())
  }
  out.push((0).to_byte())
  out.push((1).to_byte())
  out.push((0).to_byte())
  out.push((0).to_byte())
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, rate.to_double())
  @format_encode.caf_mux_tag(desc, "alac")
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, encoded.frame_size.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_chunk(out, "desc", desc)
  let kuki : Array[Byte] = []
  for x in [0, 0, 0, 12] {
    kuki.push(x.to_byte())
  }
  @format_encode.caf_mux_tag(kuki, "frmaalac")
  kuki.append(encoded.cookie.to_array())
  @format_encode.caf_mux_chunk(out, "kuki", kuki)
  let payload : Array[Byte] = []
  @format_encode.caf_mux_u32be(payload, 0U)
  let pakt_entries : Array[Byte] = []
  for frame in encoded.frames {
    @format_encode.caf_mux_descr_len(pakt_entries, frame.length())
    payload.append(frame.to_array())
  }
  @format_encode.caf_mux_chunk(out, "data", payload)
  let pakt : Array[Byte] = []
  let packet_count = encoded.frames.length()
  let nominal = packet_count.to_int64() * encoded.frame_size.to_int64()
  let total = encoded.total_samples
  let remainder = if nominal > total { nominal - total } else { 0L }
  @format_encode.caf_mux_u64be(
    pakt,
    packet_count.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.caf_mux_u64be(pakt, total.reinterpret_as_uint64())
  @format_encode.caf_mux_u32be(pakt, 0U)
  @format_encode.caf_mux_u32be(pakt, remainder.to_int().reinterpret_as_uint())
  pakt.append(pakt_entries)
  @format_encode.caf_mux_chunk(out, "pakt", pakt)
  Bytes::from_array(out)
}
///|
/// Decode a CAF file containing a linear PCM (`lpcm`) track to WAV at the
/// coded rate, channel count and depth. Format flags bit 0 selects IEEE
/// float (32/64-bit), bit 1 selects little-endian (otherwise big-endian);
/// integer PCM supports 8/16/24/32-bit samples. The output is an integer
/// WAV in little-endian byte order, or a 32/64-bit IEEE-float WAV for float
/// tracks.
pub fn caf_pcm_to_wav(data : Bytes) -> Bytes raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x6D63706C else { // MKTAG('l','p','c','m') little-endian
    fail("restricted: CAF audio is not LPCM")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF LPCM has no data chunk")
  }
  guard caf.format_flags >= 0 && caf.format_flags <= 3 else {
    fail("restricted: unsupported CAF LPCM format flags")
  }
  let is_float = (caf.format_flags & 1) != 0
  let little = (caf.format_flags & 2) != 0
  let bits = caf.bits
  guard bits > 0 && bits % 8 == 0 else {
    fail("restricted: invalid CAF LPCM bit depth")
  }
  let sample_bytes = bits / 8
  let packet_bytes = caf.channels * sample_bytes
  guard caf.bytes_per_packet == 0 || caf.bytes_per_packet == packet_bytes else {
    fail("restricted: invalid CAF LPCM packet size")
  }
  let payload = data[caf.data_start:caf.data_end].to_owned()
  guard payload.length() > 0 && payload.length() % packet_bytes == 0 else {
    fail("restricted: CAF LPCM has incomplete sample frames")
  }
  if is_float {
    guard bits == 32 || bits == 64 else {
      fail("restricted: invalid CAF LPCM float bit depth")
    }
    if bits == 32 {
      acw_float_wav_from_bits(payload, !little, caf.rate, caf.channels)
    } else {
      acw_float64_wav_from_bits(payload, !little, caf.rate, caf.channels)
    }
  } else {
    guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
      fail("restricted: invalid CAF LPCM integer bit depth")
    }
    let codec = if bits == 8 {
      "pcm_s8"
    } else if little {
      "pcm_s\{bits}le"
    } else {
      "pcm_s\{bits}be"
    }
    let (samples, wav_bits) = acw_decode_int_samples(payload, codec)
    acw_wav_from_samples(samples, wav_bits, caf.rate, caf.channels)
  }
}

///|
/// Build a complete CAF LPCM file from raw sample bytes with the given
/// `format_flags` (bit 0 float, bit 1 little-endian).
fn caf_lpcm_document(
  rate : Int,
  channels : Int,
  bits : Int,
  flags : Int,
  payload : Bytes,
) -> Bytes raise {
  guard channels >= 1 && channels <= 8 && rate > 0 && payload.length() > 0 else {
    fail("restricted: invalid CAF LPCM stream parameters")
  }
  guard bits > 0 && bits % 8 == 0 else {
    fail("restricted: invalid CAF LPCM bit depth")
  }
  let sample_bytes = bits / 8
  let bytes_per_packet = channels * sample_bytes
  guard payload.length() % bytes_per_packet == 0 else {
    fail("restricted: CAF LPCM input has incomplete sample frames")
  }
  let out : Array[Byte] = []
  for c in "caff" {
    out.push(c.to_int().to_byte())
  }
  out.push((0).to_byte())
  out.push((1).to_byte())
  out.push((0).to_byte())
  out.push((0).to_byte())
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, rate.to_double())
  @format_encode.caf_mux_tag(desc, "lpcm")
  @format_encode.caf_mux_u32be(desc, flags.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, bytes_per_packet.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 1U)
  @format_encode.caf_mux_u32be(desc, channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, bits.reinterpret_as_uint())
  @format_encode.caf_mux_chunk(out, "desc", desc)
  let body : Array[Byte] = []
  @format_encode.caf_mux_u32be(body, 0U)
  for b in payload {
    body.push(b)
  }
  @format_encode.caf_mux_chunk(out, "data", body)
  Bytes::from_array(out)
}

///|
/// Encode an integer PCM (8/16/24/32-bit) or IEEE-float (32/64-bit) WAV
/// as a Core Audio Format file with a single linear PCM (`lpcm`) track,
/// always little-endian. Integer WAV samples become signed little-endian
/// CAF samples; float WAV samples are copied verbatim. The result is
/// decodable by FFmpeg and by `caf_pcm_to_wav`.
pub fn wav_to_caf_pcm(data : Bytes) -> Bytes raise {
  let (rate, channels, bits, payload, is_float) = match
    acw_wav_float_read(data) {
    Some((r, c, b, p)) => {
      guard b == 32 || b == 64 else {
        fail("restricted: CAF float LPCM needs 32- or 64-bit float WAV")
      }
      (r, c, b, p, true)
    }
    None => {
      let (c, r, b, samples) = telem_wav_samples(data)
      guard b == 8 || b == 16 || b == 24 || b == 32 else {
        fail("restricted: CAF LPCM needs an 8/16/24/32-bit integer WAV")
      }
      let p = if b == 8 {
        let out : Array[Byte] = []
        for sample in samples {
          out.push((sample & 0xff).to_byte())
        }
        Bytes::from_array(out)
      } else {
        acw_encode_samples_le(samples, b)
      }
      (r, c, b, p, false)
    }
  }
  let flags = (if is_float { 1 } else { 0 }) | 2
  caf_lpcm_document(rate, channels, bits, flags, payload)
}

///|
/// Encode a mono or stereo 8/16/24/32-bit integer PCM WAV as a Core Audio
/// Format file with one Apple IMA4 (`ima4`) track: 64-sample blocks become
/// 34-byte packets per channel, `desc` stores bytesPerPacket 34*channels,
/// framesPerPacket 64 and 4 bits per channel, and a `chan` chunk records
/// mono/stereo layout. Decodable by FFmpeg and `caf_ima4_to_wav`.
pub fn wav_to_caf_ima4(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: CAF IMA4 supports mono or stereo WAV")
  }
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: CAF IMA4 needs an 8/16/24/32-bit integer PCM WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let payload = require(@audio_encode.encode_adpcm_ima_qt(pcm[:], channels))
  caf_ima4_from_packets(channels, rate, payload)
}

///|
/// Build a complete CAF ALAC file from a 36-byte `alac` magic cookie and
/// raw ALAC packets: desc/kuki carry the cookie, data holds the packets, and
/// pakt lists packet sizes plus the exact valid frame count parsed from each
/// packet's ALAC element header.
pub fn caf_alac_from_packets(
  cookie : Bytes,
  rate : Int,
  channels : Int,
  frames : Array[Bytes],
) -> Bytes raise {
  guard cookie.length() >= 36 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let sample_bits = cookie[17].to_int()
  let frame_size = mov_be32(cookie, 12)
  guard frame_size > 0 && sample_bits > 0 && channels > 0 && rate > 0 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  guard !frames.is_empty() else {
    fail("restricted: ALAC stream has no packets")
  }
  let mut total_samples = 0L
  for frame in frames {
    let n = match mkv_alac_packet_samples(frame, frame_size) {
      Some(v) => v
      None => fail("restricted: invalid ALAC packet size")
    }
    total_samples += n.to_int64()
  }
  let out : Array[Byte] = []
  for c in "caff" {
    out.push(c.to_int().to_byte())
  }
  out.push((0).to_byte())
  out.push((1).to_byte())
  out.push((0).to_byte())
  out.push((0).to_byte())
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, rate.to_double())
  @format_encode.caf_mux_tag(desc, "alac")
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, frame_size.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_chunk(out, "desc", desc)
  let kuki : Array[Byte] = []
  for x in [0, 0, 0, 12] {
    kuki.push(x.to_byte())
  }
  @format_encode.caf_mux_tag(kuki, "frmaalac")
  kuki.append(cookie.to_array())
  @format_encode.caf_mux_chunk(out, "kuki", kuki)
  let payload : Array[Byte] = []
  @format_encode.caf_mux_u32be(payload, 0U)
  let pakt_entries : Array[Byte] = []
  for frame in frames {
    @format_encode.caf_mux_descr_len(pakt_entries, frame.length())
    payload.append(frame.to_array())
  }
  @format_encode.caf_mux_chunk(out, "data", payload)
  let pakt : Array[Byte] = []
  let packet_count = frames.length()
  let nominal = packet_count.to_int64() * frame_size.to_int64()
  let remainder = if nominal > total_samples {
    nominal - total_samples
  } else {
    0L
  }
  @format_encode.caf_mux_u64be(
    pakt,
    packet_count.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.caf_mux_u64be(pakt, total_samples.reinterpret_as_uint64())
  @format_encode.caf_mux_u32be(pakt, 0U)
  @format_encode.caf_mux_u32be(pakt, remainder.to_int().reinterpret_as_uint())
  pakt.append(pakt_entries)
  @format_encode.caf_mux_chunk(out, "pakt", pakt)
  Bytes::from_array(out)
}

///|
/// Build a complete CAF file with one Apple IMA4 track from concatenated
/// 34-byte-per-channel packets: desc stores bytesPerPacket 34*channels,
/// framesPerPacket 64 and 4 bits per channel; chan records mono/stereo layout.
pub fn caf_ima4_from_packets(
  channels : Int,
  rate : Int,
  payload : Bytes,
) -> Bytes raise {
  guard channels == 1 || channels == 2 else {
    fail("restricted: CAF IMA4 supports mono or stereo")
  }
  guard rate > 0 &&
    !payload.is_empty() &&
    payload.length() % (34 * channels) == 0 else {
    fail("restricted: invalid CAF IMA4 packets")
  }
  let out : Array[Byte] = []
  for c in "caff" {
    out.push(c.to_int().to_byte())
  }
  out.push((0).to_byte())
  out.push((1).to_byte())
  out.push((0).to_byte())
  out.push((0).to_byte())
  let desc : Array[Byte] = []
  @format_encode.caf_mux_double(desc, rate.to_double())
  @format_encode.caf_mux_tag(desc, "ima4")
  @format_encode.caf_mux_u32be(desc, 0U)
  @format_encode.caf_mux_u32be(desc, (34 * channels).reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 64U)
  @format_encode.caf_mux_u32be(desc, channels.reinterpret_as_uint())
  @format_encode.caf_mux_u32be(desc, 4U)
  @format_encode.caf_mux_chunk(out, "desc", desc)
  let chan : Array[Byte] = []
  @format_encode.caf_mux_u32be(
    chan,
    if channels == 1 {
      0x00640001U
    } else {
      0x00650002U
    },
  )
  @format_encode.caf_mux_u32be(chan, 0U)
  @format_encode.caf_mux_u32be(chan, 0U)
  @format_encode.caf_mux_chunk(out, "chan", chan)
  let body : Array[Byte] = []
  @format_encode.caf_mux_u32be(body, 0U)
  body.append(payload.to_array())
  @format_encode.caf_mux_chunk(out, "data", body)
  Bytes::from_array(out)
}

///|
/// Parse a CAF ALAC file into its magic cookie, stream parameters, packet
/// payloads and exact valid sample count.
fn caf_alac_packets(
  data : Bytes,
) -> (Bytes, Int, Int, Array[Bytes], Int64) raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x63616C61 else {
    fail("restricted: CAF audio is not ALAC")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF ALAC has no data chunk")
  }
  let cookie = match caf.cookie {
    Some(value) => value
    None => fail("restricted: CAF ALAC has no magic cookie")
  }
  guard cookie.length() >= 36 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let frame_size = mov_be32(cookie, 12)
  guard frame_size > 0 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let sizes : Array[Int] = if !caf.packet_sizes.is_empty() {
    caf.packet_sizes
  } else if caf.bytes_per_packet > 0 {
    let count = (caf.data_end - caf.data_start) / caf.bytes_per_packet
    Array::make(count, caf.bytes_per_packet)
  } else {
    fail("restricted: CAF ALAC has no packet table")
  }
  guard !sizes.is_empty() else {
    fail("restricted: CAF ALAC has no packets")
  }
  let frames : Array[Bytes] = []
  let mut at = caf.data_start
  let mut total_samples = 0L
  for size in sizes {
    guard size > 0 && at + size <= caf.data_end else {
      fail("restricted: CAF ALAC packet exceeds data chunk")
    }
    let frame = data[at:at + size].to_owned()
    let n = match mkv_alac_packet_samples(frame, frame_size) {
      Some(value) => value
      None => fail("restricted: invalid ALAC packet size")
    }
    frames.push(frame)
    total_samples += n.to_int64()
    at += size
  }
  guard at == caf.data_end else {
    fail("restricted: CAF ALAC data has trailing bytes")
  }
  let cookie_channels = cookie[21].to_int()
  let cookie_rate = mov_be32(cookie, 32)
  let channels = if caf.channels > 0 { caf.channels } else { cookie_channels }
  let rate = if caf.rate > 0 { caf.rate } else { cookie_rate }
  guard channels > 0 && rate > 0 else {
    fail("restricted: CAF ALAC stream parameters are invalid")
  }
  (cookie, channels, rate, frames, total_samples)
}

///|
/// Extract the ALAC track of a CAF file as a complete MP4/M4A file without
/// re-encoding: the CAF cookie and packet table payloads are copied into the
/// `alac` sample entry and `mdat`, with exact valid frames summed from the
/// packets.
pub fn caf_alac_to_m4a(data : Bytes) -> Bytes raise {
  let (cookie, channels, rate, frames, total_samples) = caf_alac_packets(data)
  let frame_size = mov_be32(cookie, 12)
  @format_encode.mp4_alac_document(
    cookie,
    channels,
    cookie[17].to_int(),
    rate,
    frame_size,
    total_samples,
    frames,
  )
}

///|
/// Extract the ALAC track of a CAF file as an audio-only Matroska document
/// (`A_ALAC`) without re-encoding: the 24-byte ALACSpecificConfig from the
/// CAF cookie becomes CodecPrivate and every packet is copied verbatim with
/// its sample count read from the ALAC element header.
pub fn caf_alac_to_mkv(data : Bytes) -> Bytes raise {
  let (cookie, channels, rate, frames, _) = caf_alac_packets(data)
  mkv_alac_from_packets(cookie, channels, rate, frames)
}
///|
/// Stream-copy the Apple IMA4 (`ima4`) track of a CAF file into a QuickTime
/// MOV file without re-encoding: each 34-bytes-per-channel packet becomes one
/// `ima4` sample, the packet payloads are copied into `mdat`, and the `pakt`
/// valid frame count (or packet count × 64) sets the track duration.
pub fn caf_ima4_to_mov(data : Bytes) -> Bytes raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x34616D69 else {
    fail("restricted: CAF audio is not IMA4")
  }
  guard caf.channels == 1 || caf.channels == 2 else {
    fail("restricted: CAF IMA4 supports mono or stereo")
  }
  guard caf.rate > 0 else {
    fail("restricted: CAF IMA4 has an invalid sample rate")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF IMA4 has no data chunk")
  }
  let packet_bytes = 34 * caf.channels
  let sizes : Array[Int] = if !caf.packet_sizes.is_empty() {
    caf.packet_sizes
  } else if caf.bytes_per_packet > 0 {
    guard caf.bytes_per_packet == packet_bytes else {
      fail("restricted: invalid CAF IMA4 packet size")
    }
    let count = (caf.data_end - caf.data_start) / packet_bytes
    Array::make(count, packet_bytes)
  } else {
    let mut count = 0
    let mut at = caf.data_start
    while at + packet_bytes <= caf.data_end {
      count += 1
      at += packet_bytes
    }
    Array::make(count, packet_bytes)
  }
  guard !sizes.is_empty() else {
    fail("restricted: CAF IMA4 has no packets")
  }
  let frames : Array[Bytes] = []
  let mut at = caf.data_start
  for size in sizes {
    guard size == packet_bytes && at + size <= caf.data_end else {
      fail("restricted: CAF IMA4 packet exceeds data chunk")
    }
    frames.push(data[at:at + size].to_owned())
    at += size
  }
  guard at == caf.data_end else {
    fail("restricted: CAF IMA4 data has trailing bytes")
  }
  let nominal = frames.length().to_int64() * 64L
  let total_samples = if caf.total_frames > 0L {
    guard caf.total_frames <= nominal else {
      fail("restricted: CAF IMA4 valid frames exceed packets")
    }
    caf.total_frames
  } else {
    nominal
  }
  guard total_samples > (frames.length() - 1).to_int64() * 64L else {
    fail("restricted: CAF IMA4 valid frames are too short")
  }
  @format_encode.mp4_ima4_document(caf.channels, caf.rate, total_samples, frames)
}
///|
/// Extract the linear PCM (`lpcm`) track of a CAF file as a complete
/// QuickTime MOV file without re-encoding: integer 8/16/24/32-bit and IEEE
/// float 32/64-bit CAF LPCM payloads keep their samples while the byte order
/// is normalized to the MOV PCM sample entry (`raw `, `sowt`/`twos`,
/// `in24`/`in32`, `fl32`/`fl64`).
pub fn caf_pcm_to_mov(data : Bytes) -> Bytes raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x6D63706C else {
    fail("restricted: CAF audio is not LPCM")
  }
  guard caf.channels == 1 || caf.channels == 2 else {
    fail("restricted: CAF LPCM to MOV supports mono or stereo")
  }
  guard caf.rate > 0 else {
    fail("restricted: CAF LPCM has an invalid sample rate")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF LPCM has no data chunk")
  }
  guard caf.format_flags >= 0 && caf.format_flags <= 3 else {
    fail("restricted: unsupported CAF LPCM format flags")
  }
  let is_float = (caf.format_flags & 1) != 0
  let little = (caf.format_flags & 2) != 0
  let bits = caf.bits
  guard bits > 0 && bits % 8 == 0 else {
    fail("restricted: invalid CAF LPCM bit depth")
  }
  let sample_bytes = bits / 8
  let frame_bytes = caf.channels * sample_bytes
  guard caf.bytes_per_packet == 0 || caf.bytes_per_packet == frame_bytes else {
    fail("restricted: invalid CAF LPCM packet size")
  }
  let payload = data[caf.data_start:caf.data_end].to_owned()
  guard payload.length() > 0 && payload.length() % frame_bytes == 0 else {
    fail("restricted: CAF LPCM has incomplete sample frames")
  }
  let (format, converted) = if is_float {
    guard bits == 32 || bits == 64 else {
      fail("restricted: invalid CAF LPCM float bit depth")
    }
    let format = if bits == 32 { "fl32" } else { "fl64" }
    let converted = if little {
      mov_reverse_sample_bytes(payload, sample_bytes)
    } else {
      payload
    }
    (format, converted)
  } else {
    guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
      fail("restricted: invalid CAF LPCM integer bit depth")
    }
    if bits == 8 {
      // CAF stores signed 8-bit samples; MOV `raw ` is unsigned 8-bit.
      let out : Array[Byte] = Array(capacity=payload.length())
      for b in payload {
        out.push((b.to_int() ^ 0x80).to_byte())
      }
      ("raw ", Bytes::from_array(out))
    } else if bits == 16 {
      (if little { "sowt" } else { "twos" }, payload)
    } else {
      let format = if bits == 24 { "in24" } else { "in32" }
      let converted = if little {
        mov_reverse_sample_bytes(payload, sample_bytes)
      } else {
        payload
      }
      (format, converted)
    }
  }
  let total_frames = (converted.length() / frame_bytes).to_int64()
  @format_encode.mp4_pcm_document(
    format, caf.channels, caf.rate, frame_bytes, total_frames, converted,
  )
}

///|
/// Extract the linear PCM (`lpcm`) track of a CAF file as an AIFF file
/// (8/16/24/32-bit signed big-endian PCM) or AIFF-C `fl32`/`fl64` for
/// IEEE-float tracks. Signed CAF integer and float samples keep their
/// values while the byte order is normalized to big-endian.
pub fn caf_pcm_to_aiff(data : Bytes) -> Bytes raise {
  wav_to_aiff(caf_pcm_to_wav(data))
}

///|
/// Encode the linear PCM (`lpcm`) track of a CAF file as an audio-only
/// Matroska PCM document (`A_PCM/INT/LIT` for integer tracks,
/// `A_PCM/FLOAT/IEEE` for float tracks), preserving sample values.
pub fn caf_pcm_to_mkv(data : Bytes) -> Bytes raise {
  wav_to_mkv_pcm(caf_pcm_to_wav(data))
}
///|
/// Extract the Apple IMA4 (`ima4`) track of a CAF file as an AIFF-C `ima4`
/// file without re-encoding: each 34-bytes-per-channel CAF packet is copied
/// into `SSND` and the COMM frame count is the packet count, matching the
/// AIFF-C IMA4 convention.
pub fn caf_ima4_to_aiff(data : Bytes) -> Bytes raise {
  let caf = caf_parse(data)
  guard caf.codec_tag == 0x34616D69 else {
    fail("restricted: CAF audio is not IMA4")
  }
  guard caf.channels == 1 || caf.channels == 2 else {
    fail("restricted: CAF IMA4 supports mono or stereo")
  }
  guard caf.rate > 0 else {
    fail("restricted: CAF IMA4 has an invalid sample rate")
  }
  guard caf.data_start >= 0 && caf.data_end >= caf.data_start else {
    fail("restricted: CAF IMA4 has no data chunk")
  }
  let packet_bytes = 34 * caf.channels
  let payload_len = caf.data_end - caf.data_start
  guard payload_len > 0 && payload_len % packet_bytes == 0 else {
    fail("restricted: CAF IMA4 has incomplete packets")
  }
  let packets = payload_len / packet_bytes
  if !caf.packet_sizes.is_empty() {
    guard caf.packet_sizes.length() == packets else {
      fail("restricted: CAF IMA4 packet table disagrees with data")
    }
    for size in caf.packet_sizes {
      guard size == packet_bytes else {
        fail("restricted: invalid CAF IMA4 packet size")
      }
    }
  }
  let payload = data[caf.data_start:caf.data_end].to_owned()
  @format_encode.aifc_mux_compressed(
    payload, caf.rate, caf.channels, "ima4", 4, packet_bytes,
  )
}
