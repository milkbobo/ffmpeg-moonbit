// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): the packet lists `ffprobe
// -show_packets` reports (`ff_pcm_read_packet`, `ff_raw_read_partial_packet`
// with the FLAC parser, `ogg_read_packet`) for the containers the restricted
// tree demuxes frame by frame.
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// One packet of `ffprobe -show_packets`: its stream, timestamps in that
/// stream's time base, byte size and file position (-1 when the container
/// states none).
///|
/// The timestamp of a packet the container gives none.
pub const PROBE_NOPTS : Int64 = -9223372036854775807L - 1L

///|
pub(all) struct ProbePacket {
  stream_index : Int
  pts : Int64
  dts : Int64
  duration : Int64
  size : Int
  pos : Int64
  keyframe : Bool
  /// Samples to drop at the end of the decoded block (`AV_PKT_DATA_SKIP_SAMPLES`
  /// `discard_padding`), 0 when none.
  discard_padding : Int64
  /// Samples to drop at the start of the decoded block (`skip_samples`).
  skip_samples : Int64
  /// The packet carries the stream's metadata as strings side data
  /// (`AV_PKT_DATA_STRINGS_METADATA`).
  strings_metadata : Bool
  /// The packet lies before the track's presentation start (`AV_PKT_FLAG_DISCARD`).
  discard : Bool
}

///|
/// The packets of a file in stream order, with every stream's time base.
pub(all) struct ProbePackets {
  time_bases : Array[(Int64, Int64)]
  packets : Array[ProbePacket]
  /// Per stream: the bit rate the header states (0 when none) and the size
  /// of the codec's global header (`extradata`, 0 when none).
  bit_rates : Array[Int64]
  extradata_sizes : Array[Int]
  /// Per stream: "video" or "audio" when the container's stream headers
  /// state it ("" when the index does not look at them).
  codec_types : Array[String]
  /// The chapters when the container states them.
  chapters : ProbeChapters?
}

///|
/// The packets of a native FLAC, RIFF WAVE (PCM), Ogg FLAC or Ogg Vorbis
/// file, or of the containers with their own index (AVI, QuickTime, FLV, ASF);
/// `None` for any other input. The stream order is the envelope's (`probe_media`).
pub fn probe_packets(bytes : Bytes) -> ProbePackets? {
  let n = bytes.length()
  let at = fn(offset : Int, text : String) -> Bool {
    if offset + text.length() > n {
      return false
    }
    for i = 0; i < text.length(); i = i + 1 {
      if bytes[offset + i].to_int() != text[i].to_int() {
        return false
      }
    }
    true
  }
  if at(0, "fLaC") {
    return probe_packets_flac(bytes)
  }
  if at(0, "RIFF") && at(8, "WAVE") {
    return probe_packets_wav(bytes)
  }
  if at(0, "RIFF") && at(8, "AVI ") {
    return probe_packets_avi(bytes)
  }
  // a QuickTime box: `ftyp` (MP4), or `moov`/`mdat`/`wide`/`free`/`skip`
  // (MOV starts with its first box directly)
  if bytes.length() >= 8 {
    let fourcc =
      (bytes[4].to_int() << 24) |
      (bytes[5].to_int() << 16) |
      (bytes[6].to_int() << 8) |
      bytes[7].to_int()
    if fourcc == 0x66747970 ||
      fourcc == 0x6D6F6F76 ||
      fourcc == 0x6D646174 ||
      fourcc == 0x77696465 ||
      fourcc == 0x66726565 ||
      fourcc == 0x736B6970 {
      return probe_packets_mov(bytes).map(pair => { ..pair.0, chapters: pair.1 })
    }
  }
  if bytes.length() >= 4 &&
    bytes[0].to_int() == 0x1A &&
    bytes[1].to_int() == 0x45 &&
    bytes[2].to_int() == 0xDF && bytes[3].to_int() == 0xA3 {
    return probe_packets_mkv(bytes).map(pair => { ..pair.0, chapters: pair.1 })
  }
  if at(0, "FLV") {
    return probe_packets_flv(bytes)
  }
  // an ASF Header Object
  if bytes.length() >= 30 && asf_guid_is(bytes, 0, asf_guid_header) {
    return probe_packets_asf(bytes)
  }
  if at(0, "OggS") {
    match probe_packets_ogg_flac(bytes) {
      Some(index) => return Some(index)
      None => ()
    }
    return probe_packets_ogg_vorbis(bytes)
  }
  None
}

