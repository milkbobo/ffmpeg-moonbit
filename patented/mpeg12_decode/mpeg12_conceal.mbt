// Part of the FFmpeg MPEG-1/2 decoder port (libavcodec/mpeg12dec.c):
// Copyright (c) 2000, 2001 Fabrice Bellard
// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
///|
/// Basic MPEG-1/2 error concealment. Missing inter macroblocks use the same
/// position or a neighboring motion vector; missing intra macroblocks use a
/// decoded neighbor. This deliberately leaves successfully decoded blocks
/// untouched and does not claim FFmpeg's full motion-vector reconstruction.

///|
pub struct M12ConcealMotion {
  direction : Int
  forward_x : Int
  forward_y : Int
  backward_x : Int
  backward_y : Int
} derive(Eq)

///|
fn m12_conceal_mv_in_bounds(x : Int, y : Int, width : Int, height : Int, vx : Int, vy : Int) -> Bool {
  x * 2 + vx >= 0 && x * 2 + vx <= (width - 16) * 2 &&
  y * 2 + vy >= 0 && y * 2 + vy <= (height - 16) * 2
}

///|
fn m12_conceal_sample(src : Array[Int32], stride : Int, x : Int, y : Int, vx : Int, vy : Int) -> Int {
  let pos = (y + (vy >> 1)) * stride + x + (vx >> 1)
  let a = src[pos].to_int()
  if (vx & 1) == 0 && (vy & 1) == 0 { a }
  else if (vy & 1) == 0 { (a + src[pos + 1].to_int() + 1) >> 1 }
  else if (vx & 1) == 0 { (a + src[pos + stride].to_int() + 1) >> 1 }
  else { (a + src[pos + 1].to_int() + src[pos + stride].to_int() + src[pos + stride + 1].to_int() + 2) >> 2 }
}

///|
fn m12_conceal_prediction(a : Array[Int32], b : Array[Int32], stride : Int, x : Int, y : Int, motion : M12ConcealMotion) -> Int {
  if motion.direction == 1 {
    m12_conceal_sample(a, stride, x, y, motion.forward_x, motion.forward_y)
  } else if motion.direction == 2 {
    m12_conceal_sample(b, stride, x, y, motion.backward_x, motion.backward_y)
  } else {
    let first = m12_conceal_sample(a, stride, x, y, motion.forward_x, motion.forward_y)
    let second = m12_conceal_sample(b, stride, x, y, motion.backward_x, motion.backward_y)
    (first + second + 1) >> 1
  }
}

///|
fn M12Ctx::conceal_motion_cost(self : M12Ctx, pic : M12Pic, past : M12Pic?, future : M12Pic?, available : Array[Bool], mb_x : Int, mb_y : Int, motion : M12ConcealMotion) -> Int {
  if motion.direction < 1 || motion.direction > 3 { return 2147483647 }
  let x0 = mb_x * 16
  let y0 = mb_y * 16
  let width = self.mb_width * 16
  let height = self.mb_height * 16
  if (motion.direction & 1) != 0 {
    if past is None || !m12_conceal_mv_in_bounds(x0, y0, width, height, motion.forward_x, motion.forward_y) { return 2147483647 }
  }
  if (motion.direction & 2) != 0 {
    if future is None || !m12_conceal_mv_in_bounds(x0, y0, width, height, motion.backward_x, motion.backward_y) { return 2147483647 }
  }
  let a = match past { Some(p) => p.y; None => [] }
  let b = match future { Some(p) => p.y; None => [] }
  let mut cost = 0
  let mut edges = 0
  for (nx, ny, side) in [(mb_x - 1, mb_y, 0), (mb_x + 1, mb_y, 1), (mb_x, mb_y - 1, 2), (mb_x, mb_y + 1, 3)] {
    if nx < 0 || nx >= self.mb_width || ny < 0 || ny >= self.mb_height || !available[ny * self.mb_width + nx] { continue }
    edges += 1
    for i in 0..<16 {
      let x = if side == 0 { x0 } else if side == 1 { x0 + 15 } else { x0 + i }
      let y = if side == 2 { y0 } else if side == 3 { y0 + 15 } else { y0 + i }
      let neighbor_x = if side == 0 { x - 1 } else if side == 1 { x + 1 } else { x }
      let neighbor_y = if side == 2 { y - 1 } else if side == 3 { y + 1 } else { y }
      let value = m12_conceal_prediction(a, b, pic.stride.to_int(), x, y, motion)
      let d = value - pic.y[neighbor_y * pic.stride.to_int() + neighbor_x].to_int()
      cost += if d < 0 { -d } else { d }
    }
  }
  if edges == 0 { 2147483647 } else { cost }
}

