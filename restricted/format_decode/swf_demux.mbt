// Moved to the restricted format_decode package on 2026-12-08.
///|
/// Flash SWF audio container demuxer ported from FFmpeg 9.0.3
/// `libavformat/swfdec.c`.
/// Copyright (c) 2000 Fabrice Bellard
/// Copyright (c) 2003 Tinic Uro
///
/// Supports both uncompressed (`FWS`) and zlib-compressed (`CWS`) SWF files,
/// extracting audio from `SoundStreamHead`/`SoundStreamHead2` + `SoundStreamBlock`
/// and `DefineSound` tags for PCM (`pcm_u8`/`pcm_s16le`), `adpcm_swf` and MP3.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One audio packet extracted from an SWF stream.
pub(all) struct SwfPacket {
  data : Bytes
  pos : Int64
  pts : Int64
  duration : Int32
}

///|
/// Parsed Flash SWF audio stream.
pub(all) struct SwfDemux {
  version : Int32
  compressed : Bool
  frame_rate : Int32
  codec : String
  sample_rate : Int32
  channels : Int32
  samples_per_frame : Int32
  skip_samples : Int32
  duration : Int64
  packets : Array[SwfPacket]
}

///|
fn swf_le16(b : Bytes, i : Int32) -> Int32 {
  (pb_u8(b, i) | (pb_u8(b, i + 1) << 8)).reinterpret_as_int()
}

///|
fn swf_get_bits_be(
  buf : Bytes,
  start_byte : Int32,
  bit_pos : Int32,
  n : Int32,
) -> UInt32 {
  let mut v = 0U
  for i = 0; i < n; i = i + 1 {
    let bp = bit_pos + i
    let byte_idx = start_byte + bp / 8
    let shift = 7 - (bp & 7)
    let bit = if byte_idx < buf.length() {
      (buf[byte_idx].to_uint() >> shift) & 1U
    } else {
      0U
    }
    v = (v << 1) | bit
  }
  v
}

///|
/// Probe a Flash SWF container (`swfdec.c: swf_probe`).
pub fn av_swf_probe(buf : Bytes) -> Int32 {
  if buf.length() < 15 {
    return 0
  }
  let is_cws = buf[0] == b'C' && buf[1] == b'W' && buf[2] == b'S'
  let is_fws = buf[0] == b'F' && buf[1] == b'W' && buf[2] == b'S'
  if !is_cws && !is_fws {
    return 0
  }
  let version = buf[3].to_int()
  if is_cws && version <= 20 {
    return probe_score_max / 4 + 1
  }
  let nbits = swf_get_bits_be(buf, 8, 0, 5).reinterpret_as_int()
  if nbits == 0 {
    return 0
  }
  let xmin = swf_get_bits_be(buf, 8, 5, nbits)
  let xmax = swf_get_bits_be(buf, 8, 5 + nbits, nbits)
  let ymin = swf_get_bits_be(buf, 8, 5 + 2 * nbits, nbits)
  let ymax = swf_get_bits_be(buf, 8, 5 + 3 * nbits, nbits)
  if xmin != 0U || ymin != 0U || xmax == 0U || ymax == 0U {
    return 0
  }
  if version >= 20 || xmax < 16U || ymax < 16U {
    return probe_score_max / 4
  }
  probe_score_extension + 1
}

///|
fn swf_parse_audio_flags(
  info : Int32,
  extra_codec : (Int32) -> String?,
) -> Result[(String, Int32, Int32), String] {
  let channels = 1 + (info & 1)
  let sample_size_16 = (info >> 1) & 1
  let sr_code = (info >> 2) & 3
  let codec_tag = (info >> 4) & 15
  let sample_rate = 44100 >> (3 - sr_code)
  let codec = match codec_tag {
    0 | 3 => if sample_size_16 != 0 { "pcm_s16le" } else { "pcm_u8" }
    1 => "adpcm_swf"
    2 => "mp3"
    _ =>
      match extra_codec(codec_tag) {
        Some(codec) => codec
        None => return Err("swf: unsupported audio codec")
      }
  }
  Ok((codec, sample_rate, channels))
}

///|
/// Open and demux audio from a Flash SWF (`FWS` / `CWS`) file.
pub fn av_swf_open(data : Bytes) -> Result[SwfDemux, String] {
  swf_open_with_audio_codec(data, _ => None)
}

