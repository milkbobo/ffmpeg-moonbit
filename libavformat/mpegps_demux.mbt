///|
fn mpegps_slice_mlp_frames(
  es : Bytes,
  truehd : Bool,
) -> (Array[(Int32, Int32, Int32)], Int32, Int32)? {
  let sync_b3 : Byte = if truehd { b'\xBA' } else { b'\xBB' }
  let mut first = -1
  for i in 0..<(es.length() - 7) {
    if es[i + 4] == b'\xF8' &&
      es[i + 5] == b'\x72' &&
      es[i + 6] == b'\x6F' &&
      es[i + 7] == sync_b3 {
      let sz = @libavcodec.mlp_access_unit_size(es[i:])
      if sz >= 8 && sz <= es.length() - i {
        first = i
        break
      }
    }
  }
  if first < 0 {
    return None
  }
  let sz0 = @libavcodec.mlp_access_unit_size(es[first:])
  let dec = @libavcodec.MlpDecoder::new(truehd)
  guard dec.decode_packet(es[first:first + sz0].to_owned()) is Ok(Some(info)) else {
    return None
  }
  let spf = info.samples.length() / info.channels
  let frames : Array[(Int32, Int32, Int32)] = []
  let mut pos = first
  while pos < es.length() {
    let sz = @libavcodec.mlp_access_unit_size(es[pos:])
    if sz < 4 || sz > es.length() - pos {
      break
    }
    frames.push((pos, sz, spf))
    pos = pos + sz
  }
  Some((frames, info.sample_rate, info.channels))
}

///|
/// Raw ranges (`start code + NAL`) of an Annex B stream.
fn mpegps_annexb_ranges(es : Bytes) -> Array[(Int32, Int32)] {
  let ranges : Array[(Int32, Int32)] = []
  let mut start = -1
  let mut i = 0
  while i + 2 < es.length() {
    if es[i] == b'\x00' && es[i + 1] == b'\x00' && es[i + 2] == b'\x01' {
      // Leading zero bytes belong to this start code, not to the previous NAL.
      let mut s = i
      while s > 0 && es[s - 1] == b'\x00' {
        s = s - 1
      }
      if start >= 0 {
        ranges.push((start, s))
      }
      start = s
      i = i + 2
    }
    i = i + 1
  }
  if start >= 0 {
    ranges.push((start, es.length()))
  }
  ranges
}

///|
/// Split an Annex B HEVC stream into `(byte offset, data, keyframe)` access
/// units, taking the grouping from `ff_hevc_split_access_units` and the
/// bytes from the raw NAL ranges.
fn mpegps_hevc_units(
  es : Bytes,
) -> Result[Array[(Int64, Bytes, Bool)], String] {
  let aus = match @libavcodec.ff_hevc_split_access_units(es, false, 0) {
    Ok(v) => v
    Err(e) => return Err("mpegps: " + e)
  }
  let ranges = mpegps_annexb_ranges(es)
  let out : Array[(Int64, Bytes, Bool)] = []
  for au in aus {
    let last = au.first_nal + au.nal_count - 1
    guard last < ranges.length() else {
      return Err("mpegps: HEVC access unit past end of stream")
    }
    let start = ranges[au.first_nal].0
    out.push((start.to_int64(), es[start:ranges[last].1].to_owned(), au.is_keyframe))
  }
  Ok(out)
}

///|
/// Stamp access units with the timestamp of the PES packet they start in.
fn mpegps_stamp_units(
  units : Array[(Int64, Bytes, Bool)],
  pes_marks : Array[(Int32, Int64)],
  stream_index : Int32,
) -> Array[(Int64, MediaPacket)] {
  let out : Array[(Int64, MediaPacket)] = []
  let mut pi = 0
  let mut cur_pts = 0L
  for unit in units {
    let (pos, bytes, keyframe) = unit
    while pi + 1 < pes_marks.length() && pes_marks[pi + 1].0.to_int64() <= pos {
      pi = pi + 1
    }
    let ts = pes_marks[pi].1
    if ts != av_nopts_value {
      cur_pts = ts
    }
    out.push((pos, { stream_index, data: bytes, pts: cur_pts, keyframe }))
  }
  out
}

