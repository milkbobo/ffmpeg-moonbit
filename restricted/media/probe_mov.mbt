// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavformat/mov.c
// (`mov_read_packet`, `mov_build_index`, `mov_read_chapters`): the packet
// and chapter index of an MP4/MOV file.
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// One track of an MP4/MOV file: its stream kind, its time base, its
/// samples (file offset and size) with their timing, and the edit list's
/// padding of an audio track.
struct ProbeMovTrack {
  kind : String
  timescale : Int
  /// Decoding timestamps, durations and presentation offsets of the
  /// samples, all in the track's time base.
  dts : Array[Int64]
  durations : Array[Int64]
  cts : Array[Int64]
  keyframes : Array[Bool]
  samples : Array[(Int, Int)]
  /// Samples the edit list cuts off the start and the end of an audio
  /// track.
  start_pad : Int64
  end_pad : Int64
  /// Whether another track names this one as its chapter track; then
  /// `titles` holds the chapter title of every sample.
  titles : Array[String]
  /// The decoder's block size in time-base units when it differs from the
  /// last sample's duration (an AAC stream whose final frame is cut short).
  block_size : Int64
  /// The samples the decoder's final block plays past the stream's end,
  /// reported as the last packet's discard padding.
  end_trim : Int64
}

///|
/// The first box of type `tag` in `[start, end)`, as its body's range.
fn probe_mov_child(
  data : Bytes,
  start : Int,
  end : Int,
  tag : String,
) -> (Int, Int)? {
  let boxes = mov_boxes(data, start, end) catch { _ => return None }
  for (name, from, to) in boxes {
    if name == tag {
      return Some((from, to))
    }
  }
  None
}

///|
/// The per-sample timing of an `stts` box and, when present, a `ctts` box
/// (its version deciding whether the offsets are signed).
fn probe_mov_timing(
  data : Bytes,
  stbl : (Int, Int),
  count : Int,
) -> (Array[Int64], Array[Int64], Array[Int64])? {
  let stts = match probe_mov_child(data, stbl.0, stbl.1, "stts") {
    Some(box) => box

    None => return None
  }
  let durations : Array[Int64] = []
  let mut at = stts.0 + 8
  while at + 8 <= stts.1 && durations.length() < count {
    let run = mov_be32(data, at)
    let delta = mov_be32(data, at + 4).to_int64()
    for _ in 0..<run {
      if durations.length() >= count {
        break
      }
      durations.push(delta)
    }
    at = at + 8
  }
  if durations.length() != count {
    return None
  }
  let cts : Array[Int64] = []
  match probe_mov_child(data, stbl.0, stbl.1, "ctts") {
    Some(box) => {
      let signed = data[box.0].to_int() == 1
      at = box.0 + 8
      while at + 8 <= box.1 && cts.length() < count {
        let run = mov_be32(data, at)
        let raw = mov_be32(data, at + 4)
        let offset = if signed { raw.to_int64() } else { raw.to_int64() }
        for _ in 0..<run {
          if cts.length() >= count {
            break
          }
          cts.push(offset)
        }
        at = at + 8
      }
    }
    None => ()
  }
  while cts.length() < count {
    cts.push(0L)
  }
  let dts : Array[Int64] = []
  let mut clock = 0L
  for i = 0; i < count; i = i + 1 {
    dts.push(clock)
    clock = clock + durations[i]
  }
  Some((dts, durations, cts))
}

///|
/// The keyframe flag of every sample: the `stss` table, else every sample.
fn probe_mov_keyframes(data : Bytes, stbl : (Int, Int), count : Int) -> Array[Bool] {
  let flags : Array[Bool] = []
  for _ in 0..<count {
    flags.push(true)
  }
  match probe_mov_child(data, stbl.0, stbl.1, "stss") {
    Some(box) => {
      for i in 0..<count {
        flags[i] = false
      }
      let mut at = box.0 + 8
      while at + 4 <= box.1 {
        let number = mov_be32(data, at) - 1
        if number >= 0 && number < count {
          flags[number] = true
        }
        at = at + 4
      }
    }
    None => ()
  }
  flags
}

