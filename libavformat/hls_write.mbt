///|
/// In-memory HLS VOD packaging for an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4
/// input. Video segments start at keyframes and are cut at the requested target
/// duration. TS output accepts AAC/AC-3/E-AC-3; fMP4 output writes one init
/// segment plus fragmented media segments and accepts AAC/Opus/AC-3/E-AC-3.

///|
/// A complete HLS package. `files` contains the playlist, media segments and
/// (for fMP4) the initialization segment, all relative to one output directory.
pub struct HlsPackage {
  playlist_uri : String
  files : Array[(String, Bytes)]
}

///|
fn hls_mp4_sample(data : Bytes, sample : Mp4Sample) -> Result[Bytes, String] {
  let start = sample.offset.to_int()
  let end = start + sample.size.reinterpret_as_int()
  if start < 0 || end < start || end > data.length() {
    return Err("hls: MP4 sample extends past end of file")
  }
  Ok(data[start:end].to_owned())
}

///|
fn hls_annexb_nal(
  out : Array[Byte],
  data : Bytes,
  start : Int32,
  len : Int32,
  zero_byte~ : Bool = false,
) -> Unit {
  if zero_byte {
    out.push(b'\x00')
  }
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x01')
  for i in 0..<len {
    out.push(data[start + i])
  }
}

///|
/// SPS/PPS records from an avcC, converted to Annex B.
fn hls_avcc_params(avcc : Bytes, zero_byte~ : Bool = false) -> Result[Bytes, String] {
  if avcc.length() < 7 {
    return Err("hls: invalid avcC")
  }
  let out : Array[Byte] = []
  let mut p = 6
  let num_sps = avcc[5].to_int() & 0x1F
  for _ in 0..<num_sps {
    if p + 2 > avcc.length() {
      return Err("hls: truncated avcC SPS length")
    }
    let len = (avcc[p].to_int() << 8) | avcc[p + 1].to_int()
    p += 2
    if len <= 0 || p + len > avcc.length() {
      return Err("hls: truncated avcC SPS")
    }
    hls_annexb_nal(out, avcc, p, len, zero_byte~)
    p += len
  }
  if p >= avcc.length() {
    return Err("hls: missing avcC PPS count")
  }
  let num_pps = avcc[p].to_int()
  p += 1
  for _ in 0..<num_pps {
    if p + 2 > avcc.length() {
      return Err("hls: truncated avcC PPS length")
    }
    let len = (avcc[p].to_int() << 8) | avcc[p + 1].to_int()
    p += 2
    if len <= 0 || p + len > avcc.length() {
      return Err("hls: truncated avcC PPS")
    }
    hls_annexb_nal(out, avcc, p, len, zero_byte~)
    p += len
  }
  Ok(Bytes::from_array(out))
}

///|
/// Convert one length-prefixed H.264 access unit to Annex B and prepend the
/// parameter sets so every TS segment is independently decodable.
fn hls_h264_annexb(avcc : Bytes, sample : Bytes) -> Result[Bytes, String] {
  let params = match hls_avcc_params(avcc) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out = params.to_array()
  let nalu_len = (avcc[4].to_int() & 3) + 1
  let mut p = 0
  while p < sample.length() {
    if p + nalu_len > sample.length() {
      return Err("hls: truncated H.264 NAL length")
    }
    let mut len = 0
    for k in 0..<nalu_len {
      len = (len << 8) | sample[p + k].to_int()
    }
    p += nalu_len
    if len <= 0 || p + len > sample.length() {
      return Err("hls: invalid H.264 NAL length")
    }
    hls_annexb_nal(out, sample, p, len)
    p += len
  }
  Ok(Bytes::from_array(out))
}

