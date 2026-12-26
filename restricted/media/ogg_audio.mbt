///|
/// Ogg audio container paths built on the restricted Ogg demuxers/muxers and
/// the FLAC, Speex and Vorbis codecs.
///
/// - `ogg_flac_to_wav`: Ogg FLAC (RFC 5334 mapping) -> native `fLaC` stream
///   reassembled by the demuxer -> FLAC decode -> integer PCM WAV with the
///   source bit depth preserved (`flac_to_wav` alignment).
/// - `wav_to_ogg_flac`: integer PCM WAV -> FLAC encode -> Ogg FLAC muxer.
/// - `ogg_speex_to_wav`: Ogg Speex -> native Speex decode -> s16 WAV.
/// - `wav_to_ogg_vorbis`: stereo integer PCM WAV -> native Vorbis encode ->
///   Ogg Vorbis muxer. The reverse direction is `ogg_vorbis_to_wav`.

///|
/// Decode a native FLAC stream (as reassembled by the Ogg FLAC demuxer) into
/// an integer PCM WAV. Keeps the source sample rate, channel count and bit
/// depth, with the same sample alignment as `flac_to_wav`: 8-bit samples are
/// stored unsigned (biased by 128), wider samples are sign-extended
/// little-endian in `(bits + 7) / 8` bytes.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn ogg_flac_stream_to_wav(input : Bytes) -> Bytes raise {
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
/// Decode a single Ogg FLAC logical stream to an integer PCM WAV. The Ogg
/// mapping is reassembled into a native FLAC stream and decoded with the
/// native FLAC decoder; source sample rate, channels and bit depth are kept.
pub fn ogg_flac_to_wav(data : Bytes) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_flac_open(data))
  ogg_flac_stream_to_wav(stream.stream)
}

///|
/// Convert interleaved little-endian integer PCM bytes into signed integers:
/// 8-bit WAV samples are unsigned (offset by 128), wider samples are two's
/// complement sign-extended to 32 bits.
fn ogg_wav_pcm_to_i32(samples : BytesView, bits : Int32) -> Array[Int32] {
  let width = bits / 8
  let out : Array[Int32] = []
  for i in 0..<(samples.length() / width) {
    let pos = i * width
    if width == 1 {
      out.push(samples[pos].to_int() - 128)
    } else {
      let mut sample = 0
      for j in 0..<width {
        sample = sample | (samples[pos + j].to_int() << (8 * j))
      }
      let shift = 32 - 8 * width
      out.push(sample << shift >> shift)
    }
  }
  out
}

///|
/// Encode an integer PCM WAV (8/16/24/32-bit, one to eight channels) as an
/// Ogg FLAC stream. The PCM samples are encoded losslessly with the native
/// FLAC encoder and framed with the Ogg FLAC mapping.
///
/// The mapping carries one VORBIS_COMMENT metadata block after STREAMINFO.
/// FFmpeg's Ogg demuxer rejects Ogg FLAC streams whose first packet is only
/// the mapping header ("Headers mismatch for stream 0: expected 2 received
/// 1"); with the comment block the output is accepted by FFmpeg and by
/// `ogg_flac_to_wav`.
pub fn wav_to_ogg_flac(data : Bytes) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.bits_per_sample == 8 ||
    wave.bits_per_sample == 16 ||
    wave.bits_per_sample == 24 ||
    wave.bits_per_sample == 32 else {
    fail("restricted: Ogg FLAC encoding needs 8/16/24/32-bit integer PCM WAV")
  }
  let samples = ogg_wav_pcm_to_i32(wave.samples, wave.bits_per_sample)
  let encoded = require(
    @audio_encode.flac_encode(
      samples,
      wave.channels,
      wave.sample_rate,
      wave.bits_per_sample,
    ),
  )
  // Metadata block header: last-block flag | VORBIS_COMMENT (4), 24-bit size.
  let body = @format_shared.vorbis_comment_body("moonbit", [])
  let comment : Array[Byte] = [b'\x84']
  let size = body.length()
  comment.push(((size >> 16) & 0xFF).to_byte())
  comment.push(((size >> 8) & 0xFF).to_byte())
  comment.push((size & 0xFF).to_byte())
  comment.append(body)
  let mux = require(
    @format_encode.ogg_flac_muxer_new(
      encoded.streaminfo,
      [Bytes::from_array(comment)],
      encoded.total_samples,
    ),
  )
  for packet in encoded.frames {
    require(mux.write_packet(packet))
  }
  mux.finish()
}

