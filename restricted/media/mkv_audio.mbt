///|
/// Matroska/WebM audio track decoding for FLAC, Vorbis and MP3
/// (`A_FLAC`, `A_VORBIS`, `A_MPEG/L3`). Reuses the EBML element, track and
/// block parser in `mkv_alac.mbt` and the restricted audio decoders.

///|
/// Locate the Segment, parse its Tracks and Clusters, and return the first
/// audio track together with the block payloads that belong to it.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mkv_audio_track_and_frames(
  data : Bytes,
) -> (MkvAlacTrack, Array[Bytes]) raise {
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else { fail("restricted: unknown-size element before Segment") }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else { fail("restricted: Matroska file has no Segment") }
  let track = MkvAlacTrack::{
    track_number: 0,
    codec_id: "",
    codec_private: Bytes::from_array([]),
    channels: 0,
    sample_rate: 0,
    bits: 0,
  }
  let frames : Array[(Int, Bytes)] = []
  mkv_parse_segment(data, seg_start, seg_end, track, frames)
  guard track.track_number > 0 && track.codec_id != "" else {
    fail("restricted: Matroska file has no audio track")
  }
  let selected : Array[Bytes] = []
  for (track_no, frame) in frames {
    if track_no == track.track_number {
      selected.push(frame)
    }
  }
  (track, selected)
}

///|
/// Decode the FLAC audio track of a Matroska/WebM file (`A_FLAC`) to WAV.
/// The CodecPrivate block (`fLaC` + metadata, or a bare 34-byte STREAMINFO)
/// is reassembled in front of the track's FLAC frame blocks and decoded
/// through the native FLAC path, keeping the stream's sample rate, channels
/// and bit depth.
pub fn mkv_flac_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_FLAC" else {
    fail("restricted: Matroska file has no FLAC track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska FLAC track has no frames")
  }
  let joined : Array[Byte] = mkv_flac_header(track).to_array()
  for frame in frames {
    joined.append(frame.to_array())
  }
  flac_to_wav(Bytes::from_array(joined))
}

///|
/// Decode the MP3 audio track of a Matroska/WebM file (`A_MPEG/L3`) to
/// signed 16-bit WAV. The block payloads are concatenated into an MPEG
/// audio stream and decoded through the raw MPEG audio path (Xing/Info
/// frames are skipped by `av_mp3_open`).
pub fn mkv_mp3_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_MPEG/L3" else {
    fail("restricted: Matroska file has no MP3 track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska MP3 track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  mpeg_audio_to_wav(Bytes::from_array(joined))
}

///|
/// Locate the Matroska Speex track (`A_MS/ACM`, WAVEFORMATEX tag `0xA109`)
/// and validate its 18-byte WAVEFORMATEX plus 80-byte Speex header, returning
/// the header, stream parameters, samples per packet and block payloads.
fn mkv_speex_parts(data : Bytes) -> (Bytes, Int, Int, Int, Array[Bytes]) raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_MS/ACM" else {
    fail("restricted: Matroska file has no Speex track")
  }
  let cp = track.codec_private
  guard cp.length() >= 18 + 80 else {
    fail("restricted: invalid Matroska Speex codec private")
  }
  let tag = cp[0].to_int() | (cp[1].to_int() << 8)
  guard tag == 0xA109 else {
    fail("restricted: Matroska A_MS/ACM track is not Speex")
  }
  let channels = cp[2].to_int() | (cp[3].to_int() << 8)
  let rate = cp[4].to_int() |
    (cp[5].to_int() << 8) |
    (cp[6].to_int() << 16) |
    (cp[7].to_int() << 24)
  let cb_size = cp[16].to_int() | (cp[17].to_int() << 8)
  guard channels > 0 && rate > 0 && cb_size >= 80 else {
    fail("restricted: invalid Matroska Speex format parameters")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska Speex track has no frames")
  }
  let header = cp[18:18 + 80].to_owned()
  let frame_size = mkv_wv_u32(header, 56)
  let frames_per_packet = mkv_wv_u32(header, 64)
  let multiplier = if frames_per_packet > 0 {
    frames_per_packet.to_int64()
  } else {
    1L
  }
  guard frame_size > 0 &&
    frames_per_packet >= 0 &&
    frame_size.to_int64() * multiplier <= 0x7fffffffL else {
    fail("restricted: invalid Matroska Speex packet size")
  }
  let samples_per_packet = if frames_per_packet > 0 {
    frame_size * frames_per_packet
  } else {
    frame_size
  }
  (header, channels, rate, samples_per_packet, frames)
}

///|
/// Decode the Speex track of a Matroska/WebM file (`A_MS/ACM` with the
/// Speex WAVEFORMATEX tag `0xA109`) to signed 16-bit WAV. The CodecPrivate
/// holds an 18-byte WAVEFORMATEX followed by the 80-byte Speex header.
pub fn mkv_speex_to_wav(data : Bytes) -> Bytes raise {
  let (header, channels, rate, _samples_per_packet, frames) = mkv_speex_parts(
    data,
  )
  let decoder = require(
    @audio_decode.speex_decoder_new(Some(header), rate, channels),
  )
  let planes : Array[Array[Double]] = []
  for _ in 0..<channels {
    planes.push([])
  }
  for frame in frames {
    let rows = require(decoder.decode_packet(frame))
    guard rows.length() == channels else {
      fail("restricted: inconsistent Speex channel data")
    }
    for ch in 0..<channels {
      planes[ch].append(rows[ch])
    }
  }
  speex_planes_to_wav(planes, channels, rate)
}