///|
/// The edit list of a track: the media time of its first entry (the
/// samples it cuts off the start, -1 when the list starts with an empty
/// edit) and the duration of that entry in the movie's time base.
fn probe_mov_edit(data : Bytes, trak : (Int, Int)) -> (Int64, Int64) {
  let edts = match probe_mov_child(data, trak.0, trak.1, "edts") {
    Some(box) => box

    None => return (0L, -1L)
  }
  let elst = match probe_mov_child(data, edts.0, edts.1, "elst") {
    Some(box) => box

    None => return (0L, -1L)
  }
  if mov_be32(data, elst.0 + 4) < 1 {
    return (0L, -1L)
  }
  let version = data[elst.0].to_int()
  if version == 1 {
    if elst.0 + 8 + 20 > elst.1 {
      return (0L, -1L)
    }
    (mov_be64(data, elst.0 + 16), mov_be64(data, elst.0 + 8))
  } else {
    if elst.0 + 8 + 12 > elst.1 {
      return (0L, -1L)
    }
    (
      mov_be32(data, elst.0 + 12).to_int64(),
      mov_be32u(data, elst.0 + 8).to_int64(),
    )
  }
}

///|
/// The track ids a `tref` box names as chapter tracks.
fn probe_mov_chapter_ids(data : Bytes, trak : (Int, Int)) -> Array[Int] {
  let ids : Array[Int] = []
  let tref = match probe_mov_child(data, trak.0, trak.1, "tref") {
    Some(box) => box

    None => return ids
  }
  let chap = match probe_mov_child(data, tref.0, tref.1, "chap") {
    Some(box) => box

    None => return ids
  }
  let mut at = chap.0
  while at + 4 <= chap.1 {
    ids.push(mov_be32(data, at))
    at = at + 4
  }
  ids
}

