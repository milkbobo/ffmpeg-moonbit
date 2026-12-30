///|
test "field concealment renders independent 16x8 vectors and restores state" {
  let c = m12_ctx_new()
  c.width = 64; c.height = 128; c.mb_width = 4; c.mb_height = 8
  c.cxs = 1; c.cys = 1; c.pict_type = 2
  let reference = { ..c.dummy_picture(0), dummy: false }
  for y in 0..<128 { for x in 0..<64 { reference.y[y * 64 + x] = (x * 3 + y * 5) & 255 } }
  for y in 0..<64 { for x in 0..<32 {
    reference.u[y * 32 + x] = (x * 7 + y * 3) & 255
    reference.v[y * 32 + x] = (x * 5 + y * 9) & 255
  } }
  let initial = c.dummy_picture(128)
  let pic = { ..initial, dummy: false, meta: { ..initial.meta, top_field_first: true } }
  let scratch = { ..pic, y: pic.y.copy(), u: pic.u.copy(), v: pic.v.copy() }
  c.last = Some(reference)
  c.cur = Some(pic)
  c.picture_structure = M12_PICT_FRAME
  c.mb_x = 3; c.mb_y = 5
  let vectors = m12_mv_table(4)
  vectors[0][0][0] = 4
  vectors[0][1][0] = -4
  let motion : M12FieldConcealMotion = { direction: 1, kind: M12_MV_16X8, vectors, fields: [[0, 0], [0, 0]] }
  let available = Array::make(32, true)
  assert_true(c.render_field_conceal(pic, scratch, available, 1, 2, true, motion))
  for row in 0..<16 {
    let shift = if row < 8 { 2 } else { -2 }
    for x in 0..<16 {
      let pos = (32 + row * 2) * 64 + 16 + x
      assert_eq(scratch.y[pos], reference.y[pos + shift])
    }
  }
  for row in 0..<8 {
    let shift = if row < 4 { 1 } else { -1 }
    for x in 0..<8 {
      let pos = (16 + row * 2) * 32 + 8 + x
      assert_eq(scratch.u[pos], reference.u[pos + shift])
      assert_eq(scratch.v[pos], reference.v[pos + shift])
    }
  }
  assert_eq((c.picture_structure, c.mb_x, c.mb_y), (M12_PICT_FRAME, 3, 5))
  vectors[0][0][0] = 1000
  assert_true(!c.render_field_conceal(pic, scratch, available, 1, 2, true, motion))
  assert_eq((c.picture_structure, c.mb_x, c.mb_y), (M12_PICT_FRAME, 3, 5))
}

///|
test "field dual-prime concealment can reference the reconstructed first field" {
  let c = m12_ctx_new()
  c.width = 64; c.height = 128; c.mb_width = 4; c.mb_height = 8
  c.cxs = 1; c.cys = 1; c.pict_type = 2
  let reference = { ..c.dummy_picture(64), dummy: false }
  let initial = c.dummy_picture(200)
  let pic = { ..initial, dummy: false, meta: { ..initial.meta, top_field_first: true } }
  let scratch = { ..pic, y: pic.y.copy(), u: pic.u.copy(), v: pic.v.copy() }
  c.last = Some(reference)
  c.cur = Some(pic)
  let motion : M12FieldConcealMotion = { direction: 1, kind: M12_MV_DMV, vectors: m12_mv_table(4), fields: [[0, 0], [0, 0]] }
  let available = Array::make(32, true)
  assert_true(c.render_field_conceal(pic, scratch, available, 1, 3, true, motion))
  for row in 0..<16 { for x in 0..<16 { assert_eq(scratch.y[(33 + row * 2) * 64 + 16 + x], 132) } }
  available[0] = false
  assert_true(!c.render_field_conceal(pic, scratch, available, 1, 3, true, motion))
}
