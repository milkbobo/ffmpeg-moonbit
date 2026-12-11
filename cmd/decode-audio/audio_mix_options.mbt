///|
fn decode_audio_parse_mix(
  options : String,
) -> (Int32?, @avfilter.AudioMixOptions) raise {
  let mix = @avfilter.AudioMixOptions::new()
  let mut inputs = None
  for
    (key, value) in pcm_effect_options("amix", options, [
      "inputs", "duration", "dropout_transition", "weights", "normalize",
    ]) {
    match key {
      "inputs" => {
        let count = pcm_count(value)
        guard count >= 1L && count <= 32767L else {
          fail("decode-audio: amix inputs must be from 1 to 32767")
        }
        inputs = Some(count.to_int())
      }
      "duration" =>
        mix.duration = match value {
          "longest" | "0" => Longest
          "shortest" | "1" => Shortest
          "first" | "2" => First
          _ =>
            fail(
              "decode-audio: amix duration expects longest, shortest or first",
            )
        }
      "dropout_transition" =>
        mix.dropout_transition = pcm_filter_number(
          "amix", key, value, 0.0, 2147483647.0,
        )
      "weights" => {
        let weights = []
        for token in value.split(" ") {
          let token = token.trim()
          if !token.is_empty() {
            weights.push(
              @string.parse_double(token) catch {
                _ => fail("decode-audio: invalid amix weight \{token}")
              },
            )
          }
        }
        guard !weights.is_empty() else {
          fail("decode-audio: amix needs at least one weight")
        }
        mix.weights = weights
      }
      "normalize" =>
        mix.normalize = match value {
          "1" | "true" | "yes" | "on" => true
          "0" | "false" | "no" | "off" => false
          _ => fail("decode-audio: amix normalize expects a boolean")
        }
      _ => fail("decode-audio: unsupported amix option \{key}")
    }
  }
  (inputs, mix)
}

///|
fn decode_audio_mix_tracks(
  first : @avf.DecodedAudio,
  overlays : Array[@avf.DecodedAudio],
  options : @avfilter.AudioMixOptions,
) -> @avf.DecodedAudio raise {
  let layout = fn(audio : @avf.DecodedAudio) {
    let mask = audio.channel_mask()
    if mask != 0U {
      mask
    } else {
      @avfilter.av_channel_layout_default(audio.channels())
    }
  }
  let mask = layout(first)
  let inputs = [first.samples()]
  let errors = []
  if first.read_error() != "" {
    errors.push("input 1: " + first.read_error())
  }
  for i, track in overlays {
    let from = layout(track)
    let track = track.resample_to(first.sample_rate()) catch {
      error => fail("decode-audio: mix input \{i + 2}: \{error.message()}")
    }
    let samples = if from == mask && track.channels() == first.channels() {
      track.samples()
    } else {
      match
        @avfilter.audio_remap(
          track.samples(),
          in_mask=from,
          out_mask=mask,
          domain=Float,
        ) {
        Ok(samples) => samples
        Err(error) => fail("decode-audio: mix input \{i + 2}: \{error}")
      }
    }
    inputs.push(samples)
    if track.read_error() != "" {
      errors.push("input \{i + 2}: " + track.read_error())
    }
  }
  let samples = match options.apply(inputs, sample_rate=first.sample_rate()) {
    Ok(samples) => samples
    Err(error) => fail("decode-audio: \{error}")
  }
  first.with_pcm_samples(samples, read_error=errors.join("\n"))
}
