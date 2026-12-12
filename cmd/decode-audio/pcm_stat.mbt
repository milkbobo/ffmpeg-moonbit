// Statistics filters log their findings the way FFmpeg's av_log does;
// the lines wait here until the signal is through.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
let pcm_stat_lines : Ref[Array[String]] = Ref([])

///|
fn pcm_stat_log(filter : String, line : String) -> Unit {
  pcm_stat_lines.val.push("[Parsed_\{filter}] \{line}")
}

///|
fn pcm_stat_flush() -> Unit {
  for line in pcm_stat_lines.val {
    eprintln(line)
  }
  pcm_stat_lines.val.clear()
}
