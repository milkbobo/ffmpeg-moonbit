// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavformat/matroskadec.c
// (`matroska_parse_blockgroup`/`matroska_parse_block`, the chapter list):
// the packet and chapter index of a Matroska file.
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// One chapter of `ffprobe -show_chapters`: its id, its start and end in
/// the container's chapter time base, and its tags.
pub(all) struct ProbeChapter {
  id : Int64
  start : Int64
  end : Int64
  tags : Array[(String, String)]
}

///|
/// The chapters of a file and the time base they are counted in.
pub(all) struct ProbeChapters {
  time_base : (Int64, Int64)
  chapters : Array[ProbeChapter]
}

///|
/// One Matroska stream entry: its track number, its type (1 video,
/// 2 audio, 17 subtitle, else data), its `DefaultDuration` and `CodecDelay`
/// in nanoseconds and its `CodecPrivate` size.
struct ProbeMkvTrack {
  mut number : Int
  mut kind : String
  mut default_duration : Int64
  mut delay : Int64
  /// The audio sampling frequency in Hz (0 for other tracks).
  mut sample_rate : Int64
  /// The audio track's `Channels` (0 when unstated).
  mut channels : Int
  /// The audio track's `BitDepth` (0 when unstated).
  mut bits : Int
  mut private_size : Int
  /// The track's `CodecID` (e.g. `A_FLAC` for FLAC).
  mut codec_id : String
}

///|
/// One Matroska element: its id, the offset of its data and the data size
/// (-1 when the size is not stated, a segment only).
struct ProbeMkvElem {
  id : Int
  data : Int
  size : Int
}

///|
/// The number of leading zero bits before the marker bit of `first`
/// (0 for a one-byte vint), 8 when there is none.
fn probe_mkv_vint_len(first : Int) -> Int {
  let mut v = 0
  while v < 8 && (first & (0x80 >> v)) == 0 {
    v = v + 1
  }
  v
}

///|
/// Read the element at `at`; `None` past `limit` or when malformed. The
/// size is -1 when the element does not state one (a live segment).
fn probe_mkv_elem(bytes : Bytes, at : Int, limit : Int) -> ProbeMkvElem? {
  let n = bytes.length()
  if at >= limit || at >= n {
    return None
  }
  let id_len = probe_mkv_vint_len(bytes[at].to_int()) + 1
  if id_len > 4 || at + id_len >= n {
    return None
  }
  let mut id = 0
  for i = 0; i < id_len; i = i + 1 {
    id = (id << 8) | bytes[at + i].to_int()
  }
  let size_at = at + id_len
  let v = probe_mkv_vint_len(bytes[size_at].to_int())
  if v >= 8 || size_at + v + 1 > n {
    return None
  }
  // every value bit set: the size is not stated (a stream's segment)
  let mut unknown = bytes[size_at].to_int() == (0xFF >> v)
  for i = 1; i <= v && unknown; i = i + 1 {
    if bytes[size_at + i].to_int() != 0xFF {
      unknown = false
    }
  }
  let data = size_at + v + 1
  let mut size = -1
  if !unknown {
    // counted in 64 bits: a size can be stated in up to eight bytes
    let mut value = (bytes[size_at].to_int() & (0x7F >> v)).to_int64()
    for i = 1; i <= v; i = i + 1 {
      value = (value << 8) | bytes[size_at + i].to_int64()
    }
    if value < 0x7FFFFFFFL {
      size = value.to_int()
    } else {
      // longer than any file this reads
      size = limit - data + 1
    }
  }
  Some({ id, data, size })
}

///|
/// The end of an element whose size may not be stated (`fallback` then).
fn ProbeMkvElem::end(self : ProbeMkvElem, fallback : Int) -> Int {
  if self.size < 0 { fallback } else { self.data + self.size }
}