///|
/// Decode the WMA v1/v2 track of a Matroska/WebM file (`A_MS/ACM` with a
/// WAVEFORMATEX tag `0x0160`/`0x0161` and codec extradata in CodecPrivate)
/// to signed 16-bit WAV, matching the xWMA decode path.
pub fn mkv_wma_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_MS/ACM" else {
    fail("restricted: Matroska file has no WMA track")
  }
  let cp = track.codec_private
  guard cp.length() >= 18 else {
    fail("restricted: invalid Matroska WMA codec private")
  }
  let tag = cp[0].to_int() | (cp[1].to_int() << 8)
  let version = if tag == 0x0160 {
    1
  } else if tag == 0x0161 {
    2
  } else {
    fail("restricted: Matroska A_MS/ACM track is not WMA v1/v2")
  }
  let channels = cp[2].to_int() | (cp[3].to_int() << 8)
  let rate = cp[4].to_int() |
    (cp[5].to_int() << 8) |
    (cp[6].to_int() << 16) |
    (cp[7].to_int() << 24)
  let avg = cp[8].to_int() |
    (cp[9].to_int() << 8) |
    (cp[10].to_int() << 16) |
    (cp[11].to_int() << 24)
  let block_align = cp[12].to_int() | (cp[13].to_int() << 8)
  let cb = cp[16].to_int() | (cp[17].to_int() << 8)
  guard channels > 0 && rate > 0 && avg > 0 && block_align > 0 &&
    cp.length() >= 18 + cb else {
    fail("restricted: invalid Matroska WMA format parameters")
  }
  let extra = cp[18:18 + cb].to_owned()
  let offset = if version == 1 {
    2
  } else {
    4
  }
  let flags2 = if extra.length() >= offset + 2 {
    extra[offset].to_int() | (extra[offset + 1].to_int() << 8)
  } else {
    0
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska WMA track has no frames")
  }
  let decoder = require(
    @audio_decode.wma_decoder_new(
      version,
      rate,
      channels,
      avg * 8,
      block_align,
      flags2,
    ),
  )
  let planes : Array[Array[Double]] = []
  for _ in 0..<channels {
    planes.push([])
  }
  for frame in frames {
    let rows = require(decoder.decode_packet(frame))
    guard rows.length() == channels else {
      fail("restricted: inconsistent WMA channel data")
    }
    for ch in 0..<channels {
      planes[ch].append(rows[ch])
    }
  }
  let n = planes[0].length()
  guard n > 0 else {
    fail("restricted: Matroska WMA has no presentation samples")
  }
  xwma_rows_to_wav(planes, n, channels, rate)
}

///|
/// Decode the MPEG audio track of a Matroska/WebM file (`A_MPEG/L1`
/// MP1, `A_MPEG/L2` MP2 or `A_MPEG/L3` MP3) to signed 16-bit WAV.
pub fn mkv_mpeg_audio_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_MPEG/L1" ||
    track.codec_id == "A_MPEG/L2" ||
    track.codec_id == "A_MPEG/L3" else {
    fail("restricted: Matroska file has no MPEG audio track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska MPEG audio track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  mpeg_audio_to_wav(Bytes::from_array(joined))
}

///|
/// Read one Xiph-lacing size (a run of 255 bytes plus a final byte < 255).
fn mkv_xiph_lace_size(data : Bytes, start : Int) -> (Int, Int) raise {
  let mut pos = start
  let mut total = 0
  while true {
    guard pos < data.length() else {
      fail("restricted: truncated Matroska Xiph lacing")
    }
    let b = data[pos].to_int()
    pos += 1
    total += b
    if b < 255 {
      break
    }
  }
  (total, pos)
}

///|
/// Split an A_VORBIS CodecPrivate into the identification, comment and setup
/// headers. The CodecPrivate is `2`, Xiph-laced sizes for identification and
/// comment, then the three header packets.
fn mkv_vorbis_headers(codec_private : Bytes) -> (Bytes, Bytes, Bytes) raise {
  guard codec_private.length() >= 4 && codec_private[0].to_int() == 2 else {
    fail("restricted: invalid Matroska Vorbis codec private")
  }
  let (id_len, p1) = mkv_xiph_lace_size(codec_private, 1)
  let (comment_len, p2) = mkv_xiph_lace_size(codec_private, p1)
  guard id_len > 0 && p2 + id_len <= codec_private.length() else {
    fail("restricted: truncated Matroska Vorbis headers")
  }
  let setup_start = p2 + id_len + comment_len
  guard setup_start < codec_private.length() else {
    fail("restricted: missing Matroska Vorbis setup header")
  }
  (
    codec_private[p2:p2 + id_len].to_owned(),
    codec_private[p2 + id_len:setup_start].to_owned(),
    codec_private[setup_start:codec_private.length()].to_owned(),
  )
}

///|
/// Decode the Vorbis audio track of a Matroska/WebM file (`A_VORBIS`) to
/// signed 16-bit WAV. The Xiph-laced CodecPrivate supplies the
/// identification and setup headers; every block payload is fed to the
/// stateful Vorbis decoder. Matroska has no Ogg granule, so the final
/// packet is not end-trimmed (matching FFmpeg's Matroska Vorbis decode).
pub fn mkv_vorbis_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_VORBIS" else {
    fail("restricted: Matroska file has no Vorbis track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska Vorbis track has no frames")
  }
  let (id_header, _comment_header, setup_header) = mkv_vorbis_headers(
    track.codec_private,
  )
  let decoder = require(
    @audio_decode.vorbis_decoder_new(id_header, setup_header),
  )
  let planes = require(decoder.decode_stream(frames))
  let mut channels = track.channels
  let mut sample_rate = track.sample_rate
  if (channels <= 0 || sample_rate <= 0) && id_header.length() >= 16 {
    if channels <= 0 {
      channels = id_header[11].to_int()
    }
    if sample_rate <= 0 {
      sample_rate = id_header[12].to_int() |
        (id_header[13].to_int() << 8) |
        (id_header[14].to_int() << 16) |
        (id_header[15].to_int() << 24)
    }
  }
  guard channels > 0 && sample_rate > 0 else {
    fail("restricted: Matroska Vorbis stream parameters are invalid")
  }
  vorbis_planes_to_wav(planes, channels, sample_rate)
}

