// Ported from FFmpeg libavformat/matroskaenc.c:
// Copyright (c) 2007 David Conrad
// Generic Matroska audio serialization, moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/matroskaenc.c, copyright (c) 2007 David Conrad.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Minimal audio-only Matroska writers. Timestamps are milliseconds; long
/// tracks start a new cluster before the signed block timestamp overflows.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub(all) struct MkvAudioEvent {
  pts_ms : Int64
  data : Bytes
  duration_ms : Int32
}

///|
fn mkv_audio_sorted(events : Array[MkvAudioEvent]) -> Array[MkvAudioEvent] {
  let out = events.copy()
  for i in 1..<out.length() {
    let item = out[i]
    let mut j = i
    while j > 0 && out[j - 1].pts_ms > item.pts_ms {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = item
  }
  out
}

///|
pub fn mkv_audio_clusters(
  out : Array[Byte],
  events : Array[MkvAudioEvent],
  discard_padding : Int64,
) -> Unit {
  let mut cluster : Array[Byte] = []
  let mut base = 0L
  webm_uint_elem(cluster, 0xE7, 1, 0UL)
  let sorted = mkv_audio_sorted(events)
  for i, e in sorted {
    if e.pts_ms - base > 32767L {
      if i > 0 {
        webm_elem(out, 0x1F43B675, 4, cluster)
      }
      base = e.pts_ms
      cluster = []
      webm_uint_elem(cluster, 0xE7, 1, base.reinterpret_as_uint64())
    }
    let offset = e.pts_ms - base
    let padded = i == sorted.length() - 1 && discard_padding != 0L
    let block : Array[Byte] = [
      b'\x81',
      ((offset >> 8) & 0xFF).to_int().to_byte(),
      (offset & 0xFF).to_int().to_byte(),
      if padded {
        b'\x00'
      } else {
        b'\x80'
      },
    ]
    for b in e.data {
      block.push(b)
    }
    if padded {
      let group : Array[Byte] = []
      webm_elem(group, 0xA1, 1, block)
      mkv_sint_elem(group, 0x75A2, 2, discard_padding)
      webm_elem(cluster, 0xA0, 1, group)
    } else {
      webm_elem(cluster, 0xA3, 1, block)
    }
  }
  webm_elem(out, 0x1F43B675, 4, cluster)
}

///|
pub fn mkv_audio_document(
  codec_id : String,
  codec_private : Bytes,
  audio_body : Array[Byte],
  events : Array[MkvAudioEvent],
  codec_delay~ : UInt64 = 0UL,
  discard_padding~ : Int64 = 0L,
  language~ : String = "und",
  duration_ms? : Double,
  /// EBML DocType: "matroska" (default) or "webm".
  doctype~ : String = "matroska",
) -> Bytes {
  let header_body : Array[Byte] = []
  webm_uint_elem(header_body, 0x4286, 2, 1UL)
  webm_uint_elem(header_body, 0x42F7, 2, 1UL)
  webm_uint_elem(header_body, 0x42F2, 2, 4UL)
  webm_uint_elem(header_body, 0x42F3, 2, 8UL)
  webm_string_elem(header_body, 0x4282, 2, doctype)
  webm_uint_elem(header_body, 0x4287, 2, 4UL)
  webm_uint_elem(header_body, 0x4285, 2, 2UL)
  let ebml : Array[Byte] = []
  webm_elem(ebml, 0x1A45DFA3, 4, header_body)

  let info : Array[Byte] = []
  webm_uint_elem(info, 0x2AD7B1, 3, 1000000UL)
  webm_string_elem(info, 0x4D80, 2, "moonbit")
  webm_string_elem(info, 0x5741, 2, "moonbit")
  let mut duration = 0L
  for e in events {
    let end = e.pts_ms + e.duration_ms.to_int64()
    if end > duration {
      duration = end
    }
  }
  webm_float_elem(info, 0x4489, 2, duration_ms.unwrap_or(duration.to_double()))

  let track : Array[Byte] = []
  webm_uint_elem(track, 0xD7, 1, 1UL)
  webm_uint_elem(track, 0x73C5, 2, 1UL)
  webm_uint_elem(track, 0x83, 1, 2UL) // audio
  webm_string_elem(track, 0x22B59C, 3, language)
  webm_string_elem(track, 0x86, 1, codec_id)
  if codec_private.length() > 0 {
    let private_body : Array[Byte] = []
    for b in codec_private {
      private_body.push(b)
    }
    webm_elem(track, 0x63A2, 2, private_body)
  }
  if codec_delay > 0UL {
    webm_uint_elem(track, 0x56AA, 2, codec_delay)
  }
  webm_elem(track, 0xE1, 1, audio_body)
  webm_elem(track, 0xEC, 1, [])

  let tracks : Array[Byte] = []
  webm_elem(tracks, 0xAE, 1, track)
  webm_elem(tracks, 0xEC, 1, [])

  let segment_body : Array[Byte] = []
  webm_elem(segment_body, 0x1549A966, 4, info)
  webm_elem(segment_body, 0x1654AE6B, 4, tracks)
  mkv_audio_clusters(segment_body, events, discard_padding)
  let segment : Array[Byte] = []
  webm_elem(segment, 0x18538067, 4, segment_body)
  let out : Array[Byte] = []
  for b in ebml {
    out.push(b)
  }
  for b in segment {
    out.push(b)
  }
  Bytes::from_array(out)
}
