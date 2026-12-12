// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_hdcd.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_hdcd(options : String) -> PcmEdit raise {
  let filter = "hdcd"
  let mut process_stereo = true
  let mut cdt_ms = 2000
  let mut force_pe = false
  let mut analyze_mode : @avfilter.HdcdAnalyzeMode = @avfilter.Off
  let mut bits_per_sample = 16
  for
    pair in pcm_effect_options(filter, options, [
      "process_stereo", "cdt_ms", "force_pe", "analyze_mode", "bits_per_sample",
      "disable_autoconvert",
    ]) {
    let (key, value) = pair
    match key {
      "process_stereo" => process_stereo = pcm_parse_bool(filter, value)
      "cdt_ms" => cdt_ms = pcm_filter_int(filter, key, value, 100, 60000)
      "force_pe" => force_pe = pcm_parse_bool(filter, value)
      "analyze_mode" =>
        analyze_mode = match value {
          "off" | "0" => @avfilter.Off
          "lle" | "1" => @avfilter.Lle
          "pe" | "2" => @avfilter.Pe
          "cdt" | "3" => @avfilter.Cdt
          "tgm" | "4" => @avfilter.Tgm
          _ => fail("decode-audio: unsupported \{filter} analyze_mode \{value}")
        }
      "bits_per_sample" =>
        bits_per_sample = match value {
          "16" => 16
          "20" => 20
          "24" => 24
          _ => fail("decode-audio: unsupported \{filter} bits_per_sample \{value}")
        }
      // The CLI never converts the input format, which is what this asks.
      "disable_autoconvert" => ignore(pcm_parse_bool(filter, value))
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  Hdcd(process_stereo~, cdt_ms~, force_pe~, analyze_mode~, bits_per_sample~)
}