///|
/// An unsigned integer element.
fn probe_mkv_uint(bytes : Bytes, elem : ProbeMkvElem) -> Int64 {
  if elem.size <= 0 || elem.size > 8 {
    return 0L
  }
  let mut value = 0L
  for i = 0; i < elem.size; i = i + 1 {
    value = (value << 8) | bytes[elem.data + i].to_int64()
  }
  value
}

///|
/// A UTF-8 string element.
fn probe_mkv_text(bytes : Bytes, elem : ProbeMkvElem) -> String {
  if elem.size < 0 {
    return ""
  }
  @format_shared.mkv_utf8_to_string_bytes(
    bytes[elem.data:elem.data + elem.size].to_owned(),
  )
}

///|
/// The child elements of `parent`.
fn probe_mkv_children(
  bytes : Bytes,
  parent : ProbeMkvElem,
  fallback : Int,
) -> Array[ProbeMkvElem] {
  let end = parent.end(fallback)
  let list : Array[ProbeMkvElem] = []
  let mut at = parent.data
  while at < end {
    let child = match probe_mkv_elem(bytes, at, end) {
      Some(child) => child
      None => break
    }
    at = child.end(end)
    list.push(child)
  }
  list
}

///|
/// The stream entries of the `Tracks` element, in order.
fn probe_mkv_tracks(bytes : Bytes, tracks : ProbeMkvElem) -> Array[ProbeMkvTrack] {
  let list : Array[ProbeMkvTrack] = []
  for entry in probe_mkv_children(bytes, tracks, 0) {
    if entry.id != 0xAE {
      continue
    }
    let track : ProbeMkvTrack = {
      number: 0,
      kind: "data",
      default_duration: 0L,
      delay: 0L,
      sample_rate: 0L,
      channels: 0,
      bits: 0,
      private_size: 0,
      codec_id: "",
    }
    for field in probe_mkv_children(bytes, entry, 0) {
      match field.id {
        0xD7 => track.number = probe_mkv_uint(bytes, field).to_int()
        0x83 =>
          track.kind = match probe_mkv_uint(bytes, field) {
            1L => "video"
            2L => "audio"
            17L => "subtitle"
            _ => "data"
          }
        0x23E383 => track.default_duration = probe_mkv_uint(bytes, field)
        0x56AA => track.delay = probe_mkv_uint(bytes, field)
        0x63A2 => track.private_size = field.size
        0x86 => track.codec_id = probe_mkv_text(bytes, field)
        0xE1 =>
          for audio in probe_mkv_children(bytes, field, 0) {
            if audio.id == 0xB5 {
              track.sample_rate = probe_mkv_float(bytes, audio).to_int64()
            } else if audio.id == 0x9F {
              track.channels = probe_mkv_uint(bytes, audio).to_int()
            } else if audio.id == 0x6264 {
              track.bits = probe_mkv_uint(bytes, audio).to_int()
            }
          }
        _ => ()
      }
    }
    list.push(track)
  }
  list
}

