// Copyright (c) 2026 the ffmpeg/moonbit contributors
// RIFF tag helpers follow FFmpeg libavformat/riffdec.c and libavformat/riffenc.c.
// Copyright (c) 2000 Fabrice Bellard
///|
/// Container metadata tag writers/readers exposed by the JavaScript API and
/// CLI. WAV `LIST`/`INFO` writing uses the shared RIFF tag implementation in
/// `format_shared/wav_tags.mbt` (FFmpeg `riffenc.c` / `riffdec.c`); FLAC
/// `VORBIS_COMMENT` block writing uses `format_shared/flac_tags.mbt`.

///|
/// Replace the RIFF `LIST`/`INFO` tags of a RIFF/WAVE (or RF64) file with
/// `tags`. Keys are FFmpeg generic metadata names (`title`, `artist`,
/// `album`, `comment`, `date`, `genre`, `copyright`, `language`, `track`,
/// `encoder`, `encoded_by`, `timecode`) or native four-character INFO ids
/// (`INAM`, `IART`, ...); unknown keys are rejected. Empty values are
/// skipped, and an empty tag list removes the INFO chunk. Audio data and all
/// other chunks are preserved and the RIFF/RF64 size is rewritten.
fn media_info_tags_normalize(
  tags : Array[(String, String)],
  container : String,
) -> Array[(String, String)] raise {
  let normalized : Array[(String, String)] = []
  for pair in tags {
    let (key, value) = pair
    let generic = if @format_shared.wav_info_tag(key) != "" {
      key
    } else {
      let mapped = @format_shared.wav_info_key(key)
      if @format_shared.wav_info_tag(mapped) != "" {
        mapped
      } else {
        fail("restricted: unsupported \{container} INFO tag key '\{key}'")
      }
    }
    if value != "" {
      normalized.push((generic, value))
    }
  }
  normalized
}

///|
pub fn wav_set_tags(data : Bytes, tags : Array[(String, String)]) -> Bytes raise {
  let normalized = media_info_tags_normalize(tags, "WAV")
  require(@format_shared.wav_add_tags(data, normalized))
}

///|
/// Replace the FLAC `VORBIS_COMMENT` metadata block with `tags` (arbitrary
/// `KEY=value` Vorbis comment entries; conventional names are uppercase such
/// as `TITLE`, `ARTIST`, `ALBUM`, `DATE`, `GENRE`, `TRACKNUMBER`). Empty keys
/// or keys containing `=`/NUL are rejected, an empty list removes the comment
/// block, and all other metadata blocks plus the audio frames are preserved.
pub fn flac_set_tags(data : Bytes, tags : Array[(String, String)]) -> Bytes raise {
  require(@format_shared.flac_add_tags(data, tags))
}

///|
/// Read the RIFF `LIST`/`INFO` tags of a WAV/RF64 file as generic-key pairs.
pub fn wav_read_tags(data : Bytes) -> Array[(String, String)] raise {
  match @format_shared.wav_read_tags(data) {
    Ok(tags) => tags
    Err(error) => fail(error)
  }
}

///|
/// Read the Wave64 `summarylist` tags as generic-key pairs.
pub fn w64_read_tags(data : Bytes) -> Array[(String, String)] raise {
  require(@format_decode.w64_read_tags(data))
}

///|
/// Replace the Wave64 `summarylist` tags with `tags` (same generic keys or
/// native four-character INFO ids as `wav_set_tags`). All other chunks and
/// the audio payload are preserved; an empty list removes the summarylist.
pub fn w64_set_tags(data : Bytes, tags : Array[(String, String)]) -> Bytes raise {
  let normalized = media_info_tags_normalize(tags, "Wave64")
  require(@format_encode.w64_add_tags(data, normalized))
}

///|
/// Read the tags of an MP3/MPEG audio payload as generic-key pairs: the
/// leading ID3v2 tag when it has entries, otherwise the trailing ID3v1 tag
/// (mirroring FFmpeg `mp3_read_header`, which calls `ff_id3v1_read` only
/// when the ID3v2 metadata dictionary is empty). Files with neither tag
/// return an empty list.
pub fn mp3_read_tags(data : Bytes) -> Array[(String, String)] raise {
  let v2 = require(@format_shared.id3v2_read_tags(data))
  if !v2.is_empty() {
    return v2
  }
  require(@format_shared.id3v1_read_tags(data))
}

