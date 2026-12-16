///|
// The sample format negotiation of `avfiltergraph.c`, for the linear graph
// that `ffmpeg -af` builds: the source, the parsed filters, `format_out`
// (the format of the encoder) and the sink. Where two neighbours share no
// format the reference inserts an `aresample` that accepts every format.
// The lists are shared objects as upstream: merging the list of a link
// changes it for every link that holds it.
#derive(Eq)
priv enum PcmSampleFormat {

  U8
  S16
  S32
  Flt
  Dbl
  U8P
  S16P
  S32P
  FltP
  DblP
  S64
  S64P
}

///|
fn PcmSampleFormat::bytes(self : PcmSampleFormat) -> Int {
  match self {
    U8 | U8P => 1
    S16 | S16P => 2
    S32 | S32P | Flt | FltP => 4
    Dbl | DblP | S64 | S64P => 8
  }
}

///|
fn PcmSampleFormat::planar(self : PcmSampleFormat) -> Bool {
  match self {
    U8P | S16P | S32P | FltP | DblP | S64P => true
    _ => false
  }
}

///|
fn PcmSampleFormat::packed(self : PcmSampleFormat) -> PcmSampleFormat {
  match self {
    U8P => U8
    S16P => S16
    S32P => S32
    FltP => Flt
    DblP => Dbl
    S64P => S64
    _ => self
  }
}

///|
fn PcmSampleFormat::planar_of(self : PcmSampleFormat) -> PcmSampleFormat {
  match self {
    U8 => U8P
    S16 => S16P
    S32 => S32P
    Flt => FltP
    Dbl => DblP
    S64 => S64P
    _ => self
  }
}

///|
/// What converting `src` into `dst` costs: `get_fmt_score` upstream.
fn pcm_format_score(dst : PcmSampleFormat, src : PcmSampleFormat) -> Int {
  let mut value = if dst.planar() != src.planar() { 1 } else { 0 }
  if dst.bytes() < src.bytes() {
    value += 100 * (src.bytes() - dst.bytes())
  } else {
    value += 10 * (dst.bytes() - src.bytes())
  }
  if dst.packed() is S32 && src.packed() is Flt {
    value += 20
  }
  if dst.packed() is Flt && src.packed() is S32 {
    value += 2
  }
  value
}

///|
priv struct PcmFormatList {
  mut formats : Array[PcmSampleFormat]
}

///|
priv struct PcmFormatLink {
  src : PcmFormatFilter
  mut dst : PcmFormatFilter
  mut picked : PcmSampleFormat?
}

///|
priv struct PcmFormatFilter {
  mut inputs : Array[PcmFormatLink]
  outputs : Array[PcmFormatLink]
  mut in_list : PcmFormatList
  mut out_list : PcmFormatList
}

