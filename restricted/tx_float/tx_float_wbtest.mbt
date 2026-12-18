///|
fn txf_abs(d : Double) -> Double {
  if d < 0.0 {
    -d
  } else {
    d
  }
}

///|
/// Pseudo-random float32 input in [-1, 1): the LCG the reference probes
/// use (`state * 1664525 + 1013904223`, bits 8..23 of the state).
fn txf_src(len : Int32, rounds : Int32) -> Array[Float] {
  let src : Array[Float] = Array::make(len, 0.0)
  let mut state : UInt32 = 42U
  for _ in 0..<rounds {
    for i in 0..<len {
      state = state * 1664525U + 1013904223U
      let w = (state >> 8).reinterpret_as_int() & 0xFFFF
      src[i] = Float::from_double((w - 32768).to_double() / 32768.0)
    }
  }
  src
}

///|
/// The inverse MDCT against `ff_tx_mdct_naive_inv` (tx_template.c), the
/// reference's defining sum, written through the cosine/sine identity:
/// for `scale = -1/32768`,
/// `out[k] = (1/32768) * sum_j src[j] * (-1)^(j+1) * sin(pi (2k+1)(2j+1) / (4 len))`.
/// On these inputs the FFmpeg 9.0.3 reference build's own output
/// (`mdct_inv_avx2`) lies within 1.1e-7 of the peak output from that sum,
/// so the float32 pipeline here is held to the same order: 1e-6 of the
/// peak.
test "tx_float: inverse MDCT matches its defining sum" {
  for len in [32, 128, 256] {
    for rounds in [1, 2] {
      let src = txf_src(len, rounds)
      let mdct = TxMdctInv::new(len, -1.0 / 32768.0)
      let out : Array[Float] = Array::make(len, 0.0)
      mdct.run(out, 0, src, 0)
      let freq = @math.PI / (4.0 * len.to_double())
      let mut worst = 0.0
      let mut peak = 0.0
      for k in 0..<len {
        let mut acc = 0.0
        for j in 0..<len {
          let v = src[j].to_double()
          let ang = freq * (2 * k + 1).to_double() * (2 * j + 1).to_double()
          acc += (if (j & 1) == 0 { -v } else { v }) * @math.sin(ang)
        }
        acc = acc / 32768.0
        let d = txf_abs(out[k].to_double() - acc)
        if d > worst {
          worst = d
        }
        if txf_abs(acc) > peak {
          peak = txf_abs(acc)
        }
      }
      assert_true(
        worst <= peak * 0.000001,
        msg="len \{len}, \{rounds} round(s): error \{worst} against peak \{peak}",
      )
    }
  }
}

///|
/// The split-radix FFT against the naive DFT: the `_ns` codelets take the
/// input already scattered through the inverse split-radix revtab (the
/// order the inverse MDCT's pre-rotation writes) and answer in natural
/// order. It is a forward transform, within float32 noise (1e-6 of the sum
/// of the magnitudes).
test "tx_float: fft matches the naive dft" {
  for len in [8, 16, 32, 64, 128, 256, 512] {
    let src = txf_src(2 * len, 1)
    let fft = TxFft::new(len)
    // the scatter of `TxMdctInv::new`: slot `-perm(i)` receives value `i`
    let map : Array[Int32] = Array::make(len, 0)
    for i in 0..<len {
      let p = txf_split_radix_permutation(i, len, false)
      map[-p & (len - 1)] = i
    }
    for i in 0..<len {
      fft.re[map[i]] = src[2 * i]
      fft.im[map[i]] = src[2 * i + 1]
    }
    fft.run(len)
    let mut worst = 0.0
    let mut norm = 0.0
    for k in 0..<len {
      let mut sr = 0.0
      let mut si = 0.0
      for t in 0..<len {
        let xr = src[2 * t].to_double()
        let xi = src[2 * t + 1].to_double()
        let ang = -2.0 * @math.PI * (k.to_double() * t.to_double()) /
          len.to_double()
        sr += xr * @math.cos(ang) - xi * @math.sin(ang)
        si += xr * @math.sin(ang) + xi * @math.cos(ang)
        norm += txf_abs(xr) + txf_abs(xi)
      }
      let d = txf_abs(fft.re[k].to_double() - sr)
      if d > worst {
        worst = d
      }
      let d = txf_abs(fft.im[k].to_double() - si)
      if d > worst {
        worst = d
      }
    }
    assert_true(
      worst <= norm * 0.000001,
      msg="len \{len}: error \{worst} against norm \{norm}",
    )
  }
}
