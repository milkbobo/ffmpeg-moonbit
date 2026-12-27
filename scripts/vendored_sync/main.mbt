///|
/// CI guard for the byte-identical vendored file pairs between the facade
/// trees (`libavfilter/`, `libavutil/`) and the restricted snapshot
/// (`restricted/media/`).
///
/// The pairs exist on purpose: `restricted/*` packages must not depend on
/// the facade trees, so the filter/utility sources are vendored verbatim
/// into `restricted/media/`. There is no import-level mechanism that keeps
/// the copies in sync, so any edit to one side silently creates drift. This
/// script hashes every pair (SHA-256) and exits non-zero if the two sides
/// ever differ, reporting the first diverging line.
///
/// Run from the repository root:
///   moon run scripts/vendored_sync
///
/// When a pair legitimately drifts (intentional divergence), delete the
/// pair from the table below and record the decision in
/// `doc/PORTING_HISTORY.md` instead of silencing the check.
fn pairs() -> Array[(String, String)] {
  [
    (
      "libavfilter/audio_loudnorm_peak.mbt", "restricted/media/audio_loudnorm_peak.mbt",
    ),
    (
      "libavfilter/audio_loudnorm_meter.mbt", "restricted/media/audio_loudnorm_meter.mbt",
    ),
    (
      "libavfilter/audio_hdcd_tables.mbt", "restricted/media/audio_hdcd_tables.mbt",
    ),
    ("libavutil/eval.mbt", "restricted/media/video_expr_eval.mbt"),
    (
      "libavfilter/audio_reverse_loop.mbt", "restricted/media/audio_reverse_loop.mbt",
    ),
    ("libavfilter/audio_multiply.mbt", "restricted/media/audio_multiply.mbt"),
    (
      "libavutil/glibc_math_tables.mbt", "restricted/media/audio_glibc_math_tables.mbt",
    ),
    ("libavfilter/audio_anlms.mbt", "restricted/media/audio_anlms.mbt"),
    (
      "libavfilter/audio_aderivative.mbt", "restricted/media/audio_aderivative.mbt",
    ),
    ("libavfilter/audio_aap.mbt", "restricted/media/audio_aap.mbt"),
    (
      "libavutil/glibc_math_f32_tables.mbt", "restricted/media/audio_glibc_math_f32_tables.mbt",
    ),
    (
      "libavfilter/audio_axcorrelate.mbt", "restricted/media/audio_axcorrelate.mbt",
    ),
    ("libavfilter/audio_arls.mbt", "restricted/media/audio_arls.mbt"),
  ]
}

///|
fn sha_hex(path : String) -> String raise {
  let digest = @crypto.sha256(@fs.read_file_to_bytes(path))
  let digits : Array[String] = [
    "0", "1", "2", "3", "4", "5", "6", "7",
    "8", "9", "a", "b", "c", "d", "e", "f",
  ]
  let mut out : String = ""
  for byte in digest {
    let v = byte.to_int() & 0xFF
    out = out +
      digits[v >> 4] + digits[v & 15]
  }
  out
}

///|
// First 1-based line index whose text differs between the two files.
fn first_divergent_line(a : String, b : String) -> Int32 {
  let la = a.replace(old="\r\n", new="\n").split("\n").collect()
  let lb = b.replace(old="\r\n", new="\n").split("\n").collect()
  let n = if la.length() < lb.length() { la.length() } else { lb.length() }
  for i = 0; i < n; i = i + 1 {
    if la[i] != lb[i] {
      return i + 1
    }
  }
  if la.length() == lb.length() {
    0
  } else {
    n + 1
  }
}

///|
fn main raise {
  let mut drifted = 0
  for (canonical, vendored) in pairs() {
    let ha = sha_hex(canonical)
    let vb = sha_hex(vendored)
    if ha == vb {
      println("ok   \{ha} \{canonical}")
    } else {
      drifted += 1
      let line = first_divergent_line(
        @fs.read_file_to_string(canonical),
        @fs.read_file_to_string(vendored),
      )
      let msg =
        "DRIFT \{canonical} (\{ha}) != \{vendored} (\{vb}), first differing line: "
      println(msg + line.to_string())
    }
  }
  guard drifted == 0 else {
    fail(
      "\{drifted} vendored pair(s) drifted out of sync; re-copy from the canonical side or update the table with a recorded decision",
    )
  }
  println("all \{pairs().length()} vendored pairs in sync")
}