///|
/// The frame sizes of a block's lacing (`matroska_parse_laces`) and the
/// offset of the first payload byte, or `None` when malformed. `at` is the
/// lacing byte after the flags; `size` the bytes from there to the end of
/// the block.
fn probe_mkv_laces(
  bytes : Bytes,
  at : Int,
  size : Int,
  lace : Int,
) -> (Array[Int], Int)? {
  if lace == 0 {
    return Some(([size], at))
  }
  let n = bytes.length()
  if size < 1 || at >= n {
    return None
  }
  let count = bytes[at].to_int() + 1
  // the data left for the frames, after the size fields
  let mut left = size - 1
  let mut p = at + 1
  let sizes : Array[Int] = []
  if lace == 2 {
    // fixed size: 2^`fsize` bytes per frame
    if left < 1 {
      return None
    }
    let fsize = 1 << bytes[p].to_int()
    p = p + 1
    left = left - 1
    for _ in 0..<count {
      sizes.push(fsize)
    }
  } else {
    // read one size field: a Xiph vint (255 continued) or an EBML vint
    let read = fn() -> Int {
      if p >= n {
        return -1
      }
      let len = if lace == 1 {
        1
      } else {
        probe_mkv_vint_len(bytes[p].to_int()) + 1
      }
      if lace == 1 {
        let mut length = 0
        while p < n {
          let b = bytes[p].to_int()
          p = p + 1
          left = left - 1
          length = length + b
          if b != 255 {
            return length
          }
        }
        -1
      } else {
        if p + len > n {
          return -1
        }
        let v = len - 1
        let mut value = bytes[p].to_int() & (0x7F >> v)
        for i = 1; i < len; i = i + 1 {
          value = (value << 8) | bytes[p + i].to_int()
        }
        p = p + len
        left = left - len
        value
      }
    }
    // EBML lacing stores the first size, then signed deltas
    let first = read()
    if first < 0 {
      return None
    }
    sizes.push(first)
    for _ in 0..<(count - 1) {
      let code = read()
      if code < 0 {
        return None
      }
      // the signed value is the code without its marker bit
      let mut delta = code
      let mut marker = 0x100
      while marker <= delta {
        marker = marker << 1
      }
      delta = delta - marker / 2 - 1
      sizes.push(sizes[sizes.length() - 1] + delta)
    }
  }
  if sizes.length() != count {
    return None
  }
  let mut used = 0
  for s in sizes {
    used = used + s
  }
  if left < used {
    return None
  }
  sizes.push(left - used)
  Some((sizes, p))
}

///|
/// A Matroska PCM track's bytes per sample frame (all channels), or 0 for
/// a non-PCM track or an unsupported bit depth.
fn probe_mkv_pcm_block_align(track : ProbeMkvTrack) -> Int {
  let is_float = track.codec_id == "A_PCM/FLOAT/IEEE"
  if !is_float &&
    track.codec_id != "A_PCM/INT/LIT" &&
    track.codec_id != "A_PCM/INT/BIG" {
    return 0
  }
  let bits = if track.bits > 0 {
    track.bits
  } else if is_float {
    32
  } else {
    16
  }
  let valid = if is_float {
    bits == 32 || bits == 64
  } else {
    bits == 8 || bits == 16 || bits == 24 || bits == 32
  }
  if !valid {
    return 0
  }
  let channels = if track.channels > 0 { track.channels } else { 1 }
  channels * (bits / 8)
}