///|
/// Decode a PCM audio track of a Matroska/WebM file (`A_PCM/INT/LIT`,
/// `A_PCM/INT/BIG` or `A_PCM/FLOAT/IEEE`) to WAV at its native channel count,
/// sample rate and bit depth. Integer depths are 8, 16, 24 and 32 bits (8-bit
/// little-endian is unsigned as in FFmpeg); float depths are 32 and 64 bits
/// little-endian and produce IEEE-float WAV.
pub fn mkv_pcm_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  let codec_id = track.codec_id
  let is_float = codec_id == "A_PCM/FLOAT/IEEE"
  let little = codec_id == "A_PCM/INT/LIT"
  guard is_float || little || codec_id == "A_PCM/INT/BIG" else {
    fail("restricted: Matroska file has no PCM track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska PCM track has no frames")
  }
  guard track.channels > 0 && track.sample_rate > 0 else {
    fail("restricted: Matroska PCM stream parameters are invalid")
  }
  let bits = track.bits
  if is_float {
    guard bits == 32 || bits == 64 else {
      fail("restricted: Matroska float PCM bit depth must be 32/64 bits")
    }
  } else {
    guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
      fail("restricted: Matroska PCM bit depth must be 8/16/24/32 bits")
    }
    guard bits != 8 || little else {
      fail("restricted: 8-bit Matroska PCM must be little-endian")
    }
  }
  let width = bits / 8
  let raw_list : Array[Byte] = []
  for frame in frames {
    raw_list.append(frame.to_array())
  }
  let stride = track.channels * width
  guard raw_list.length() > 0 && raw_list.length() % stride == 0 else {
    fail("restricted: Matroska PCM track has incomplete samples")
  }
  let raw = Bytes::from_array(raw_list)
  if is_float {
    return if bits == 32 {
      acw_float_wav_from_bits(raw, false, track.sample_rate, track.channels)
    } else {
      acw_float64_wav_from_bits(raw, false, track.sample_rate, track.channels)
    }
  }
  let count = raw_list.length() / width
  let samples : Array[Int32] = Array(capacity=count)
  for i in 0..<count {
    let at = i * width
    if bits == 8 {
      samples.push(raw_list[at].to_int() - 128)
    } else {
      let mut v = 0
      if little {
        for j in 0..<width {
          v = v | (raw_list[at + j].to_int() << (8 * j))
        }
      } else {
        for j in 0..<width {
          v = (v << 8) | raw_list[at + j].to_int()
        }
      }
      let shift = 32 - 8 * width
      samples.push(v << shift >> shift)
    }
  }
  acw_wav_from_samples(samples, bits, track.sample_rate, track.channels)
}

///|
/// Extract the PCM audio track of a Matroska/WebM file (`A_PCM/INT/LIT`,
/// `A_PCM/INT/BIG` or `A_PCM/FLOAT/IEEE`) as a Core Audio Format LPCM file
/// without re-encoding: little/big-endian signed integer PCM keeps its
/// samples with the matching CAF endianness flag, unsigned 8-bit little
/// samples become signed 8-bit CAF samples, and IEEE float32/float64 stays
/// little-endian float LPCM.
pub fn mkv_pcm_to_caf(data : Bytes) -> Bytes raise {
  let (rate, channels, bits, is_float, little, raw) = mkv_pcm_parts(data)
  let flags = if is_float {
    3
  } else if little {
    2
  } else {
    0
  }
  let converted = if !is_float && bits == 8 {
    let out : Array[Byte] = Array(capacity=raw.length())
    for b in raw {
      out.push((b.to_int() ^ 0x80).to_byte())
    }
    Bytes::from_array(out)
  } else {
    raw
  }
  caf_lpcm_document(rate, channels, bits, flags, converted)
}

///|
/// Parse a Matroska PCM track (`A_PCM/INT/LIT`, `A_PCM/INT/BIG` or
/// `A_PCM/FLOAT/IEEE`) into its parameters and concatenated sample payload,
/// rejecting non-PCM tracks, unsupported bit depths and incomplete samples.
fn mkv_pcm_parts(
  data : Bytes,
) -> (Int, Int, Int, Bool, Bool, Bytes) raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  let codec_id = track.codec_id
  let is_float = codec_id == "A_PCM/FLOAT/IEEE"
  let little = codec_id == "A_PCM/INT/LIT"
  guard is_float || little || codec_id == "A_PCM/INT/BIG" else {
    fail("restricted: Matroska file has no PCM track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska PCM track has no frames")
  }
  guard track.channels > 0 && track.sample_rate > 0 else {
    fail("restricted: Matroska PCM stream parameters are invalid")
  }
  let bits = track.bits
  if is_float {
    guard bits == 32 || bits == 64 else {
      fail("restricted: Matroska float PCM bit depth must be 32/64 bits")
    }
  } else {
    guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
      fail("restricted: Matroska PCM bit depth must be 8/16/24/32 bits")
    }
    guard bits != 8 || little else {
      fail("restricted: 8-bit Matroska PCM must be little-endian")
    }
  }
  let width = bits / 8
  let raw_list : Array[Byte] = []
  for frame in frames {
    raw_list.append(frame.to_array())
  }
  let stride = track.channels * width
  guard raw_list.length() > 0 && raw_list.length() % stride == 0 else {
    fail("restricted: Matroska PCM track has incomplete samples")
  }
  (
    track.sample_rate,
    track.channels,
    bits,
    is_float,
    little,
    Bytes::from_array(raw_list),
  )
}

