// Part of the FFmpeg MPEG-1/2 decoder port (libavcodec/mpeg12dec.c):
// Copyright (c) 2000, 2001 Fabrice Bellard
// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
///|
/// Motion state of an already decoded inter macroblock, retained for repair.
pub struct M12FieldConcealMotion {
  direction : Int
  kind : Int
  vectors : Array[Array[Array[Int]]]
  fields : Array[Array[Int]]
}

///|
fn m12_clone_motion_vectors(source : Array[Array[Array[Int]]]) -> Array[Array[Array[Int]]] {
  Array::makei(2, d => Array::makei(4, i => source[d][i].copy()))
}

///|
fn m12_clone_field_select(source : Array[Array[Int]]) -> Array[Array[Int]] {
  Array::makei(2, d => source[d].copy())
}

///|
fn M12Ctx::copy_conceal_block(self : M12Ctx, dst : M12Pic, src : M12Pic, mb_x : Int, mb_y : Int, field_picture : Bool) -> Unit {
  let step = if field_picture { 2 } else { 1 }
  let y = if field_picture { (mb_y / 2) * 32 + mb_y % 2 } else { mb_y * 16 }
  let cw = 16 >> self.cxs
  let ch = 16 >> self.cys
  let cy = if field_picture { (mb_y / 2) * ch * 2 + mb_y % 2 } else { mb_y * ch }
  for row in 0..<16 { for x in 0..<16 {
    let pos = (y + row * step) * dst.stride.to_int() + mb_x * 16 + x
    dst.y[pos] = src.y[pos]
  } }
  for row in 0..<ch { for x in 0..<cw {
    let pos = (cy + row * step) * dst.cstride.to_int() + mb_x * cw + x
    dst.u[pos] = src.u[pos]; dst.v[pos] = src.v[pos]
  } }
}

///|
/// Evaluate a saved vector with the actual decoder motion compensation. The
/// scratch picture preserves the already reconstructed opposite field.
fn M12Ctx::render_field_conceal(self : M12Ctx, pic : M12Pic, scratch : M12Pic, available : Array[Bool], mb_x : Int, mb_y : Int, field_picture : Bool, motion : M12FieldConcealMotion) -> Bool {
  if motion.direction < 1 || motion.direction > 3 { return false }
  if (motion.direction & 1) != 0 {
    match self.last { Some(p) => if p.dummy { return false }; None => return false }
  }
  if (motion.direction & 2) != 0 {
    match self.next { Some(p) => if p.dummy { return false }; None => return false }
  }
  // A second P field can refer to the first field of this picture. Avoid using
  // it until all of that field's visible macroblocks are available.
  let parity = mb_y % 2
  let first_parity = if pic.meta.top_field_first { 0 } else { 1 }
  if field_picture && self.pict_type == 2 && parity != first_parity {
    let cross = motion.kind == M12_MV_DMV || motion.fields[0][0] != parity || (motion.kind == M12_MV_16X8 && motion.fields[0][1] != parity)
    if cross {
      for y in 0..<(self.mb_height / 2) {
        if y * 32 + first_parity >= self.height { continue }
        for x in 0..<self.mb_width { if !available[(y * 2 + first_parity) * self.mb_width + x] { return false } }
      }
    }
  }
  let saved_cur = self.cur
  let saved_structure = self.picture_structure
  let saved_first = self.first_field
  let saved_x = self.mb_x
  let saved_y = self.mb_y
  let saved_ls = self.cur_linesize
  let saved_cls = self.cur_uvlinesize
  let saved_off = self.cur_line_off
  let saved_edge = self.v_edge_pos
  let saved_kind = self.mv_type
  let saved_dir = self.mv_dir
  let saved_vectors = m12_clone_motion_vectors(self.mv)
  let saved_fields = m12_clone_field_select(self.field_select)
  let step = if field_picture { 2 } else { 1 }
  let y = if field_picture { (mb_y / 2) * 32 + parity } else { mb_y * 16 }
  let cw = 16 >> self.cxs
  let ch = 16 >> self.cys
  let cy = if field_picture { (mb_y / 2) * ch * 2 + parity } else { mb_y * ch }
  for row in 0..<16 { for x in 0..<16 { scratch.y[(y + row * step) * pic.stride.to_int() + mb_x * 16 + x] = -4096 } }
  for row in 0..<ch { for x in 0..<cw {
    let pos = (cy + row * step) * pic.cstride.to_int() + mb_x * cw + x
    scratch.u[pos] = -4096; scratch.v[pos] = -4096
  } }
  self.cur = Some(scratch)
  self.mb_x = mb_x; self.mb_y = mb_y
  self.picture_structure = if field_picture { parity + 1 } else { M12_PICT_FRAME }
  self.first_field = field_picture && parity == first_parity
  self.cur_linesize = pic.stride * step
  self.cur_uvlinesize = pic.cstride * step
  self.cur_line_off = if field_picture { parity } else { 0 }
  self.v_edge_pos = if field_picture { self.mb_height * 8 } else { self.mb_height * 16 }
  self.mv_type = motion.kind; self.mv_dir = motion.direction
  for d in 0..<2 {
    for i in 0..<4 { for axis in 0..<2 { self.mv[d][i][axis] = motion.vectors[d][i][axis] } }
    for i in 0..<2 { self.field_select[d][i] = motion.fields[d][i] }
  }
  let dy = y * pic.stride.to_int() + mb_x * 16
  let dc = cy * pic.cstride.to_int() + mb_x * cw
  if (motion.direction & 1) != 0 { self.motion(0, dy, dc, false) }
  if (motion.direction & 2) != 0 { self.motion(1, dy, dc, (motion.direction & 1) != 0) }
  let mut valid = true
  for row in 0..<16 { for x in 0..<16 {
    let v = scratch.y[(y + row * step) * pic.stride.to_int() + mb_x * 16 + x]
    if v < 0 || v > 255 { valid = false }
  } }
  for row in 0..<ch { for x in 0..<cw {
    let pos = (cy + row * step) * pic.cstride.to_int() + mb_x * cw + x
    if scratch.u[pos] < 0 || scratch.u[pos] > 255 || scratch.v[pos] < 0 || scratch.v[pos] > 255 { valid = false }
  } }
  self.cur = saved_cur
  self.picture_structure = saved_structure; self.first_field = saved_first
  self.mb_x = saved_x; self.mb_y = saved_y
  self.cur_linesize = saved_ls; self.cur_uvlinesize = saved_cls; self.cur_line_off = saved_off
  self.v_edge_pos = saved_edge; self.mv_type = saved_kind; self.mv_dir = saved_dir
  for d in 0..<2 {
    for i in 0..<4 { for axis in 0..<2 { self.mv[d][i][axis] = saved_vectors[d][i][axis] } }
    for i in 0..<2 { self.field_select[d][i] = saved_fields[d][i] }
  }
  valid
}

