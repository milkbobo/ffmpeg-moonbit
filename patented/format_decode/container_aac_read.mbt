// AAC container reads, moved out of libavformat on 2026-12-09: the
// ADTS-versus-raw-frame sniff and AudioSpecificConfig synthesis that
// WAV/Wave64, AVI and CAF share, plus CAF's packet-duration check. The
// containers keep their own index walk and type conversion; only the byte
// handling lives here.
//
// FFmpeg n9.0.3 libavformat/wavdec.c, avidec.c and cafdec.c.
// Copyright (c) 2001 Fabrice Bellard
// Copyright (c) 2007 Justin Ruggles
// Copyright (c) 2009 Peter Ross
// Copyright (c) 2001, 2002 Fabrice Bellard
// Copyright (c) 2009 Daniel Verkamp
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Build the AudioSpecificConfig from the ADTS header of `packet`. WAV and AVI
/// need it because ADTS in those containers carries no `fmt`-chunk ASC, so the
/// first frame header is the only authority for the object type, sampling
/// index and channel configuration.
pub fn adts_frame_asc(packet : Bytes) -> Result[Bytes, String] {
  let size = @patented_shared.av_aac_adts_header_size
  if packet.length() < size {
    return Err("adts: truncated header")
  }
  let hdr = packet.clamped_view(start=0, end=size).to_owned()
  match @patented_shared.ff_adts_header_parse_buf(hdr) {
    Ok(h) => Ok(ts_adts_to_asc(h.object_type, h.sampling_index, h.chan_config))
    Err(e) => Err(e)
  }
}

///|
/// Layout of an AAC data chunk in a WAV/Wave64 file, as
/// `(track, asc, raw_whole)`. Genuine ADTS-in-WAV starts with a parseable ADTS
/// header and is reframed into access units; `RAW_AAC1` (how ffmpeg itself
/// writes AAC in WAV: raw frames with the ASC in the `fmt` cbSize tail) has
/// none, and the C parser only cuts that byte run at accidental sync words, so
/// the whole chunk stays one packet (`raw_whole`).
pub fn wav_aac_layout(
  data : Bytes,
  data_ofs : Int64,
  data_size : Int64,
) -> (RawAudioTrack?, Bytes, Bool) {
  if data_size <= 8L {
    return (None, b"", false)
  }
  let sniff = data
    .clamped_view(
      start=data_ofs.to_int(),
      end=(data_ofs +
        @patented_shared.av_aac_adts_header_size.to_int64()).to_int(),
    )
    .to_owned()
  match adts_frame_asc(sniff) {
    Ok(asc) => {
      let blob = data[data_ofs.to_int():(data_ofs + data_size).to_int()].to_owned()
      match av_adts_open(blob) {
        Ok(track) => (Some(track), asc, false)
        Err(_) => (None, b"", false)
      }
    }
    Err(_) => (None, b"", true)
  }
}

///|
/// CAF packet-table check for AAC: every packet's frame count must be a whole
/// number of AAC frames, otherwise the table and the AudioSpecificConfig
/// disagree about the stream.
pub fn caf_check_aac_packet(
  frames : Int32,
  frame_length : Int32,
) -> Result[Unit, String] {
  if frame_length > 0 && frames % frame_length != 0 {
    return Err("caf: AAC packet duration does not match AudioSpecificConfig")
  }
  Ok(())
}
