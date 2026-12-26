///|
/// Minimal FLV demuxer for the restricted package: parses the FLV header and
/// tag stream, skips audio and script/metadata tags, and decodes video tags
/// carrying Sorenson H.263 / FLV1 (codec ID 2, yuv420p) with the restricted
/// H.263 decoder in FLV1 mode, or Flash Screen Video v1/v2 (codec IDs 3/6,
/// bgr24) with the restricted ScreenVideoDecoder. Other FLV video codecs
/// (VP6, AVC/HEVC) are rejected explicitly.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn flv_be24(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 16) |
  (data[off + 1].to_int() << 8) |
  data[off + 2].to_int()
}

///|
fn flv_be32(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 24) |
  (data[off + 1].to_int() << 16) |
  (data[off + 2].to_int() << 8) |
  data[off + 3].to_int()
}

///|
fn flv_codec_label(codec_id : Int) -> String {
  match codec_id {
    2 => "flv1"
    3 => "screen video"
    4 => "vp6"
    5 => "vp6a"
    6 => "screen video v2"
    7 => "avc"
    _ => "unknown codec \{codec_id}"
  }
}

///|
/// Probe metadata for the first FLV video stream from the `onMetaData`
/// script tag plus the first video tag's codec id.
priv struct FlvProbeInfo {
  codec : String
  width : Int
  height : Int
  pix_fmt : String
  duration : Double
  framerate : Double
}

///|
fn flv_be64(data : Bytes, off : Int) -> Int64 {
  (flv_be32(data, off).to_int64() << 32) |
  (flv_be32(data, off + 4).to_int64() & 0xffffffffL)
}

///|
fn flv_bytes_eq(data : Bytes, off : Int, len : Int, s : String) -> Bool {
  guard len == s.length() else { return false }
  for i in 0..<len {
    if data[off + i].to_int() != s[i].to_int() {
      return false
    }
  }
  true
}

///|
fn flv_probe_info(data : Bytes) -> FlvProbeInfo? {
  if data.length() < 9 ||
    data[0] != b'F' ||
    data[1] != b'L' ||
    data[2] != b'V' ||
    data[3].to_int() != 1 {
    return None
  }
  let header_size = flv_be32(data, 5)
  if header_size < 9 || header_size + 4 > data.length() {
    return None
  }
  let mut pos = header_size + 4
  let mut width = 0.0
  let mut height = 0.0
  let mut duration = 0.0
  let mut framerate = 0.0
  let mut meta_codec = -1
  let mut tag_codec = -1
  let mut max_video_ts = 0
  while pos + 11 <= data.length() {
    let tag_type = data[pos].to_int()
    let data_size = flv_be24(data, pos + 1)
    let payload = pos + 11
    if data_size < 0 ||
      payload > data.length() ||
      data_size > data.length() - payload ||
      payload + data_size + 4 > data.length() {
      return None
    }
    let timestamp = flv_be24(data, pos + 4) |
      (data[pos + 7].to_int() << 24)
    let payload_end = payload + data_size
    if tag_type == 18 &&
      data_size > 13 &&
      data[payload].to_int() == 2 &&
      data[payload + 3:payload + 13] == b"onMetaData"[:] {
      let mut q = payload + 13
      let amf_type = data[q].to_int()
      if amf_type == 8 {
        q += 5
      } else if amf_type == 3 {
        q += 1
      } else {
        q = payload_end
      }
      while q + 2 <= payload_end {
        let klen = (data[q].to_int() << 8) | data[q + 1].to_int()
        q += 2
        if klen == 0 || q + klen >= payload_end {
          break
        }
        let key_off = q
        q += klen
        let vtype = data[q].to_int()
        if vtype == 0 {
          if q + 9 > payload_end {
            break
          }
          let value = flv_be64(data, q + 1).reinterpret_as_double()
          q += 9
          if flv_bytes_eq(data, key_off, klen, "width") {
            width = value
          } else if flv_bytes_eq(data, key_off, klen, "height") {
            height = value
          } else if flv_bytes_eq(data, key_off, klen, "duration") {
            duration = value
          } else if flv_bytes_eq(data, key_off, klen, "framerate") {
            framerate = value
          } else if flv_bytes_eq(data, key_off, klen, "videocodecid") {
            meta_codec = value.to_int()
          }
        } else if vtype == 1 {
          q += 2
        } else if vtype == 2 {
          if q + 3 > payload_end {
            break
          }
          let slen = (data[q + 1].to_int() << 8) | data[q + 2].to_int()
          q += 3 + slen
        } else {
          break
        }
        if q > payload_end {
          break
        }
      }
    } else if tag_type == 9 && data_size >= 1 {
      let flags = data[payload].to_int()
      let frame_type = flags >> 4
      let cid = flags & 0x0f
      if frame_type != 5 && tag_codec < 0 {
        tag_codec = cid
      }
      if timestamp > max_video_ts {
        max_video_ts = timestamp
      }
    }
    pos = payload_end + 4
  }
  let cid = if tag_codec >= 0 { tag_codec } else { meta_codec }
  let (codec, pix_fmt) = match cid {
    2 => ("flv1", "yuv420p")
    3 => ("flashsv", "bgr24")
    6 => ("flashsv2", "bgr24")
    _ => return None
  }
  let w = (width + 0.5).floor().to_int()
  let h = (height + 0.5).floor().to_int()
  if w <= 0 || h <= 0 {
    return None
  }
  if duration <= 0.0 && max_video_ts > 0 {
    duration = max_video_ts.to_double() / 1000.0
  }
  Some({ codec, width: w, height: h, pix_fmt, duration, framerate })
}

