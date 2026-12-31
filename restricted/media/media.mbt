///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn[T] require(result : Result[T, String]) -> T raise {
  match result {
    Ok(value) => value
    Err(message) => fail(message)
  }
}

///|
fn image_info(
  format : String,
  width : Int32,
  height : Int32,
  pixel_format : String,
) -> Json {
  {
    "format": format,
    "width": width,
    "height": height,
    "pixel_format": pixel_format,
  }
}

///|
fn with_palette(pixels : Bytes, palette : Bytes, format : String) -> Bytes {
  if format == "pal8" {
    pixels + palette
  } else {
    pixels
  }
}

///|
pub fn decode(data : Bytes) -> (Json, BytesView) raise {
  if data.has_prefix(b"\x89PNG\r\n\x1a\n") {
    let image = require(@image.av_png_decode_ex(data, true))
    // Indexed PNG uses the codec's native layout: indices followed by RGBA.
    let pixels = if image.palette.length() == 0 {
      image.pixels
    } else {
      let bytes = image.pixels.to_array()
      bytes.append(image.palette.to_array()[:])
      Bytes::from_array(bytes)
    }
    (image_info("png", image.width, image.height, image.pix_fmt), pixels[:])
  } else if @format_decode.av_pcx_probe(data) > 0 {
    let image = require(@image.av_pcx_decode(data[:]))
    (image_info("pcx", image.width, image.height, image.pix_fmt), image.data[:])
  } else if data.has_prefix(b"GIF87a") || data.has_prefix(b"GIF89a") {
    let gif = require(@image.av_gif_open(data))
    let packets = gif.packets()
    guard !packets.is_empty() else { fail("restricted: GIF contains no frames") }
    let decoder = @image.gif_decoder_new()
    let pixels = require(decoder.decode(packets[0]))
    (image_info("gif", gif.width(), gif.height(), "bgra"), pixels[:])
  } else if data.has_prefix(b"\xff\xd8") {
    let image = require(@image.av_mjpeg_decode(data))
    let pixels : Array[Byte] = []
    for plane in image.planes { pixels.append(plane.to_array()) }
    let format = if @format_decode.av_jpegls_probe(data) > 0 { "jpegls" } else { "jpeg" }
    (
      image_info(format, image.width, image.height, image.pix_fmt),
      Bytes::from_array(pixels)[:],
    )
  } else if data.has_prefix(b"BM") {
    let image = require(@image.av_bmp_decode(data))
    let pixels = with_palette(image.pixels, image.palette, image.pix_fmt)
    (image_info("bmp", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"SDPX") || data.has_prefix(b"XPDS") {
    let image = require(@image.av_dpx_decode(data[:]))
    let pixels = image.data
    (image_info("dpx", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"\x01\xda") {
    let image = require(@image.av_sgi_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (image_info("sgi", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"\x59\xa6\x6a\x95") {
    let image = require(@image.av_sunrast_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (image_info("sunrast", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"II*\x00") || data.has_prefix(b"MM\x00*") {
    let image = require(@image.av_tiff_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (image_info("tiff", image.width, image.height, image.pix_fmt), pixels[:])
  } else if data.has_prefix(b"DDS ") {
    let image = require(@image.av_dds_decode(data[:]))
    let pixels = with_palette(image.data(), image.palette(), image.pix_fmt())
    (
      image_info("dds", image.width(), image.height(), image.pix_fmt()),
      pixels[:],
    )
  } else if data.has_prefix(b"#?RADIANCE") || data.has_prefix(b"#?RGBE") {
    let image = require(@image.av_hdr_decode(data))
    (image_info("hdr", image.width, image.height, "gbrpf32le"), image.data[:])
  } else if data.has_prefix(b"\xff\x4f\xff\x51") ||
    data.has_prefix(b"\x00\x00\x00\x0cjP  \r\n\x87\n") {
    let image = require(@image.av_jpeg2000_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    (
      image_info("jpeg2000", image.width, image.height, image.pix_fmt),
      pixels[:],
    )
  } else if data.has_prefix(b"qoif") {
    let image = require(@image.av_qoi_decode(data))
    let pixels = image.data()
    (
      image_info("qoi", image.width(), image.height(), image.pix_fmt()),
      pixels[:],
    )
  } else if data.length() >= 2 &&
    data[0] == b'P' &&
    ((b'1' <= data[1] && data[1] <= b'7') ||
    data[1] == b'f' ||
    data[1] == b'F' ||
    data[1] == b'h' ||
    data[1] == b'H') {
    let image = require(@image.av_pnm_decode(data))
    let pixels = image.data()
    (
      image_info("pnm", image.width(), image.height(), image.pix_fmt()),
      pixels[:],
    )
  } else if data.has_prefix(b"RIFF") &&
    data.length() >= 12 &&
    data[8:12] == b"WAVE"[:] {
    let wav = require(@wav.pcm_wav_read(data))
    let info : Json = {
      "format": "wav",
      "encoding": "pcm",
      "sample_rate": wav.sample_rate,
      "channels": wav.channels,
      "bits_per_sample": wav.bits_per_sample,
      "sample_frames": wav.samples.length() /
      (wav.channels * (wav.bits_per_sample / 8)),
    }
    (info, wav.samples)
  } else {
    fail("restricted: unsupported image or integer PCM WAV input")
  }
}

///|
pub fn encode_image(
  format : String,
  pixel_format : String,
  width : Int32,
  height : Int32,
  data : Bytes,
  quality~ : Int32 = 85,
  compression~ : String = "",
  dpi~ : Int32 = 72,
  software~ : String = "",
  rle~ : Bool = true,
  palette~ : Bytes = b"",
) -> Bytes raise {
  match format {
    "png" =>
      require(@encoder.av_png_encode(width, height, data, format=pixel_format))
    "qoi" => {
      if pixel_format != "rgb24" && pixel_format != "rgba" {
        fail("restricted: QOI requires rgb24 or rgba")
      }
      let image : @shared.QoiImage = {
        width,
        height,
        pix_fmt: pixel_format,
        data,
      }
      require(@encoder.av_qoi_encode(image))
    }
    "jpeg" | "mjpeg" =>
      require(
        @encoder.av_mjpeg_encode(
          width,
          height,
          data,
          format=pixel_format,
          quality=quality,
        ),
      )
    "bmp" =>
      require(
        @encoder.av_bmp_encode(data, width, height, pixel_format, palette=palette),
      )
    "pcx" =>
      require(
        @encoder.av_pcx_encode(width, height, data[:], format=pixel_format),
      )
    "dpx" =>
      require(
        @encoder.av_dpx_encode(width, height, data[:], format=pixel_format),
      )
    "tga" =>
      require(
        @encoder.av_targa_encode(
          {
            width,
            height,
            pix_fmt: pixel_format,
            palette: palette,
            data,
          },
          rle=rle,
        ),
      )
    "sunrast" =>
      require(
        @encoder.av_sunrast_encode(
          {
            width,
            height,
            pix_fmt: pixel_format,
            palette: palette,
            data,
          },
          rle=rle,
        ),
      )
    "sgi" =>
      require(
        @encoder.av_sgi_encode(
          {
            width,
            height,
            pix_fmt: pixel_format,
            palette: b"",
            data,
          },
          rle=rle,
        ),
      )
    "tiff" =>
      require(
        @encoder.av_tiff_encode(
          {
            width,
            height,
            pix_fmt: pixel_format,
            palette: palette,
            data,
          },
          compression=if compression == "" { "packbits" } else { compression },
          dpi=dpi,
          software=software,
        ),
      )
    "pnm" =>
      require(
        @encoder.av_pnm_encode({
          width,
          height,
          pix_fmt: pixel_format,
          bit_depth: 8,
          data,
        }),
      )
    "hdr" => {
      guard pixel_format == "gbrpf32le" else {
        fail("restricted: Radiance HDR requires gbrpf32le")
      }
      require(@encoder.av_hdr_encode({ width, height, data, }))
    }
    _ => fail("restricted: unsupported output image format")
  }
}

///|
pub fn encode_wav(
  channels : Int32,
  rate : Int32,
  bits : Int32,
  data : Bytes,
) -> Bytes raise {
  let wave : @shared.PcmWave = {
    channels,
    sample_rate: rate,
    bits_per_sample: bits,
    samples: data[:],
  }
  require(@wav_encoder.pcm_wav_write(wave))
}

///|
pub fn convert_subtitles(
  data : Bytes,
  from : String,
  to : String,
) -> Bytes raise {
  let cues = match from {
    "srt" => require(@format_decode.av_srt_parse(data))
    "vtt" => require(@format_decode.av_webvtt_parse(data))
    _ => fail("restricted: input subtitle format must be srt or vtt")
  }
  let output = match to {
    "srt" => @format_encode.av_srt_write(cues)
    "vtt" => @format_encode.av_webvtt_write(cues)
    _ => fail("restricted: output subtitle format must be srt or vtt")
  }
  @utf8.encode(output)
}

///|
pub fn faststart(data : Bytes) -> Bytes raise {
  require(@format_encode.mp4_faststart(data))
}

///|
pub fn zlib_compress(data : Bytes) -> Bytes {
  @encoder.av_zlib_compress(data)
}

///|
pub fn zlib_decompress(data : Bytes, max_output : Int32) -> Bytes raise {
  guard max_output > 0 else {
    fail("restricted: output limit must be positive")
  }
  require(@image.inflate_zlib(data, max_output))
}

///|
pub fn wav_to_flac(input : Bytes) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(input))
  let width = wave.bits_per_sample / 8
  let samples = Array::makei(wave.samples.length() / width, i => {
    let pos = i * width
    if width == 1 {
      wave.samples[pos].to_int() - 128
    } else {
      let mut sample = 0
      for j in 0..<width {
        sample = sample | (wave.samples[pos + j].to_int() << (8 * j))
      }
      let shift = 32 - 8 * width
      sample << shift >> shift
    }
  })
  let encoded = require(
    @audio_encode.flac_encode(
      samples,
      wave.channels,
      wave.sample_rate,
      wave.bits_per_sample,
    ),
  )
  let out = b"fLaC\x80\x00\x00\x22".to_array()
  out.append(encoded.streaminfo.to_array())
  for packet in encoded.frames {
    out.append(packet.to_array())
  }
  Bytes::from_array(out)
}

///|
pub fn flac_to_wav(input : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_flac_decode(input))
  let width = (audio.bits + 7) / 8
  guard audio.samples.length() <= (0x7fffffff - 44) / width else {
    fail("restricted: decoded PCM exceeds WAV capacity")
  }
  let storage_bits = if audio.bits <= 16 { 16 } else { 32 }
  let pcm = Bytes::makei(audio.samples.length() * width, i => {
    let aligned = audio.samples[i / width] >> (storage_bits - width * 8)
    if width == 1 {
      (aligned + 128).to_byte()
    } else {
      (aligned >> (8 * (i % width))).to_byte()
    }
  })
  encode_wav(audio.channels, audio.sample_rate, width * 8, pcm)
}

///|
pub fn decode_ogg_theora_frame(data : Bytes, index : Int) -> (Json, Bytes) raise {
  guard index >= 0 else { fail("restricted: frame index must be nonnegative") }
  let stream = require(@format_decode.av_ogg_theora_open(data))
  let decoder = @theora.TheoraDecoder::new()
  decoder.parse_extradata(stream.extradata)
  guard decoder.is_initialized() && decoder.error_count() == 0 else {
    fail("restricted: invalid Theora headers")
  }
  let mut current = 0
  for packet in stream.packets {
    let frames = decoder.decode(packet.data)
    guard decoder.error_count() == 0 else {
      fail("restricted: Theora frame decoding failed")
    }
    for frame in frames {
      if current == index {
        let info : Json = {
          "format": "theora",
          "width": frame.width,
          "height": frame.height,
          "pixel_format": frame.pix_fmt,
          "frame_index": index,
          "fps_num": stream.fps_num,
          "fps_den": stream.fps_den,
          "keyframe": frame.keyframe,
        }
        return (info, frame.data)
      }
      current += 1
    }
  }
  fail("restricted: Theora frame index is outside the stream")
}

///|
/// Decode every frame of an Ogg/Theora stream in one pass. Returns the
/// stream summary (`format`, visible `width`/`height`, `pixel_format`,
/// `fps_num`/`fps_den`, `frame_count`) and each frame's tightly packed
/// planar Y/Cb/Cr bytes.
pub fn decode_ogg_theora_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let stream = require(@format_decode.av_ogg_theora_open(data))
  let decoder = @theora.TheoraDecoder::new()
  decoder.parse_extradata(stream.extradata)
  guard decoder.is_initialized() && decoder.error_count() == 0 else {
    fail("restricted: invalid Theora headers")
  }
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""
  for packet in stream.packets {
    let decoded = decoder.decode(packet.data)
    guard decoder.error_count() == 0 else {
      fail("restricted: Theora frame decoding failed")
    }
    for frame in decoded {
      width = frame.width
      height = frame.height
      pix_fmt = frame.pix_fmt
      frames.push(frame.data)
    }
  }
  guard !frames.is_empty() else {
    fail("restricted: Theora stream has no frames")
  }
  let info : Json = {
    "format": "theora",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "fps_num": stream.fps_num,
    "fps_den": stream.fps_den,
    "frame_count": frames.length(),
  }
  (info, frames)
}

///|
priv struct Mp3GaplessInfo {
  start_skip : Int
  has_frames : Bool
  first_discard : Int64
  last_discard : Int64
}

///|
fn mp3_be32_u64(data : Bytes, off : Int) -> Int64 {
  (data[off].to_int64() << 24) |
  (data[off + 1].to_int64() << 16) |
  (data[off + 2].to_int64() << 8) |
  data[off + 3].to_int64()
}

///|
/// Parse the Xing/Info frame's LAME-style encoder delay and padding, matching
/// FFmpeg's `mp3_parse_info_tag` (only when the encoder version starts with
/// LAME, Lavf or Lavc). `start_skip` covers the encoder delay plus the 529
/// sample decoder delay; end trimming uses the `first_discard_sample` /
/// `last_discard_sample` range FFmpeg derives from the Xing frame count.
fn mp3_gapless_info(
  data : Bytes,
  track : @format_shared.RawAudioTrack,
) -> Mp3GaplessInfo? {
  if track.info_frame_size <= 0 || track.frames.is_empty() {
    return None
  }
  let info_start = track.frames[0].pos.to_int() - track.info_frame_size
  let info_end = info_start + track.info_frame_size
  if info_start < 0 || info_end > data.length() {
    return None
  }
  let header = match
    @shared.avpriv_mpegaudio_decode_header(
      @format_shared.rb32(data, info_start),
    ) {
    Ok(h) => h
    Err(_) => return None
  }
  let magic_at = info_start + 4 + @format_shared.xing_offset(header)
  if magic_at + 8 > info_end {
    return None
  }
  let magic = data[magic_at:magic_at + 4]
  if magic != b"Xing"[:] && magic != b"Info"[:] {
    return None
  }
  let flags = mp3_be32_u64(data, magic_at + 4).to_int()
  let mut pos = magic_at + 8
  let mut frames = 0L
  if (flags & 1) != 0 {
    if pos + 4 > info_end {
      return None
    }
    frames = mp3_be32_u64(data, pos)
    pos += 4
  }
  if (flags & 2) != 0 {
    if pos + 4 > info_end {
      return None
    }
    pos += 4
  }
  if (flags & 4) != 0 {
    if pos + 100 > info_end {
      return None
    }
    pos += 100
  }
  if (flags & 8) != 0 {
    if pos + 4 > info_end {
      return None
    }
    pos += 4
  }
  // 9-byte encoder string + revision + lowpass + peak(4) + radio gain(2) +
  // audiophile gain(2) + flags/ATH + bitrate + 3-byte delay/padding.
  if pos + 24 > info_end {
    return None
  }
  let version = data[pos:pos + 4]
  if version != b"LAME"[:] && version != b"Lavf"[:] &&
    version != b"Lavc"[:] {
    return None
  }
  let dp = pos + 21
  let v = (data[dp].to_int() << 16) |
    (data[dp + 1].to_int() << 8) |
    data[dp + 2].to_int()
  let start_pad = v >> 12
  let end_pad = v & 0xFFF
  let spf = track.frame_size.to_int64()
  let start_skip = start_pad + 529
  if frames > 0L {
    let last = frames * spf
    let first = -end_pad.to_int64() + 529L + last
    Some({
      start_skip,
      has_frames: true,
      first_discard: first,
      last_discard: last,
    })
  } else {
    Some({
      start_skip,
      has_frames: false,
      first_discard: 0L,
      last_discard: 0L,
    })
  }
}

///|
/// Decode an MPEG audio elementary stream to signed 16-bit WAV. A leading
/// Xing/Info frame carrying LAME-style delay/padding metadata is applied like
/// FFmpeg's raw MP3 demuxer (encoder delay + 529 samples skipped at the start,
/// decoder tail padded and trimmed at the end).
pub fn mpeg_audio_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_shared.av_mp3_open(data))
  let gapless = mp3_gapless_info(data, track)
  let decoder = @audio_decode.new_mp3_decoder()
  let samples : Array[Byte] = []
  let mut skip_remaining : Int64 = match gapless {
    Some(info) => info.start_skip.to_int64()
    None => 0L
  }
  for frame in track.frames {
    let start = frame.pos.to_int()
    let pcm = require(
      decoder.decode_frame(data[start:start + frame.size].to_owned()),
    )
    guard pcm.sample_rate == track.sample_rate &&
      pcm.channels == track.channels else {
      fail("restricted: MPEG audio stream parameters change")
    }
    let bytes = pcm.pcm_bytes()
    let sample_bytes = (track.channels * 2).to_int()
    let frame_samples = bytes.length() / sample_bytes
    let mut head = 0
    if skip_remaining > 0L {
      let take = if skip_remaining > frame_samples.to_int64() {
        frame_samples.to_int64()
      } else {
        skip_remaining
      }
      head = take.to_int()
      skip_remaining -= take
    }
    let mut tail_keep = frame_samples
    match gapless {
      Some(info) =>
        if info.has_frames && frame_samples > 0 {
          let pstart = frame.pts
          let pend = pstart + frame_samples.to_int64()
          if pend >= info.first_discard && pstart < info.last_discard {
            let diff = pend - info.first_discard
            let discard = if diff > frame_samples.to_int64() {
              frame_samples.to_int64()
            } else {
              diff
            }
            if discard > 0L {
              tail_keep = frame_samples - discard.to_int()
            }
          }
        }
      None => ()
    }
    if tail_keep > head {
      samples.append(
        bytes[head * sample_bytes:tail_keep * sample_bytes].to_array(),
      )
    }
  }
  guard !samples.is_empty() else {
    fail("restricted: MPEG audio stream has no frames")
  }
  encode_wav(track.channels, track.sample_rate, 16, Bytes::from_array(samples))
}

///|
/// Decode an image with an explicitly specified format.
pub fn decode_image_as(data : Bytes, format : String) -> (Json, BytesView) raise {
  if format == "tga" {
    let image = require(@image.av_targa_decode(data))
    let pixels = with_palette(image.data, image.palette, image.pix_fmt)
    return (image_info("tga", image.width, image.height, image.pix_fmt), pixels[:])
  }
  let (info, pixels) = decode(data)
  guard info is Object(fields) && fields.get("format") is Some(String(found)) && found == format else {
    fail("restricted: input does not match the selected image format")
  }
  (info, pixels)
}

///|
///|
/// Build a 16-bit WAV from decoded Vorbis channel planes (FFmpeg native
/// channel order). Shared by the Ogg and Matroska Vorbis entry points.
fn vorbis_planes_to_wav(
  planes : Array[Array[Double]],
  channels : Int32,
  sample_rate : Int32,
) -> Bytes raise {
  guard planes.length() == channels && !planes.is_empty() else {
    fail("restricted: invalid Vorbis channel data")
  }
  let frames = planes[0].length()
  guard frames <= (0x7fffffff - 44) / (2 * channels) else {
    fail("restricted: decoded audio exceeds WAV capacity")
  }
  for plane in planes {
    guard plane.length() == frames else {
      fail("restricted: inconsistent Vorbis channel data")
    }
  }
  let pcm = Bytes::makei(frames * channels * 2, i => {
    let channel = (i / 2) % channels
    let frame = i / (2 * channels)
    let sample = (planes[channel][frame] * 32768.0)
      .round()
      .to_int()
      .clamp(min=-32768, max=32767)
    (sample >> (8 * (i % 2))).to_byte()
  })
  encode_wav(channels, sample_rate, 16, pcm)
}

///|
/// Decode a single Ogg Vorbis stream to signed 16-bit WAV.
pub fn ogg_vorbis_to_wav(data : Bytes) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_vorbis_open(data))
  let decoder = require(
    @audio_decode.vorbis_decoder_new(
      stream.id_header,
      stream.setup_header,
    ),
  )
  let first_page_granule = if stream.packets.is_empty() {
    1L
  } else {
    stream.packets[0].granule
  }
  let planes = require(
    decoder.decode_stream_trimmed(
      stream.packets.map(packet => packet.data),
      stream.total_samples,
      first_page_granule=first_page_granule,
    ),
  )
  vorbis_planes_to_wav(planes, stream.channels, stream.sample_rate)
}

///|
fn wav_sample_s16(samples : BytesView, offset : Int32, width : Int32) -> Int32 {
  if width == 1 {
    return (samples[offset].to_int() - 128) << 8
  }
  let high = samples[offset + width - 2].to_int() |
    (samples[offset + width - 1].to_int() << 8)
  let signed = high << 16 >> 16
  if width == 2 {
    return signed
  }
  let round_byte = samples[offset + width - 3].to_int()
  let tail_nonzero = width == 4 && samples[offset] != 0
  if round_byte > 128 ||
    (round_byte == 128 && (tail_nonzero || (signed & 1) != 0)) {
    (signed + 1).min(32767)
  } else {
    signed
  }
}

///|
pub fn pcm_wave_to_wav16(wave : @shared.PcmWave) -> Result[Bytes, String] {
  let width = wave.bits_per_sample / 8
  guard width >= 1 && width <= 4 else { return Err("Invalid PCM depth") }
  let count = wave.samples.length() / width
  guard count <= (0x7fffffff - 44) / 2 else {
    return Err("WAV exceeds RIFF capacity")
  }
  let pcm = if width == 2 {
    wave.samples
  } else {
    Bytes::makei(count * 2, i => {
      let sample = wav_sample_s16(wave.samples, i / 2 * width, width)
      (sample >> (i % 2 * 8)).to_byte()
    })[:]
  }
  @wav_encoder.pcm_wav_write({ ..wave, samples: pcm, bits_per_sample: 16, })
}

///|
pub fn wav_to_wav16(data : Bytes) -> Bytes raise {
  require(pcm_wave_to_wav16(require(@wav.pcm_wav_read(data))))
}

///|
/// Return the local tag and universal label mapping used by the MXF primer.
pub fn mxf_primer_tags() -> Json {
  let hex = "0123456789abcdef"
  let tags : Array[Json] = @format_encode.mxf_mux_tag_batch.map(entry => {
    let (tag, label) = entry
    let text = StringBuilder()
    for byte in label {
      text.write_char(hex[(byte.to_int() >> 4) & 15].to_int().unsafe_to_char())
      text.write_char(hex[byte.to_int() & 15].to_int().unsafe_to_char())
    }
    { "tag": tag, "ul": text.to_string() }
  })
  Json::array(tags)
}
