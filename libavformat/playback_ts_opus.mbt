// Opus MPEG-TS playback indexing (facade wiring). The DVB Opus control
// header parsing and OpusHead synthesis moved to
// `pending_review/format_decode` (ts_opus.mbt) on 2026-12-09 and stay
// visible here through `pending_format_exports.mbt`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
fn playback_ts_index_opus(
  demux : TsDemux,
  stream_index : Int32,
  extra : Bytes,
  output : Map[Int32, TsAudioPes],
) -> Unit raise MediaError {
  let head = match @libavcodec.opus_parse_head(extra) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  let (es, pes) = ts_join_audio_pes(demux, stream_index)
  let frames : Array[TsAudioFrame] = []
  let mut pos = 0
  while pos < es.length() {
    let control = match ts_opus_control(es[pos:]) {
      Ok(v) => v
      Err(e) => raise DemuxError(e)
    }
    let end = pos + control.payload_end
    let payload = es[pos + control.payload_start:end].to_owned()
    let samples = match head.parse_packet(payload) {
      Ok(v) => v[0].packet.total_samples
      Err(e) => raise DemuxError("mpegts: " + e)
    }
    if control.trim_start + control.trim_end > samples {
      raise DemuxError("mpegts: Opus trim exceeds packet duration")
    }
    // Keep the control header with this packet so the decoder can apply
    // the trim to the exact frame, including trims at splice boundaries.
    frames.push({
      start: pos,
      end,
      data: es[pos:end].to_owned(),
      samples,
      keyframe: true,
    })
    pos = end
  }
  ts_index_audio_frames(demux, stream_index, 48000, pes, frames, output)
}