///|
/// Decode every video frame of the first video stream in an FLV file in one
/// pass. Returns the summary (`format`, `codec`, `width`, `height`,
/// `pixel_format`, `frame_count`) and packed frames: planar yuv420p for FLV1
/// and packed bgr24 for Flash Screen Video v1/v2.
pub fn flv_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  guard data.length() >= 9 &&
    data[0] == b'F' &&
    data[1] == b'L' &&
    data[2] == b'V' else {
    fail("restricted: input is not an FLV file")
  }
  guard data[3].to_int() == 1 else {
    fail("restricted: unsupported FLV version")
  }
  let header_size = flv_be32(data, 5)
  guard header_size >= 9 && header_size + 4 <= data.length() else {
    fail("restricted: truncated FLV header")
  }
  let mut pos = header_size + 4
  let decoder = @h263.H263Decoder::new_flv1()
  let mut screen_decoder : @legacy.ScreenVideoDecoder? = None
  let mut codec_id_sel = -1
  let mut codec_name = ""
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""
  let mut saw_video_tag = false

  fn flv_append_frames(
    decoded : Array[@h263.H263Frame],
    frames : Array[Bytes],
    width : Int32,
    height : Int32,
    pix_fmt : String,
  ) -> (Int32, Int32, String) raise {
    let mut w = width
    let mut h = height
    let mut fmt = pix_fmt
    for frame in decoded {
      if frames.is_empty() {
        w = frame.width
        h = frame.height
        fmt = frame.pix_fmt
      } else {
        guard frame.width == w && frame.height == h else {
          fail("restricted: FLV stream changes dimensions")
        }
      }
      frames.push(frame.data)
    }
    (w, h, fmt)
  }

  fn flv_append_screen_frames(
    decoded : Array[@legacy.LegacyFrame],
    frames : Array[Bytes],
    width : Int32,
    height : Int32,
    pix_fmt : String,
  ) -> (Int32, Int32, String) raise {
    let mut w = width
    let mut h = height
    let mut fmt = pix_fmt
    for frame in decoded {
      if frames.is_empty() {
        w = frame.width
        h = frame.height
        fmt = frame.pix_fmt
      } else {
        guard frame.width == w && frame.height == h else {
          fail("restricted: FLV stream changes dimensions")
        }
      }
      frames.push(frame.data)
    }
    (w, h, fmt)
  }

  while pos < data.length() {
    guard pos + 11 <= data.length() else {
      fail("restricted: truncated FLV tag header")
    }
    let tag_type = data[pos].to_int()
    let data_size = flv_be24(data, pos + 1)
    let payload = pos + 11
    guard data_size >= 0 && payload <= data.length() &&
      data_size <= data.length() - payload else {
      fail("restricted: truncated FLV tag payload")
    }
    guard payload + data_size + 4 <= data.length() else {
      fail("restricted: truncated FLV previous tag size")
    }
    guard flv_be32(data, payload + data_size) == 11 + data_size else {
      fail("restricted: invalid FLV previous tag size")
    }
    if tag_type == 9 {
      saw_video_tag = true
      guard data_size >= 1 else {
        fail("restricted: empty FLV video tag")
      }
      let flags = data[payload].to_int()
      let frame_type = flags >> 4
      let codec_id = flags & 0x0f
      if frame_type == 5 {
        // Video info/command frame: no picture payload.
      } else {
        guard frame_type >= 1 && frame_type <= 4 else {
          fail("restricted: invalid FLV video frame type")
        }
        if codec_id_sel < 0 {
          codec_id_sel = codec_id
          if codec_id == 2 {
            codec_name = "flv1"
          } else if codec_id == 3 {
            codec_name = "flashsv"
            screen_decoder = Some(@legacy.ScreenVideoDecoder::new(1))
          } else if codec_id == 6 {
            codec_name = "flashsv2"
            screen_decoder = Some(@legacy.ScreenVideoDecoder::new(2))
          } else {
            fail(
              "restricted: unsupported FLV video codec \{flv_codec_label(codec_id)}",
            )
          }
        } else {
          guard codec_id == codec_id_sel else {
            fail("restricted: FLV stream changes video codec")
          }
        }
        guard data_size >= 2 else {
          fail("restricted: empty FLV video packet")
        }
        let packet = data[payload + 1:payload + data_size].to_owned()
        if codec_id == 2 {
          let decoded = decoder.decode(packet)
          guard decoder.error_count() == 0 else {
            fail(
              "restricted: FLV1 decoding produced \{decoder.error_count()} errors",
            )
          }
          let (w, h, fmt) = flv_append_frames(
            decoded,
            frames,
            width,
            height,
            pix_fmt,
          )
          width = w
          height = h
          pix_fmt = fmt
        } else {
          let dec = match screen_decoder {
            Some(d) => d
            None => fail("restricted: missing FLV Screen Video decoder")
          }
          let decoded = dec.decode(packet, frame_type == 1)
          guard dec.error_count() == 0 else {
            fail(
              "restricted: FLV \{codec_name} decoding produced \{dec.error_count()} errors",
            )
          }
          let (w, h, fmt) = flv_append_screen_frames(
            decoded,
            frames,
            width,
            height,
            pix_fmt,
          )
          width = w
          height = h
          pix_fmt = fmt
        }
      }
    }
    pos = payload + data_size + 4
  }

  let flushed = decoder.flush()
  guard decoder.error_count() == 0 else {
    fail("restricted: FLV1 decoding produced \{decoder.error_count()} errors")
  }
  let (w, h, fmt) = flv_append_frames(flushed, frames, width, height, pix_fmt)
  width = w
  height = h
  pix_fmt = fmt
  guard !frames.is_empty() else {
    if saw_video_tag {
      fail("restricted: FLV stream has no decoded frames")
    } else {
      fail("restricted: FLV file has no supported video stream")
    }
  }
  let info : Json = {
    "format": "flv",
    "codec": codec_name,
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "frame_count": frames.length(),
  }
  (info, frames)
}
///|
fn flv_audio_rate_code(sample_rate : Int32) -> Int32? {
  match sample_rate {
    5512 => Some(0)
    11025 => Some(1)
    22050 => Some(2)
    44100 => Some(3)
    _ => None
  }
}

