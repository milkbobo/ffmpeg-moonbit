///|
/// Apple Lossless (ALAC) decoding from Core Audio Format (CAF) files. The
/// CAF container carries the ALAC magic cookie (`kuki` chunk) and packet
/// table (`pakt` chunk); the decoder itself is the pinned restricted port.

///|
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
/// Decode a CAF file containing an ALAC track to WAV at the coded rate,
/// channels and depth. The `kuki` magic cookie is normalized to the ALAC
/// atom, packet sizes come from the `pakt` packet table (or a constant
/// `bytesPerPacket`), and 16-bit streams become 16-bit WAV while wider
/// streams keep FFmpeg's left-justified 32-bit output.
pub fn caf_alac_to_wav(data : Bytes) -> Bytes raise {
  guard data.length() >= 8 && data[0:4] == b"caff"[:] else {
    fail("restricted: not a CAF file")
  }
  let mut pos = 8
  let mut rate = 0
  let mut channels = 0
  let mut bytes_per_packet = 0
  let mut frames_per_packet = 0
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
      let codec_tag = caf_le32(data, body + 8)
      bytes_per_packet = caf_be32(data, body + 16)
      frames_per_packet = caf_be32(data, body + 20)
      channels = caf_be32(data, body + 24)
      guard codec_tag == 0x63616C61 else { // MKTAG('a','l','a','c') little-endian
        fail("restricted: CAF audio is not ALAC")
      }
      saw_desc = true
    } else if tag == b"kuki"[:] {
      cookie = Some(caf_alac_extradata(data, body, size))
    } else if tag == b"pakt"[:] {
      guard size >= 24 else { fail("restricted: truncated CAF pakt chunk") }
      let num_packets = caf_be64(data, body)
      guard num_packets >= 0L && num_packets <= 1048576L else {
        fail("restricted: invalid CAF packet count")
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
    fail("restricted: CAF ALAC has invalid rate/channels")
  }
  guard cookie is Some(cookie_bytes) else {
    fail("restricted: CAF ALAC has no magic cookie")
  }
  guard data_start >= 0 && data_end >= data_start else {
    fail("restricted: CAF ALAC has no data chunk")
  }
  let decoder = require(@audio_decode.alac_decoder_new(cookie_bytes))
  let samples : Array[Int32] = []
  let mut at = data_start
  if !packet_sizes.is_empty() {
    for packet_size in packet_sizes {
      guard packet_size > 0 && at + packet_size <= data_end else {
        fail("restricted: CAF ALAC packet exceeds data chunk")
      }
      let frame = require(
        decoder.decode_frame(data[at:at + packet_size].to_owned()),
      )
      samples.append(frame.samples)
      at += packet_size
    }
  } else if bytes_per_packet > 0 {
    while at + bytes_per_packet <= data_end {
      let frame = require(
        decoder.decode_frame(data[at:at + bytes_per_packet].to_owned()),
      )
      samples.append(frame.samples)
      at += bytes_per_packet
    }
  } else {
    fail("restricted: CAF ALAC has no packet table")
  }
  guard !samples.is_empty() else { fail("restricted: CAF ALAC has no samples") }
  let sample_bits = cookie_bytes[17].to_int()
  let wav_bits = if sample_bits > 16 { 32 } else { 16 }
  acw_wav_from_samples(samples, wav_bits, rate, channels)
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