///|
/// Decode a single Ogg Speex logical stream to signed 16-bit PCM WAV. The
/// first header packet is passed as extradata; every audio packet decodes to
/// planar float rows (one per channel), which are interleaved, scaled to
/// 16-bit and written as a WAV in the stream's rate and channel count.
///
/// All decoded samples are kept. The EOS granule (`total_samples`) may sit
/// below the decoded packet total because libspeex records its encoder
/// lookahead there: for the verification stream (25 packets x 160 samples)
/// the granule is 3960 while 4000 samples decode, and FFmpeg's own decode of
/// that stream yields all 4000 samples. Trimming to `total_samples` would
/// therefore drop 40 trailing samples relative to FFmpeg, so the decoded
/// plane length is used instead.
pub fn ogg_speex_to_wav(data : Bytes) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_speex_open(data))
  let decoder = require(
    @audio_decode.speex_decoder_new(
      Some(stream.extradata),
      stream.rate,
      stream.channels,
    ),
  )
  let planes : Array[Array[Double]] = []
  for _channel in 0..<stream.channels {
    planes.push([])
  }
  for packet in stream.packets {
    let rows = require(decoder.decode_packet(packet.data))
    guard rows.length() == stream.channels else {
      fail("restricted: inconsistent Speex channel data")
    }
    for channel in 0..<stream.channels {
      planes[channel].append(rows[channel])
    }
  }
  speex_planes_to_wav(planes, stream.channels, stream.rate)
}

///|
/// Interleave planar Speex float rows, scale to signed 16-bit and build a
/// WAV at the given channel count and sample rate.
fn speex_planes_to_wav(
  planes : Array[Array[Double]],
  channels : Int32,
  rate : Int32,
) -> Bytes raise {
  guard !planes.is_empty() else {
    fail("restricted: invalid Speex channel data")
  }
  let frames = planes[0].length()
  for plane in planes {
    guard plane.length() == frames else {
      fail("restricted: inconsistent Speex channel data")
    }
  }
  guard frames > 0 else { fail("restricted: Speex stream has no decoded audio") }
  guard frames <= (0x7fffffff - 44) / (2 * channels) else {
    fail("restricted: decoded audio exceeds WAV capacity")
  }
  let pcm = Bytes::makei(frames * channels * 2, i => {
    let channel = (i / 2) % channels
    let frame = i / (2 * channels)
    let sample = (planes[channel][frame] * 32768.0).round().to_int().clamp(
      min=-32768,
      max=32767,
    )
    (sample >> (8 * (i % 2))).to_byte()
  })
  encode_wav(channels, rate, 16, pcm)
}

