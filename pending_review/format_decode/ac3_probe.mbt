// AC-3 / E-AC-3 elementary stream probing, moved from libavformat
// (probe_elementary.mbt) on 2026-12-09. Behavior follows the
// `ac3_eac3_probe` of FFmpeg 9.0.3 `libavformat/ac3dec.c`; the frame header
// parser is shared with the decoder via `pending_review/ac3_shared`.
// Copyright (c) 2007 Justin Ruggles <justin.ruggles@gmail.com>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// `ac3_eac3_probe`: walk AC-3 sync words, validating each frame header and
/// its AV_CRC_16_ANSI trailer (MSB-first, poly 0x8005). `bitstream_id > 10` marks the stream as E-AC-3, so
/// the AC-3 and E-AC-3 demuxers score the same bytes differently.
pub fn probe_ac3_eac3(pd : ProbeData, expect_eac3 : Bool) -> Int32 {
  let buf = pd.buf
  let end = buf.length()
  let crc_ctx = match @libavutil.av_crc_init(false, 16, 0x8005) {
    Ok(ctx) => ctx
    Err(_) => []
  }
  let mut max_frames = 0
  let mut first_frames = 0
  let mut is_eac3 = false
  let mut pos = 0
  while pos < end {
    let b0 = pb_u8(buf, pos).reinterpret_as_int()
    let b1 = pb_u8(buf, pos + 1).reinterpret_as_int()
    let sync_plain = b0 == 0x0B && b1 == 0x77
    let sync_swapped = b0 == 0x77 && b1 == 0x0B
    // The C only requires a sync word once past the first byte; position 0 is
    // always attempted (the file may start mid-header).
    if pos > 0 && !sync_plain && !sync_swapped {
      pos = pos + 1
      continue
    }
    let mut buf2 = pos
    let mut frames = 0
    while buf2 < end {
      if pb_u8(buf, buf2) == 0x01_U && pb_u8(buf, buf2 + 1) == 0x10_U {
        if buf2 + 16 > end {
          break
        }
        buf2 = buf2 + 16
      }
      // 0x772B streams are 16-bit byte-swapped: the header and the CRC are
      // both computed over the swapped copy, as the C does.
      let header_bytes = if sync_swapped {
        let swapped : Array[Byte] = []
        for k in 0..<8 {
          if k % 2 == 0 {
            swapped.push(pb_byte(buf, buf2 + k + 1))
          } else {
            swapped.push(pb_byte(buf, buf2 + k))
          }
        }
        Bytes::from_array(swapped[:])
      } else {
        // The C passes the rest of the window (`end - buf2`); the header only
        // needs the first bytes, so cap the copy to keep probing linear.
        buf[buf2:(buf2 + 64).min(end)].to_owned()
      }
      let header = match @ac3_shared.ac3_parse_header(header_bytes) {
        Ok(h) => h
        Err(_) => break
      }
      let frame_size = header.frame_size
      if frame_size <= 0 || buf2 + frame_size > end {
        break
      }
      let crc_body = if sync_swapped {
        let swapped : Array[Byte] = []
        if frame_size < 8 {
          break
        }
        for k in 0..<frame_size {
          if k % 2 == 0 {
            swapped.push(pb_byte(buf, buf2 + k + 1))
          } else {
            swapped.push(pb_byte(buf, buf2 + k))
          }
        }
        Bytes::from_array(swapped[2:])
      } else {
        buf[buf2 + 2:buf2 + frame_size].to_owned()
      }
      if @libavutil.av_crc(crc_ctx, 0U, crc_body) != 0U {
        break
      }
      if header.bitstream_id > 10 {
        is_eac3 = true
      }
      frames = frames + 1
      buf2 = buf2 + frame_size
    }
    max_frames = max_frames.max(frames)
    if pos == 0 {
      first_frames = frames
    }
    pos = pos + 1
  }
  if is_eac3 != expect_eac3 {
    return 0
  }
  if first_frames >= 7 {
    probe_score_extension + 2
  } else if max_frames > 200 {
    probe_score_extension
  } else if max_frames >= 4 {
    probe_score_extension / 2
  } else if max_frames >= 1 {
    1
  } else {
    0
  }
}

///|
/// `ac3_probe`. */
pub fn probe_ac3(pd : ProbeData) -> Int32 {
  probe_ac3_eac3(pd, false)
}

///|
/// `eac3_probe`. */
pub fn probe_eac3(pd : ProbeData) -> Int32 {
  probe_ac3_eac3(pd, true)
}