///|
fn M12Ctx::conceal_choose_motion(self : M12Ctx, pic : M12Pic, past : M12Pic?, future : M12Pic?, available : Array[Bool], mb_x : Int, mb_y : Int, refine~ : Bool = false) -> M12ConcealMotion? {
  // FFmpeg's error_resilience `guess_mv` seeds candidate vectors from the
  // decoded neighbourhood and its median; the eight surrounding macroblocks
  // plus the component-wise median of the left, top and right vectors cover
  // the same candidate space for a concealed macroblock.
  let neighbors = [
    (mb_x - 1, mb_y), (mb_x + 1, mb_y), (mb_x, mb_y - 1), (mb_x, mb_y + 1),
    (mb_x - 1, mb_y - 1), (mb_x + 1, mb_y - 1), (mb_x - 1, mb_y + 1),
    (mb_x + 1, mb_y + 1),
  ]
  let mut has_decoded_neighbor = false
  for (nx, ny) in neighbors {
    if nx >= 0 && nx < self.mb_width && ny >= 0 && ny < self.mb_height && self.decoded_mb[ny * self.mb_width + nx] {
      has_decoded_neighbor = true
    }
  }
  // Reconstructed neighbors extend the search into a larger gap, but never
  // outweigh a boundary that came directly from the bitstream.
  // Refinement passes (like FFmpeg's multi-pass `guess_mv`) may also use
  // motion vectors guessed for earlier concealed neighbours.
  let boundaries = if refine {
    available
  } else if has_decoded_neighbor {
    self.decoded_mb
  } else {
    available
  }
  let zero : M12ConcealMotion = { direction: if self.pict_type == 3 && future is Some(_) && past is Some(_) { 3 } else if past is Some(_) { 1 } else { 2 }, forward_x: 0, forward_y: 0, backward_x: 0, backward_y: 0 }
  let mut best = zero
  let mut best_cost = self.conceal_motion_cost(pic, past, future, boundaries, mb_x, mb_y, zero)
  for (nx, ny) in neighbors {
    if nx < 0 || nx >= self.mb_width || ny < 0 || ny >= self.mb_height { continue }
    if !boundaries[ny * self.mb_width + nx] { continue }
    match self.decoded_motion[ny * self.mb_width + nx] {
      Some(candidate) => {
        let cost = self.conceal_motion_cost(pic, past, future, boundaries, mb_x, mb_y, candidate)
        if cost < best_cost { best = candidate; best_cost = cost }
      }
      None => ()
    }
  }
  // Component-wise median of left, top and right motion vectors when all
  // three boundaries were decoded (upstream `guess_mv` uses the same median
  // predictor as a candidate).
  let side_ok = fn(nx : Int, ny : Int) -> Bool {
    nx >= 0 && nx < self.mb_width && ny >= 0 && ny < self.mb_height && boundaries[ny * self.mb_width + nx]
  }
  if side_ok(mb_x - 1, mb_y) && side_ok(mb_x, mb_y - 1) && side_ok(mb_x + 1, mb_y) {
    match
      (
        self.decoded_motion[mb_y * self.mb_width + mb_x - 1],
        self.decoded_motion[(mb_y - 1) * self.mb_width + mb_x],
        self.decoded_motion[mb_y * self.mb_width + mb_x + 1],
      ) {
      (Some(l), Some(t), Some(r)) =>
        if l.direction == t.direction && t.direction == r.direction {
          let median : M12ConcealMotion = {
            direction: l.direction,
            forward_x: m12_median3(l.forward_x, t.forward_x, r.forward_x),
            forward_y: m12_median3(l.forward_y, t.forward_y, r.forward_y),
            backward_x: m12_median3(l.backward_x, t.backward_x, r.backward_x),
            backward_y: m12_median3(l.backward_y, t.backward_y, r.backward_y),
          }
          let cost = self.conceal_motion_cost(pic, past, future, boundaries, mb_x, mb_y, median)
          if cost < best_cost {
            best = median
            best_cost = cost
          }
        }
      _ => ()
    }
  }
  if best_cost == 2147483647 { None } else { Some(best) }
}