///|
/// AVI: the `idx1` entries in index order (the `movi` chunks themselves
/// when there is no index), timed per stream by the stream headers
/// (`avi_read_packet`: video one frame per chunk, PCM the samples of each
/// chunk on the sample rate).
fn probe_packets_avi(bytes : Bytes) -> ProbePackets? {
  let n = bytes.length()
  let le16 = fn(at : Int) -> Int {
    bytes[at].to_int() | (bytes[at + 1].to_int() << 8)
  }
  let le32 = fn(at : Int) -> Int {
    le16(at) | (le16(at + 2) << 16)
  }
  let fourcc = fn(at : Int, text : String) -> Bool {
    if at + 4 > n {
      return false
    }
    for i = 0; i < 4; i = i + 1 {
      if bytes[at + i].to_int() != text[i].to_int() {
        return false
      }
    }
    true
  }
  // the tick rates, PCM block alignment and kinds of the stream headers
  let rates : Array[Int] = []
  let aligns : Array[Int] = []
  let kinds : Array[String] = []
  let mut movi = -1
  let mut movi_end = -1
  let mut idx = -1
  let mut at = 12
  while at + 8 <= n {
    let size = le32(at + 4)
    if fourcc(at, "LIST") {
      if fourcc(at + 8, "hdrl") {
        let mut h = at + 12
        while h + 8 <= at + 8 + size && h + 8 <= n {
          let hsize = le32(h + 4)
          if fourcc(h, "LIST") && fourcc(h + 8, "strl") {
            let mut s = h + 12
            let mut rate = 0
            let mut align = 0
            let mut video = false
            while s + 8 <= h + 8 + hsize && s + 8 <= n {
              let ssize = le32(s + 4)
              if fourcc(s, "strh") && s + 28 <= n {
                video = fourcc(s + 8, "vids")
                let scale = le32(s + 28)
                rate = if scale > 0 { le32(s + 32) / scale } else { 0 }
              } else if fourcc(s, "strf") && !video && s + 24 <= n {
                align = le16(s + 20)
                rate = le32(s + 12)
              }
              s = s + 8 + ssize + (ssize & 1)
            }
            rates.push(rate)
            aligns.push(align)
            kinds.push(if video { "video" } else { "audio" })
          }
          h = h + 8 + hsize + (hsize & 1)
        }
      } else if fourcc(at + 8, "movi") {
        movi = at + 8
        movi_end = at + 8 + size
      }
    } else if fourcc(at, "idx1") {
      idx = at + 8
    }
    at = at + 8 + size + (size & 1)
  }
  if movi < 0 || rates.length() == 0 {
    return None
  }
  let packets : Array[ProbePacket] = []
  let pts : Array[Int64] = []
  for _ in rates {
    pts.push(0L)
  }
  // one entry: the stream number, whether it is audio, the keyframe flag,
  // the chunk data position and its size
  let push = fn(stream : Int, audio : Bool, key : Bool, pos : Int, size : Int) -> Unit {
    // PCM reports the samples of the chunk; a picture is one tick. The AVI
    // demuxer splits long PCM chunks into packets of at most 1024 samples.
    let align = if stream < aligns.length() { aligns[stream] } else { 0 }
    if audio && align > 0 && size > align * 1024 {
      let mut offset = 0
      let mut remaining = size
      while remaining > 0 {
        let block = if remaining > align * 1024 {
          align * 1024
        } else {
          remaining
        }
        let samples = block / align
        packets.push({
          stream_index: stream,
          pts: pts[stream],
          dts: pts[stream],
          duration: samples.to_int64(),
          size: block,
          pos: (pos + offset).to_int64(),
          keyframe: true,
          discard_padding: 0L,
          skip_samples: 0L,
          strings_metadata: false,
          discard: false,
        })
        pts[stream] = pts[stream] + samples.to_int64()
        offset += block
        remaining -= block
      }
      return
    }
    let duration = if audio && align > 0 {
      size / align
    } else if audio {
      0
    } else {
      1
    }
    packets.push({
      stream_index: stream,
      pts: pts[stream],
      dts: pts[stream],
      duration: duration.to_int64(),
      size,
      pos: pos.to_int64(),
      keyframe: audio || key,
      discard_padding: 0L,
      skip_samples: 0L,
      strings_metadata: false,
      discard: false,
    })
    pts[stream] = pts[stream] + duration.to_int64()
  }
  if idx >= 0 {
    let mut i = idx
    while i + 16 <= n {
      // the chunk id is the stream number as two digits, then `dc` or `wb`
      let number = (le16(i) >> 8) - 48
      let kind = le16(i + 2)
      let audio = kind == 0x6277
      if number >= 0 && number < rates.length() && (audio || kind == 0x6364) {
        let flags = le32(i + 4)
        push(
          number,
          audio,
          (flags & 0x10) != 0,
          movi + le32(i + 8) + 8,
          le32(i + 12),
        )
      }
      i = i + 16
    }
  } else {
    // no index: every chunk of the `movi` list in file order
    let mut c = movi + 8
    while c + 8 <= movi_end && c + 8 <= n {
      let number = (le16(c) >> 8) - 48
      let kind = le16(c + 2)
      let audio = kind == 0x6277
      let size = le32(c + 4)
      if number >= 0 && number < rates.length() && (audio || kind == 0x6364) {
        push(number, audio, true, c + 8, size)
      }
      c = c + 8 + size + (size & 1)
    }
  }
  Some({
    time_bases: [for rate in rates => (1L, rate.to_int64())],
    packets,
    bit_rates: [for _ in rates => 0L],
    extradata_sizes: [for _ in rates => 0],
    codec_types: kinds,
    chapters: None,
  })
}

