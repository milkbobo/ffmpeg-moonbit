// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_volumedetect.c.
// Copyright (c) 2012 Nicolas George
// MoonBit port by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) struct AudioVolumeDetect {
  n_samples : Int64
  // Levels below the full scale of 16-bit PCM, in dB.
  mean_db : Double
  max_db : Double
  // The histogram upstream prints: the dB level and how many samples
  // fall in it, from the loudest up.
  histogram : Array[(Int, Int64)]
}

///|
/// The statistics `volumedetect` logs over `samples`, normalized planes
/// of one signal quantized to 16-bit PCM. Returns `None` when every
/// sample is zero, as upstream prints nothing then.
pub fn audio_volumedetect(
  samples : Array[Array[Double]]
) -> AudioVolumeDetect? {
  let histogram = Array::make(0x10000, 0L)
  for plane in samples {
    for value in plane {
      // The float link is converted to the nearest 16-bit sample as
      // swresample does it: halfway cases to even.
      let pcm = astats_llrint(Float::from_double(value).to_double() * 32768.0)
      let pcm = if pcm > 0x7fffL { 0x7fffL } else if pcm < -0x8000L { -0x8000L } else { pcm }
      histogram[(pcm + 0x8000L).to_int()] += 1L
    }
  }
  let mut nb_samples = 0L
  for count in histogram {
    nb_samples += count
  }
  if nb_samples == 0L {
    return Some({ n_samples: nb_samples, mean_db: 0.0, max_db: 0.0, histogram: [] })
  }
  // Above 1<<34 samples the square would overflow: shift every count.
  let mut shift = 0
  let mut shifted = nb_samples >> 33
  while shifted > 1L {
    shifted = shifted >> 1
    shift += 1
  }
  let mut power = 0L
  let mut nb_samples_shift = 0L
  for i in 0..<0x10000 {
    nb_samples_shift += histogram[i] >> shift
    let level = (i - 0x8000).to_int64()
    power += level * level * (histogram[i] >> shift)
  }
  if nb_samples_shift == 0L {
    return Some({ n_samples: nb_samples, mean_db: 0.0, max_db: 0.0, histogram: [] })
  }
  let logdb = (v : Int64) => {
    if v == 0L {
      91.0
    } else {
      -@libavutil.av_log10(v.to_double() / 1073741824.0) * 10.0
    }
  }
  let mut max_volume = 0x8000
  while max_volume > 0 &&
    // Upstream also probes 0x8000 + max_volume here, one past the
    // array when it starts at 0x8000, where no sample can be.
    (max_volume == 0x8000 || histogram[0x8000 + max_volume] == 0L) &&
    histogram[0x8000 - max_volume] == 0L {
    max_volume -= 1
  }
  let histdb = Array::make(92, 0L)
  for i in 0..<0x10000 {
    let level = (i - 0x8000).to_int64()
    let db = logdb(level * level).to_int()
    // Upstream stores past its 92-entry array for levels below
    // -91 dB and never prints those; leave them out instead.
    if db <= 91 {
      histdb[db] += histogram[i]
    }
  }
  let printed = Array::make(0, (0, 0L))
  let mut sum = 0L
  for i in 0..<92 {
    if printed.is_empty() && histdb[i] == 0L {
      continue
    }
    if printed.length() > 0 && sum >= nb_samples / 1000L {
      break
    }
    printed.push((i, histdb[i]))
    sum += histdb[i]
  }
  Some({
    n_samples: nb_samples,
    mean_db: -logdb((power + nb_samples_shift / 2L) / nb_samples_shift),
    max_db: -logdb((max_volume * max_volume).to_int64()),
    histogram: printed,
  })
}

///|
test "volumedetect counts a short signal" {
  let stats = audio_volumedetect(
    [[0.5, -0.5, 0.25, 0.0, 1.0, 0.00003]],
  ).unwrap()
  assert_eq(stats.n_samples, 6L)
  // The mean power is 1677656066 / 6, or -5.8 dB; the clamped
  // full-scale sample of 32767 is the maximum, a hair below 0 dB.
  assert_eq((stats.mean_db * 10.0).round().to_int(), -58)
  assert_true(stats.max_db < 0.0 && stats.max_db > -0.001)
  // Fewer than a thousand samples stop the histogram after its first
  // nonzero level.
  assert_eq(stats.histogram, [(0, 1L)])
}

///|
test "volumedetect files digital silence at -91 dB" {
  let stats = audio_volumedetect([Array::make(10, 0.0)]).unwrap()
  assert_eq(stats.n_samples, 10L)
  assert_eq(stats.mean_db,-91.0)
  assert_eq(stats.max_db,-91.0)
  assert_eq(stats.histogram, [(91, 10L)])
}
