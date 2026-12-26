///|
/// Resampling facade over the libswresample polyphase port: FFmpeg's
/// `aresample` semantics (32 taps, kaiser 9, mirrored start-up history
/// and flush tail) applied to a fully decoded stream.
/// Copyright (c) 2004-2012 Michael Niedermayer <michaelni@gmx.at>
/// bessel function: Copyright (c) 2006 Xiaogang Zhang
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Convert normalized PCM to signed samples with round-to-nearest-even.
fn playback_pcm_quantize(sample : Double, bits : Int32) -> Int32 {
  let scale = (1L << (bits - 1)).to_double()
  let scaled = (sample * scale).clamp(min=-scale, max=scale - 1.0)
  let lower = scaled.floor().to_int()
  let remainder = scaled - lower.to_double()
  if remainder > 0.5 || (remainder == 0.5 && (lower & 1) != 0) {
    lower + 1
  } else {
    lower
  }
}

///|
/// Replace the PCM planes of a decoded stream at its existing sample rate
/// and channel layout. The duration now describes the replacement PCM.
pub fn DecodedAudio::with_pcm_samples(
  self : DecodedAudio,
  samples : Array[Array[Double]],
  read_error? : String,
) -> DecodedAudio raise MediaError {
  guard samples.get(0) is Some(first) &&
    samples.length() == self.channels &&
    samples.all(plane => plane.length() == first.length()) &&
    self.sample_rate > 0 else {
    raise DecodeError("Replacement PCM does not match the decoded audio layout")
  }
  {
    ..self,
    samples,
    duration_seconds: Some(
      first.length().to_double() / self.sample_rate.to_double(),
    ),
    read_error: read_error.unwrap_or(self.read_error),
    s16_shift: 0,
  }
}

///|
/// The AV channel layout mask of the stream; 0 when the source declares none.
pub fn DecodedAudio::channel_mask(self : DecodedAudio) -> UInt32 {
  self.channel_mask
}

///|
/// The same stream carrying another channel layout mask.
pub fn DecodedAudio::with_channel_mask(
  self : DecodedAudio,
  channel_mask~ : UInt32,
) -> DecodedAudio {
  { ..self, channel_mask }
}

///|
/// Replace the PCM, the sample rate and the channel layout of a decoded
/// stream at once, as a filter chain that changes the tempo or the
/// layout does. The channel count follows the planes, and the duration
/// now describes the replacement PCM.
pub fn DecodedAudio::with_pcm_layout(
  self : DecodedAudio,
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  channel_mask~ : UInt32,
) -> DecodedAudio raise MediaError {
  guard samples.get(0) is Some(first) &&
    samples.all(plane => plane.length() == first.length()) &&
    sample_rate > 0 else {
    raise DecodeError("Replacement PCM does not match the decoded audio layout")
  }
  {
    ..self,
    samples,
    sample_rate,
    channels: samples.length(),
    channel_mask,
    duration_seconds: Some(
      first.length().to_double() / sample_rate.to_double(),
    ),
    s16_shift: 0,
  }
}

///|
/// Resample every channel of a decoded stream to `rate` (8000..=192000).
/// The whole stream is fed in one pass (output values never depend on
/// chunking); equal rates return the stream unchanged.  The returned
/// `DecodedAudio` carries the new rate with all labels preserved.
pub fn DecodedAudio::resample_to(
  self : DecodedAudio,
  rate : Int32,
) -> DecodedAudio raise MediaError {
  if rate == self.sample_rate {
    return self
  }
  guard rate >= 8000 && rate <= 192000 else {
    raise DemuxError("resample: target rate must be in 8000..=192000")
  }
  let resampler = @swr.SwrResampler::new(
    in_rate=self.sample_rate,
    out_rate=rate,
    channels=self.channels,
  ) catch {
    InvalidResampleConfig(m) => raise DemuxError(m)
  }
  let per_channel : Array[Array[Double]] = []
  for _ in 0..<self.channels {
    per_channel.push([])
  }
  // process + flush, then reassemble per channel (the resampler returns
  // one plane of new samples per call).
  let calls : Array[Array[Array[Double]]] = [
    resampler.process(self.samples) catch {
      InvalidResampleConfig(m) => raise DemuxError(m)
    },
    resampler.flush(),
  ]
  for call in calls {
    for ci in 0..<call.length() {
      for v in call[ci] {
        per_channel[ci].push(v)
      }
    }
  }
  {
    samples: per_channel,
    sample_rate: rate,
    channels: self.channels,
    format_name: self.format_name,
    codec_id: self.codec_id,
    duration_seconds: self.duration_seconds,
    read_error: self.read_error,
    channel_mask: self.channel_mask,
    s16_shift: 0,
  }
}