///|
/// Encode an integer PCM WAV (8/16-bit, mono or stereo, 8/16/32 kHz) as an
/// Ogg Speex stream with the native Speex encoder (CBR, quality 0-10, default
/// 8). One Speex frame per audio packet. The 80-byte Speex header opens the
/// stream on a BOS page, followed by a Vorbis comment packet and the audio
/// packets. Granules follow speexenc: `(id + 1) * frame_size - lookahead`,
/// clamped to the input frame count, so the final granule equals the number
/// of input frames after the encoder lookahead trim.
///
/// 8-bit WAV samples are converted the way speexenc does:
/// `(sample << 8) ^ 0x8000`; 16-bit samples are passed through unchanged,
/// both as floats in 16-bit PCM scale (the libspeex float-input convention).
pub fn wav_to_ogg_speex(data : Bytes, quality~ : Int32 = 8) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.channels == 1 || wave.channels == 2 else {
    fail("restricted: Speex encoding supports mono or stereo input only")
  }
  guard wave.bits_per_sample == 8 || wave.bits_per_sample == 16 else {
    fail("restricted: Speex encoding needs 8/16-bit integer PCM WAV")
  }
  let rate = wave.sample_rate
  guard rate == 8000 || rate == 16000 || rate == 32000 else {
    fail("restricted: Speex encoding needs an 8, 16 or 32 kHz WAV")
  }
  let encoder = require(
    @audio_encode.speex_encoder_new(rate, wave.channels, quality~),
  )
  let width = wave.bits_per_sample / 8
  let channels = wave.channels
  let frame = encoder.frame_size()
  let total_samples = wave.samples.length() / (width * channels)
  guard total_samples > 0 else { fail("restricted: WAV has no audio frames") }
  let lookahead = encoder.lookahead()
  let nframes = (total_samples + lookahead + frame - 1) / frame
  let serial = 0x53504558
  let out : Array[Byte] = []
  @format_encode.ogg_write_page(
    out, serial, 0, 2, 0L, encoder.header_packet(),
  )
  let mut seq = 1
  let comment = Bytes::from_array(
    @format_shared.vorbis_comment_body("moonbit", []),
  )
  seq = @format_encode.ogg_write_packet_pages(
    out, serial, seq, 0L, comment, false,
  )
  let frame_in : FixedArray[Float] = FixedArray::make(frame * channels, 0.0)
  let total = total_samples.to_int64()
  for id in 0..<nframes {
    let base = id * frame
    // speexenc's read_samples leaves its input buffer untouched once the WAV
    // is exhausted, so the trailing lookahead frame re-encodes the last
    // (zero padded) block instead of an all-zero block.
    if base < total_samples {
      for i in 0..<(frame * channels) {
        frame_in[i] = 0.0
      }
      for i in 0..<frame {
        let pos = base + i
        if pos < total_samples {
          for c in 0..<channels {
            let idx = (pos * channels + c) * width
            let value = if width == 1 {
              (wave.samples[idx].to_int() - 128) * 256
            } else {
              let raw = wave.samples[idx].to_int() |
                (wave.samples[idx + 1].to_int() << 8)
              raw << 16 >> 16
            }
            frame_in[i * channels + c] = Float::from_int(value)
          }
        }
      }
    }
    let packet = encoder.encode_frame(frame_in)
    let mut granule = ((id + 1) * frame - lookahead).to_int64()
    if granule > total {
      granule = total
    }
    seq = @format_encode.ogg_write_packet_pages(
      out, serial, seq, granule, packet, id + 1 == nframes,
    )
  }
  Bytes::from_array(out)
}

