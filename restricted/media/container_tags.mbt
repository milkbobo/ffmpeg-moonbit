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
pub fn wav_set_tags(data : Bytes, tags : Array[(String, String)]) -> Bytes raise {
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
        fail("restricted: unsupported WAV INFO tag key '\{key}'")
      }
    }
    if value != "" {
      normalized.push((generic, value))
    }
  }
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
