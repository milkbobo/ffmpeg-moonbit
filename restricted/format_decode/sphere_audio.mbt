// NIST SPHERE reading split on 2026-12-09 from the FFmpeg n9.0.3 nistspheredec.c port.
// Copyright (c) 2012 Paul B Mahol.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {probe_ascii, sphere_encodings, sphere_magic}

///|
pub fn probe_sphere(pd : ProbeData) -> Int32 {
  if pd.buf.length() >= 8 && pd.buf[:8] == sphere_magic {
    probe_score_max
  } else {
    0
  }
}

///|
pub fn sphere_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard probe_sphere(ProbeData::new(data)) > 0 else {
    return Err("sphere: invalid signature")
  }
  let mut line_end = 8
  while line_end < data.length() && data[line_end] != b'\n' && line_end - 8 < 32 {
    line_end += 1
  }
  guard line_end < data.length() && data[line_end] == b'\n' else {
    return Err("sphere: missing header size")
  }
  let start = @string.parse_int(
    probe_ascii(data[8:line_end].to_owned())[:].trim(),
  ) catch {
    _ => return Err("sphere: invalid header size")
  }
  guard start > line_end + 1 && start <= data.length() else {
    return Err("sphere: truncated header")
  }
  let header = probe_ascii(data[line_end + 1:start].to_owned())
  let mut rate = 0
  let mut channels = 0
  let mut width = 0
  let mut valid_bits = 0
  let mut coding = "pcm"
  let mut order = "01"
  let mut ended = false
  for raw_line in header.split("\n") {
    let line = raw_line.trim()
    if line == "end_head" {
      ended = true
      break
    }
    let fields = line
      .replace_all(old="\t", new=" ")
      .split(" ")
      .filter(field => !field.is_empty())
      .take(3)
      .collect()
    match fields {
      [key, "-i", value] =>
        match key {
          "sample_rate"
          | "channel_count"
          | "sample_n_bytes"
          | "sample_sig_bits" => {
            let num = @string.parse_int(value) catch {
              _ => return Err("sphere: invalid numeric field")
            }
            match key {
              "sample_rate" => rate = num
              "channel_count" => channels = num
              "sample_n_bytes" => width = num
              _ => valid_bits = num
            }
          }
          _ => ()
        }
      ["sample_coding", _, value] => coding = value.to_lower().to_owned()
      ["sample_byte_format", _, value] => order = value.to_lower().to_owned()
      _ => ()
    }
  }
  guard ended && rate > 0 && channels > 0 && channels <= 512 else {
    return Err("sphere: missing end_head or invalid stream parameters")
  }
  if coding == "mu-law" || (coding == "pcm" && order == "mu-law") {
    coding = "ulaw"
  }
  if width == 0 && valid_bits > 0 && valid_bits <= 32 {
    width = (valid_bits + 7) / 8
  }
  if width == 0 && (coding == "alaw" || coding == "ulaw") {
    width = 1
  }
  guard width >= 1 && width <= 4 && valid_bits >= 0 && valid_bits <= width * 8 else {
    return Err("sphere: invalid sample width")
  }
  let be = match order {
    "01" | "012" | "0123" => false
    "10" | "210" | "3210" => true
    "1" | "mu-law" if width == 1 => false
    _ => return Err("sphere: unsupported sample byte order")
  }
  for (little, name, _, bytes, big) in sphere_encodings {
    if name == coding && bytes == width {
      guard (data.length() - start) % (width * channels) == 0 else {
        return Err("sphere: incomplete PCM frame")
      }
      return Ok(
        raw_pcm_track(
          data.length(),
          start,
          if be {
            big
          } else {
            little
          },
          rate,
          channels,
          width,
        ),
      )
    }
  }
  Err("sphere: unsupported encoding")
}