///|
/// Add the packets of one block (`matroska_parse_block`): every lace of
/// it is one packet, timed from the cluster's timecode. `key` is -1 for a
/// SimpleBlock (the block's flags decide), else the keyframe flag.
fn probe_mkv_block(
  bytes : Bytes,
  block : ProbeMkvElem,
  cluster_time : Int64,
  block_duration : Int64,
  key : Int,
  discard : Int64,
  tracks : Array[ProbeMkvTrack],
  scale : Int64,
  packets : Array[ProbePacket],
  seen : Array[Bool],
) -> Unit {
  if block.size < 4 {
    return
  }
  // the track number: a vint with its marker stripped
  let v = probe_mkv_vint_len(bytes[block.data].to_int())
  let mut number = bytes[block.data].to_int() & (0x7F >> v)
  for i in 1..=v {
    number = (number << 8) | bytes[block.data + i].to_int()
  }
  let mut stream = -1
  for i, track in tracks {
    if track.number == number {
      stream = i
    }
  }
  if stream < 0 {
    return
  }
  let track = tracks[stream]
  let after = block.data + v + 1
  let raw_time = (bytes[after].to_int() << 8) | bytes[after + 1].to_int()
  let block_time = raw_time - (if raw_time >= 0x8000 { 0x10000 } else { 0 })
  let flags = bytes[after + 2].to_int()
  let keyframe = if key < 0 { (flags & 0x80) != 0 } else { key != 0 }
  // the codec delay moves every timestamp of the track
  let timecode = if cluster_time == PROBE_NOPTS {
    PROBE_NOPTS
  } else {
    cluster_time + block_time.to_int64() -
    probe_mkv_round(track.delay, scale)
  }
  let (sizes, data_start) = match
    probe_mkv_laces(bytes, after + 3, block.size - v - 4, (flags >> 1) & 3) {
    Some(value) => value
    None => return
  }
  // a block's `BlockDuration` is in the track's ticks; a block without
  // one takes the track's default duration (nanoseconds) per lace
  let laces = sizes.length().to_int64()
  let mut duration = block_duration
  if duration == 0L && track.default_duration > 0L {
    duration = track.default_duration * laces / scale
  }
  // FLAC in Matroska goes through the FLAC parser (`AVSTREAM_PARSE_HEADERS`):
  // every packet's duration is the block size of its frame header, rescaled
  // to the track's time base and rounded down (`av_rescale_q_rnd` with
  // AV_ROUND_DOWN), replacing any duration the block stated.
  let (tb_num, tb_den) = probe_mkv_time_base(scale)
  let flac_track = track.codec_id == "A_FLAC" && track.sample_rate > 0L &&
    tb_num > 0L
  // PCM in Matroska goes through the parser too: every packet's duration
  // is the sample count its bytes hold, rescaled to the track's time base
  // and rounded down (`av_rescale_q_rnd` with AV_ROUND_DOWN).
  let pcm_align = if track.sample_rate > 0L && tb_num > 0L {
    probe_mkv_pcm_block_align(track)
  } else {
    0
  }
  let pcm_track = pcm_align > 0
  // the discard padding is in nanoseconds too; the side data counts samples
  let padding = probe_mkv_round(discard * track.sample_rate, 1000000000L)
  // the codec delay is the number of samples the decoder skips in the
  // track's first packet
  let priming = if !seen[stream] && track.delay > 0L {
    probe_mkv_round(track.delay * track.sample_rate, 1000000000L)
  } else {
    0L
  }
  seen[stream] = true
  let mut data_off = data_start
  let mut flac_offset = 0L
  let mut pcm_offset = 0L
  for i, size in sizes {
    let offset = if flac_track {
      flac_offset
    } else if pcm_track {
      pcm_offset
    } else {
      duration * i.to_int64() / laces
    }
    let mut pkt_duration = duration * (i + 1).to_int64() / laces -
      duration * i.to_int64() / laces
    if pcm_track {
      if size > 0 {
        pkt_duration = (size / pcm_align).to_int64() * tb_den /
          (track.sample_rate * tb_num)
      } else {
        pkt_duration = 0L
      }
      pcm_offset = pcm_offset + pkt_duration
    } else if flac_track {
      if size > 0 && data_off >= 0 && data_off + size <= bytes.length() {
        let frame = bytes[data_off:data_off + size].to_owned()
        match @audio_decode.flac_frame_samples(frame) {
          Ok(samples) =>
            pkt_duration = samples.to_int64() * tb_den /
              (track.sample_rate * tb_num)
          Err(_) => ()
        }
      }
      flac_offset = flac_offset + pkt_duration
    }
    let last = i == sizes.length() - 1
    packets.push({
      stream_index: stream,
      pts: timecode + offset,
      dts: timecode + offset,
      duration: pkt_duration,
      size,
      pos: block.data.to_int64(),
      keyframe,
      discard_padding: if last && padding > 0L { padding } else { 0L },
      skip_samples: if last && padding < 0L {
        -padding
      } else if i == 0 {
        priming
      } else {
        0L
      },
      strings_metadata: false,
      discard: false,
    })
    data_off = data_off + size
  }
}