///|
/// Parameter-set NALs from an hvcC, converted to Annex B.
fn hls_hvcc_params(hvcc : Bytes, zero_byte~ : Bool = false) -> Result[Bytes, String] {
  if hvcc.length() < 23 {
    return Err("hls: invalid hvcC")
  }
  let out : Array[Byte] = []
  let mut has_vps = false
  let mut has_sps = false
  let mut has_pps = false
  let mut p = 23
  let arrays = hvcc[22].to_int()
  for _ in 0..<arrays {
    if p + 3 > hvcc.length() {
      return Err("hls: truncated hvcC array header")
    }
    let nal_type = hvcc[p].to_int() & 0x3F
    let count = (hvcc[p + 1].to_int() << 8) | hvcc[p + 2].to_int()
    p += 3
    for _ in 0..<count {
      if p + 2 > hvcc.length() {
        return Err("hls: truncated hvcC NAL length")
      }
      let len = (hvcc[p].to_int() << 8) | hvcc[p + 1].to_int()
      p += 2
      if len <= 0 || p + len > hvcc.length() {
        return Err("hls: invalid hvcC NAL length")
      }
      if nal_type >= 32 {
        hls_annexb_nal(out, hvcc, p, len, zero_byte~)
        if nal_type == 32 {
          has_vps = true
        }
        if nal_type == 33 {
          has_sps = true
        }
        if nal_type == 34 {
          has_pps = true
        }
      }
      p += len
    }
  }
  if !has_vps || !has_sps || !has_pps {
    return Err("hls: hvcC is missing VPS/SPS/PPS")
  }
  Ok(Bytes::from_array(out))
}

///|
/// Convert one length-prefixed HEVC access unit to Annex B and prepend the
/// parameter sets so every TS segment is independently decodable.
fn hls_hevc_annexb(hvcc : Bytes, sample : Bytes) -> Result[Bytes, String] {
  let params = match hls_hvcc_params(hvcc) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out = params.to_array()
  let nalu_len = (hvcc[21].to_int() & 3) + 1
  let mut p = 0
  while p < sample.length() {
    if p + nalu_len > sample.length() {
      return Err("hls: truncated HEVC NAL length")
    }
    let mut len = 0
    for k in 0..<nalu_len {
      len = (len << 8) | sample[p + k].to_int()
    }
    p += nalu_len
    if len <= 0 || p + len > sample.length() {
      return Err("hls: invalid HEVC NAL length")
    }
    let nal_type = (sample[p].to_int() >> 1) & 0x3F
    if nal_type < 32 {
      hls_annexb_nal(out, sample, p, len)
    }
    p += len
  }
  Ok(Bytes::from_array(out))
}

///|
fn hls_mp4_tracks(
  movie : Mp4Movie,
) -> Result[(Mp4Track, Mp4Track, String, String), String] {
  let (vi, ai) = match mp4_remux_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err("hls: \{e}")
  }
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let video_codec = mp4_remux_video_codec(video)
  if video_codec != "h264" && video_codec != "hevc" {
    return Err("hls: only H.264 and HEVC video are supported")
  }
  let audio_codec = mp4_remux_audio_codec(audio)
  if audio_codec != "aac" &&
    audio_codec != "opus" &&
    audio_codec != "ac3" &&
    audio_codec != "eac3" {
    return Err("hls: only AAC, Opus, AC-3 and E-AC-3 audio are supported")
  }
  if audio_codec == "opus" &&
    (audio.timescale != audio.sample_rate || audio.sample_rate != 48000U) {
    return Err("hls: Opus audio must use a 48 kHz timescale")
  }
  if (audio_codec == "ac3" || audio_codec == "eac3") &&
    audio.timescale != audio.sample_rate {
    return Err("hls: AC-3/E-AC-3 audio must use its sample rate as timescale")
  }
  if video.samples.length() == 0 || audio.samples.length() == 0 {
    return Err("hls: video and audio tracks must both contain samples")
  }
  if video.timescale == 0U || audio.timescale == 0U {
    return Err("hls: MP4 track has no timescale")
  }
  Ok((video, audio, video_codec, audio_codec))
}