///|
fn m12_median3(a : Int, b : Int, c : Int) -> Int {
  if a > b {
    if b > c { b } else if a > c { c } else { a }
  } else if a > c { a } else if b > c { c } else { b }
}

///|
fn m12_apply_conceal_motion(dst : Array[Int32], past : Array[Int32], future : Array[Int32], stride : Int, x0 : Int, y0 : Int, width : Int, height : Int, motion : M12ConcealMotion, sub_x : Int, sub_y : Int) -> Unit {
  let scaled : M12ConcealMotion = {
    direction: motion.direction,
    forward_x: motion.forward_x / (1 << sub_x),
    forward_y: motion.forward_y / (1 << sub_y),
    backward_x: motion.backward_x / (1 << sub_x),
    backward_y: motion.backward_y / (1 << sub_y),
  }
  for row in 0..<height {
    for col in 0..<width {
      dst[(y0 + row) * stride + x0 + col] = m12_conceal_prediction(past, future, stride, x0 + col, y0 + row, scaled)
    }
  }
}

///|
fn m12_conceal_plane(
  dst : Array[Int32],
  stride : Int,
  x : Int,
  y : Int,
  width : Int,
  height : Int,
  row_step : Int,
  src_x : Int,
  src_y : Int,
  source_a : Array[Int32],
  source_b : Array[Int32],
  mode : Int,
) -> Unit {
  for row in 0..<height {
    for col in 0..<width {
      let dst_pos = (y + row * row_step) * stride + x + col
      let src_pos = (src_y + row * row_step) * stride + src_x + col
      if mode == 1 {
        dst[dst_pos] = source_a[src_pos]
      } else if mode == 2 {
        dst[dst_pos] = (source_a[src_pos] + source_b[src_pos] + 1) >> 1
      } else {
        dst[dst_pos] = 128
      }
    }
  }
}

///|
fn M12Ctx::conceal_neighbor(self : M12Ctx, x : Int, y : Int, row_step : Int) -> (Int, Int)? {
  let max_distance = self.mb_width.max(self.mb_height)
  for distance in 1..=max_distance {
    for (nx, ny) in [(x - distance, y), (x + distance, y), (x, y - distance * row_step), (x, y + distance * row_step)] {
      if nx >= 0 && nx < self.mb_width && ny >= 0 && ny < self.mb_height && self.decoded_mb[ny * self.mb_width + nx] {
        return Some((nx, ny))
      }
    }
  }
  None
}

