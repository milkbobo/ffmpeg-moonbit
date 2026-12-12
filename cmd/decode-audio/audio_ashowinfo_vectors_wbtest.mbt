// Reference frames of the deterministic 16-bit signal of the astats
// vectors, produced by scratch/vd/gen_asi_vec.py from the n9.0.3 binary.

///|
fn ashowinfo_line(
  n : Int,
  frame : @avfilter.AshowInfoFrame,
  format : @avfilter.AshowInfoFormat,
  planar : Bool,
  rate : Int,
  channels : Int,
  layout : String,
) -> String {
  let planes = frame.plane_checksums.map(pcm_hex8).join(" ")
  "n:\{n} pts:\{frame.pts} pts_time:\{pcm_ts_time(frame.pts, rate)} " +
  "fmt:\{format.name(planar)} channels:\{channels} chlayout:\{layout} " +
  "rate:\{rate} nb_samples:\{frame.nb_samples} " +
  "checksum:\{pcm_hex8(frame.checksum)} plane_checksums: [ \{planes} ]"
}

///|
test "ashowinfo vector" {
  let samples = astats_vec_signal()
  // WAV at 8000 Hz: 800 rounds down to a frame of 512 samples.
  let frames = @avfilter.audio_ashowinfo(samples, S16, planar=false, frame_samples=512)
  let text = []
  for n in 0..<frames.length() {
    text.push(ashowinfo_line(n, frames[n], S16, false, 8000, 2, "stereo"))
  }
  let expected : Array[String] = [
    "n:0 pts:0 pts_time:0 fmt:s16 channels:2 chlayout:stereo rate:8000 nb_samples:512 checksum:74857DC0 plane_checksums: [ 74857DC0 ]",
    "n:1 pts:512 pts_time:0.064 fmt:s16 channels:2 chlayout:stereo rate:8000 nb_samples:512 checksum:003D86FF plane_checksums: [ 003D86FF ]",
    "n:2 pts:1024 pts_time:0.128 fmt:s16 channels:2 chlayout:stereo rate:8000 nb_samples:512 checksum:453D985F plane_checksums: [ 453D985F ]",
    "n:3 pts:1536 pts_time:0.192 fmt:s16 channels:2 chlayout:stereo rate:8000 nb_samples:512 checksum:CEA88239 plane_checksums: [ CEA88239 ]",
    "n:4 pts:2048 pts_time:0.256 fmt:s16 channels:2 chlayout:stereo rate:8000 nb_samples:352 checksum:AEF18E31 plane_checksums: [ AEF18E31 ]",
  ]
  assert_eq(text, expected)
}
