// Speex 1.2.1 encoder scalar/VQ quantization helpers (vq.c, floating-point build).
///|
/// `scal_quant`: find the first boundary the value is below.
fn speex_enc_scal_quant(
  input : Float,
  boundary : FixedArray[Float],
  b_off : Int32,
  entries : Int32,
) -> Int32 {
  let mut i = 0
  while i < entries - 1 && input > boundary[b_off + i] {
    i += 1
  }
  i
}

///|
/// `vq_nbest`: keep the `n` best (lowest `0.5*E[i] - in.codebook[i]`) vectors.
fn speex_enc_vq_nbest(
  input : FixedArray[Float],
  in_off : Int32,
  codebook : FixedArray[Float],
  cb_off : Int32,
  len : Int32,
  entries : Int32,
  energy : FixedArray[Float],
  e_off : Int32,
  n : Int32,
  nbest : FixedArray[Int32],
  nb_off : Int32,
  best_dist : FixedArray[Float],
  bd_off : Int32,
) -> Unit {
  let mut used = 0
  for i in 0..<entries {
    let mut dist : Float = 0.0
    let base = cb_off + i * len
    for j in 0..<len {
      dist = dist + input[in_off + j] * codebook[base + j]
    }
    dist = 0.5 * energy[e_off + i] - dist
    if i < n || dist < best_dist[bd_off + n - 1] {
      let mut k = n - 1
      while k >= 1 && (k > used || dist < best_dist[bd_off + k - 1]) {
        best_dist[bd_off + k] = best_dist[bd_off + k - 1]
        nbest[nb_off + k] = nbest[nb_off + k - 1]
        k -= 1
      }
      best_dist[bd_off + k] = dist
      nbest[nb_off + k] = i
      used += 1
    }
  }
}

///|
/// `vq_nbest_sign`: like `vq_nbest` but allows negated codebook entries
/// (the sign is encoded by adding `entries` to the index).
fn speex_enc_vq_nbest_sign(
  input : FixedArray[Float],
  in_off : Int32,
  codebook : FixedArray[Float],
  cb_off : Int32,
  len : Int32,
  entries : Int32,
  energy : FixedArray[Float],
  e_off : Int32,
  n : Int32,
  nbest : FixedArray[Int32],
  nb_off : Int32,
  best_dist : FixedArray[Float],
  bd_off : Int32,
) -> Unit {
  let mut used = 0
  for i in 0..<entries {
    let mut dist : Float = 0.0
    let base = cb_off + i * len
    for j in 0..<len {
      dist = dist + input[in_off + j] * codebook[base + j]
    }
    let mut sign = false
    if dist > 0.0 {
      dist = -dist
    } else {
      sign = true
    }
    dist = dist + 0.5 * energy[e_off + i]
    if i < n || dist < best_dist[bd_off + n - 1] {
      let mut k = n - 1
      while k >= 1 && (k > used || dist < best_dist[bd_off + k - 1]) {
        best_dist[bd_off + k] = best_dist[bd_off + k - 1]
        nbest[nb_off + k] = nbest[nb_off + k - 1]
        k -= 1
      }
      best_dist[bd_off + k] = dist
      nbest[nb_off + k] = if sign { i + entries } else { i }
      used += 1
    }
  }
}