///|
fn flv_mp3_rate_code(sample_rate : Int32) -> Int32? {
  match sample_rate {
    48000 | 44100 => Some(3)
    22050 => Some(2)
    11025 => Some(1)
    _ => None
  }
}

///|
fn flv_audio_prefix(format : Int32, rate_code : Int32, channels : Int32) -> Bytes {
  let flags = (format << 4) |
    (rate_code << 2) |
    0x02 |
    (if channels == 2 { 1 } else { 0 })
  Bytes::from_array([flags.to_byte()])
}

///|
/// Encode a mono/stereo integer PCM WAV as an audio-only FLV carrying MP3.
/// Supports 11025, 22050, 44100 and 48000 Hz; the encoder constants match
/// `wav_to_mp3`.
pub fn wav_to_flv(data : Bytes, bit_rate : Int32) -> Bytes raise {
  guard bit_rate > 0 else {
    fail("restricted: FLV MP3 bit rate must be positive")
  }
  let encoded = wav_to_mp3(data, bit_rate)
  let track = require(@format_shared.av_mp3_open(encoded))
  guard track.channels == 1 || track.channels == 2 else {
    fail("restricted: FLV MP3 audio requires mono or stereo")
  }
  guard !track.frames.is_empty() else {
    fail("restricted: MP3 stream has no frames")
  }
  let rate_code = match flv_mp3_rate_code(track.sample_rate) {
    Some(value) => value
    None => fail("restricted: FLV MP3 requires 11025, 22050, 44100 or 48000 Hz")
  }
  let prefix = flv_audio_prefix(2, rate_code, track.channels)
  let out = @format_encode.flv_audio_header.to_array()
  let rate = track.sample_rate.to_int64()
  for frame in track.frames {
    let start = frame.pos.to_int()
    let pts = frame.pts * 1000L / rate
    require(
      @format_encode.flv_write_audio_tag(
        out,
        pts,
        prefix,
        encoded[start:start + frame.size],
      ),
    )
  }
  Bytes::from_array(out)
}

