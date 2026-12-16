///|
/// Whether an output format keeps float samples, in which case a layout
/// change is not normalized to unity gain. Everything else, WAV included,
/// is integer PCM.
fn decode_audio_integer_output(format : String) -> Bool {
  let floating = [
    "mp3", "mp2", "loas", "adts", "ts_aac", "ts_latm", "caf_aac", "mp4_aac",
    "mkv_aac", "flv_aac", "caf_mp2", "caf_mp3", "caf_opus", "ogg_opus",
    "webm_opus", "mkv_opus", "ogg_vorbis", "wma", "wma1", "ac3", "ts_ac3",
    "eac3", "ts_eac3",
    "caf_ac3", "caf_f32le", "caf_f32be", "caf_f64le", "caf_f64be", "w64_f64",
  ]
  !floating.contains(format)
}

///|
/// `decode-audio` - the third JSON CLI command (proposal deliverable ②):
///
///   moon run cmd/decode-audio -- <media-file> [--output out.wav]
///                               [--format FORMAT]
///                               [--rate 8000..192000] [--g722-bits 6..8] [--g726-bits 2..5]
///
/// Decodes the first audio stream all the way to float PCM through the
/// unified playback API (every container/codec combination the audio line
/// supports), prints a JSON summary on stdout (codec, rates, decoded
/// lengths and durations). With `--output` it can also encode audio files.
fn main raise {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "usage: decode-audio <media-file> [--output FILE] [--format FORMAT] [--rate N] [--seek SECONDS]",
    )
    println("  decodes the first audio stream, prints a JSON summary,")
    println("  optionally writing 16-bit PCM WAV to --output")
    println("  --fade-in SECONDS[:CURVE] and --fade-out SECONDS[:CURVE] fade the result")
    println("  --crossfade FILE SECONDS[:OUT_CURVE[:IN_CURVE]] joins two audio files")
    println("  --crossfade-no-overlap fades both tracks without overlapping them")
    println("  --mix FILE adds a track to the mix, and can be repeated")
    println("  --mix FILE also supplies the extra inputs of amerge and join in --af")
    println("  --amix OPTIONS sets duration, weights, normalize and dropout_transition")
    println("  --sidechain FILE supplies the detector for sidechaincompress and sidechaingate, the desired signal for anlms and anlmf, an extra input for acrossfade, and an HRIR stream for headphone in --af; repeatable for headphone or acrossfade")
    println("  --silencedetect SECONDS[:NOISE] reports silence in the JSON summary")
    println("  --silencedetect-mono reports separate intervals for each channel")
    println("  --loudness reports integrated loudness, range, threshold and true peak")
    println(
      "  --af FILTERS applies comma-separated atrim, adelay, apad, volume, asetrate,",
    )
    println(
      "             atempo, aformat, aresample, areverse and finite aloop filters",
    )
    println("             also supports afade, aecho, highpass and lowpass")
    println("             plus equalizer, bandpass, bandreject, allpass, bass, treble, lowshelf and highshelf")
    println(
      "             plus acompressor, agate, alimiter, extrastereo, stereowiden, stereotools",
    )
    println("             and crossfeed, deesser, lowshelf, highshelf, speechnorm, dynaudnorm,")
    println("             anull, acopy and asetnsamples")
    println("             and silenceremove, pan, dcshift, asoftclip, tremolo and vibrato")
    println("             plus chorus, flanger, aphaser, haas, compand, amerge, join and channelmap")
    println(
      "  --format adpcm_ima_wav, adpcm_ms or adpcm_yamaha writes mono/stereo ADPCM WAV",
    )
    println("  --format w64_ima_wav, w64_ms or w64_yamaha writes ADPCM Wave64")
    println("  --format dfpwm exports mono 48 kHz DFPWM to --output")
    println(
      "  --format wav_dfpwm or w64_dfpwm writes mono DFPWM in WAV or Wave64",
    )
    println("  --format g722 exports mono 16 kHz G.722 to --output")
    println("  --format g726 or g726le exports mono 8 kHz audio to --output")
    println("  --format wav_g722 or wav_g726 writes mono G.722 or G.726 in WAV")
    println(
      "  --format au_g722 or au_g726le writes mono G.722 or G.726LE in Sun AU",
    )
    println(
      "  --format aifc_g722 or aifc_g726le writes mono G.722 or 5-bit G.726LE in AIFF-C",
    )
    println(
      "  --format aptx or aptxhd exports stereo audio, defaulting to 48 kHz",
    )
    println("  --format roq exports mono or stereo RoQ at 22.05 kHz")
    println("  --format kvag or apm writes mono/stereo game audio")
    println("  --format argo_asf writes mono/stereo Argonaut ASF")
    println("  --format sbc writes mono or stereo SBC at 16/32/44.1/48 kHz")
    println("  --format msbc writes mono 16 kHz mSBC")
    println("  --format flv_nellymoser writes mono Nellymoser in FLV")
    println("  --format wsaud writes mono/stereo Westwood AUD")
    println("  --format aifc_ima4 writes mono/stereo Apple IMA4 in AIFF-C")
    println("  --format aifc_gsm writes mono GSM in AIFF-C")
    println("  --format mov_gsm writes mono GSM in QuickTime MOV")
    println("  --format aifc_adp4 writes mono/stereo Westwood IMA in AIFF-C")
    println("  --format aifc_alaw or aifc_mulaw writes G.711 in AIFF-C")
    println("  --format smjpeg_pcm writes an audio-only Loki SMJPEG file")
    println("  --format sox or sox_be writes native 32-bit PCM SoX")
    println("  --format mmf writes mono or stereo Yamaha ADPCM in SMAF")
    println("  --format daud writes six-channel 96 kHz D-Cinema audio")
    println("  --format ast writes Nintendo AST with signed 16-bit planar PCM")
    println("  --format rso writes mono unsigned 8-bit Mindstorms audio")
    println("  --format wve writes mono 8 kHz Psion 3 A-law audio")
    println("  --format loas writes mono or stereo AAC-LC in LOAS/LATM")
    println("  --format 8svx or 16sv writes Amiga planar PCM")
    println("  --format avr, avr_s8, avr_u8 or avr_u16 writes AVR PCM")
    println(
      "  --format maud, maud_u8, maud_alaw or maud_mulaw writes Amiga MAUD",
    )
    println("  --format ts_s302m writes 48 kHz SMPTE 302M in MPEG-TS")
    println("  --format ts_bluray_lpcm writes Blu-ray LPCM in HDMV MPEG-TS")
    println("  --format ts_opus writes mono or stereo Opus in MPEG-TS")
    println(
      "  --format ts_aac|ts_latm writes AAC-LC in MPEG-TS with ADTS or LATM",
    )
    println("  --format adts writes a raw AAC-LC ADTS stream")
    println("  --format mp3 or mp2 writes a Layer III or Layer II audio file")
    println(
      "  --format wma or wma1 writes Windows Media Audio v2 or v1 at 128 kbit/s or --wma-bitrate N",
    )
    println(
      "  --bluray-bits 16|24 sets Blu-ray LPCM output depth (default: 24)",
    )
    println(
      "  --s302m-bits 16|20|24 sets SMPTE 302M output depth (default: 24)",
    )
    println(
      "  --format sphere writes NIST SPHERE with --sphere-codec NAME (default: pcm_s16le)",
    )
    println("  --format voc, voc_u8, voc_alaw or voc_mulaw writes Creative VOC")
    println(
      "  --format ircam writes IRCAM with --ircam-codec NAME (default: pcm_s16le)",
    )
    println("  --format caf_ima4 writes mono/stereo Apple IMA4 in CAF")
    println(
      "  --format caf_ima_wav or caf_ms writes WAV IMA or Microsoft ADPCM in CAF",
    )
    println(
      "  --format caf_f32le, caf_f32be, caf_f64le or caf_f64be writes float CAF",
    )
    println("  --format caf_alaw or caf_mulaw writes G.711 in CAF")
    println("  --format caf_ac3 writes AC-3 in CAF")
    println("  --format ac3|ts_ac3 writes raw AC-3 or AC-3 in MPEG-TS")
    println("  --format eac3|ts_eac3 writes raw E-AC-3 or E-AC-3 in MPEG-TS")
    println("  --format caf_aac writes mono or stereo AAC-LC in CAF")
    println("  --format mp4_aac writes mono or stereo AAC-LC in MP4")
    println("  --format mkv_aac writes mono or stereo AAC-LC in Matroska")
    println("  --format caf_gsm or caf_gsm_ms writes mono GSM or WAV49 in CAF")
    println("  --format gsm, wav_gsm_ms or w64_gsm_ms writes mono GSM or WAV49")
    println(
      "  --format caf_mp2 or caf_mp3 writes mono or stereo MPEG audio in CAF",
    )
    println("  --format caf_opus writes mono or stereo Opus in CAF")
    println("  --format ogg_opus writes mono or stereo Ogg Opus")
    println(
      "  --format webm_opus|mkv_opus writes mono or stereo Opus in WebM or Matroska",
    )
    println("  --format ogg_vorbis writes stereo Ogg Vorbis")
    println(
      "  --format caf_flac writes FLAC in CAF with --caf-flac-bits 16, 24 or 32 (default: 24)",
    )
    println(
      "  --format ogg_flac writes Ogg FLAC with --flac-bits 16, 24 or 32 (default: 24)",
    )
    println(
      "  --format wav_flac or w64_flac writes FLAC in WAV or Wave64 with --flac-bits",
    )
    println("  --format mp4_flac writes FLAC in MP4 with --flac-bits")
    println(
      "  --format mp4_alac, caf_alac or mkv_alac writes mono or stereo ALAC with --alac-bits 16, 24 or 32 (default: 24)",
    )
    println("  --format mkv_flac writes FLAC in Matroska with --flac-bits")
    println(
      "  --format w64_f64, w64_alaw or w64_mulaw writes float64 or G.711 Wave64",
    )
    println("  --format adx writes mono/stereo unencrypted CRI ADX")
    println("  --format qoa writes Quite OK Audio")
    println("  --format flv_adpcm writes mono/stereo Flash ADPCM in FLV")
    println("  --format flv_aac writes mono or stereo AAC-LC in FLV")
    println("  --format flv_flac writes FLAC in Enhanced FLV with --flac-bits")
    println(
      "  --format tta exports TTA with --tta-bits 8, 16 or 24 (default: 24)",
    )
    println("  --tta-crc verifies CRCs in native TTA input")
    println(
      "  --format alp exports ALP .tun (22.05 kHz) or .pcm (up to 44.1 kHz)",
    )
    println("  --aptx-rate N supplies the sample rate of a raw aptX input")
    println(
      "  --g722-bits 6..8 sets the width for byte-aligned raw G.722 input (default: 8)",
    )
    println(
      "  --g726-bits 2..5 sets the code width for raw G.726 input and output (default: 4)",
    )
    return
  }
  let mut path = ""
  let mut output = ""
  let mut format = "wav"
  let mut rate : Int32 = 0
  let mut g722_bits = 8
  let mut g726_bits = 4
  let mut aptx_rate = 48000
  let mut tta_bits = 24
  let mut wma_bitrate = 128000
  let mut flac_bits = 24
  let mut alac_bits = 24
  let mut ircam_codec = "pcm_s16le"
  let mut sphere_codec = "pcm_s16le"
  let mut s302m_bits = 24
  let mut bluray_bits = 24
  let mut tta_verify_crc = false
  let mut seek : Double? = None
  let mut fade_in : (Double, @avfilter.FadeCurve)? = None
  let mut fade_out : (Double, @avfilter.FadeCurve)? = None
  let mut crossfade : (String, (Double, @avfilter.FadeCurve, @avfilter.FadeCurve))? = None
  let mut overlap = true
  let overlays : Array[String] = []
  let mut mix_options = None
  let sidechain_paths : Array[String] = []
  let mut silence : (Double, Double)? = None
  let mut silence_mono = false
  let mut loudness = false
  let mut edits : Array[PcmEdit] = []
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--af" {
      if i + 1 >= args.length() {
        fail("decode-audio: --af requires a filter chain")
      }
      edits = decode_audio_parse_edits(args[i + 1])
      i += 2
    } else if a == "--fade-in" || a == "--fade-out" {
      if i + 1 >= args.length() {
        fail("decode-audio: \{a} requires SECONDS[:CURVE]")
      }
      let fade = Some(decode_audio_parse_fade(args[i + 1]))
      if a == "--fade-in" {
        fade_in = fade
      } else {
        fade_out = fade
      }
      i += 2
    } else if a == "--crossfade" {
      if i + 2 >= args.length() {
        fail("decode-audio: --crossfade requires FILE SECONDS[:OUT_CURVE[:IN_CURVE]]")
      }
      crossfade = Some((args[i + 1], decode_audio_parse_crossfade(args[i + 2])))
      i += 3
    } else if a == "--mix" || a == "--amix" {
      guard i + 1 < args.length() else {
        fail("decode-audio: \{a} requires a value")
      }
      if a == "--mix" {
        overlays.push(args[i + 1])
      } else {
        mix_options = Some(decode_audio_parse_mix(args[i + 1]))
      }
      i += 2
    } else if a == "--sidechain" {
      guard i + 1 < args.length() else {
        fail("decode-audio: --sidechain requires a file")
      }
      sidechain_paths.push(args[i + 1])
      i += 2
    } else if a == "--silencedetect" {
      if i + 1 >= args.length() {
        fail("decode-audio: --silencedetect requires SECONDS[:NOISE]")
      }
      silence = Some(decode_audio_parse_silence(args[i + 1]))
      i += 2
    } else if a == "--silencedetect-mono" {
      silence_mono = true
      i += 1
    } else if a == "--loudness" {
      loudness = true
      i += 1
    } else if a == "--crossfade-no-overlap" {
      overlap = false
      i += 1
    } else if a == "--seek" {
      if i + 1 >= args.length() {
        fail("decode-audio: --seek requires a value")
      }
      seek = Some(@string.parse_double(args[i + 1]) catch {
        _ => fail("decode-audio: --seek expects seconds, got \{args[i + 1]}")
      })
      i = i + 2
    } else if a == "--output" && i + 1 < args.length() {
      output = args[i + 1]
      i = i + 2
    } else if a == "--output" {
      fail("decode-audio: --output requires a value")
    } else if a == "--format" {
      if i + 1 >= args.length() {
        fail("decode-audio: --format requires a value")
      }
      format = args[i + 1]
      i = i + 2
    } else if a == "--rate" && i + 1 < args.length() {
      rate = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --rate expects a number")
      }
      i = i + 2
    } else if a == "--rate" {
      fail("decode-audio: --rate requires a value")
    } else if a == "--tta-crc" {
      tta_verify_crc = true
      i = i + 1
    } else if a == "--ircam-codec" {
      if i + 1 >= args.length() {
        fail("decode-audio: --ircam-codec requires a value")
      }
      ircam_codec = args[i + 1]
      i = i + 2
    } else if a == "--sphere-codec" {
      if i + 1 >= args.length() {
        fail("decode-audio: --sphere-codec requires a value")
      }
      sphere_codec = args[i + 1]
      i = i + 2
    } else if a == "--s302m-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: --s302m-bits requires a value")
      }
      s302m_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --s302m-bits expects a number")
      }
      i = i + 2
    } else if a == "--bluray-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: --bluray-bits requires a value")
      }
      bluray_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --bluray-bits expects a number")
      }
      i = i + 2
    } else if a == "--caf-flac-bits" || a == "--flac-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: \{a} requires a value")
      }
      flac_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: \{a} expects a number")
      }
      i = i + 2
    } else if a == "--wma-bitrate" {
      if i + 1 >= args.length() {
        fail("decode-audio: --wma-bitrate requires a value")
      }
      wma_bitrate = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --wma-bitrate expects a number")
      }
      i = i + 2
    } else if a == "--alac-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: --alac-bits requires a value")
      }
      alac_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --alac-bits expects a number")
      }
      i = i + 2
    } else if a == "--tta-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: --tta-bits requires a value")
      }
      tta_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --tta-bits expects a number")
      }
      i = i + 2
    } else if a == "--aptx-rate" {
      if i + 1 >= args.length() {
        fail("decode-audio: --aptx-rate requires a value")
      }
      aptx_rate = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --aptx-rate expects a number")
      }
      i = i + 2
    } else if a == "--g722-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: --g722-bits requires a value")
      }
      g722_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --g722-bits expects a number")
      }
      i = i + 2
    } else if a == "--g726-bits" {
      if i + 1 >= args.length() {
        fail("decode-audio: --g726-bits requires a value")
      }
      g726_bits = @string.parse_int(args[i + 1]) catch {
        _ => fail("decode-audio: --g726-bits expects a number")
      }
      i = i + 2
    } else if path == "" {
      path = a
      i = i + 1
    } else {
      fail("decode-audio: unexpected extra argument \{a}")
    }
  }
  if path == "" {
    fail("decode-audio: no input file")
  }
  if !overlap && crossfade is None {
    fail("decode-audio: --crossfade-no-overlap requires --crossfade")
  }
  if silence_mono && silence is None {
    fail("decode-audio: --silencedetect-mono requires --silencedetect")
  }
  if output == "" &&
    edits.any(edit => edit is ChannelSplit(_, _, _) || edit is ACrossover(_)) {
    fail(
      "decode-audio: channelsplit and acrossover write one file per output; they require --output",
    )
  }
  if (fade_in is Some(_) || fade_out is Some(_)) &&
    edits.any(edit => edit is ACrossover(_)) {
    fail(
      "decode-audio: acrossover writes its bands before the fades; drop --fade-in and --fade-out",
    )
  }
  let uses_headphone = edits.any(edit => edit is Headphone(_))
  let uses_single_sidechain = edits.any(edit =>
    edit is SidechainDynamics(_, _) ||
    edit is ANLMS(..) ||
    edit is AAP(..) ||
    edit is ARLS(..) ||
    edit is AMultiply ||
    edit is AXCorrelate(..) ||
    edit is AFir(..) ||
    edit is Sdr(_))
  let mut acrossfade_inputs : Int? = None
  let mut acrossfade_count = 0
  for edit in edits {
    if edit is AcrossFade(inputs~, ..) {
      acrossfade_count += 1
      acrossfade_inputs = Some(inputs)
    }
  }
  if acrossfade_count > 1 {
    fail("decode-audio: at most one acrossfade may appear in --af")
  }
  let uses_acrossfade = acrossfade_count > 0
  let acrossfade_sidechains = match acrossfade_inputs {
    Some(inputs) => inputs - 1
    None => 0
  }
  if uses_headphone && uses_single_sidechain {
    fail("decode-audio: headphone cannot share --sidechain with another two-input filter")
  }
  if uses_acrossfade && (uses_headphone || uses_single_sidechain) {
    fail("decode-audio: acrossfade cannot share --sidechain with another two-input filter")
  }
  let uses_sidechain = uses_single_sidechain || uses_headphone ||
    (uses_acrossfade && acrossfade_sidechains > 0)
  if uses_sidechain && sidechain_paths.is_empty() {
    if uses_headphone {
      fail("decode-audio: headphone requires --sidechain FILE for each HRIR stream")
    } else if uses_acrossfade {
      fail("decode-audio: acrossfade requires --sidechain FILE for each extra input")
    } else {
      fail("decode-audio: sidechaincompress and sidechaingate require --sidechain FILE")
    }
  }
  if !uses_sidechain && !sidechain_paths.is_empty() {
    fail("decode-audio: --sidechain requires a two-input filter in --af")
  }
  if uses_acrossfade && sidechain_paths.length() != acrossfade_sidechains {
    fail("decode-audio: acrossfade inputs must match the main file and --sidechain files")
  }
  if sidechain_paths.length() > 1 && !(uses_headphone || uses_acrossfade) {
    fail("decode-audio: --sidechain may be repeated only for headphone or acrossfade")
  }
  let (mix_inputs, mix) = mix_options.unwrap_or((None, @avfilter.AudioMixOptions::new()))
  if mix_inputs is Some(count) && count != overlays.length() + 1 {
    fail("decode-audio: amix inputs must match the main file and --mix files")
  }
  // amerge and join take the main file and the --mix files as their inputs.
  let merge_edit = edits.get(0).bind(edit =>
    if edit is Merge(_, _) || edit is Join(_, _, _) {
      Some(edit)
    } else {
      None
    })
  if merge_edit is Some(_) && mix_options is Some(_) {
    fail("decode-audio: --amix cannot be combined with amerge or join in --af")
  }
  if merge_edit is None &&
    edits.any(edit => edit is Merge(_, _) || edit is Join(_, _, _)) {
    fail("decode-audio: amerge and join must be the first filter in --af")
  }
  let alp_pcm = format == "alp" && output.to_lower().has_suffix(".pcm")
  let raw_rate = match format {
    "wav" => 0
    "tta"
    | "adpcm_ima_wav"
    | "adpcm_ms"
    | "adpcm_yamaha"
    | "kvag"
    | "wsaud"
    | "aifc_ima4"
    | "aifc_gsm"
    | "mov_gsm"
    | "aifc_adp4"
    | "aifc_alaw"
    | "aifc_mulaw"
    | "smjpeg_pcm"
    | "sox"
    | "sox_be"
    | "mmf"
    | "voc"
    | "ast"
    | "rso"
    | "sphere"
    | "loas"
    | "adts"
    | "mp3"
    | "mp2"
    | "wma"
    | "wma1"
    | "8svx"
    | "16sv"
    | "avr"
    | "avr_s8"
    | "avr_u8"
    | "avr_u16"
    | "maud"
    | "maud_u8"
    | "maud_alaw"
    | "maud_mulaw"
    | "ts_bluray_lpcm"
    | "ts_opus"
    | "ts_aac"
    | "ts_latm"
    | "voc_u8"
    | "voc_alaw"
    | "voc_mulaw"
    | "ircam"
    | "caf_ima4"
    | "caf_ima_wav"
    | "caf_ac3"
    | "ac3"
    | "ts_ac3"
    | "eac3"
    | "ts_eac3"
    | "caf_aac"
    | "mp4_aac"
    | "mkv_aac"
    | "caf_mp2"
    | "caf_mp3"
    | "caf_gsm"
    | "caf_gsm_ms"
    | "gsm"
    | "wav_gsm_ms"
    | "w64_gsm_ms"
    | "caf_flac"
    | "ogg_flac"
    | "mp4_flac"
    | "mp4_alac"
    | "caf_alac"
    | "mkv_alac"
    | "mkv_flac"
    | "wav_flac"
    | "w64_flac"
    | "caf_opus"
    | "ogg_opus"
    | "webm_opus"
    | "mkv_opus"
    | "ogg_vorbis"
    | "caf_ms"
    | "caf_f32le"
    | "caf_f32be"
    | "caf_f64le"
    | "caf_f64be"
    | "caf_alaw"
    | "caf_mulaw"
    | "adx"
    | "wav_dfpwm"
    | "w64_dfpwm"
    | "w64_ima_wav"
    | "w64_ms"
    | "w64_yamaha"
    | "w64_f64"
    | "w64_alaw"
    | "w64_mulaw"
    | "qoa"
    | "flv_adpcm"
    | "flv_aac"
    | "flv_flac"
    | "apm"
    | "argo_asf"
    | "sbc"
    | "flv_nellymoser" => {
      guard output != "" else {
        fail("decode-audio: \{format} requires --output")
      }
      0
    }
    "dfpwm" => 48000
    "g722" | "wav_g722" | "au_g722" | "aifc_g722" => 16000
    "g726" | "g726le" | "wav_g726" | "au_g726le" | "aifc_g726le" => 8000
    "aptx" | "aptxhd" => if rate == 0 { 48000 } else { rate }
    "roq" => 22050
    "daud" => 96000
    "wve" => 8000
    "msbc" => 16000
    "ts_s302m" => 48000
    "alp" => {
      guard output != "" else { fail("decode-audio: alp requires --output") }
      if alp_pcm {
        0
      } else {
        22050
      }
    }
    _ => fail("decode-audio: unsupported output format \{format}")
  }
  if raw_rate != 0 {
    if output == "" || (rate != 0 && rate != raw_rate) {
      fail(
        "decode-audio: \{format} requires --output and a \{raw_rate} Hz rate",
      )
    }
    rate = raw_rate
  }
  let decoded = decode_audio_input(
    path,
    g726_bits~,
    g722_bits~,
    aptx_rate~,
    tta_verify_crc~,
    seek~,
  )
  let audio = if rate != 0 {
    decoded.resample_to(rate) catch {
      e => fail("decode-audio: \{e.message()}")
    }
  } else {
    decoded
  }
  let joined = if crossfade is Some((next, transition)) {
    let second = decode_audio_input(next, g726_bits~, g722_bits~, aptx_rate~, tta_verify_crc~, seek=None)
    decode_audio_join(audio, second, transition, overlap)
  } else {
    audio
  }
  let has_mix = !overlays.is_empty() ||
    mix_options is Some(_) ||
    merge_edit is Some(_)
  let audio = if has_mix {
    let tracks = []
    for overlay in overlays {
      tracks.push(decode_audio_input(overlay, g726_bits~, g722_bits~, aptx_rate~, tta_verify_crc~, seek=None))
    }
    match merge_edit {
      Some(edit) => {
        let (count, name) = match edit {
          Merge(count, _) => (count, "amerge")
          Join(count, _, _) => (count, "join")
          _ => (0, "")
        }
        if count != tracks.length() + 1 {
          fail(
            "decode-audio: \{name} inputs must match the main file and --mix files",
          )
        }
        decode_audio_merge_tracks(joined, tracks, edit)
      }
      None => decode_audio_mix_tracks(joined, tracks, mix)
    }
  } else {
    joined
  }
  let sidechains : Array[@avf.DecodedAudio] = []
  for sidechain_path in sidechain_paths {
    sidechains.push(
      decode_audio_input(
        sidechain_path,
        g726_bits~,
        g722_bits~,
        aptx_rate~,
        tta_verify_crc~,
        seek=None,
      ),
    )
  }
  // A chain ending in `acrossover` leaves one plane set per band here.
  let bands = []
  let edited = decode_audio_apply_edits(
    audio,
    edits,
    integer_output=decode_audio_integer_output(format),
    source_domain=if has_mix && merge_edit is None { Some(Floating) } else { None },
    sidechains~,
    bands~,
    crossover_wav_s16=format == "wav",
  )
  pcm_stat_flush()
  let audio = decode_audio_apply_fades(edited, fade_in, fade_out)
  let summary = decode_audio_silence_summary(audio, silence, silence_mono)
  let summary = if loudness {
    decode_audio_loudness_summary(summary, audio)
  } else {
    summary
  }
  // The reference's graph gives a stream without a declared layout the
  // default layout of its channel count, and the WAV header shows it.
  let output_audio = if audio.channel_mask() == 0U {
    audio.with_channel_mask(
      channel_mask=@avfilter.av_channel_layout_default(audio.channels),
    )
  } else {
    audio
  }
  for (path, audio) in decode_audio_output_files(output_audio, edits, output, bands~) {
    let bytes = try {
      match format {
        "dfpwm" => audio.to_dfpwm()
        "wav_dfpwm" | "w64_dfpwm" =>
          audio.to_wav_dfpwm(wave64=format == "w64_dfpwm")
        "w64_f64" => audio.to_w64_samples("pcm_f64le")
        "w64_alaw" => audio.to_w64_samples("pcm_alaw")
        "w64_mulaw" => audio.to_w64_samples("pcm_mulaw")
        "w64_ima_wav" | "w64_ms" | "w64_yamaha" =>
          audio.to_wav_adpcm("adpcm_" + format[4:].to_owned(), wave64=true)
        "g722" => audio.to_g722()
        "wav_g722" => audio.to_wav_g722()
        "wav_g726" => audio.to_wav_g726(g726_bits)
        "au_g722" => audio.to_au_g722()
        "au_g726le" => audio.to_au_g726le(g726_bits)
        "aifc_g722" => audio.to_aifc_g722()
        "aifc_g726le" => audio.to_aifc_g726le()
        "aptx" | "aptxhd" => audio.to_aptx(hd=format == "aptxhd")
        "roq" => audio.to_roq()
        "tta" => audio.to_tta(bits=tta_bits)
        "alp" => audio.to_alp(pcm=alp_pcm)
        "kvag" | "apm" => audio.to_ima_game(apm=format == "apm")
        "argo_asf" => audio.to_argo_asf()
        "sbc" => audio.to_sbc()
        "msbc" => audio.to_sbc(msbc=true)
        "flv_nellymoser" => audio.to_flv_nellymoser()
        "wsaud" => audio.to_wsaud()
        "aifc_ima4" => audio.to_aifc_ima4()
        "aifc_gsm" => audio.to_aifc_gsm()
        "mov_gsm" => audio.to_mov_gsm()
        "aifc_adp4" => audio.to_aifc_adp4()
        "aifc_alaw" | "aifc_mulaw" =>
          audio.to_aifc_g711(mulaw=format == "aifc_mulaw")
        "smjpeg_pcm" => audio.to_smjpeg_pcm()
        "sox" | "sox_be" => audio.to_sox(big_endian=format == "sox_be")
        "mmf" => audio.to_mmf()
        "daud" => audio.to_daud()
        "ast" => audio.to_ast()
        "rso" => audio.to_rso()
        "wve" => audio.to_wve()
        "sphere" => audio.to_sphere(codec=sphere_codec)
        "loas" => audio.to_loas()
        "adts" => audio.to_adts()
        "mp3" => audio.to_mp3()
        "mp2" => audio.to_mp2()
        "wma" => audio.to_wma(bit_rate=wma_bitrate)
        "wma1" => audio.to_wma(version=1, bit_rate=wma_bitrate)
        "8svx" => audio.to_svx()
        "16sv" => audio.to_svx(bits=16)
        "avr" => audio.to_avr()
        "avr_s8" => audio.to_avr(bits=8)
        "avr_u8" => audio.to_avr(bits=8, signed=false)
        "avr_u16" => audio.to_avr(signed=false)
        "maud" => audio.to_maud()
        "maud_u8" => audio.to_maud(codec="pcm_u8")
        "maud_alaw" => audio.to_maud(codec="pcm_alaw")
        "maud_mulaw" => audio.to_maud(codec="pcm_mulaw")
        "ts_s302m" => audio.to_ts_s302m(bits=s302m_bits)
        "ts_bluray_lpcm" => audio.to_ts_bluray_lpcm(bits=bluray_bits)
        "ts_opus" => audio.to_ts_opus()
        "ts_aac" => audio.to_ts_aac()
        "ts_latm" => audio.to_ts_aac(latm=true)
        "voc" => audio.to_voc()
        "voc_u8" => audio.to_voc(codec="pcm_u8")
        "voc_alaw" => audio.to_voc(codec="pcm_alaw")
        "voc_mulaw" => audio.to_voc(codec="pcm_mulaw")
        "ircam" => audio.to_ircam(codec=ircam_codec)
        "caf_ima4" => audio.to_caf_ima4()
        "caf_ima_wav" => audio.to_caf_wav_adpcm("adpcm_ima_wav")
        "caf_ac3" => audio.to_caf_ac3()
        "ac3" => audio.to_ac3()
        "ts_ac3" => audio.to_ts_ac3()
        "eac3" => audio.to_eac3()
        "ts_eac3" => audio.to_ts_eac3()
        "caf_aac" => audio.to_caf_aac()
        "mp4_aac" => audio.to_mp4_aac()
        "mkv_aac" => audio.to_mkv_aac()
        "caf_mp2" => audio.to_caf_mp2()
        "caf_mp3" => audio.to_caf_mp3()
        "caf_gsm" | "caf_gsm_ms" =>
          audio.to_caf_gsm(wav49=format == "caf_gsm_ms")
        "gsm" => audio.to_gsm()
        "wav_gsm_ms" | "w64_gsm_ms" =>
          audio.to_wav_gsm_ms(wave64=format == "w64_gsm_ms")
        "caf_flac" => audio.to_caf_flac(bits=flac_bits)
        "ogg_flac" => audio.to_ogg_flac(bits=flac_bits)
        "mp4_flac" => audio.to_mp4_flac(bits=flac_bits)
        "mp4_alac" => audio.to_mp4_alac(bits=alac_bits)
        "caf_alac" => audio.to_caf_alac(bits=alac_bits)
        "mkv_alac" => audio.to_mkv_alac(bits=alac_bits)
        "mkv_flac" => audio.to_mkv_flac(bits=flac_bits)
        "wav_flac" | "w64_flac" =>
          audio.to_wav_flac(bits=flac_bits, wave64=format == "w64_flac")
        "caf_opus" => audio.to_caf_opus()
        "ogg_opus" => audio.to_ogg_opus()
        "webm_opus" => audio.to_webm_opus()
        "mkv_opus" => audio.to_webm_opus(doctype="matroska")
        "ogg_vorbis" => audio.to_ogg_vorbis()
        "caf_ms" => audio.to_caf_wav_adpcm("adpcm_ms")
        "caf_f32le"
        | "caf_f32be"
        | "caf_f64le"
        | "caf_f64be"
        | "caf_alaw"
        | "caf_mulaw" => audio.to_caf_samples("pcm_" + format[4:].to_owned())
        "adx" => audio.to_adx()
        "qoa" => audio.to_qoa()
        "flv_adpcm" => audio.to_flv_adpcm()
        "flv_aac" => audio.to_flv_aac()
        "flv_flac" => audio.to_flv_flac(bits=flac_bits)
        "adpcm_ima_wav" | "adpcm_ms" | "adpcm_yamaha" =>
          audio.to_wav_adpcm(format)
        "g726" | "g726le" =>
          audio.to_g726(g726_bits, little_endian=format == "g726le")
        _ => audio.to_wav_s16()
      }
    } catch {
      e => fail("decode-audio: \{format} export: \{e.message()}")
    }
    @fs.write_bytes_to_file(path, bytes)
  }
  println(summary)
}