///|
/// A single-stream index without header-stated stream info.
fn probe_packets_single(rate : Int32, packets : Array[ProbePacket]) -> ProbePackets {
  {
    time_bases: [(1L, rate.to_int64())],
    packets,
    bit_rates: [0L],
    extradata_sizes: [0],
    codec_types: [""],
    chapters: None,
  }
}

///|
/// Whether a native FLAC stream header resolves the sample rate in the raw
/// demuxer/parser pair. When the first frame's sample-rate nibble is zero
/// (`get from STREAMINFO`), FFmpeg's parser leaves the stream codecpar rate
/// unset while packets are being read.
pub fn probe_native_flac_rate_resolved(bytes : Bytes) -> Bool {
  match @format_decode.av_flac_open(bytes) {
    Ok(track) => {
      if track.frames.is_empty() {
        return true
      }
      let at = track.frames[0].pos.to_int()
      if at < 0 || at + 3 > bytes.length() {
        return true
      }
      bytes[at].to_int() == 0xFF &&
      (bytes[at + 1].to_int() & 0xFE) == 0xF8 &&
      (bytes[at + 2].to_int() & 0x0F) != 0
    }
    Err(_) => true
  }
}

///|
/// Whether a native FLAC stream carries exactly one frame.
pub fn probe_native_flac_single_frame(bytes : Bytes) -> Bool {
  match @format_decode.av_flac_open(bytes) {
    Ok(track) => track.frames.length() == 1
    Err(_) => false
  }
}

///|
/// Native FLAC: one CRC-checked frame per packet, indexed from the sample
/// number of the first frame (`AV_CODEC_ID_FLAC` in the raw video demuxer).
fn probe_packets_flac(bytes : Bytes) -> ProbePackets? {
  let track = match @format_decode.av_flac_open(bytes) {
    Ok(track) => track
    Err(_) => return None
  }
  let rate_resolved = probe_native_flac_rate_resolved(bytes)
  let packets : Array[ProbePacket] = []
  let last_index = track.frames.length() - 1
  for i, frame in track.frames {
    let last_without_child = track.frames.length() > 1 && i == last_index
    let pts = if last_without_child { PROBE_NOPTS } else { frame.pts }
    packets.push({
      stream_index: 0,
      pts,
      dts: pts,
      // the parser's duration is only rescaled once a frame rate is resolved
      duration: if rate_resolved { frame.duration.to_int64() } else { 0L },
      size: frame.size.to_int(),
      pos: frame.pos,
      keyframe: frame.is_keyframe,
      discard_padding: 0L,
      skip_samples: 0L,
      strings_metadata: false,
      discard: false,
    })
  }
  Some(probe_packets_single(track.sample_rate, packets))
}