///|
/// Read a SWF with an optional caller-provided mapping for additional audio tags.
pub fn swf_open_with_audio_codec(
  data : Bytes,
  extra_codec : (Int32) -> String?,
) -> Result[SwfDemux, String] {
  if data.length() < 12 {
    return Err("swf: truncated header")
  }
  let is_cws = data[0] == b'C' && data[1] == b'W' && data[2] == b'S'
  let is_fws = data[0] == b'F' && data[1] == b'W' && data[2] == b'S'
  if !is_cws && !is_fws {
    return Err("swf: invalid signature")
  }
  let version = data[3].to_int()
  let declared_len = pb_le32(data, 4).reinterpret_as_int()
  let body : Bytes = if is_cws {
    let cap = if declared_len > 8 && declared_len <= 64 * 1024 * 1024 {
      declared_len
    } else {
      16 * 1024 * 1024
    }
    match @image_decode.inflate_zlib(data[8:].to_owned(), cap) {
      Ok(raw) => raw
      Err(e) => return Err("swf: zlib decompress failed: " + e)
    }
  } else {
    data[8:].to_owned()
  }

  let blen = body.length()
  if blen < 5 {
    return Err("swf: truncated body header")
  }
  let nbits = body[0].to_int() >> 3
  let rect_extra = (4 * nbits - 3 + 7) / 8
  let mut pos = 1 + rect_extra
  if pos + 4 > blen {
    return Err("swf: truncated frame header")
  }
  let frame_rate = swf_le16(body, pos)
  pos += 4 // frame_rate + frame_count

  let mut has_stream_audio = false
  let mut has_define_sound = false
  let mut codec = ""
  let mut sample_rate = 0
  let mut channels = 0
  let mut samples_per_frame = 0
  let mut skip_samples = 0
  let mut duration = 0L
  let raw_packets : Array[SwfPacket] = []
  let mp3_chunks : Array[Byte] = []

  while pos + 2 <= blen {
    let tag_pos = pos.to_int64() + 8L
    let code_and_len = swf_le16(body, pos)
    pos += 2
    let tag = code_and_len >> 6
    let mut tlen = code_and_len & 0x3f
    if tlen == 0x3f {
      if pos + 4 > blen {
        return Err("swf: truncated long tag length")
      }
      tlen = pb_le32(body, pos).reinterpret_as_int()
      pos += 4
    }
    if tlen < 0 || pos + tlen > blen {
      return Err("swf: tag extends past EOF")
    }
    let tag_end = pos + tlen
    if tag == 0 {
      // TAG_END
      break
    } else if tag == 18 || tag == 45 {
      // TAG_STREAMHEAD / TAG_STREAMHEAD2
      if !has_stream_audio && tlen >= 4 {
        let info = body[pos + 1].to_int()
        samples_per_frame = swf_le16(body, pos + 2)
        match swf_parse_audio_flags(info, extra_codec) {
          Ok((c, sr, ch)) => {
            codec = c
            sample_rate = sr
            channels = ch
            has_stream_audio = true
          }
          Err(e) => return Err(e)
        }
      }
    } else if tag == 19 {
      // TAG_STREAMBLOCK
      if has_stream_audio {
        if codec == "mp3" {
          if tlen > 4 {
            for i = pos + 4; i < tag_end; i = i + 1 {
              mp3_chunks.push(body[i])
            }
          }
        } else if tlen > 0 {
          let pkt_bytes = body[pos:tag_end].to_owned()
          let pkt_dur = match codec {
            "pcm_s16le" => tlen / (2 * channels)
            "pcm_u8" => tlen / channels
            _ => samples_per_frame
          }
          raw_packets.push({
            data: pkt_bytes,
            pos: tag_pos,
            pts: duration,
            duration: pkt_dur,
          })
          duration += pkt_dur.to_int64()
        }
      }
    } else if tag == 14 {
      // TAG_DEFINESOUND
      if !has_stream_audio && !has_define_sound && tlen >= 7 {
        let info = body[pos + 2].to_int()
        let sound_samples = pb_le32(body, pos + 3).to_int64()
        match swf_parse_audio_flags(info, extra_codec) {
          Ok((c, sr, ch)) => {
            codec = c
            sample_rate = sr
            channels = ch
            duration = sound_samples
            has_define_sound = true
            let mut payload_start = pos + 7
            if c == "mp3" {
              if tlen < 9 {
                return Err("swf: truncated MP3 DefineSound")
              }
              skip_samples = swf_le16(body, payload_start)
              payload_start += 2
              for i = payload_start; i < tag_end; i = i + 1 {
                mp3_chunks.push(body[i])
              }
            } else if payload_start < tag_end {
              let payload = body[payload_start:tag_end].to_owned()
              if c == "pcm_s16le" || c == "pcm_u8" {
                let sample_bytes = if c == "pcm_s16le" { 2 } else { 1 }
                let align = sample_bytes * ch
                let chunk = 4096 / align * align
                let mut off = 0
                let mut pts = 0L
                while off < payload.length() {
                  let take = (payload.length() - off).min(chunk)
                  let dur = take / align
                  raw_packets.push({
                    data: payload[off:off + take].to_owned(),
                    pos: tag_pos + off.to_int64(),
                    pts,
                    duration: dur,
                  })
                  off += take
                  pts += dur.to_int64()
                }
              } else {
                raw_packets.push({
                  data: payload,
                  pos: tag_pos,
                  pts: 0L,
                  duration: sound_samples.to_int(),
                })
              }
            }
          }
          Err(e) => return Err(e)
        }
      }
    }
    pos = tag_end
  }

  if !has_stream_audio && !has_define_sound {
    return Err("swf: no audio stream found")
  }

  let packets : Array[SwfPacket] = if codec == "mp3" {
    let joined = Bytes::from_array(mp3_chunks)
    let out : Array[SwfPacket] = []
    match av_mp3_open(joined) {
      Ok(track) if !track.frames.is_empty() => {
        for f in track.frames {
          let start = f.pos.to_int()
          out.push({
            data: joined[start:start + f.size].to_owned(),
            pos: f.pos,
            pts: f.pts,
            duration: f.duration,
          })
        }
        if duration == 0L {
          duration = track.total_samples
        }
        // Keep codec parameters consistent with actual MP3 frames when stream
        // header used a coarse rate.
        if track.sample_rate > 0 {
          sample_rate = track.sample_rate
        }
        if track.channels > 0 {
          channels = track.channels
        }
      }
      _ =>
        if !joined.is_empty() {
          out.push({ data: joined, pos: 0L, pts: 0L, duration: 0, })
        }
    }
    out
  } else {
    raw_packets
  }

  if packets.is_empty() {
    return Err("swf: audio stream has no packets")
  }

  Ok({
    version,
    compressed: is_cws,
    frame_rate,
    codec,
    sample_rate,
    channels,
    samples_per_frame,
    skip_samples,
    duration,
    packets,
  })
}