///|
/// Extract the PCM audio track of a Matroska/WebM file (`A_PCM/INT/LIT`,
/// `A_PCM/INT/BIG` or `A_PCM/FLOAT/IEEE`) as a complete QuickTime MOV file
/// without re-encoding: mono/stereo integer 8/16/24/32-bit and IEEE
/// float32/float64 samples are written into the matching MOV PCM sample
/// entry (`raw `, `sowt`/`twos`, `in24`/`in32`, `fl32`/`fl64`).
pub fn mkv_pcm_to_mov(data : Bytes) -> Bytes raise {
  let (rate, channels, bits, is_float, little, raw) = mkv_pcm_parts(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: Matroska PCM to MOV supports mono or stereo")
  }
  let sample_bytes = bits / 8
  let frame_bytes = channels * sample_bytes
  let (format, converted) = if is_float {
    let format = if bits == 32 { "fl32" } else { "fl64" }
    (format, mov_reverse_sample_bytes(raw, sample_bytes))
  } else if bits == 8 {
    ("raw ", raw)
  } else if bits == 16 {
    (if little { "sowt" } else { "twos" }, raw)
  } else {
    let format = if bits == 24 { "in24" } else { "in32" }
    let converted = if little {
      mov_reverse_sample_bytes(raw, sample_bytes)
    } else {
      raw
    }
    (format, converted)
  }
  let total_frames = (converted.length() / frame_bytes).to_int64()
  @format_encode.mp4_pcm_document(
    format, channels, rate, frame_bytes, total_frames, converted,
  )
}

///|
/// Extract the PCM audio track of a Matroska/WebM file (`A_PCM/INT/LIT`,
/// `A_PCM/INT/BIG` or `A_PCM/FLOAT/IEEE`) as an AIFF file (8/16/24/32-bit
/// signed big-endian PCM) or AIFF-C `fl32`/`fl64` for IEEE-float tracks,
/// preserving sample values without re-encoding.
pub fn mkv_pcm_to_aiff(data : Bytes) -> Bytes raise {
  wav_to_aiff(mkv_pcm_to_wav(data))
}
///|
fn mkv_tta_push_le16(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
fn mkv_tta_push_le32(out : Array[Byte], v : Int) -> Unit {
  for i in 0..<4 {
    out.push(((v >> (8 * i)) & 0xff).to_byte())
  }
}

///|
///|
/// Locate the Matroska TTA track, validate its parameters and frame count
/// against the container duration, and return the track, frames and total
/// sample count shared by the WAV decoder and native TTA extractor.
fn mkv_tta_parts(data : Bytes) -> (MkvAlacTrack, Array[Bytes], Int) raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_TTA1" else {
    fail("restricted: Matroska file has no TTA track")
  }
  guard !frames.is_empty() && track.channels > 0 && track.sample_rate > 0 &&
    (track.bits == 8 || track.bits == 16 || track.bits == 24) else {
    fail("restricted: invalid Matroska TTA track")
  }
  let rate = track.sample_rate
  let duration = mkv_probe_duration_seconds(data)
  guard duration > 0.0 else {
    fail("restricted: Matroska TTA track has no duration")
  }
  let total64 = (duration * rate.to_double() + 0.5).to_int64()
  guard total64 > 0L && total64 <= 0xffffffffL else {
    fail("restricted: invalid Matroska TTA duration")
  }
  let total_samples = total64.to_int()
  let frame_samples = 256 * rate / 245
  let frame_count = frames.length()
  guard total_samples > (frame_count - 1) * frame_samples &&
    total_samples <= frame_count * frame_samples else {
    fail("restricted: Matroska TTA duration does not match frame count")
  }
  (track, frames, total_samples)
}

///|
/// Decode the TTA audio track of a Matroska/WebM file (`A_TTA1`) to WAV.
/// Matroska stores one TTA frame per block without CodecPrivate; like FFmpeg,
/// the TTA1 header is synthesized from the track parameters and the container
/// duration. 8- and 16-bit streams produce 8/16-bit WAV; 24-bit streams
/// produce left-justified 32-bit WAV.
pub fn mkv_tta_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames, total_samples) = mkv_tta_parts(data)
  let rate = track.sample_rate
  let hdr : Array[Byte] = []
  for b in b"TTA1" {
    hdr.push(b)
  }
  mkv_tta_push_le16(hdr, 1)
  mkv_tta_push_le16(hdr, track.channels)
  mkv_tta_push_le16(hdr, track.bits)
  mkv_tta_push_le32(hdr, rate)
  mkv_tta_push_le32(hdr, total_samples)
  for _ in 0..<4 {
    hdr.push(b'\x00')
  }
  let header = require(@audio_decode.tta_parse_header(Bytes::from_array(hdr)))
  let samples : Array[Int32] = []
  let frame_step = header.frame_samples.to_int64()
  for i, frame in frames {
    let pts = i.to_int64() * frame_step
    let decoded = require(header.decode_frame(frame, pts))
    samples.append(decoded.samples)
  }
  guard !samples.is_empty() else {
    fail("restricted: Matroska TTA track has no samples")
  }
  let wav_bits = if track.bits == 8 {
    8
  } else if track.bits == 16 {
    16
  } else {
    32
  }
  acw_wav_from_samples(samples, wav_bits, rate, track.channels)
}