///|
/// Replace the leading ID3v2 tag of an MP3/MPEG audio payload with `tags`
/// (written as ID3v2.4; an empty list strips the tag). Generic keys such as
/// `title`/`artist`/`album` become native frames and other keys become `TXXX`.
/// Empty values are skipped; the audio frames and any trailing ID3v1 tag are
/// preserved. The input must contain a readable ID3v2 tag (if present) and
/// valid MPEG audio frames.
pub fn mp3_set_tags(data : Bytes, tags : Array[(String, String)]) -> Bytes raise {
  let normalized : Array[(String, String)] = []
  for pair in tags {
    let (key, value) = pair
    if key == "" ||
      key.contains("=") ||
      key.contains("\u{0}") ||
      value.contains("\u{0}") {
      fail("restricted: invalid ID3v2 tag key or value")
    }
    if value != "" {
      normalized.push((key, value))
    }
  }
  match @format_shared.id3v2_read_tags(data) {
    Ok(_) => ()
    Err(error) => fail(error)
  }
  match @format_shared.av_mp3_open(data) {
    Ok(_) => ()
    Err(error) => fail(error)
  }
  require(@format_shared.id3v2_add_tags(data, normalized))
}

///|
/// Read the trailing ID3v1 tag as generic-key pairs regardless of a leading
/// ID3v2 tag; files without a `TAG` trailer return an empty list.
pub fn mp3_read_id3v1(data : Bytes) -> Array[(String, String)] raise {
  require(@format_shared.id3v1_read_tags(data))
}

///|
/// Replace (or remove) the trailing ID3v1 tag with `tags`, preserving the
/// leading ID3v2 tag and the audio frames. Only the ID3v1 fields (`title`,
/// `artist`, `album`, `date`, `comment`, `track`, `genre`; generic or native
/// frame ids) are written; empty values are skipped and an empty list (or
/// only unrepresentable fields) removes the trailer. The input must contain
/// a readable ID3v2 tag (if present) and valid MPEG audio frames.
pub fn mp3_set_id3v1(data : Bytes, tags : Array[(String, String)]) -> Bytes raise {
  let normalized : Array[(String, String)] = []
  for pair in tags {
    let (key, value) = pair
    if key == "" ||
      key.contains("=") ||
      key.contains("\u{0}") ||
      value.contains("\u{0}") {
      fail("restricted: invalid ID3v1 tag key or value")
    }
    if value != "" {
      normalized.push((key, value))
    }
  }
  match @format_shared.id3v2_read_tags(data) {
    Ok(_) => ()
    Err(error) => fail(error)
  }
  match @format_shared.av_mp3_open(data) {
    Ok(_) => ()
    Err(error) => fail(error)
  }
  require(@format_shared.id3v1_add_tags(data, normalized))
}

///|
/// Read the FLAC `VORBIS_COMMENT` entries as generic-key pairs.
pub fn flac_read_tags(data : Bytes) -> Array[(String, String)] raise {
  match @format_shared.flac_read_tags(data) {
    Ok(tags) => tags
    Err(error) => fail(error)
  }
}

///|
/// Convert tag key/value pairs to a JSON object (later duplicate keys win).
pub fn tags_json(tags : Array[(String, String)]) -> Json {
  let map : Map[String, Json] = Map([])
  for pair in tags {
    map.set(pair.0, Json::string(pair.1))
  }
  Json::object(map)
}

///|
/// Read the container-level `Tags` SimpleTag pairs of a Matroska/WebM file
/// (track/chapter/attachment-targeted Tags are skipped).
pub fn mkv_read_tags(data : Bytes) -> Array[(String, String)] raise {
  mkv_read_probe_tags(data)
}