///|
/// The `ChapterAtom`s of the `Chapters` element, flat as upstream reads
/// them (nested atoms included). As upstream does when it creates the
/// chapters: only atoms with a start later than the latest one kept so far
/// are reported.
fn probe_mkv_chapters(bytes : Bytes, root : ProbeMkvElem) -> Array[ProbeChapter] {
  let list : Array[ProbeChapter] = []
  let mut latest = 0L
  // one record per open atom; an atom's fields apply to the innermost
  let bounds : Array[Int] = []
  let uids : Array[Int64] = []
  let starts : Array[Int64] = []
  let ends : Array[Int64] = []
  let titles : Array[String] = []
  let end = root.end(0)
  let mut at = root.data
  // the atoms still open at the end are reported on the last pass
  while bounds.length() > 0 || at < end {
    // leaving an atom: report it
    while bounds.length() > 0 && at >= bounds[bounds.length() - 1] {
      ignore(bounds.pop())
      let start = starts.pop().unwrap()
      let end_time = ends.pop().unwrap()
      let title = titles.pop().unwrap()
      let uid = uids.pop().unwrap()
      if (start >= 0L) && (start > latest) {
        latest = start
        let tags : Array[(String, String)] = []
        if title != "" {
          tags.push(("title", title))
        }
        list.push({ id: uid, start, end: end_time, tags })
      }
    }
    if at >= end {
      break
    }
    let elem = match probe_mkv_elem(bytes, at, end) {
      Some(elem) => elem
      // nothing more to read: the open atoms end here
      None => {
        at = end
        continue
      }
    }
    let next = elem.end(end)
    // the atoms sit in edition entries
    if elem.id == 0x45B9 {
      at = elem.data
      continue
    }
    if elem.id == 0xB6 {
      bounds.push(next)
      uids.push(0L)
      starts.push(-1L)
      ends.push(0L)
      titles.push("")
      at = elem.data
      continue
    }
    at = next
    if bounds.length() == 0 {
      continue
    }
    let last = bounds.length() - 1
    match elem.id {
      0x73C4 => uids[last] = probe_mkv_uint(bytes, elem)
      0x91 => starts[last] = probe_mkv_uint(bytes, elem)
      0x92 => ends[last] = probe_mkv_uint(bytes, elem)
      0x80 =>
        for display in probe_mkv_children(bytes, elem, 0) {
          if display.id == 0x85 {
            titles[last] = @format_shared.mkv_utf8_to_string_bytes(
              bytes[display.data:display.data + display.size].to_owned(),
            )
          }
        }
      _ => ()
    }
  }
  list
}

///|
/// The packets and chapters of a Matroska file; `None` for any other input.
fn probe_packets_mkv(bytes : Bytes) -> (ProbePackets, ProbeChapters?)? {
  let n = bytes.length()
  // the segment follows the EBML header
  let mut at = 0
  let mut segment : ProbeMkvElem? = None
  while at < n {
    let top = match probe_mkv_elem(bytes, at, n) {
      Some(top) => top
      None => break
    }
    if top.id == 0x18538067 {
      segment = Some(top)
      break
    }
    at = top.end(n)
  }
  let segment = match segment {
    Some(s) => s
    None => return None
  }
  let mut scale = 1000000L
  let mut tracks : Array[ProbeMkvTrack] = []
  let packets : Array[ProbePacket] = []
  let chapters : Array[ProbeChapter] = []
  let mut cluster_time = PROBE_NOPTS
  let seen : Array[Bool] = []
  for elem in probe_mkv_children(bytes, segment, n) {
    match elem.id {
      0x1549A966 =>
        for field in probe_mkv_children(bytes, elem, 0) {
          if field.id == 0x2AD7B1 {
            scale = probe_mkv_uint(bytes, field)
          }
        }
      0x1654AE6B => {
        tracks = probe_mkv_tracks(bytes, elem)
        // whether a packet of each track has been emitted
        seen.clear()
        for _ in tracks {
          seen.push(false)
        }
      }
      0x1F43B675 =>
        // Cluster: its timecode, then its blocks in order
        for item in probe_mkv_children(bytes, elem, n) {
          match item.id {
            0xE7 => cluster_time = probe_mkv_uint(bytes, item)
            0xA3 =>
              probe_mkv_block(
                bytes, item, cluster_time, 0L, -1, 0L, tracks, scale, packets,
                seen,
              )
            0xA0 => {
              // BlockGroup: the block comes with a duration, and a
              // referenced block is not a key frame
              let mut block : ProbeMkvElem? = None
              let mut duration = 0L
              let mut discard = 0L
              let mut key = 1
              for field in probe_mkv_children(bytes, item, 0) {
                match field.id {
                  0xA1 => block = Some(field)
                  0x9B => duration = probe_mkv_uint(bytes, field)
                  0x75A2 => discard = probe_mkv_int(bytes, field)
                  0xFB => key = 0
                  _ => ()
                }
              }
              if block is Some(block) {
                probe_mkv_block(
                  bytes, block, cluster_time, duration, key, discard, tracks,
                  scale, packets, seen,
                )
              }
            }
            _ => ()
          }
        }
      0x1043A770 => {
        for chapter in probe_mkv_chapters(bytes, elem) {
          chapters.push(chapter)
        }
      }
      _ => ()
    }
  }
  Some(
    (
      {
        // the tick is `scale` nanoseconds: the reduced fraction of it
        time_bases: [for _ in tracks => probe_mkv_time_base(scale)],
        packets,
        bit_rates: [for _ in tracks => 0L],
        extradata_sizes: [for t in tracks => t.private_size],
        codec_types: [for t in tracks => t.kind],
        chapters: None,
      },
      Some({ time_base: (1L, 1000000000L), chapters }),
    ),
  )
}