///|
fn mkv_wv_u16(data : Bytes, off : Int) -> Int {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn mkv_wv_u32(data : Bytes, off : Int) -> Int {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
priv struct MkvWvBlock {
  samples : Int
  flags : Int
  crc : Int
  data : Bytes
}

///|
/// Split one Matroska WavPack packet into its stripped blocks, following
/// FFmpeg's `matroska_parse_wavpack`: 4-byte sample count followed by
/// `flags`, `crc`, optional block size (multiblock) and block payload.
fn mkv_wavpack_parse_payload(payload : Bytes) -> Array[MkvWvBlock] raise {
  guard payload.length() >= 12 else {
    fail("restricted: truncated Matroska WavPack packet")
  }
  let samples = mkv_wv_u32(payload, 0)
  guard samples > 0 else {
    fail("restricted: invalid Matroska WavPack sample count")
  }
  let blocks : Array[MkvWvBlock] = []
  let mut pos = 4
  while pos < payload.length() {
    guard pos + 8 <= payload.length() else {
      fail("restricted: truncated Matroska WavPack block header")
    }
    let flags = mkv_wv_u32(payload, pos)
    let crc = mkv_wv_u32(payload, pos + 4)
    pos += 8
    let multiblock = (flags & 0x1800) != 0x1800
    let blocksize = if multiblock {
      guard pos + 4 <= payload.length() else {
        fail("restricted: truncated Matroska WavPack block size")
      }
      let size = mkv_wv_u32(payload, pos)
      pos += 4
      size
    } else {
      payload.length() - pos
    }
    guard blocksize > 0 && blocksize <= payload.length() - pos else {
      fail("restricted: invalid Matroska WavPack block size")
    }
    blocks.push({
      samples,
      flags,
      crc,
      data: payload[pos:pos + blocksize].to_owned(),
    })
    pos += blocksize
  }
  guard !blocks.is_empty() else {
    fail("restricted: Matroska WavPack packet has no blocks")
  }
  blocks
}

///|
/// Decode the WavPack audio track of a Matroska/WebM file (`A_WAVPACK4`).
/// Each block is a stripped WavPack block (sample count, flags, CRC and
/// payload); the full 32-byte `wvpk` headers are reconstructed exactly as
/// FFmpeg's Matroska demuxer does, using the 16-bit version from
/// CodecPrivate, then decoded through the native WavPack path. 16-bit
/// streams produce 16-bit WAV; 24/32-bit streams produce left-justified
/// 32-bit WAV.
pub fn mkv_wavpack_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_WAVPACK4" else {
    fail("restricted: Matroska file has no WavPack track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska WavPack track has no frames")
  }
  let out = mkv_wavpack_stream(track, frames)
  let audio = require(@audio_decode.ff_wavpack_decode(out))
  guard (track.sample_rate == 0 || audio.sample_rate == track.sample_rate) &&
    (track.channels == 0 || audio.channels == track.channels) else {
    fail("restricted: Matroska WavPack track parameters disagree with stream")
  }
  let wav_bits = if audio.bits > 16 { 32 } else { 16 }
  acw_wav_from_samples(audio.samples, wav_bits, audio.sample_rate, audio.channels)
}

///|
/// Rebuild the native `fLaC` header from a Matroska FLAC track's CodecPrivate:
/// either a complete `fLaC` header or a bare 34-byte STREAMINFO payload.
fn mkv_flac_header(track : MkvAlacTrack) -> Bytes raise {
  if track.codec_private.has_prefix(b"fLaC") {
    track.codec_private
  } else if track.codec_private.length() >= 34 {
    let out : Array[Byte] = []
    for b in b"fLaC" {
      out.push(b)
    }
    out.push(b'\x80')
    out.push(b'\x00')
    out.push(b'\x00')
    out.push(b'\x22')
    for i in 0..<34 {
      out.push(track.codec_private[i])
    }
    Bytes::from_array(out)
  } else {
    fail("restricted: Matroska FLAC codec private is invalid")
  }
}

///|
/// Extract the FLAC audio track of a Matroska/WebM file (`A_FLAC`) as a
/// native `fLaC` stream without re-encoding: the CodecPrivate header is
/// followed by every track block verbatim.
pub fn mkv_flac_to_flac(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_FLAC" else {
    fail("restricted: Matroska file has no FLAC track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska FLAC track has no frames")
  }
  let joined : Array[Byte] = mkv_flac_header(track).to_array()
  for frame in frames {
    joined.append(frame.to_array())
  }
  Bytes::from_array(joined)
}

///|
/// Extract the FLAC track (`A_FLAC`) of a Matroska/WebM file as an Ogg FLAC
/// stream without re-encoding: the native FLAC stream rebuilt from the track
/// CodecPrivate header and block frames is wrapped into Ogg FLAC pages.
pub fn mkv_flac_to_ogg_flac(data : Bytes) -> Bytes raise {
  flac_to_ogg_flac(mkv_flac_to_flac(data))
}

///|
/// Extract the FLAC track (`A_FLAC`) of a Matroska/WebM file as a complete
/// QuickTime MOV file with one FLAC audio track without re-encoding: the
/// native FLAC stream rebuilt from the track CodecPrivate header and block
/// frames is wrapped by `flac_to_mov`.
pub fn mkv_flac_to_mov(data : Bytes) -> Bytes raise {
  flac_to_mov(mkv_flac_to_flac(data))
}

