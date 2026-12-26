// Connect DVB Opus packet indexes to the complete playback facade.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn playback_ts_index_opus(
  demux : TsDemux,
  stream_index : Int32,
  extra : Bytes,
  output : Map[Int32, TsAudioPes],
) -> Unit raise MediaError {
  let (es, pes) = ts_join_audio_pes(demux, stream_index)
  let units = match @pending_format_decode.ts_opus_index(es, extra) {
    Ok(value) => value
    Err(error) => raise DemuxError(error)
  }
  let frames : Array[TsAudioFrame] = units.map(unit => {
    let (start, end, samples) = unit
    { start, end, data: es[start:end].to_owned(), samples, keyframe: true }
  })
  ts_index_audio_frames(demux, stream_index, 48000, pes, frames, output)
}
