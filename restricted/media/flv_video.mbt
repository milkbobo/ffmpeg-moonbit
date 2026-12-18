///|
/// Minimal FLV demuxer for the restricted package: parses the FLV header and
/// tag stream, skips audio and script/metadata tags, and decodes video tags
/// carrying Sorenson H.263 / FLV1 (codec ID 2, yuv420p) with the restricted
/// H.263 decoder in FLV1 mode, or Flash Screen Video v1/v2 (codec IDs 3/6,
/// bgr24) with the restricted ScreenVideoDecoder. Other FLV video codecs
/// (VP6, AVC/HEVC) are rejected explicitly.

///|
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