///|
fn M12Ctx::field_conceal_cost(self : M12Ctx, pic : M12Pic, scratch : M12Pic, boundaries : Array[Bool], mb_x : Int, mb_y : Int, field_picture : Bool) -> Int {
  let step = if field_picture { 2 } else { 1 }
  let x0 = mb_x * 16
  let y0 = if field_picture { (mb_y / 2) * 32 + mb_y % 2 } else { mb_y * 16 }
  let stride = pic.stride.to_int()
  let mut cost = 0
  let mut edges = 0
  for (nx, ny, side) in [(mb_x - 1, mb_y, 0), (mb_x + 1, mb_y, 1), (mb_x, mb_y - step, 2), (mb_x, mb_y + step, 3)] {
    if nx < 0 || nx >= self.mb_width || ny < 0 || ny >= self.mb_height || !boundaries[ny * self.mb_width + nx] { continue }
    edges += 1
    for i in 0..<16 {
      let x = if side == 0 { x0 } else if side == 1 { x0 + 15 } else { x0 + i }
      let y = if side == 2 { y0 } else if side == 3 { y0 + 15 * step } else { y0 + i * step }
      let rx = if side == 0 { x - 1 } else if side == 1 { x + 1 } else { x }
      let ry = if side == 2 { y - step } else if side == 3 { y + step } else { y }
      let d = scratch.y[y * stride + x].to_int() - pic.y[ry * stride + rx].to_int()
      cost += if d < 0 { -d } else { d }
    }
  }
  if edges == 0 { 2147483647 } else { cost }
}

///|
fn M12Ctx::conceal_using_field_motion(self : M12Ctx, pic : M12Pic, scratch : M12Pic, available : Array[Bool], mb_x : Int, mb_y : Int, field_picture : Bool) -> M12FieldConcealMotion? {
  let step = if field_picture { 2 } else { 1 }
  let neighbors = [(mb_x - 1, mb_y), (mb_x + 1, mb_y), (mb_x, mb_y - step), (mb_x, mb_y + step)]
  let mut direct = false
  for (nx, ny) in neighbors {
    if nx >= 0 && nx < self.mb_width && ny >= 0 && ny < self.mb_height && self.decoded_mb[ny * self.mb_width + nx] { direct = true }
  }
  let boundaries = if direct { self.decoded_mb } else { available }
  let candidates : Array[M12FieldConcealMotion] = []
  for (nx, ny) in neighbors {
    if nx < 0 || nx >= self.mb_width || ny < 0 || ny >= self.mb_height || !boundaries[ny * self.mb_width + nx] { continue }
    let index = ny * self.mb_width + nx
    match self.decoded_field_motion[index] { Some(motion) => candidates.push(motion); None => () }
    if !field_picture {
      match self.decoded_motion[index] {
        Some(motion) => {
          let v = m12_mv_table(4)
          v[0][0][0] = motion.forward_x; v[0][0][1] = motion.forward_y
          v[1][0][0] = motion.backward_x; v[1][0][1] = motion.backward_y
          candidates.push({ direction: motion.direction, kind: M12_MV_16X16, vectors: v, fields: [[0, 0], [0, 0]] })
        }
        None => ()
      }
    }
  }
  if candidates.length() == 0 { return None }
  let parity = if field_picture { mb_y % 2 } else { 0 }
  let has_past = match self.last { Some(p) => !p.dummy; None => false }
  let has_future = self.pict_type == 3 && (match self.next { Some(p) => !p.dummy; None => false })
  let zero : M12FieldConcealMotion = {
    direction: if has_past && has_future { 3 } else if has_past { 1 } else { 2 },
    kind: if field_picture { M12_MV_FIELD } else { M12_MV_16X16 },
    vectors: m12_mv_table(4), fields: [[parity, parity], [parity, parity]],
  }
  candidates.insert(0, zero)
  let mut best : M12FieldConcealMotion? = None
  let mut best_cost = 2147483647
  for candidate in candidates {
    if self.render_field_conceal(pic, scratch, available, mb_x, mb_y, field_picture, candidate) {
      let cost = self.field_conceal_cost(pic, scratch, boundaries, mb_x, mb_y, field_picture)
      if cost < best_cost { best = Some(candidate); best_cost = cost }
    }
  }
  match best {
    Some(candidate) => {
      if self.render_field_conceal(pic, scratch, available, mb_x, mb_y, field_picture, candidate) {
        self.copy_conceal_block(pic, scratch, mb_x, mb_y, field_picture)
      }
    }
    None => ()
  }
  best
}
