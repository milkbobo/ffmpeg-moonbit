///|
/// Probe the wired audio/video container demuxers and return an ffprobe-style
/// JSON envelope, or None when no demuxer accepts the data. Shared by the
/// browser API and the CLI probe command. Formats without container magic
/// (raw GSM/SBC/G.723.1 byte streams) are intentionally not probed here to
/// avoid false positives on arbitrary data.

///|
fn probe_audio_envelope(
  format_name : String,
  codec : String,
  rate : Int32,
  channels : Int32,
  frames : Int64,
) -> Json {
  let format : Json = {
    "format_name": format_name,
    "nb_streams": 1,
    "duration": frames.to_double() / rate.to_double(),
  }
  let stream : Json = {
    "index": 0,
    "codec_type": "audio",
    "codec_name": codec,
    "sample_rate": rate,
    "channels": channels,
  }
  {
    "ok": true,
    "probe": { "format": format, "streams": [stream] },
  }
}

///|
fn probe_video_envelope(
  format_name : String,
  codec : String,
  width : Int,
  height : Int,
  pix_fmt : String,
  duration : Double,
  frame_rate : String,
) -> Json {
  let format : Json = {
    "format_name": format_name,
    "nb_streams": 1,
    "duration": duration,
  }
  let stream : Json = {
    "index": 0,
    "codec_type": "video",
    "codec_name": codec,
    "width": width,
    "height": height,
    "pix_fmt": pix_fmt,
    "r_frame_rate": frame_rate,
  }
  {
    "ok": true,
    "probe": { "format": format, "streams": [stream] },
  }
}