///|
/// The files `--output` stands for. A chain ending in `channelsplit` has
/// one mono output per requested channel; each goes to its own file,
/// the channel name inserted before the extension of `out.wav`. One
/// ending in `acrossover` has one output per band, named by number.
fn decode_audio_output_files(
  audio : @avf.DecodedAudio,
  edits : Array[PcmEdit],
  output : String,
  bands~ : Array[Array[Array[Array[Double]]]],
) -> Array[(String, @avf.DecodedAudio)] raise {
  if output == "" {
    return []
  }
  let last = edits.length() - 1
  if last >= 0 && edits[last] is ChannelSplit(_, _, channels) {
    let files = []
    let streams = audio.samples()
    // A lone FC is the mono layout, which the WAV muxer writes with a
    // plain header; the other channels keep their mask.
    for index in channels {
      files.push(
        (
          pcm_split_output_path(output, @avfilter.av_channel_name(index)),
          audio.with_pcm_layout(
            [streams[files.length()]],
            sample_rate=audio.sample_rate(),
            channel_mask=if index == 2 { 0U } else { 1U << index },
          ),
        ),
      )
    }
    return files
  }
  if last >= 0 && edits[last] is ACrossover(_) && bands.length() == 1 {
    let files = []
    for band in bands[0] {
      files.push(
        (
          pcm_split_output_path(output, files.length().to_string()),
          audio.with_pcm_layout(
            band,
            sample_rate=audio.sample_rate(),
            channel_mask=audio.channel_mask(),
          ),
        ),
      )
    }
    return files
  }
  [(output, audio)]
}

///|
/// `dir/out.wav` with the channel name before the extension:
/// `dir/out_FL.wav`. A dot in a directory name is not the extension.
fn pcm_split_output_path(output : String, name : String) -> String {
  let mut cut = output.length()
  for i in 0..<output.length() {
    if output[i] == '.' {
      cut = i
    } else if output[i] == '/' || output[i] == '\\' {
      cut = output.length()
    }
  }
  "\{output[:cut]}_\{name}\{output[cut:]}"
}
