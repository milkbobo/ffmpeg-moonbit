// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_arnndn.c.
// Copyright (c) 2018 Gregor Richards
// Copyright (c) 2017 Mozilla
// Copyright (c) 2005-2009 Xiph.Org Foundation
// Copyright (c) 2007-2008 CSIRO
// Copyright (c) 2008-2011 Octasic Inc.
// Copyright (c) Jean-Marc Valin
// Copyright (c) 2019 Paul B Mahol
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions
// are met:
//
// - Redistributions of source code must retain the above copyright
//   notice, this list of conditions and the following disclaimer.
//
// - Redistributions in binary form must reproduce the above copyright
//   notice, this list of conditions and the following disclaimer in the
//   documentation and/or other materials provided with the distribution.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// ``AS IS'' AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED.  IN NO EVENT SHALL THE FOUNDATION OR
// CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

///|
fn pcm_parse_arnndn(options : String) -> PcmEdit raise {
  let filter = "arnndn"
  let mut model = ""
  let mut model_set = false
  let mut mix = Float::from_double(1.0)
  let keys = ["model", "mix"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "model" | "m" => {
        model = value
        model_set = true
      }
      "mix" =>
        mix = Float::from_double(
          pcm_filter_number(filter, key, value, -1.0, 1.0),
        )
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  guard model_set && model != "" else {
    fail("decode-audio: arnndn requires model")
  }
  ARnndn(model~, mix~)
}
