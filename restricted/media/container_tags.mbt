///|
/// Container metadata tag writers/readers exposed by the JavaScript API and
/// CLI. WAV `LIST`/`INFO` writing uses the shared RIFF tag implementation in
/// `format_shared/wav_tags.mbt` (FFmpeg `riffenc.c` / `riffdec.c`).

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