///|
fn hls_segment_ranges(
  video : Mp4Track,
  segment_time : Double,
) -> Result[Array[(Int32, Int32)], String] {
  if !segment_time.is_finite() || segment_time <= 0.0 {
    return Err("hls: segment time must be a positive finite number")
  }
  if !video.samples[0].keyframe {
    return Err("hls: first video sample must be a keyframe")
  }
  let ranges : Array[(Int32, Int32)] = []
  let mut start = 0
  let mut max_end = video.samples[0].pts + video.samples[0].duration.to_int64()
  let mut i = 1
  while i < video.samples.length() {
    let sample = video.samples[i]
    if sample.keyframe {
      let span = sample.dts - video.samples[start].dts
      let seconds = span.to_double() / video.timescale.to_double()
      if seconds >= segment_time && sample.pts >= max_end {
        ranges.push((start, i))
        start = i
        max_end = sample.pts + sample.duration.to_int64()
      } else {
        let end = sample.pts + sample.duration.to_int64()
        if end > max_end {
          max_end = end
        }
      }
    } else {
      let end = sample.pts + sample.duration.to_int64()
      if end > max_end {
        max_end = end
      }
    }
    i += 1
  }
  ranges.push((start, video.samples.length()))
  Ok(ranges)
}

///|
fn hls_range_end_pts(video : Mp4Track, start : Int32, end : Int32) -> Int64 {
  let mut end_pts = video.samples[start].pts +
    video.samples[start].duration.to_int64()
  for i in (start + 1)..<end {
    let sample = video.samples[i]
    let candidate = sample.pts + sample.duration.to_int64()
    if candidate > end_pts {
      end_pts = candidate
    }
  }
  end_pts
}

///|
fn hls_range_duration(video : Mp4Track, start : Int32, end : Int32) -> Double {
  let first = video.samples[start]
  let end_pts = hls_range_end_pts(video, start, end)
  (end_pts - first.pts).to_double() / video.timescale.to_double()
}

///|
fn hls_time_offsets(video : Mp4Track, audio : Mp4Track) -> (Int64, Int64) {
  let mut video_offset = video.samples[0].dts
  for sample in video.samples {
    if sample.dts < video_offset {
      video_offset = sample.dts
    }
  }
  let mut audio_offset = audio.samples[0].dts
  for sample in audio.samples {
    if sample.dts < audio_offset {
      audio_offset = sample.dts
    }
  }
  if video_offset.to_double() / video.timescale.to_double() <=
    audio_offset.to_double() / audio.timescale.to_double() {
    (
      video_offset,
      @libavutil.av_rescale(
        video_offset,
        audio.timescale.to_int64(),
        video.timescale.to_int64(),
      ),
    )
  } else {
    (
      @libavutil.av_rescale(
        audio_offset,
        video.timescale.to_int64(),
        audio.timescale.to_int64(),
      ),
      audio_offset,
    )
  }
}

///|
fn hls_audio_range(
  audio : Mp4Track,
  video_timescale : UInt32,
  cursor : Int32,
  start_pts : Int64,
  end_pts : Int64,
  first : Bool,
) -> Int32 {
  let mut i = cursor
  while i < audio.samples.length() {
    let pts = @libavutil.av_rescale(
      audio.samples[i].pts,
      video_timescale.to_int64(),
      audio.timescale.to_int64(),
    )
    if !first && pts < start_pts {
      i += 1
      continue
    }
    if pts >= end_pts {
      break
    }
    i += 1
  }
  i
}