///|
/// The tracks of the `moov` box, in order, and the movie's time base
/// scale; `None` without a `moov`, or when a track's sample table cannot
/// be read.
fn probe_mov_tracks(bytes : Bytes) -> (Array[ProbeMovTrack], Int)? {
  let n = bytes.length()
  let moov = match probe_mov_child(bytes, 0, n, "moov") {
    Some(box) => box

    None => return None
  }
  // the movie's time scale
  let mut movie_scale = 1000
  match probe_mov_child(bytes, moov.0, moov.1, "mvhd") {
    Some(box) => {
      let version = bytes[box.0].to_int()
      let at = if version == 1 { box.0 + 20 } else { box.0 + 12 }
      if at + 4 <= box.1 {
        movie_scale = mov_be32(bytes, at)
      }
    }
    None => ()
  }
  let traks = mov_boxes(bytes, moov.0, moov.1) catch { _ => return None }
  let chapter_ids : Array[Int] = []
  for (tag, from, to) in traks {
    if tag == "trak" {
      for id in probe_mov_chapter_ids(bytes, (from, to)) {
        chapter_ids.push(id)
      }
    }
  }
  let tracks : Array[ProbeMovTrack] = []
  for (tag, from, to) in traks {
    if tag != "trak" {
      continue
    }
    let trak : (Int, Int) = (from, to)
    let mdia = match probe_mov_child(bytes, from, to, "mdia") {
      Some(box) => box
  
      None => return None
    }
    let titles : Array[String] = []
    let mdhd = match probe_mov_child(bytes, mdia.0, mdia.1, "mdhd") {
      Some(box) => box
  
      None => return None
    }
    let (scale, media_duration) = (mov_parse_mdhd(bytes, mdhd.0, mdhd.1)) catch {
      _ => return None
    }
    let mut kind = "data"
    let mut track_id = 0
    match probe_mov_child(bytes, trak.0, trak.1, "tkhd") {
      Some(box) =>
        if box.0 + 16 <= box.1 {
          let at = if bytes[box.0].to_int() == 1 { 20 } else { 12 }
          track_id = mov_be32(bytes, box.0 + at)
        }
      None => ()
    }
    match probe_mov_child(bytes, mdia.0, mdia.1, "hdlr") {
      Some(box) =>
        if box.0 + 12 <= box.1 {
          let mut handler = ""
          for i in 8..<12 {
            handler = handler + bytes[box.0 + i].to_int().unsafe_to_char().to_string()
          }
          kind = match handler {
            "vide" => "video"
            "soun" => "audio"
            "text" | "sbtl" | "subt" | "clcp" => "subtitle"
            _ => "data"
          }
        }
      None => ()
    }
    // a track named as a chapter track is data, whatever its handler
    let is_chapter = chapter_ids.contains(track_id)
    if is_chapter {
      kind = "data"
    }
    let minf = match probe_mov_child(bytes, mdia.0, mdia.1, "minf") {
      Some(box) => box
  
      None => return None
    }
    let stbl = match probe_mov_child(bytes, minf.0, minf.1, "stbl") {
      Some(box) => box
  
      None => return None
    }
    // uncompressed audio stores one entry per frame: its packets are
    // whole chunks (`mov_build_index`'s fixed sample-size path)
    let fixed = match probe_mov_child(bytes, stbl.0, stbl.1, "stsz") {
      Some(box) => mov_be32(bytes, box.0 + 4)
      None => return None
    }
    let samples : Array[(Int, Int)] = []
    let pcm_frames : Array[Int64] = []
    if kind == "audio" && fixed > 0 {
      // every chunk is one packet timed by its frame count
      for chunk in (probe_mov_pcm_samples(bytes, stbl.0, stbl.1)) catch {
        _ => return None
      } {
        samples.push((chunk.0, chunk.2))
        pcm_frames.push(chunk.1.to_int64())
      }
    } else {
      for sample in (mov_video_samples(bytes, stbl.0, stbl.1)) catch {
        _ => return None
      } {
        samples.push(sample)
      }
    }
    let count = samples.length()
    let keyframes = probe_mov_keyframes(bytes, stbl, count)
    if kind == "audio" && fixed > 0 {
      let dts : Array[Int64] = []
      let durations : Array[Int64] = pcm_frames
      let cts : Array[Int64] = []
      let mut clock = 0L
      for frames in pcm_frames {
        dts.push(clock)
        cts.push(0L)
        clock = clock + frames
      }
      let (media_time, segment) = probe_mov_edit(bytes, trak)
      let shift = if media_time < 0L { 0L } else { media_time }
      let shifted : Array[Int64] = []
      let mut total = 0L
      for i = 0; i < count; i = i + 1 {
        shifted.push(dts[i] - shift)
        total = total + durations[i]
      }
      let mut start_pad = 0L
      let mut end_pad = 0L
      if media_time > 0L {
        start_pad = media_time
      }
      if segment > 0L && movie_scale > 0 {
        let kept = segment * scale.to_int64() / movie_scale.to_int64()
        let end = media_time + kept
        if end < total {
          end_pad = total - end
        }
      }
      tracks.push({
        kind,
        timescale: scale,
        dts: shifted,
        durations,
        cts,
        keyframes,
        samples,
        start_pad,
        end_pad,
        titles,
        block_size: 0L,
        end_trim: 0L,
      })
      continue
    }
    let (dts, durations, cts) = match probe_mov_timing(bytes, stbl, count) {
      Some(timing) => timing
      None => return None
    }
    // the decoder's block is the most common sample duration; the final
    // frame of a compressed stream is often cut short by the muxer
    let mut block_size = 0L
    let mut best = 0L
    for i, duration in durations {
      if duration == best {
        continue
      }
      let mut run = 0L
      for other in durations {
        if other == duration {
          run += 1
        }
      }
      if run > best || (run == best && duration > block_size) {
        best = run
        block_size = duration
      }
      ignore(i)
    }
    let (media_time, segment) = probe_mov_edit(bytes, trak)
    // the edit list moves the track's time origin
    let shift = if media_time < 0L { 0L } else { media_time }
    let shifted : Array[Int64] = []
    let mut total = 0L
    for i = 0; i < count; i = i + 1 {
      shifted.push(dts[i] - shift)
      total = total + durations[i]
    }
    // the final frame of a compressed stream is shorter than the decoder's
    // block; the surplus is its discard padding, but only when the edit
    // list reaches past the stream's end (`mov_finalize_packet`)
    let mut end_trim = 0L
    if count > 0 && block_size > durations[count - 1] &&
      media_duration >= shifted[count - 1] + durations[count - 1] {
      end_trim = block_size - durations[count - 1]
    }
    // an audio track's edit list pads its start and end in samples
    let mut start_pad = 0L
    let mut end_pad = 0L
    if kind == "audio" {
      if media_time > 0L {
        start_pad = media_time
      }
      if segment > 0L && movie_scale > 0 {
        let kept = segment * scale.to_int64() / movie_scale.to_int64()
        let end = media_time + kept
        if end < total {
          end_pad = total - end
        }
      }
    }
    // a chapter track's samples are a 16-bit length and the title
    if is_chapter {
      for (offset, size) in samples {
        let length = if size >= 2 { mov_be16(bytes, offset) } else { 0 }
        if length > 0 && 2 + length <= size {
          titles.push(
            @format_shared.mkv_utf8_to_string_bytes(
              bytes[offset + 2:offset + 2 + length].to_owned(),
            ),
          )
        } else {
          titles.push("")
        }
      }
    }
    tracks.push({
      kind,
      timescale: scale,
      dts: shifted,
      durations,
      cts,
      keyframes,
      samples,
      start_pad,
      end_pad,
      titles,
      block_size,
      end_trim,
    })
  }
  Some((tracks, movie_scale))
}

