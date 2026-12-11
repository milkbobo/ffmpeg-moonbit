// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_deesser.c, which is MIT licensed and not under the LGPL.
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Upstream notice:
// Copyright (c) 2018 Chris Johnson
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

///|
fn pcm_parse_deesser(options : String) -> PcmEdit raise {
  let filter = "deesser"
  let mut intensity = 0.0
  let mut max = 0.5
  let mut frequency = 0.5
  let mut mode : @avfilter.AudioDeesserMode = Output
  for pair in pcm_effect_options(filter, options, ["i", "m", "f", "s"]) {
    let (key, value) = pair
    match key {
      "i" =>
        intensity = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "m" => max = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "f" => frequency = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "s" => {
        guard @avfilter.AudioDeesserMode::from_name(value) is Some(selected) else {
          fail("decode-audio: unsupported deesser mode \{value}")
        }
        mode = selected
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  Deesser(intensity, max, frequency, mode)
}