///|
fn hls_ts_segment(
  data : Bytes,
  video : Mp4Track,
  audio : Mp4Track,
  video_codec : String,
  audio_codec : String,
  extradata : Bytes,
  vstart : Int32,
  vend : Int32,
  astart : Int32,
  aend : Int32,
  video_offset : Int64,
  audio_offset : Int64,
) -> Result[Bytes, String] {
  let video_stream_type = if video_codec == "hevc" { 0x24 } else { 0x1B }
  let audio_stream_type = match audio_codec {
    "aac" => 0x0F
    "ac3" => 0x81
    "eac3" => 0x87
    _ => 0
  }
  if audio_stream_type == 0 {
    return Err("hls: MPEG-TS segments support only AAC, AC-3 and E-AC-3 audio")
  }
  let mux = ts_muxer_new(video_stream_type~, audio_stream_type~)
  if audio_codec == "aac" &&
    mux.enable_adts(
      audio.sample_rate.reinterpret_as_int(),
      audio.channels.reinterpret_as_int(),
    )
    is Err(e) {
    return Err(e)
  }
  for i in vstart..<vend {
    let sample = video.samples[i]
    let payload = match hls_mp4_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let au = if video_codec == "hevc" {
      match hls_hevc_annexb(extradata, payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    } else {
      match hls_h264_annexb(extradata, payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
    let pts = @libavutil.av_rescale(
      sample.pts - video_offset,
      90000L,
      video.timescale.to_int64(),
    )
    let dts = @libavutil.av_rescale(
      sample.dts - video_offset,
      90000L,
      video.timescale.to_int64(),
    )
    mux.write_video(pts, au, dts~)
  }
  for i in astart..<aend {
    let sample = audio.samples[i]
    let payload = match hls_mp4_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let pts = @libavutil.av_rescale(
      sample.pts - audio_offset,
      90000L,
      audio.timescale.to_int64(),
    )
    mux.write_audio(pts, payload)
  }
  Ok(mux.finish())
}

///|
fn hls_fmp4_segment(
  data : Bytes,
  video : Mp4Track,
  audio : Mp4Track,
  vstart : Int32,
  vend : Int32,
  astart : Int32,
  aend : Int32,
  video_offset : Int64,
  audio_offset : Int64,
  sequence : Int32,
) -> Result[Bytes, String] {
  let vsamples : Array[Fmp4Sample] = []
  for i in vstart..<vend {
    let sample = video.samples[i]
    let payload = match hls_mp4_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let cts = (sample.pts - sample.dts).to_int()
    vsamples.push(
      fmp4_sample(
        payload,
        sample.duration.reinterpret_as_int(),
        sample.keyframe,
        cts~,
      ),
    )
  }
  let asamples : Array[Fmp4Sample] = []
  for i in astart..<aend {
    let sample = audio.samples[i]
    let payload = match hls_mp4_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    asamples.push(
      fmp4_sample(payload, sample.duration.reinterpret_as_int(), true),
    )
  }
  let video_base = video.samples[vstart].dts - video_offset
  let audio_base = if astart < aend {
    audio.samples[astart].dts - audio_offset
  } else {
    0L
  }
  fmp4_av_media_segment(
    sequence,
    vsamples,
    asamples,
    video_base_decode_time=video_base,
    audio_base_decode_time=audio_base,
  )
}

///|
fn hls_validate_encryption(
  key : Bytes?,
  key_uri : String,
  iv : Bytes?,
  media_sequence : Int64,
) -> Result[Unit, String] {
  match key {
    None => Ok(())
    Some(material) => {
      if material.length() != 16 {
        return Err("hls: AES-128 key must be 16 bytes")
      }
      if key_uri == "" ||
        key_uri.contains("/") ||
        key_uri.contains("\\") ||
        key_uri.contains("\"") ||
        key_uri.contains("\r") ||
        key_uri.contains("\n") {
        return Err("hls: key URI must be a safe file name")
      }
      match iv {
        Some(value) =>
          if value.length() != 16 {
            return Err("hls: IV must be 16 bytes")
          }
        None => ()
      }
      if media_sequence < 0L {
        return Err("hls: media sequence must be nonnegative")
      }
      Ok(())
    }
  }
}

///|
fn hls_package(
  data : Bytes,
  format : String,
  segment_time : Double,
  playlist_uri : String,
  key : Bytes?,
  key_uri : String,
  iv : Bytes?,
  media_sequence : Int64,
) -> Result[HlsPackage, String] {
  match hls_validate_encryption(key, key_uri, iv, media_sequence) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (video, audio, video_codec, audio_codec) = match hls_mp4_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if format != "fmp4" &&
    audio_codec != "aac" &&
    audio_codec != "ac3" &&
    audio_codec != "eac3" {
    return Err("hls: MPEG-TS segments require AAC, AC-3 or E-AC-3 audio")
  }
  if format == "fmp4" &&
    audio_codec != "aac" &&
    audio_codec != "opus" &&
    audio_codec != "ac3" &&
    audio_codec != "eac3" {
    return Err(
      "hls: fMP4 segments support only AAC, Opus, AC-3 and E-AC-3 audio",
    )
  }
  let extradata = match video.extradata {
    Some(v) => v
    None => return Err("hls: video track has no codec configuration")
  }
  let ranges = match hls_segment_ranges(video, segment_time) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (video_offset, audio_offset) = hls_time_offsets(video, audio)
  let files : Array[(String, Bytes)] = []
  let specs : Array[HlsMediaSegmentSpec] = []
  let mut audio_cursor = 0
  let mut first = true
  for i, range in ranges {
    let (vstart, vend) = range
    let start_pts = video.samples[vstart].pts
    let end_pts = hls_range_end_pts(video, vstart, vend)
    let aend = hls_audio_range(
      audio,
      video.timescale,
      audio_cursor,
      start_pts,
      end_pts,
      first,
    )
    let duration = hls_range_duration(video, vstart, vend)
    let uri = if format == "fmp4" {
      "segment-\{i}.m4s"
    } else {
      "segment-\{i}.ts"
    }
    let segment_result = if format == "fmp4" {
      hls_fmp4_segment(
        data,
        video,
        audio,
        vstart,
        vend,
        audio_cursor,
        aend,
        video_offset,
        audio_offset,
        i + 1,
      )
    } else {
      hls_ts_segment(
        data, video, audio, video_codec, audio_codec, extradata, vstart, vend, audio_cursor,
        aend, video_offset, audio_offset,
      )
    }
    let mut segment = match segment_result {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let mut segment_iv : Bytes? = None
    segment = match key {
      Some(material) => {
        let actual_iv = if format == "fmp4" || iv is Some(_) {
          iv.unwrap_or(hls_iv_from_sequence(media_sequence))
        } else {
          hls_iv_from_sequence(media_sequence + i.to_int64())
        }
        segment_iv = Some(actual_iv)
        match hls_encrypt_aes128(material, actual_iv, segment) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      }
      None => segment
    }
    files.push((uri, segment))
    specs.push(
      HlsMediaSegmentSpec::new(
        uri,
        duration,
        key_uri=if key is Some(_) { Some(key_uri) } else { None },
        key_iv=segment_iv,
      ),
    )
    audio_cursor = aend
    first = false
  }
  let playlist = if format == "fmp4" {
    let audio_entry = if audio_codec == "ac3" || audio_codec == "eac3" {
      let first_frame = match hls_mp4_sample(data, audio.samples[0]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hdr = match @libavcodec.ac3_parse_header(first_frame) {
        Ok(v) => v
        Err(e) => return Err("hls: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      Some(
        if audio_codec == "ac3" {
          mp4_ac3_entry(hdr)
        } else {
          mp4_eac3_entry(hdr)
        },
      )
    } else {
      None
    }
    let mut init = match
      fmp4_av_init_segment(
        video.width,
        video.height,
        video.timescale.reinterpret_as_int(),
        extradata,
        audio.sample_rate.reinterpret_as_int(),
        audio.channels.reinterpret_as_int(),
        video_codec~,
        audio_codec~,
        audio_priming=if audio_codec == "opus" ||
          audio_codec == "ac3" ||
          audio_codec == "eac3" {
          audio.skip_samples
        } else {
          0
        },
        audio_entry~,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let map_iv : Bytes? = if key is Some(_) {
      Some(iv.unwrap_or(hls_iv_from_sequence(media_sequence)))
    } else {
      None
    }
    if key is Some(material) {
      let actual_iv = map_iv.unwrap()
      init = match hls_encrypt_aes128(material, actual_iv, init) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      files.push((key_uri, material))
    }
    files.push(("init.mp4", init))
    hls_write_media_playlist_specs(
      specs,
      version=7,
      playlist_type="VOD",
      map_uri=Some("init.mp4"),
      key_uri=if key is Some(_) { Some(key_uri) } else { None },
      key_iv=map_iv,
    )
  } else {
    if key is Some(material) {
      files.push((key_uri, material))
    }
    hls_write_media_playlist_specs(specs, version=3, playlist_type="VOD")
  }
  files.push((playlist_uri, @utf8.encode(playlist)))
  Ok({ playlist_uri, files, })
}

///|
/// Package an H.264/HEVC+AAC/AC-3/E-AC-3 MP4 as HLS MPEG-TS segments. When
/// `key` is provided, segments are AES-128-CBC encrypted; an omitted `iv` uses
/// the segment media sequence number. Opus audio is rejected for TS output.
pub fn av_hls_write_ts(
  data : Bytes,
  segment_time~ : Double = 2.0,
  playlist_uri~ : String = "index.m3u8",
  key~ : Bytes? = None,
  key_uri~ : String = "key.bin",
  iv~ : Bytes? = None,
  media_sequence~ : Int64 = 0L,
) -> Result[HlsPackage, String] {
  hls_package(
    data, "ts", segment_time, playlist_uri, key, key_uri, iv, media_sequence,
  )
}

///|
/// Package an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 as HLS fMP4 segments. Opus
/// pre-skip is stored in `dOps`; AC-3/E-AC-3 use `dac3`/`dec3` and an `elst`
/// priming time. When `key` is provided, the initialization section and all
/// media segments are AES-128-CBC encrypted with one explicit IV.
pub fn av_hls_write_fmp4(
  data : Bytes,
  segment_time~ : Double = 2.0,
  playlist_uri~ : String = "index.m3u8",
  key~ : Bytes? = None,
  key_uri~ : String = "key.bin",
  iv~ : Bytes? = None,
  media_sequence~ : Int64 = 0L,
) -> Result[HlsPackage, String] {
  hls_package(
    data, "fmp4", segment_time, playlist_uri, key, key_uri, iv, media_sequence,
  )
}

///|
/// Package an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 as HLS with an explicit
/// segment format. TS output accepts AAC/AC-3/E-AC-3; fMP4 accepts
/// AAC/Opus/AC-3/E-AC-3. Encryption arguments follow the format-specific
/// wrappers.
pub fn av_hls_write(
  data : Bytes,
  format~ : String,
  segment_time~ : Double = 2.0,
  playlist_uri~ : String = "index.m3u8",
  key~ : Bytes? = None,
  key_uri~ : String = "key.bin",
  iv~ : Bytes? = None,
  media_sequence~ : Int64 = 0L,
) -> Result[HlsPackage, String] {
  match format.to_lower() {
    "ts" | "mpegts" =>
      av_hls_write_ts(
        data,
        segment_time~,
        playlist_uri~,
        key~,
        key_uri~,
        iv~,
        media_sequence~,
      )
    "fmp4" | "mp4" =>
      av_hls_write_fmp4(
        data,
        segment_time~,
        playlist_uri~,
        key~,
        key_uri~,
        iv~,
        media_sequence~,
      )
    other => Err("hls: unsupported segment format '\{other}'")
  }
}