///|
/// The chunks of an uncompressed-audio track: one (offset, frames, bytes)
/// entry per chunk.
fn probe_mov_pcm_samples(
  bytes : Bytes,
  stbl_start : Int,
  stbl_end : Int,
) -> Array[(Int, Int, Int)] raise {
  let stsz = match probe_mov_child(bytes, stbl_start, stbl_end, "stsz") {
    Some(box) => box

    None => fail("restricted: MP4 audio track has no stsz box")
  }
  let frame = mov_be32(bytes, stsz.0 + 4)
  guard frame > 0 else {
    fail("restricted: MP4 audio track has a variable stsz")
  }
  let stsc_box = match probe_mov_child(bytes, stbl_start, stbl_end, "stsc") {
    Some(box) => box

    None => fail("restricted: MP4 audio track has no stsc box")
  }
  let stsc = (mov_parse_stsc(bytes, stsc_box.0, stsc_box.1)) catch {
    _ => fail("restricted: invalid MP4 stsc")
  }
  guard !stsc.is_empty() else {
    fail("restricted: MP4 audio track has an empty stsc table")
  }
  let offsets = match probe_mov_child(bytes, stbl_start, stbl_end, "stco") {
    Some(box) => (mov_parse_stco(bytes, box.0, box.1, false)) catch {
      _ => fail("restricted: invalid MP4 stco")
    }
    None =>
      match probe_mov_child(bytes, stbl_start, stbl_end, "co64") {
        Some(box) => (mov_parse_stco(bytes, box.0, box.1, true)) catch {
          _ => fail("restricted: invalid MP4 co64")
        }
        None => fail("restricted: MP4 audio track has no stco/co64 box")
      }
  }
  guard !offsets.is_empty() else {
    fail("restricted: MP4 audio track has no chunks")
  }
  let chunks : Array[(Int, Int, Int)] = []
  let mut entry = 0
  for i in 0..<offsets.length() {
    let number = i + 1
    while entry + 1 < stsc.length() && stsc[entry + 1].0 <= number {
      entry += 1
    }
    let mut frames = stsc[entry].1
    let remaining = (bytes.length() - offsets[i]) / frame
    if remaining < frames {
      frames = remaining
    }
    guard frames > 0 else {
      fail("restricted: MP4 audio chunk exceeds file bounds")
    }
    // at most 1024 frames per packet (`mov_build_index`)
    let mut at = offsets[i]
    while frames > 0 {
      let take = if frames < 1024 { frames } else { 1024 }
      chunks.push((at, take, take * frame))
      at = at + take * frame
      frames = frames - take
    }
  }
  chunks
}