///|
/// Encode a stereo integer PCM WAV as an Ogg Vorbis stream using the native
/// Vorbis encoder (stereo only, quality 8 => roughly 64). The WAV may be
/// 8/16/24/32-bit PCM; samples are normalised to [-1, 1) with the same
/// full-scale divisors FFmpeg uses for s16/s32/u8 PCM, queued in
/// `frame_size`-sample MDCT blocks (the final partial block is zero padded),
/// encoded one packet per block, and flushed for the last packet.
///
/// The three Xiph-laced headers from `extradata` are split into the
/// identification, comment and setup headers and written verbatim
/// (`preserve_comment`). Presentation granules advance by real input samples:
/// each packet carries `frame_size` samples except the final ones, which
/// carry only the remainder, so the last page granule equals the input frame
/// count and decoding returns exactly that many frames (zero padding of the
/// final block is not reported).
pub fn wav_to_ogg_vorbis(data : Bytes, quality~ : Int32 = 8) -> Bytes raise {
  let wave = require(@wav.pcm_wav_read(data))
  guard wave.channels == 2 else {
    fail("restricted: the Vorbis encoder supports stereo input only")
  }
  guard wave.bits_per_sample == 8 ||
    wave.bits_per_sample == 16 ||
    wave.bits_per_sample == 24 ||
    wave.bits_per_sample == 32 else {
    fail("restricted: Vorbis encoding needs 8/16/24/32-bit integer PCM WAV")
  }
  let encoder = require(
    @audio_encode.vorbis_encoder_new(wave.sample_rate, 2, quality~),
  )
  let block = encoder.frame_size
  guard block > 0 else { fail("restricted: invalid Vorbis frame size") }
  let samples = ogg_wav_pcm_to_i32(wave.samples, wave.bits_per_sample)
  let width = wave.bits_per_sample / 8
  // Full-scale divisor: 128 for unsigned 8-bit PCM, 2^(8*width-1) otherwise.
  let scale = 1.0 /
    (if width == 1 {
      128.0
    } else {
      32768.0 * (1 << (8 * (width - 2))).to_double()
    })
  let total_frames = samples.length() / 2
  guard total_frames > 0 else { fail("restricted: WAV has no audio frames") }
  let nframes = (total_frames + block - 1) / block
  let queue : Array[Array[Double]] = []
  for f in 0..<nframes {
    let frame : Array[Double] = Array::make(block * 2, 0.0)
    for i in 0..<block {
      let pos = f * block + i
      if pos < total_frames {
        frame[i * 2] = samples[pos * 2].to_double() * scale
        frame[i * 2 + 1] = samples[pos * 2 + 1].to_double() * scale
      }
    }
    queue.push(frame)
  }
  let packets : Array[Bytes] = []
  for k in 0..<nframes {
    let pkt = require(encoder.encode(queue, k, 1, false))
    if pkt.length() > 0 {
      packets.push(pkt)
    }
  }
  let tail = require(encoder.encode(queue, nframes, 0, true))
  if tail.length() > 0 {
    packets.push(tail)
  }
  guard !packets.is_empty() else {
    fail("restricted: Vorbis encoder produced no packets")
  }
  let extradata = match encoder.extradata() {
    Some(value) => value
    None => fail("restricted: Vorbis encoder did not produce headers")
  }
  let (h0, h1, h2) = @audio_encode.vorbis_e2e_split_extradata(extradata)
  let mux = require(
    @format_encode.ogg_vorbis_muxer_new(h0, h1, h2, preserve_comment=true),
  )
  // Real-sample presentation granules matching FFmpeg's native Vorbis
  // encoder: the first packet primes the overlap on a zero-granule page (the
  // decoder drops its output), and the remaining packets advance the granule
  // up to the real input frame count, capped on the final packet.
  let mut written = 0
  for i, pkt in packets {
    let samples_in_packet = if i == 0 {
      0
    } else {
      let n = (total_frames - written).clamp(min=0, max=block)
      written += n
      n
    }
    mux.write_packet(pkt, samples_in_packet)
  }
  mux.finish()
}


///|
/// Rewrite a single-stream Ogg Vorbis file through the restricted Ogg Vorbis
/// muxer. With `tags=None` the original comment header bytes are preserved
/// verbatim; `Some(tags)` rebuilds the comment header from the given Vorbis
/// comment pairs. The identification and setup headers, serial and every
/// audio packet (with its sample duration) are copied in order.
pub fn ogg_vorbis_remux(
  data : Bytes,
  tags : Array[(String, String)]?,
) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_vorbis_open(data))
  guard !stream.packets.is_empty() && stream.total_samples > 0L else {
    fail("restricted: Ogg Vorbis stream has no presentation samples")
  }
  guard stream.packets.length() > 1 else {
    fail("restricted: Ogg Vorbis stream has too few packets")
  }
  let samples : Array[Int32] = Array::make(stream.packets.length(), 0)
  let mut raw_total = 0L
  for i = 1; i < stream.packets.length(); i = i + 1 {
    let block = stream.packets[i].duration + stream.packets[i].end_trim
    guard block > 0 else {
      fail("restricted: Ogg Vorbis packet has an invalid duration")
    }
    samples[i] = block
    raw_total += block.to_int64()
  }
  let trim = raw_total - stream.total_samples
  let last = stream.packets.length() - 1
  guard trim >= 0L && trim <= samples[last].to_int64() else {
    fail("restricted: Ogg Vorbis end trim exceeds the final packet")
  }
  samples[last] = (samples[last].to_int64() - trim).to_int()
  let mux = match tags {
    Some(value) =>
      require(
        @format_encode.ogg_vorbis_muxer_new(
          stream.id_header,
          stream.comment_header,
          stream.setup_header,
          serial=stream.serial,
          tags=value,
        ),
      )
    None =>
      require(
        @format_encode.ogg_vorbis_muxer_new(
          stream.id_header,
          stream.comment_header,
          stream.setup_header,
          serial=stream.serial,
          preserve_comment=true,
        ),
      )
  }
  for i, packet in stream.packets {
    mux.write_packet(packet.data, samples[i])
  }
  mux.finish()
}

