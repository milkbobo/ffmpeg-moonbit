///|
/// RealMedia `genr` interleaver moved to the pending-review direction on
/// 2026-12-09. Cook and ATRAC3 share it; the Cook end-to-end decode in
/// `libavformat/realmedia_e2e_test.mbt` covers the payload side.

///|
test "realmedia genr: parameters must tile the interleave buffer" {
  assert_true(rm_check_genr_params(4, 8) is Ok(_))
  assert_true(rm_check_genr_params(8, 8) is Ok(_))
  match rm_check_genr_params(0, 8) {
    Ok(_) => fail("expected a parameter error")
    Err(e) => assert_true(e.contains("invalid genr"))
  }
  match rm_check_genr_params(9, 8) {
    Ok(_) => fail("expected a parameter error")
    Err(e) => assert_true(e.contains("invalid genr"))
  }
  match rm_check_genr_params(3, 8) {
    Ok(_) => fail("expected a divisibility error")
    Err(e) => assert_true(e.contains("do not divide"))
  }
}

///|
test "realmedia genr: row y is split across the two halves" {
  // h = 3 rows of w = 8 bytes, sub-packets of 4: half = 2, and the six chunks
  // tile the 24-byte buffer exactly.
  let seen : Array[(Int32, Int32)] = []
  rm_deinterleave_genr(3, 8, 4, 0, (offset, size) => seen.push((offset, size)))
  assert_eq(seen, [(0, 4), (12, 4)])
  seen.clear()
  rm_deinterleave_genr(3, 8, 4, 1, (offset, size) => seen.push((offset, size)))
  assert_eq(seen, [(8, 4), (20, 4)])
  seen.clear()
  rm_deinterleave_genr(3, 8, 4, 2, (offset, size) => seen.push((offset, size)))
  assert_eq(seen, [(4, 4), (16, 4)])
}
