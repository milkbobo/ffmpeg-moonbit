///|
/// Minimal RIFF AVI demuxer for the restricted package: locates a video
/// stream in `hdrl/strl` (`strh` + `strf` BITMAPINFOHEADER and optional
/// palette), scans the `movi` lists for the stream's video chunks and
/// decodes them with the restricted video decoders: Microsoft RLE and
/// TechSmith Screen Capture / TSCC (RGB24 output), plus VP31/VP30 (VP3),
/// MPG4/MP41 (MSMPEG4 v1), FMP4/XVID/DIVX/DX50 (MPEG-4 Part 2) to yuv420p,
/// DV (dvsd) with the restricted DV/DVCPRO decoder, Ut Video
/// (ULY*/ULH*/UQY*/UQR*/UM*/ULRG/ULRA), and HuffYUV/FFVH (`HFYU`/`FFVH`).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct AviStreamInfo {
  is_video : Bool
  codec : String
  codec_tag : String
  extradata : Bytes
  width : Int
  height : Int
  bpp : Int
  palette : Bytes?
  scale : Int
  rate : Int
  length : Int
  channels : Int
  sample_rate : Int
  bits : Int
  format_tag : Int
  block_align : Int
}

///|
priv struct AviVideoTrack {
  codec : String
  codec_tag : String
  extradata : Bytes
  width : Int
  height : Int
  bpp : Int
  palette : Bytes?
  frames : Array[(Int, Int)]
  scale : Int
  rate : Int
  length : Int
}

///|
fn avi_has(data : Bytes, off : Int, len : Int) -> Bool {
  off >= 0 && len >= 0 && off + len <= data.length()
}

///|
fn avi_tag_is(data : Bytes, off : Int, tag : String) -> Bool {
  guard off >= 0 && off + 4 <= data.length() else { return false }
  data[off].to_int() == tag[0].to_int() &&
  data[off + 1].to_int() == tag[1].to_int() &&
  data[off + 2].to_int() == tag[2].to_int() &&
  data[off + 3].to_int() == tag[3].to_int()
}

///|
/// Read a four-character code as a string (used to hand FourCCs such as
/// Ut Video's pixel-format tags to decoders).
fn avi_tag_string(data : Bytes, off : Int) -> String {
  guard off >= 0 && off + 4 <= data.length() else { return "" }
  let sb = StringBuilder()
  for i in 0..<4 {
    sb.write_char(data[off + i].to_char())
  }
  sb.to_string()
}