///|
/// Re-estimate the motion vector of an already concealed frame-picture
/// macroblock using the decoded neighbours plus vectors guessed by earlier
/// passes (two relaxation sweeps, like FFmpeg `guess_mv`'s repeated passes).
/// A new candidate replaces the previous vector only when its boundary
/// absolute-difference cost is lower; the predicted pixels are then redrawn.
fn M12Ctx::conceal_refine_motion(
  self : M12Ctx,
  pic : M12Pic,
  available : Array[Bool],
) -> Unit {
  if self.pict_type == 1 || self.conceal_errors == false {
    return
  }
  let past = match self.last { Some(p) => if p.dummy { None } else { Some(p) }; None => None }
  let future = if self.pict_type == 3 { match self.next { Some(p) => if p.dummy { None } else { Some(p) }; None => None } } else { None }
  let a = match past { Some(p) => p.y; None => [] }
  let b = match future { Some(p) => p.y; None => [] }
  let cw = 16 >> self.cxs
  let ch = 16 >> self.cys
  // Up to four relaxation sweeps (alternating reverse / forward scan),
  // stopping early once a full sweep improves no macroblock. This mirrors
  // FFmpeg guess_mv's repeated passes while keeping the boundary cost test.
  for pass in 0..<4 {
    let reverse = pass % 2 == 0
    let mut changed = false
    for oy in 0..<self.mb_height {
      let mb_y = if reverse { self.mb_height - 1 - oy } else { oy }
      for ox in 0..<self.mb_width {
        let mb_x = if reverse { self.mb_width - 1 - ox } else { ox }
        let index = mb_y * self.mb_width + mb_x
        if self.decoded_mb[index] || !self.handled_missing_mb[index] {
          continue
        }
        // Field-motion concealment keeps its own state; skip those blocks.
        match self.decoded_field_motion[index] {
          Some(_) => continue
          None => ()
        }
        match self.decoded_motion[index] {
          Some(cur) => {
            match
              self.conceal_choose_motion(
                pic, past, future, available, mb_x, mb_y, refine=true,
              ) {
              Some(candidate) =>
                if candidate != cur {
                  let old_cost = self.conceal_motion_cost(
                    pic, past, future, available, mb_x, mb_y, cur,
                  )
                  let new_cost = self.conceal_motion_cost(
                    pic, past, future, available, mb_x, mb_y, candidate,
                  )
                  if new_cost < old_cost {
                    changed = true
                    self.decoded_motion[index] = Some(candidate)
                    available[index] = true
                    let a_u = match past { Some(p) => p.u; None => [] }
                    let a_v = match past { Some(p) => p.v; None => [] }
                    let b_u = match future { Some(p) => p.u; None => [] }
                    let b_v = match future { Some(p) => p.v; None => [] }
                    m12_apply_conceal_motion(
                      pic.y, a, b, pic.stride.to_int(), mb_x * 16, mb_y * 16,
                      16, 16, candidate, 0, 0,
                    )
                    m12_apply_conceal_motion(
                      pic.u, a_u, b_u, pic.cstride.to_int(), mb_x * cw,
                      mb_y * ch, cw, ch, candidate, self.cxs, self.cys,
                    )
                    m12_apply_conceal_motion(
                      pic.v, a_v, b_v, pic.cstride.to_int(), mb_x * cw,
                      mb_y * ch, cw, ch, candidate, self.cxs, self.cys,
                    )
                  }
                }
              None => ()
            }
          }
          None => ()
        }
      }
    }
    if !changed {
      break
    }
  }
}

///|
/// DC-gradient interpolation for a concealed macroblock with no usable
/// reference or neighbour copy (FFmpeg `guess_dc` style): every row is
/// interpolated between available left/right boundary rows and every column
/// between available top/bottom boundary columns, then the two directional
/// estimates are averaged. Missing sides fall back to the remaining side, or
/// to 128 when no boundary at all is available.
fn m12_conceal_gradient_plane(
  plane : Array[Int32],
  stride : Int,
  pix_x : Int,
  pix_y : Int,
  w : Int,
  h : Int,
  available : Array[Bool],
  mb_x : Int,
  mb_y : Int,
  mb_width : Int,
  mb_height : Int,
  row_step : Int,
) -> Unit {
  let has_left = mb_x > 0 && available[mb_y * mb_width + mb_x - 1]
  let has_right = mb_x + 1 < mb_width && available[mb_y * mb_width + mb_x + 1]
  let has_top = mb_y - row_step >= 0 &&
    available[(mb_y - row_step) * mb_width + mb_x]
  let has_bottom = mb_y + row_step < mb_height &&
    available[(mb_y + row_step) * mb_width + mb_x]
  if !has_left && !has_right && !has_top && !has_bottom {
    for y in 0..<h {
      for x in 0..<w {
        plane[(pix_y + y) * stride + pix_x + x] = 128
      }
    }
    return
  }
  for y in 0..<h {
    for x in 0..<w {
      let mut has_h = true
      let mut hv = 0
      if has_left && has_right {
        let l = plane[(pix_y + y) * stride + pix_x - 1].to_int()
        let r = plane[(pix_y + y) * stride + pix_x + w].to_int()
        hv = (l * (w - x) + r * (x + 1)) / (w + 1)
      } else if has_left {
        hv = plane[(pix_y + y) * stride + pix_x - 1].to_int()
      } else if has_right {
        hv = plane[(pix_y + y) * stride + pix_x + w].to_int()
      } else {
        has_h = false
      }
      let mut has_v = true
      let mut vv = 0
      if has_top && has_bottom {
        let t = plane[(pix_y - 1) * stride + pix_x + x].to_int()
        let b = plane[(pix_y + h) * stride + pix_x + x].to_int()
        vv = (t * (h - y) + b * (y + 1)) / (h + 1)
      } else if has_top {
        vv = plane[(pix_y - 1) * stride + pix_x + x].to_int()
      } else if has_bottom {
        vv = plane[(pix_y + h) * stride + pix_x + x].to_int()
      } else {
        has_v = false
      }
      let value = if has_h && has_v {
        (hv + vv + 1) >> 1
      } else if has_h {
        hv
      } else if has_v {
        vv
      } else {
        128
      }
      let clipped = if value < 0 { 0 } else if value > 255 { 255 } else { value }
      plane[(pix_y + y) * stride + pix_x + x] = clipped
    }
  }
}