///|
/// Encode a mono/stereo integer PCM WAV as an audio-only FLV carrying 4-bit
/// Flash ADPCM (4096 samples per channel per packet, final packet padded).
/// Supports 5512, 11025, 22050 and 44100 Hz.
pub fn wav_to_flv_adpcm(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: FLV ADPCM audio requires mono or stereo")
  }
  let rate_code = match flv_audio_rate_code(rate) {
    Some(value) => value
    None => fail("restricted: FLV ADPCM requires 5512, 11025, 22050 or 44100 Hz")
  }
  let pcm = telem_to_s16(samples, bits)
  let packets = require(@audio_encode.encode_swf_adpcm(pcm[:], channels))
  let prefix = flv_audio_prefix(1, rate_code, channels)
  let out = @format_encode.flv_audio_header.to_array()
  let rate64 = rate.to_int64()
  for i, packet in packets {
    let timestamp = (i.to_int64() * 4096000L + rate64 / 2L) / rate64
    require(@format_encode.flv_write_audio_tag(out, timestamp, prefix, packet[:]))
  }
  Bytes::from_array(out)
}

///|
/// Decode one audio track of an FLV file to a WAV. Supported audio codecs are
/// MP3 (sound format 2) and Flash ADPCM (format 1); other formats raise an
/// error. All audio tags must keep the same format and channel count.
pub fn flv_audio_to_wav(data : Bytes) -> Bytes raise {
  guard data.length() >= 13 &&
    data[0:3] == b"FLV"[:] &&
    data[3].to_int() == 1 else {
    fail("restricted: expected an FLV version 1 file")
  }
  let header_size = flv_be32(data, 5)
  guard header_size >= 9 && header_size + 4 <= data.length() else {
    fail("restricted: invalid FLV header size")
  }
  let mut pos = header_size + 4
  let mut format = -1
  let mut channels = 0
  let mut rate = 0
  let mut audio_tags = 0
  let mp3_chunks : Array[Byte] = []
  let adpcm : Array[Int32] = []
  while pos + 11 <= data.length() {
    let tag_type = data[pos].to_int()
    let data_size = flv_be24(data, pos + 1)
    let payload = pos + 11
    guard data_size >= 0 &&
      payload <= data.length() &&
      data_size <= data.length() - payload - 4 else {
      fail("restricted: truncated FLV tag")
    }
    let previous_size = flv_be32(data, payload + data_size)
    guard previous_size == 11 + data_size else {
      fail("restricted: invalid FLV previous tag size")
    }
    if tag_type == 8 && data_size >= 1 {
      let flags = data[payload].to_int()
      let tag_format = (flags >> 4) & 0x0F
      let rate_code = (flags >> 2) & 0x03
      let tag_channels = if (flags & 1) != 0 { 2 } else { 1 }
      guard tag_format == 2 || tag_format == 1 else {
        fail("restricted: unsupported FLV audio codec \{tag_format}")
      }
      let tag_rate = match rate_code {
        0 => 5512
        1 => 11025
        2 => 22050
        _ => 44100
      }
      if format < 0 {
        format = tag_format
        channels = tag_channels
        rate = tag_rate
      } else {
        guard tag_format == format &&
          tag_channels == channels &&
          (tag_format == 2 || tag_rate == rate) else {
          fail("restricted: changing FLV audio format")
        }
      }
      let body = data[payload + 1:payload + data_size].to_owned()
      if tag_format == 2 {
        for byte in body {
          mp3_chunks.push(byte)
        }
      } else {
        adpcm.append(require(@audio_decode.decode_swf_adpcm(body, channels)))
      }
      audio_tags += 1
    }
    pos = payload + data_size + 4
  }
  guard audio_tags > 0 else {
    fail("restricted: FLV file has no audio tags")
  }
  if format == 2 {
    guard mp3_chunks.length() > 0 else { fail("restricted: FLV MP3 stream is empty") }
    mpeg_audio_to_wav(Bytes::from_array(mp3_chunks))
  } else {
    guard adpcm.length() > 0 else { fail("restricted: FLV ADPCM stream is empty") }
    acw_wav_from_samples(adpcm, 16, rate, channels)
  }
}