///|
/// RIFF WAVE with PCM: packets of `ff_pcm_default_packet_size` bytes, 10
/// per second rounded down to a power of two blocks (`pcm.c`).
fn probe_packets_wav(bytes : Bytes) -> ProbePackets? {
  match probe_adpcm_wav_info(bytes) {
    Some(info) => return probe_packets_wav_adpcm(info)
    None => ()
  }
  let n = bytes.length()
  let le16 = fn(at : Int) -> Int {
    bytes[at].to_int() | (bytes[at + 1].to_int() << 8)
  }
  let le32 = fn(at : Int) -> Int {
    le16(at) | (le16(at + 2) << 16)
  }
  let fourcc = fn(at : Int, text : String) -> Bool {
    for i = 0; i < 4; i = i + 1 {
      if bytes[at + i].to_int() != text[i].to_int() {
        return false
      }
    }
    true
  }
  let mut rate = 0
  let mut channels = 0
  let mut block_align = 0
  let mut bits = 0
  let mut data_at = -1
  let mut data_size = 0
  let mut at = 12
  while at + 8 <= n {
    let size = le32(at + 4)
    if fourcc(at, "fmt ") && at + 16 <= n {
      channels = le16(at + 10)
      rate = le32(at + 12)
      block_align = le16(at + 20)
      if at + 22 <= n {
        bits = le16(at + 22)
      }
    } else if fourcc(at, "data") && data_at < 0 {
      data_at = at + 8
      data_size = if size == 0 || size == 0xFFFFFFFF || at + 8 + size > n {
        n - at - 8
      } else {
        size
      }
    }
    at = at + 8 + size + (size & 1)
  }
  if data_at < 0 || block_align <= 0 || rate <= 0 {
    return None
  }
  // an unknown sample size (ADPCM) falls back to about 4 KiB per packet
  let per_second = if bits > 0 && channels > 0 { bits * rate * channels } else { 0 }
  let mut blocks = if per_second > 0 {
    per_second / 8 / 10 / block_align
  } else {
    4096 / block_align
  }
  if blocks < 1 {
    blocks = 1
  }
  // the largest power of two not above it
  let mut step = 1
  while step * 2 <= blocks {
    step = step * 2
  }
  let packet_size = block_align * step
  let packets : Array[ProbePacket] = []
  let mut offset = 0
  while offset < data_size {
    let size = if packet_size < data_size - offset {
      packet_size
    } else {
      data_size - offset
    }
    let sample_bytes = if bits > 0 && channels > 0 {
      bits / 8 * channels
    } else {
      block_align
    }
    packets.push({
      stream_index: 0,
      pts: (offset / sample_bytes).to_int64(),
      dts: (offset / sample_bytes).to_int64(),
      duration: ((size + sample_bytes - 1) / sample_bytes).to_int64(),
      size,
      pos: (data_at + offset).to_int64(),
      keyframe: true,
      discard_padding: 0L,
      skip_samples: 0L,
      strings_metadata: false,
      discard: false,
    })
    offset = offset + size
  }
  Some(probe_packets_single(rate, packets))
}

///|
/// The packets of a 4-bit ADPCM RIFF WAVE file: `wav_read_packet` cuts the
/// payload by `ff_pcm_default_packet_size` (the codec's bits per sample,
/// except ADPCM SWF whose bit rate is the header's average); each packet's
/// duration is `get_audio_frame_duration` and packets without one keep no
/// timestamp (ADPCM SWF).
fn probe_packets_wav_adpcm(info : AdpcmWavInfo) -> ProbePackets? {
  let bit_rate_arg = if info.codec is "adpcm_swf" {
    4 * info.sample_rate * info.channels
  } else {
    info.byte_rate * 8
  }
  let packet_size = @format_shared.wav_pcm_default_packet_size(
    info.block_align,
    info.codec,
    info.sample_rate,
    info.channels,
    bit_rate_arg,
  )
  if packet_size <= 0 {
    return None
  }
  let packets : Array[ProbePacket] = []
  let mut offset = 0
  let mut pts = 0L
  while offset < info.data_size {
    let left = info.data_size - offset
    let size = if packet_size < left { packet_size } else { left }
    let duration = probe_adpcm_wav_packet_duration(
      info.codec, size, info.block_align, info.channels, info.bits,
    )
    let has_time = duration > 0L
    packets.push({
      stream_index: 0,
      pts: if has_time { pts } else { PROBE_NOPTS },
      dts: if has_time { pts } else { PROBE_NOPTS },
      duration: if has_time { duration } else { PROBE_NOPTS },
      size,
      pos: (info.data_at + offset).to_int64(),
      keyframe: true,
      discard_padding: 0L,
      skip_samples: 0L,
      strings_metadata: false,
      discard: false,
    })
    if has_time {
      pts = pts + duration
    }
    offset = offset + size
  }
  Some({
    time_bases: [(1L, info.sample_rate.to_int64())],
    packets,
    bit_rates: [info.bit_rate],
    extradata_sizes: [info.extradata_size],
    codec_types: [""],
    chapters: None,
  })
}

