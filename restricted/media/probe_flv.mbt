// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): the packet list `ffprobe
// -show_packets` reports for an FLV file (`flv_read_packet`,
// `flv_set_video_codec` in libavformat/flvdec.c).
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2027-01-01.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// FLV: every audio and video tag in file order on the millisecond time base
/// (`flv_read_packet`). The streams are created when their first tag appears,
/// so their order is the order of the file. The tags the demuxer skips produce
/// no packet: the codec headers (AAC sequence header, AVC sequence header),
/// video info/command frames and the `onMetaData` script tag. The demuxer
/// gives its packets no duration; `None` when the file uses enhanced
/// (ExHeader) tags or a metadata tag other than the leading `onMetaData`.
fn probe_packets_flv(bytes : Bytes) -> ProbePackets? {
  let n = bytes.length()
  let be24 = fn(at : Int32) -> Int32 {
    (bytes[at].to_int() << 16) |
    (bytes[at + 1].to_int() << 8) |
    bytes[at + 2].to_int()
  }
  let header_size = (bytes[5].to_int() << 24) |
    (bytes[6].to_int() << 16) |
    (bytes[7].to_int() << 8) |
    bytes[8].to_int()
  if header_size < 9 || header_size + 4 > n {
    return None
  }
  // per stream: its kind and the codec id the tags state
  let kinds : Array[String] = []
  let codecs : Array[Int32] = []
  // the stream of a kind and codec id, created when its first tag appears
  // (`flv_same_video_codec`, `flv_same_audio_codec`): the audio Nellymoser
  // rates share one stream; video "real" H.263 (8) and MPEG-4 (9) state a
  // codec id but no tag, so no later tag matches their stream and every
  // tag of theirs gets its own
  let fresh = [0]
  let find_stream = fn(kind : String, codec : Int32) -> Int32 {
    let key = if kind == "audio" {
      if codec == 4 || codec == 5 {
        6
      } else {
        codec
      }
    } else if codec == 8 || codec == 9 {
      fresh[0] = fresh[0] + 1
      1000 + fresh[0]
    } else {
      codec
    }
    for i, k in kinds {
      if k == kind && codecs[i] == key {
        return i
      }
    }
    kinds.push(kind)
    codecs.push(key)
    kinds.length() - 1
  }
  let packets : Array[ProbePacket] = []
  let mut pos = header_size + 4
  while pos + 11 <= n {
    let tag_type = bytes[pos].to_int() & 0x1F
    let size = be24(pos + 1)
    // the extended timestamp is unsigned
    let dts = (be24(pos + 4) | (bytes[pos + 7].to_int() << 24))
      .reinterpret_as_uint()
      .to_int64()
    let payload = pos + 11
    if payload + size > n {
      break
    }
    let mut data = payload
    let mut left = size
    let mut pts = dts
    let mut kind = ""
    let mut codec = 0
    let mut stream = 0
    let mut keyframe = true
    let mut skip = tag_type != 8 && tag_type != 9
    if size == 0 {
      skip = true
    }
    if tag_type == 18 && size > 13 + 1 + 4 {
      // a script tag other than the leading `onMetaData` becomes a data or
      // subtitle packet, which this index does not report
      let on_metadata = bytes[payload].to_int() == 2 &&
        bytes[payload + 1].to_int() == 0 &&
        bytes[payload + 2].to_int() == 10 &&
        bytes[payload + 3:payload + 13] == b"onMetaData"[:]
      if !on_metadata || dts != 0L {
        return None
      }
    }
    if tag_type == 8 {
      let flags = bytes[payload].to_int()
      data = data + 1
      left = left - 1
      // enhanced audio (ExHeader) is not indexed
      if (flags & 0xF0) == 0x90 {
        return None
      }
      kind = "audio"
      codec = flags >> 4
      // the stream exists from its first tag on, the sequence header included
      stream = find_stream(kind, codec)
      // AAC follows its packet type byte; a sequence header is the stream's
      // extradata
      if codec == 10 {
        if left < 1 {
          return None
        }
        if bytes[data].to_int() == 0 {
          skip = true
        }
        data = data + 1
        left = left - 1
      }
    } else if tag_type == 9 {
      let flags = bytes[payload].to_int()
      data = data + 1
      left = left - 1
      // enhanced video (ExHeader) is not indexed
      if (flags & 0x80) != 0 {
        return None
      }
      codec = flags & 0x0F
      kind = "video"
      keyframe = flags >> 4 == 1
      // info/command frames carry no picture and belong to no stream
      if flags >> 4 == 5 {
        skip = true
      } else {
        stream = find_stream(kind, codec)
        // VP6 and VP6A state their horizontal and vertical offset in one byte
        if codec == 4 || codec == 5 {
          if left < 1 {
            return None
          }
          data = data + 1
          left = left - 1
        }
        if codec == 7 || codec == 9 {
          if left < 4 {
            return None
          }
          let packet_type = bytes[data].to_int()
          data = data + 1
          left = left - 1
          // the 24-bit composition time offset, sign extended
          let cts = (be24(data) + 0xFF800000) ^ 0xFF800000
          pts = dts + cts.to_int64()
          data = data + 3
          left = left - 3
          if packet_type == 0 {
            skip = true
          }
        }
      }
    }
    if !skip && left > 0 {
      packets.push({
        stream_index: stream,
        pts,
        dts,
        duration: PROBE_NOPTS,
        size: left,
        pos: pos.to_int64(),
        keyframe,
        discard_padding: 0L,
        skip_samples: 0L,
        strings_metadata: false,
        discard: false,
      })
    }
    // the tag ends with its size repeated
    pos = payload + size + 4
  }
  if kinds.is_empty() {
    return None
  }
  Some({
    time_bases: [
      for _ in kinds => (1L, 1000L)
    ],
    packets,
    bit_rates: [
      for _ in kinds => 0L
    ],
    extradata_sizes: [
      for _ in kinds => 0
    ],
    codec_types: kinds,
    chapters: None,
  })
}