///|
fn probe_audio_envelope_with_tags(
  format_name : String,
  codec : String,
  rate : Int32,
  channels : Int32,
  frames : Int64,
  tags : Array[(String, String)],
) -> Json {
  let envelope = probe_audio_envelope(format_name, codec, rate, channels, frames)
  guard envelope is Object(fields) else { return envelope }
  guard fields.get("probe") is Some(Object(probe_fields)) else { return envelope }
  guard probe_fields.get("format") is Some(Object(fmt_fields)) else { return envelope }
  if tags.is_empty() {
    return envelope
  }
  let tags_map : Map[String, Json] = Map::new()
  for tag in tags {
    let (key, value) = tag
    tags_map.set(key, Json::string(value))
  }
  let fmt_map : Map[String, Json] = Map::new()
  for f in fmt_fields {
    let (k, v) = f
    if k == "tags" { continue }
    fmt_map.set(k, v)
  }
  fmt_map.set("tags", Json::object(tags_map))
  // Rebuild the envelope: { ok, probe: { format (with tags), streams } }.
  let envelope_map : Map[String, Json] = Map::new()
  for f in fields {
    let (k, v) = f
    if k == "probe" { continue }
    envelope_map.set(k, v)
  }
  let inner_map : Map[String, Json] = Map::new()
  for f in probe_fields {
    let (k, v) = f
    if k == "format" { continue }
    inner_map.set(k, v)
  }
  inner_map.set("format", Json::object(fmt_map))
  envelope_map.set("probe", Json::object(inner_map))
  Json::object(envelope_map)
}
///|
pub fn probe_media(bytes : Bytes) -> Json? {
  // Uniform RawAudioTrack containers.
  for entry in [
    ("voc", b => @format_decode.av_voc_open(b)),
    ("pvf", b => @format_decode.av_pvf_open(b)),
    ("epaf", b => @format_decode.av_epaf_open(b)),
    ("svx", b => @format_decode.av_svx_open(b)),
    ("qoa", b => @format_decode.av_qoa_open(b)),
  ] {
    let (name, open) = entry
    match open(bytes) {
      Ok(track) => {
        return Some(
          probe_audio_envelope(
            name,
            track.codec,
            track.sample_rate,
            track.channels,
            track.total_samples,
          ),
        )
      }
      Err(_) => ()
    }
  }
  match @format_decode.av_flac_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("flac", "flac", demux.sample_rate, demux.channels, demux.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_mpc7_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("mpc", "musepack7", demux.sample_rate, 2, (demux.frame_count * 1152).to_int64()),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_mpc8_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("mpc", "musepack8", demux.sample_rate, demux.channels, demux.samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_wv_open(bytes) {
    Ok(demux) => {
      let codec = if demux.is_dsd { "wavpack_dsd" } else { "wavpack" }
      return Some(
        probe_audio_envelope_with_tags("wv", codec, demux.sample_rate, demux.channels, demux.total_samples, demux.tags),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ape_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("ape", "ape", demux.sample_rate, demux.channels, demux.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_shorten_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("shn", "shorten", demux.sample_rate, demux.channels, 0L))
    }
    Err(_) => ()
  }
  match @format_decode.av_tta_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope(
          "tta",
          "tta",
          track.header.sample_rate,
          track.header.channels,
          track.header.total_samples,
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_flac_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope_with_tags("oggflac", "flac", demux.sample_rate, demux.channels, demux.total_samples, demux.tags),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_vorbis_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope_with_tags("ogg", "vorbis", demux.sample_rate, demux.channels, demux.total_samples, demux.tags),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_speex_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope_with_tags("ogg", "speex", demux.rate, demux.channels, demux.total_samples, demux.tags))
    }
    Err(_) => ()
  }
  match @format_decode.av_mlp_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("mlp", "mlp", demux.sample_rate, demux.channels, 0L))
    }
    Err(_) => ()
  }
  match @format_decode.av_truehd_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("truehd", "truehd", demux.sample_rate, demux.channels, 0L))
    }
    Err(_) => ()
  }
  match @format_decode.av_dsf_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope("dsf", track.codec, track.sample_rate, track.channels, track.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_dff_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope("dff", track.codec, track.sample_rate, track.channels, track.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_wsd_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope(
          "wsd",
          demux.track.codec,
          demux.track.sample_rate,
          demux.track.channels,
          demux.track.total_samples,
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_sds_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("sds", "pcm_u32le", demux.sample_rate, demux.channels, demux.duration))
    }
    Err(_) => ()
  }
  match @format_decode.av_aea_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope(
          "aea",
          "atrac1",
          44100,
          track.channels,
          (track.frames.length() * 424).to_int64(),
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_xwma_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("xwma", demux.codec, demux.sample_rate, demux.channels, demux.duration))
    }
    Err(_) => ()
  }
  match @format_decode.av_siff_open(bytes) {
    Ok(demux) =>
      if demux.is_sound_only && demux.streams.length() > 0 {
        let st = demux.streams[0]
        return Some(probe_audio_envelope("siff", st.codec, st.sample_rate, st.channels, 0L))
      } else {
        ()
      }
    Err(_) => ()
  }
  match @format_decode.av_lxf_open(bytes) {
    Ok(demux) =>
      if demux.audio_codec != "" {
        return Some(
          probe_audio_envelope("lxf", demux.audio_codec, demux.sample_rate, demux.channels, demux.duration),
        )
      } else {
        ()
      }
    Err(_) => ()
  }
  match @format_decode.av_swf_open(bytes) {
    Ok(demux) =>
      if demux.codec != "" {
        return Some(
          probe_audio_envelope("swf", demux.codec, demux.sample_rate, demux.channels, demux.duration),
        )
      } else {
        ()
      }
    Err(_) => ()
  }
  match @format_decode.av_wsvqa_open(bytes) {
    Ok(demux) => {
      let mut found = false
      for st in demux.streams {
        if !found && st.sample_rate > 0 {
          found = true
          return Some(probe_audio_envelope("wsvqa", st.codec, st.sample_rate, st.channels, 0L))
        }
      }
    }
    Err(_) => ()
  }
  match @format_decode.av_y4m_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_video_envelope(
          "y4m",
          "rawvideo",
          demux.width,
          demux.height,
          demux.pix_fmt,
          demux.duration_seconds(),
          "\{demux.frame_rate_num}/\{demux.frame_rate_den}",
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ivf_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_video_envelope(
          "ivf",
          demux.codec,
          demux.width,
          demux.height,
          "",
          demux.frame_count.to_double() * demux.time_base_num.to_double() / demux.time_base_den.to_double(),
          "\{demux.time_base_den}/\{demux.time_base_num}",
        ),
      )
    }
    Err(_) => ()
  }
  None
}