///|
/// The sample formats a filter accepts, and those it outputs; `None` means
/// it offers the same list on both pads. From the reference's negotiation
/// log, one filter at a time.
fn pcm_edit_formats(
  edit : PcmEdit,
) -> (Array[PcmSampleFormat], Array[PcmSampleFormat]?) {
  let biquads : Array[PcmSampleFormat] = [S16P, S32P, FltP, DblP]
  let all : Array[PcmSampleFormat] = [
    U8, S16, S32, Flt, Dbl, U8P, S16P, S32P, FltP, DblP, S64, S64P,
  ]
  match edit {
    Biquad(filter) =>
      (
        match filter.precision {
          Some(Int16) => [S16P]
          Some(Int32) => [S32P]
          Some(Float) => [FltP]
          Some(Double) => [DblP]
          None => biquads
        },
        None,
      )
    Null | SetSamples(..) | Reverse | SetRate(_) => (all, None)
    Trim(_, _) | Pad(_) | Loop(_, _, _) | Pan(_) | Remap(_) => (all, None)
    Delay(_) => ([U8P, S16P, S32P, FltP, DblP], None)
    Fade(_) => ([S16, S16P, S32, S32P, Flt, FltP, Dbl, DblP], None)
    Echo(_) => ([S16P, S32P, FltP, DblP], None)
    Dynamics(_) | SidechainDynamics(_, _) | Loudnorm(_) | Limit(_) |
    Tremolo(_, _) | StereoTools(_) |
    Crossfeed(..) | Haas(_, _, _, ..) | ACrusher(..) | APulsator(..) |
    AExciter(..) => ([Dbl], None)
    RemoveSilence(_) => ([Flt, Dbl], None)
    ExtraStereo(_) | StereoWiden(..) => ([Flt], None)
    DcShift(..) => ([S32P], None)
    SoftClip(_, ..) | ADenorm(..) | AIntegral(..) | ASuperCut(..) |
    ATilt(..) => ([FltP, DblP], None)
    Vibrato(_, _) | Deesser(_, _, _, _) | Dynaudnorm(_) |
    VirtualBass(..) | CompensationDelay(..) | AEmphasis(..) |
    ADecorrelate(..) | ASubBoost(..) |
    ADynamicsSmooth(..) | AFwtdn(..) | MCompand(_) | Flanger(..) |
    Compand(_, _, _, ..) => ([DblP], None)
    ADynEq(precision~, ..) =>
      (
        match precision {
          Some(Float) => [FltP]
          Some(Double) => [DblP]
          _ => [FltP, DblP]
        },
        None,
      )
    SpeechNorm(_) => ([FltP, DblP], None)
    Earwax => ([S16P], None)
    AFreqShift(..) => ([FltP, DblP], None)
    Crystalizer(..) | AContrast(..) => ([Flt, FltP, Dbl, DblP], None)
    ADerivative(_) => ([S16P, FltP, S32P, DblP], None)
    Chorus(_) => ([FltP, S32], None)
    Phaser(..) => ([Dbl, DblP, Flt, FltP, S32, S32P, S16, S16P], None)
    ANLMS(..) => ([FltP, DblP], None)
    // anlmdn works on float planes only.
    ANlmdn(..) => ([FltP], None)
    // anequalizer works on double planes only.
    ANEqualizer(_) => ([DblP], None)
    // adeclick and adeclip work on double planes only.
    ADeclick(..) => ([DblP], None)
    // afftdn runs on float or double planes.
    AFftDn(..) => ([FltP, DblP], None)
    // afftfilt works on float planes only.
    AFftFilt(..) => ([FltP], None)
    // adrc runs the float RDFT on float planes only.
    ADrc(..) => ([FltP], None)
    // superequalizer works on float planes only.
    SuperEqualizer(..) => ([FltP], None)
   // apsyclip works on float planes only.
   ApsyClip(..) => ([FltP], None)
   // aspectralstats works on float planes only.
   AspectralStats(..) => ([FltP], None)
   // firequalizer works on float planes only.
   Firequalizer(..) => ([FltP], None)
   // surround runs the float RDFT on float planes only.
   Surround(_) => ([FltP], None)
   // headphone convolves packed float samples only.
   Headphone(_) => ([Flt], None)
   // arnndn works on float planes only, at 48000 Hz.
   ARnndn(..) => ([FltP], None)
   // aeval evaluates double planes only.
   Aeval(..) => ([DblP], None)
   // acrossfade accepts packed and planar 16/32-bit and float formats.
   AcrossFade(..) | SilenceDetect(..) =>
     ([S16, S16P, S32, S32P, Flt, FltP, Dbl, DblP], None)
    // dialoguenhance runs on float or double planes.
    DialogueEnhance(..) => ([FltP, DblP], None)
    // afir takes float or double planes, double only on request.
    AFir(precision~, ..) =>
      (
        match precision {
          Some(Double) => [DblP]
          _ => [FltP, DblP]
        },
        None,
      )
    // aiir forces the format of its links to its precision.
    AIir(options) =>
      (
        match options.precision {
          Dbl => [DblP]
          Flt => [FltP]
          I32 => [S32P]
          I16 => [S16P]
        },
        None,
      )
    AMultiply => ([Flt, FltP, Dbl, DblP], None)
    AXCorrelate(..) => ([FltP, DblP], None)
    AAP(precision~) =>
      (
        match precision {
          Some(Int16) | Some(Int32) => [FltP, DblP]
          Some(Float) => [FltP]
          Some(Double) => [DblP]
          None => [FltP, DblP]
        },
        None,
      )
    // hdcd reads 16- or 32-bit PCM and always writes 32-bit.
    Hdcd(..) => ([S16, S16P, S32, S32P], Some([S32]))
    // volumedetect counts a 16-bit histogram and passes the signal on.
    VolumeDetect => ([S16, S16P], None)
    // The measurements take float or double planes and pass them on.
    Sdr(_) => ([FltP, DblP], None)
    // drmeter counts float blocks and passes the signal on.
    DrMeter(..) => ([Flt, FltP], None)
    // replaygain scans float PCM and passes it on.
    ReplayGain => ([Flt], None)
    // ashowinfo reads every format and passes it on.
    AShowInfo => (all, None)
    // astats reads every format but 8-bit PCM and passes it on.
    AStats(..) =>
      ([S16, S16P, S32, S32P, S64, S64P, Flt, FltP, Dbl, DblP], None)
    ARLS(precision~, ..) =>
      (
        match precision {
          Some(Int16) | Some(Int32) => [FltP, DblP]
          Some(Float) => [FltP]
          Some(Double) => [DblP]
          None => [FltP, DblP]
        },
        None,
      )
    Merge(_, _) | Join(_, _, _) => ([U8, S16, S32, Flt, Dbl], None)
    ChannelMap(_, _) | ChannelSplit(_, _, _) =>
      ([U8P, S16P, S32P, FltP, DblP, S64P], None)
    // acrossover takes float or double planes, double only on request.
    ACrossover(options) =>
      (
        match options.precision {
          Some(Double) => [DblP]
          _ => [FltP, DblP]
        },
        None,
      )
    Volume(_, precision) =>
      (
        match precision {
          VolumeFixed => [U8, U8P, S16, S16P, S32, S32P]
          VolumeFloat => [Flt, FltP]
          VolumeDouble => [Dbl, DblP]
        },
        None,
      )
    AFormat(formats~, ..) =>
      (
        match formats {
          Some(list) => list
          None => all
        },
        None,
      )
    Tempo(_) => ([U8, S16, S32, Flt, Dbl], None)
    // A rate change plays the part of the reference's `aresample`.
    Resample(_) => (all, Some(all))
  }
}

