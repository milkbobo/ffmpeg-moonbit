///|
/// Additional PCM / G.711 container conversions: Berkeley IRCAM, native SoX,
/// NIST SPHERE, Audio Visual Research (AVR) and Psion 3 WVE. Decoding uses
/// the reviewed format_decode readers and a shared RawAudioTrack-to-WAV
/// bridge; encoding uses the reviewed format_encode headers.

///|
fn pm_track_payload(
  data : Bytes,
  track : @format_shared.RawAudioTrack,
) -> Bytes {
  let out : Array[Byte] = []
  for frame in track.frames {
    out.append(acw_slice(data, frame.pos, frame.size).to_array())
  }
  Bytes::from_array(out)
}

///|
fn pm_track_to_wav(
  data : Bytes,
  track : @format_shared.RawAudioTrack,
) -> Bytes raise {
  let payload = pm_track_payload(data, track)
  match track.codec {
    "pcm_f32le" =>
      acw_float_wav_from_bits(
        payload,
        false,
        track.sample_rate,
        track.channels,
      )
    "pcm_f32be" =>
      acw_float_wav_from_bits(payload, true, track.sample_rate, track.channels)
    "pcm_f64le" | "pcm_f64be" =>
      fail("restricted: 64-bit float PCM is not supported")
    _ => {
      let (samples, bits) = acw_decode_int_samples(payload, track.codec)
      acw_wav_from_samples(samples, bits, track.sample_rate, track.channels)
    }
  }
}

///|
fn pm_rescale(
  samples : Array[Int32],
  src_bits : Int32,
  dst_bits : Int32,
) -> Array[Int32] {
  if dst_bits > src_bits {
    samples.map(s => s << (dst_bits - src_bits))
  } else if dst_bits < src_bits {
    samples.map(s => s >> (src_bits - dst_bits))
  } else {
    samples
  }
}

///|
fn pm_pack_int(samples : Array[Int32], bits : Int32, little : Bool) -> Bytes {
  let bytes = bits / 8
  let out : Array[Byte] = []
  for s in samples {
    let v = s.reinterpret_as_uint()
    if little {
      for i in 0..<bytes {
        out.push(((v >> (8 * i)) & 0xFFU).to_byte())
      }
    } else {
      for i in 0..<bytes {
        out.push(((v >> (8 * (bytes - 1 - i))) & 0xFFU).to_byte())
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn pm_encode_payload(
  data : Bytes,
  codec : String,
) -> (Bytes, Int32, Int32) raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  let payload = match codec {
    "pcm_s8" => pm_pack_int(pm_rescale(samples, bits, 8), 8, true)
    "pcm_s16le" => pm_pack_int(pm_rescale(samples, bits, 16), 16, true)
    "pcm_s16be" => pm_pack_int(pm_rescale(samples, bits, 16), 16, false)
    "pcm_s24le" => pm_pack_int(pm_rescale(samples, bits, 24), 24, true)
    "pcm_s24be" => pm_pack_int(pm_rescale(samples, bits, 24), 24, false)
    "pcm_s32le" => pm_pack_int(pm_rescale(samples, bits, 32), 32, true)
    "pcm_s32be" => pm_pack_int(pm_rescale(samples, bits, 32), 32, false)
    "pcm_alaw" => @audio_encode.pcm_alaw_encode(telem_to_s16(samples, bits))
    "pcm_mulaw" => @audio_encode.pcm_mulaw_encode(telem_to_s16(samples, bits))
    _ => fail("restricted: unsupported PCM container codec \{codec}")
  }
  (payload, channels, rate)
}

///|
/// Decode a Berkeley/IRCAM/CARL sound file to WAV. Supports signed 8/16/24/32
/// bit PCM, G.711 A-law/mu-law and 32-bit float in either byte order; 64-bit
/// float is rejected.
pub fn ircam_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.ircam_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode a native SoX (`.sox`) file to 32-bit WAV.
pub fn sox_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.sox_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode a NIST SPHERE file to WAV (signed 8/16/24/32-bit PCM or
/// A-law/mu-law, either byte order).
pub fn sphere_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.sphere_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode an Audio Visual Research (AVR) file to WAV (unsigned/signed 8-bit
/// or big-endian 16-bit PCM).
pub fn avr_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.avr_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Decode a Psion 3 WVE file to 16-bit WAV (mono 8 kHz G.711 A-law).
pub fn wve_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.wve_open(data))
  pm_track_to_wav(data, track)
}

///|
/// Encode an integer PCM WAV as a Berkeley/IRCAM file. `codec` selects the
/// stored PCM format: pcm_s8, pcm_s16le, pcm_s24le, pcm_s32le, pcm_alaw or
/// pcm_mulaw. Samples are rescaled to the target depth.
pub fn wav_to_ircam(data : Bytes, codec : String) -> Bytes raise {
  let (payload, channels, rate) = pm_encode_payload(data, codec)
  require(
    @format_encode.ircam_write_pcm(payload[:], rate, channels, codec=codec),
  )
}

///|
/// Encode an integer PCM WAV as a native SoX file with signed 32-bit samples
/// (little-endian by default, big-endian when `big_endian` is true).
pub fn wav_to_sox(data : Bytes, big_endian : Bool) -> Bytes raise {
  let codec = if big_endian { "pcm_s32be" } else { "pcm_s32le" }
  let (payload, channels, rate) = pm_encode_payload(data, codec)
  require(
    @format_encode.sox_write_pcm(
      payload[:],
      rate,
      channels,
      big_endian=big_endian,
    ),
  )
}

///|
/// Encode an integer PCM WAV as a NIST SPHERE file. `codec` selects the
/// stored format: pcm_s8, pcm_s16le/be, pcm_s24le/be, pcm_s32le/be,
/// pcm_alaw or pcm_mulaw.
pub fn wav_to_sphere(data : Bytes, codec : String) -> Bytes raise {
  let (payload, channels, rate) = pm_encode_payload(data, codec)
  require(
    @format_encode.sphere_write_pcm(payload[:], rate, channels, codec=codec),
  )
}

///|
/// Encode a mono 8000 Hz integer PCM WAV as a Psion 3 WVE file (G.711 A-law).
pub fn wav_to_wve(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: WVE requires a mono 8000 Hz WAV")
  }
  let payload = @audio_encode.pcm_alaw_encode(telem_to_s16(samples, bits))
  @format_encode.wve_wrap_alaw(payload)
}
///|
/// Decode a Yamaha SMAF (MMF) audio track (Yamaha ADPCM in `Awa` chunks)
/// to signed 16-bit WAV.
pub fn mmf_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.mmf_open(data))
  guard track.codec == "adpcm_yamaha" else {
    fail("restricted: unsupported MMF audio codec \{track.codec}")
  }
  guard track.channels >= 1 && track.channels <= 2 else {
    fail("restricted: MMF supports one or two channels")
  }
  let decoder = require(
    @audio_decode.adpcm_decoder_new("adpcm_yamaha", track.channels),
  )
  let samples : Array[Int32] = []
  for frame in track.frames {
    let block = acw_slice(data, frame.pos, frame.size)
    if block.length() > 0 {
      let decoded = require(decoder.decode_block(block))
      samples.append(decoded.samples)
    }
  }
  guard !samples.is_empty() else { fail("restricted: MMF has no audio samples") }
  let want = (track.total_samples * track.channels.to_int64()).to_int()
  let trimmed = if want > 0 && want < samples.length() {
    samples[:want].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, track.sample_rate, track.channels)
}