///|
/// Append a Matroska/WebM `Tags` element with `tags` before the first Cluster,
/// updating SeekHead/Cues positions that point past the insertion point.
/// Existing Tags are preserved and duplicate keys follow Matroska's additive
/// order (later entries win in readers that keep the last value).
pub fn mkv_add_tags(
  data : Bytes,
  tags : Array[(String, String)],
) -> Bytes raise {
  require(@format_encode.mkv_add_tags(data, tags))
}

///|
/// Replace all Matroska/WebM `Tags` elements before the first Cluster with one
/// container-level `Tags` element carrying `tags`, updating SeekHead/Cues
/// positions that refer to the shifted Clusters. Targeted tags inside the
/// replaced elements are removed too; an empty list writes an empty Tags
/// element (or leaves a file without Tags unchanged).
pub fn mkv_set_tags(
  data : Bytes,
  tags : Array[(String, String)],
) -> Bytes raise {
  require(@format_encode.mkv_set_tags(data, tags))
}
///|
/// Read the Broadcast Wave `bext` chunk of a RIFF/WAVE or RF64 file. Returns
/// `None` when the file has no `bext` chunk; malformed RIFF or bext input
/// raises an error.
pub fn wav_read_bext(data : Bytes) -> @format_shared.WavBext? raise {
  let chunks = match @format_shared.wav_tags_chunks(data) {
    Some(c) => c
    None => fail("EINVAL: not a RIFF/WAVE file")
  }
  let mut found = false
  for chunk in chunks {
    if chunk.id == "bext" {
      found = true
    }
  }
  if !found {
    return None
  }
  match @format_shared.wav_read_bext(data) {
    Some(bext) => Some(bext)
    None => fail("EINVAL: malformed WAV bext chunk")
  }
}

///|
/// Set (`Some`) or remove (`None`) the RIFF/RF64 `bext` chunk, preserving
/// every other chunk and the audio data.
pub fn wav_set_bext(
  data : Bytes,
  bext : @format_shared.WavBext?,
) -> Bytes raise {
  require(@format_shared.wav_set_bext(data, bext))
}

///|
/// Build a `bext` chunk from string fields: `umid` is empty or `0x`-prefixed
/// hex (1-64 bytes) and `time_reference` is a decimal UInt64.
pub fn wav_set_bext_strings(
  data : Bytes,
  description : String,
  originator : String,
  originator_reference : String,
  origination_date : String,
  origination_time : String,
  time_reference : String,
  umid : String,
  coding_history : String,
) -> Bytes raise {
  let time = require(@format_shared.wav_bext_time_reference_parse(time_reference))
  let umid_bytes = if umid == "" {
    Bytes::from_array([])
  } else {
    require(@format_shared.wav_bext_umid_from_hex(umid))
  }
  let bext = @format_shared.WavBext::new(
    description=description,
    originator=originator,
    originator_reference=originator_reference,
    origination_date=origination_date,
    origination_time=origination_time,
    time_reference=time,
    umid=umid_bytes,
    coding_history=coding_history,
  )
  require(@format_shared.wav_set_bext(data, Some(bext)))
}

///|
/// Remove the `bext` chunk from a WAV/RF64 file (unchanged when absent).
pub fn wav_remove_bext(data : Bytes) -> Bytes raise {
  require(@format_shared.wav_set_bext(data, None))
}

///|
/// `bext` metadata as JSON (snake_case field names, `time_reference` as a
/// decimal string, `umid` as `0x`-prefixed uppercase hex).
pub fn wav_bext_json(bext : @format_shared.WavBext) -> Json {
  {
    "description": bext.description,
    "originator": bext.originator,
    "originator_reference": bext.originator_reference,
    "origination_date": bext.origination_date,
    "origination_time": bext.origination_time,
    "time_reference": @format_shared.wav_bext_time_reference_string(
      bext.time_reference,
    ),
    "umid": @format_shared.wav_bext_umid_hex(bext.umid),
    "coding_history": bext.coding_history,
  }
}