///|
/// Extract the Vorbis audio track of a Matroska/WebM file (`A_VORBIS`) as an
/// Ogg Vorbis stream without re-encoding. The Xiph-laced CodecPrivate headers
/// are written verbatim (identification, comment and setup) and every block
/// payload becomes an Ogg packet whose duration is parsed from the Vorbis
/// mode table.
pub fn mkv_vorbis_to_ogg(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_VORBIS" else {
    fail("restricted: Matroska file has no Vorbis track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska Vorbis track has no frames")
  }
  let (id_header, comment_header, setup_header) = mkv_vorbis_headers(
    track.codec_private,
  )
  let durations = require(
    @format_decode.ogg_vorbis_packet_durations(id_header, setup_header, frames),
  )
  let mux = require(
    @format_encode.ogg_vorbis_muxer_new(
      id_header,
      comment_header,
      setup_header,
      preserve_comment=true,
    ),
  )
  for i, packet in frames {
    let duration = durations[i]
    guard duration > 0 else {
      fail("restricted: Matroska Vorbis packet has an invalid duration")
    }
    mux.write_packet(packet, duration)
  }
  mux.finish()
}

///|
/// Rebuild the native WavPack stream from the stripped blocks of a Matroska
/// `A_WAVPACK4` track: every block gets the full 32-byte `wvpk` header using
/// the 16-bit version from CodecPrivate and incremental block indices.
fn mkv_wavpack_stream(
  track : MkvAlacTrack,
  frames : Array[Bytes],
) -> Bytes raise {
  let version = if track.codec_private.length() >= 2 {
    mkv_wv_u16(track.codec_private, 0)
  } else {
    0x410
  }
  let blocks : Array[MkvWvBlock] = []
  let mut total_samples = 0
  for frame in frames {
    let parsed = mkv_wavpack_parse_payload(frame)
    total_samples += parsed[0].samples
    guard total_samples <= 0x7fffffff else {
      fail("restricted: Matroska WavPack sample count overflows")
    }
    blocks.append(parsed)
  }
  let out : Array[Byte] = []
  let mut block_index = 0
  for block in blocks {
    for b in b"wvpk" {
      out.push(b)
    }
    mkv_tta_push_le32(out, block.data.length() + 24)
    mkv_tta_push_le16(out, version)
    mkv_tta_push_le16(out, 0)
    mkv_tta_push_le32(out, total_samples)
    mkv_tta_push_le32(out, block_index)
    mkv_tta_push_le32(out, block.samples)
    mkv_tta_push_le32(out, block.flags)
    mkv_tta_push_le32(out, block.crc)
    out.append(block.data.to_array())
    block_index += block.samples
  }
  Bytes::from_array(out)
}

///|
/// Extract the WavPack audio track of a Matroska/WebM file (`A_WAVPACK4`) as
/// a native `.wv` stream without re-encoding: each stripped block is restored
/// with its full `wvpk` header and the blocks are written in order.
pub fn mkv_wavpack_to_wavpack(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_WAVPACK4" else {
    fail("restricted: Matroska file has no WavPack track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska WavPack track has no frames")
  }
  mkv_wavpack_stream(track, frames)
}

///|
/// Append a native TTA section (payload followed by its little-endian CRC32).
fn mkv_tta_append_section(out : Array[Byte], payload : Bytes) -> Unit {
  for b in payload {
    out.push(b)
  }
  let crc = @shared.tta_crc32(payload)
  for i in 0..<4 {
    out.push(((crc >> (8 * i)) & 0xffU).to_byte())
  }
}

///|
/// Extract the TTA audio track of a Matroska/WebM file (`A_TTA1`) as a
/// complete native TTA1 file without re-encoding: synthesized header with
/// CRC, frame-size seek table with CRC, then every stored frame verbatim.
pub fn mkv_tta_to_tta(data : Bytes) -> Bytes raise {
  let (track, frames, total_samples) = mkv_tta_parts(data)
  let header : Array[Byte] = []
  for b in b"TTA1" {
    header.push(b)
  }
  mkv_tta_push_le16(header, 1)
  mkv_tta_push_le16(header, track.channels)
  mkv_tta_push_le16(header, track.bits)
  mkv_tta_push_le32(header, track.sample_rate)
  mkv_tta_push_le32(header, total_samples)
  let seek : Array[Byte] = []
  for frame in frames {
    mkv_tta_push_le32(seek, frame.length())
  }
  let out : Array[Byte] = []
  mkv_tta_append_section(out, Bytes::from_array(header))
  mkv_tta_append_section(out, Bytes::from_array(seek))
  for frame in frames {
    out.append(frame.to_array())
  }
  Bytes::from_array(out)
}

