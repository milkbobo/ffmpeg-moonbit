///|
/// The sample format that reaches the biquad of `chain` when the source is
/// s16 and the biquad leaves its precision to the negotiation.
fn negotiation_biquad_format(chain : String) -> String raise {
  let edits = decode_audio_parse_edits(chain)
  let mut index = 0
  for i, edit in edits {
    if edit is Biquad(_) {
      index = i
      break
    }
  }
  match pcm_negotiate_formats(edits, source=S16)[index] {
    Some(S16P) => "s16p"
    Some(S32P) => "s32p"
    Some(FltP) => "fltp"
    Some(DblP) => "dblp"
    _ => "none"
  }
}

///|
test "biquad auto precision follows the graph negotiation" {
  // Measured against FFmpeg 9.0.3: each chain's output equals the output of
  // the same chain with the biquad forced to this precision.
  let cases : Array[(String, String)] = [
    ("treble=g=6", "s16p"),
    ("treble=g=6,treble=g=4", "s16p"),
    ("treble=g=6,treble=g=4,volume=0.5", "fltp"),
    ("treble=g=6,volume=0.5", "fltp"),
    ("volume=0.5,treble=g=6", "fltp"),
    ("treble=g=6,alimiter=limit=0.9", "s16p"),
    ("alimiter=limit=0.9,treble=g=6", "dblp"),
    ("acompressor,treble=g=6", "dblp"),
    ("treble=g=6,acompressor", "s16p"),
    ("tremolo,treble=g=6", "dblp"),
    ("treble=g=6,tremolo", "s16p"),
    ("treble=g=6,vibrato", "dblp"),
    ("vibrato,treble=g=6", "dblp"),
    ("treble=g=6,extrastereo", "s16p"),
    ("extrastereo,treble=g=6", "fltp"),
    ("stereowiden,treble=g=6", "fltp"),
    ("treble=g=6,stereotools", "s16p"),
    ("stereotools,treble=g=6", "dblp"),
    ("crossfeed,treble=g=6", "dblp"),
    ("treble=g=6,deesser", "dblp"),
    ("treble=g=6,flanger", "dblp"),
    ("treble=g=6,aphaser", "s16p"),
    ("aphaser,treble=g=6", "s16p"),
    ("haas,treble=g=6", "dblp"),
    ("treble=g=6,compand", "dblp"),
    ("dcshift=shift=0.05,treble=g=6", "s32p"),
    ("treble=g=6,dcshift=shift=0.05", "s32p"),
    ("treble=g=6,speechnorm", "fltp"),
    ("speechnorm,treble=g=6", "fltp"),
    ("treble=g=6,dynaudnorm=f=100", "dblp"),
    ("treble=g=6,aresample=22050", "s16p"),
    ("aresample=22050,treble=g=6", "s16p"),
    ("treble=g=6,asetnsamples=512:p=1", "s16p"),
    ("asetnsamples=512:p=1,treble=g=6", "s16p"),
    ("treble=g=6,silenceremove", "s16p"),
    ("silenceremove,treble=g=6", "fltp"),
    ("treble=g=6,aecho", "s16p"),
    ("aecho,treble=g=6", "s16p"),
    ("treble=g=6,afade", "s16p"),
    ("treble=g=6,asoftclip", "fltp"),
    ("asoftclip,treble=g=6", "fltp"),
    ("volume=0.5:precision=double,treble=g=6", "dblp"),
    ("volume=0.5:precision=fixed,treble=g=6", "s16p"),
    ("aformat=sample_fmts=s16p,treble=g=6", "s16p"),
  ]
  for entry in cases {
    let (chain, expected) = entry
    assert_eq(negotiation_biquad_format(chain), expected, msg=chain)
  }
}

///|
test "an explicit biquad precision narrows its own format list" {
  assert_eq(negotiation_biquad_format("treble=g=6:r=s16,volume=0.5"), "s16p")
  assert_eq(negotiation_biquad_format("treble=g=6:r=f32,treble=g=4"), "fltp")
  assert_eq(negotiation_biquad_format("alimiter=limit=0.9,treble=g=6:r=s32"), "s32p")
}