///|
fn avi_u16(data : Bytes, off : Int) -> Int {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn avi_u32(data : Bytes, off : Int) -> Int {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
/// Convert the trailing palette of a BITMAPINFOHEADER (`RGBQUAD`, B/G/R/x
/// entries) into a 768-byte RGB palette, skipping a trailing `BottomUp\0`
/// marker as FFmpeg's AVI demuxer does. Returns `None` when no palette is
/// present.
fn avi_palette_from_extra(extra : Bytes, bpp : Int) -> Bytes? {
  if bpp < 0 || bpp > 8 || extra.is_empty() {
    return None
  }
  let total = extra.length()
  let pal_size = (1 << bpp) * 4
  let pal_size = if pal_size < total { pal_size } else { total }
  let mut pal_src = total - pal_size
  let bottom_up = if total >= 9 && pal_src >= 9 {
    extra[total - 9] == b'B' &&
    extra[total - 8] == b'o' &&
    extra[total - 7] == b't' &&
    extra[total - 6] == b't' &&
    extra[total - 5] == b'o' &&
    extra[total - 4] == b'm' &&
    extra[total - 3] == b'U' &&
    extra[total - 2] == b'p' &&
    extra[total - 1] == b'\x00'
  } else {
    false
  }
  if bottom_up {
    pal_src -= 9
  }
  let out = Array::make(768, b'\x00')
  let count = pal_size / 4
  for i in 0..<count {
    if i < 256 && pal_src + i * 4 + 2 < total {
      out[i * 3] = extra[pal_src + i * 4 + 2]
      out[i * 3 + 1] = extra[pal_src + i * 4 + 1]
      out[i * 3 + 2] = extra[pal_src + i * 4]
    }
  }
  Some(Bytes::from_array(out))
}

///|
/// Map an AVI BITMAPINFOHEADER compression tag to a restricted codec name.
/// `1`/`2` are BI_RLE8/BI_RLE4; `mrle` is Microsoft RLE, `tscc` is
/// TechSmith Screen Capture, `VP31`/`VP30` are VP3, `MPG4`/`MP41` are
/// MSMPEG4 v1, `FMP4`/`XVID`/`DIVX`/`DX50` are MPEG-4 Part 2,
/// `MJPG`/`mjpg`/`JPEG`/`jpeg` are Motion JPEG and
/// `dvsd`/`dv25`/`dv50`/`dvsl`/`dvhd` are DV (matching FFmpeg's AVI codec
/// tag table). Ut Video tags (`ULRG`, `ULRA`, `ULY0`/`2`/`4`,
/// `ULH0`/`2`/`4`, Pro `UQY0`/`UQY2`/`UQRG`/`UQRA`, packed
/// `UMY2`/`UMH2`/`UMY4`/`UMH4`/`UMRG`/`UMRA`) map to `utvideo`;
/// `HFYU` (HuffYUV) and `FFVH` (FFmpeg HuffYUV) map to `huffyuv`.
fn avi_video_codec(data : Bytes, comp_off : Int, comp : Int) -> String {
  if avi_tag_is(data, comp_off, "HFYU") || avi_tag_is(data, comp_off, "FFVH") {
    return "huffyuv"
  }
  if comp == 1 || comp == 2 {
    return "msrle"
  }
  if avi_tag_is(data, comp_off, "ULRG") ||
    avi_tag_is(data, comp_off, "ULRA") ||
    avi_tag_is(data, comp_off, "ULY0") ||
    avi_tag_is(data, comp_off, "ULY2") ||
    avi_tag_is(data, comp_off, "ULY4") ||
    avi_tag_is(data, comp_off, "ULH0") ||
    avi_tag_is(data, comp_off, "ULH2") ||
    avi_tag_is(data, comp_off, "ULH4") ||
    avi_tag_is(data, comp_off, "UQY0") ||
    avi_tag_is(data, comp_off, "UQY2") ||
    avi_tag_is(data, comp_off, "UQRG") ||
    avi_tag_is(data, comp_off, "UQRA") ||
    avi_tag_is(data, comp_off, "UMY2") ||
    avi_tag_is(data, comp_off, "UMH2") ||
    avi_tag_is(data, comp_off, "UMY4") ||
    avi_tag_is(data, comp_off, "UMH4") ||
    avi_tag_is(data, comp_off, "UMRG") ||
    avi_tag_is(data, comp_off, "UMRA") {
    return "utvideo"
  }
  if avi_tag_is(data, comp_off, "mrle") || avi_tag_is(data, comp_off, "MRLE") {
    return "msrle"
  }
  if avi_tag_is(data, comp_off, "tscc") || avi_tag_is(data, comp_off, "TSCC") {
    return "tscc"
  }
  if avi_tag_is(data, comp_off, "MJPG") ||
    avi_tag_is(data, comp_off, "mjpg") ||
    avi_tag_is(data, comp_off, "JPEG") ||
    avi_tag_is(data, comp_off, "jpeg") {
    return "mjpeg"
  }
  if avi_tag_is(data, comp_off, "VP31") ||
    avi_tag_is(data, comp_off, "VP30") ||
    avi_tag_is(data, comp_off, "vp31") ||
    avi_tag_is(data, comp_off, "vp30") {
    return "vp3"
  }
  if avi_tag_is(data, comp_off, "MPG4") ||
    avi_tag_is(data, comp_off, "mpg4") ||
    avi_tag_is(data, comp_off, "MP41") ||
    avi_tag_is(data, comp_off, "mp41") {
    return "msmpeg4v1"
  }
  if avi_tag_is(data, comp_off, "FMP4") ||
    avi_tag_is(data, comp_off, "XVID") ||
    avi_tag_is(data, comp_off, "xvid") ||
    avi_tag_is(data, comp_off, "DIVX") ||
    avi_tag_is(data, comp_off, "DX50") {
    return "mpeg4"
  }
  if avi_tag_is(data, comp_off, "mpg1") ||
    avi_tag_is(data, comp_off, "MPG1") {
    return "mpeg1video"
  }
  if avi_tag_is(data, comp_off, "mpg2") ||
    avi_tag_is(data, comp_off, "MPG2") {
    return "mpeg2video"
  }
  if avi_tag_is(data, comp_off, "dvsd") ||
    avi_tag_is(data, comp_off, "DVSD") ||
    avi_tag_is(data, comp_off, "dvsl") ||
    avi_tag_is(data, comp_off, "DVSL") ||
    avi_tag_is(data, comp_off, "dvhd") ||
    avi_tag_is(data, comp_off, "DVHD") ||
    avi_tag_is(data, comp_off, "dv25") ||
    avi_tag_is(data, comp_off, "DV25") ||
    avi_tag_is(data, comp_off, "dv50") ||
    avi_tag_is(data, comp_off, "DV50") ||
    avi_tag_is(data, comp_off, "dvc ") ||
    avi_tag_is(data, comp_off, "dvcp") ||
    avi_tag_is(data, comp_off, "dvpp") {
    return "dvvideo"
  }
  ""
}

///|
/// Parse one `LIST strl` body into stream information.
fn avi_parse_strl(data : Bytes, start : Int, end : Int) -> AviStreamInfo raise {
  let mut is_video = false
  let mut strf_body = -1
  let mut strf_size = 0
  let mut scale = 0
  let mut rate = 0
  let mut length = 0
  let mut channels = 0
  let mut sample_rate = 0
  let mut bits = 0
  let mut format_tag = 0
  let mut block_align = 0
  let mut pos = start
  while pos + 8 <= end {
    guard avi_has(data, pos, 8) else {
      fail("restricted: truncated AVI stream list")
    }
    let size = avi_u32(data, pos + 4)
    let body = pos + 8
    guard size >= 0 && body <= end && size <= end - body else {
      fail("restricted: truncated AVI stream chunk")
    }
    if avi_tag_is(data, pos, "strh") {
      guard size >= 48 else {
        fail("restricted: truncated AVI strh chunk")
      }
      is_video = avi_tag_is(data, body, "vids")
      scale = avi_u32(data, body + 20)
      rate = avi_u32(data, body + 24)
      length = avi_u32(data, body + 32)
    } else if avi_tag_is(data, pos, "strf") {
      strf_body = body
      strf_size = size
    }
    pos = body + size + (size & 1)
  }
  if !is_video {
    if strf_body >= 0 && strf_size >= 16 {
      format_tag = avi_u16(data, strf_body)
      channels = avi_u16(data, strf_body + 2)
      sample_rate = avi_u32(data, strf_body + 4)
      block_align = avi_u16(data, strf_body + 12)
      bits = avi_u16(data, strf_body + 14)
    }
    return {
      is_video,
      codec: "",
      codec_tag: "",
      extradata: b"",
      width: 0,
      height: 0,
      bpp: 0,
      palette: None,
      scale,
      rate,
      length,
      channels,
      sample_rate,
      bits,
      format_tag,
      block_align,
    }
  }
  guard strf_size >= 40 else {
    fail("restricted: truncated AVI strf chunk")
  }
  let width = avi_u32(data, strf_body + 4)
  let h = avi_u32(data, strf_body + 8)
  let height = if h < 0 { -h } else { h }
  let bpp = avi_u16(data, strf_body + 14)
  let comp = avi_u32(data, strf_body + 16)
  let codec = avi_video_codec(data, strf_body + 16, comp)
  let codec_tag = avi_tag_string(data, strf_body + 16)
  let extra = if strf_size > 40 {
    data[strf_body + 40:strf_body + strf_size].to_owned()
  } else {
    b""
  }
  let palette = avi_palette_from_extra(extra, bpp)
  {
    is_video,
    codec,
    codec_tag,
    extradata: extra,
    width,
    height,
    bpp,
    palette,
    scale,
    rate,
    length,
    channels: 0,
    sample_rate: 0,
    bits: 0,
    format_tag: 0,
    block_align: 0,
  }
}

///|
/// Find the first audio stream in an AVI file.
fn avi_find_audio_track(data : Bytes) -> (Int, AviStreamInfo)? raise {
  guard data.length() >= 12 &&
    avi_tag_is(data, 0, "RIFF") &&
    avi_tag_is(data, 8, "AVI ") else {
    return None
  }
  let streams : Array[AviStreamInfo] = []
  let movi_spans : Array[(Int, Int)] = []
  let mut pos = 0
  let mut top_index = 0
  while pos + 12 <= data.length() && avi_tag_is(data, pos, "RIFF") {
    let riff_size = avi_u32(data, pos + 4)
    guard riff_size >= 4 else { fail("restricted: truncated AVI RIFF header") }
    let body = pos + 8
    guard body + riff_size <= data.length() else {
      fail("restricted: truncated AVI RIFF chunk")
    }
    if top_index == 0 {
      guard avi_tag_is(data, body, "AVI ") else { return None }
    } else {
      guard avi_tag_is(data, body, "AVIX") || avi_tag_is(data, body, "AVI ") else {
        break
      }
    }
    avi_walk_chunks(
      data,
      body + 4,
      body + riff_size,
      streams,
      movi_spans,
    )
    let next = body + riff_size + (riff_size & 1)
    if next <= pos {
      break
    }
    pos = next
    top_index += 1
  }
  for i in 0..<streams.length() {
    if !streams[i].is_video && streams[i].channels > 0 &&
      streams[i].sample_rate > 0 {
      return Some((i, streams[i]))
    }
  }
  None
}

///|
fn avi_walk_hdrl(
  data : Bytes,
  start : Int,
  end : Int,
  streams : Array[AviStreamInfo],
) -> Unit raise {
  let mut pos = start
  while pos + 8 <= end {
    guard avi_has(data, pos, 8) else {
      fail("restricted: truncated AVI header list")
    }
    let size = avi_u32(data, pos + 4)
    let body = pos + 8
    guard size >= 0 && body <= end && size <= end - body else {
      fail("restricted: truncated AVI header chunk")
    }
    if avi_tag_is(data, pos, "LIST") {
      guard size >= 4 else { fail("restricted: truncated AVI list") }
      if avi_tag_is(data, body, "strl") {
        streams.push(avi_parse_strl(data, body + 4, body + size))
      } else if avi_tag_is(data, body, "hdrl") {
        avi_walk_hdrl(data, body + 4, body + size, streams)
      }
    } else if avi_tag_is(data, pos, "strl") {
      streams.push(avi_parse_strl(data, body, body + size))
    }
    pos = body + size + (size & 1)
  }
}

///|
fn avi_walk_chunks(
  data : Bytes,
  start : Int,
  end : Int,
  streams : Array[AviStreamInfo],
  movi_spans : Array[(Int, Int)],
) -> Unit raise {
  let mut pos = start
  while pos + 8 <= end {
    guard avi_has(data, pos, 8) else {
      fail("restricted: truncated AVI chunk")
    }
    let size = avi_u32(data, pos + 4)
    let body = pos + 8
    guard size >= 0 && body <= end && size <= end - body else {
      fail("restricted: truncated AVI chunk")
    }
    if avi_tag_is(data, pos, "LIST") {
      guard size >= 4 else { fail("restricted: truncated AVI list") }
      if avi_tag_is(data, body, "movi") {
        movi_spans.push((body + 4, body + size))
      } else if avi_tag_is(data, body, "hdrl") {
        avi_walk_hdrl(data, body + 4, body + size, streams)
      } else if avi_tag_is(data, body, "rec ") {
        avi_walk_chunks(data, body + 4, body + size, streams, movi_spans)
      }
    }
    pos = body + size + (size & 1)
  }
}

///|
fn avi_collect_frames(
  data : Bytes,
  start : Int,
  end : Int,
  stream_index : Int,
  frames : Array[(Int, Int)],
) -> Unit raise {
  let mut pos = start
  while pos + 8 <= end {
    guard avi_has(data, pos, 8) else {
      fail("restricted: truncated AVI movi chunk")
    }
    let size = avi_u32(data, pos + 4)
    let body = pos + 8
    guard size >= 0 && body <= end && size <= end - body else {
      fail("restricted: truncated AVI movi chunk")
    }
    if avi_tag_is(data, pos, "LIST") {
      guard size >= 4 else { fail("restricted: truncated AVI list") }
      if avi_tag_is(data, body, "rec ") || avi_tag_is(data, body, "movi") {
        avi_collect_frames(data, body + 4, body + size, stream_index, frames)
      }
    } else {
      let c0 = data[pos].to_int()
      let c1 = data[pos + 1].to_int()
      if c0 >= 48 && c0 <= 57 && c1 >= 48 && c1 <= 57 {
        let index = (c0 - 48) * 10 + (c1 - 48)
        let kind_ok = (data[pos + 2].to_int() == 100 &&
          (data[pos + 3].to_int() == 99 || data[pos + 3].to_int() == 98)) ||
          (data[pos + 2].to_int() == 68 &&
          (data[pos + 3].to_int() == 67 || data[pos + 3].to_int() == 66))
        if index == stream_index && kind_ok && size > 0 {
          frames.push((body, size))
        }
      }
    }
    pos = body + size + (size & 1)
  }
}

///|
/// Locate the first video stream of a RIFF AVI file and collect its chunk
/// byte ranges from every `movi` list (including `LIST rec ` and `AVIX`
/// continuation RIFF chunks).
fn avi_find_video_track(data : Bytes) -> AviVideoTrack raise {
  guard data.length() >= 12 &&
    avi_tag_is(data, 0, "RIFF") &&
    avi_tag_is(data, 8, "AVI ") else {
    fail("restricted: input is not an AVI file")
  }
  let streams : Array[AviStreamInfo] = []
  let movi_spans : Array[(Int, Int)] = []
  let mut pos = 0
  let mut top_index = 0
  while pos + 12 <= data.length() && avi_tag_is(data, pos, "RIFF") {
    let riff_size = avi_u32(data, pos + 4)
    guard riff_size >= 4 else { fail("restricted: truncated AVI RIFF header") }
    let body = pos + 8
    guard body + riff_size <= data.length() else {
      fail("restricted: truncated AVI RIFF chunk")
    }
    if top_index == 0 {
      guard avi_tag_is(data, body, "AVI ") else {
        fail("restricted: input is not an AVI file")
      }
    } else {
      guard avi_tag_is(data, body, "AVIX") || avi_tag_is(data, body, "AVI ") else {
        break
      }
    }
    avi_walk_chunks(
      data,
      body + 4,
      body + riff_size,
      streams,
      movi_spans,
    )
    let next = body + riff_size + (riff_size & 1)
    if next <= pos {
      break
    }
    pos = next
    top_index += 1
  }
  guard top_index > 0 else { fail("restricted: input is not an AVI file") }
  let mut stream_index = -1
  let mut info : AviStreamInfo? = None
  for i in 0..<streams.length() {
    if streams[i].is_video {
      stream_index = i
      info = Some(streams[i])
      break
    }
  }
  guard info is Some(stream) && stream_index >= 0 else {
    fail("restricted: AVI file has no video stream")
  }
  guard stream.codec != "" else {
    fail("restricted: unsupported AVI video codec")
  }
  guard stream.width > 0 && stream.height > 0 else {
    fail("restricted: AVI video stream has invalid dimensions")
  }
  if stream.codec == "msrle" {
    guard stream.bpp == 4 || stream.bpp == 8 else {
      fail("restricted: unsupported AVI MSRLE depth \{stream.bpp}")
    }
  } else if stream.codec == "tscc" {
    guard stream.bpp == 8 ||
      stream.bpp == 16 ||
      stream.bpp == 24 ||
      stream.bpp == 32 else {
      fail("restricted: unsupported AVI TSCC depth \{stream.bpp}")
    }
  } else if stream.codec == "vp3" ||
    stream.codec == "msmpeg4v1" ||
    stream.codec == "mpeg4" ||
    stream.codec == "mjpeg" ||
    stream.codec == "dvvideo" ||
    stream.codec == "mpeg1video" ||
    stream.codec == "mpeg2video" ||
    stream.codec == "utvideo" ||
    stream.codec == "huffyuv" {
    ()
  } else {
    fail("restricted: unsupported AVI video codec \{stream.codec}")
  }
  let frames : Array[(Int, Int)] = []
  for (start, end) in movi_spans {
    avi_collect_frames(data, start, end, stream_index, frames)
  }
  guard !frames.is_empty() else {
    fail("restricted: AVI video stream has no chunks")
  }
  {
    codec: stream.codec,
    codec_tag: stream.codec_tag,
    extradata: stream.extradata,
    width: stream.width,
    height: stream.height,
    bpp: stream.bpp,
    palette: stream.palette,
    frames,
    scale: stream.scale,
    rate: stream.rate,
    length: stream.length,
  }
}

///|
/// Public video stream metadata for `ffprobe`.
pub struct ProbeAviVideoInfo {
  codec_tag : String
  width : Int
  height : Int
  rate : Int
  scale : Int
  length : Int
  frame_count : Int
  extradata_size : Int
}

///|
pub fn probe_avi_video_info(bytes : Bytes) -> ProbeAviVideoInfo? {
  let track = avi_find_video_track(bytes) catch { _ => return None }
  Some({
    codec_tag: track.codec_tag,
    width: track.width,
    height: track.height,
    rate: track.rate,
    scale: track.scale,
    length: track.length,
    frame_count: track.frames.length(),
    extradata_size: track.extradata.length(),
  })
}

///|
/// Decode every video frame of a RIFF AVI file whose video stream uses
/// Microsoft RLE (`BI_RLE8`/`BI_RLE4` or `mrle`), TechSmith Screen Capture
/// (`tscc`, 8/16/24/32-bit), Motion JPEG (`MJPG`/`mjpg`/`JPEG`/`jpeg`, via
/// `MjpegDecoder`), VP3 (`VP31`/`VP30`), MSMPEG4 v1 (`MPG4`/`MP41`),
/// MPEG-4 Part 2 (`FMP4`/`XVID`/`DIVX`/`DX50`), DV (`dvsd` and related
/// fourccs), Ut Video (`ULRG`/`ULRA`/`ULY*`/`ULH*`/`UQ*`/`UM*`) or HuffYUV
/// (`HFYU`/`FFVH`). Returns
/// the summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and packed frames (`rgb24` for MSRLE/TSCC, planar
/// yuvj420p/yuvj422p/yuvj444p/gray for MJPEG, `yuv420p` for
/// VP3/MSMPEG4 v1/MPEG-4 Part 2, yuv411p/yuv420p/yuv422p for DV, and
/// yuv420p/yuv422p/yuv444p/yuv420p10le/yuv422p10le/gbrp/gbrap/gbrp10le/
/// gbrap10le for Ut Video; HuffYUV's decoder-reported pixel formats).
pub fn avi_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let track = avi_find_video_track(data)
  let frames : Array[Bytes] = []
  let mut pixel_format = "rgb24"
  if track.codec == "msrle" {
    let decoder = @legacy.MsrleDecoder::new(
      track.width,
      track.height,
      bits_per_pixel=track.bpp,
      palette=track.palette,
    )
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI MSRLE decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "tscc" {
    let decoder = @legacy.TsccDecoder::new(
      track.width,
      track.height,
      bits_per_pixel=track.bpp,
      palette=track.palette,
    )
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI TSCC decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "mjpeg" {
    let decoder = @image.MjpegDecoder::new()
    let mut width : Int32 = 0
    let mut height : Int32 = 0
    let mut pix_fmt = ""
    for (off, size) in track.frames {
      let image = require(decoder.decode(data[off:off + size].to_owned()))
      if frames.is_empty() {
        width = image.width
        height = image.height
        pix_fmt = image.pix_fmt
      } else {
        guard image.width == width && image.height == height else {
          fail("restricted: AVI MJPEG stream changes dimensions")
        }
        guard image.pix_fmt == pix_fmt else {
          fail("restricted: AVI MJPEG stream changes pixel format")
        }
      }
      let bytes : Array[Byte] = []
      for plane in image.planes {
        bytes.append(plane.to_array())
      }
      frames.push(Bytes::from_array(bytes))
    }
    pixel_format = pix_fmt
  } else if track.codec == "vp3" {
    guard track.width > 0 && track.height > 0 else {
      fail("restricted: AVI VP3 stream has invalid dimensions")
    }
    let decoder = @theora.TheoraDecoder::new_vp3(
      track.width,
      track.height,
    )
    guard decoder.error_count() == 0 else {
      fail("restricted: AVI VP3 decoder initialization failed")
    }
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI VP3 decoding produced \{decoder.error_count()} errors",
      )
    }
    pixel_format = "yuv420p"
  } else if track.codec == "msmpeg4v1" {
    guard track.width > 0 && track.height > 0 else {
      fail("restricted: AVI MSMPEG4 v1 stream has invalid dimensions")
    }
    let decoder = @wmv.WmvDecoder::new_msmpeg4v1(
      track.width,
      track.height,
    )
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        frames.push(frame.data)
      }
    }
    for frame in decoder.flush() {
      frames.push(frame.data)
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI MSMPEG4 v1 decoding produced \{decoder.error_count()} errors",
      )
    }
    pixel_format = "yuv420p"
  } else if track.codec == "mpeg4" {
    guard track.width > 0 && track.height > 0 else {
      fail("restricted: AVI MPEG-4 stream has invalid dimensions")
    }
    let decoder = @mpeg4.Mpeg4Decoder::new()
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        frames.push(frame.data)
      }
    }
    for frame in decoder.flush() {
      frames.push(frame.data)
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI MPEG-4 decoding produced \{decoder.error_count()} errors",
      )
    }
    pixel_format = "yuv420p"
  } else if track.codec == "dvvideo" {
    let decoder = @dv.DvDecoder::new()
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        guard frame.width == track.width && frame.height == track.height else {
          fail("restricted: AVI DV stream changes dimensions")
        }
        if frames.is_empty() {
          pixel_format = frame.pix_fmt
        }
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI DV decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "utvideo" {
    let decoder = @utvideo.UtVideoDecoder::new(
      track.width,
      track.height,
      codec_tag=track.codec_tag,
      extradata=track.extradata,
    )
    guard decoder.error_count() == 0 else {
      fail("restricted: AVI Ut Video decoder initialization failed")
    }
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        guard frame.width == track.width && frame.height == track.height else {
          fail("restricted: AVI Ut Video stream changes dimensions")
        }
        if frames.is_empty() {
          pixel_format = frame.pix_fmt
        }
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI Ut Video decoding produced \{decoder.error_count()} errors",
      )
    }
  } else if track.codec == "huffyuv" {
    let decoder = @huffyuv.HuffyuvDecoder::new(
      track.width,
      track.height,
      bits_per_coded_sample=track.bpp,
      extradata=track.extradata,
    )
    guard decoder.error_count() == 0 else {
      fail("restricted: AVI HuffYUV decoder initialization failed")
    }
    for (off, size) in track.frames {
      for frame in decoder.decode(data[off:off + size].to_owned()) {
        guard frame.width == track.width && frame.height == track.height else {
          fail("restricted: AVI HuffYUV stream changes dimensions")
        }
        if frames.is_empty() {
          pixel_format = frame.pix_fmt
        }
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: AVI HuffYUV decoding produced \{decoder.error_count()} errors",
      )
    }
  } else {
    fail("restricted: unsupported AVI video codec \{track.codec}")
  }
  guard !frames.is_empty() else {
    fail("restricted: AVI video stream has no decoded frames")
  }
  let info : Json = {
    "format": "avi",
    "codec": track.codec,
    "width": track.width,
    "height": track.height,
    "pixel_format": pixel_format,
    "frame_count": frames.length(),
  }
  (info, frames)
}