///|
/// FLAC in Ogg: one packet per frame, timed by the granule position of the
/// page it ends on.
fn probe_packets_ogg_flac(bytes : Bytes) -> ProbePackets? {
  let track = match @format_decode.av_ogg_flac_open(bytes) {
    Ok(track) => track
    Err(_) => return None
  }
  let packets : Array[ProbePacket] = []
  for frame in track.frames {
    // the demuxer only keeps frames whose block size it could read
    let samples = match @audio_decode.flac_frame_samples(frame.data) {
      Ok(value) => value
      Err(_) => 0
    }
    packets.push({
      stream_index: 0,
      pts: frame.pts,
      dts: frame.pts,
      duration: samples.to_int64(),
      size: frame.data.length(),
      pos: frame.pos,
      keyframe: true,
      discard_padding: 0L,
      skip_samples: 0L,
      strings_metadata: false,
      discard: false,
    })
  }
  Some(probe_packets_single(track.sample_rate, packets))
}

///|
/// Vorbis in Ogg: every audio packet, timed from the granule positions and
/// the block sizes of the modes it uses (`ogg_read_packet`).
fn probe_packets_ogg_vorbis(bytes : Bytes) -> ProbePackets? {
  let track = match @format_decode.av_ogg_vorbis_open(bytes) {
    Ok(track) => track
    Err(_) => return None
  }
  let packets : Array[ProbePacket] = []
  for i, packet in track.packets {
    // the block the packet codes and its end trimming: the samples the
    // page granule cuts off the last packet of an EOS page, which may be
    // more than the block holds; the duration is then not positive, and
    // ffprobe reports a non-positive one as N/A
    let mut duration = packet.duration.to_int64()
    let mut trim = packet.end_trim.to_int64()
    let last = i == track.packets.length() - 1
    if (trim > 0 || last) && packet.pts >= 0L && packet.granule >= 0L {
      match
        @format_decode.ogg_vorbis_packet_durations(
          track.id_header,
          track.setup_header,
          [packet.data],
        ) {
        Ok(blocks) => {
          let block = blocks[0].to_int64()
          let cut = packet.pts + block - packet.granule
          if cut > 0L {
            trim = cut
            duration = if block - cut > 0L { block - cut } else { PROBE_NOPTS }
          }
        }
        Err(_) => ()
      }
    }
    packets.push({
      stream_index: 0,
      pts: packet.pts,
      dts: packet.pts,
      duration,
      size: packet.data.length(),
      pos: packet.pos,
      keyframe: true,
      discard_padding: trim,
      skip_samples: 0L,
      // the stream's comments reach the demuxer with the header packets,
      // after it has already copied its metadata onto the first packet
      // the comment header's dictionary reaches the demuxer with the
      // header packets, after it has already copied its metadata onto the
      // first packet (an empty dictionary too, `ff_vorbis_update_metadata`)
      strings_metadata: i == 0,
      discard: false,
    })
  }
  let index = probe_packets_single(track.sample_rate, packets)
  // the nominal bit rate of the identification header
  let id = track.id_header
  if id.length() >= 24 {
    index.bit_rates[0] = (id[20].to_int() |
      (id[21].to_int() << 8) |
      (id[22].to_int() << 16) |
      (id[23].to_int() << 24)).to_int64()
  }
  // `avpriv_split_flat_...`: the Xiph lacing of the three header packets
  let setup = track.setup_header.length()
  // `fixup_vorbis_headers`: the Xiph lacing of the three header packets,
  // the comment header cut down to its vendor string (`vorbis_update_metadata`)
  let comment = track.comment_header
  let vendor = comment[7].to_int() |
    (comment[8].to_int() << 8) |
    (comment[9].to_int() << 16) |
    (comment[10].to_int() << 24)
  let kept = 16 + vendor
  let comment_size = if comment.length() > 10 && kept >= 16 && kept < comment.length() {
    kept
  } else {
    comment.length()
  }
  // (only the first two lengths are laced; the setup follows directly)
  index.extradata_sizes[0] = 3 + 30 + comment_size + setup
  Some(index)
}