///|
/// Extract the MPEG audio track (`A_MPEG/L1`, `A_MPEG/L2` or `A_MPEG/L3`)
/// of a Matroska/WebM file as a raw MPEG audio elementary stream without
/// re-encoding: the block payloads are concatenated in order.
pub fn mkv_mpeg_audio_to_raw(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_MPEG/L1" ||
    track.codec_id == "A_MPEG/L2" ||
    track.codec_id == "A_MPEG/L3" else {
    fail("restricted: Matroska file has no MPEG audio track")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska MPEG audio track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  Bytes::from_array(joined)
}

///|
/// Extract the Speex track of a Matroska/WebM file (`A_MS/ACM`) as an Ogg
/// Speex stream without re-encoding: the Speex header from CodecPrivate is
/// written as the BOS identification packet, an empty Vorbis comment packet
/// is synthesized (Matroska stores no comment header), and every block is
/// written as an Ogg packet with granules advancing by the header's frame
/// size and frames-per-packet; the final granule uses the container duration
/// (bounded by the packet total) when available.
pub fn mkv_speex_to_ogg(data : Bytes) -> Bytes raise {
  let (header, _channels, rate, samples_per_packet, frames) = mkv_speex_parts(
    data,
  )
  let count = frames.length()
  let raw_total = samples_per_packet.to_int64() * count.to_int64()
  let min_total = (count - 1).to_int64() * samples_per_packet.to_int64() + 1L
  let duration = mkv_probe_duration_seconds(data) catch { _ => 0.0 }
  let from_duration = if duration > 0.0 {
    (duration * rate.to_double() + 0.5).to_int64()
  } else {
    0L
  }
  let total_samples = if from_duration >= min_total &&
    from_duration <= raw_total {
    from_duration.to_int()
  } else {
    raw_total.to_int()
  }
  let out : Array[Byte] = []
  let comment = Bytes::from_array(
    @format_shared.vorbis_comment_body("moonbit", []),
  )
  let serial = 0x53504558
  @format_encode.ogg_write_page(out, serial, 0, 2, 0L, header)
  let mut seq = 1
  seq = @format_encode.ogg_write_packet_pages(out, serial, seq, 0L, comment, false)
  for i, frame in frames {
    let last = i + 1 == count
    let granule = if last {
      total_samples.to_int64()
    } else {
      (i + 1).to_int64() * samples_per_packet.to_int64()
    }
    seq = @format_encode.ogg_write_packet_pages(
      out,
      serial,
      seq,
      granule,
      frame,
      last,
    )
  }
  Bytes::from_array(out)
}

///|
/// Parse the WAVEFORMATEX in an `A_MS/ACM` Matroska track's CodecPrivate
/// and return its tag, stream parameters, codec extradata and block payloads.
fn mkv_acm_parts(
  data : Bytes,
) -> (Int32, Int32, Int32, Int32, Int32, Int32, Bytes, Array[Bytes]) raise {
  let (track, frames) = mkv_audio_track_and_frames(data)
  guard track.codec_id == "A_MS/ACM" else {
    fail("restricted: Matroska file has no A_MS/ACM audio track")
  }
  let cp = track.codec_private
  guard cp.length() >= 18 else {
    fail("restricted: invalid Matroska A_MS/ACM codec private")
  }
  let u16 = (off : Int32) => cp[off].to_int() | (cp[off + 1].to_int() << 8)
  let u32 = (off : Int32) => u16(off) | (u16(off + 2) << 16)
  let tag = u16(0)
  let channels = u16(2)
  let rate = u32(4)
  let avg = u32(8)
  let block_align = u16(12)
  let bits = u16(14)
  let cb = u16(16)
  guard channels > 0 && rate > 0 && block_align > 0 && cp.length() >= 18 + cb else {
    fail("restricted: invalid Matroska A_MS/ACM format parameters")
  }
  let extra = cp[18:18 + cb].to_owned()
  (tag, channels, rate, avg, block_align, bits, extra, frames)
}

///|
/// Decode the G.711 A-law track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x0006`) to signed 16-bit WAV at the track's rate and
/// channel count.
pub fn mkv_alaw_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, _block_align, bits, _extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x0006 else {
    fail("restricted: Matroska A_MS/ACM track is not G.711 A-law")
  }
  guard bits == 8 else {
    fail("restricted: Matroska A-law track is not 8-bit")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska A-law track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  acw_wav_from_samples(
    @audio_decode.pcm_alaw_decode(Bytes::from_array(joined)),
    16,
    rate,
    channels,
  )
}

///|
/// Decode the G.711 mu-law track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x0007`) to signed 16-bit WAV.
pub fn mkv_mulaw_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, _block_align, bits, _extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x0007 else {
    fail("restricted: Matroska A_MS/ACM track is not G.711 mu-law")
  }
  guard bits == 8 else {
    fail("restricted: Matroska mu-law track is not 8-bit")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska mu-law track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  acw_wav_from_samples(
    @audio_decode.pcm_mulaw_decode(Bytes::from_array(joined)),
    16,
    rate,
    channels,
  )
}

///|
/// Decode the MS ADPCM track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x0002` and the coefficient table as codec extradata)
/// to signed 16-bit WAV. Each block is decoded independently through the
/// restricted MS ADPCM decoder; padding in the final block is kept, matching
/// FFmpeg's Matroska decode.
pub fn mkv_adpcm_ms_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, block_align, _bits, extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x0002 else {
    fail("restricted: Matroska A_MS/ACM track is not MS ADPCM")
  }
  guard channels == 1 || channels == 2 else {
    fail("restricted: Matroska MS ADPCM track must be mono or stereo")
  }
  guard extra.length() >= 4 && !frames.is_empty() else {
    fail("restricted: invalid Matroska MS ADPCM track")
  }
  let raw : Array[Byte] = []
  for frame in frames {
    raw.append(frame.to_array())
  }
  let joined = Bytes::from_array(raw)
  let decoder = require(
    @audio_decode.adpcm_decoder_new(
      "adpcm_ms",
      channels,
      block_align=block_align,
      bits_per_coded_sample=4,
      extradata=Some(extra),
    ),
  )
  let samples : Array[Int32] = []
  let mut at = 0
  while at < joined.length() {
    let end = (at + block_align).min(joined.length())
    let block = joined[at:end].to_owned()
    let decoded = require(decoder.decode_block(block))
    samples.append(decoded.samples)
    at += block_align
  }
  guard !samples.is_empty() else {
    fail("restricted: Matroska MS ADPCM has no samples")
  }
  acw_wav_from_samples(samples, 16, rate, channels)
}

///|
/// Decode the G.722 track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x028F`) to mono signed 16-bit WAV at 16000 Hz.
pub fn mkv_g722_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, _block_align, _bits, _extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x028f else {
    fail("restricted: Matroska A_MS/ACM track is not G.722")
  }
  guard channels == 1 && rate > 0 else {
    fail("restricted: invalid Matroska G.722 track parameters")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska G.722 track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  g722_to_wav(Bytes::from_array(joined))
}

