///|
/// Bridge between the restricted MXF OP1a demuxer and the media/CLI layer:
/// structural metadata JSON, probe envelope pieces, and PCM audio extraction.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mxf_streams_json(demux : @format_decode.MxfDemux) -> Array[Json] {
  let streams : Array[Json] = []
  for s in demux.streams {
    let duration = if s.time_base_den > 0 {
      s.duration.to_double() * s.time_base_num.to_double() /
      s.time_base_den.to_double()
    } else {
      0.0
    }
    if s.media_type.equal(@format_shared.MediaType::Video) {
      streams.push({
        "index": s.index,
        "codec_type": "video",
        "codec_name": s.codec,
        "width": s.width,
        "height": s.height,
        "r_frame_rate": probe_rational(
          s.time_base_den.to_int64(),
          s.time_base_num.to_int64(),
        ),
        "duration": duration,
        "time_base_num": s.time_base_num,
        "time_base_den": s.time_base_den,
        "track_number": s.track_number,
      })
    } else {
      streams.push({
        "index": s.index,
        "codec_type": "audio",
        "codec_name": s.codec,
        "sample_rate": s.sample_rate,
        "channels": s.channels,
        "bits_per_sample": s.bits_per_sample,
        "duration": duration,
        "time_base_num": s.time_base_num,
        "time_base_den": s.time_base_den,
        "track_number": s.track_number,
      })
    }
  }
  streams
}

///|
fn mxf_format_json(demux : @format_decode.MxfDemux) -> Json {
  let streams = mxf_streams_json(demux)
  {
    "format_name": "mxf",
    "nb_streams": streams.length(),
    "duration": demux.duration_seconds(),
  }
}

///|
/// Structural metadata of an MXF OP1a file as a JSON object: format name,
/// duration, stream descriptors and index-table counts.
pub fn mxf_metadata(data : Bytes) -> Json raise {
  let demux = require(@format_decode.av_mxf_open(data))
  let streams = mxf_streams_json(demux)
  {
    "format_name": "mxf",
    "nb_streams": streams.length(),
    "duration": demux.duration_seconds(),
    "streams": Json::array(streams),
    "index_entries": demux.index.length(),
    "index_rate_num": demux.index_rate_num,
    "index_rate_den": demux.index_rate_den,
  }
}

///|
/// Extract the first audio stream of an MXF OP1a file to signed 16-bit WAV.
/// Supported codecs are the PCM variants named by the demuxer: pcm_s16le,
/// pcm_s16be, pcm_s24le, pcm_s24be, pcm_s32le, pcm_s32be, pcm_alaw and
/// pcm_mulaw. H.264/HEVC/MPEG video essence is ignored.
pub fn mxf_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_mxf_open(data))
  let mut chosen : @format_decode.MxfStream? = None
  for stream in demux.streams {
    if chosen is None &&
      stream.media_type.equal(@format_shared.MediaType::Audio) {
      chosen = Some(stream)
    }
  }
  guard chosen is Some(stream) else { fail("mxf: no audio stream found") }
  let codec = stream.codec
  guard codec == "pcm_s16le" ||
    codec == "pcm_s16be" ||
    codec == "pcm_s24le" ||
    codec == "pcm_s24be" ||
    codec == "pcm_s32le" ||
    codec == "pcm_s32be" ||
    codec == "pcm_alaw" ||
    codec == "pcm_mulaw" else {
    fail("mxf: unsupported audio codec \{codec}")
  }
  let chunks : Array[Byte] = []
  for packet in demux.packets {
    if packet.stream_index == stream.index {
      let payload = require(demux.packet_data(data, packet))
      for b in payload {
        chunks.push(b)
      }
    }
  }
  let payload = Bytes::from_array(chunks)
  let (samples, bits) = acw_decode_int_samples(payload, codec)
  let mut out_samples = samples
  if stream.duration > 0L && stream.channels > 0 {
    let total = stream.duration.to_int() * stream.channels
    if total > 0 && total < out_samples.length() {
      out_samples = out_samples[:total].to_owned()
    }
  }
  acw_wav_from_samples(out_samples, bits, stream.sample_rate, stream.channels)
}