///|
/// Settle the sample format of every link of the chain and return, for each
/// edit, the format that reaches it. The steps are those of
/// `graph_config_formats`: merge the lists along the links, shrink a
/// filter's output list to its single input format, move the best output
/// format first, then pick.
fn pcm_negotiate_formats(
  edits : Array[PcmEdit],
  source~ : PcmSampleFormat,
) -> Array[PcmSampleFormat?] {
  let all : Array[PcmSampleFormat] = [
    U8, S16, S32, Flt, Dbl, U8P, S16P, S32P, FltP, DblP, S64, S64P,
  ]
  let filters : Array[PcmFormatFilter] = []
  let links : Array[PcmFormatLink] = []

  let add = fn(
    input : Array[PcmSampleFormat],
    output : Array[PcmSampleFormat]?,
  ) -> PcmFormatFilter {
    let shared = { formats: input.copy() }
    let out = if output is Some(list) {
      { formats: list.copy() }
    } else {
      shared
    }
    let filter = { inputs: [], outputs: [], in_list: shared, out_list: out }
    filters.push(filter)
    filter
  }
  let connect = fn(src : PcmFormatFilter, dst : PcmFormatFilter) -> PcmFormatLink {
    let link = { src, dst, picked: None }
    src.outputs.push(link)
    dst.inputs.push(link)
    links.push(link)
    link
  }

  // The parsed filters come first, then the source, the sink and
  // `format_out`, as the reference's graph lists them.
  let nodes = edits.map(edit => {
    let (input, output) = pcm_edit_formats(edit)
    add(input, output)
  })
  let graph_in = add([source], None)
  let sink = add(all, None)
  let format_out = add([S16], None)
  let mut previous = graph_in
  for node in nodes {
    ignore(connect(previous, node))
    previous = node
  }
  ignore(connect(previous, format_out))
  ignore(connect(format_out, sink))

  // Merge along every link; insert an aresample where nothing is shared.
  let mut again = true
  while again {
    again = false
    for link in links.copy() {
      let dst = link.dst
      let a = dst.in_list
      let b = link.src.out_list
      if physical_equal(a, b) {
        continue
      }
      let common = a.formats.filter(format => b.formats.contains(format))
      if common.is_empty() {
        let conv = add(all, Some(all))
        link.dst = conv
        conv.inputs = [link]
        let tail = connect(conv, dst)
        dst.inputs = [tail]
        again = true
        break
      }
      a.formats = common
      for filter in filters {
        if physical_equal(filter.in_list, b) {
          filter.in_list = a
        }
        if physical_equal(filter.out_list, b) {
          filter.out_list = a
        }
      }
    }
  }

  // A filter whose input is settled keeps that format on its output.
  let mut changed = true
  while changed {
    changed = false
    for filter in filters {
      for in_link in filter.inputs {
        let offered = in_link.src.out_list.formats
        if offered.length() != 1 {
          continue
        }
        for out_link in filter.outputs {
          let formats = out_link.dst.in_list
          if formats.formats.length() != 1 && formats.formats.contains(offered[0]) {
            formats.formats = [offered[0]]
            changed = true
          }
        }
      }
    }
  }

  // Move the output format closest to the input format to the front.
  for filter in filters {
    let mut single : PcmFormatLink? = None
    for in_link in filter.inputs {
      if in_link.src.out_list.formats.length() == 1 {
        single = Some(in_link)
        break
      }
    }
    if single is None {
      continue
    }
    let format = single.unwrap().src.out_list.formats[0]
    let width = format.bytes()
    for out_link in filter.outputs {
      let formats = out_link.dst.in_list
      if formats.formats.length() < 2 {
        continue
      }
      let mut best = -1
      let mut best_score = -2147483648
      for j, candidate in formats.formats {
        let candidate_width = candidate.bytes()
        if candidate.packed() == format ||
          candidate.planar_of() == format ||
          (width == 4 && candidate_width == 8) {
          best = j
          break
        }
        let mut value = -(candidate_width - width).abs()
        if candidate_width >= width {
          value += 1073741823
        }
        if value > best_score {
          best_score = value
          best = j
        }
      }
      if best > 0 {
        let moved = formats.formats[0]
        formats.formats[0] = formats.formats[best]
        formats.formats[best] = moved
      }
    }
  }

  let pick = fn(link : PcmFormatLink, reference : PcmSampleFormat?) -> Unit {
    let formats = link.dst.in_list
    if reference is Some(wanted) {
      let mut best = formats.formats[0]
      for candidate in formats.formats {
        if pcm_format_score(candidate, wanted) < pcm_format_score(best, wanted) {
          best = candidate
        }
      }
      formats.formats[0] = best
    }
    formats.formats = [formats.formats[0]]
    link.picked = Some(formats.formats[0])
  }
  let mut change = true
  while change {
    change = false
    for filter in filters {
      for link in filter.inputs {
        if link.picked is None && link.dst.in_list.formats.length() == 1 {
          pick(link, None)
          change = true
        }
      }
      for link in filter.outputs {
        if link.picked is None && link.dst.in_list.formats.length() == 1 {
          pick(link, None)
          change = true
        }
      }
      if filter.inputs.length() > 0 && filter.outputs.length() > 0 {
        match filter.inputs[0].picked {
          Some(first) =>
            for link in filter.outputs {
              if link.picked is None {
                pick(link, Some(first))
                change = true
              }
            }
          None => ()
        }
      }
    }
  }
  for link in links {
    if link.picked is None {
      pick(link, None)
    }
  }
  nodes.map(node => node.inputs[0].picked)
}