///|
/// Decode the G.726 track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x0045`; the bit width comes from the WAVEFORMATEX
/// `nBitsPerSample` field) to mono signed 16-bit WAV.
pub fn mkv_g726_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, _block_align, bits, _extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x0045 else {
    fail("restricted: Matroska A_MS/ACM track is not G.726")
  }
  guard channels == 1 && rate > 0 && bits >= 2 && bits <= 5 else {
    fail("restricted: invalid Matroska G.726 track parameters")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska G.726 track has no frames")
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  g726_to_wav(Bytes::from_array(joined), bits, rate, false)
}

///|
/// Decode the GSM 06.10 track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x0031`; 65-byte WAV49 blocks when BlockAlign is 65 or
/// native 33-byte frames when BlockAlign is 33) to mono signed 16-bit WAV.
pub fn mkv_gsm_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, block_align, _bits, _extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x0031 else {
    fail("restricted: Matroska A_MS/ACM track is not GSM 06.10")
  }
  guard channels == 1 && rate > 0 && (block_align == 33 || block_align == 65) else {
    fail("restricted: invalid Matroska GSM track parameters")
  }
  guard !frames.is_empty() else {
    fail("restricted: Matroska GSM track has no frames")
  }
  let wav49 = block_align == 65
  let stride = if wav49 {
    65
  } else {
    33
  }
  let joined : Array[Byte] = []
  for frame in frames {
    joined.append(frame.to_array())
  }
  guard joined.length() > 0 && joined.length() % stride == 0 else {
    fail("restricted: incomplete Matroska GSM frame")
  }
  gsm_to_wav(Bytes::from_array(joined), rate, wav49)
}

///|
/// Decode the IMA ADPCM track of a Matroska/WebM file (`A_MS/ACM` with
/// WAVEFORMATEX tag `0x0011` and samples-per-block extradata) to signed
/// 16-bit WAV. Each block is decoded independently through the restricted
/// IMA ADPCM decoder; padding in the final block is kept.
pub fn mkv_adpcm_ima_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, block_align, bits, extra, frames) = mkv_acm_parts(
    data,
  )
  guard tag == 0x0011 else {
    fail("restricted: Matroska A_MS/ACM track is not IMA ADPCM")
  }
  guard channels == 1 || channels == 2 else {
    fail("restricted: Matroska IMA ADPCM track must be mono or stereo")
  }
  guard block_align > 0 && bits >= 2 && bits <= 5 && !frames.is_empty() else {
    fail("restricted: invalid Matroska IMA ADPCM track")
  }
  let raw : Array[Byte] = []
  for frame in frames {
    raw.append(frame.to_array())
  }
  let joined = Bytes::from_array(raw)
  let decoder = require(
    @audio_decode.adpcm_decoder_new(
      "adpcm_ima_wav",
      channels,
      block_align=block_align,
      bits_per_coded_sample=bits,
      extradata=if extra.length() > 0 { Some(extra) } else { None },
    ),
  )
  let samples : Array[Int32] = []
  let mut at = 0
  while at < joined.length() {
    let end = (at + block_align).min(joined.length())
    let block = joined[at:end].to_owned()
    let decoded = require(decoder.decode_block(block))
    samples.append(decoded.samples)
    at += block_align
  }
  guard !samples.is_empty() else {
    fail("restricted: Matroska IMA ADPCM has no samples")
  }
  acw_wav_from_samples(samples, 16, rate, channels)
}

///|
/// Decode an ADPCM track of a Matroska/WebM file (`A_MS/ACM` WAVEFORMATEX
/// tags `0x0002` MS, `0x0011` IMA WAV, `0x0020` Yamaha, `0x0010`/`0x0017`
/// IMA OKI, `0x0200` Creative CT, `0x0061` IMA DK4 or `0x0062` IMA DK3) to
/// signed 16-bit WAV. Each block is decoded independently through the
/// restricted ADPCM decoders; padding in the final block is kept.
pub fn mkv_adpcm_to_wav(data : Bytes) -> Bytes raise {
  let (tag, channels, rate, _avg, block_align, bits, extra, frames) = mkv_acm_parts(
    data,
  )
  let codec = match tag {
    0x0002 => "adpcm_ms"
    0x0011 => "adpcm_ima_wav"
    0x0020 => "adpcm_yamaha"
    0x0010 | 0x0017 => "adpcm_ima_oki"
    0x0200 => "adpcm_ct"
    0x0061 => "adpcm_ima_dk4"
    0x0062 => "adpcm_ima_dk3"
    _ => fail("restricted: Matroska A_MS/ACM track is not a supported ADPCM codec")
  }
  guard channels == 1 || channels == 2 else {
    fail("restricted: Matroska ADPCM track must be mono or stereo")
  }
  guard block_align > 0 && !frames.is_empty() else {
    fail("restricted: invalid Matroska ADPCM track")
  }
  if codec == "adpcm_ima_wav" && (bits < 2 || bits > 5) {
    fail("restricted: invalid Matroska IMA ADPCM track")
  }
  let codec_bits = if codec == "adpcm_ima_wav" {
    bits
  } else {
    4
  }
  let raw : Array[Byte] = []
  for frame in frames {
    raw.append(frame.to_array())
  }
  let joined = Bytes::from_array(raw)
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
  while at < joined.length() {
    let end = (at + block_align).min(joined.length())
    let block = joined[at:end].to_owned()
    let decoded = require(decoder.decode_block(block))
    samples.append(decoded.samples)
    at += block_align
  }
  guard !samples.is_empty() else {
    fail("restricted: Matroska ADPCM has no samples")
  }
  acw_wav_from_samples(samples, 16, rate, channels)
}