///|
/// The packets and chapters of an MP4/MOV file: one packet per sample of
/// every track in file order, the chapters read from a chapter track.
fn probe_packets_mov(bytes : Bytes) -> (ProbePackets, ProbeChapters?)? {
  let (tracks, _) = match probe_mov_tracks(bytes) {
    Some(found) => found
    None => return None
  }
  // the cover art: one key packet without timestamps
  match probe_mov_cover(bytes) {
    Some(cover) => {
      let (offset, size) = cover
      tracks.push({
        kind: "video",
        timescale: 1000,
        dts: [PROBE_NOPTS],
        durations: [PROBE_NOPTS],
        cts: [0L],
        keyframes: [true],
        samples: [(offset, size)],
        start_pad: 0L,
        end_pad: 0L,
        titles: [],
        block_size: 0L,
        end_trim: 0L,
      })
    }
    None => ()
  }
  // the packets of each stream, in its own order
  let per_stream : Array[Array[ProbePacket]] = []
  for _ in tracks {
    per_stream.push([])
  }
  let packets : Array[ProbePacket] = []
  for i, track in tracks {
    // a chapter track is disabled once its chapters are read
    if !track.titles.is_empty() {
      continue
    }
    for j, (offset, size) in track.samples {
      let pts = track.dts[j] + track.cts[j]
      let last = j == track.samples.length() - 1
      // the codec's priming samples are skipped in the track's first
      // packet, the trimming cut off its last one
      let skip = if j == 0 { track.start_pad } else { 0L }
      let trim = if last { track.end_pad } else { 0L }
      // the trimming shortens the last packet
      let duration = track.durations[j] -
        (if last { track.end_pad } else { 0L })
      // a compressed stream's final frame is shorter than the decoder's
      // block: the surplus is reported as discard padding
      let padding = if last { track.end_trim } else { 0L }
      packets.push({
        stream_index: i,
        pts,
        dts: track.dts[j],
        duration,
        size,
        pos: offset.to_int64(),
        keyframe: track.keyframes[j],
        discard_padding: if padding > 0L { padding } else { trim },
        skip_samples: skip,
        strings_metadata: false,
        discard: pts < 0L && pts != PROBE_NOPTS,
      })
      per_stream[i].push(packets[packets.length() - 1])
    }
  }
  // the demuxer interleaves the tracks (`mov_find_next_sample`): a packet
  // without a timestamp comes first (the attached picture), then within a
  // one-second window of decoding time the smaller file position wins,
  // beyond it the smaller decoding timestamp
  let cursors : Array[Int] = []
  for _ in tracks {
    cursors.push(0)
  }
  let merged : Array[ProbePacket] = []
  let stamp = fn(i : Int) -> Int64 {
    let c = cursors[i]
    if c >= per_stream[i].length() {
      return PROBE_NOPTS
    }
    tracks[i].dts[c] + tracks[i].cts[c]
  }
  for i in 0..<tracks.length() {
    while cursors[i] < per_stream[i].length() && stamp(i) == PROBE_NOPTS {
      merged.push(per_stream[i][cursors[i]])
      cursors[i] += 1
    }
  }
  while cursors.length() > 0 {
    let mut left = 0
    for i, c in cursors {
      if c < per_stream[i].length() {
        left += 1
      }
      ignore(i)
    }
    if left == 0 {
      break
    }
    let mut best = -1
    let mut best_us = 0.0
    let mut best_pos = 0L
    for i in 0..<tracks.length() {
      if cursors[i] >= per_stream[i].length() {
        continue
      }
      let packet = per_stream[i][cursors[i]]
      let us = stamp(i).to_double() * 1000000.0 / tracks[i].timescale.to_double()
      if best < 0 {
        best = i
        best_us = us
        best_pos = packet.pos
      } else {
        let diff = if us > best_us { us - best_us } else { best_us - us }
        let take = if diff <= 1000000.0 {
          packet.pos < best_pos
        } else {
          us < best_us
        }
        if take {
          best = i
          best_us = us
          best_pos = packet.pos
        }
      }
    }
    if best < 0 {
      break
    }
    merged.push(per_stream[best][cursors[best]])
    cursors[best] += 1
  }
  // the chapter track: every sample is a chapter, titled by its text, in
  // the track's own time base
  let chapters : Array[ProbeChapter] = []
  let mut chapter_base : (Int64, Int64) = (1L, 10000000L)
  for track in tracks {
    if track.titles.is_empty() {
      continue
    }
    chapter_base = (1L, track.timescale.to_int64())
    for j, title in track.titles {
      let start = track.dts[j] + track.cts[j]
      let end = if j + 1 < track.dts.length() {
        track.dts[j + 1] + track.cts[j + 1]
      } else {
        start + track.durations[j]
      }
      let tags : Array[(String, String)] = []
      if title != "" {
        tags.push(("title", title))
      }
      chapters.push({ id: chapters.length().to_int64(), start, end, tags })
    }
  }
  Some(
    (
      {
        time_bases: [for t in tracks => (1L, t.timescale.to_int64())],
        packets: merged,
        bit_rates: [for _ in tracks => 0L],
        extradata_sizes: [for _ in tracks => 0],
        codec_types: [for t in tracks => t.kind],
        chapters: None,
      },
      Some({ time_base: chapter_base, chapters }),
    ),
  )
}

///|
/// The cover art of the metadata: the payload offset and size of the
/// first `covr` of the `ilst`, when there is one.
fn probe_mov_cover(bytes : Bytes) -> (Int, Int)? {
  let n = bytes.length()
  let moov = match probe_mov_child(bytes, 0, n, "moov") {
    Some(box) => box

    None => return None
  }
  let udta = match probe_mov_child(bytes, moov.0, moov.1, "udta") {
    Some(box) => box

    None => return None
  }
  let find = fn(start : Int, end : Int, tag : String) -> (Int, Int)? {
    let boxes = mov_boxes(bytes, start, end) catch { _ => return None }
    for (name, from, to) in boxes {
      if name == tag {
        return Some((from, to))
      }
    }
    None
  }
  // the meta box carries four version/flag bytes before its children
  let meta = match find(udta.0, udta.1, "meta") {
    Some(box) => (box.0 + 4, box.1)
    None => return None
  }
  let ilst = match find(meta.0, meta.1, "ilst") {
    Some(box) => box

    None => return None
  }
  let covr = match find(ilst.0, ilst.1, "covr") {
    Some(box) => box

    None => return None
  }
  let data = match find(covr.0, covr.1, "data") {
    Some(box) => box

    None => return None
  }
  // the data box: a type indicator and a locale, then the payload
  if data.0 + 8 > data.1 {
    return None
  }
  Some((data.0 + 8, data.1 - data.0 - 8))
}