///|
fn wav_bext_probe_pairs(
  bext : @format_shared.WavBext,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  if bext.description != "" {
    out.push(("comment", bext.description))
  }
  if bext.originator != "" {
    out.push(("encoded_by", bext.originator))
  }
  if bext.originator_reference != "" {
    out.push(("originator_reference", bext.originator_reference))
  }
  if bext.origination_date != "" {
    out.push(("date", bext.origination_date))
  }
  if bext.origination_time != "" {
    out.push(("creation_time", bext.origination_time))
  }
  out.push(
    (
      "time_reference",
      @format_shared.wav_bext_time_reference_string(bext.time_reference),
    ),
  )
  let mut has_umid = false
  for i in 0..<bext.umid.length() {
    if bext.umid[i] != b'\x00' {
      has_umid = true
    }
  }
  if has_umid {
    out.push(("umid", @format_shared.wav_bext_umid_hex(bext.umid)))
  }
  if bext.coding_history != "" {
    out.push(("coding_history", bext.coding_history))
  }
  out
}

///|
/// Validate and normalize APEv2 tag entries for WavPack files. Keys must be
/// 1-255 printable ASCII characters (`0x20`-`0x7E`) without `=` or NUL;
/// values cannot contain NUL. Empty values are skipped.
fn media_ape_tags_normalize(
  tags : Array[(String, String)],
  container : String,
) -> Array[(String, String)] raise {
  let normalized : Array[(String, String)] = []
  for pair in tags {
    let (key, value) = pair
    if key.length() < 1 ||
      key.length() > 255 ||
      key.contains("=") ||
      value.contains("\u{0}") {
      fail("restricted: invalid \{container} tag key or value")
    }
    for i in 0..<key.length() {
      let c = key[i].to_int()
      if c < 0x20 || c > 0x7E {
        fail("restricted: invalid \{container} tag key or value")
      }
    }
    if value != "" {
      normalized.push((key, value))
    }
  }
  normalized
}

///|
/// Read the trailing APEv2 tag of a WavPack `.wv` file as key/value pairs
/// (keys keep the case stored in the tag, values are decoded as UTF-8).
/// Files without an APEv2 tag return an empty list; non-WavPack or malformed
/// input raises an error.
pub fn wavpack_read_tags(data : Bytes) -> Array[(String, String)] raise {
  let demux = require(@format_decode.av_wv_open(data))
  demux.tags
}

///|
/// Replace the trailing APEv2 tag of a WavPack `.wv` file with `tags`
/// (keys: 1-255 printable ASCII characters without `=`; values UTF-8 without
/// NUL; empty values are skipped). An empty list removes the tag, audio
/// blocks and any ID3v1 trailer are preserved, and the input must be a valid
/// WavPack stream.
pub fn wavpack_set_tags(
  data : Bytes,
  tags : Array[(String, String)],
) -> Bytes raise {
  let normalized = media_ape_tags_normalize(tags, "WavPack")
  match @format_decode.av_wv_open(data) {
    Ok(_) => ()
    Err(error) => fail(error)
  }
  let (tag_start, _) = @format_decode.av_ape_parse_tag(data)
  let audio_end = if tag_start > 0L && tag_start <= data.length().to_int64() {
    tag_start.to_int()
  } else {
    data.length()
  }
  let out : Array[Byte] = []
  for i in 0..<audio_end {
    out.push(data[i])
  }
  @format_encode.av_ape_write_tag(out, normalized)
  Bytes::from_array(out)
}

///|
/// WAV probe tags: the RIFF `LIST`/`INFO` pairs plus the `bext` fields under
/// FFmpeg's metadata names (`comment`, `encoded_by`, `originator_reference`,
/// `date`, `creation_time`, `time_reference`, `umid`, `coding_history`).
pub fn wav_probe_tags(data : Bytes) -> Array[(String, String)] raise {
  let info = wav_read_tags(data)
  let bext = wav_read_bext(data) catch { _ => None }
  match bext {
    Some(b) => {
      let out : Array[(String, String)] = []
      for pair in info {
        out.push(pair)
      }
      for pair in wav_bext_probe_pairs(b) {
        out.push(pair)
      }
      out
    }
    None => info
  }
}