///|
fn M12Ctx::conceal_dc_gradient(
  self : M12Ctx,
  pic : M12Pic,
  available : Array[Bool],
  mb_x : Int,
  mb_y : Int,
) -> Unit {
  let stride = pic.stride.to_int()
  m12_conceal_gradient_plane(
    pic.y, stride, mb_x * 16, mb_y * 16, 16, 16, available, mb_x, mb_y,
    self.mb_width, self.mb_height, 1,
  )
  let cw = 16 >> self.cxs
  let ch = 16 >> self.cys
  let cstride = pic.cstride.to_int()
  m12_conceal_gradient_plane(
    pic.u, cstride, mb_x * cw, mb_y * ch, cw, ch, available, mb_x, mb_y,
    self.mb_width, self.mb_height, 1,
  )
  m12_conceal_gradient_plane(
    pic.v, cstride, mb_x * cw, mb_y * ch, cw, ch, available, mb_x, mb_y,
    self.mb_width, self.mb_height, 1,
  )
}

///|
fn M12Ctx::conceal_missing_macroblocks(self : M12Ctx, field_only~ : Int = -1) -> Unit {
  let pic = match self.cur { Some(p) => p; None => return }
  if self.decoded_mb.length() != self.mb_width * self.mb_height { return }
  let field_picture = self.picture_structure != M12_PICT_FRAME
  let row_step = if field_picture { 2 } else { 1 }
  let available = self.decoded_mb.copy()
  if self.conceal_errors {
    for i in 0..<available.length() { if self.handled_missing_mb[i] { available[i] = true } }
  }
  let mut scratch : M12Pic? = None
  let mut missing = 0
  for order in 0..<self.mb_height {
    let mb_y = if field_picture {
      let half = self.mb_height / 2
      let first = if pic.meta.top_field_first { 0 } else { 1 }
      (order % half) * 2 + (if order < half { first } else { 1 - first })
    } else { order }
    if field_only >= 0 && (!field_picture || mb_y % 2 != field_only) { continue }
    let top = if field_picture { (mb_y / 2) * 32 + mb_y % 2 } else { mb_y * 16 }
    if top >= self.height { continue }
    for mb_x in 0..<self.mb_width {
      let index = mb_y * self.mb_width + mb_x
      if self.decoded_mb[index] || self.handled_missing_mb[index] { continue }
      missing += 1
      self.handled_missing_mb[index] = true
      if !self.conceal_errors { continue }
      if self.pict_type != 1 {
        let mut has_field_neighbor = false
        for (nx, ny) in [(mb_x - 1, mb_y), (mb_x + 1, mb_y), (mb_x, mb_y - row_step), (mb_x, mb_y + row_step)] {
          if nx >= 0 && nx < self.mb_width && ny >= 0 && ny < self.mb_height && available[ny * self.mb_width + nx] && self.decoded_field_motion[ny * self.mb_width + nx] is Some(_) { has_field_neighbor = true }
        }
        if has_field_neighbor {
          if scratch is None { scratch = Some({ ..pic, y: pic.y.copy(), u: pic.u.copy(), v: pic.v.copy() }) }
          let tmp = scratch.unwrap()
          match self.conceal_using_field_motion(pic, tmp, available, mb_x, mb_y, field_picture) {
            Some(motion) => {
              let index = mb_y * self.mb_width + mb_x
              self.decoded_field_motion[index] = Some(motion)
              available[index] = true
              continue
            }
            None => ()
          }
        }
      }
      if !field_picture && self.pict_type != 1 {
        let past = match self.last { Some(p) => if p.dummy { None } else { Some(p) }; None => None }
        let future = if self.pict_type == 3 { match self.next { Some(p) => if p.dummy { None } else { Some(p) }; None => None } } else { None }
        match self.conceal_choose_motion(pic, past, future, available, mb_x, mb_y) {
          Some(motion) => {
            let a_y = match past { Some(p) => p.y; None => [] }
            let a_u = match past { Some(p) => p.u; None => [] }
            let a_v = match past { Some(p) => p.v; None => [] }
            let b_y = match future { Some(p) => p.y; None => [] }
            let b_u = match future { Some(p) => p.u; None => [] }
            let b_v = match future { Some(p) => p.v; None => [] }
            let chroma_width = 16 >> self.cxs
            let chroma_height = 16 >> self.cys
            m12_apply_conceal_motion(pic.y, a_y, b_y, pic.stride.to_int(), mb_x * 16, mb_y * 16, 16, 16, motion, 0, 0)
            m12_apply_conceal_motion(pic.u, a_u, b_u, pic.cstride.to_int(), mb_x * chroma_width, mb_y * chroma_height, chroma_width, chroma_height, motion, self.cxs, self.cys)
            m12_apply_conceal_motion(pic.v, a_v, b_v, pic.cstride.to_int(), mb_x * chroma_width, mb_y * chroma_height, chroma_width, chroma_height, motion, self.cxs, self.cys)
            let index = mb_y * self.mb_width + mb_x
            self.decoded_motion[index] = Some(motion)
            available[index] = true
            match scratch { Some(tmp) => self.copy_conceal_block(tmp, pic, mb_x, mb_y, field_picture); None => () }
            continue
          }
          None => ()
        }
      }
      let mut a : M12Pic? = None
      let mut b : M12Pic? = None
      let mut source_x = mb_x
      let mut source_y = mb_y
      if self.pict_type == 1 {
        match self.conceal_neighbor(mb_x, mb_y, row_step) {
          Some((nx, ny)) => { a = Some(pic); source_x = nx; source_y = ny }
          None => match self.last { Some(p) => if !p.dummy { a = Some(p) }; None => () }
        }
      } else {
        match self.last { Some(p) => if !p.dummy { a = Some(p) }; None => () }
        if self.pict_type == 3 {
          match self.next { Some(p) => if !p.dummy { b = Some(p) }; None => () }
        }
        if a is None { a = b; b = None }
      }
      let mode = if a is None { 0 } else if b is None { 1 } else { 2 }
      let a_y = match a { Some(p) => p.y; None => [] }
      let a_u = match a { Some(p) => p.u; None => [] }
      let a_v = match a { Some(p) => p.v; None => [] }
      let b_y = match b { Some(p) => p.y; None => [] }
      let b_u = match b { Some(p) => p.u; None => [] }
      let b_v = match b { Some(p) => p.v; None => [] }
      let y0 = if field_picture { (mb_y / 2) * 32 + mb_y % 2 } else { mb_y * 16 }
      let sy = if field_picture { (source_y / 2) * 32 + source_y % 2 } else { source_y * 16 }
      let chroma_height = 16 >> self.cys
      let chroma_width = 16 >> self.cxs
      let cy = if field_picture { (mb_y / 2) * (chroma_height * 2) + mb_y % 2 } else { mb_y * chroma_height }
      let scy = if field_picture { (source_y / 2) * (chroma_height * 2) + source_y % 2 } else { source_y * chroma_height }
      m12_conceal_plane(pic.y, pic.stride.to_int(), mb_x * 16, y0, 16, 16, row_step, source_x * 16, sy, a_y, b_y, mode)
      m12_conceal_plane(pic.u, pic.cstride.to_int(), mb_x * chroma_width, cy, chroma_width, chroma_height, row_step, source_x * chroma_width, scy, a_u, b_u, mode)
      m12_conceal_plane(pic.v, pic.cstride.to_int(), mb_x * chroma_width, cy, chroma_width, chroma_height, row_step, source_x * chroma_width, scy, a_v, b_v, mode)
      if mode == 0 && !field_picture {
        self.conceal_dc_gradient(pic, available, mb_x, mb_y)
      }
      available[mb_y * self.mb_width + mb_x] = true
      match scratch { Some(tmp) => self.copy_conceal_block(tmp, pic, mb_x, mb_y, field_picture); None => () }
    }
  }
  if !field_picture && self.conceal_errors {
    self.conceal_refine_motion(pic, available)
  }
  if missing > 0 || self.picture_had_error {
    pic.meta = { ..pic.meta, corrupt: true, concealed_macroblocks: pic.meta.concealed_macroblocks + (if self.conceal_errors { missing } else { 0 }) }
  }
}