///|
/// `num`/`den` rounded to the nearest integer (`av_rescale_q`).
fn probe_mkv_round(num : Int64, den : Int64) -> Int64 {
  if num >= 0L {
    (num + den / 2L) / den
  } else {
    -((-num + den / 2L) / den)
  }
}

///|
/// The time base of a timestamp scale of `scale` nanoseconds, reduced.
fn probe_mkv_time_base(scale : Int64) -> (Int64, Int64) {
  let mut num = scale
  let mut den = 1000000000L
  if scale <= 0L {
    return (1L, 1000000L)
  }
  // Euclid
  let mut a = num
  let mut b = den
  while b != 0L {
    let rest = a % b
    a = b
    b = rest
  }
  if a > 1L {
    num = num / a
    den = den / a
  }
  (num, den)
}

///|
/// A floating point element (IEEE 754, 4 or 8 bytes): the sign, exponent
/// and mantissa fields, put together.
fn probe_mkv_float(bytes : Bytes, elem : ProbeMkvElem) -> Double {
  if elem.size == 4 {
    let bits = probe_mkv_uint(bytes, elem)
    let sign = if bits >> 31 == 1L { -1.0 } else { 1.0 }
    let exponent = (bits >> 23) & 0xFFL
    let fraction = bits & 0x7FFFFFL
    sign *
    (if exponent == 0L {
      fraction.to_double() / 8388608.0 * @math.pow(2.0, -126.0)
    } else {
      (fraction.to_double() / 8388608.0 + 1.0) *
      @math.pow(2.0, exponent.to_double() - 127.0)
    })
  } else if elem.size == 8 {
    let bits = probe_mkv_uint(bytes, elem)
    let sign = if bits >> 63 == 1L { -1.0 } else { 1.0 }
    let exponent = (bits >> 52) & 0x7FFL
    let fraction = bits & 0xFFFFFFFFFFFFFL
    sign *
    (if exponent == 0L {
      fraction.to_double() / 4503599627370496.0 * @math.pow(2.0, -1022.0)
    } else {
      (fraction.to_double() / 4503599627370496.0 + 1.0) *
      @math.pow(2.0, exponent.to_double() - 1023.0)
    })
  } else {
    0.0
  }
}

///|
/// A signed integer element (two's complement).
fn probe_mkv_int(bytes : Bytes, elem : ProbeMkvElem) -> Int64 {
  let value = probe_mkv_uint(bytes, elem)
  if elem.size <= 0 || elem.size > 8 {
    return 0L
  }
  // sign extend from the top bit of the first byte
  let shift = (8 - elem.size) * 8
  (value << shift) >> shift
}