///|
/// Stream-copy a native FLAC file into Ogg FLAC (RFC 5334 mapping) without
/// re-encoding: STREAMINFO, all metadata blocks (Vorbis comments ordered
/// first, with the last-block flag rewritten) and every CRC-checked audio
/// frame are preserved. If the input has no metadata blocks, an empty
/// VORBIS_COMMENT block is added.
pub fn flac_to_ogg_flac(data : Bytes) -> Bytes raise {
  let (track, raw_headers) = require(
    @format_decode.av_flac_open_with_metadata(data),
  )
  guard !track.frames.is_empty() else {
    fail("restricted: FLAC stream has no frames")
  }
  let headers : Array[Bytes] = []
  for header in raw_headers {
    headers.push(header)
  }
  if headers.is_empty() {
    let body = @format_shared.vorbis_comment_body("moonbit", [])
    let comment : Array[Byte] = [b'\x84']
    let size = body.length()
    comment.push(((size >> 16) & 0xFF).to_byte())
    comment.push(((size >> 8) & 0xFF).to_byte())
    comment.push((size & 0xFF).to_byte())
    comment.append(body)
    headers.push(Bytes::from_array(comment))
  }
  let ordered : Array[Bytes] = headers.filter(header => (header[0].to_int() & 0x7F) == 4)
  ordered.append(headers.filter(header => (header[0].to_int() & 0x7F) != 4))
  for i, header in ordered {
    let flags = (header[0].to_int() & 0x7F) |
      (if i + 1 == ordered.length() { 0x80 } else { 0 })
    if flags != header[0].to_int() {
      let updated : Array[Byte] = [flags.to_byte()]
      updated.append(header[1:].to_array())
      ordered[i] = Bytes::from_array(updated)
    }
  }
  let mux = require(
    @format_encode.ogg_flac_muxer_new(
      track.streaminfo, ordered, track.total_samples,
    ),
  )
  for frame in track.frames {
    let start = frame.pos.to_int()
    require(mux.write_packet(data[start:start + frame.size].to_owned()))
  }
  mux.finish()
}///|
/// Stream-copy a single Ogg Speex logical stream through the restricted Ogg
/// page writer: the Speex header and every audio packet are preserved and
/// granules advance by packet durations, ending on the original total. Omit
/// `tags` to keep the original Vorbis comment packet verbatim, or pass
/// key/value pairs to rebuild it (an empty array clears all comments).
pub fn ogg_speex_remux(
  data : Bytes,
  tags : Array[(String, String)]?,
) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_speex_open(data))
  guard !stream.packets.is_empty() else {
    fail("restricted: Ogg Speex stream has no audio packets")
  }
  let comment = match tags {
    Some(value) =>
      Bytes::from_array(@format_shared.vorbis_comment_body("moonbit", value))
    None => stream.comment_header
  }
  let out : Array[Byte] = []
  let mut seq = 0
  @format_encode.ogg_write_page(out, stream.serial, seq, 2, 0L, stream.extradata)
  seq += 1
  seq = @format_encode.ogg_write_packet_pages(
    out,
    stream.serial,
    seq,
    0L,
    comment,
    false,
  )
  let last = stream.packets.length() - 1
  for i, packet in stream.packets {
    // Preserve the original packet timing: the first packet may start
    // before zero when the Speex encoder lookahead is carried in the granule.
    let step = if stream.samples_per_packet > 0 {
      stream.samples_per_packet
    } else {
      packet.duration
    }
    let granule = packet.pts + step.to_int64()
    seq = @format_encode.ogg_write_packet_pages(
      out,
      stream.serial,
      seq,
      granule,
      packet.data,
      i == last,
    )
  }
  Bytes::from_array(out)
}

///|
/// Extract a single Ogg FLAC logical stream as a native `fLaC` stream without
/// re-encoding: the demuxer's reassembled `fLaC` header, metadata blocks and
/// every audio frame are returned verbatim.
pub fn ogg_flac_to_flac(data : Bytes) -> Bytes raise {
  let stream = require(@format_decode.av_ogg_flac_open(data))
  guard !stream.stream.is_empty() else {
    fail("restricted: Ogg FLAC stream is empty")
  }
  stream.stream
}