///|
/// Build playback `MediaFile` for an MPEG-PS container: audio elementary
/// streams carried in PES packets (`mp1`/`mp2`/`mp3`/`ac3`/`eac3`/`dts`/
/// `aac`/`mlp`/`truehd`) are re-framed to single access units with 90 kHz
/// timestamps, while `pcm_dvd` / G.711 keep their PES packets directly. H.264
/// and HEVC are reassembled and split into access units.
fn mpegps_playback_open(
  data : Bytes,
  format_name : String,
) -> MediaFile raise MediaError {
  let demux = match av_mpegps_open(data) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  let streams : Array[StreamInfo] = []
  let framed : Map[Int32, Array[MediaPacket]] = Map([])
  // Video access units (byte offset in the elementary stream + packet), the
  // PES byte marks they are stamped from and the next unit to emit per stream.
  let framed_video : Map[Int32, Array[(Int64, MediaPacket)]] = Map([])
  let video_marks : Map[Int32, Array[(Int32, Int64)]] = Map([])
  // Per video stream: the PES packet being visited and the next unit to emit.
  let video_cursor : Map[Int32, Int32] = Map([])
  let video_unit : Map[Int32, Int32] = Map([])

  for st in demux.streams {
    if st.media_type != MediaType::Audio {
      let mut extradata : Bytes? = None
      if st.media_type == MediaType::Video &&
        (st.codec == "h264" ||
        st.codec == "hevc" ||
        st.codec == "mpeg1video" ||
        st.codec == "mpeg2video") {
        // The Program Stream packetises video at pack boundaries, not per
        // picture, and carries no avcC/hvcc: reassemble the elementary stream,
        // split it into access units (as FFmpeg's full-stream parser does)
        // and, for H.264, hand the first PES (an IDR with the parameter set
        // NALs in front) to the decoder as Annex B extradata, the path MPEG-TS
        // takes.
        let es_bytes : Array[Byte] = []
        let pes_marks : Array[(Int32, Int64)] = []
        for pkt in demux.packets {
          if pkt.stream_index == st.index && pkt.size > 0 {
            let payload = match demux.packet_data(data, pkt) {
              Ok(b) => b
              Err(e) => raise DemuxError(e)
            }
            if extradata is None && st.codec != "mpeg1video" &&
              st.codec != "mpeg2video" {
              extradata = Some(payload)
            }
            let ts = if pkt.pts != av_nopts_value { pkt.pts } else { pkt.dts }
            pes_marks.push((es_bytes.length(), ts))
            for b in payload {
              es_bytes.push(b)
            }
          }
        }
        if !es_bytes.is_empty() {
          let es = Bytes::from_array(es_bytes)
          let units : Array[(Int64, Bytes, Bool)] = match st.codec {
            "mpeg1video" | "mpeg2video" => @mpeg12.split_pictures(es)
            "h264" =>
              match @libavcodec.ff_h264_split_access_units(es) {
                Ok(list) => list.map(au => (au.pos, au.data, au.is_keyframe))
                Err(e) => raise DemuxError("mpegps: " + e)
              }
            _ =>
              match mpegps_hevc_units(es) {
                Ok(list) => list
                Err(e) => raise DemuxError(e)
              }
          }
          let stamped = mpegps_stamp_units(units, pes_marks, st.index)
          if !stamped.is_empty() {
            framed_video[st.index] = stamped
            video_marks[st.index] = pes_marks
            video_cursor[st.index] = 0
            video_unit[st.index] = 0
          }
        }
      }
      streams.push({
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: 0,
        channels: 0,
        width: 0,
        height: 0,
        extradata,
      })
      continue
    }
    if st.codec == "pcm_dvd" {
      let mut sr = 48000
      let mut ch = 2
      for pkt in demux.packets {
        if pkt.stream_index == st.index && pkt.size >= 3 {
          let payload = match demux.packet_data(data, pkt) {
            Ok(b) => b
            Err(e) => raise DemuxError(e)
          }
          if @libavcodec.parse_pcm_dvd_header(payload) is Ok(hdr) {
            sr = hdr.sample_rate
            ch = hdr.channels
            break
          }
        }
      }
      streams.push({
        index: st.index,
        media_type: Audio,
        codec_id: "pcm_dvd",
        sample_rate: sr,
        channels: ch,
        width: 0,
        height: 0,
        extradata: None,
      })
      continue
    }
    if st.codec == "pcm_alaw" || st.codec == "pcm_mulaw" {
      streams.push({
        index: st.index,
        media_type: Audio,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: 0,
        height: 0,
        extradata: None,
      })
      continue
    }

    // Assemble elementary stream bytes and PES timestamp boundaries.
    let es_bytes : Array[Byte] = []
    let pes_marks : Array[(Int32, Int64)] = []
    for pkt in demux.packets {
      if pkt.stream_index == st.index && pkt.size > 0 {
        let ts = if pkt.pts != av_nopts_value { pkt.pts } else { pkt.dts }
        pes_marks.push((es_bytes.length(), ts))
        let start = pkt.payload_pos.to_int()
        let end = start + pkt.size
        if end <= data.length() {
          for i in start..<end {
            es_bytes.push(data[i])
          }
        }
      }
    }
    if es_bytes.is_empty() {
      streams.push({
        index: st.index,
        media_type: Audio,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: 0,
        height: 0,
        extradata: None,
      })
      framed[st.index] = []
      continue
    }
    let es = Bytes::from_array(es_bytes)
    let mut codec_id = st.codec
    let mut sr = st.sample_rate
    let mut ch = st.channels
    let mut extra : Bytes? = None
    // Each entry: (start_byte, byte_len, samples)
    let units : Array[(Int32, Int32, Int32)] = []
    match st.codec {
      "mp1" | "mp2" | "mp3" =>
        match mpa_open(es, for_transport=true) {
          Ok(t) => {
            codec_id = t.codec
            sr = t.sample_rate
            ch = t.channels
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "ac3" | "eac3" =>
        match av_ac3_open_fixed(es) {
          Ok(t) => {
            codec_id = t.codec
            sr = t.sample_rate
            ch = t.channels
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "dts" =>
        match av_dts_open(es) {
          Ok(t) => {
            sr = t.sample_rate
            ch = t.channels
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "aac" =>
        match adts_open(es, for_playback=true) {
          Ok(t) => {
            if !t.frames.is_empty() {
              let (asc, mult, c) = playback_adts_config(es, t.frames[0])
              extra = Some(asc)
              sr = t.sample_rate * mult
              ch = c
            }
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "mlp" | "truehd" =>
        match mpegps_slice_mlp_frames(es, st.codec == "truehd") {
          Some((u, r, c)) => {
            sr = r
            ch = c
            for item in u {
              units.push(item)
            }
          }
          None => raise DemuxError("mpegps: no valid MLP/TrueHD sync found")
        }
      _ => ()
    }

    let out : Array[MediaPacket] = []
    let mut pi = 0
    let mut last_pi = -1
    let mut cur_pts = 0L
    for u in units {
      let (start, sz, samples) = u
      while pi + 1 < pes_marks.length() && pes_marks[pi + 1].0 <= start {
        pi = pi + 1
      }
      if pi != last_pi {
        let ts = pes_marks[pi].1
        if ts != av_nopts_value {
          cur_pts = ts
        }
        last_pi = pi
      }
      out.push({
        stream_index: st.index,
        data: es[start:start + sz].to_owned(),
        pts: cur_pts,
        keyframe: true,
      })
      if sr > 0 && samples > 0 {
        cur_pts = cur_pts +
          @libavutil.av_rescale_q(
            samples.to_int64(),
            @libavutil.av_make_q(1, sr),
            @libavutil.av_make_q(1, 90000),
          )
      }
    }
    streams.push({
      index: st.index,
      media_type: Audio,
      codec_id,
      sample_rate: sr,
      channels: ch,
      width: 0,
      height: 0,
      extradata: extra,
    })
    framed[st.index] = out
  }

  let merged : Array[MediaPacket] = []
  let emitted : Map[Int32, Bool] = Map([])
  for pkt in demux.packets {
    if framed_video.get(pkt.stream_index) is Some(list) {
      // Emit the access units that start inside this PES packet.
      let s = pkt.stream_index
      let marks = video_marks.get(s).unwrap()
      let pes = video_cursor.get(s).unwrap()
      let unit = video_unit.get(s).unwrap()
      // The last PES of a stream takes every remaining unit.
      let limit = if pes + 1 < marks.length() {
        marks[pes + 1].0.to_int64()
      } else {
        -0x7fffffffffffffffL
      }
      video_cursor[s] = pes + 1
      let mut next = unit
      while next < list.length() &&
        (limit == -0x7fffffffffffffffL || list[next].0 < limit) {
        merged.push(list[next].1)
        next = next + 1
      }
      video_unit[s] = next
      continue
    }
    match framed.get(pkt.stream_index) {
      Some(list) =>
        if !(emitted.get(pkt.stream_index) is Some(true)) {
          for fp in list {
            merged.push(fp)
          }
          emitted[pkt.stream_index] = true
        }
      None => {
        let payload = match demux.packet_data(data, pkt) {
          Ok(b) => b
          Err(e) => raise DemuxError(e)
        }
        let ts = if pkt.pts != av_nopts_value { pkt.pts } else { pkt.dts }
        merged.push({
          stream_index: pkt.stream_index,
          data: payload,
          pts: ts,
          keyframe: true,
        })
      }
    }
  }
  { format_name, streams, source: MpegPs(demux, merged), cursor: [0], }
}
